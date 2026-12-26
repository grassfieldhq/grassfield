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

    // One notification as it is sent. Every text is plain: `body` is escaped here.
    struct Post {
        QString     app;
        QString     icon;
        QString     title;
        QString     body;
        QStringList actions;
        QVariantMap hints;
        int         timeoutMs = -1;
        uint        replaces  = 0;
        // What a click on one of `actions` does, by its id.
        std::function<void(const QString& action)> click = {};
    };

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
        // Something that a click opens (`button` "": nothing to open, only told). One for each `key`: a new one takes the place of the last.
        // `shown` once the server has it.
        void offer(const QString& key, const QString& title, const QString& body, const QString& button, const std::function<void()>& click, const std::function<void()>& shown);
        // One sentence and its detail, nothing to click.
        void say(const QString& title, const QString& body);

        // `sent` gets the number the server gave; it is not called when nothing was sent.
        void post(const Post& post, const std::function<void(uint number)>& sent);
        void close(uint number);
        // A page of the web, in a window of its own where Omarchy gives one to its web applications, else in the browser.
        void open(const QString& address);

        static constexpr int kTogetherMs = 1200;

        // Why a notification closed (org.freedesktop.Notifications).
        static constexpr uint kDismissed = 2;

      signals:
        void replied(uint number, const QString& text);
        void closed(uint number, uint reason);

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
        void send(const QString& title, const QString& body, const QStringList& actions, int timeoutMs, const std::function<void(uint number)>& sent, uint replaces = 0);

        QDBusConnection                                              m_bus;
        Launch                                                       m_launch;
        QHash<uint, std::function<void(const QString& action)>>      m_clicks;
        QHash<QString, uint>                                         m_pairing; // device -> its notification
        QHash<QString, uint>                                         m_offers; // key -> its notification
        QHash<QString, Arrivals>                                     m_arrivals;
    };

} // namespace gf::connect
