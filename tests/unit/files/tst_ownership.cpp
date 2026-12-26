#include "../../../apps/files/src/ownership.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <gtest/gtest.h>

#include <cerrno>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/xattr.h>
#include <unistd.h>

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
        const int fd = ::open(path.constData(), O_PATH | O_NOFOLLOW | O_CLOEXEC);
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

    std::unique_ptr<QTemporaryDir> dir;
    Surroundings about;
};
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
    EXPECT_EQ(see("/proc/self/status").stop, Stop::Disk);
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
