#include "Engine.h"

#include "Log.h"
#include "Peer.h"

#include <QDBusArgument>
#include <QDBusConnectionInterface>
#include <QDBusPendingCallWatcher>
#include <QDateTime>
#include <QDeadlineTimer>
#include <QTimer>
#include <QUrl>

#include <algorithm>
#include <memory>

namespace gf::connect {

    namespace {
        const QString kService    = QStringLiteral("org.kde.kdeconnect");
        const QString kRoot       = QStringLiteral("/modules/kdeconnect");
        const QString kDevices    = QStringLiteral("/modules/kdeconnect/devices/");
        const QString kDaemon     = QStringLiteral("org.kde.kdeconnect.daemon");
        const QString kDevice     = QStringLiteral("org.kde.kdeconnect.device");
        const QString kBattery    = QStringLiteral("org.kde.kdeconnect.device.battery");
        const QString kShare      = QStringLiteral("org.kde.kdeconnect.device.share");
        const QString kRing       = QStringLiteral("org.kde.kdeconnect.device.findmyphone");
        const QString kClipboard  = QStringLiteral("org.kde.kdeconnect.device.clipboard");
        const QString kNotes      = QStringLiteral("org.kde.kdeconnect.device.notifications");
        const QString kTelephony  = QStringLiteral("org.kde.kdeconnect.device.telephony");
        const QString kNote       = QStringLiteral("org.kde.kdeconnect.device.notifications.notification");
        const QString kProperties = QStringLiteral("org.freedesktop.DBus.Properties");
        constexpr int kTimeoutMs  = 5000;
        // The protocol gives a pairing 30 s: one that ends about then was not answered, one that ends before was refused.
        constexpr qint64 kUnansweredMs = 28000;
        constexpr int    kNameLength   = 64;

        qint64 monotonicMs() { return QDeadlineTimer::current().deadline(); }

        // "/modules/kdeconnect/devices/<id>[/<plugin>]" -> <id>, "" for any other path.
        QString idOf(const QString& path) {
            if (!path.startsWith(kDevices))
                return {};
            const QString id = path.mid(kDevices.size()).section(QLatin1Char('/'), 0, 0);
            return isDeviceId(id) ? id : QString();
        }

        // A phone's notification as the engine numbers it: becomes a part of a D-Bus path.
        bool isNumber(const QString& number) {
            return !number.isEmpty() && number.size() <= 10 && std::all_of(number.cbegin(), number.cend(), [](QChar c) { return c >= QLatin1Char('0') && c <= QLatin1Char('9'); });
        }

        QString notePath(const QString& id, const QString& number) { return kDevices + id + QStringLiteral("/notifications/") + number; }

        bool failed(const QDBusMessage& reply) { return reply.type() == QDBusMessage::ErrorMessage; }
    }

    Engine::Engine(const QDBusConnection& bus, const EngineConfig& config, Grants& grants, QObject* parent) : QObject(parent), m_bus(bus), m_config(config), m_grants(grants) {}

    void Engine::start() {
        const QString any;
        for (const char* signal : {"deviceAdded", "deviceRemoved", "deviceVisibilityChanged", "announcedNameChanged", "customDevicesChanged"})
            m_bus.connect(kService, kRoot, kDaemon, QLatin1String(signal), this, SLOT(onDaemonSignal(QDBusMessage)));
        for (const char* signal : {"reachableChanged", "pairStateChanged", "nameChanged", "typeChanged", "pluginsChanged"})
            m_bus.connect(kService, any, kDevice, QLatin1String(signal), this, SLOT(onDeviceSignal(QDBusMessage)));
        m_bus.connect(kService, any, kBattery, QStringLiteral("refreshed"), this, SLOT(onBattery(QDBusMessage)));
        m_bus.connect(kService, any, kShare, QStringLiteral("shareReceived"), this, SLOT(onShare(QDBusMessage)));
        for (const char* signal : {"notificationPosted", "notificationRemoved"})
            m_bus.connect(kService, any, kNotes, QLatin1String(signal), this, SLOT(onNote(QDBusMessage)));
        m_bus.connect(kService, any, kTelephony, QStringLiteral("callReceived"), this, SLOT(onCall(QDBusMessage)));
        m_bus.connect(kService, any, kNote, QStringLiteral("ready"), this, SLOT(onNote(QDBusMessage)));
        m_bus.connect(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"), QStringLiteral("NameOwnerChanged"),
                      {kService}, QString(), this, SLOT(onOwner(QString, QString, QString)));
        const QDBusReply<QString> owner = m_bus.interface()->serviceOwner(kService);
        if (owner.isValid() && !owner.value().isEmpty())
            onOwner(kService, {}, owner.value());
    }

    void Engine::onOwner(const QString&, const QString& before, const QString& now) {
        if (!before.isEmpty())
            lost();
        m_owner = now;
        m_pid   = 0;
        if (now.isEmpty())
            return;
        const QDBusReply<uint> pid = m_bus.interface()->servicePid(now);
        m_pid                      = pid.isValid() ? pid.value() : 0;
        connected();
    }

    void Engine::connected() {
        m_running = true;
        log(QStringLiteral("the engine is there"));
        readList();
        call(kRoot, kDaemon, QStringLiteral("announcedName"), {}, [this](const QDBusMessage& reply) {
            m_computerName = cleanText(reply.arguments().value(0).toString(), kNameLength);
            emit changed();
        });
        call(kRoot, kProperties, QStringLiteral("Get"), {kDaemon, QStringLiteral("customDevices")}, [this](const QDBusMessage& reply) {
            m_addresses = reply.arguments().value(0).value<QDBusVariant>().variant().toStringList();
            emit changed();
        });
    }

    // The paired devices stay in the list, not reachable: nothing jumps while the engine restarts (P-7).
    void Engine::lost() {
        m_running = false;
        m_reading.clear();
        m_readAgain.clear();
        const QStringList ids = m_devices.keys();
        for (const QString& id : ids) {
            Device& device = m_devices[id];
            if (device.pairing != Pairing::Paired) {
                drop(id);
                continue;
            }
            if (device.reachable)
                device.lastSeen = QDateTime::currentSecsSinceEpoch();
            device.reachable = false;
        }
        log(QStringLiteral("the engine went away"));
        emit changed();
    }

    void Engine::call(const QString& path, const QString& interface, const QString& method, const QVariantList& arguments, const Answer& answer) {
        QDBusMessage message = QDBusMessage::createMethodCall(kService, path, interface, method);
        message.setArguments(arguments);
        message.setAutoStartService(false);
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message, kTimeoutMs), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [answer](QDBusPendingCallWatcher* done) {
            done->deleteLater();
            answer(done->reply());
        });
    }

    void Engine::act(const QString& path, const QString& interface, const QString& method, const QVariantList& arguments, const Done& done) {
        call(path, interface, method, arguments, [done, method](const QDBusMessage& reply) {
            if (failed(reply))
                log(QStringLiteral("%1 failed: %2").arg(method, reply.errorMessage()));
            done(failed(reply) ? QStringLiteral("failed") : QString());
        });
    }

    // ---- the list --------------------------------------------------------------------------------------------------------

    void Engine::readList() {
        call(kRoot, kDaemon, QStringLiteral("devices"), {false, false}, [this](const QDBusMessage& reply) {
            if (failed(reply) || !m_running)
                return;
            const QStringList ids = reply.arguments().value(0).toStringList();
            const QStringList known = m_devices.keys();
            for (const QString& id : known) {
                if (!ids.contains(id))
                    drop(id);
            }
            for (const QString& id : ids)
                read(id);
            emit changed();
        });
    }

    void Engine::read(const QString& id) {
        if (!isDeviceId(id))
            return;
        if (m_reading.contains(id)) {
            m_readAgain.insert(id);
            return;
        }
        m_reading.insert(id);
        call(kDevices + id, kProperties, QStringLiteral("GetAll"), {kDevice}, [this, id](const QDBusMessage& reply) {
            if (!m_running)
                return; // answered just before the engine went: what it said no longer holds
            m_reading.remove(id);
            if (failed(reply)) {
                // Either it just left, or the engine lists a device it does not export (a known fault of its own).
                if (reply.errorName() == QLatin1String("org.freedesktop.DBus.Error.UnknownObject"))
                    stillListed(id);
                return;
            }
            take(id, qdbus_cast<QVariantMap>(reply.arguments().value(0)));
            if (m_readAgain.remove(id))
                read(id);
        });
    }

    void Engine::stillListed(const QString& id) {
        call(kRoot, kDaemon, QStringLiteral("devices"), {false, false}, [this, id](const QDBusMessage& reply) {
            if (failed(reply) || !m_running)
                return;
            if (reply.arguments().value(0).toStringList().contains(id))
                emit confused();
            else
                drop(id);
            emit changed();
        });
    }

    void Engine::take(const QString& id, const QVariantMap& properties) {
        const Device before = m_devices.value(id);
        Device       now    = before;
        now.id              = id;
        now.name            = cleanText(properties.value(QStringLiteral("name")).toString(), kNameLength);
        now.kind            = kindOf(properties.value(QStringLiteral("type")).toString());
        now.reachable       = properties.value(QStringLiteral("isReachable")).toBool();
        now.pairing         = Pairing(std::clamp(properties.value(QStringLiteral("pairState")).toInt(), 0, 3));
        now.supported       = properties.value(QStringLiteral("supportedPlugins")).toStringList();
        const bool waiting  = now.pairing == Pairing::Asked || now.pairing == Pairing::AskedByPeer;
        now.code            = waiting ? codeOf(properties.value(QStringLiteral("verificationKey")).toString()) : QString();
        now.plugins         = m_config.recorded(id);
        now.granted         = m_grants.of(id);
        now.edge            = m_config.pointerEdge(id);
        if (before.reachable && !now.reachable)
            now.lastSeen = QDateTime::currentSecsSinceEpoch();
        if (!now.reachable || now.pairing != Pairing::Paired)
            now.battery = -1;

        if (before.pairing == Pairing::Asked && now.pairing == Pairing::None && m_askedAt.contains(id))
            now.failure = monotonicMs() - m_askedAt.take(id) >= kUnansweredMs ? QStringLiteral("timeout") : QStringLiteral("refused");
        else if (waiting || now.pairing == Pairing::Paired)
            now.failure.clear();

        m_devices.insert(id, now);
        if (now.pairing == Pairing::Paired && now.reachable)
            readBattery(id);
        // A pairing that ended or never came leaves no choice behind.
        if (before.pairing != Pairing::None && now.pairing == Pairing::None && m_grants.forget(id))
            m_devices[id].granted.clear();
        if (before.pairing == Pairing::Paired && now.pairing != Pairing::Paired)
            emit parted(id);
        if (now.pairing == Pairing::Paired)
            applyGrants(id, [](const QString&) {});
        if (before.pairing != Pairing::Paired && now.pairing == Pairing::Paired && now.plugins != policyFor(now.plugins, m_config.installedPlugins())) {
            // Paired without us (KDE Connect's own window or command): closed as soon as it is seen.
            log(QStringLiteral("a device was paired outside Grassfield: its policy is written now"));
            writePolicy(id, false, [this, id](const QString&) { read(id); });
        }
        if (before.pairing != Pairing::AskedByPeer && now.pairing == Pairing::AskedByPeer) {
            writePolicy(id, true, [this, id](const QString& error) {
                if (error.isEmpty() && m_devices.value(id).pairing == Pairing::AskedByPeer)
                    emit pairingAsked(id);
            });
        }
        if (before.pairing == Pairing::AskedByPeer && now.pairing != Pairing::AskedByPeer)
            emit pairingEnded(id);
        if (now != before)
            emit changed();
    }

    void Engine::readBattery(const QString& id) {
        call(kDevices + id + QStringLiteral("/battery"), kProperties, QStringLiteral("GetAll"), {kBattery}, [this, id](const QDBusMessage& reply) {
            if (failed(reply) || !m_running || !m_devices.contains(id))
                return; // no battery, or the device has not said yet: `refreshed` will
            const QVariantMap properties = qdbus_cast<QVariantMap>(reply.arguments().value(0));
            const int         charge     = properties.value(QStringLiteral("charge"), -1).toInt();
            Device&           device     = m_devices[id];
            device.battery               = charge >= 0 && charge <= 100 ? charge : -1;
            device.charging              = properties.value(QStringLiteral("isCharging")).toBool();
            emit changed();
        });
    }

    void Engine::drop(const QString& id) {
        const Device gone = m_devices.take(id);
        m_askedAt.remove(id);
        if (gone.pairing == Pairing::AskedByPeer)
            emit pairingEnded(id);
    }

    QList<Device> Engine::devices() const {
        QList<Device> paired, others;
        for (const Device& device : m_devices)
            (device.pairing == Pairing::Paired ? paired : others).append(device);
        const auto byName = [](const Device& a, const Device& b) {
            const int order = QString::localeAwareCompare(a.name, b.name);
            return order != 0 ? order < 0 : a.id < b.id;
        };
        std::sort(paired.begin(), paired.end(), byName);
        // A device that asks must not be pushed off the list by others that only announce themselves.
        std::sort(others.begin(), others.end(), [&byName](const Device& a, const Device& b) {
            const bool waitsA = a.pairing != Pairing::None, waitsB = b.pairing != Pairing::None;
            return waitsA != waitsB ? waitsA : byName(a, b);
        });
        return paired + others.first(std::min<qsizetype>(others.size(), kMaxShown));
    }

    const Device* Engine::device(const QString& id) const {
        const auto found = m_devices.constFind(id);
        return found == m_devices.cend() ? nullptr : &*found;
    }

    // ---- the engine's signals ----------------------------------------------------------------------------------------------

    void Engine::onDaemonSignal(const QDBusMessage& message) {
        const QVariant first = message.arguments().value(0);
        if (message.member() == QLatin1String("announcedNameChanged")) {
            m_computerName = cleanText(first.toString(), kNameLength);
            emit changed();
        } else if (message.member() == QLatin1String("customDevicesChanged")) {
            m_addresses = first.toStringList();
            emit changed();
        } else if (message.member() == QLatin1String("deviceRemoved")) {
            drop(first.toString());
            emit changed();
        } else {
            read(first.toString());
        }
    }

    void Engine::onDeviceSignal(const QDBusMessage& message) { read(idOf(message.path())); }

    void Engine::onBattery(const QDBusMessage& message) {
        const QString id = idOf(message.path());
        if (m_devices.contains(id))
            readBattery(id);
    }

    void Engine::onShare(const QDBusMessage& message) {
        const QString id   = idOf(message.path());
        const QString what = message.arguments().value(0).toString();
        if (isPeerAddress(what)) {
            if (hearsUs(id))
                emit told(id, what);
            return;
        }
        const QUrl url(what);
        // A link is not a file: the engine opens it in the browser by itself.
        if (device(id) && url.isLocalFile())
            emit fileReceived(id, url.toLocalFile());
    }

    void Engine::onNote(const QDBusMessage& message) {
        const QString id     = idOf(message.path());
        const bool    ready  = message.member() == QLatin1String("ready");
        const QString number = ready ? message.path().section(QLatin1Char('/'), -1) : message.arguments().value(0).toString();
        if (!device(id) || !isNumber(number))
            return;
        if (message.member() == QLatin1String("notificationRemoved"))
            emit noteGone(id, number);
        else
            emit notePosted(id, number);
    }

    // A missed call is left out: the phone sends its own notification for it.
    void Engine::onCall(const QDBusMessage& message) {
        const QString id = idOf(message.path());
        if (device(id) && message.arguments().value(0).toString() == QLatin1String("callReceived"))
            emit callAnnounced(id, message.arguments().value(1).toString(), message.arguments().value(2).toString());
    }

    // ---- what Grassfield asks ------------------------------------------------------------------------------------------------

    void Engine::write(const QString& id, const PluginStates& states, const Done& done) {
        if (states.isEmpty()) {
            done({});
            return;
        }
        auto left  = std::make_shared<qsizetype>(states.size());
        auto wrong = std::make_shared<bool>(false);
        for (auto it = states.cbegin(); it != states.cend(); ++it) {
            call(kDevices + id, kDevice, QStringLiteral("setPluginEnabled"), {it.key(), it.value()}, [this, id, states, left, wrong, done](const QDBusMessage& reply) {
                *wrong = *wrong || failed(reply);
                if (--*left > 0)
                    return;
                // Read back from the engine's own file: what it holds is what the device gets.
                const PluginStates kept = m_config.recorded(id);
                for (auto state = states.cbegin(); state != states.cend(); ++state)
                    *wrong = *wrong || kept.value(state.key(), true) != state.value();
                if (m_devices.contains(id))
                    m_devices[id].plugins = kept;
                if (*wrong)
                    log(QStringLiteral("the permissions of a device could not all be written"));
                done(*wrong ? QStringLiteral("failed") : QString());
            });
        }
    }

    void Engine::writePolicy(const QString& id, bool fresh, const Done& done) {
        const PluginStates recorded = m_config.recorded(id);
        if (fresh && !m_grants.forget(id))
            return done(QStringLiteral("failed"));
        if (fresh && m_devices.contains(id))
            m_devices[id].granted.clear();
        PluginStates wanted = policyFor(fresh ? PluginStates() : recorded, m_config.installedPlugins());
        wanted.removeIf([&recorded](const PluginStates::iterator& it) { return recorded.contains(it.key()) && recorded.value(it.key()) == it.value(); });
        write(id, wanted, done);
    }

    void Engine::requestPairing(const QString& id, Done done) {
        const Device* asked = device(id);
        if (!asked || !asked->reachable || asked->pairing != Pairing::None)
            return done(QStringLiteral("unknown"));
        writePolicy(id, true, [this, id, done](const QString& error) {
            if (!error.isEmpty())
                return done(error);
            m_askedAt.insert(id, monotonicMs());
            act(kDevices + id, kDevice, QStringLiteral("requestPairing"), {}, done);
        });
    }

    void Engine::answerPairing(const QString& id, bool accept, Done done) {
        const Device* asked = device(id);
        if (!asked || (asked->pairing != Pairing::AskedByPeer && (accept || asked->pairing != Pairing::Asked)))
            return done(QStringLiteral("unknown"));
        if (!accept) {
            m_askedAt.remove(id);
            return act(kDevices + id, kDevice, QStringLiteral("cancelPairing"), {}, done);
        }
        writePolicy(id, false, [this, id, done](const QString& error) {
            if (!error.isEmpty())
                return done(error);
            act(kDevices + id, kDevice, QStringLiteral("acceptPairing"), {}, done);
        });
    }

    void Engine::unpair(const QString& id, Done done) {
        const Device* known = device(id);
        if (!known || known->pairing != Pairing::Paired)
            return done(QStringLiteral("unknown"));
        act(kDevices + id, kDevice, QStringLiteral("unpair"), {}, done);
    }

    void Engine::setPermission(const QString& id, const QString& name, bool on, Done done) {
        const Device*     known  = device(id);
        const Permission* wanted = permission(name);
        // What Grassfield keeps itself can be chosen while the codes are compared: it opens once the device is paired.
        if (!known || !wanted || (known->pairing != Pairing::Paired && !(wanted->kept && known->pairing != Pairing::None)))
            return done(QStringLiteral("unknown"));
        if (wanted->kept) {
            if (name == QLatin1String("input") && on && !freeEdge(id))
                return done(QStringLiteral("failed"));
            if (!m_grants.set(id, name, on))
                return done(QStringLiteral("failed"));
            m_devices[id].granted = m_grants.of(id);
            emit permitted(id, name, on);
            return applyGrants(id, [this, done](const QString& error) {
                emit changed();
                done(error);
            });
        }
        PluginStates states;
        for (const QString& plugin : wanted->plugins)
            states.insert(plugin, on);
        write(id, states, [this, id, name, on, done](const QString& error) {
            emit permitted(id, name, on);
            emit changed();
            done(error);
        });
    }

    // Two devices on the same edge would both take the pointer: a device starts on one that no other has.
    bool Engine::freeEdge(const QString& id) {
        QStringList taken;
        for (const Device& device : m_devices) {
            if (device.id != id && device.granted.contains(QStringLiteral("input")))
                taken.append(device.edge);
        }
        const QString now = m_config.pointerEdge(id);
        if (!now.isEmpty() && !taken.contains(now))
            return true;
        for (const char* edge : {"right", "left", "above", "below"}) {
            if (taken.contains(QLatin1String(edge)))
                continue;
            m_devices[id].edge = QLatin1String(edge);
            return m_config.setPointerEdge(id, QLatin1String(edge));
        }
        return !now.isEmpty();
    }

    void Engine::setEdge(const QString& id, const QString& edge, Done done) {
        const Device* known = device(id);
        if (!known || known->pairing != Pairing::Paired)
            return done(QStringLiteral("unknown"));
        if (!m_config.setPointerEdge(id, edge))
            return done(QStringLiteral("invalid"));
        m_devices[id].edge = edge;
        // How the engine learns that a file of its settings changed.
        m_bus.send(QDBusMessage::createSignal(QStringLiteral("/kdeconnect/") + id + QStringLiteral("/kdeconnect_shareinputdevices"), QStringLiteral("org.kde.kdeconnect.config"),
                                              QStringLiteral("configChanged")));
        emit changed();
        done({});
    }

    void Engine::ring(const QString& id, Done done) {
        if (!ready(id))
            return done(QStringLiteral("unknown"));
        act(kDevices + id + QStringLiteral("/findmyphone"), kRing, QStringLiteral("ring"), {}, done);
    }

    const Device* Engine::ready(const QString& id) const {
        const Device* known = device(id);
        return known && known->pairing == Pairing::Paired && known->reachable ? known : nullptr;
    }

    bool Engine::may(const QString& id, const QString& name) const {
        const Device*     known  = ready(id);
        const Permission* wanted = permission(name);
        return known && wanted && (wanted->kept ? m_unlocked && known->granted.contains(name) : allowed(known->plugins, *wanted));
    }

    void Engine::ask(const QString& id, const QString& plugin, const QString& interface, const QString& method, const QVariantList& arguments, const Answer& answer) {
        if (!ready(id))
            return answer(QDBusMessage::createError(QDBusError::ServiceUnknown, QStringLiteral("the device is not there")));
        call(kDevices + id + (plugin.isEmpty() ? QString() : QLatin1Char('/') + plugin), interface, method, arguments, answer);
    }

    void Engine::hear(const QString& interface, const QString& signal, QObject* receiver, const char* slot) {
        m_bus.connect(kService, QString(), interface, signal, receiver, slot);
    }

    QString Engine::deviceOf(const QDBusMessage& message) const {
        const QString id = idOf(message.path());
        return m_devices.contains(id) ? id : QString();
    }

    // ---- the clipboard, files, notifications ---------------------------------------------------------------------------------

    void Engine::setUnlocked(bool unlocked) {
        if (unlocked == m_unlocked)
            return;
        m_unlocked            = unlocked;
        emit lockChanged();
        reapply();
    }

    void Engine::reapply() {
        const QStringList ids = m_devices.keys();
        for (const QString& id : ids)
            applyGrants(id, [](const QString&) {});
    }

    void Engine::applyGrants(const QString& id, const Done& done) {
        const Device* known = device(id);
        if (!m_running || !known || known->pairing != Pairing::Paired)
            return done({});
        const PluginStates recorded = m_config.recorded(id);
        PluginStates       wanted;
        for (const Permission& p : permissions()) {
            if (!p.kept)
                continue;
            bool open = m_unlocked && known->granted.contains(p.id) && (!m_gate || m_gate(p.id));
            if (open && p.id == QLatin1String("clipboard") && !m_config.quietClipboard(id)) {
                log(QStringLiteral("the clipboard stays closed: the engine's own sending cannot be turned off"));
                open = false;
            }
            for (const QString& plugin : p.plugins) {
                if (recorded.value(plugin, true) != open)
                    wanted.insert(plugin, open);
            }
        }
        // The session can lock while the engine is still opening one: looked at again, against what it wrote.
        if (wanted.isEmpty())
            return done({});
        write(id, wanted, [this, id, done](const QString& error) {
            if (error.isEmpty())
                applyGrants(id, done);
            else
                done(error);
        });
    }

    void Engine::sendClipboard(const QString& id, Done done) {
        const Device* known = ready(id);
        if (!known || !m_unlocked || !known->granted.contains(QStringLiteral("clipboard")))
            return done(QStringLiteral("unknown"));
        settled([this, id, done] { act(kDevices + id + QStringLiteral("/clipboard"), kClipboard, QStringLiteral("sendClipboard"), {}, done); },
                [done] { done(QStringLiteral("unknown")); });
    }

    void Engine::settled(const std::function<void()>& then, const std::function<void()>& changed) {
        const auto round = [this](const std::function<void()>& next) {
            call(kRoot, kDaemon, QStringLiteral("announcedName"), {}, [next](const QDBusMessage&) { next(); });
        };
        round([this, round, then, changed, copy = m_clipboard] {
            QTimer::singleShot(kSettleMs, this, [this, round, then, changed, copy] {
                round([this, then, changed, copy] { copy == m_clipboard && m_unlocked ? then() : changed(); });
            });
        });
    }

    void Engine::sendClipboardToAll() {
        const QStringList ids = m_devices.keys();
        for (const QString& id : ids)
            sendClipboard(id, [](const QString&) {});
    }

    void Engine::shareFiles(const QString& id, const QStringList& paths, Done done) {
        const Device* known = ready(id);
        if (!known || !allowed(known->plugins, *permission(QStringLiteral("files"))))
            return done(QStringLiteral("unknown"));
        QStringList urls;
        for (const QString& path : paths)
            urls.append(QString::fromLatin1(QUrl::fromLocalFile(path).toEncoded()));
        act(kDevices + id + QStringLiteral("/share"), kShare, QStringLiteral("shareUrls"), {urls}, done);
    }

    bool Engine::hearsUs(const QString& id) const {
        const Device* known = ready(id);
        return known && known->supported.contains(kPeerPlugin) && allowed(known->plugins, *permission(QStringLiteral("files")));
    }

    void Engine::say(const QString& id, const QString& peerAddress, Done done) {
        if (!hearsUs(id) || !isPeerAddress(peerAddress))
            return done(QStringLiteral("unknown"));
        act(kDevices + id + QStringLiteral("/share"), kShare, QStringLiteral("shareUrls"), {QStringList{peerAddress}}, done);
    }

    void Engine::readNote(const QString& id, const QString& number, NoteRead read) {
        if (!device(id) || !isNumber(number))
            return read({});
        call(notePath(id, number), kProperties, QStringLiteral("GetAll"), {kNote}, [read](const QDBusMessage& reply) {
            read(failed(reply) ? QVariantMap() : qdbus_cast<QVariantMap>(reply.arguments().value(0)));
        });
    }

    void Engine::replyToNote(const QString& id, const QString& replyId, const QString& text, Done done) {
        if (!ready(id))
            return done(QStringLiteral("unknown"));
        act(kDevices + id + QStringLiteral("/notifications"), kNotes, QStringLiteral("sendReply"), {replyId, text}, done);
    }

    void Engine::dismissNote(const QString& id, const QString& number) {
        if (ready(id) && isNumber(number))
            act(notePath(id, number), kNote, QStringLiteral("dismiss"), {}, [](const QString&) {});
    }

    void Engine::refresh() {
        if (m_running)
            act(kRoot, kDaemon, QStringLiteral("forceOnNetworkChange"), {}, [](const QString&) {});
    }

    void Engine::setAddresses(const QStringList& addresses, Done done) {
        act(kRoot, kProperties, QStringLiteral("Set"), {kDaemon, QStringLiteral("customDevices"), QVariant::fromValue(QDBusVariant(addresses))},
            [this, addresses, done](const QString& error) {
                if (error.isEmpty()) {
                    m_addresses = addresses;
                    emit changed();
                    refresh();
                }
                done(error);
            });
    }

} // namespace gf::connect
