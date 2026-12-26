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

    Service::Service(Engine& engine, Notices& notices, QObject* parent) : QObject(parent), m_engine(engine), m_notices(notices) {
        m_changed.setSingleShot(true);
        m_changed.setInterval(kChangedMs);
        connect(&m_changed, &QTimer::timeout, this, &Service::Changed);
        connect(&m_engine, &Engine::changed, this, [this] {
            if (!m_changed.isActive())
                m_changed.start();
        });
        connect(&m_engine, &Engine::pairingAsked, this, [this](const QString& id) {
            if (const Device* device = m_engine.device(id))
                m_notices.pairingAsked(id, device->name);
        });
        connect(&m_engine, &Engine::pairingEnded, &m_notices, &Notices::pairingEnded);
        connect(&m_engine, &Engine::fileReceived, this, [this](const QString& id, const QString& path) {
            if (const Device* device = m_engine.device(id))
                m_notices.fileReceived(id, device->name, path);
        });
    }

    QString Service::State() const {
        QJsonArray devices;
        for (const Device& device : m_engine.devices())
            devices.append(toJson(device));
        const QJsonObject state{{QStringLiteral("version"), 1},
                                {QStringLiteral("engine"), m_engine.running()},
                                {QStringLiteral("name"), m_engine.computerName()},
                                {QStringLiteral("addresses"), QJsonArray::fromStringList(m_engine.addresses())},
                                {QStringLiteral("devices"), devices}};
        return QString::fromUtf8(QJsonDocument(state).toJson(QJsonDocument::Compact));
    }

    Engine::Done Service::answer() {
        setDelayedReply(true);
        return [bus = connection(), call = message()](const QString& error) {
            if (error.isEmpty())
                bus.send(call.createReply());
            else
                bus.send(call.createErrorReply(QStringLiteral("org.grassfield.Connect1.Error.") + (error == QLatin1String("unknown") ? QStringLiteral("Unknown") : QStringLiteral("Failed")), error));
        };
    }

    void Service::refuse(const char* error) { sendErrorReply(QStringLiteral("org.grassfield.Connect1.Error.Invalid"), QLatin1String(error)); }

    void Service::Refresh() { m_engine.refresh(); }

    void Service::RequestPairing(const QString& device) { m_engine.requestPairing(device, answer()); }

    void Service::AnswerPairing(const QString& device, bool accept) { m_engine.answerPairing(device, accept, answer()); }

    void Service::Unpair(const QString& device) { m_engine.unpair(device, answer()); }

    void Service::SetPermission(const QString& device, const QString& permission, bool on) { m_engine.setPermission(device, permission, on, answer()); }

    void Service::Ring(const QString& device) { m_engine.ring(device, answer()); }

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
