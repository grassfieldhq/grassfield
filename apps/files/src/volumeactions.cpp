#include "volumeactions.h"

#include <QDBusError>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QVariantMap>

#include <limits>

namespace VolumeActions
{
namespace
{
QDBusMessage udisksCall(const QString &path, const char *interface, const char *method, const QVariantMap &options)
{
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.UDisks2"), path,
                                                       QStringLiteral("org.freedesktop.UDisks2.") + QLatin1String(interface), QLatin1String(method));
    call << options;
    return call;
}
} // namespace

Outcome outcomeOf(const QString &errorName)
{
    if (errorName.isEmpty())
        return Outcome::Done;
    const QString prefix = QStringLiteral("org.freedesktop.UDisks2.Error.");
    if (errorName == prefix + QLatin1String("NotAuthorizedDismissed") || errorName == prefix + QLatin1String("Cancelled"))
        return Outcome::Dismissed;
    if (errorName == prefix + QLatin1String("DeviceBusy"))
        return Outcome::InUse;
    if (errorName == prefix + QLatin1String("NotMounted") || errorName == QLatin1String("org.freedesktop.DBus.Error.UnknownObject")
        || errorName == QLatin1String("org.freedesktop.DBus.Error.UnknownMethod"))
        return Outcome::NotThere;
    return Outcome::Failed;
}

void unmount(const QDBusConnection &bus, const QString &path, const QString &container, QObject *context, std::function<void(Outcome)> then)
{
    auto *watcher = new QDBusPendingCallWatcher(
        bus.asyncCall(udisksCall(path, "Filesystem", "Unmount", {}), std::numeric_limits<int>::max()), context);
    QObject::connect(watcher, &QDBusPendingCallWatcher::finished, context, [bus, container, then](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<> reply = *w;
        const Outcome outcome = reply.isError() ? outcomeOf(reply.error().name()) : Outcome::Done;
        if (outcome == Outcome::Done && !container.isEmpty())
            bus.send(udisksCall(container, "Encrypted", "Lock", {{QStringLiteral("auth.no_user_interaction"), true}}));
        then(outcome);
    });
}

} // namespace VolumeActions
