// Used By… (apps/files/src/usedby.h): which of the account's processes hold an item, over real child processes and the real /proc.
#include "usedby.h"

#include <gtest/gtest.h>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryDir>

#include <unistd.h>

namespace
{
void write(const QString &path)
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write("x");
}

class UsedByProcesses : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(m_dir.isValid());
        write(d("volume/notes.txt"));
        write(d("volume/other.txt"));
        write(d("volume 2/notes.txt"));
    }
    void TearDown() override
    {
        for (QProcess *p : std::as_const(m_children)) {
            p->kill();
            p->waitForFinished();
            delete p;
        }
    }
    QString d(const char *name) const { return m_dir.filePath(QString::fromUtf8(name)); }
    // A `sleep` started by a shell's `script` ("$1" is `argument`), known to have set itself up by the line it writes.
    int child(const char *script, const QString &argument, const QString &cwd = QStringLiteral("/"))
    {
        auto *p = new QProcess;
        m_children.append(p);
        p->setWorkingDirectory(cwd);
        p->start(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), QString::fromLatin1(script) + QStringLiteral("; echo ready; exec sleep 60 >/dev/null"), QStringLiteral("sh"), argument});
        EXPECT_TRUE(p->waitForReadyRead(10000));
        return int(p->processId());
    }
    static QList<int> pids(const QList<UsedBy::Holder> &holders)
    {
        QList<int> out;
        for (const UsedBy::Holder &h : holders)
            out << h.pid;
        return out;
    }
    QTemporaryDir m_dir;
    QList<QProcess *> m_children;
};
} // namespace

TEST_F(UsedByProcesses, AnOpenFileAndAWorkingDirectory)
{
    const int reads = child("exec 3<\"$1\"", d("volume/notes.txt"));
    const int stands = child(":", QString(), d("volume"));
    EXPECT_EQ(pids(UsedBy::holders({d("volume/notes.txt")})), QList<int>{reads});
    EXPECT_TRUE(UsedBy::holders({d("volume/other.txt")}).isEmpty());
    // A folder or a volume: whatever is inside it, and itself; not a neighbour whose name starts the same.
    const QList<UsedBy::Holder> all = UsedBy::holders({d("volume")});
    EXPECT_EQ(all.size(), 2);
    EXPECT_TRUE(pids(all).contains(reads) && pids(all).contains(stands));
    EXPECT_TRUE(UsedBy::holders({d("volume 2")}).isEmpty());
    EXPECT_FALSE(all.first().process.isEmpty());
    // Several items: which one is held.
    const QList<UsedBy::Holder> several = UsedBy::holders({d("volume 2"), d("volume/notes.txt")});
    ASSERT_EQ(several.size(), 1);
    EXPECT_EQ(several.first().item, 1);
}

TEST_F(UsedByProcesses, OtherNamesOfTheSameFile)
{
    ASSERT_EQ(::link(QFile::encodeName(d("volume/notes.txt")).constData(), QFile::encodeName(d("hard.txt")).constData()), 0);
    ASSERT_TRUE(QFile::link(d("volume/notes.txt"), d("link.txt")));
    const int pid = child("exec 3<\"$1\"", d("volume/notes.txt"));
    EXPECT_EQ(pids(UsedBy::holders({d("hard.txt")})), QList<int>{pid});
    EXPECT_EQ(pids(UsedBy::holders({d("link.txt")})), QList<int>{pid});
    // Deleted while it is open: it still holds the folder's disk.
    ASSERT_TRUE(QFile::remove(d("volume/notes.txt")));
    EXPECT_EQ(pids(UsedBy::holders({d("volume")})), QList<int>{pid});
}

TEST_F(UsedByProcesses, AProgramRunFromThere)
{
    ASSERT_TRUE(QFile::copy(QStandardPaths::findExecutable(QStringLiteral("sleep")), d("volume/nap")));
    QFile::setPermissions(d("volume/nap"), QFileDevice::ReadOwner | QFileDevice::ExeOwner);
    auto *p = new QProcess;
    m_children.append(p);
    p->setWorkingDirectory(QStringLiteral("/"));
    p->start(d("volume/nap"), {QStringLiteral("60")});
    ASSERT_TRUE(p->waitForStarted());
    const QList<UsedBy::Holder> held = UsedBy::holders({d("volume")});
    ASSERT_EQ(pids(held), QList<int>{int(p->processId())});
    EXPECT_EQ(held.first().process, QStringLiteral("nap"));
}

// A file mapped in memory once its descriptor is closed, a process that ends meanwhile (no links), one of no account of ours.
TEST(UsedBy, MapsAndProcessesWithoutLinks)
{
    QTemporaryDir proc;
    ASSERT_TRUE(proc.isValid());
    const auto file = [&proc](const char *name, const QByteArray &text) {
        const QString path = proc.filePath(QString::fromLatin1(name));
        QDir().mkpath(QFileInfo(path).absolutePath());
        QFile f(path);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(text);
    };
    file("41/maps", "7f0000000000-7f0000001000 r--p 00000000 00:1f 77   /media/usb/song (live).flac\n7f1-7f2 rw-p 0 00:00 0 [heap]\n");
    file("41/comm", "player\n");
    file("41/cgroup", "0::/user.slice/user-1000.slice/user@1000.service/app.slice/app-Hyprland-org.example.Player-1a2b3c4d.scope\n");
    file("42/comm", "gone\n");
    file("self/maps", "7f0-7f1 r--p 0 0:1 7 /media/usb/a\n");
    const QList<UsedBy::Holder> held = UsedBy::holders({QStringLiteral("/media/usb")}, proc.path());
    ASSERT_EQ(held.size(), 1);
    EXPECT_EQ(held.first().pid, 41);
    EXPECT_EQ(held.first().process, QStringLiteral("player"));
    EXPECT_EQ(held.first().appId, QStringLiteral("org.example.Player"));
    EXPECT_TRUE(UsedBy::holders({QStringLiteral("/media/us")}, proc.path()).isEmpty());
}

TEST(UsedBy, AppIdsOfUnits)
{
    const auto id = [](const char *unit) { return UsedBy::appIdOfUnit(QString::fromLatin1(unit)).toStdString(); };
    EXPECT_EQ(id("app-Hyprland-org.kde.kate-1a2b3c4d.scope"), "org.kde.kate");
    EXPECT_EQ(id("app-Hyprland-foot@1a2b3c4d.service"), "foot");
    EXPECT_EQ(id("app-org.kde.kate-1234.scope"), "org.kde.kate");
    EXPECT_EQ(id("app-flatpak-org.mozilla.firefox-1234.scope"), "org.mozilla.firefox");
    EXPECT_EQ(id("app-Hyprland-brave\\x2dbrowser-1a2b3c4d.scope"), "brave-browser");
    EXPECT_EQ(id("app-broken\\x2.scope"), "");
    for (const char *other : {"session-2.scope", "pipewire.service", "app.slice", "app-", "init.scope", ""})
        EXPECT_EQ(id(other), "") << other;
}
