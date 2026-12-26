#pragma once

#include <QList>
#include <QString>
#include <QStringList>

// Used By… (docs/specs/files.md "The Files tools of lot 9"; R-6.14.6, ADR-0079 section 3.1): the person's own processes that hold an
// item open, read from /proc: an open file, the working directory, the root, the program itself or a file mapped in memory.
// Nothing is opened, followed or signalled: the links of /proc are read, and an item is known by its path, or by its device and
// inode (another name of the same file). A process whose links can't be read (another account's, or one that hides its own) is
// not in the list, and no one can tell more: the sheet says so. Qt Core only; unit-tested in tests/unit/files/tst_usedby.cpp.
namespace UsedBy
{
struct Holder {
    int pid = 0;
    // The program's file name (its first 15 letters when only its name in /proc can be read).
    QString process;
    // The desktop entry id its systemd unit was named after ("" when it is not in an application's unit).
    QString appId;
    // Which of the items asked about it holds, the first one.
    int item = 0;
};

// The processes that hold one of `paths` open, or anything inside a folder or a volume among them. On a worker thread: it reads
// every process of the account. `proc` is a test's own tree.
QList<Holder> holders(const QStringList &paths, const QString &proc = QStringLiteral("/proc"));

// The desktop entry id in a systemd unit's name ("app-Hyprland-org.kde.kate-1a2b3c4d.scope", "app-foot@1a2b3c4d.service": the
// names of the XDG desktop environment specification for systemd), "" for any other unit.
QString appIdOfUnit(const QString &unit);
} // namespace UsedBy
