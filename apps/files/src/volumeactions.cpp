#include "volumeactions.h"

#include <QDBusError>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QProcess>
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

QStringList unlockCommand(const QString &device)
{
    // --recursive: the volume inside is mounted once it is unlocked. --quiet: errors only.
    return {QStringLiteral("udiskie-mount"), QStringLiteral("--quiet"), QStringLiteral("--recursive"), QStringLiteral("--password-prompt"),
            QStringLiteral("/usr/lib/grassfield/grassfield-askpass udiskie {device_presentation}"), device};
}

Outcome unlockOutcome(bool exitedNormally, int exitCode, const QByteArray &errors)
{
    if (exitedNormally && exitCode == 0)
        return Outcome::Done;
    // The request was closed: grassfield-askpass gave nothing and said nothing (it writes a line when it could not ask), and udiskie
    // 2.7 then tries to unlock with no passphrase at all, which its D-Bus library refuses before udisks2 hears of it.
    if (exitedNormally && !errors.contains("grassfield-askpass:")
        && (errors.trimmed().isEmpty() || errors.contains("does not allow None") || errors.contains("Error.NotAuthorizedDismissed")))
        return Outcome::Dismissed;
    return Outcome::Failed;
}

void unlock(const QString &device, QObject *context, std::function<void(Outcome)> then)
{
    if (!device.startsWith(QLatin1String("/dev/"))) {
        then(Outcome::Failed);
        return;
    }
    const QStringList command = unlockCommand(device);
    auto *process = new QProcess(context);
    process->setProgram(command.first());
    process->setArguments(command.mid(1));
    process->setStandardInputFile(QProcess::nullDevice());
    process->setStandardOutputFile(QProcess::nullDevice());
    QObject::connect(process, &QProcess::finished, context, [process, then](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        const QByteArray errors = process->readAllStandardError();
        const Outcome outcome = unlockOutcome(status == QProcess::NormalExit, code, errors);
        if (outcome == Outcome::Failed)
            qWarning("grassfield-files: unlock: %s", errors.left(500).trimmed().constData());
        then(outcome);
    });
    QObject::connect(process, &QProcess::errorOccurred, context, [process, then](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return; // `finished` follows
        process->deleteLater();
        then(Outcome::Failed);
    });
    process->start();
}

} // namespace VolumeActions
