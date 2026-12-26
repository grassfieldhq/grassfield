#pragma once

#include <QByteArray>
#include <QList>
#include <QSet>
#include <QString>
#include <QStringList>

#include <functional>
#include <optional>
#include <sys/types.h>
#include <utility>

// "Take Ownership…" (ADR-0092, docs/specs/files.md "Taking ownership"): what may become the person's, what is refused and why, and the
// two commands that the system runs. No process is started here and nothing is changed, but for clearSpecialBits, which works on
// the person's own files. Everything that reads the disk is for a worker. Tests: tests/unit/files/tst_ownership.cpp.
namespace Ownership
{

// Device and inode.
using Id = std::pair<quint64, quint64>;

// An account as the system's list has it.
struct Person {
    uid_t uid = 0;
    gid_t gid = 0;
    QByteArray name;
    QByteArray home;
};

// Where the system says what it has. Tests give their own.
struct Sources {
    QString proc = QStringLiteral("/proc");
    QString sys = QStringLiteral("/sys");
    QString homes = QStringLiteral("/home");
    uid_t uid;
    uid_t effectiveUid;
    gid_t gid;
    gid_t effectiveGid;
    std::function<std::optional<Person>(uid_t)> person;
    std::function<std::optional<QList<Person>>()> people; // all those that can be listed: for a worker, the list may come from a server
    Sources();
};

struct Account {
    uid_t uid = 0;
    gid_t gid = 0;
    QByteArray home; // its real path; empty when it can't be one (missing, "/", a folder of the system)
    QString group;
    bool sharedGroup = false; // the person's own group has other members
};

enum class Stop {
    None,
    Gone,
    Special, // a link, a device, a socket, a pipe
    Place, // not where the person keeps files
    System,
    Home,
    Names, // hard links
    InUse, // swap, a loop device
    Rules, // an ACL
    Disk, // keeps no owners, as far as is known
    ReadOnly,
    Mounted,
    Closed, // a folder that can't be looked into
    Unknown, // the look itself failed
    Deep,
    Unprotected, // fs.protected_hardlinks is not 1
    Changed, // no longer what was shown
    Nothing, // all the person's already
    Interrupted,
};

// A line of mountinfo. A Btrfs disk has one `disk` whatever the volume, where stat() has one device for each.
struct Mount {
    quint64 id = 0;
    QByteArray disk;
    QByteArray root; // the folder of the disk that is mounted
    QByteArray point;
    bool place = false; // where people keep their files
    bool unseen = false; // its point can't be looked at from this account
};

// What this computer has that is nobody's to take.
struct Surroundings {
    Account me;
    QSet<Id> system; // "/", "/home", the system's folders, the mount points outside the places
    QList<Mount> mounts;
    QSet<Id> homes;
    QSet<Id> othersHomes; // of people, not of services: what is in them is theirs
    QByteArrayList homePaths;
    QSet<Id> busy;
    bool linksProtected = false;
    bool whole = true; // false: a part of all this could not be read
    bool anyDisk = false; // tests: the file system of the test folder, whatever it is
};

struct State {
    uid_t uid = 0;
    gid_t gid = 0;
    unsigned mode = 0;
    quint64 names = 0;
    bool operator==(const State &o) const { return uid == o.uid && gid == o.gid && mode == o.mode && names == o.names; }
};

struct Look {
    Stop stop = Stop::None;
    QByteArray at; // the name inside the folder that stopped it, empty for the item itself
    QByteArray path; // where the item really is
    State state;
    bool folder = false;
    qint64 count = 0; // the items that change owner
    bool openToOthers = false; // anyone can write in it, or in something inside
};

// The person's account, asked by its number alone (sharedGroup needs the list: see surroundings). `uid` 0 (root, or ids that differ): nothing
// is offered.
Account account(const Sources &from = Sources());

// The name of an account, or its number.
QString nameOf(uid_t uid);

// Where people keep their files: inside `home`, /run/media/<name>/<disk>, and in the folders of /media, /mnt and /srv. `depth` is then
// the number of parts of the path that are the place itself (/home/ada is 2, /run/media/ada is 3).
bool inPlace(const QByteArray &path, const QByteArray &home, int *depth = nullptr);

// Reads what this computer has (accounts, mounts, swap, loop devices, the kernel's setting).
Surroundings surroundings(const Sources &from = Sources());

// Pins the item of `path`, never a link's target: a descriptor above the three standard ones, which a program's start puts to use, or
// -errno.
int pin(const QByteArray &path);

// An item of `device` on the mount `mount` is not on the disk that the look began on: another mount of the same device (a bind mount), or
// another device under the same mount (a Btrfs volume).
bool elsewhere(quint64 device, quint64 mount, quint64 topDevice, quint64 topMount);

// What asking for an access rule answered: an answer that is no answer counts as a rule.
bool countsAsRule(ssize_t size, int error);
// The same of asking for a file that only the top of a system has; but a folder that can't be looked into says nothing.
bool countsAsSystem(bool found, int error);

// Whether the item pinned as `fd` (O_PATH | O_NOFOLLOW) may become the person's, `enclosed`: with everything in it.
Look look(int fd, const Surroundings &about, bool enclosed, const std::function<bool()> &interrupted);

// The arguments of pkexec, whose standard input is the pinned item.
QStringList command(const Account &me, bool enclosed);

// The setuid and setgid bits of the person's files, in the folder pinned as `fd` or of that file: the kernel leaves setgid on a file whose
// group can't run it. A folder of theirs that they can't enter is opened for the time of it.
void clearSpecialBits(int fd, uid_t me, const std::function<bool()> &interrupted);

// Something of someone else's among the first items of `folder` (its own list only, `most` of them).
bool othersIn(const QByteArray &folder, uid_t me, int most = 2000);

// "\040" and the like, as the kernel writes a path in mountinfo and swaps.
QByteArray unescaped(const QByteArray &text);

} // namespace Ownership
