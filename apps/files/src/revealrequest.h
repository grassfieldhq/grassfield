#pragma once

#include <QString>
#include <QStringList>

// What an org.freedesktop.FileManager1 call becomes (ADR-0082): the command that shows its addresses in Files, or the error the
// caller gets. The addresses come from other applications: only this computer's files are kept, nothing is looked at on the disk,
// and what comes out can only show (grassfield-files --select, --info, or a folder), never open. Pure, Qt Core only.
namespace RevealRequest
{

enum class Method { Folders, Items, Properties };

constexpr int kMaxAddresses = 100;
constexpr int kMaxWindows = 10;
constexpr int kMaxAddressLength = 3 * 4096; // PATH_MAX, each byte percent-encoded
constexpr int kMaxTokenLength = 256;

struct Plan {
    QStringList arguments; // of grassfield-files; empty with an error
    QString errorName;
    QString errorText;
};

// `host`: this computer's name (a file: address may carry it).
Plan plan(Method method, const QStringList &addresses, const QString &host);

// The command that starts Files with `arguments` in the user's service manager: a unit of its own, with the session's environment.
// `startupId` becomes its activation token when it can be one.
QStringList command(const QStringList &arguments, const QString &startupId);

} // namespace RevealRequest
