#include "Telephony.h"

#include "Device.h"

#include <QDBusConnectionInterface>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDBusVariant>
#include <QRegularExpression>

#include <algorithm>

using Objects = QMap<QDBusObjectPath, QMap<QString, QVariantMap>>;

namespace gf::connect {

    namespace {
        const QString kName       = QStringLiteral("org.pipewire.Telephony");
        const QString kRoot       = QStringLiteral("/org/pipewire/Telephony");
        const QString kGateway    = QStringLiteral("org.pipewire.Telephony.AudioGateway1");
        const QString kTransport  = QStringLiteral("org.pipewire.Telephony.AudioGatewayTransport1");
        const QString kCall       = QStringLiteral("org.pipewire.Telephony.Call1");
        const QString kObjects    = QStringLiteral("org.freedesktop.DBus.ObjectManager");
        const QString kProperties = QStringLiteral("org.freedesktop.DBus.Properties");
        constexpr int kMaxText    = 64;

        // "/org/pipewire/Telephony/ag0" and "/org/pipewire/Telephony/ag0/call1" are the only objects.
        QString gatewayOf(const QString& path) {
            static const QRegularExpression pattern(QRegularExpression::anchoredPattern(QStringLiteral("(/org/pipewire/Telephony/ag\\d{1,6})(/call\\d{1,6})?")));
            return pattern.match(path).captured(1);
        }
        bool isCall(const QString& path) { return !gatewayOf(path).isEmpty() && gatewayOf(path) != path; }

        bool isAddress(const QString& address) {
            static const QRegularExpression pattern(QRegularExpression::anchoredPattern(QStringLiteral("([0-9A-F]{2}:){5}[0-9A-F]{2}")));
            return pattern.match(address).hasMatch();
        }
    }

    std::optional<Call::Phase> phaseOf(const QString& state) {
        static const QHash<QString, Call::Phase> phases{{QStringLiteral("incoming"), Call::Phase::Ringing}, {QStringLiteral("waiting"), Call::Phase::Waiting},
                                                        {QStringLiteral("dialing"), Call::Phase::Dialing},  {QStringLiteral("alerting"), Call::Phase::Dialing},
                                                        {QStringLiteral("active"), Call::Phase::Active},    {QStringLiteral("held"), Call::Phase::Held}};
        const auto found = phases.constFind(state);
        return found == phases.cend() ? std::nullopt : std::optional(*found);
    }

    Telephony::Telephony(const QDBusConnection& bus, QObject* parent) : QObject(parent), m_bus(bus) {
        qDBusRegisterMetaType<Interfaces>();
        qDBusRegisterMetaType<Objects>();
    }

    void Telephony::start() {
        // The calls of a phone are announced by the phone's own object: any path of the service.
        m_bus.connect(kName, QString(), kObjects, QStringLiteral("InterfacesAdded"), this, SLOT(onAdded(QDBusMessage)));
        m_bus.connect(kName, QString(), kObjects, QStringLiteral("InterfacesRemoved"), this, SLOT(onRemoved(QDBusMessage)));
        m_bus.connect(kName, QString(), kProperties, QStringLiteral("PropertiesChanged"), this, SLOT(onProperties(QDBusMessage)));
        m_bus.connect(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"), QStringLiteral("NameOwnerChanged"),
                      {kName}, QString(), this, SLOT(onOwner(QString, QString, QString)));
        const QDBusReply<QString> owner = m_bus.interface()->serviceOwner(kName);
        if (owner.isValid() && !owner.value().isEmpty())
            onOwner(kName, {}, owner.value());
    }

    const Gateway* Telephony::gateway(const QString& path) const {
        const auto found = m_gateways.constFind(path);
        return found == m_gateways.cend() ? nullptr : &*found;
    }

    const Call* Telephony::call(const QString& path) const {
        const auto found = m_calls.constFind(path);
        return found == m_calls.cend() ? nullptr : &*found;
    }

    QList<Call> Telephony::calls(const QString& gateway) const {
        QList<Call> out;
        for (const Call& call : m_calls) {
            if (call.gateway == gateway)
                out.append(call);
        }
        std::sort(out.begin(), out.end(), [](const Call& a, const Call& b) { return a.path < b.path; });
        return out;
    }

    void Telephony::onOwner(const QString&, const QString&, const QString& now) {
        lost();
        m_owner = now;
        if (!now.isEmpty())
            readObjects(kRoot);
    }

    void Telephony::lost() {
        for (const QString& path : m_gateways.keys())
            forget(path);
    }

    void Telephony::readObjects(const QString& path) {
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(QDBusMessage::createMethodCall(m_owner, path, kObjects, QStringLiteral("GetManagedObjects"))), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, owner = m_owner] {
            watcher->deleteLater();
            const QDBusPendingReply<Objects> reply = *watcher;
            if (reply.isError() || owner != m_owner)
                return;
            const Objects objects = reply.value();
            for (auto it = objects.cbegin(); it != objects.cend(); ++it)
                take(it.key().path(), it.value());
        });
    }

    void Telephony::take(const QString& path, const Interfaces& interfaces) {
        if (gatewayOf(path).isEmpty())
            return;
        if (isCall(path)) {
            if (interfaces.contains(kCall))
                takeCall(path, interfaces.value(kCall));
        } else {
            takeGateway(path, interfaces);
        }
    }

    void Telephony::takeGateway(const QString& path, const Interfaces& interfaces) {
        const bool known = m_gateways.contains(path);
        Gateway    next  = m_gateways.value(path);
        next.path        = path;
        if (const QVariant address = interfaces.value(kGateway).value(QStringLiteral("Address")); address.isValid())
            next.address = address.toString().toUpper();
        const QVariantMap transport = interfaces.value(kTransport);
        if (const QVariant state = transport.value(QStringLiteral("State")); state.isValid())
            next.sound = state.toString() == QLatin1String("active") || state.toString() == QLatin1String("pending");
        // Ours from then on: an answer that left before refuse() did would bring the old value back.
        if (!known)
            next.refuses = transport.value(QStringLiteral("RejectSCO")).toBool();
        if (!isAddress(next.address) || (!known && m_gateways.size() >= kMaxGateways))
            return;
        m_gateways.insert(path, next);
        if (known) {
            emit gatewayChanged(path);
            return;
        }
        emit gatewayAdded(path);
        readObjects(path); // the calls it has already
    }

    void Telephony::takeCall(const QString& path, const QVariantMap& properties) {
        const QString gateway = gatewayOf(path);
        const bool    known   = m_calls.contains(path);
        if (!m_gateways.contains(gateway) || (!known && calls(gateway).size() >= kMaxCalls))
            return;
        Call next    = m_calls.value(path);
        next.path    = path;
        next.gateway = gateway;
        if (const QVariant state = properties.value(QStringLiteral("State")); state.isValid()) {
            const std::optional<Call::Phase> phase = phaseOf(state.toString());
            if (!phase)
                return forget(path);
            next.phase = *phase;
        } else if (!known) {
            return;
        }
        // Another machine's text (R12). "withheld": the caller hides its number.
        if (const QVariant number = properties.value(QStringLiteral("LineIdentification")); number.isValid())
            next.number = number.toString() == QLatin1String("withheld") ? QString() : cleanText(number.toString(), kMaxText);
        if (const QVariant name = properties.value(QStringLiteral("Name")); name.isValid())
            next.name = cleanText(name.toString(), kMaxText);
        m_calls.insert(path, next);
        emit callChanged(path);
    }

    void Telephony::forget(const QString& path) {
        if (isCall(path)) {
            if (m_calls.remove(path) > 0)
                emit callEnded(path, gatewayOf(path));
            return;
        }
        if (!m_gateways.contains(path))
            return;
        for (const Call& call : calls(path))
            forget(call.path);
        m_gateways.remove(path);
        emit gatewayRemoved(path);
    }

    void Telephony::onAdded(const QDBusMessage& message) {
        take(message.arguments().value(0).value<QDBusObjectPath>().path(), qdbus_cast<Interfaces>(message.arguments().value(1)));
    }

    void Telephony::onRemoved(const QDBusMessage& message) {
        const QString     path       = message.arguments().value(0).value<QDBusObjectPath>().path();
        const QStringList interfaces = message.arguments().value(1).toStringList();
        if (interfaces.contains(isCall(path) ? kCall : kGateway))
            forget(path);
    }

    void Telephony::onProperties(const QDBusMessage& message) {
        const QString     interface = message.arguments().value(0).toString();
        const QVariantMap changed   = qdbus_cast<QVariantMap>(message.arguments().value(1));
        if (interface == kCall ? m_calls.contains(message.path()) : m_gateways.contains(message.path()))
            take(message.path(), {{interface, changed}});
    }

    void Telephony::act(const QString& path, const QString& interface, const QString& method, const QVariantList& arguments, const Done& done) {
        QDBusMessage message = QDBusMessage::createMethodCall(m_owner, path, interface, method);
        message.setArguments(arguments);
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [watcher, done] {
            watcher->deleteLater();
            if (done)
                done(watcher->isError() ? watcher->error().name() : QString());
        });
    }

    void Telephony::refuse(const QString& gateway, bool refuses) {
        if (!m_gateways.contains(gateway) || m_gateways.value(gateway).refuses == refuses)
            return;
        m_gateways[gateway].refuses = refuses; // the service does not signal this one
        act(gateway, kProperties, QStringLiteral("Set"), {kTransport, QStringLiteral("RejectSCO"), QVariant::fromValue(QDBusVariant(refuses))}, {});
    }

    void Telephony::answer(const QString& call, Done done) { act(call, kCall, QStringLiteral("Answer"), {}, done); }
    void Telephony::hangUp(const QString& call, Done done) { act(call, kCall, QStringLiteral("Hangup"), {}, done); }
    void Telephony::holdAndAnswer(const QString& gateway, Done done) { act(gateway, kGateway, QStringLiteral("HoldAndAnswer"), {}, done); }
    void Telephony::swap(const QString& gateway, Done done) { act(gateway, kGateway, QStringLiteral("SwapCalls"), {}, done); }
    void Telephony::tone(const QString& gateway, QChar tone, Done done) { act(gateway, kGateway, QStringLiteral("SendTones"), {QString(tone)}, done); }
    void Telephony::bringSound(const QString& gateway, Done done) { act(gateway, kTransport, QStringLiteral("Activate"), {}, done); }

} // namespace gf::connect
