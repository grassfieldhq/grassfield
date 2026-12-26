#include "Notices.h"

#include "Device.h"
#include "Timers.h"

#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QStandardPaths>

namespace gf::connect {

    namespace {
        const QString kName = QStringLiteral("org.freedesktop.Notifications");
        const QString kPath = QStringLiteral("/org/freedesktop/Notifications");
        // The protocol's own wait for an answer.
        constexpr int kPairingMs = 30000;
    }

    bool opensSafely(const QString& path) {
        const QFileInfo file(path);
        if (!file.isFile() || file.isSymLink() || file.isExecutable())
            return false;
        // By its name and by what it holds: "photo.png" may be a script.
        const QMimeDatabase types;
        for (const QMimeType& type : {types.mimeTypeForFile(file, QMimeDatabase::MatchExtension), types.mimeTypeForFile(file, QMimeDatabase::MatchContent)}) {
            for (const char* runs : {"application/x-desktop", "application/x-executable", "application/x-sharedlib", "application/x-shellscript", "application/x-perl",
                                     "application/x-ms-dos-executable", "application/vnd.microsoft.portable-executable", "application/x-msi", "application/java-archive",
                                     "application/vnd.appimage", "application/x-iso9660-appimage", "application/vnd.flatpak", "application/vnd.flatpak.ref", "text/x-python",
                                     "text/x-lua", "text/html", "application/xhtml+xml", "image/svg+xml"}) {
                if (type.inherits(QLatin1String(runs)))
                    return false;
            }
        }
        return true;
    }

    Notices::Notices(const QDBusConnection& bus, Launch launch, QObject* parent) : QObject(parent), m_bus(bus), m_launch(std::move(launch)) {
        m_bus.connect(kName, kPath, kName, QStringLiteral("ActionInvoked"), this, SLOT(onAction(uint, QString)));
        m_bus.connect(kName, kPath, kName, QStringLiteral("NotificationClosed"), this, SLOT(onClosed(uint, uint)));
        m_bus.connect(kName, kPath, kName, QStringLiteral("NotificationReplied"), this, SIGNAL(replied(uint, QString)));
    }

    void Notices::send(const QString& title, const QString& body, const QStringList& actions, int timeoutMs, const std::function<void(uint)>& sent, uint replaces) {
        // Kept out of what a device receives of this computer's notifications: it is about a device.
        const QVariantMap hints{{QStringLiteral("x-kdeconnect-source-device"), QStringLiteral("connect")}};
        post({tr("Connect"), QStringLiteral("org.grassfield.Connect"), title, body, actions, hints, timeoutMs, replaces}, sent);
    }

    void Notices::say(const QString& title, const QString& body) {
        send(title, body, {}, -1, [](uint) {});
    }

    void Notices::offer(const QString& key, const QString& title, const QString& body, const QString& button, const std::function<void()>& click,
                        const std::function<void()>& shown) {
        const QStringList actions = button.isEmpty() ? QStringList() : QStringList{QStringLiteral("default"), button, QStringLiteral("open"), button};
        send(title, body, actions, -1,
             [this, key, click, shown, opens = !button.isEmpty()](uint number) {
                 m_offers.insert(key, number);
                 m_clicks.remove(number);
                 if (opens)
                     m_clicks.insert(number, [this, number, click](const QString&) {
                         m_clicks.remove(number); // one click, once
                         click();
                     });
                 shown();
             },
             m_offers.value(key));
    }

    void Notices::close(uint number) {
        QDBusMessage message = QDBusMessage::createMethodCall(kName, kPath, kName, QStringLiteral("CloseNotification"));
        message.setArguments({number});
        message.setAutoStartService(false);
        m_bus.asyncCall(message);
    }

    void Notices::open(const QString& address) {
        const QString window = QStandardPaths::findExecutable(QStringLiteral("omarchy-launch-webapp"));
        m_launch({window.isEmpty() ? QStringLiteral("xdg-open") : window, address});
    }

    void Notices::post(const Post& post, const std::function<void(uint)>& sent) {
        if (!m_bus.interface()->isServiceRegistered(kName).value())
            return;
        QDBusMessage message = QDBusMessage::createMethodCall(kName, kPath, kName, QStringLiteral("Notify"));
        // The body is markup to the server: a device or file name is only text.
        message.setArguments({post.app, post.replaces, post.icon, post.title, post.body.toHtmlEscaped(), post.actions, post.hints, post.timeoutMs});
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, sent, click = post.click](QDBusPendingCallWatcher* done) {
            done->deleteLater();
            if (done->isError())
                return;
            const uint number = done->reply().arguments().value(0).toUInt();
            if (click)
                m_clicks.insert(number, click);
            sent(number);
        });
    }

    // No answer in the notification itself: the code has to be compared, which the pane's sheet shows.
    void Notices::pairingAsked(const QString& id, const QString& deviceName) {
        send(tr("“%1” wants to connect").arg(deviceName), tr("Open Connect to compare the codes, then choose."), {QStringLiteral("default"), tr("Open Connect")}, kPairingMs,
             [this, id](uint number) {
                 m_pairing.insert(id, number);
                 m_clicks.insert(number, [this](const QString&) { m_launch({QStringLiteral("grassfield-settings"), QStringLiteral("--section=connect")}); });
             });
    }

    void Notices::pairingEnded(const QString& id) {
        if (!m_pairing.contains(id))
            return;
        close(m_pairing.take(id));
    }

    void Notices::fileReceived(const QString& id, const QString& deviceName, const QString& path) {
        Arrivals& arrivals  = m_arrivals[id];
        arrivals.deviceName = deviceName;
        arrivals.paths.append(path);
        if (!arrivals.timer) {
            arrivals.timer = new QTimer(this);
            arrivals.timer->setSingleShot(true);
            arrivals.timer->setInterval(kTogetherMs);
            connect(arrivals.timer, &QTimer::timeout, this, [this, id] { sendArrivals(id); });
        }
        arrivals.timer->start();
    }

    void Notices::sendArrivals(const QString& id) {
        const Arrivals arrivals = m_arrivals.take(id);
        retire(arrivals.timer);
        const QString path = arrivals.paths.last();
        const bool    one  = arrivals.paths.size() == 1;
        const QString body = one ? cleanText(QFileInfo(path).fileName(), 120) : tr("%n files in Downloads", nullptr, int(arrivals.paths.size()));
        QStringList   actions;
        if (one && opensSafely(path))
            actions << QStringLiteral("open") << tr("Open");
        actions << QStringLiteral("show") << tr("Show in Folder");
        send(tr("Received from “%1”").arg(arrivals.deviceName), body, actions, -1, [this, path](uint number) {
            m_clicks.insert(number, [this, path](const QString& action) {
                // Looked at again: the file may have changed since the notification was sent.
                if (action == QLatin1String("open") && opensSafely(path))
                    m_launch({QStringLiteral("xdg-open"), path});
                else if (action == QLatin1String("show"))
                    m_launch({QStringLiteral("grassfield-files"), QStringLiteral("--"), path});
            });
        });
    }

    void Notices::onAction(uint number, const QString& action) {
        if (const auto click = m_clicks.value(number))
            click(action);
    }

    void Notices::onClosed(uint number, uint reason) {
        emit closed(number, reason);
        m_clicks.remove(number);
        const auto same = [number](const QHash<QString, uint>::iterator& it) { return it.value() == number; };
        m_pairing.removeIf(same);
        m_offers.removeIf(same);
    }

} // namespace gf::connect
