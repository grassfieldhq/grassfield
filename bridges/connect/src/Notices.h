#pragma once

// What Connect says in a notification: a device asks to be paired, files arrived. Sent only to the server that owns the name
// (a call would otherwise start another one by D-Bus activation).

#include <QDBusConnection>
#include <QHash>
#include <QObject>
#include <QStringList>
#include <QTimer>

#include <functional>

namespace gf::connect {

    // Whether a click may open a received file: never one that would run something (a program, a script, a launcher).
    bool opensSafely(const QString& path);

    class Notices : public QObject {
        Q_OBJECT

      public:
        // Starts a program in the session, outside this service (its limits are not the program's).
        using Launch = std::function<void(const QStringList& argv)>;

        Notices(const QDBusConnection& bus, Launch launch, QObject* parent = nullptr);

        void pairingAsked(const QString& id, const QString& deviceName);
        void pairingEnded(const QString& id);
        // Files that arrive together make one notification: it is sent once none came for kTogetherMs.
        void fileReceived(const QString& id, const QString& deviceName, const QString& path);

        static constexpr int kTogetherMs = 1200;

      private slots:
        void onAction(uint number, const QString& action);
        void onClosed(uint number, uint reason);

      private:
        struct Arrivals {
            QString     deviceName;
            QStringList paths;
            QTimer*     timer = nullptr;
        };

        void sendArrivals(const QString& id);
        void send(const QString& title, const QString& body, const QStringList& actions, int timeoutMs, const std::function<void(uint number)>& sent);

        QDBusConnection                                              m_bus;
        Launch                                                       m_launch;
        QHash<uint, std::function<void(const QString& action)>>      m_clicks;
        QHash<QString, uint>                                         m_pairing; // device -> its notification
        QHash<QString, Arrivals>                                     m_arrivals;
    };

} // namespace gf::connect
