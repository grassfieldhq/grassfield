// A deleted memo's text in the Trash (apps/memos/src/memotrash.h, ADR-0051 D-5 as amended on 2026-12-24): the file's name, the two
// files of the freedesktop.org Trash and their modes, a name already there, a Trash that cannot be written, and the backend's
// call; never the person's Trash.
#include "memosapp.h"
#include "memotrash.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QTemporaryDir>

#include <gtest/gtest.h>

#include <sys/stat.h>
#include <unistd.h>

using namespace memos;

namespace {

QByteArray read(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

unsigned modeOf(const QString &path)
{
    struct stat st{};
    return ::stat(QFile::encodeName(path).constData(), &st) == 0 ? unsigned(st.st_mode & 07777) : 0xffffffffu;
}

} // namespace

TEST(MemoTrash, TheNameIsTheFirstLineMadeAFileName)
{
    EXPECT_EQ(trashFileName(QStringLiteral("Courses"), QStringLiteral("Memo")).toStdString(), "Courses.txt");
    EXPECT_EQ(trashFileName(QStringLiteral("  milk / eggs\tand\n bread "), QStringLiteral("Memo")).toStdString(), "milk eggs and bread.txt");
    EXPECT_EQ(trashFileName(QStringLiteral("..hidden"), QStringLiteral("Memo")).toStdString(), "hidden.txt");
    EXPECT_EQ(trashFileName(QStringLiteral("///"), QStringLiteral("Memo")).toStdString(), "Memo.txt");
    EXPECT_EQ(trashFileName(QString::fromUtf8("a\u202Etxt"), QStringLiteral("Memo")).toStdString(), "a txt.txt") << "no direction control";
    const QString emoji = trashFileName(QString::fromUcs4(U"\U0001F33F").repeated(100), QStringLiteral("Memo"));
    EXPECT_LE(emoji.toUtf8().size(), 124);
    EXPECT_FALSE(emoji.contains(QChar::ReplacementCharacter));
    EXPECT_EQ(QString::fromUtf8(emoji.toUtf8()), emoji) << "no half character";
}

TEST(MemoTrash, TheTextAndItsRecord)
{
    QTemporaryDir home;
    const QString trash = home.filePath(QStringLiteral("data/Trash"));
    const QDateTime when(QDate(2026, 12, 24), QTime(14, 5, 6));
    ASSERT_TRUE(putInTrash(trash, QStringLiteral("/home/me/Mes documents"), QStringLiteral("Été.txt"), "ligne\n", when));
    EXPECT_EQ(read(trash + QStringLiteral("/files/Été.txt")), "ligne\n");
    EXPECT_EQ(read(trash + QStringLiteral("/info/Été.txt.trashinfo")).toStdString(),
              "[Trash Info]\nPath=/home/me/Mes%20documents/%C3%89t%C3%A9.txt\nDeletionDate=2026-12-24T14:05:06\n");
    EXPECT_EQ(modeOf(trash), 0700u);
    EXPECT_EQ(modeOf(trash + QStringLiteral("/files/Été.txt")), 0600u);
    // The same name again keeps both.
    ASSERT_TRUE(putInTrash(trash, QStringLiteral("/home/me"), QStringLiteral("Été.txt"), "autre", when));
    EXPECT_EQ(read(trash + QStringLiteral("/files/Été.txt")), "ligne\n");
    EXPECT_EQ(read(trash + QStringLiteral("/files/Été 2.txt")), "autre");
    // A file with no record holds its name too, and nothing of the refused try stays.
    QFile stray(trash + QStringLiteral("/files/stray.txt"));
    ASSERT_TRUE(stray.open(QIODevice::WriteOnly));
    stray.close();
    ASSERT_TRUE(putInTrash(trash, QStringLiteral("/home/me"), QStringLiteral("stray.txt"), "new", when));
    EXPECT_EQ(read(trash + QStringLiteral("/files/stray 2.txt")), "new");
    EXPECT_FALSE(QFile::exists(trash + QStringLiteral("/info/stray.txt.trashinfo")));
}

TEST(MemoTrash, ATrashThatCannotBeWrittenLeavesNothing)
{
    QTemporaryDir home;
    const QString file = home.filePath(QStringLiteral("notafolder"));
    QFile f(file);
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.close();
    EXPECT_FALSE(putInTrash(file, QStringLiteral("/home/me"), QStringLiteral("a.txt"), "a", QDateTime::currentDateTime()));
    if (::geteuid() == 0)
        GTEST_SKIP() << "root writes everywhere";
    const QString trash = home.filePath(QStringLiteral("Trash"));
    ASSERT_TRUE(QDir().mkpath(trash + QStringLiteral("/files")) && QDir().mkpath(trash + QStringLiteral("/info")));
    ASSERT_EQ(::chmod(QFile::encodeName(trash + QStringLiteral("/files")).constData(), 0500), 0);
    EXPECT_FALSE(putInTrash(trash, QStringLiteral("/home/me"), QStringLiteral("a.txt"), "a", QDateTime::currentDateTime()));
    EXPECT_TRUE(QDir(trash + QStringLiteral("/info")).isEmpty()) << "no record of a file that is not there";
    ::chmod(QFile::encodeName(trash + QStringLiteral("/files")).constData(), 0700);
}

TEST(MemoTrash, TheBackendUsesTheTrashItIsGiven)
{
    QTemporaryDir store, trash;
    MemosApp app(store.path(), [] { return QHash<QString, Frame>(); });
    app.setTrashDir(trash.path());
    EXPECT_TRUE(app.moveToTrash(QStringLiteral("Courses"), QStringLiteral("pain\nœufs")));
    EXPECT_EQ(read(trash.path() + QStringLiteral("/files/Courses.txt")).toStdString(), "pain\nœufs");
    EXPECT_TRUE(QFile::exists(trash.path() + QStringLiteral("/info/Courses.txt.trashinfo")));
}

// A dev session never writes to the person's Trash (ADR-0019).
TEST(MemoTrash, ADevSessionHasItsOwn)
{
    qputenv("GRASSFIELD_DEV", "1");
    const QByteArray session = qgetenv("GRASSFIELD_SESSION"), state = qgetenv("GRASSFIELD_STATE_HOME");
    qunsetenv("GRASSFIELD_SESSION");
    qputenv("GRASSFIELD_STATE_HOME", "/tmp/gf-memo-state");
    EXPECT_EQ(trashDir().toStdString(), "/tmp/gf-memo-state/Trash");
    qunsetenv("GRASSFIELD_DEV");
    EXPECT_TRUE(trashDir().endsWith(QLatin1String("/Trash")));
    EXPECT_FALSE(trashDir().startsWith(QLatin1String("/tmp/gf-memo-state")));
    if (!session.isEmpty())
        qputenv("GRASSFIELD_SESSION", session);
    state.isEmpty() ? qunsetenv("GRASSFIELD_STATE_HOME") : qputenv("GRASSFIELD_STATE_HOME", state);
}
