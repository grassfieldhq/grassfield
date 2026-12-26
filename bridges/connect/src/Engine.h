#pragma once

// The engine's side of the session bus (ADR-0093 D1): the devices it knows, kept up to date from its signals, and the few calls
// Grassfield makes. Never starts the engine by calling it: its unit does (grassfield-connect-engine.service), with the
// environment that keeps its own pairing question and its opening of files away.

#include "Device.h"
#include "EngineConfig.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QHash>
#include <QObject>
#include <QSet>

#include <functional>

namespace gf::connect {

    class Engine : public QObject {
        Q_OBJECT

      public:
        // "" when it was done, else what stopped it: "unknown" (no such device, or not in that state), "failed" (the engine
        // refused or did not answer).
        using Done = std::function<void(const QString& error)>;

        Engine(const QDBusConnection& bus, const EngineConfig& config, QObject* parent = nullptr);

        // Follows the engine from now on. Call it after the policy was written for the devices paired already.
        void start();

        bool          running() const { return m_running; }
        QString       computerName() const { return m_computerName; }
        // Paired devices first, then by name; at most kMaxShown devices that are not paired.
        QList<Device> devices() const;
        const Device* device(const QString& id) const;

        // The policy is written first, and nothing is sent to the device unless all of it was.
        void requestPairing(const QString& id, Done done);
        void answerPairing(const QString& id, bool accept, Done done);
        void unpair(const QString& id, Done done);
        void setPermission(const QString& id, const QString& permission, bool on, Done done);
        void ring(const QString& id, Done done);
        // Look at the network again (after a wake, a change of network, or when the pane opens).
        void refresh();

        QStringList addresses() const { return m_addresses; }
        void        setAddresses(const QStringList& addresses, Done done);

        static constexpr int kMaxShown = 32;

      signals:
        void changed();
        // A device asks to be paired; its policy is written already.
        void pairingAsked(const QString& id);
        void pairingEnded(const QString& id);
        void fileReceived(const QString& id, const QString& path);
        // The engine lists a device it does not serve (two engines started at the same moment, ADR-0093 Evidence).
        void confused();

      private slots:
        void onOwner(const QString& name, const QString& before, const QString& now);
        void onDeviceSignal(const QDBusMessage& message);
        void onDaemonSignal(const QDBusMessage& message);
        void onBattery(const QDBusMessage& message);
        void onShare(const QDBusMessage& message);

      private:
        using Answer = std::function<void(const QDBusMessage& reply)>;
        void call(const QString& path, const QString& interface, const QString& method, const QVariantList& arguments, const Answer& answer);
        void act(const QString& path, const QString& interface, const QString& method, const QVariantList& arguments, const Done& done);

        void connected();
        void lost();
        void readList();
        void read(const QString& id);
        void stillListed(const QString& id);
        void take(const QString& id, const QVariantMap& properties);
        void readBattery(const QString& id);
        void drop(const QString& id);
        // Writes `states` through the engine, one plugin after the other.
        void write(const QString& id, const PluginStates& states, const Done& done);
        // `fresh`: a device about to be paired starts from the values at pairing, whatever an earlier pairing left.
        void writePolicy(const QString& id, bool fresh, const Done& done);

        QDBusConnection        m_bus;
        EngineConfig           m_config;
        QHash<QString, Device> m_devices;
        QHash<QString, qint64> m_askedAt;  // when this computer asked (monotonic ms); no entry once cancelled here
        QSet<QString>          m_reading;
        QSet<QString>          m_readAgain;
        QStringList            m_addresses;
        QString                m_computerName;
        bool                   m_running = false;
    };

} // namespace gf::connect
