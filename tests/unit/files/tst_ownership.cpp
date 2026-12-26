// What may become the person's, what is refused and why (ADR-0092; apps/files/src/ownership.h). Those with mounts, and a few more, run as root only, in a
// throwaway system: run them there after any change to these rules. Part of files-unit-tests.
#include "../../../apps/files/src/ownership.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <gtest/gtest.h>

#include <cerrno>
#include <fcntl.h>
#include <grp.h>
#include <sched.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <sys/wait.h>
#include <sys/xattr.h>
#include <unistd.h>

#include <functional>
#include <memory>
#include <optional>
#include <vector>

using namespace Ownership;

namespace
{
// A home folder of someone who is not the one running the test: all that the test makes in it is someone else's.
class OwnershipTest : public ::testing::Test
{
protected:
    void SetUp() override
    {
        const QString base = qEnvironmentVariable("GRASSFIELD_TEST_TMP", QDir::tempPath());
        dir = std::make_unique<QTemporaryDir>(base + QStringLiteral("/ownershipXXXXXX"));
        ASSERT_TRUE(dir->isValid());
        about.me.uid = ::geteuid() + 1;
        about.me.gid = ::getegid();
        about.me.home = QFile::encodeName(QFileInfo(dir->path()).canonicalFilePath());
        about.linksProtected = true;
        about.anyDisk = true;
        // Among mounts, someone else looks.
        if (::geteuid() == 0) {
            ASSERT_EQ(::chmod(about.me.home.constData(), 0755), 0);
        }
    }

    QByteArray at(const char *name) const { return about.me.home + '/' + name; }
    QByteArray folder(const char *name)
    {
        EXPECT_TRUE(QDir().mkpath(QFile::decodeName(at(name))));
        return at(name);
    }
    QByteArray file(const char *name, mode_t mode = 0644)
    {
        QDir().mkpath(QFileInfo(QFile::decodeName(at(name))).path());
        const int fd = ::open(at(name).constData(), O_CREAT | O_WRONLY | O_CLOEXEC, 0644);
        EXPECT_GE(fd, 0);
        EXPECT_EQ(::fchmod(fd, mode), 0);
        ::close(fd);
        return at(name);
    }
    Look see(const QByteArray &path, bool enclosed = false)
    {
        const int fd = pin(path);
        const Look look = Ownership::look(fd, about, enclosed, [] { return false; });
        if (fd >= 0)
            ::close(fd);
        return look;
    }
    static Id idOf(const QByteArray &path)
    {
        struct stat st{};
        EXPECT_EQ(::stat(path.constData(), &st), 0);
        return {quint64(st.st_dev), quint64(st.st_ino)};
    }
    static unsigned modeOf(const QByteArray &path)
    {
        struct stat st{};
        EXPECT_EQ(::lstat(path.constData(), &st), 0);
        return st.st_mode & 07777;
    }
    // rw- for one more account, as setfacl writes it.
    static bool rule(const QByteArray &path, const char *name = "system.posix_acl_access")
    {
        struct Entry {
            quint16 tag;
            quint16 rights;
            quint32 id;
        };
        struct {
            quint32 version = 2;
            Entry entries[5] = {{0x01, 6, ~0u}, {0x02, 6, 4321}, {0x04, 4, ~0u}, {0x10, 6, ~0u}, {0x20, 0, ~0u}};
        } acl;
        return ::setxattr(path.constData(), name, &acl, sizeof acl, 0) == 0;
    }

    // `prepare` in mounts of its own, then `see` as someone who is no one (uid 1500): the reason it answers. -1 where this can't be done.
    int amongMounts(const std::function<bool()> &prepare, const std::function<int()> &answer)
    {
        if (::geteuid() != 0)
            return -1;
        const pid_t child = ::fork();
        if (child == 0) {
            if (::unshare(CLONE_NEWNS) != 0 || ::mount(nullptr, "/", nullptr, MS_REC | MS_PRIVATE, nullptr) != 0)
                ::_exit(200);
            if (!prepare() || ::setgroups(0, nullptr) != 0 || ::setresgid(1500, 1500, 1500) != 0 || ::setresuid(1500, 1500, 1500) != 0)
                ::_exit(201);
            ::_exit(answer());
        }
        int status = 0;
        EXPECT_EQ(::waitpid(child, &status, 0), child);
        EXPECT_TRUE(WIFEXITED(status));
        const int code = WEXITSTATUS(status);
        EXPECT_NE(code, 201) << "the mounts of the test could not be made";
        return code == 200 ? -1 : code;
    }
    bool memoryDisk(const QByteArray &point, unsigned long flags = 0) { return ::mount("tmpfs", point.constData(), "tmpfs", flags, "mode=0755") == 0; }

    // What the kernel and the system's lists say, written by the test.
    Sources told(const QByteArray &mountinfo = {}, const QByteArray &swaps = "Filename\tType\n", const QByteArray &hardlinks = "1\n")
    {
        Sources from;
        from.uid = from.effectiveUid = 1500;
        from.gid = from.effectiveGid = 54321;
        from.proc = QFile::decodeName(at("dit/proc"));
        from.sys = QFile::decodeName(at("dit/sys"));
        from.homes = QFile::decodeName(at("dit/home"));
        write("dit/proc/self/mountinfo", mountinfo);
        write("dit/proc/swaps", swaps);
        write("dit/proc/sys/fs/protected_hardlinks", hardlinks);
        const QByteArray home = folder("dit/ada");
        from.person = [home](uid_t) { return Person{1500, 54321, "ada", home}; };
        from.people = [home] { return QList<Person>{{1500, 54321, "ada", home}}; };
        return from;
    }
    void write(const char *name, const QByteArray &text)
    {
        QFile f(QFile::decodeName(file(name)));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(text);
    }

    std::unique_ptr<QTemporaryDir> dir;
    Surroundings about;
};
constexpr const char *kNoMounts = "mounts are made as root, in a throwaway system";
} // namespace

TEST(Ownership, ThePlacesWherePeopleKeepFiles)
{
    int depth = 0;
    EXPECT_TRUE(inPlace("/home/ada/Images", "/home/ada", &depth));
    EXPECT_EQ(depth, 2);
    EXPECT_TRUE(inPlace("/run/media/ada/Disque", "/home/ada", &depth)) << "the disk's own folder";
    EXPECT_EQ(depth, 3);
    EXPECT_TRUE(inPlace("/run/media/ada/Disque/a", "/home/ada"));
    EXPECT_TRUE(inPlace("/mnt/sauvegarde", "/home/ada", &depth));
    EXPECT_EQ(depth, 1);
    EXPECT_TRUE(inPlace("/srv/site", "/home/ada"));
    EXPECT_TRUE(inPlace("/media/usb/x", "/home/ada"));
    EXPECT_TRUE(inPlace("/data/people/ada/x", "/data/people/ada"));
    for (const char *path : {"/", "/home", "/home/ada", "/home/bob", "/home/bob/x", "/home/adam/x", "/run/media", "/run/media/ada", "/run/user/1000/x", "/mnt", "/srv", "/media", "/etc", "/etc/x",
                             "/usr/bin/x", "/var/www", "/opt/x", "/tmp/x", "/swap/swapfile", "/nix/store", "/.snapshots/1", "/data/x", "home/ada/x", "", "/home/ada/../bob/x", "/home/ada//x"})
        EXPECT_FALSE(inPlace(path, "/home/ada")) << path;
    for (const char *home : {"", "/"})
        EXPECT_FALSE(inPlace("/etc/passwd", home)) << "no home folder known: " << home;
}

TEST(Ownership, TheTwoCommands)
{
    Account me;
    me.uid = 1000;
    me.gid = 984;
    EXPECT_EQ(command(me, false), (QStringList{"--disable-internal-agent", "/usr/bin/chown", "--", "+1000:+984", "/proc/self/fd/0"}));
    EXPECT_EQ(command(me, true), (QStringList{"--disable-internal-agent", "/usr/bin/chown", "-R", "-H", "-h", "--", "+1000:+984", "/proc/self/fd/0/."}));
}

TEST(Ownership, ThePathsTheKernelWrites)
{
    EXPECT_EQ(unescaped("/mnt/Mon\\040disque\\011x"), "/mnt/Mon disque\tx");
    EXPECT_EQ(unescaped("/a\\134"), "/a\\");
    EXPECT_EQ(unescaped("/a\\9\\04"), "/a\\9\\04");
}

TEST(Ownership, WhatThisComputerHas)
{
    const Surroundings here = surroundings();
    struct stat st{};
    for (const char *path : {"/", "/etc", "/usr"}) {
        ASSERT_EQ(::stat(path, &st), 0);
        EXPECT_TRUE(here.system.contains({quint64(st.st_dev), quint64(st.st_ino)})) << path;
    }
    if (::geteuid() == 0) {
        EXPECT_EQ(here.me.uid, 0u) << "nothing is offered to root";
        return;
    }
    EXPECT_EQ(here.me.uid, ::geteuid());
    EXPECT_FALSE(here.homePaths.isEmpty());
}

TEST_F(OwnershipTest, AFileAndAFolder)
{
    const Look one = see(file("Notes.txt", 0600));
    EXPECT_EQ(one.stop, Stop::None);
    EXPECT_EQ(one.count, 1);
    EXPECT_FALSE(one.folder);
    EXPECT_EQ(one.path, at("Notes.txt"));
    EXPECT_EQ(one.state.uid, ::geteuid());

    file("Photos/2024/a.jpg");
    file("Photos/b.jpg");
    ASSERT_EQ(::symlink("/etc/passwd", at("Photos/lien").constData()), 0);
    const Look alone = see(at("Photos"));
    EXPECT_EQ(alone.stop, Stop::None);
    EXPECT_EQ(alone.count, 1);
    const Look all = see(at("Photos"), true);
    EXPECT_EQ(all.stop, Stop::None) << int(all.stop) << all.at.constData();
    EXPECT_EQ(all.count, 5) << "a link inside changes itself";
    EXPECT_FALSE(all.openToOthers);
    ASSERT_EQ(::chmod(at("Photos/2024").constData(), 0777), 0);
    EXPECT_TRUE(see(at("Photos"), true).openToOthers);
}

TEST_F(OwnershipTest, WhatIsMineAlready)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "nothing is offered to root";
    file("Photos/a.jpg");
    about.me.uid = ::geteuid();
    EXPECT_EQ(see(at("Photos/a.jpg")).stop, Stop::Nothing);
    EXPECT_EQ(see(at("Photos"), true).stop, Stop::Nothing);
    EXPECT_FALSE(othersIn(at("Photos"), ::geteuid()));
    EXPECT_TRUE(othersIn(at("Photos"), ::geteuid() + 1));
}

TEST_F(OwnershipTest, NotAFileNorAFolderNorAPlace)
{
    ASSERT_EQ(::symlink("/etc", at("lien").constData()), 0);
    EXPECT_EQ(see(at("lien")).stop, Stop::Special);
    ASSERT_EQ(::mkfifo(at("tube").constData(), 0600), 0);
    EXPECT_EQ(see(at("tube")).stop, Stop::Special);
    EXPECT_EQ(see(at("absent")).stop, Stop::Gone);
    EXPECT_EQ(see("/etc/passwd").stop, Stop::Place);
    EXPECT_EQ(see(about.me.home).stop, Stop::Place) << "the home folder itself";

    // Removed while the sheet was open.
    file("bientôt.txt");
    const int fd = ::open(at("bientôt.txt").constData(), O_PATH | O_NOFOLLOW | O_CLOEXEC);
    ASSERT_EQ(::unlink(at("bientôt.txt").constData()), 0);
    EXPECT_EQ(Ownership::look(fd, about, false, [] { return false; }).stop, Stop::Gone);
    ::close(fd);
}

// A link on the way changes nothing: the real place counts.
TEST_F(OwnershipTest, TheRealPlaceCounts)
{
    ASSERT_EQ(::symlink("/etc", at("réglages").constData()), 0);
    EXPECT_EQ(see(at("réglages/passwd")).stop, Stop::Place);
}

TEST_F(OwnershipTest, TheSystemUnderAnotherName)
{
    file("etc-ici/passwd");
    about.system.insert(idOf(at("etc-ici")));
    EXPECT_EQ(see(at("etc-ici")).stop, Stop::System);
    EXPECT_EQ(see(at("etc-ici/passwd")).stop, Stop::System) << "what is in it too";
    // One step above: whoever owns the folder can put another one in its place.
    file("disque/var/a");
    about.system.insert(idOf(at("disque/var")));
    EXPECT_EQ(see(at("disque")).stop, Stop::System);
    const Look all = see(at("disque"), true);
    EXPECT_EQ(all.stop, Stop::System);
    EXPECT_EQ(all.at, "var");
}

TEST_F(OwnershipTest, ASystemOnAnotherDisk)
{
    file("Ancien/usr/lib/os-release");
    file("Ancien/usr/bin/sudo");
    file("Ancien/home/ada/Lettre.txt");
    EXPECT_EQ(see(at("Ancien")).stop, Stop::System);
    EXPECT_EQ(see(at("Ancien/usr/bin/sudo")).stop, Stop::System);
    EXPECT_EQ(see(at("Ancien/home")).stop, Stop::System);
    EXPECT_EQ(see(at("Ancien/home/ada"), true).stop, Stop::None) << "the person's files on an old disk";
    EXPECT_EQ(see(at("Ancien/home/ada/Lettre.txt")).stop, Stop::None);
    EXPECT_EQ(see(about.me.home + "/Ancien/../Ancien/usr").stop, Stop::System);
    // A system in the home of that one: each of the two only lets go of what is in its own.
    file("Ancien/home/ada/racine/usr/lib/os-release");
    file("Ancien/home/ada/racine/etc/shadow");
    file("Ancien/home/ada/racine/home/bob/x");
    EXPECT_EQ(see(at("Ancien/home/ada/racine")).stop, Stop::System);
    EXPECT_EQ(see(at("Ancien/home/ada/racine/etc/shadow")).stop, Stop::System);
    EXPECT_EQ(see(at("Ancien/home/ada"), true).stop, Stop::System);
    EXPECT_EQ(see(at("Ancien/home/ada/racine/home/bob/x")).stop, Stop::None);
    file("Ancien/var/conteneur/etc/os-release");
    file("Ancien/var/conteneur/home/bob/x");
    EXPECT_EQ(see(at("Ancien/var/conteneur/home/bob/x")).stop, Stop::System);
    file("Images/conteneur/etc/os-release");
    EXPECT_EQ(see(at("Images"), true).stop, Stop::System);
    EXPECT_EQ(see(at("Images")).stop, Stop::System) << "one step below";
}

TEST_F(OwnershipTest, HomeFolders)
{
    file("gens/ada/x");
    about.homes.insert(idOf(at("gens/ada")));
    about.homePaths << at("gens/ada");
    EXPECT_EQ(see(at("gens/ada")).stop, Stop::Home);
    EXPECT_EQ(see(at("gens")).stop, Stop::Home);
    EXPECT_EQ(see(at("gens"), true).stop, Stop::Home);
    EXPECT_EQ(see(at("gens/ada/x")).stop, Stop::None);
    file("loin/plus loin/bob/x");
    about.homePaths << at("loin/plus loin/bob");
    EXPECT_EQ(see(at("loin")).stop, Stop::Home) << "alone, and two steps above";
    // Further inside, known by what it is and not by its name.
    about.homePaths.clear();
    file("tous/deux/ada/x");
    about.homes = {idOf(at("tous/deux/ada"))};
    const Look all = see(at("tous"), true);
    EXPECT_EQ(all.stop, Stop::Home);
    EXPECT_EQ(all.at, "deux/ada");
    // In someone else's.
    about.othersHomes = {idOf(at("gens/ada"))};
    EXPECT_EQ(see(at("gens/ada/x")).stop, Stop::Home);
}

TEST_F(OwnershipTest, OtherNames)
{
    file("A/un.txt");
    ASSERT_EQ(::link(at("A/un.txt").constData(), at("A/deux.txt").constData()), 0);
    EXPECT_EQ(see(at("A/un.txt")).stop, Stop::Names);
    EXPECT_EQ(see(at("A"), true).stop, Stop::None) << "both names are inside";
    ASSERT_EQ(::link(at("A/un.txt").constData(), at("trois.txt").constData()), 0);
    const Look all = see(at("A"), true);
    EXPECT_EQ(all.stop, Stop::Names);
    EXPECT_TRUE(all.at == "un.txt" || all.at == "deux.txt") << all.at.constData();
    EXPECT_EQ(see(at("A")).stop, Stop::None) << "the folder alone";
    about.linksProtected = false;
    EXPECT_EQ(see(folder("B"), true).stop, Stop::Unprotected);
    EXPECT_EQ(see(at("B")).stop, Stop::None);
}

TEST_F(OwnershipTest, AccessRules)
{
    file("A/un.txt");
    if (!rule(at("A/un.txt")))
        GTEST_SKIP() << "no access rules on this disk";
    EXPECT_EQ(see(at("A/un.txt")).stop, Stop::Rules);
    const Look all = see(at("A"), true);
    EXPECT_EQ(all.stop, Stop::Rules);
    EXPECT_EQ(all.at, "un.txt");
    ASSERT_TRUE(rule(folder("B"), "system.posix_acl_default"));
    EXPECT_EQ(see(at("B")).stop, Stop::Rules) << "what it gives to new files";
}

TEST_F(OwnershipTest, InUseAndPipes)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "nothing is offered to root";
    file("A/échange");
    about.busy.insert(idOf(at("A/échange")));
    EXPECT_EQ(see(at("A/échange")).stop, Stop::InUse);
    EXPECT_EQ(see(at("A"), true).stop, Stop::InUse);

    folder("B");
    ASSERT_EQ(::mkfifo(at("B/tube").constData(), 0600), 0);
    const Look all = see(at("B"), true);
    EXPECT_EQ(all.stop, Stop::Special);
    EXPECT_EQ(all.at, "tube");
    about.me.uid = ::geteuid();
    EXPECT_EQ(see(at("B"), true).stop, Stop::Nothing) << "one's own pipe stops nothing";
}

TEST_F(OwnershipTest, AFolderThatCantBeLookedInto)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "root looks everywhere";
    file("A/fermé/x");
    ASSERT_EQ(::chmod(at("A/fermé").constData(), 0), 0);
    const Look all = see(at("A"), true);
    EXPECT_EQ(all.stop, Stop::Closed);
    EXPECT_EQ(all.at, "fermé");
    EXPECT_EQ(see(at("A/fermé")).stop, Stop::None) << "alone, first";
    EXPECT_EQ(see(at("A/fermé"), true).stop, Stop::Closed);
    ASSERT_EQ(::chmod(at("A/fermé").constData(), 0444), 0);
    EXPECT_EQ(see(at("A"), true).stop, Stop::Closed) << "listed, not entered";
    // "lost+found" is let through at the top of a disk only.
    ASSERT_EQ(::rename(at("A/fermé").constData(), at("A/lost+found").constData()), 0);
    ASSERT_EQ(::chmod(at("A/lost+found").constData(), 0), 0);
    EXPECT_EQ(see(at("A"), true).stop, Stop::Closed);
    ASSERT_EQ(::chmod(at("A/lost+found").constData(), 0700), 0);
}

TEST_F(OwnershipTest, NamesOfAnyBytes)
{
    // Not through Qt, which can't write such a name.
    folder("A");
    ASSERT_EQ(::mkdir(at("A/o\xff d").constData(), 0755), 0);
    const int made = ::open(at("A/o\xff d/x").constData(), O_CREAT | O_WRONLY | O_CLOEXEC, 0644);
    ASSERT_GE(made, 0);
    ::close(made);
    const Look all = see(at("A"), true);
    EXPECT_EQ(all.stop, Stop::None) << int(all.stop);
    EXPECT_EQ(all.count, 3);
    about.busy.insert(idOf(at("A/o\xff d/x")));
    EXPECT_EQ(see(at("A"), true).at, QByteArray("o\xff d/x"));
    about.busy.clear();
    EXPECT_EQ(see(at("A/o\xff d/x")).stop, Stop::None);
    EXPECT_EQ(see(at("A/o\xff d/x")).path, at("A/o\xff d/x"));
}

// Where the kernel has mounted something in a folder of /sys: another mount stops the look, by its number.
TEST_F(OwnershipTest, AnotherDiskInside)
{
    struct stat outer{}, inner{};
    if (::stat("/sys/fs", &outer) != 0 || ::stat("/sys/fs/cgroup", &inner) != 0 || outer.st_dev == inner.st_dev)
        GTEST_SKIP() << "nothing is mounted in /sys/fs here";
    about.me.home = "/sys";
    const Look all = see("/sys/fs", true);
    if (all.stop == Stop::ReadOnly)
        GTEST_SKIP() << "/sys is read-only here";
    EXPECT_EQ(all.stop, Stop::Mounted) << all.at.constData();
}

TEST_F(OwnershipTest, OnlyDisksThatKeepOwners)
{
    about.anyDisk = false;
    about.me.home = "/proc";
    EXPECT_EQ(see("/proc/self/status").stop, Stop::Disk) << "a mount that is not in the list";
    struct statx st;
    ASSERT_EQ(::statx(AT_FDCWD, "/proc/self/status", 0, STATX_MNT_ID, &st), 0);
    about.mounts = {{st.stx_mnt_id, "0:22", "/", "/proc", true}};
    EXPECT_EQ(see("/proc/self/status").stop, Stop::Disk) << "a file system that is not";
}

TEST_F(OwnershipTest, TooDeep)
{
    QByteArray inside = "A";
    for (int i = 0; i < 199; ++i)
        inside += "/d";
    folder(inside.constData());
    EXPECT_EQ(see(at("A"), true).stop, Stop::None);
    folder((inside + "/d").constData());
    EXPECT_EQ(see(at("A"), true).stop, Stop::Deep);
}

TEST_F(OwnershipTest, WritableByAnyone)
{
    file("A/x", 0666);
    EXPECT_TRUE(see(at("A/x")).openToOthers);
    EXPECT_TRUE(see(at("A"), true).openToOthers);
    EXPECT_FALSE(see(at("A")).openToOthers);
}

// Another mount of the same device, another device under the same mount: either is somewhere else.
TEST(Ownership, AnotherDiskOrAnotherMount)
{
    EXPECT_FALSE(elsewhere(7, 30, 7, 30));
    EXPECT_TRUE(elsewhere(7, 31, 7, 30));
    EXPECT_TRUE(elsewhere(8, 30, 7, 30));
}

TEST(Ownership, AnAnswerThatIsNoAnswerIsARule)
{
    EXPECT_FALSE(countsAsRule(-1, ENODATA));
    EXPECT_FALSE(countsAsRule(-1, ENOTSUP));
    EXPECT_TRUE(countsAsRule(28, 0));
    EXPECT_TRUE(countsAsRule(-1, EACCES));
    EXPECT_TRUE(countsAsRule(-1, EIO));
}

// Never one of the three that a program's start puts to use: /dev/null would be what root is given.
TEST_F(OwnershipTest, ThePinIsAboveTheStandardOnes)
{
    const QByteArray path = file("Notes.txt");
    const pid_t child = ::fork();
    if (child == 0) {
        for (int fd = 0; fd < 3; ++fd)
            ::close(fd);
        const int fd = pin(path);
        ::_exit(fd > 2 && (::fcntl(fd, F_GETFD) & FD_CLOEXEC) && ::fcntl(0, F_GETFD) < 0 && ::fcntl(1, F_GETFD) < 0 && ::fcntl(2, F_GETFD) < 0 ? 0 : 1);
    }
    int status = 1;
    ASSERT_EQ(::waitpid(child, &status, 0), child);
    EXPECT_EQ(status, 0);
    EXPECT_EQ(pin(at("absent")), -ENOENT);
    EXPECT_EQ(Ownership::look(pin(at("absent")), about, false, [] { return false; }).stop, Stop::Gone);
    EXPECT_EQ(Ownership::look(-EMFILE, about, false, [] { return false; }).stop, Stop::Unknown);
}

// No descriptor left: what can't be looked at is not "closed", and is not taken.
TEST_F(OwnershipTest, ALookThatFails)
{
    file("A/etc/os-release");
    file("B/c/x");
    const int a = pin(folder("A"));
    const int b = pin(folder("B"));
    const pid_t child = ::fork();
    if (child == 0) {
        std::vector<int> all;
        for (int fd; (fd = ::open("/dev/null", O_RDONLY | O_CLOEXEC)) >= 0;)
            all.push_back(fd);
        const bool none = Ownership::look(b, about, false, [] { return false; }).stop == Stop::Unknown;
        ::close(all.back()); // for the folders of the path, one at a time
        const bool refused = Ownership::look(a, about, false, [] { return false; }).stop != Stop::None && Ownership::look(b, about, false, [] { return false; }).stop == Stop::Unknown
            && Ownership::look(b, about, true, [] { return false; }).stop == Stop::Unknown;
        ::close(all.at(all.size() - 2)); // enough to find the folder inside, not to look into it
        const bool inside = Ownership::look(b, about, true, [] { return false; }).stop == Stop::Unknown;
        ::_exit(none && refused && inside ? 0 : 1);
    }
    int status = 1;
    ASSERT_EQ(::waitpid(child, &status, 0), child);
    EXPECT_EQ(status, 0);
    ::close(a);
    ::close(b);
}

// ---- What this computer says it has

TEST_F(OwnershipTest, OtherMountPointsAreTheSystems)
{
    const QByteArray data = folder("données sûres");
    const QByteArray net = folder("réseau");
    const QByteArray inHome = folder("dit/ada/disque");
    const Surroundings here = surroundings(told("20 1 8:1 / " + QByteArray(data).replace(" ", "\\040") + " rw - ext4 /dev/sda1 rw\n21 1 0:9 / " + net + " rw - nfs4 srv:/ rw\n22 1 8:2 / " + inHome
                                                + " rw - ext4 /dev/sdb1 rw\n23 1 8:3 / /mnt rw - ext4 /dev/sdc1 rw\nnonsense\n"));
    EXPECT_TRUE(here.system.contains(idOf(data)));
    EXPECT_FALSE(here.system.contains(idOf(net))) << "never looked at: it could keep Files waiting";
    EXPECT_FALSE(here.system.contains(idOf(inHome)));
    ASSERT_EQ(here.mounts.size(), 3);
    EXPECT_EQ(here.mounts.at(0).point, data);
    EXPECT_FALSE(here.mounts.at(0).place);
    EXPECT_TRUE(here.mounts.at(1).place);
    EXPECT_TRUE(here.mounts.at(2).place) << "a disk mounted right there";
    EXPECT_TRUE(here.linksProtected);
    EXPECT_FALSE(surroundings(told({}, {}, "0\n")).linksProtected);
    EXPECT_FALSE(surroundings(told({}, {}, {})).linksProtected);
}

TEST_F(OwnershipTest, SwapAndDiskImagesAreInUse)
{
    const QByteArray swap = file("échange 1");
    const QByteArray image = file("disque.img");
    const Sources from = told({}, "Filename\t\t\tType\n" + QByteArray(swap).replace(" ", "\\040") + "   file  1024 0 -2\n/dev/absent partition 1 0 -3\n");
    write("dit/sys/block/loop0/loop/backing_file", image + "\n");
    write("dit/sys/block/sda/loop/backing_file", at("dit/proc/swaps") + "\n");
    const Surroundings here = surroundings(from);
    EXPECT_EQ(here.busy, (QSet<Id>{idOf(swap), idOf(image)}));
}

TEST_F(OwnershipTest, WhoIAm)
{
    Sources from = told();
    const QByteArray ada = at("dit/ada");
    Account me = account(from);
    EXPECT_EQ(me.uid, 1500u);
    EXPECT_EQ(me.gid, 54321u);
    EXPECT_EQ(me.home, ada);
    EXPECT_FALSE(me.sharedGroup);
    EXPECT_FALSE(me.group.isEmpty());
    // The account's group, not one taken for a while.
    from.gid = from.effectiveGid = 10;
    EXPECT_EQ(account(from).gid, 54321u);
    // Someone else has the same one for their own, even with no home folder.
    EXPECT_FALSE(surroundings(from).me.sharedGroup);
    from.people = [ada] { return QList<Person>{{1500, 54321, "ada", ada}, {1501, 54321, "bob", {}}}; };
    EXPECT_TRUE(surroundings(from).me.sharedGroup);
    // Asked by the interface: one account, never the list, which can come from a server.
    from.people = [] {
        ADD_FAILURE() << "the list was read";
        return QList<Person>();
    };
    EXPECT_EQ(account(from).home, ada);
    from.effectiveUid = 0;
    EXPECT_EQ(account(from).uid, 0u);
    from.effectiveUid = from.uid;
    from.effectiveGid = 11;
    EXPECT_EQ(account(from).uid, 0u);
    from = told();
    from.uid = from.effectiveUid = 0;
    from.person = [ada](uid_t) { return Person{0, 0, "root", ada}; };
    EXPECT_EQ(account(from).uid, 0u);
    EXPECT_TRUE(account(from).home.isEmpty());
    from = told();
    from.person = [](uid_t) { return std::nullopt; };
    EXPECT_EQ(account(from).uid, 0u);
    from = told();
    for (const QByteArray &home : {QByteArray("/etc"), QByteArray("/"), QByteArray(), at("absent")}) {
        from.person = [home](uid_t) { return Person{1500, 54321, "ada", home}; };
        EXPECT_TRUE(surroundings(from).me.home.isEmpty()) << home.constData();
    }
}

// The members that this computer's own groups list.
TEST_F(OwnershipTest, AGroupWithMembers)
{
    Sources from = told();
    bool some = false;
    ::setgrent();
    while (const group *gr = ::getgrent()) {
        if (!gr->gr_mem[0] || gr->gr_mem[1])
            continue;
        some = true;
        const gid_t gid = gr->gr_gid;
        const QByteArray member = gr->gr_mem[0];
        from.person = [=, this](uid_t) { return Person{1500, gid, member, at("dit/ada")}; };
        EXPECT_FALSE(account(from).sharedGroup) << "alone in it: " << member.constData();
        from.person = [=, this](uid_t) { return Person{1500, gid, "ada-" + member, at("dit/ada")}; };
        EXPECT_TRUE(account(from).sharedGroup);
        break;
    }
    ::endgrent();
    if (!some)
        GTEST_SKIP() << "no group of this computer lists a member";
}

TEST_F(OwnershipTest, WhoseHomes)
{
    Sources from = told();
    const QByteArray ada = at("dit/ada");
    const QByteArray bob = folder("dit/home/bob");
    const QByteArray http = folder("dit/http");
    const QByteArray nobody = folder("dit/personne");
    from.people = [=] { return QList<Person>{{1500, 54321, "ada", ada}, {33, 33, "http", http}, {65534, 65534, "nobody", nobody}, {0, 0, "root", "/"}}; };
    const Surroundings here = surroundings(from);
    EXPECT_EQ(here.homes, (QSet<Id>{idOf(ada), idOf(bob), idOf(http), idOf(nobody)})) << "bob is in no list: homed, a directory";
    EXPECT_EQ(here.othersHomes, QSet<Id>{idOf(bob)}) << "what is in a service's folder is no one's own, and mine is mine";
}

// A part that can't be read is not a part that holds nothing.
TEST_F(OwnershipTest, WhatThisComputerWontSay)
{
    EXPECT_TRUE(surroundings(told()).whole) << "a file that isn't there has nothing to say";
    file("x");
    about.whole = false;
    EXPECT_EQ(see(at("x")).stop, Stop::Unknown);
    Sources from = told();
    from.people = [] { return std::nullopt; };
    EXPECT_FALSE(surroundings(from).whole);
    // A folder where a file is expected: it opens, and can't be read.
    from = told();
    ASSERT_TRUE(QFile::remove(QFile::decodeName(at("dit/proc/swaps"))));
    folder("dit/proc/swaps");
    EXPECT_FALSE(surroundings(from).whole);
    ASSERT_TRUE(QDir().rmdir(QFile::decodeName(at("dit/proc/swaps"))));
    EXPECT_TRUE(surroundings(from).whole);
    if (::geteuid() != 0) {
        const Sources closed = told();
        ASSERT_EQ(::chmod(folder("dit/sys/block").constData(), 0), 0);
        EXPECT_FALSE(surroundings(closed).whole);
        ASSERT_EQ(::chmod(at("dit/sys/block").constData(), 0755), 0);
        ASSERT_EQ(::chmod(at("dit/proc/self/mountinfo").constData(), 0), 0);
        EXPECT_FALSE(surroundings(closed).whole);
    }
}

TEST(Ownership, AFileThatOnlyASystemHas)
{
    EXPECT_TRUE(countsAsSystem(true, 0));
    for (const int no : {ENOENT, ENOTDIR, EACCES, ELOOP})
        EXPECT_FALSE(countsAsSystem(false, no)) << no;
    EXPECT_TRUE(countsAsSystem(false, EIO));
}

// From the place itself down.
TEST_F(OwnershipTest, ASystemInThePlaceOfTheHome)
{
    file("etc/os-release");
    file("x");
    file("home/ada/x");
    EXPECT_EQ(see(at("x")).stop, Stop::System);
    EXPECT_EQ(see(at("home/ada/x")).stop, Stop::None);
}

// A folder also mounted where this account can't look, in root's own folder for example.
TEST_F(OwnershipTest, AMountPointThatCantBeSeen)
{
    const Surroundings here = surroundings(told("20 1 8:1 /v " + at("absent") + " rw - ext4 /dev/sda1 rw\n21 1 8:1 /w " + folder("là") + " rw - ext4 /dev/sda1 rw\n"));
    ASSERT_EQ(here.mounts.size(), 2);
    EXPECT_TRUE(here.mounts.at(0).unseen);
    EXPECT_FALSE(here.mounts.at(1).unseen);

    file("v/img/disque");
    file("w/x");
    struct statx st;
    ASSERT_EQ(::statx(AT_FDCWD, at("v").constData(), 0, STATX_MNT_ID, &st), 0);
    // The person's home is a folder of the disk, "/gens/ada".
    about.mounts = {{st.stx_mnt_id, "0:30", "/gens/ada", about.me.home, true}, {9001, "0:30", "/gens/ada/v", "/root/lab", false, true}};
    EXPECT_EQ(see(at("v")).stop, Stop::System);
    EXPECT_EQ(see(at("v/img"), true).stop, Stop::System);
    EXPECT_EQ(see(at("v/img/disque")).stop, Stop::System);
    EXPECT_EQ(see(at("w/x")).stop, Stop::None);
    // The whole disk mounted there holds everyone's home: that says nothing of this folder.
    for (const char *whole : {"/", "/gens"}) {
        about.mounts[1].root = whole;
        EXPECT_EQ(see(at("v/img/disque")).stop, Stop::None) << whole;
    }
    // Looked at, it is known by what it is.
    about.mounts[1].root = "/gens/ada/v";
    about.mounts[1].unseen = false;
    EXPECT_EQ(see(at("v/img/disque")).stop, Stop::None);
}

// Said by the list of mounts alone: of a folder that can't be looked into, at any depth.
TEST_F(OwnershipTest, AFolderAboveTheSystem)
{
    file("haut/@/snap/x");
    file("autre/x");
    struct statx st;
    ASSERT_EQ(::statx(AT_FDCWD, at("haut").constData(), 0, STATX_MNT_ID, &st), 0);
    const QByteArray top = about.me.home;
    about.mounts = {{st.stx_mnt_id, "0:30", "/", top, true}, {9001, "0:30", "/haut/@/snap", "/", false}, {9002, "0:31", "/autre", "/var", false}, {9003, "0:30", "/autre", "/mnt/x", true}};
    EXPECT_EQ(see(at("haut")).stop, Stop::System);
    EXPECT_EQ(see(at("haut/@")).stop, Stop::System);
    EXPECT_EQ(see(at("haut/@/snap")).stop, Stop::System);
    EXPECT_EQ(see(at("autre")).stop, Stop::None) << "of another disk, or where people keep files";
    ASSERT_EQ(::chmod(at("haut").constData(), 0), 0);
    EXPECT_EQ(see(at("haut")).stop, Stop::System);
    ASSERT_EQ(::chmod(at("haut").constData(), 0755), 0);
    // A volume of the disk.
    about.mounts[0].root = "/@home";
    about.mounts[1].root = "/@home/haut/@";
    EXPECT_EQ(see(at("haut")).stop, Stop::System);
    about.mounts[1].root = "/haut/@";
    EXPECT_EQ(see(at("haut")).stop, Stop::None);
    about.mounts[0].point = "/ailleurs";
    EXPECT_EQ(see(at("haut")).stop, Stop::System) << "not where the list says";
    about.mounts.removeFirst();
    about.anyDisk = false;
    EXPECT_EQ(see(at("haut")).stop, Stop::Disk) << "a mount that is not in the list";
}

// ---- With real mounts

TEST_F(OwnershipTest, AMountInside)
{
    file("A/dedans/x");
    file("ailleurs/y");
    const auto prepare = [&] { return ::mount(at("ailleurs").constData(), at("A/dedans").constData(), nullptr, MS_BIND, nullptr) == 0; };
    const int stop = amongMounts(prepare, [&] {
        const Look all = see(at("A"), true);
        return all.at == "dedans" ? int(all.stop) : 100;
    });
    if (stop < 0)
        GTEST_SKIP() << kNoMounts;
    EXPECT_EQ(stop, int(Stop::Mounted)) << "the same device";
}

// A repaired system is mounted right there.
TEST_F(OwnershipTest, ASystemMountedAtTheTopOfAPlace)
{
    const auto prepare = [&] {
        QDir().mkpath(QStringLiteral("/mnt"));
        if (!memoryDisk("/mnt") || ::mkdir("/mnt/etc", 0755) != 0 || ::mkdir("/mnt/home", 0755) != 0 || ::mkdir("/mnt/home/ada", 0755) != 0)
            return false;
        for (const char *name : {"/mnt/etc/os-release", "/mnt/etc/shadow"})
            ::close(::open(name, O_CREAT | O_WRONLY, 0644));
        return true;
    };
    const int stop = amongMounts(prepare, [&] {
        if (see("/mnt/home/ada").stop != Stop::None)
            return 100;
        return see("/mnt/etc").stop == Stop::System ? int(see("/mnt/etc/shadow").stop) : 101;
    });
    if (stop < 0)
        GTEST_SKIP() << kNoMounts;
    EXPECT_EQ(stop, int(Stop::System));
}

TEST_F(OwnershipTest, ADiskReadOnlyOrWithADeviceOrCoveredUp)
{
    const QByteArray a = folder("A");
    const auto readOnly = [&] { return memoryDisk(a) && ::mkdir((a + "/x").constData(), 0755) == 0 && ::mount(nullptr, a.constData(), nullptr, MS_REMOUNT | MS_RDONLY, nullptr) == 0; };
    const int stop = amongMounts(readOnly, [&] { return int(see(a + "/x").stop); });
    if (stop < 0)
        GTEST_SKIP() << kNoMounts;
    EXPECT_EQ(stop, int(Stop::ReadOnly));

    about.me.uid = 1500;
    const auto device = [&] {
        return memoryDisk(a) && ::mkdir((a + "/x").constData(), 0755) == 0 && ::mknod((a + "/x/nul").constData(), S_IFCHR | 0600, makedev(1, 3)) == 0
            && ::chown((a + "/x/nul").constData(), 1500, 1500) == 0;
    };
    EXPECT_EQ(amongMounts(device, [&] { return int(see(a + "/x", true).stop); }), int(Stop::Special)) << "even one's own";

    // The item is pinned, then something is mounted over the folder it is in.
    int pinned = -1;
    const QByteArray hidden = file("B/x");
    const auto covered = [&] {
        pinned = pin(hidden);
        if (!memoryDisk(at("B")))
            return false;
        ::close(::open(hidden.constData(), O_CREAT | O_WRONLY, 0644));
        return true;
    };
    EXPECT_EQ(amongMounts(covered, [&] { return int(Ownership::look(pinned, about, false, [] { return false; }).stop); }), int(Stop::Changed));
}

// What a repair of the disk fills: let through when only the system reads it, at the top of a disk.
TEST_F(OwnershipTest, LostAndFound)
{
    about.me.uid = 1500;
    const QByteArray a = folder("A");
    const auto disk = [&](mode_t mode) {
        return [this, a, mode] {
            return memoryDisk(a) && ::mkdir((a + "/lost+found").constData(), 0755) == 0 && ::mknod((a + "/lost+found/nul").constData(), S_IFCHR | 0600, makedev(1, 3)) == 0
                && ::chmod((a + "/lost+found").constData(), mode) == 0 && ::mkdir((a + "/x").constData(), 0755) == 0;
        };
    };
    const int stop = amongMounts(disk(0700), [&] { return int(see(a, true).stop); });
    if (stop < 0)
        GTEST_SKIP() << kNoMounts;
    EXPECT_EQ(stop, int(Stop::None));
    EXPECT_EQ(amongMounts(disk(0755), [&] { return int(see(a, true).stop); }), int(Stop::Special)) << "looked into, since it can be";
}

TEST_F(OwnershipTest, TheBitsOfAnotherMountStay)
{
    file("A/dedans/x");
    file("ailleurs/y", 02644);
    file("A/z", 02644);
    ASSERT_EQ(::chown(at("ailleurs/y").constData(), ::geteuid() == 0 ? 1500 : -1, -1), 0);
    ASSERT_EQ(::chown(at("A/z").constData(), ::geteuid() == 0 ? 1500 : -1, -1), 0);
    ASSERT_EQ(::chmod(at("ailleurs/y").constData(), 02644), 0);
    ASSERT_EQ(::chmod(at("A/z").constData(), 02644), 0);
    const int left = amongMounts([&] { return ::mount(at("ailleurs").constData(), at("A/dedans").constData(), nullptr, MS_BIND, nullptr) == 0; },
                                 [&] {
                                     clearSpecialBits(pin(at("A")), 1500, [] { return false; });
                                     return modeOf(at("A/z")) == 0644 ? int(modeOf(at("ailleurs/y")) >> 9) : 100;
                                 });
    if (left < 0)
        GTEST_SKIP() << kNoMounts;
    EXPECT_EQ(left, 2) << "only what was taken: and that, in a folder still someone else's";
}

TEST_F(OwnershipTest, Interrupted)
{
    file("A/x");
    const int fd = ::open(at("A").constData(), O_PATH | O_NOFOLLOW | O_CLOEXEC);
    EXPECT_EQ(Ownership::look(fd, about, true, [] { return true; }).stop, Stop::Interrupted);
    ::close(fd);
}

// The bits that the kernel leaves (ADR-0092, P2), in a folder that its owner can't enter too.
TEST_F(OwnershipTest, TheSleepingBitsGo)
{
    file("A/sgid", 02705);
    file("A/suid", 04755);
    file("A/fermé/sgid", 02604);
    ASSERT_EQ(::chmod(folder("A/partagé").constData(), 02775), 0);
    ASSERT_EQ(::chmod(at("A/fermé").constData(), 0075), 0);
    const int fd = ::open(at("A").constData(), O_PATH | O_NOFOLLOW | O_CLOEXEC);
    clearSpecialBits(fd, ::geteuid() + 1, [] { return false; });
    EXPECT_EQ(modeOf(at("A/sgid")), 02705u) << "someone else's";
    clearSpecialBits(fd, ::geteuid(), [] { return false; });
    ::close(fd);
    EXPECT_EQ(modeOf(at("A/sgid")), 0705u);
    EXPECT_EQ(modeOf(at("A/suid")), 0755u);
    EXPECT_EQ(modeOf(at("A/partagé")), 02775u) << "a folder keeps its own";
    EXPECT_EQ(modeOf(at("A/fermé")), 0075u);
    ASSERT_EQ(::chmod(at("A/fermé").constData(), 0755), 0);
    EXPECT_EQ(modeOf(at("A/fermé/sgid")), 0604u);
}
