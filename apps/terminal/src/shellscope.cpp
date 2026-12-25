#include "shellscope.h"

#include <QDBusArgument>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QRandomGenerator>
#include <QTimer>
#include <QtDebug>

namespace terminal {

// One property of a transient unit, (sv), and one auxiliary unit, (sa(sv)): StartTransientUnit's arguments.
struct UnitProperty {
    QString name;
    QDBusVariant value;
};
struct AuxiliaryUnit {
    QString name;
    QList<UnitProperty> properties;
};

QDBusArgument &operator<<(QDBusArgument &a, const UnitProperty &p)
{
    a.beginStructure();
    a << p.name << p.value;
    a.endStructure();
    return a;
}
const QDBusArgument &operator>>(const QDBusArgument &a, UnitProperty &p)
{
    a.beginStructure();
    a >> p.name >> p.value;
    a.endStructure();
    return a;
}
QDBusArgument &operator<<(QDBusArgument &a, const AuxiliaryUnit &u)
{
    a.beginStructure();
    a << u.name << u.properties;
    a.endStructure();
    return a;
}
const QDBusArgument &operator>>(const QDBusArgument &a, AuxiliaryUnit &u)
{
    a.beginStructure();
    a >> u.name >> u.properties;
    a.endStructure();
    return a;
}

} // namespace terminal

Q_DECLARE_METATYPE(terminal::UnitProperty)
Q_DECLARE_METATYPE(terminal::AuxiliaryUnit)

namespace terminal {

namespace {
const QString kService = QStringLiteral("org.freedesktop.systemd1");
const QString kPath = QStringLiteral("/org/freedesktop/systemd1");
const QString kManager = QStringLiteral("org.freedesktop.systemd1.Manager");
} // namespace

ShellScopes::ShellScopes(const QDBusConnection &bus, QObject *parent)
    : QObject(parent)
    , m_bus(bus)
{
    qDBusRegisterMetaType<UnitProperty>();
    qDBusRegisterMetaType<QList<UnitProperty>>();
    qDBusRegisterMetaType<AuxiliaryUnit>();
    qDBusRegisterMetaType<QList<AuxiliaryUnit>>();
}

QString ShellScopes::scopeName(const QString &currentDesktop, quint32 random)
{
    QString desktop = currentDesktop.section(QLatin1Char(':'), 0, 0);
    if (desktop.isEmpty())
        desktop = QStringLiteral("Grassfield");
    // systemd-escape: a "-" separates the parts of the name, so one inside a part is written out.
    QString escaped;
    const QByteArray bytes = desktop.toUtf8();
    for (const char c : bytes) {
        const bool plain = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '.';
        escaped += plain ? QString(QLatin1Char(c)) : QStringLiteral("\\x%1").arg(uint(uchar(c)), 2, 16, QLatin1Char('0'));
    }
    return QStringLiteral("app-%1-org.grassfield.Terminal-%2.scope").arg(escaped, QStringLiteral("%1").arg(random, 8, 16, QLatin1Char('0')));
}

void ShellScopes::adopt(pid_t pid, const std::function<void()> &done)
{
    if (!m_bus.isConnected()) {
        done();
        return;
    }
    if (!m_subscribed) {
        // The manager sends JobRemoved only to clients that asked for its signals.
        m_subscribed = m_bus.connect(kService, kPath, kManager, QStringLiteral("JobRemoved"), this, SLOT(onJobRemoved(uint, QDBusObjectPath, QString, QString)));
        m_bus.call(QDBusMessage::createMethodCall(kService, kPath, kManager, QStringLiteral("Subscribe")), QDBus::NoBlock);
    }
    const QString unit = scopeName(qEnvironmentVariable("XDG_CURRENT_DESKTOP"), QRandomGenerator::global()->generate());
    m_waiting.insert(unit, done);
    const auto property = [](const char *name, const QVariant &value) { return UnitProperty{QString::fromLatin1(name), QDBusVariant(value)}; };
    const QList<UnitProperty> properties{
        property("Description", QStringLiteral("Grassfield Terminal shell")),
        property("PIDs", QVariant::fromValue(QList<uint>{uint(pid)})),
        property("Slice", QStringLiteral("app-graphical.slice")),
        property("CollectMode", QStringLiteral("inactive-or-failed")),
        // One job that runs out of memory does not take the shell with it (Omarchy starts its terminals the same way).
        property("OOMPolicy", QStringLiteral("continue")),
    };
    QDBusMessage call = QDBusMessage::createMethodCall(kService, kPath, kManager, QStringLiteral("StartTransientUnit"));
    call << unit << QStringLiteral("fail") << QVariant::fromValue(properties) << QVariant::fromValue(QList<AuxiliaryUnit>());
    auto *reply = new QDBusPendingCallWatcher(m_bus.asyncCall(call), this);
    connect(reply, &QDBusPendingCallWatcher::finished, this, [this, unit](QDBusPendingCallWatcher *w) {
        const QDBusPendingReply<QDBusObjectPath> r = *w;
        if (r.isError()) {
            qInfo("grassfield-terminal: a shell stays in the app's scope: %s", qUtf8Printable(r.error().message()));
            finish(unit);
        }
        w->deleteLater();
    });
    QTimer::singleShot(kAnswerMs, this, [this, unit] { finish(unit); });
}

void ShellScopes::onJobRemoved(uint, const QDBusObjectPath &, const QString &unit, const QString &)
{
    finish(unit);
}

void ShellScopes::finish(const QString &unit)
{
    if (const auto done = m_waiting.take(unit))
        done();
}

} // namespace terminal
