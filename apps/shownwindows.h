// Shared by the Grassfield apps (R5: one copy). What each window of this app shows, for "Continue on <computer>" and "Resume Its
// Session" (docs/specs/connect.md; ADR-0093 lot C4): org.grassfield.Shown1.Windows() -> s at org.grassfield.Shown.p<pid>, object
// /org/grassfield/Shown, a JSON list of {"title", "url", "page", "key"}. Read-only: nothing can be asked of the app but this.
//
// A window says it with two QML properties, read when someone asks and never watched:
//   gfShows      the address of its document or folder; empty for one that means nothing on another computer (the Trash, a search)
//   gfShowsPage  the page of a document, from 1; may be absent
// A window without gfShows is not listed. `key`: the window that has the keyboard, or had it last (a shell menu holds it now).
#pragma once

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusVirtualObject>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPointer>
#include <QUrl>
#include <QWindow>

namespace grassfield::apps {

class ShownWindows : public QDBusVirtualObject
{
public:
    explicit ShownWindows(QObject *parent)
        : QDBusVirtualObject(parent)
        , m_last(QGuiApplication::focusWindow())
    {
        QObject::connect(qGuiApp, &QGuiApplication::focusWindowChanged, this, [this](QWindow *window) {
            if (window)
                m_last = window;
        });
    }

    static QString serviceName(qint64 pid = QCoreApplication::applicationPid()) { return QStringLiteral("org.grassfield.Shown.p%1").arg(pid); }
    static QString objectPath() { return QStringLiteral("/org/grassfield/Shown"); }
    static QString interfaceName() { return QStringLiteral("org.grassfield.Shown1"); }

    // Takes the name without waiting for the bus's answer: a window never opens later for it.
    void serve(QDBusConnection bus)
    {
        if (!bus.registerVirtualObject(objectPath(), this))
            return;
        QDBusMessage request = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"),
                                                              QStringLiteral("org.freedesktop.DBus"), QStringLiteral("RequestName"));
        request << serviceName() << 4u; // DBUS_NAME_FLAG_DO_NOT_QUEUE
        bus.asyncCall(request);
    }

    static QByteArray describe(const QWindowList &windows, const QWindow *key)
    {
        QJsonArray list;
        for (const QWindow *window : windows) {
            const QVariant shows = window->property("gfShows");
            if (!shows.isValid() || !window->isVisible())
                continue;
            list.append(QJsonObject{{QStringLiteral("title"), window->title()},
                                    {QStringLiteral("url"), QString::fromLatin1(shows.toUrl().toEncoded())},
                                    {QStringLiteral("page"), window->property("gfShowsPage").toInt()},
                                    {QStringLiteral("key"), window == key}});
        }
        return QJsonDocument(list).toJson(QJsonDocument::Compact);
    }

    QString introspect(const QString &) const override
    {
        return QStringLiteral("<interface name=\"%1\"><method name=\"Windows\"><arg name=\"json\" type=\"s\" direction=\"out\"/></method></interface>").arg(interfaceName());
    }

    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        if (message.interface() != interfaceName() || message.member() != QLatin1String("Windows") || !message.arguments().isEmpty())
            return false;
        const QWindow *key = QGuiApplication::focusWindow() ? QGuiApplication::focusWindow() : m_last.data();
        return connection.send(message.createReply(QString::fromUtf8(describe(QGuiApplication::allWindows(), key))));
    }

private:
    QPointer<QWindow> m_last;
};

} // namespace grassfield::apps
