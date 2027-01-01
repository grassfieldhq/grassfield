#include "Service.h"

#include <QDBusConnection>
#include <QHostAddress>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>

namespace gf::connect {

    bool isAddress(const QString& address) {
        // Qt also reads the short forms ("192.168.1" is 192.168.0.1 to it): four numbers, or it is a typing mistake.
        static const QRegularExpression digitsAndDots(QRegularExpression::anchoredPattern(QStringLiteral("[0-9.]*")));
        if (digitsAndDots.match(address).hasMatch() && address.count(QLatin1Char('.')) != 3)
            return false;
        QHostAddress ip;
        if (ip.setAddress(address))
            return ip.scopeId().isEmpty() && !ip.isLoopback() && !ip.isMulticast() && !ip.isBroadcast() && ip != QHostAddress(QHostAddress::AnyIPv4)
                && ip != QHostAddress(QHostAddress::AnyIPv6);
        // A host name (RFC 1123); digits and dots alone are a mistyped address.
        static const QRegularExpression name(QRegularExpression::anchoredPattern(QStringLiteral("(?=.{1,253}$)(?=.*[A-Za-z])[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*")));
        return name.match(address).hasMatch();
    }

    Service::Service(Engine& engine, Notices& notices, Sender& sender, Calls& calls, PhoneAlerts& alerts, Sessions& sessions, Folders& folders,
                     Texts& texts, PhoneTexts& phoneTexts, SharedInput& input, QObject* parent)
        : QObject(parent), m_engine(engine), m_notices(notices), m_sender(sender), m_calls(calls), m_alerts(alerts), m_folders(folders), m_texts(texts), m_phoneTexts(phoneTexts), m_input(input) {
        m_changed.setSingleShot(true);
        m_changed.setInterval(kChangedMs);
        connect(&m_changed, &QTimer::timeout, this, &Service::Changed);
        connect(&m_engine, &Engine::changed, this, [this] {
            watchBatteries();
            if (!m_changed.isActive())
                m_changed.start();
        });
        connect(&m_engine, &Engine::callAnnounced, this, [this](const QString& id, const QString& number, const QString& name) {
            if (const Device* device = m_engine.device(id))
                m_calls.announced(device->ownName, number, name); // as Bluetooth knows it
        });
        const auto phones = [this] {
            if (!m_changed.isActive())
                m_changed.start();
        };
        connect(&m_calls, &Calls::changed, this, phones);
        connect(&m_alerts, &PhoneAlerts::changed, this, phones);
        connect(&m_folders, &Folders::changed, this, phones);
        connect(&m_input, &SharedInput::changed, this, phones);
        m_messages.setSingleShot(true);
        m_messages.setInterval(kChangedMs);
        connect(&m_messages, &QTimer::timeout, this, [this] {
            const auto written = std::exchange(m_written, {});
            for (const auto& [device, thread] : written)
                emit MessagesChanged(device, thread);
        });
        connect(&m_texts, &Texts::changed, this, &Service::written);
        connect(&m_phoneTexts, &PhoneTexts::changed, this, &Service::written);
        connect(&m_engine, &Engine::pairingAsked, this, [this](const QString& id) {
            if (const Device* device = m_engine.device(id))
                m_notices.pairingAsked(id, device->name);
        });
        connect(&m_engine, &Engine::pairingEnded, &m_notices, &Notices::pairingEnded);
        connect(&m_engine, &Engine::fileReceived, this, [this, &sessions](const QString& id, const QString& path) {
            if (const Device* device = m_engine.device(id); device && !sessions.arrived(id, path))
                m_notices.fileReceived(id, device->name, path);
        });
    }

    void Service::written(const QString& device, qint64 thread) {
        m_written.insert({device, thread});
        if (!m_messages.isActive())
            m_messages.start();
    }

    QString Service::State() const {
        QJsonArray devices;
        QStringList impossible;
        for (const char* permission : {"control", "input"}) {
            if (!m_input.possible(QLatin1String(permission)))
                impossible.append(QLatin1String(permission));
        }
        static const QStringList links{QStringLiteral("none"), QStringLiteral("away"), QStringLiteral("opening"), QStringLiteral("closed"), QStringLiteral("open")}; // CallLink::State
        static const QStringList open{QStringLiteral("closed"), QStringLiteral("opening"), QStringLiteral("open")};
        for (const Device& device : m_engine.devices()) {
            QJsonObject one = toJson(device, impossible);
            QJsonArray  folders;
            for (const Folders::Folder& folder : m_folders.folders(device.id))
                folders.append(QJsonObject{{QStringLiteral("name"), folder.name}, {QStringLiteral("path"), folder.path}});
            one.insert(QStringLiteral("files"), QJsonObject{{QStringLiteral("state"), open.at(int(m_folders.state(device.id)))}, {QStringLiteral("folders"), folders}});
            one.insert(QStringLiteral("caller"), callerOf(device.ownName));
            devices.append(one);
        }
        QJsonArray phones;
        for (const Calls::Phone& phone : m_calls.phones())
            phones.append(QJsonObject{{QStringLiteral("address"), phone.address}, {QStringLiteral("name"), phone.name}, {QStringLiteral("calls"), phone.allowed}, {QStringLiteral("link"), links.at(int(phone.link))},
                                      {QStringLiteral("names"), phone.names}});
        static const QStringList states{QStringLiteral("away"), QStringLiteral("waiting"), QStringLiteral("live")};
        static const QStringList reading{QStringLiteral("away"), QStringLiteral("waiting"), QStringLiteral("refused"), QStringLiteral("ready")};
        QJsonArray               alerting;
        for (const PhoneAlerts::Phone& phone : m_alerts.phones())
            alerting.append(QJsonObject{{QStringLiteral("address"), phone.address}, {QStringLiteral("name"), phone.name}, {QStringLiteral("connected"), phone.connected},
                                        {QStringLiteral("on"), phone.allowed}, {QStringLiteral("state"), states.at(int(phone.state))},
                                        {QStringLiteral("messages"), m_phoneTexts.allowed(phone.address)}, {QStringLiteral("messagesState"), reading.at(int(m_phoneTexts.state(phone.address)))},
                                        {QStringLiteral("caller"), callerOf(phone.name, phone.address)}});
        const QJsonObject alerts{{QStringLiteral("available"), m_alerts.available()}, {QStringLiteral("name"), m_alerts.here()}, {QStringLiteral("inviting"), m_alerts.inviting()}, {QStringLiteral("phones"), alerting}};
        const QJsonObject state{{QStringLiteral("version"), 1},
                                {QStringLiteral("engine"), m_engine.running()},
                                {QStringLiteral("name"), m_engine.computerName()},
                                {QStringLiteral("addresses"), QJsonArray::fromStringList(m_engine.addresses())},
                                {QStringLiteral("devices"), devices},
                                {QStringLiteral("phones"), phones},
                                {QStringLiteral("alerts"), alerts}};
        return QString::fromUtf8(QJsonDocument(state).toJson(QJsonDocument::Compact));
    }

    Engine::Done Service::answer() {
        setDelayedReply(true);
        return [bus = connection(), call = message()](const QString& error) {
            const QString kind = error == QLatin1String("unknown") ? QStringLiteral("Unknown") : error == QLatin1String("invalid") ? QStringLiteral("Invalid") : QStringLiteral("Failed");
            bus.send(error.isEmpty() ? call.createReply() : call.createErrorReply(QStringLiteral("org.grassfield.Connect1.Error.") + kind, error));
        };
    }

    std::function<void(const QString& error, const QString& path)> Service::answerPath() {
        return [done = answer(), bus = connection(), call = message()](const QString& error, const QString& path) {
            if (error.isEmpty())
                bus.send(call.createReply(path));
            else
                done(error);
        };
    }

    // The engine's own notice is silenced (kdeconnect.notifyrc): it comes under the engine's name.
    void Service::watchBatteries() {
        for (const Device& device : m_engine.devices()) {
            if (device.pairing != Pairing::Paired || device.battery < 0)
                continue;
            if (device.battery > kBatteryLow || device.charging) {
                m_low.remove(device.id);
            } else if (!m_low.contains(device.id)) {
                m_low.insert(device.id);
                m_notices.say(tr("“%1” is low on battery").arg(device.name), tr("%1% left.").arg(device.battery));
            }
        }
    }

    void Service::refuse(const char* error) { sendErrorReply(QStringLiteral("org.grassfield.Connect1.Error.Invalid"), QLatin1String(error)); }

    void Service::Refresh() { m_engine.refresh(); }

    void Service::RequestPairing(const QString& device) { m_engine.requestPairing(device, answer()); }

    void Service::AnswerPairing(const QString& device, bool accept, const QString& code) { m_engine.answerPairing(device, accept, code, answer()); }

    void Service::Unpair(const QString& device) { m_engine.unpair(device, answer()); }

    void Service::SetPermission(const QString& device, const QString& permission, bool on) { m_engine.setPermission(device, permission, on, answer()); }

    void Service::SetCalls(const QString& address, bool on) { answer()(m_calls.setAllowed(address, on)); }

    void Service::SetAlerts(const QString& address, bool on) { answer()(m_alerts.setAllowed(address, on)); }

    void Service::SetTexts(const QString& address, bool on) { answer()(m_alerts.setTexts(address, on)); }

    void Service::InvitePhone(bool on) { m_alerts.invite(on); }

    void Service::Ring(const QString& device) { m_engine.ring(device, answer()); }

    void Service::SendFiles(const QString& device, const QStringList& paths) { m_sender.send(device, paths, answer()); }

    void Service::SetEdge(const QString& device, const QString& edge) { m_engine.setEdge(device, edge, answer()); }

    QString Service::OpenFiles(const QString& device) {
        m_folders.open(device, [this, device, done = answerPath()](const QString& error) {
            const QList<Folders::Folder> folders = m_folders.folders(device);
            done(error.isEmpty() && folders.isEmpty() ? QStringLiteral("failed") : error, folders.isEmpty() ? QString() : folders.first().path);
        });
        return {};
    }

    void Service::CloseFiles(const QString& device) { m_folders.close(device, answer()); }

    // An iPhone goes by its Bluetooth address, the others by the engine's identifiers: one never looks like the other.
    QString Service::Conversations(const QString& device) {
        return QString::fromUtf8(QJsonDocument(PhoneTexts::isOne(device) ? m_phoneTexts.conversations(device) : m_texts.conversations(device)).toJson(QJsonDocument::Compact));
    }

    QString Service::Conversation(const QString& device, qlonglong thread, int count) {
        return QString::fromUtf8(
            QJsonDocument(PhoneTexts::isOne(device) ? m_phoneTexts.conversation(device, thread, count) : m_texts.conversation(device, thread, count)).toJson(QJsonDocument::Compact));
    }

    QString Service::People(const QString& device) {
        return QString::fromUtf8(QJsonDocument(PhoneTexts::isOne(device) ? m_phoneTexts.people(device) : m_texts.people(device)).toJson(QJsonDocument::Compact));
    }

    // Messages shows by itself what the phone never gave back (docs/specs/messages.md MS-7): for it, a phone that says nothing is no error.
    static std::function<void(const QString&)> orSilence(const std::function<void(const QString&)>& done) {
        return [done](const QString& error) { done(error == PhoneTexts::kUnconfirmed ? QString() : error); };
    }

    void Service::Answer(const QString& device, qlonglong thread, const QString& text) {
        if (PhoneTexts::isOne(device))
            m_phoneTexts.answer(device, thread, text, orSilence(answer()));
        else
            m_texts.answer(device, thread, text, answer());
    }

    void Service::WriteTo(const QString& device, const QStringList& numbers, const QString& text) {
        if (PhoneTexts::isOne(device))
            m_phoneTexts.write(device, numbers, text, orSilence(answer()));
        else
            m_texts.write(device, numbers, text, answer());
    }

    QString Service::Callees(const QString& words) {
        return QString::fromUtf8(QJsonDocument(m_engine.unlocked() ? m_calls.calleesFor(words) : QJsonArray()).toJson(QJsonDocument::Compact));
    }

    void Service::Call(const QString& phone, const QString& number) {
        if (m_engine.unlocked())
            m_calls.place(phone, number, answer());
        else
            answer()(QStringLiteral("unknown"));
    }

    QString Service::callerOf(const QString& name, const QString& address) const {
        QList<Calls::Phone> own = m_calls.phones();
        const auto          is  = [&](const Calls::Phone& p) { return address.isEmpty() ? p.name == name : p.address == address; };
        // The network gives no Bluetooth address: the phone of this name, else the only one there is. Never another person's line: two of the same
        // name are none, and so is one whose calls stay on it.
        if (!address.isEmpty() || own.size() != 1)
            own.removeIf([&](const Calls::Phone& p) { return !is(p); });
        return own.size() == 1 && own.first().allowed && own.first().link == CallLink::State::Open ? own.first().address : QString();
    }

    QString Service::MessageFile(const QString& device, qlonglong part, const QString& file) {
        m_texts.file(device, part, file, answerPath());
        return {};
    }

    void Service::AddAddress(const QString& address) {
        const QStringList now = m_engine.addresses();
        if (!isAddress(address) || now.size() >= kMaxAddresses)
            return refuse("not an address, or too many");
        if (!now.contains(address))
            m_engine.setAddresses(now + QStringList{address}, answer());
    }

    void Service::RemoveAddress(const QString& address) {
        QStringList now = m_engine.addresses();
        if (now.removeAll(address) > 0)
            m_engine.setAddresses(now, answer());
    }

} // namespace gf::connect
