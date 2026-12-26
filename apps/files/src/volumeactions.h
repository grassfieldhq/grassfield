#pragma once

#include <QDBusConnection>
#include <QString>
#include <QStringList>

#include <functional>

class QObject;

// What Files does to a volume beside mounting and ejecting it (R-6.13.11).
//
// Unmounting through udisks2, for the volumes that are not ejected: an internal disk, whose drive must not be
// told to power off as Solid does with a stick. udisks2 asks polkit, which the session's agent answers. Never formats or writes.
namespace VolumeActions
{

enum class Outcome {
    Done,
    Dismissed, // the person closed the authorization request
    InUse,
    NotThere, // unmounted meanwhile, or gone
    Failed,
};

// What an error name of udisks2 means.
Outcome outcomeOf(const QString &errorName);

// Unmounts the file system at `path` (a udisks2 object), then locks `container`, the encrypted volume it came from (empty: none).
// The lock never asks anything: one the person may not lock without an authorization stays unlocked. No time limit: what is still
// to be written is written first. `then` is called once, unless `context` goes first.
void unmount(const QDBusConnection &bus, const QString &path, const QString &container, QObject *context, std::function<void(Outcome)> then);

// Unlocking an encrypted volume and mounting what it holds, by udiskie-mount with the password command the session's udiskie has
// (grassfield-automount.service): grassfield-askpass asks in the shell's secret sheet and hands the passphrase to udiskie. Files
// never sees it (security review R12; docs/specs/system-dialogs.md, SC7).
QStringList unlockCommand(const QString &device);
// What udiskie-mount's end means. It exits with 1 for a refused passphrase and for a closed request alike: its error line tells.
Outcome unlockOutcome(bool exitedNormally, int exitCode, const QByteArray &errors);
// Runs unlockCommand(). No time limit: a person types a password. The request ends with `context`.
void unlock(const QString &device, QObject *context, std::function<void(Outcome)> then);

} // namespace VolumeActions
