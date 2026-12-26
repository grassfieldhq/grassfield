#include "MediaPause.h"

#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>

namespace gf::connect {

    namespace {
        const QString kPlayers = QStringLiteral("org.mpris.MediaPlayer2.");
        const QString kPath    = QStringLiteral("/org/mpris/MediaPlayer2");
        const QString kPlayer  = QStringLiteral("org.mpris.MediaPlayer2.Player");
    }

    void MediaPause::playersNow(const std::function<void(const QStringList&)>& then) {
        const QDBusMessage message = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"),
                                                                    QStringLiteral("ListNames"));
        auto*              watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [watcher, then] {
            watcher->deleteLater();
            const QDBusPendingReply<QStringList> reply = *watcher;
            QStringList                          players;
            for (const QString& name : reply.isError() ? QStringList() : reply.value()) {
                if (name.startsWith(kPlayers) && !name.startsWith(kPlayers + QStringLiteral("kdeconnect")) && players.size() < kMaxPlayers)
                    players.append(name);
            }
            then(players);
        });
    }

    void MediaPause::status(const QString& player, const std::function<void(const QString&)>& then) {
        QDBusMessage message = QDBusMessage::createMethodCall(player, kPath, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
        message.setArguments({kPlayer, QStringLiteral("PlaybackStatus")});
        message.setAutoStartService(false);
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message, 2000), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [watcher, then] {
            watcher->deleteLater();
            const QDBusPendingReply<QDBusVariant> reply = *watcher;
            then(reply.isError() ? QString() : reply.value().variant().toString());
        });
    }

    void MediaPause::tell(const QString& player, const char* method) {
        QDBusMessage message = QDBusMessage::createMethodCall(player, kPath, kPlayer, QLatin1String(method));
        message.setAutoStartService(false);
        m_bus.send(message);
    }

    void MediaPause::pause() {
        if (m_on)
            return;
        m_on = true;
        playersNow([this](const QStringList& players) {
            for (const QString& player : players) {
                status(player, [this, player](const QString& now) {
                    if (!m_on || now != QLatin1String("Playing"))
                        return;
                    m_players.insert(player);
                    tell(player, "Pause");
                });
            }
        });
    }

    void MediaPause::resume() {
        m_on = false;
        for (const QString& player : std::exchange(m_players, {})) {
            status(player, [this, player](const QString& now) {
                if (!m_on && now == QLatin1String("Paused"))
                    tell(player, "Play");
            });
        }
    }

} // namespace gf::connect
