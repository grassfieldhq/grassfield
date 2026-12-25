#include "announcer.h"

#include "session.h"

#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDateTime>
#include <QtGui/private/qguiapplication_p.h>
#include <QtGui/qpa/qplatformintegration.h>

namespace terminal {

namespace {
const QString kServer = QStringLiteral("org.freedesktop.Notifications"), kPath = QStringLiteral("/org/freedesktop/Notifications");
const QString kApp = QStringLiteral("org.grassfield.Terminal");
const QString kShow = QStringLiteral("show");
} // namespace

Announcer::Announcer(const QDBusConnection &bus, QObject *parent)
    : QObject(parent)
    , m_bus(bus)
    , m_ongoing(nullptr, bus)
{
    m_publish.setSingleShot(true);
    connect(&m_publish, &QTimer::timeout, this, &Announcer::publish);
    connect(&m_ongoing, &grassfield::apps::OngoingPublisher::actionInvoked, this, [this](const QString &id) {
        for (auto i = m_panes.cbegin(); i != m_panes.cend(); ++i) {
            if (id == QStringLiteral("pane-%1").arg(i->number))
                emit paneAsked(static_cast<Session *>(i.key()));
        }
    });
    m_bus.connect(kServer, kPath, kServer, QStringLiteral("ActionInvoked"), this, SLOT(onActionInvoked(uint, QString)));
    m_bus.connect(kServer, kPath, kServer, QStringLiteral("ActivationToken"), this, SLOT(onActivationToken(uint, QString)));
    m_bus.connect(kServer, kPath, kServer, QStringLiteral("NotificationClosed"), this, SLOT(onNotificationClosed(uint, uint)));
}

QString Announcer::duration(qint64 milliseconds)
{
    const qint64 seconds = qRound64(double(milliseconds) / 1000);
    if (seconds < 60)
        return tr("%1 s").arg(seconds);
    if (seconds < 3600)
        return tr("%1 min %2 s").arg(seconds / 60).arg(seconds % 60);
    return tr("%1 h %2 min").arg(seconds / 3600).arg(seconds % 3600 / 60);
}

void Announcer::watch(Session *session)
{
    m_panes[session].number = ++m_last;
    connect(session, &QObject::destroyed, this, &Announcer::forget);
    connect(session, &Session::notified, this, [this, session](const QString &title, const QString &body) {
        say(session, title.isEmpty() ? session->title() : title, body);
    });
    connect(session, &Session::commandFinished, this, [this, session](const QString &command, int exitCode, qint64 milliseconds) {
        if (!m_commands || milliseconds < kLongCommandMs)
            return;
        const QString name = Session::cleanText(command, 64), took = duration(milliseconds);
        say(session, name.isEmpty() ? session->title() : name, exitCode > 0 ? tr("Ended with an error (%1) after %2.").arg(exitCode).arg(took) : tr("Finished in %1.").arg(took));
    });
    connect(session, &Session::bell, this, [this, session] {
        if (m_sound && (!m_rang.isValid() || m_rang.elapsed() > kPaceMs / 4)) {
            m_rang.start();
            QGuiApplicationPrivate::platformIntegration()->beep(); // the desktop's bell, which Calm silences
        }
        if (!session->seen()) {
            m_panes[session].calls = true;
            m_publish.start(0);
        }
    });
    connect(session, &Session::seenChanged, this, [this, session] {
        if (!session->seen())
            return;
        m_panes[session].calls = false;
        const QList<uint> said = m_notices.keys(session);
        for (const uint id : said) {
            QDBusMessage close = QDBusMessage::createMethodCall(kServer, kPath, kServer, QStringLiteral("CloseNotification"));
            close << id;
            m_bus.send(close);
            m_notices.remove(id);
        }
        m_publish.start(0);
    });
    connect(session, &Session::progressChanged, this, [this, session] { progress(session); });
}

void Announcer::forget(QObject *session)
{
    if (m_panes.remove(session) == 0)
        return;
    session->disconnect(this);
    for (auto i = m_notices.begin(); i != m_notices.end();)
        i = i.value() == session ? m_notices.erase(i) : std::next(i);
    m_publish.start(0);
}

void Announcer::say(Session *session, const QString &title, const QString &body)
{
    Pane &pane = m_panes[session];
    if (session->seen() || (pane.spoke.isValid() && pane.spoke.elapsed() < kPaceMs) || (title.isEmpty() && body.isEmpty()))
        return;
    pane.spoke.start();
    QDBusMessage call = QDBusMessage::createMethodCall(kServer, kPath, kServer, QStringLiteral("Notify"));
    call.setAutoStartService(false);
    // The body may be read as markup by the server: a program's text is only ever text.
    call.setArguments({tr("Terminal"), uint(0), kApp, title, body.toHtmlEscaped(), QStringList{QStringLiteral("default"), tr("Show")},
                       QVariantMap{{QStringLiteral("desktop-entry"), kApp}}, int(-1)});
    auto *answer = new QDBusPendingCallWatcher(m_bus.asyncCall(call), this);
    connect(answer, &QDBusPendingCallWatcher::finished, this, [this, session](QDBusPendingCallWatcher *watcher) {
        watcher->deleteLater();
        const QDBusPendingReply<uint> reply = *watcher;
        if (reply.isValid() && m_panes.contains(session))
            m_notices.insert(reply.value(), session);
    });
}

void Announcer::onActionInvoked(uint id, const QString &)
{
    if (QObject *session = m_notices.value(id))
        emit paneAsked(static_cast<Session *>(session));
}

void Announcer::onActivationToken(uint id, const QString &token)
{
    if (m_notices.contains(id))
        qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8()); // for the next activation of a window
}

void Announcer::onNotificationClosed(uint id, uint)
{
    m_notices.remove(id);
}

void Announcer::progress(Session *session)
{
    Pane &pane = m_panes[session];
    if (session->progressState() == 0) {
        pane.progressSince = 0;
        m_publish.start(0);
    } else if (pane.progressSince == 0) {
        pane.progressSince = QDateTime::currentMSecsSinceEpoch();
        m_publish.start(kProgressMs);
    } else if (!m_publish.isActive()) {
        m_publish.start(0);
    }
}

void Announcer::publish()
{
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    QHash<QString, grassfield::apps::OngoingActivity> activities;
    double sum = 0;
    int counted = 0;
    bool urgent = false;
    qint64 wait = 0;
    for (auto i = m_panes.cbegin(); i != m_panes.cend(); ++i) {
        const auto *session = static_cast<Session *>(i.key());
        urgent = urgent || i->calls;
        if (i->progressSince == 0)
            continue;
        if (now - i->progressSince < kProgressMs) {
            wait = qMax(wait, kProgressMs - (now - i->progressSince));
            continue;
        }
        const bool known = session->progress() >= 0;
        if (known) {
            sum += session->progress() / 100.0;
            ++counted;
        }
        grassfield::apps::OngoingActivity a;
        a.kind = QStringLiteral("progress");
        a.title = session->title();
        a.subtitle = tr("Terminal");
        a.progress = known ? session->progress() / 100.0 : -1;
        a.started = i->progressSince;
        a.actions = {{kShow, tr("Show")}};
        activities.insert(QStringLiteral("pane-%1").arg(i->number), a);
    }
    m_ongoing.sync(activities);

    const double progress = counted > 0 ? sum / counted : -1;
    if (progress != m_shownProgress || urgent != m_shownUrgent) {
        m_shownProgress = progress;
        m_shownUrgent = urgent;
        QDBusMessage update = QDBusMessage::createSignal(QStringLiteral("/org/grassfield/Terminal"), QStringLiteral("com.canonical.Unity.LauncherEntry"), QStringLiteral("Update"));
        update << QStringLiteral("application://%1.desktop").arg(kApp)
               << QVariantMap{{QStringLiteral("progress"), qMax(0.0, progress)}, {QStringLiteral("progress-visible"), progress >= 0}, {QStringLiteral("urgent"), urgent}};
        m_bus.send(update);
    }
    if (wait > 0 && !m_publish.isActive())
        m_publish.start(int(wait));
}

} // namespace terminal
