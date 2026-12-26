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

    Service::Service(Engine& engine, Notices& notices, Sender& sender, Calls& calls, PhoneAlerts& alerts, Sessions& sessions, QObject* parent)
        : QObject(parent), m_engine(engine), m_notices(notices), m_sender(sender), m_calls(calls), m_alerts(alerts) {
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
                m_calls.announced(device->name, number, name);
        });
        const auto phones = [this] {
            if (!m_changed.isActive())
                m_changed.start();
        };
        connect(&m_calls, &Calls::changed, this, phones);
        connect(&m_alerts, &PhoneAlerts::changed, this, phones);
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

    QString Service::State() const {
        QJsonArray devices;
        for (const Device& device : m_engine.devices())
            devices.append(toJson(device));
        QJsonArray phones;
        for (const Calls::Phone& phone : m_calls.phones())
            phones.append(QJsonObject{{QStringLiteral("address"), phone.address}, {QStringLiteral("name"), phone.name}, {QStringLiteral("calls"), phone.allowed}});
        static const QStringList states{QStringLiteral("away"), QStringLiteral("waiting"), QStringLiteral("live")};
        QJsonArray               alerting;
        for (const PhoneAlerts::Phone& phone : m_alerts.phones())
            alerting.append(QJsonObject{{QStringLiteral("address"), phone.address}, {QStringLiteral("name"), phone.name}, {QStringLiteral("on"), phone.allowed}, {QStringLiteral("state"), states.at(int(phone.state))}});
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

    // The engine's own notice is silenced (kdeconnect.notifyrc): it comes under the engine's name.
    void Service::watchBatteries() {
        for (const Device& device : m_engine.devices()) {
            if (device.pairing != Pairing::Paired || device.battery < 0)
                continue;
            if (device.battery > kBatteryLow || device.charging) {
                m_low.remove(device.id);
            } else if (!m_low.contains(device.id)) {
                m_low.insert(device.id);
                m_notices.say(tr("“%1” is low on battery").arg(device.name), tr("%1 % left.").arg(device.battery));
            }
        }
    }

    void Service::refuse(const char* error) { sendErrorReply(QStringLiteral("org.grassfield.Connect1.Error.Invalid"), QLatin1String(error)); }

    void Service::Refresh() { m_engine.refresh(); }

    void Service::RequestPairing(const QString& device) { m_engine.requestPairing(device, answer()); }

    void Service::AnswerPairing(const QString& device, bool accept) { m_engine.answerPairing(device, accept, answer()); }

    void Service::Unpair(const QString& device) { m_engine.unpair(device, answer()); }

    void Service::SetPermission(const QString& device, const QString& permission, bool on) { m_engine.setPermission(device, permission, on, answer()); }

    void Service::SetCalls(const QString& address, bool on) { answer()(m_calls.setAllowed(address, on)); }

    void Service::SetAlerts(const QString& address, bool on) { answer()(m_alerts.setAllowed(address, on)); }

    void Service::InvitePhone(bool on) { m_alerts.invite(on); }

    void Service::Ring(const QString& device) { m_engine.ring(device, answer()); }

    void Service::SendFiles(const QString& device, const QStringList& paths) { m_sender.send(device, paths, answer()); }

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
