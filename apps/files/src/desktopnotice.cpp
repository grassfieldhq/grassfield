#include "desktopnotice.h"

#include <QCoreApplication>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QStringList>
#include <QVariantMap>

namespace
{
const QString kService = QStringLiteral("org.freedesktop.Notifications");
const QString kPath = QStringLiteral("/org/freedesktop/Notifications");
}

DesktopNotice::DesktopNotice(QObject *parent)
    : DesktopNotice(QDBusConnection::sessionBus(), parent)
{
}

DesktopNotice::DesktopNotice(const QDBusConnection &bus, QObject *parent)
    : QObject(parent)
    , m_bus(bus)
{
    m_bus.connect(kService, kPath, kService, QStringLiteral("ActionInvoked"), this, SLOT(onAction(uint,QString)));
    m_bus.connect(kService, kPath, kService, QStringLiteral("NotificationClosed"), this, SLOT(onClosed(uint,uint)));
}

void DesktopNotice::show(const QString &key, const QString &title, const QString &text, const QList<Button> &buttons)
{
    m_withdrawn.remove(key);
    QStringList actions{QStringLiteral("default"), QCoreApplication::translate("DesktopNotice", "Show")};
    for (const Button &button : buttons)
        actions << button.id << button.label;
    // The body is markup for the notification service: the names of files and servers are the person's or a stranger's.
    QDBusMessage call = QDBusMessage::createMethodCall(kService, kPath, kService, QStringLiteral("Notify"));
    call << QCoreApplication::translate("DesktopNotice", "Files") << m_ids.value(key, 0u) << QStringLiteral("org.grassfield.Files") << title << text.toHtmlEscaped() << actions
         << QVariantMap{{QStringLiteral("desktop-entry"), QStringLiteral("org.grassfield.Files")}} << -1;
    auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(call), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, key](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<uint> reply = *w;
        if (reply.isError()) {
            qWarning("grassfield-files: no notification: %s", qUtf8Printable(reply.error().message()));
            return;
        }
        m_ids.insert(key, reply.value());
        if (m_withdrawn.contains(key))
            withdraw(key);
    });
}

void DesktopNotice::withdraw(const QString &key)
{
    const uint id = m_ids.take(key);
    if (id == 0) {
        m_withdrawn.insert(key);
        return;
    }
    m_withdrawn.remove(key);
    QDBusMessage call = QDBusMessage::createMethodCall(kService, kPath, kService, QStringLiteral("CloseNotification"));
    call << id;
    m_bus.send(call);
}

void DesktopNotice::onAction(uint id, const QString &action)
{
    const QString key = m_ids.key(id);
    if (!key.isEmpty())
        emit pressed(key, action);
}

void DesktopNotice::onClosed(uint id, uint)
{
    const QString key = m_ids.key(id);
    if (!key.isEmpty())
        m_ids.remove(key);
}
