#pragma once

// During a call what this computer plays is paused, and goes on after it (CN-12): the players of the session, by MPRIS. A player that
// shows what a phone plays (the engine's own) is the phone's to stop.

#include <QDBusConnection>
#include <QObject>
#include <QSet>
#include <QString>

#include <functional>

namespace gf::connect {

    class MediaPause : public QObject {
        Q_OBJECT

      public:
        explicit MediaPause(const QDBusConnection& bus, QObject* parent = nullptr) : QObject(parent), m_bus(bus) {}

        void pause();
        // Only what was paused by pause(), and is still paused: a player the person started or closed meanwhile is left alone.
        void resume();
        bool paused() const { return m_on; }

        static constexpr int kMaxPlayers = 16;

      private:
        void playersNow(const std::function<void(const QStringList& names)>& then);
        void status(const QString& player, const std::function<void(const QString& status)>& then);
        void tell(const QString& player, const char* method);

        QDBusConnection m_bus;
        QSet<QString>   m_players;
        bool            m_on = false;
    };

} // namespace gf::connect
