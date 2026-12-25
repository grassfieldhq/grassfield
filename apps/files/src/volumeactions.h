#pragma once

#include <QDBusConnection>
#include <QString>

#include <functional>

class QObject;

// Unmounting a volume through udisks2 (R-6.13.11), for the volumes that are not ejected: an internal disk, whose drive must not be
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

} // namespace VolumeActions
