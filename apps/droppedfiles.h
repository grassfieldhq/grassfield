// Shared by the Grassfield apps that take files by drag and drop (Files, Terminal, Settings): which files a drop names. Qt's own answer is
// not to be trusted for another program's drag: for text/uri-list it asks the documents portal first and waits 10 ms; when the portal is
// slower, Qt 6.12 hands over the portal's key in place of the list (retrieveData_sys, "falling back to uris" reads the key again), and the
// key was copied as a file (Files, A4-48) or pasted as a path (Terminal).
//
// - Our own programs' drags carry the list under a name of our own (kOwnUriList), which Qt leaves alone: read first.
// - Else, a drag the portal knows is asked of the portal here, with the time a busy computer needs, never waiting on this thread
//   (stability audit ST-F12).
// - Else Qt's reading stands, without what is no address.
//
// read() is called with the drop event itself, before the window's items get it (an event filter of the application); what the drop
// does then goes through with(). One drop at a time, GUI thread only. No moc: no signal, no slot.
#pragma once

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDropEvent>
#include <QList>
#include <QMimeData>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

#include <functional>
#include <utility>

namespace grassfield::apps {

class DroppedFiles : public QObject
{
public:
    // The items of a drag, as text/uri-list, under a name the documents portal does not come into (shell/lib/drag/DraggedFiles.js).
    static QString ownUriList() { return QStringLiteral("application/x-grassfield-uri-list"); }
    static QString portalTransfer() { return QStringLiteral("application/vnd.portal.filetransfer"); }
    static constexpr int kPortalMs = 1500;

    using QObject::QObject;

    // Reads every drop of the application's windows by itself (an app that has no event filter of its own).
    void follow(QObject *application) { application->installEventFilter(this); }

    void read(const QMimeData *data)
    {
        m_files.clear();
        // Another drop: the one before it, if its answer has not come, is not waited for any more, and is told that nothing named its files.
        m_answer = nullptr;
        const auto givenUp = std::exchange(m_waiting, {});
        for (const auto &go : givenUp)
            go();
        if (!data || !data->hasUrls())
            return;
        if (data->hasFormat(ownUriList())) {
            QMimeData own;
            own.setData(QStringLiteral("text/uri-list"), data->data(ownUriList()));
            m_files = own.urls();
        } else if (data->hasFormat(portalTransfer())) {
            const QString key = QString::fromUtf8(data->data(portalTransfer())).remove(QChar(u'\0')).trimmed();
            QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.portal.Documents"), QStringLiteral("/org/freedesktop/portal/documents"),
                                                               QStringLiteral("org.freedesktop.portal.FileTransfer"), QStringLiteral("RetrieveFiles"));
            call << key << QVariantMap();
            const QDBusPendingCall asked = QDBusConnection::sessionBus().asyncCall(call, kPortalMs);
            // No session bus: a watcher would wait for an answer that never comes.
            if (asked.isFinished())
                return;
            auto *answer = new QDBusPendingCallWatcher(asked, this);
            m_answer = answer;
            connect(answer, &QDBusPendingCallWatcher::finished, this, [this, answer] {
                answer->deleteLater();
                if (m_answer != answer)
                    return; // another drop came meanwhile
                m_answer = nullptr;
                const QDBusPendingReply<QStringList> reply = *answer;
                if (!reply.isError()) {
                    const QStringList paths = reply.value();
                    for (const QString &path : paths)
                        m_files.append(QUrl::fromLocalFile(path));
                }
                const auto waiting = std::exchange(m_waiting, {});
                for (const auto &go : waiting)
                    go();
                // For this delivery only.
                m_files.clear();
            });
            return;
        }
        // For this delivery only.
        QTimer::singleShot(0, this, [this] { m_files.clear(); });
    }

    // The portal has not said yet which files these are.
    bool waiting() const { return !m_answer.isNull(); }

    // The items of the drop being delivered: what read() found, else `given` (Qt's reading) without what is no address: a portal's key is
    // none.
    QList<QUrl> files(const QList<QUrl> &given) const
    {
        if (!m_files.isEmpty())
            return m_files;
        QList<QUrl> items = given;
        items.removeIf([](const QUrl &url) { return !url.isValid() || url.scheme().isEmpty(); });
        return items;
    }

    // Runs `go` with the items of the drop being delivered: now, or once the portal has named them or its time is up. Never waits.
    void with(const QList<QUrl> &given, std::function<void(const QList<QUrl> &)> go)
    {
        if (waiting()) {
            m_waiting.append([this, given, go = std::move(go)] { go(files(given)); });
            return;
        }
        go(files(given));
    }

protected:
    bool eventFilter(QObject *watched, QEvent *event) override
    {
        if (event->type() == QEvent::Drop && watched->isWindowType())
            read(static_cast<QDropEvent *>(event)->mimeData());
        return false;
    }

private:
    QList<QUrl> m_files;
    QPointer<QDBusPendingCallWatcher> m_answer;
    QList<std::function<void()>> m_waiting;
};

} // namespace grassfield::apps
