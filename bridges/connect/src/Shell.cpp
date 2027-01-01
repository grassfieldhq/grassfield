#include "Shell.h"

#include "DBusCast.h"

#include <QDBusArgument>
#include <QDBusPendingCallWatcher>
#include <QJsonArray>
#include <QUrl>

namespace gf::connect {

    namespace {
        const QString kPortal        = QStringLiteral("org.freedesktop.portal.Desktop");
        const QString kPortalPath    = QStringLiteral("/org/freedesktop/portal/desktop");
        const QString kPortalRequest = QStringLiteral("org.freedesktop.portal.Request");
        constexpr int kMaxHost       = 253; // a DNS name's
    }

    Shell::Shell(const QDBusConnection& bus, Engine& engine, ShellLink& link, Activities& activities, Transfers& transfers, Sender& sender, Notices& notices, Calls& calls,
                 Sessions& sessions, Texts& texts, PhoneTexts& phoneTexts, QObject* parent)
        : QObject(parent), m_bus(bus), m_engine(engine), m_notices(notices), m_link(link), m_activities(activities), m_transfers(transfers), m_sender(sender), m_calls(calls), m_sessions(sessions), m_texts(texts), m_phoneTexts(phoneTexts) {
        m_state.setSingleShot(true);
        m_state.setInterval(kStateMs);
        connect(&m_state, &QTimer::timeout, this, &Shell::sendState);
        connect(&m_engine, &Engine::changed, this, [this] {
            if (!m_state.isActive())
                m_state.start();
        });
        connect(&m_calls, &Calls::changed, this, [this] {
            if (!m_state.isActive())
                m_state.start();
        });
        connect(&m_activities, &Activities::message, this, [this](const QJsonObject& line) {
            if (m_hello)
                m_link.send(line);
        });
        connect(&m_link, &ShellLink::requested, this, &Shell::take);
        // Without a shell nobody says that the session is unlocked.
        connect(&m_link, &ShellLink::left, this, [this] {
            m_hello = false;
            m_sessions.setShell(false);
            m_engine.setUnlocked(false);
        });
        // What left or was coming, and did not go to its end: the capsule goes at once, so a notice says it.
        connect(&m_transfers, &Transfers::broke, this, [this](const QString& device, const QString& name, bool incoming, const QString& why) {
            if (incoming && m_sessions.awaits(device))
                return;
            const QString title = incoming ? (name.isEmpty() ? tr("Not everything arrived") : tr("Not everything arrived from “%1”").arg(name))
                                           : (name.isEmpty() ? tr("The files were not sent") : tr("The files were not sent to “%1”").arg(name));
            m_notices.say(title, why);
        });
        connect(&m_sessions, &Sessions::windowsWanted, this, [this](const QString& id) { m_link.send({{QStringLiteral("type"), QStringLiteral("windows")}, {QStringLiteral("id"), id}}); });
        connect(&m_sessions, &Sessions::listed, this, &Shell::sendSession);
        connect(&m_sessions, &Sessions::opened, this, &Shell::sendOpening);
    }

    Engine::Done Shell::answer(int seq) {
        return [this, seq](const QString& error) {
            if (seq > 0)
                m_link.send({{QStringLiteral("type"), QStringLiteral("answer")}, {QStringLiteral("seq"), seq}, {QStringLiteral("error"), error}});
        };
    }

    void Shell::take(const ShellRequest& request) {
        using Kind = ShellRequest::Kind;
        if (request.kind == Kind::Hello) {
            m_hello = true;
            m_told  = {};
            m_sessions.setShell(true);
            sendState();
            m_activities.replay();
            return;
        }
        if (!m_hello)
            return;
        switch (request.kind) {
            case Kind::Hello: break;
            case Kind::Lock:
                m_engine.setAuthorizing(request.authorizing);
                m_engine.setUnlocked(!request.locked);
                break;
            case Kind::Changed: m_engine.clipboardChanged(); break;
            case Kind::Copied:
                // What a device sent is on the clipboard through the engine: sent on, it would come back and could replace a newer copy.
                if (request.pid <= 0 || request.pid != m_engine.pid())
                    m_engine.sendClipboardToAll();
                break;
            case Kind::Ring: m_engine.ring(request.device, answer(request.seq)); break;
            case Kind::SendClipboard: m_engine.sendClipboard(request.device, answer(request.seq)); break;
            case Kind::ChooseFiles: choose(request.device); break;
            case Kind::SendFiles: m_sender.send(request.device, request.paths, answer(request.seq)); break;
            case Kind::Continue: m_sessions.continueOn(request.device, request.window, answer(request.seq)); break;
            case Kind::Page:
                if (request.url.isEmpty()) {
                    answer(request.seq)(QStringLiteral("address"));
                    break;
                }
                m_engine.sharePage(request.device, request.url, [this, device = request.device, answered = answer(request.seq)](const QString& error) {
                    const Device* to = m_engine.device(device);
                    if (!error.isEmpty() && to)
                        m_notices.say(tr("The page was not sent to “%1”").arg(to->name), to->reachable ? tr("It did not take it.") : tr("It is not connected."));
                    answered(error);
                });
                break;
            case Kind::People:
                m_link.send({{QStringLiteral("type"), QStringLiteral("people")}, {QStringLiteral("seq"), request.seq}, {QStringLiteral("people"), m_engine.unlocked() ? m_calls.calleesFor(request.words) : QJsonArray()}});
                break;
            case Kind::Call:
                if (m_engine.unlocked())
                    m_calls.place(request.phone, request.words, answer(request.seq));
                else
                    answer(request.seq)(QStringLiteral("unknown"));
                break;
            case Kind::Contacts: m_link.send(contactsFor(request.seq, request.words)); break;
            case Kind::Write:
                if (!m_engine.unlocked())
                    answer(request.seq)(QStringLiteral("unknown"));
                else if (PhoneTexts::isOne(request.device))
                    m_phoneTexts.write(request.device, {request.words}, request.text, answer(request.seq));
                else
                    // (the engine of this computer has it: the phone has said nothing yet)
                    m_texts.write(request.device, {request.words}, request.text, [done = answer(request.seq)](const QString& error) { done(error.isEmpty() ? QStringLiteral("given") : error); });
                break;
            case Kind::AskSession: m_sessions.ask(request.device, answer(request.seq)); break;
            case Kind::Take: m_sessions.take(request.device, request.id, request.items); break;
            case Kind::Windows: m_sessions.windows(request.id, request.desktops); break;
            case Kind::Action: {
                const QString key = m_activities.keyOf(request.id);
                if (!key.isEmpty() && !m_calls.act(key, request.action) && request.action == QLatin1String("stop")) {
                    m_transfers.stop(key);
                    m_sender.stop(key);
                }
                break;
            }
        }
    }

    QJsonObject Shell::contactsFor(int seq, const QString& words) {
        // Those whose own words these are come first, of all the phones: "Ana" before "Anabel", and never left out for them.
        QJsonArray whole, begun;
        int        phones = 0;
        const auto look   = [&](const QString& id, const QString& phone, const QJsonArray& people) {
            QStringList taken;
            ++phones;
            // Twice, so that a number known under two names goes by the one that was said.
            for (QJsonArray* to : {&whole, &begun}) {
                for (const QJsonValue& value : people) {
                    const QString name = value.toObject().value(QStringLiteral("name")).toString(), number = value.toObject().value(QStringLiteral("number")).toString();
                    if (to->size() > Calls::kMaxCallees || !(to == &whole ? isNamed(words, name) : goesWith(words, name, number)) ||
                        std::any_of(taken.cbegin(), taken.cend(), [&number](const QString& n) { return sameNumber(n, number); }))
                        continue;
                    taken.append(number);
                    to->append(QJsonObject{{QStringLiteral("name"), name}, {QStringLiteral("number"), number}, {QStringLiteral("device"), id}, {QStringLiteral("phone"), phone}});
                }
            }
        };
        if (m_engine.unlocked()) {
            for (const Device& device : m_engine.devices()) {
                if (m_engine.may(device.id, QStringLiteral("messages")))
                    look(device.id, device.name, m_texts.people(device.id));
            }
            const QMap<QString, QString> own = m_phoneTexts.phones();
            for (auto phone = own.cbegin(); phone != own.cend(); ++phone)
                look(phone.key(), *phone, m_phoneTexts.people(phone.key()));
        }
        QJsonArray out = whole;
        for (const QJsonValue& person : std::as_const(begun))
            out.append(person);
        const bool more = out.size() > Calls::kMaxCallees;
        while (out.size() > Calls::kMaxCallees)
            out.removeLast();
        return {{QStringLiteral("type"), QStringLiteral("contacts")}, {QStringLiteral("seq"), seq}, {QStringLiteral("phones"), phones}, {QStringLiteral("people"), out}, {QStringLiteral("more"), more}};
    }

    void Shell::sendState() {
        if (!m_hello)
            return;
        const Permission& files = *permission(QStringLiteral("files"));
        QJsonArray        devices;
        for (const Device& device : m_engine.devices()) {
            if (device.pairing != Pairing::Paired)
                continue;
            QJsonArray can;
            if (device.supported.contains(QStringLiteral("kdeconnect_findmyphone")))
                can.append(QStringLiteral("ring"));
            if (device.granted.contains(QStringLiteral("clipboard")) && device.supported.contains(QStringLiteral("kdeconnect_clipboard")))
                can.append(QStringLiteral("clipboard"));
            if (device.granted.contains(files.id) && usable(device.supported).contains(files.id))
                can.append(QStringLiteral("files"));
            if (device.supported.contains(kPeerPlugin) && device.granted.contains(files.id))
                can.append(QStringLiteral("session"));
            // A phone's messages and its own files, in the apps that show them (lot C6).
            for (const QString& id : {QStringLiteral("messages"), QStringLiteral("browse")})
                if (allowed(device.plugins, *permission(id)) && usable(device.supported).contains(id))
                    can.append(id);
            devices.append(QJsonObject{{QStringLiteral("id"), device.id},
                                       {QStringLiteral("name"), device.name},
                                       {QStringLiteral("kind"), device.kind},
                                       {QStringLiteral("reachable"), device.reachable},
                                       {QStringLiteral("battery"), device.battery},
                                       {QStringLiteral("charging"), device.charging},
                                       {QStringLiteral("can"), can}});
        }
        QJsonArray callers;
        for (const Calls::Phone& phone : m_calls.callers())
            callers.append(QJsonObject{{QStringLiteral("phone"), phone.address}, {QStringLiteral("name"), phone.name}, {QStringLiteral("contacts"), phone.contacts}});
        const QJsonObject state{{QStringLiteral("type"), QStringLiteral("state")}, {QStringLiteral("v"), QStringLiteral("connect/1")}, {QStringLiteral("devices"), devices}, {QStringLiteral("callers"), callers}};
        if (state == m_told)
            return;
        m_told = state;
        m_link.send(state);
    }

    void Shell::sendSession(const QString& device, const QString& id, const QList<ItemDesktop>& desktops) {
        if (!m_hello)
            return;
        static const QStringList standings{QStringLiteral("here"), QStringLiteral("copy"), QStringLiteral("absent")};
        QJsonArray               list;
        for (const ItemDesktop& desktop : desktops) {
            QJsonArray items;
            for (const Item& item : desktop.items)
                items.append(QJsonObject{{QStringLiteral("app"), item.app},
                                         {QStringLiteral("name"), item.name},
                                         {QStringLiteral("title"), item.title},
                                         {QStringLiteral("kind"), kindName(item.kind)},
                                         // Where a page is, whatever its title says; nothing for the rest.
                                         {QStringLiteral("host"), item.kind == Item::Kind::Url ? QUrl(item.url).host(QUrl::FullyEncoded).left(kMaxHost) : QString()},
                                         {QStringLiteral("size"), item.size},
                                         {QStringLiteral("standing"), standings.at(int(m_sessions.standing(item)))}});
            list.append(QJsonObject{{QStringLiteral("name"), desktop.name}, {QStringLiteral("items"), items}});
        }
        m_link.send({{QStringLiteral("type"), QStringLiteral("session")}, {QStringLiteral("device"), device}, {QStringLiteral("id"), id}, {QStringLiteral("desktops"), list}});
    }

    void Shell::sendOpening(const Opening& opening) {
        if (!m_hello)
            return;
        m_link.send({{QStringLiteral("type"), QStringLiteral("open")},
                     {QStringLiteral("device"), opening.device},
                     {QStringLiteral("id"), opening.id},
                     {QStringLiteral("item"), opening.index},
                     {QStringLiteral("kind"), kindName(opening.item.kind)},
                     {QStringLiteral("app"), opening.item.app},
                     {QStringLiteral("path"), opening.path},
                     {QStringLiteral("url"), opening.item.url},
                     {QStringLiteral("page"), opening.item.page},
                     {QStringLiteral("safe"), opening.safe}});
    }

    void Shell::choose(const QString& device) {
        const Device* to = m_engine.device(device);
        if (!to || !to->reachable)
            return;
        // The answer comes as a signal of a request whose path is known before the call (the portal's documentation).
        const QString token = QStringLiteral("grassfield_connect_%1").arg(++m_requests);
        const QString path  = QStringLiteral("/org/freedesktop/portal/desktop/request/%1/%2").arg(m_bus.baseService().mid(1).replace(QLatin1Char('.'), QLatin1Char('_')), token);
        m_choosing.insert(path, device);
        m_bus.connect(kPortal, path, kPortalRequest, QStringLiteral("Response"), this, SLOT(onChosen(QDBusMessage)));
        QDBusMessage message = QDBusMessage::createMethodCall(kPortal, kPortalPath, QStringLiteral("org.freedesktop.portal.FileChooser"), QStringLiteral("OpenFile"));
        message.setArguments({QString(), tr("Send to “%1”").arg(to->name),
                              QVariantMap{{QStringLiteral("handle_token"), token}, {QStringLiteral("multiple"), true}, {QStringLiteral("accept_label"), tr("Send")}}});
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, path](QDBusPendingCallWatcher* done) {
            done->deleteLater();
            if (done->isError())
                m_choosing.remove(path);
        });
    }

    void Shell::onChosen(const QDBusMessage& message) {
        const QString device = m_choosing.take(message.path());
        m_bus.disconnect(kPortal, message.path(), kPortalRequest, QStringLiteral("Response"), this, SLOT(onChosen(QDBusMessage)));
        if (device.isEmpty() || message.arguments().value(0).toUInt() != 0)
            return;
        QStringList paths;
        for (const QString& uri : wire::mapOf(message.arguments().value(1)).value(QStringLiteral("uris")).toStringList())
            paths.append(QUrl(uri).toLocalFile());
        // Quick Settings closed for the chooser: only a notice can say that they did not leave.
        m_sender.send(device, paths, [this, device](const QString& error) {
            const Device* to = m_engine.device(device);
            if (!error.isEmpty() && to)
                m_notices.say(tr("The files were not sent to “%1”").arg(to->name), to->reachable ? tr("It did not take them.") : tr("It is not connected."));
        });
    }

} // namespace gf::connect
