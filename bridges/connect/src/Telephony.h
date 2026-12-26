#pragma once

// The phones that take calls over Bluetooth, as PipeWire's Telephony service serves them on the session bus (org.pipewire.Telephony,
// README-Telephony.md of PipeWire 1.6): a gateway is a phone that is connected, with its calls and the state of their sound. Nothing here
// decides anything: Calls does.

#include <QDBusConnection>
#include <QDBusMessage>
#include <QHash>
#include <QObject>
#include <QVariantMap>

#include <functional>
#include <optional>

namespace gf::connect {

    struct Call {
        enum class Phase { Ringing, Waiting, Dialing, Active, Held };
        QString path;
        QString gateway; // its phone's path
        QString number;  // what the phone says, cleaned; "" when it says none
        QString name;
        Phase   phase = Phase::Ringing;
    };
    // A state of PipeWire's; nullopt for "disconnected" and for a word it does not know.
    std::optional<Call::Phase> phaseOf(const QString& state);

    struct Gateway {
        QString path;
        QString address; // "AA:BB:CC:DD:EE:FF"
        bool    sound   = false; // the call's sound goes through this computer, or is about to
        bool    refuses = false; // RejectSCO: the phone may not bring the sound here
    };

    class Telephony : public QObject {
        Q_OBJECT

      public:
        // "" when it was done, else the error's name.
        using Done = std::function<void(const QString& error)>;

        explicit Telephony(const QDBusConnection& bus, QObject* parent = nullptr);
        void start();

        QList<Gateway> gateways() const { return m_gateways.values(); }
        const Gateway* gateway(const QString& path) const;
        QList<Call>    calls(const QString& gateway) const;
        const Call*    call(const QString& path) const;

        // Whether the phone may bring a call's sound here by itself.
        void refuse(const QString& gateway, bool refuses);
        void answer(const QString& call, Done done);
        void hangUp(const QString& call, Done done);
        // The one that waits is answered and the other put on hold; the two change places.
        void holdAndAnswer(const QString& gateway, Done done);
        void swap(const QString& gateway, Done done);
        void tone(const QString& gateway, QChar tone, Done done);
        // Brings the sound of the call here.
        void bringSound(const QString& gateway, Done done);

        static constexpr int kMaxGateways = 8;
        static constexpr int kMaxCalls    = 8; // of one phone

      signals:
        void gatewayAdded(const QString& path);
        void gatewayChanged(const QString& path);
        void gatewayRemoved(const QString& path);
        // Also when it changed.
        void callChanged(const QString& path);
        void callEnded(const QString& path, const QString& gateway);

      private slots:
        void onOwner(const QString& name, const QString& before, const QString& now);
        void onAdded(const QDBusMessage& message);
        void onRemoved(const QDBusMessage& message);
        void onProperties(const QDBusMessage& message);

      private:
        using Interfaces = QMap<QString, QVariantMap>;
        void readObjects(const QString& path);
        void take(const QString& path, const Interfaces& interfaces);
        void takeGateway(const QString& path, const Interfaces& interfaces);
        void takeCall(const QString& path, const QVariantMap& properties);
        void forget(const QString& path);
        void lost();
        void act(const QString& path, const QString& interface, const QString& method, const QVariantList& arguments, const Done& done);

        QDBusConnection         m_bus;
        QString                 m_owner;
        QHash<QString, Gateway> m_gateways;
        QHash<QString, Call>    m_calls;
    };

} // namespace gf::connect
