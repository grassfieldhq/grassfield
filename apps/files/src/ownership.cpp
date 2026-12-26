#include "ownership.h"

#include <QFile>
#include <QHash>
#include <QMutex>

#include <cerrno>
#include <climits>
#include <cstdlib>
#include <dirent.h>
#include <fcntl.h>
#include <grp.h>
#include <pwd.h>
#include <sys/stat.h>
#include <sys/statfs.h>
#include <sys/statvfs.h>
#include <sys/sysmacros.h>
#include <sys/xattr.h>
#include <unistd.h>

#include <memory>
#include <vector>

namespace Ownership
{
namespace
{
constexpr int kMostFolders = 200; // inside one another: two descriptors each

QByteArray procName(int fd)
{
    return QByteArrayLiteral("/proc/self/fd/") + QByteArray::number(fd);
}

class Fd
{
public:
    explicit Fd(int fd = -1) : m_fd(fd) {}
    ~Fd()
    {
        if (m_fd >= 0)
            ::close(m_fd);
    }
    Fd(const Fd &) = delete;
    Fd &operator=(const Fd &) = delete;
    operator int() const { return m_fd; }

private:
    int m_fd;
};

struct Facts {
    Id id;
    State state;
    quint64 mount = 0;
    bool mountRoot = false;
};

// Of the pinned item itself. False when the kernel doesn't say which mount it is on: then nothing is taken.
bool factsOf(int fd, Facts &out)
{
    struct statx st;
    if (::statx(fd, "", AT_EMPTY_PATH | AT_SYMLINK_NOFOLLOW, STATX_BASIC_STATS | STATX_MNT_ID, &st) != 0 || !(st.stx_mask & STATX_MNT_ID))
        return false;
    out.id = {quint64(makedev(st.stx_dev_major, st.stx_dev_minor)), quint64(st.stx_ino)};
    out.state = {uid_t(st.stx_uid), gid_t(st.stx_gid), unsigned(st.stx_mode), quint64(st.stx_nlink)};
    out.mount = st.stx_mnt_id;
    out.mountRoot = (st.stx_attributes_mask & STATX_ATTR_MOUNT_ROOT) && (st.stx_attributes & STATX_ATTR_MOUNT_ROOT);
    return true;
}

bool idOf(const QByteArray &path, Id &out)
{
    struct stat st{};
    if (::stat(path.constData(), &st) != 0)
        return false;
    out = {quint64(st.st_dev), quint64(st.st_ino)};
    return true;
}

// The top of a system, this one or another disk's (some have only the second file).
bool holdsSystem(int folder)
{
    struct stat st{};
    return ::fstatat(folder, "usr/lib/os-release", &st, AT_SYMLINK_NOFOLLOW) == 0 || ::fstatat(folder, "etc/os-release", &st, AT_SYMLINK_NOFOLLOW) == 0;
}

// An access rule beyond the three rows, or one that a folder gives to what is made in it. An answer that is no answer counts as one.
bool hasRules(int fd)
{
    const QByteArray name = procName(fd);
    for (const char *rule : {"system.posix_acl_access", "system.posix_acl_default"}) {
        if (::getxattr(name.constData(), rule, nullptr, 0) >= 0 || (errno != ENODATA && errno != ENOTSUP))
            return true;
    }
    return false;
}

bool keepsOwners(quint32 type)
{
    switch (type) {
    case 0xEF53: // ext2, ext3, ext4
    case 0x9123683E: // btrfs
    case 0x58465342: // xfs
    case 0xF2F52010: // f2fs
    case 0xCA451A4E: // bcachefs
    case 0x2FC12FC1: // zfs
    case 0x3153464A: // jfs
    case 0x52654973: // reiserfs
    case 0x3434: // nilfs2
        return true;
    default:
        return false;
    }
}

// Mount points are looked at only on these: a network's or a program's could keep the thread for ever, and is no disk to take from.
bool keepsOwners(const QByteArray &name)
{
    static const QByteArrayList kNames{"ext2", "ext3", "ext4", "btrfs", "xfs", "f2fs", "bcachefs", "zfs", "jfs", "reiserfs", "nilfs2"};
    return kNames.contains(name);
}

QByteArray contentOf(const QString &path)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

struct Walk {
    const Surroundings &about;
    const std::function<bool()> &interrupted;
    Facts top;
    Look &out;
    QHash<Id, std::pair<quint64, QByteArray>> names; // of the files that have several: how many were met, and one of them

    bool stopAt(Stop stop, const QByteArray &at)
    {
        out.stop = stop;
        out.at = at;
        return false;
    }

    // Each item of `folder`, `inside`: and what they hold.
    bool folder(int pinned, const QByteArray &prefix, int depth, bool inside)
    {
        if (inside && depth >= kMostFolders)
            return stopAt(Stop::Deep, {});
        const int fd = ::open(procName(pinned).constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC);
        DIR *dir = fd >= 0 ? ::fdopendir(fd) : nullptr;
        if (!dir) {
            if (fd >= 0)
                ::close(fd);
            // Taken alone, a folder that can't be looked into is taken as it is.
            return inside ? stopAt(Stop::Closed, prefix) : true;
        }
        const std::unique_ptr<DIR, int (*)(DIR *)> closes(dir, ::closedir);
        for (;;) {
            errno = 0;
            const struct dirent *entry = ::readdir(dir);
            if (!entry)
                return errno == 0 || !inside || stopAt(Stop::Closed, prefix);
            if (qstrcmp(entry->d_name, ".") == 0 || qstrcmp(entry->d_name, "..") == 0)
                continue;
            if (interrupted())
                return stopAt(Stop::Interrupted, {});
            const QByteArray at = prefix.isEmpty() ? QByteArray(entry->d_name) : prefix + '/' + entry->d_name;
            const Fd child(::openat(::dirfd(dir), entry->d_name, O_PATH | O_NOFOLLOW | O_CLOEXEC));
            Facts facts;
            if (child < 0 || !factsOf(child, facts)) {
                if (!inside || errno == ENOENT)
                    continue;
                return stopAt(Stop::Closed, prefix);
            }
            if (S_ISDIR(facts.state.mode)) {
                if (about.system.contains(facts.id) || holdsSystem(child))
                    return stopAt(Stop::System, at);
                if (about.homes.contains(facts.id))
                    return stopAt(Stop::Home, at);
            }
            if (inside && !item(child, facts, at, depth))
                return false;
        }
    }

    bool item(int child, const Facts &facts, const QByteArray &at, int depth)
    {
        const mode_t kind = facts.state.mode & S_IFMT;
        if (facts.mount != top.mount || facts.id.first != top.id.first)
            return stopAt(Stop::Mounted, at);
        if (facts.state.uid != about.me.uid)
            ++out.count;
        if (kind == S_IFLNK)
            return true;
        if (kind != S_IFDIR && kind != S_IFREG) {
            const bool device = kind == S_IFBLK || kind == S_IFCHR;
            return device || facts.state.uid != about.me.uid ? stopAt(Stop::Special, at) : true;
        }
        if (about.busy.contains(facts.id))
            return stopAt(Stop::InUse, at);
        // The folder that a repair of the disk fills is the system's to read, and is empty but after one.
        if (kind == S_IFDIR && depth == 0 && top.mountRoot && at == "lost+found")
            return true;
        if (hasRules(child))
            return stopAt(Stop::Rules, at);
        if (kind == S_IFREG) {
            if (facts.state.names > 1) {
                auto &met = names[facts.id];
                if (++met.first == facts.state.names)
                    names.remove(facts.id);
                else
                    met.second = at;
            }
            return true;
        }
        out.openToOthers = out.openToOthers || (facts.state.mode & S_IWOTH);
        return folder(child, at, depth + 1, true);
    }
};
} // namespace

QByteArray unescaped(const QByteArray &text)
{
    QByteArray out;
    out.reserve(text.size());
    for (qsizetype i = 0; i < text.size(); ++i) {
        bool octal = false;
        const int value = text.at(i) == '\\' && i + 3 < text.size() ? text.mid(i + 1, 3).toInt(&octal, 8) : 0;
        if (octal) {
            out += char(value);
            i += 3;
        } else {
            out += text.at(i);
        }
    }
    return out;
}

Account account()
{
    Account me;
    if (::getuid() != ::geteuid() || ::getgid() != ::getegid() || ::getuid() == 0)
        return me;
    // The calls with a buffer of one's own: the interface asks for names too.
    std::vector<char> room(1 << 16);
    passwd entry{};
    passwd *pw = nullptr;
    if (::getpwuid_r(::getuid(), &entry, room.data(), room.size(), &pw) != 0 || !pw || pw->pw_uid == 0)
        return me;
    me.uid = pw->pw_uid;
    me.gid = pw->pw_gid;
    const QByteArray name(pw->pw_name);
    char resolved[PATH_MAX];
    if (pw->pw_dir && ::realpath(pw->pw_dir, resolved) && qstrcmp(resolved, "/") != 0)
        me.home = resolved;
    group own{};
    group *gr = nullptr;
    if (::getgrgid_r(me.gid, &own, room.data(), room.size(), &gr) == 0 && gr) {
        me.group = QFile::decodeName(gr->gr_name);
        for (char **member = gr->gr_mem; member && *member; ++member)
            me.sharedGroup = me.sharedGroup || name != *member;
    }
    return me;
}

QString nameOf(uid_t uid)
{
    std::vector<char> room(1 << 16);
    passwd entry{};
    passwd *pw = nullptr;
    return ::getpwuid_r(uid, &entry, room.data(), room.size(), &pw) == 0 && pw ? QFile::decodeName(pw->pw_name) : QString::number(uid);
}

bool inPlace(const QByteArray &path, const QByteArray &home, int *depth)
{
    const QByteArrayList parts = path.split('/').mid(1);
    if (!path.startsWith('/') || parts.contains(QByteArray()) || parts.contains("..") || parts.contains("."))
        return false;
    int place = -1;
    if (home.size() > 1 && path.startsWith(home + '/'))
        place = int(home.count('/'));
    else if (parts.size() > 3 && parts.at(0) == "run" && parts.at(1) == "media")
        place = 3;
    else if (parts.size() > 1 && (parts.at(0) == "media" || parts.at(0) == "mnt" || parts.at(0) == "srv"))
        place = 1;
    if (depth)
        *depth = place;
    return place > 0;
}

Surroundings surroundings()
{
    // The list of accounts is read with one cursor for the whole process.
    static QMutex one;
    const QMutexLocker lock(&one);
    Surroundings about;
    about.me = account();
    Id id;
    for (const char *folder : {"/", "/home", "/bin", "/boot", "/dev", "/efi", "/etc", "/lib", "/lib32", "/lib64", "/opt", "/proc", "/root", "/run", "/sbin", "/sys", "/tmp", "/usr", "/var"}) {
        if (idOf(folder, id))
            about.system.insert(id);
    }
    if (idOf(about.me.home, id) && about.system.contains(id))
        about.me.home.clear();
    ::setpwent();
    while (const passwd *pw = ::getpwent()) {
        char resolved[PATH_MAX];
        if (!pw->pw_dir || !::realpath(pw->pw_dir, resolved) || qstrcmp(resolved, "/") == 0)
            continue;
        about.homePaths << resolved;
        if (idOf(resolved, id))
            about.homes.insert(id);
        if (pw->pw_gid == about.me.gid && pw->pw_uid != about.me.uid)
            about.me.sharedGroup = true;
    }
    ::endpwent();
    // The homes of accounts that are not in the list (systemd-homed, a directory service).
    if (DIR *dir = ::opendir("/home")) {
        while (const struct dirent *entry = ::readdir(dir)) {
            if (entry->d_name[0] != '.' && idOf(QByteArrayLiteral("/home/") + entry->d_name, id))
                about.homes.insert(id);
        }
        ::closedir(dir);
    }
    // "36 35 98:0 /root /mount\040point rw - ext4 /dev/sda1 rw"
    const QByteArrayList mounts = contentOf(QStringLiteral("/proc/self/mountinfo")).split('\n');
    for (const QByteArray &line : mounts) {
        const QByteArrayList fields = line.split(' ');
        const qsizetype dash = fields.indexOf("-");
        if (fields.size() < 7 || dash < 0 || dash + 1 >= fields.size() || !keepsOwners(fields.at(dash + 1)))
            continue;
        const QByteArray point = unescaped(fields.at(4));
        if (!inPlace(point, about.me.home) && point != about.me.home && idOf(point, id))
            about.system.insert(id);
    }
    const QByteArrayList swaps = contentOf(QStringLiteral("/proc/swaps")).split('\n').mid(1);
    for (const QByteArray &line : swaps) {
        const QByteArray path = unescaped(line.left(line.indexOf(' ')));
        if (!path.isEmpty() && idOf(path, id))
            about.busy.insert(id);
    }
    if (DIR *dir = ::opendir("/sys/block")) {
        while (const struct dirent *entry = ::readdir(dir)) {
            if (qstrncmp(entry->d_name, "loop", 4) != 0)
                continue;
            const QByteArray path = contentOf(QStringLiteral("/sys/block/%1/loop/backing_file").arg(QFile::decodeName(entry->d_name)));
            if (path.endsWith('\n') && idOf(path.chopped(1), id))
                about.busy.insert(id);
        }
        ::closedir(dir);
    }
    about.linksProtected = contentOf(QStringLiteral("/proc/sys/fs/protected_hardlinks")).trimmed() == "1";
    return about;
}

Look look(int fd, const Surroundings &about, bool enclosed, const std::function<bool()> &interrupted)
{
    Look out;
    const auto stopped = [&out](Stop stop) {
        out.stop = stop;
        return out;
    };
    Facts facts;
    if (fd < 0 || !factsOf(fd, facts))
        return stopped(Stop::Gone);
    out.state = facts.state;
    out.folder = S_ISDIR(facts.state.mode);
    if (facts.state.names == 0)
        return stopped(Stop::Gone);
    if (!out.folder && !S_ISREG(facts.state.mode))
        return stopped(Stop::Special);
    char real[PATH_MAX];
    const ssize_t length = ::readlink(procName(fd).constData(), real, sizeof real);
    if (length <= 0 || size_t(length) >= sizeof real)
        return stopped(Stop::Place);
    out.path = QByteArray(real, length);
    int depth = 0;
    if (about.me.uid == 0 || !inPlace(out.path, about.me.home, &depth))
        return stopped(Stop::Place);

    // The folders it is in, from the place down to the item itself.
    const QByteArrayList parts = out.path.split('/').mid(1);
    QByteArray at;
    int system = -1; // where another disk's system begins
    for (int i = 0; i < parts.size(); ++i) {
        at += '/' + parts.at(i);
        if (i < depth)
            continue;
        const Fd folder(::open(at.constData(), O_PATH | O_NOFOLLOW | O_CLOEXEC));
        Facts here;
        if (folder < 0 || !factsOf(folder, here))
            return stopped(Stop::Changed);
        if (i == parts.size() - 1 && here.id != facts.id)
            return stopped(Stop::Changed);
        if (about.system.contains(here.id))
            return stopped(Stop::System);
        if (system < 0 && S_ISDIR(here.state.mode) && holdsSystem(folder))
            system = i;
    }
    if (system >= 0 && (parts.size() < system + 3 || parts.at(system + 1) != "home"))
        return stopped(Stop::System);
    if (about.homes.contains(facts.id))
        return stopped(Stop::Home);
    for (const QByteArray &home : about.homePaths) {
        if (home.startsWith(out.path + '/'))
            return stopped(Stop::Home);
    }
    if (about.busy.contains(facts.id))
        return stopped(Stop::InUse);

    struct statfs fs{};
    if (::fstatfs(fd, &fs) != 0 || (!about.anyDisk && !keepsOwners(quint32(fs.f_type))))
        return stopped(Stop::Disk);
    if (quint64(fs.f_flags) & ST_RDONLY)
        return stopped(Stop::ReadOnly);
    if (!out.folder && facts.state.names > 1)
        return stopped(Stop::Names);
    if (hasRules(fd))
        return stopped(Stop::Rules);
    const bool mine = facts.state.uid == about.me.uid;
    if (!out.folder)
        return mine ? stopped(Stop::Nothing) : (out.count = 1, out);
    if (enclosed && !about.linksProtected)
        return stopped(Stop::Unprotected);

    out.openToOthers = facts.state.mode & S_IWOTH;
    out.count = mine ? 0 : 1;
    Walk walk{about, interrupted, facts, out, {}};
    if (!walk.folder(fd, {}, 0, enclosed))
        return out;
    if (!walk.names.isEmpty()) {
        out.at = walk.names.constBegin()->second;
        return stopped(Stop::Names);
    }
    return out.count == 0 ? stopped(Stop::Nothing) : out;
}

QStringList command(const Account &me, bool enclosed)
{
    QStringList out{QStringLiteral("--disable-internal-agent"), QStringLiteral("/usr/bin/chown")};
    if (enclosed)
        out << QStringLiteral("-R") << QStringLiteral("-H") << QStringLiteral("-h");
    return out << QStringLiteral("--") << QStringLiteral("+%1:+%2").arg(QString::number(me.uid), QString::number(me.gid))
               << (enclosed ? QStringLiteral("/proc/self/fd/0/.") : QStringLiteral("/proc/self/fd/0"));
}

namespace
{
void clearBits(int pinned, uid_t me, quint64 mount, const std::function<bool()> &interrupted, int depth)
{
    Facts facts;
    if (!factsOf(pinned, facts) || facts.state.uid != me || facts.mount != mount)
        return;
    const QByteArray self = procName(pinned);
    const unsigned mode = facts.state.mode & 07777;
    if (S_ISREG(facts.state.mode)) {
        if (mode & (S_ISUID | S_ISGID))
            (void)::chmod(self.constData(), mode & ~unsigned(S_ISUID | S_ISGID));
        return;
    }
    if (!S_ISDIR(facts.state.mode) || depth >= kMostFolders)
        return;
    const bool closed = (mode & (S_IRUSR | S_IXUSR)) != (S_IRUSR | S_IXUSR);
    if (closed && ::chmod(self.constData(), mode | S_IRUSR | S_IXUSR) != 0)
        return;
    const int fd = ::open(self.constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    DIR *dir = fd >= 0 ? ::fdopendir(fd) : nullptr;
    if (!dir && fd >= 0)
        ::close(fd);
    while (const struct dirent *entry = dir && !interrupted() ? ::readdir(dir) : nullptr) {
        if (qstrcmp(entry->d_name, ".") == 0 || qstrcmp(entry->d_name, "..") == 0)
            continue;
        const Fd child(::openat(::dirfd(dir), entry->d_name, O_PATH | O_NOFOLLOW | O_CLOEXEC));
        if (child >= 0)
            clearBits(child, me, mount, interrupted, depth + 1);
    }
    if (dir)
        ::closedir(dir);
    if (closed)
        (void)::chmod(self.constData(), mode);
}
} // namespace

void clearSpecialBits(int fd, uid_t me, const std::function<bool()> &interrupted)
{
    Facts facts;
    if (factsOf(fd, facts))
        clearBits(fd, me, facts.mount, interrupted, 0);
}

bool othersIn(const QByteArray &folder, uid_t me, int most)
{
    DIR *dir = ::opendir(folder.constData());
    bool found = false;
    int seen = 0;
    while (const struct dirent *entry = dir && !found && seen++ < most ? ::readdir(dir) : nullptr) {
        struct stat st{};
        found = qstrcmp(entry->d_name, "..") != 0 && ::fstatat(::dirfd(dir), entry->d_name, &st, AT_SYMLINK_NOFOLLOW) == 0 && st.st_uid != me;
    }
    if (dir)
        ::closedir(dir);
    return found;
}

} // namespace Ownership
