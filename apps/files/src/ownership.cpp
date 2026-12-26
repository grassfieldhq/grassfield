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

#include <algorithm>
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

// The top of a system, this one or another disk's (some have only the second file). A question that fails is a yes, but in a folder
// that can't be looked into.
bool holdsSystem(int folder)
{
    struct stat st{};
    for (const char *file : {"usr/lib/os-release", "etc/os-release"}) {
        const bool found = ::fstatat(folder, file, &st, AT_SYMLINK_NOFOLLOW) == 0;
        if (countsAsSystem(found, errno))
            return true;
    }
    return false;
}

// An access rule beyond the three rows, or one that a folder gives to what is made in it.
bool hasRules(int fd)
{
    const QByteArray name = procName(fd);
    for (const char *rule : {"system.posix_acl_access", "system.posix_acl_default"}) {
        const ssize_t size = ::getxattr(name.constData(), rule, nullptr, 0);
        if (countsAsRule(size, errno))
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

// What a file of the kernel's says; one that isn't there says nothing (no swap, a loop device without a file). `whole` goes false when it
// can't be read.
QByteArray contentOf(const QString &path, bool &whole)
{
    const Fd file(::open(QFile::encodeName(path).constData(), O_RDONLY | O_CLOEXEC));
    if (file < 0) {
        whole = whole && (errno == ENOENT || errno == ENOTDIR);
        return {};
    }
    QByteArray out;
    char part[4096];
    ssize_t length = 0;
    while ((length = ::read(file, part, sizeof part)) > 0)
        out.append(part, length);
    whole = whole && length == 0;
    return out;
}

QByteArrayList namesIn(const QByteArray &folder, bool &whole)
{
    QByteArrayList out;
    DIR *dir = ::opendir(folder.constData());
    if (!dir) {
        whole = whole && (errno == ENOENT || errno == ENOTDIR);
        return out;
    }
    while (const struct dirent *entry = ::readdir(dir)) {
        if (entry->d_name[0] != '.')
            out << entry->d_name;
    }
    ::closedir(dir);
    return out;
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
        const bool closed = fd < 0 && errno == EACCES;
        DIR *dir = fd >= 0 ? ::fdopendir(fd) : nullptr;
        if (!dir) {
            if (fd >= 0)
                ::close(fd);
            if (!closed)
                return stopAt(Stop::Unknown, prefix);
            // Alone, a folder that can't be looked into is taken as it is. The one that a repair of the disk fills is the system's to read, and is
            // empty but after one.
            return !inside || (depth == 1 && top.mountRoot && prefix == "lost+found") || stopAt(Stop::Closed, prefix);
        }
        const std::unique_ptr<DIR, int (*)(DIR *)> closes(dir, ::closedir);
        for (;;) {
            errno = 0;
            const struct dirent *entry = ::readdir(dir);
            if (!entry)
                return errno == 0 || stopAt(Stop::Unknown, prefix);
            if (qstrcmp(entry->d_name, ".") == 0 || qstrcmp(entry->d_name, "..") == 0)
                continue;
            if (interrupted())
                return stopAt(Stop::Interrupted, {});
            const QByteArray at = prefix.isEmpty() ? QByteArray(entry->d_name) : prefix + '/' + entry->d_name;
            const Fd child(::openat(::dirfd(dir), entry->d_name, O_PATH | O_NOFOLLOW | O_CLOEXEC));
            if (child < 0) {
                if (errno == ENOENT || (errno == EACCES && !inside))
                    continue;
                return stopAt(errno == EACCES ? Stop::Closed : Stop::Unknown, prefix);
            }
            Facts facts;
            if (!factsOf(child, facts))
                return stopAt(Stop::Unknown, prefix);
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
        if (elsewhere(facts.id.first, facts.mount, top.id.first, top.mount))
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
        if (hasRules(child))
            return stopAt(Stop::Rules, at);
        out.openToOthers = out.openToOthers || (facts.state.mode & S_IWOTH);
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

static Person personOf(const passwd *pw)
{
    return {pw->pw_uid, pw->pw_gid, pw->pw_name, pw->pw_dir};
}

Sources::Sources()
    : uid(::getuid()), effectiveUid(::geteuid()), gid(::getgid()), effectiveGid(::getegid()), person([](uid_t uid) -> std::optional<Person> {
        // With a buffer of one's own: the interface asks for names too.
        std::vector<char> room(1 << 16);
        passwd entry{};
        passwd *pw = nullptr;
        if (::getpwuid_r(uid, &entry, room.data(), room.size(), &pw) != 0 || !pw)
            return {};
        return personOf(pw);
    })
    , people([]() -> std::optional<QList<Person>> {
        // The list is read with one cursor for the whole process.
        static QMutex one;
        const QMutexLocker lock(&one);
        QList<Person> out;
        ::setpwent();
        while (const passwd *pw = ::getpwent())
            out << personOf(pw);
        ::endpwent();
        // A list without root is no list.
        if (std::none_of(out.cbegin(), out.cend(), [](const Person &person) { return person.uid == 0; }))
            return {};
        return out;
    })
{
}

Account account(const Sources &from)
{
    Account me;
    if (from.uid != from.effectiveUid || from.gid != from.effectiveGid || from.uid == 0)
        return me;
    const std::optional<Person> person = from.person(from.uid);
    if (!person)
        return me;
    me.uid = person->uid;
    me.gid = person->gid;
    char resolved[PATH_MAX];
    if (!person->home.isEmpty() && ::realpath(person->home.constData(), resolved) && qstrcmp(resolved, "/") != 0)
        me.home = resolved;
    std::vector<char> room(1 << 16);
    group own{};
    group *gr = nullptr;
    if (::getgrgid_r(me.gid, &own, room.data(), room.size(), &gr) == 0 && gr) {
        me.group = QFile::decodeName(gr->gr_name);
        for (char **member = gr->gr_mem; member && *member; ++member)
            me.sharedGroup = me.sharedGroup || person->name != *member;
    } else {
        me.group = QString::number(me.gid);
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

Surroundings surroundings(const Sources &from)
{
    Surroundings about;
    about.me = account(from);
    const std::optional<QList<Person>> people = from.people();
    about.whole = people.has_value();
    Id id;
    for (const char *folder : {"/", "/home", "/bin", "/boot", "/dev", "/efi", "/etc", "/lib", "/lib32", "/lib64", "/opt", "/proc", "/root", "/run", "/sbin", "/sys", "/tmp", "/usr", "/var"}) {
        if (idOf(folder, id))
            about.system.insert(id);
    }
    if (idOf(about.me.home, id) && about.system.contains(id))
        about.me.home.clear();
    const auto addHome = [&about](const QByteArray &home, bool ofPeople) {
        char resolved[PATH_MAX];
        Id id;
        if (home.isEmpty() || !::realpath(home.constData(), resolved) || qstrcmp(resolved, "/") == 0 || !idOf(resolved, id))
            return;
        about.homePaths << resolved;
        about.homes.insert(id);
        if (ofPeople)
            about.othersHomes.insert(id);
    };
    constexpr uid_t kFirstPerson = 1000; // UID_MIN of login.defs; below, services, and what is in /srv/http is no one's own
    constexpr uid_t kNobody = 65534;
    for (const Person &person : people.value_or(QList<Person>())) {
        addHome(person.home, person.uid >= kFirstPerson && person.uid != kNobody);
        about.me.sharedGroup = about.me.sharedGroup || (person.gid == about.me.gid && person.uid != about.me.uid);
    }
    // The homes of accounts that are not in the list (systemd-homed, a directory service).
    const QByteArray homes = QFile::encodeName(from.homes);
    for (const QByteArray &name : namesIn(homes, about.whole))
        addHome(homes + '/' + name, true);
    Id mine;
    if (idOf(about.me.home, mine))
        about.othersHomes.remove(mine);
    // "36 35 98:0 /root /mount\040point rw - ext4 /dev/sda1 rw"
    const QByteArrayList lines = contentOf(from.proc + QStringLiteral("/self/mountinfo"), about.whole).split('\n');
    for (const QByteArray &line : lines) {
        const QByteArrayList fields = line.split(' ');
        const qsizetype dash = fields.indexOf("-");
        if (fields.size() < 7 || dash < 0 || dash + 1 >= fields.size() || !keepsOwners(fields.at(dash + 1)))
            continue;
        Mount mount{fields.at(0).toULongLong(), fields.at(2), unescaped(fields.at(3)), unescaped(fields.at(4)), false, false};
        // A disk mounted right there, for a repair, is one of those too: its folders are.
        mount.place = inPlace(mount.point, about.me.home) || mount.point == about.me.home || mount.point == "/mnt" || mount.point == "/media" || mount.point == "/srv";
        mount.unseen = !mount.place && !idOf(mount.point, id);
        if (!mount.place && !mount.unseen)
            about.system.insert(id);
        about.mounts << mount;
    }
    const QByteArrayList swaps = contentOf(from.proc + QStringLiteral("/swaps"), about.whole).split('\n').mid(1);
    for (const QByteArray &line : swaps) {
        const QByteArray path = unescaped(line.left(line.indexOf(' ')));
        if (!path.isEmpty() && idOf(path, id))
            about.busy.insert(id);
    }
    const QString blocks = from.sys + QStringLiteral("/block/");
    for (const QByteArray &name : namesIn(QFile::encodeName(blocks), about.whole)) {
        if (!name.startsWith("loop"))
            continue;
        const QByteArray path = contentOf(blocks + QFile::decodeName(name) + QStringLiteral("/loop/backing_file"), about.whole);
        if (path.endsWith('\n') && idOf(path.chopped(1), id))
            about.busy.insert(id);
    }
    about.linksProtected = contentOf(from.proc + QStringLiteral("/sys/fs/protected_hardlinks"), about.whole).trimmed() == "1";
    return about;
}

int pin(const QByteArray &path)
{
    const int fd = ::open(path.constData(), O_PATH | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0)
        return -errno;
    if (fd > STDERR_FILENO)
        return fd;
    const int above = ::fcntl(fd, F_DUPFD_CLOEXEC, STDERR_FILENO + 1);
    const int error = errno;
    ::close(fd);
    return above < 0 ? -error : above;
}

bool elsewhere(quint64 device, quint64 mount, quint64 topDevice, quint64 topMount)
{
    return device != topDevice || mount != topMount;
}

bool countsAsRule(ssize_t size, int error)
{
    return size >= 0 || (error != ENODATA && error != ENOTSUP);
}

bool countsAsSystem(bool found, int error)
{
    return found || (error != ENOENT && error != ENOTDIR && error != EACCES && error != ELOOP);
}

// What this computer has mounted outside the places is somewhere in the folder `path` of `mount`: whoever owns a folder above can put
// something else in its place. Or `path` is in it, when its mount point can't be looked at, which would have told it. Said by the list of
// mounts alone, so of a folder that can't be looked into too. `place`: where people keep their files, above `path`.
static bool amongTheSystems(const QByteArray &path, const QByteArray &place, const Mount &mount, const QList<Mount> &mounts)
{
    const auto bare = [](const QByteArray &folder) { return folder == "/" ? QByteArray() : folder; };
    const auto within = [](const QByteArray &folder, const QByteArray &top) { return folder == top || folder.startsWith(top + '/'); };
    const QByteArray point = bare(mount.point);
    if (!within(path, point))
        return true; // not where the list says
    const QByteArray inside = bare(mount.root) + path.mid(point.size());
    const QByteArray from = bare(mount.root) + (within(place, point) ? place.mid(point.size()) : QByteArray());
    return std::any_of(mounts.cbegin(), mounts.cend(), [&](const Mount &other) {
        const QByteArray root = bare(other.root);
        return !other.place && other.id != mount.id && other.disk == mount.disk && (within(root, inside) || (other.unseen && within(inside, root) && within(root, from)));
    });
}

Look look(int fd, const Surroundings &about, bool enclosed, const std::function<bool()> &interrupted)
{
    Look out;
    const auto stopped = [&out](Stop stop) {
        out.stop = stop;
        return out;
    };
    Facts facts;
    if (fd < 0)
        return stopped(fd == -ENOENT || fd == -ENOTDIR ? Stop::Gone : Stop::Unknown);
    if (!factsOf(fd, facts))
        return stopped(Stop::Unknown);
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
    if (!about.whole)
        return stopped(Stop::Unknown);

    // The folders it is in, from the place down to the item itself.
    const QByteArrayList parts = out.path.split('/').mid(1);
    QByteArray at;
    for (int i = 0; i < parts.size(); ++i) {
        at += '/' + parts.at(i);
        if (i < depth - 1)
            continue;
        const Fd folder(::open(at.constData(), O_PATH | O_NOFOLLOW | O_CLOEXEC));
        Facts here;
        if (folder < 0)
            return stopped(errno == ENOENT || errno == ENOTDIR ? Stop::Changed : Stop::Unknown);
        if (!factsOf(folder, here))
            return stopped(Stop::Unknown);
        if (i == parts.size() - 1 && here.id != facts.id)
            return stopped(Stop::Changed);
        if (about.system.contains(here.id))
            return stopped(Stop::System);
        // Another disk's system, a system in the home of that one: of each, only what is in its "home" can be taken.
        if (S_ISDIR(here.state.mode) && holdsSystem(folder) && (parts.size() < i + 3 || parts.at(i + 1) != "home"))
            return stopped(Stop::System);
        if (about.othersHomes.contains(here.id))
            return stopped(Stop::Home);
    }
    const auto mount = std::find_if(about.mounts.cbegin(), about.mounts.cend(), [&facts](const Mount &m) { return m.id == facts.mount; });
    if (mount == about.mounts.cend() && !about.anyDisk)
        return stopped(Stop::Disk);
    if (mount != about.mounts.cend() && amongTheSystems(out.path, '/' + parts.first(depth).join('/'), *mount, about.mounts))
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
    out.openToOthers = facts.state.mode & S_IWOTH;
    if (!out.folder)
        return mine ? stopped(Stop::Nothing) : (out.count = 1, out);
    if (enclosed && !about.linksProtected)
        return stopped(Stop::Unprotected);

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
    const bool known = factsOf(pinned, facts);
    const bool mine = facts.state.uid == me;
    // A walk that stopped midway leaves the folder itself, changed last, to someone else: what it holds counts all the same.
    if (!known || facts.mount != mount || (!mine && !S_ISDIR(facts.state.mode)))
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
    const bool closed = mine && (mode & (S_IRUSR | S_IXUSR)) != (S_IRUSR | S_IXUSR);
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
