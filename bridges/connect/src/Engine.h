#pragma once

// The engine's side of the session bus (ADR-0093 D1): the devices it knows, kept up to date from its signals, and the few calls
// Grassfield makes. Never starts the engine by calling it: its unit does (grassfield-connect-engine.service), with the
// environment that keeps its own pairing question and its opening of files away.

#include "Device.h"
#include "EngineConfig.h"
#include "Grants.h"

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

        Engine(const QDBusConnection& bus, const EngineConfig& config, Grants& grants, QObject* parent = nullptr);

        // Follows the engine from now on. Call it after the policy was written for the devices paired already.
        void start();

        bool          running() const { return m_running; }
        // The engine's connection ("" when it is not there) and its process: what comes from it is told apart from any other program's.
        QString       owner() const { return m_owner; }
        qint64        pid() const { return m_pid; }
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

        // The clipboard goes neither way while the session is locked, nor until the shell has said that it is not (R-6.14.4).
        void setUnlocked(bool unlocked);
        bool unlocked() const { return m_unlocked; }

        // What a kept permission needs besides the person's choice and an unlocked session (SharedInput.h); looked at by `reapply`.
        void setGate(const std::function<bool(const QString& permission)>& gate) { m_gate = gate; }
        void reapply();
        // Where the pointer goes to this device.
        void setEdge(const QString& id, const QString& edge, Done done);

        // One call to what a plugin of a device that is there serves, for the parts that speak to one (Folders, Texts). `plugin`: the end of
        // its path, "" for the device itself. The answer is an error message when the device is not there.
        using Answer = std::function<void(const QDBusMessage& reply)>;
        void ask(const QString& id, const QString& plugin, const QString& interface, const QString& method, const QVariantList& arguments, const Answer& answer);
        // Hears a signal of that interface, of every device. `slot` takes a QDBusMessage.
        void hear(const QString& interface, const QString& signal, QObject* receiver, const char* slot);
        // The device of a signal heard that way, "" when it is not known.
        QString deviceOf(const QDBusMessage& message) const;
        // Paired, there, and with this permission on now.
        bool may(const QString& id, const QString& permission) const;
        // Sends what the clipboard holds now: the engine takes no text (ADR-0093 D4). The caller has checked what that is; it is not
        // sent when the clipboard changed meanwhile (clipboardChanged).
        void sendClipboard(const QString& id, Done done);
        void sendClipboardToAll();
        void clipboardChanged() { ++m_clipboard; }
        static constexpr int kSettleMs = 30;
        // Local files, each an absolute path that was checked.
        void shareFiles(const QString& id, const QStringList& paths, Done done);

        // A message to another Grassfield computer (Peer.h). It goes the way of a link, so files must be allowed here.
        void say(const QString& id, const QString& peerAddress, Done done);
        // Whether `id` is one, connected, and can be told something.
        bool hearsUs(const QString& id) const;

        // A phone's notifications, by the engine's own number.
        using NoteRead = std::function<void(const QVariantMap& properties)>; // empty when it is gone
        void readNote(const QString& id, const QString& number, NoteRead read);
        void replyToNote(const QString& id, const QString& replyId, const QString& text, Done done);
        void dismissNote(const QString& id, const QString& number);

        // Look at the network again (after a wake, a change of network, or when the pane opens).
        void refresh();

        QStringList addresses() const { return m_addresses; }
        void        setAddresses(const QStringList& addresses, Done done);

        static constexpr int kMaxShown = 32;

      signals:
        void changed();
        void lockChanged();
        // The person has decided, or the device is not paired any more (every permission is then off).
        void permitted(const QString& id, const QString& permission, bool on);
        void parted(const QString& id);
        // A device asks to be paired; its policy is written already.
        void pairingAsked(const QString& id);
        void pairingEnded(const QString& id);
        void fileReceived(const QString& id, const QString& path);
        // Another Grassfield computer says something (Peer.h): not read yet.
        void told(const QString& id, const QString& peerAddress);
        // A phone's notification is there, or changed; or is gone from the phone.
        void notePosted(const QString& id, const QString& number);
        void noteGone(const QString& id, const QString& number);
        // A phone rings. That it stopped, or was answered, the engine does not say.
        void callAnnounced(const QString& id, const QString& number, const QString& name);
        // The engine lists a device it does not serve (two engines started at the same moment, ADR-0093 Evidence).
        void confused();

      private slots:
        void onOwner(const QString& name, const QString& before, const QString& now);
        void onDeviceSignal(const QDBusMessage& message);
        void onDaemonSignal(const QDBusMessage& message);
        void onBattery(const QDBusMessage& message);
        void onShare(const QDBusMessage& message);
        void onNote(const QDBusMessage& message);
        void onCall(const QDBusMessage& message);

      private:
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
        // Opens or closes the plugins of the permissions Grassfield keeps itself, when they are not as they should be now.
        void applyGrants(const QString& id, const Done& done);
        bool freeEdge(const QString& id);
        const Device* ready(const QString& id) const; // paired and reachable, or null
        // `then` once the engine has certainly read the clipboard too, else `changed`: it keeps the copy before until its event loop has
        // gone round, and that copy may be a password.
        void settled(const std::function<void()>& then, const std::function<void()>& changed);

        QDBusConnection        m_bus;
        EngineConfig           m_config;
        Grants&                m_grants;
        QHash<QString, Device> m_devices;
        QHash<QString, qint64> m_askedAt;  // when this computer asked (monotonic ms); no entry once cancelled here
        QSet<QString>          m_reading;
        QSet<QString>          m_readAgain;
        QStringList            m_addresses;
        QString                m_computerName;
        QString                m_owner;
        qint64                 m_pid      = 0;
        bool                   m_running  = false;
        bool                   m_unlocked = false;
        std::function<bool(const QString&)> m_gate;
        quint64                m_clipboard = 0; // one more at each change of the clipboard
    };

} // namespace gf::connect
