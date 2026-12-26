// The glue of Files' data-changing commands (review of PR #98): over real files in a scratch folder, FilesApp's
// Get Info permissions (setAccess, applyToEnclosed), Delete Immediately (deletePermanently), Make Alias, New Folder with
// Selection and Rename N Items; each command that renames or makes several things is ONE undo step, and nothing is replaced.
// Real KIO jobs where the commands use them; part of files-kio-tests (a scratch home).
#include "filesapp.h"
#include "kioprompts.h"
#include "applicationslogic.h"
#include "filelogic.h"
#include "permissionlogic.h"
#include "placesmodel.h"
#include "runmode.h"
#include "templates.h"
#include "workers.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QImageReader>
#include <QJSEngine>
#include <QSettings>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QTemporaryDir>
#include <QThread>
#include <QTimer>
#include <QVariantMap>
#include <QWindow>

#include <KApplicationTrader>
#include <KIO/FileUndoManager>
#include <KService>
#include <KSycoca>

#include <gtest/gtest.h>

#include <sys/stat.h>
#include <unistd.h>

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 15000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        QThread::msleep(5);
    }
    return done();
}

void write(const QString &path, const QByteArray &bytes = QByteArray("x"))
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write(bytes);
}

QByteArray read(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

bool present(const QString &path)
{
    return QFileInfo::exists(path) || QFileInfo(path).isSymLink();
}

unsigned modeOf(const QString &path)
{
    struct stat st{};
    return ::stat(QFile::encodeName(path).constData(), &st) == 0 ? unsigned(st.st_mode & 07777) : 0xffffffffu;
}

bool setMode(const QString &path, unsigned mode)
{
    return ::chmod(QFile::encodeName(path).constData(), mode) == 0;
}

QUrl url(const QString &path)
{
    return QUrl::fromLocalFile(path);
}

// Records what a command tells the user.
struct Told {
    explicit Told(FilesApp &app) { QObject::connect(&app, &FilesApp::operationFailed, &app, [this](const QString &m) { messages << m; }); }
    QStringList messages;
};

// A scratch folder per test; the undo history of this process is emptied of KIO jobs still running.
class FileOps : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(m_dir.isValid());
        // Other tests of this binary may have left commands in KIO's history: what counts is what changes.
        m_kioUndoBefore = KIO::FileUndoManager::self()->isUndoAvailable();
        m_serialBefore = KIO::FileUndoManager::self()->currentCommandSerialNumber();
    }
    // KIO has this test's own command in its history (another test's may be there already).
    bool kioRecorded() const
    {
        const auto *kio = KIO::FileUndoManager::self();
        return kio->isUndoAvailable() && kio->currentCommandSerialNumber() != m_serialBefore;
    }
    QString d(const char *name = "") const { return m_dir.filePath(QString::fromLatin1(name)); }
    QTemporaryDir m_dir;
    bool m_kioUndoBefore = false;
    quint64 m_serialBefore = 0;
};
} // namespace

TEST_F(FileOps, SetAccessChangesOnlyTheUsersOwnPlainItemsThroughThePinnedItem)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("f.txt"));
    ASSERT_TRUE(setMode(d("f.txt"), 0644));
    int changed = 0;
    QObject::connect(&app, &FilesApp::permissionsChanged, &app, [&changed](const QUrl &) { ++changed; });

    // Others: no access; group: read and write.
    app.setAccess(url(d("f.txt")), 2, 0);
    EXPECT_EQ(modeOf(d("f.txt")), 0640u);
    app.setAccess(url(d("f.txt")), 1, 3);
    EXPECT_EQ(modeOf(d("f.txt")), 0660u);
    EXPECT_EQ(changed, 2) << "the window is told to read the item again";
    const QVariantMap p = app.permissionsOf(url(d("f.txt")));
    EXPECT_TRUE(p.value(QStringLiteral("editable")).toBool());

    // Not a valid row or privilege: nothing changes.
    app.setAccess(url(d("f.txt")), 3, 0);
    app.setAccess(url(d("f.txt")), 0, 9);
    EXPECT_EQ(modeOf(d("f.txt")), 0660u);

    // A link keeps its own permissions and the original's are not touched through it (O_NOFOLLOW).
    ASSERT_TRUE(QFile::link(d("f.txt"), d("link")));
    const QVariantMap l = app.permissionsOf(url(d("link")));
    EXPECT_FALSE(l.value(QStringLiteral("editable")).toBool());
    EXPECT_FALSE(l.value(QStringLiteral("reason")).toString().isEmpty());
    app.setAccess(url(d("link")), 0, 0);
    EXPECT_EQ(modeOf(d("f.txt")), 0660u) << "the link's target is left alone";

    // System items and other people's items are shown, never changed.
    EXPECT_FALSE(app.permissionsOf(QUrl::fromLocalFile(QStringLiteral("/proc/self"))).value(QStringLiteral("editable")).toBool());
    const unsigned env = modeOf(QStringLiteral("/usr/bin/env"));
    EXPECT_FALSE(app.permissionsOf(QUrl::fromLocalFile(QStringLiteral("/usr/bin/env"))).value(QStringLiteral("editable")).toBool()) << "owned by root";
    app.setAccess(QUrl::fromLocalFile(QStringLiteral("/usr/bin/env")), 2, 0);
    EXPECT_EQ(modeOf(QStringLiteral("/usr/bin/env")), env);
    // A server's item has no permissions to show.
    EXPECT_FALSE(app.permissionsOf(QUrl(QStringLiteral("sftp://host/file"))).value(QStringLiteral("valid")).toBool());
    EXPECT_TRUE(told.messages.isEmpty()) << told.messages.join(QLatin1Char('|')).toStdString();
}

// The card of several items (E1.6): read together, changed together, and what could not be changed is said in one message.
TEST_F(FileOps, SeveralItemsAreReadAndChangedTogether)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("a.txt"));
    write(d("sub/inside.txt"));
    ASSERT_TRUE(setMode(d("a.txt"), 0644));
    ASSERT_TRUE(setMode(d("sub"), 0750));
    ASSERT_TRUE(setMode(d("sub/inside.txt"), 0644));
    QVariantMap answer;
    int answered = -1, changed = 0;
    QObject::connect(&app, &FilesApp::sharedRead, &app, [&](int request, const QVariantMap &result) {
        answered = request;
        answer = result;
    });
    QObject::connect(&app, &FilesApp::permissionsChanged, &app, [&changed](const QUrl &) { ++changed; });
    const auto readAgain = [&](const QList<QUrl> &urls) {
        const int request = app.readShared(urls);
        return waitFor([&] { return answered == request; });
    };
    const auto access = [&answer] {
        QList<int> out;
        for (const QVariant &v : answer.value(QStringLiteral("access")).toList())
            out << v.toInt();
        return out;
    };
    const QList<QUrl> both{url(d("a.txt")), url(d("sub"))};

    ASSERT_TRUE(readAgain(both));
    EXPECT_TRUE(answer.value(QStringLiteral("local")).toBool());
    EXPECT_TRUE(answer.value(QStringLiteral("editable")).toBool());
    EXPECT_TRUE(answer.value(QStringLiteral("ownedByMe")).toBool());
    EXPECT_FALSE(answer.value(QStringLiteral("owner")).toString().isEmpty());
    EXPECT_EQ(access(), (QList<int>{3, 1, -1})) << "others: read only and no access";

    app.setSharedAccess(both, 2, 1);
    ASSERT_TRUE(waitFor([&] { return changed == 2; }));
    EXPECT_EQ(modeOf(d("a.txt")), 0644u);
    EXPECT_EQ(modeOf(d("sub")), 0755u) << "a folder that can be read can be entered";
    EXPECT_EQ(modeOf(d("sub/inside.txt")), 0644u) << "what a folder holds is left alone";
    EXPECT_TRUE(told.messages.isEmpty()) << told.messages.join(QLatin1Char('|')).toStdString();
    ASSERT_TRUE(readAgain(both));
    EXPECT_EQ(access(), (QList<int>{3, 1, 1}));

    // With an item that is not the user's, and a link: the card can't change them, and a change asked anyway leaves both alone.
    ASSERT_TRUE(QFile::link(d("a.txt"), d("link")));
    const QList<QUrl> mixed{url(d("a.txt")), url(QStringLiteral("/usr/bin/env")), url(d("link"))};
    ASSERT_TRUE(readAgain(mixed));
    EXPECT_FALSE(answer.value(QStringLiteral("editable")).toBool());
    EXPECT_FALSE(answer.value(QStringLiteral("reason")).toString().isEmpty());
    EXPECT_FALSE(answer.value(QStringLiteral("tagsReason")).toString().isEmpty());
    const unsigned env = modeOf(QStringLiteral("/usr/bin/env"));
    changed = 0;
    app.setSharedAccess(mixed, 1, 0);
    ASSERT_TRUE(waitFor([&] { return changed == 3; }));
    EXPECT_EQ(modeOf(d("a.txt")), 0604u);
    EXPECT_EQ(modeOf(QStringLiteral("/usr/bin/env")), env);
    ASSERT_EQ(told.messages.size(), 1) << "one message for all";
    EXPECT_TRUE(told.messages.first().contains(QLatin1Char('2'))) << told.messages.first().toStdString();

    // Not a valid row or privilege, or a group the user is not in: nothing starts.
    changed = 0;
    app.setSharedAccess(both, 3, 0);
    app.setSharedAccess(both, 0, 9);
    app.setSharedGroup(both, QStringLiteral("no-such-group"));
    EXPECT_FALSE(waitFor([&] { return changed > 0; }, 200));

    // A server's items: nothing is known of them.
    ASSERT_TRUE(readAgain({QUrl(QStringLiteral("sftp://host/a")), url(d("a.txt"))}));
    EXPECT_FALSE(answer.value(QStringLiteral("local")).toBool());
    EXPECT_FALSE(answer.value(QStringLiteral("tagsReason")).toString().isEmpty());
}

TEST_F(FileOps, ApplyToEnclosedReachesEveryItemButNeverFollowsALink)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("outside.txt"));
    ASSERT_TRUE(setMode(d("outside.txt"), 0644));
    write(d("root/file1.txt"));
    write(d("root/sub/file2.txt"));
    ASSERT_TRUE(setMode(d("root/file1.txt"), 0644));
    ASSERT_TRUE(setMode(d("root/sub/file2.txt"), 0666));
    ASSERT_TRUE(QFile::link(d("outside.txt"), d("root/to-outside")));
    ASSERT_TRUE(setMode(d("root"), 0755));
    // The folder's own privileges first: others get nothing.
    app.setAccess(url(d("root")), 2, 0);
    EXPECT_EQ(modeOf(d("root")), 0750u);

    int told1 = 0;
    QObject::connect(&app, &FilesApp::permissionsChanged, &app, [&told1](const QUrl &) { ++told1; });
    app.applyToEnclosed(url(d("root")));
    ASSERT_TRUE(waitFor([&] { return told1 > 0; })) << "the window is told when chmod ended";
    EXPECT_EQ(modeOf(d("root/file1.txt")) & 07, 0u) << "others lost their access to the files inside";
    EXPECT_EQ(modeOf(d("root/sub/file2.txt")) & 07, 0u) << "at any depth";
    EXPECT_EQ(modeOf(d("root/sub")) & 07, 0u);
    EXPECT_EQ(modeOf(d("outside.txt")), 0644u) << "a link inside is not followed";
    // Not a folder, a link or a system item: nothing runs.
    told1 = 0;
    app.applyToEnclosed(url(d("root/file1.txt")));
    app.applyToEnclosed(url(d("root/to-outside")));
    app.applyToEnclosed(QUrl::fromLocalFile(QStringLiteral("/proc")));
    QCoreApplication::processEvents(QEventLoop::AllEvents, 100);
    EXPECT_EQ(told1, 0);
    EXPECT_TRUE(told.messages.isEmpty()) << told.messages.join(QLatin1Char('|')).toStdString();
}

// Audit F20: when the owner keeps only Write (or nothing) of a folder, its contents change too: the folder's own mode is set
// last (chmod -R changed it first, could not enter it any more, and nothing inside changed).
TEST_F(FileOps, ApplyToEnclosedReachesInsideWhenTheOwnerLosesRead)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("wo/file.txt"));
    write(d("wo/sub/deep.txt"));
    ASSERT_TRUE(setMode(d("wo/file.txt"), 0644));
    ASSERT_TRUE(setMode(d("wo/sub/deep.txt"), 0644));
    ASSERT_TRUE(setMode(d("wo/sub"), 0755));
    ASSERT_TRUE(setMode(d("wo"), 0755));
    app.setAccess(url(d("wo")), 0, int(PermissionLogic::Access::WriteOnly));
    EXPECT_EQ(modeOf(d("wo")), 0355u);
    int done = 0;
    QObject::connect(&app, &FilesApp::permissionsChanged, &app, [&done](const QUrl &) { ++done; });
    app.applyToEnclosed(url(d("wo")));
    ASSERT_TRUE(waitFor([&] { return done > 0; }));
    // Read back with the owner's read given again for the look.
    EXPECT_EQ(modeOf(d("wo")), 0355u) << "the folder's own mode, last";
    ASSERT_TRUE(setMode(d("wo"), 0755));
    ASSERT_TRUE(setMode(d("wo/sub"), 0755));
    EXPECT_EQ(modeOf(d("wo/file.txt")), 0244u) << "the files inside lost the owner's read too";
    EXPECT_EQ(modeOf(d("wo/sub/deep.txt")), 0244u) << "at any depth";
    EXPECT_TRUE(told.messages.isEmpty()) << told.messages.join(QLatin1Char('|')).toStdString();
}

// Audit F9: the sidebar's lists are shared by every Files process and the portal's panels. One process's edit is never
// written over by another that read the lists earlier, and the other shows it without a restart.
TEST_F(FileOps, AnotherProcessesSidebarEditIsKeptAndShown)
{
    FilesApp a(QList<QUrl>{});
    FilesApp b(QList<QUrl>{}); // started alongside: it read the lists before a's edit
    write(d("one/x"));
    write(d("two/x"));
    a.addToSidebar({url(d("one"))}, -1, QUrl(), QString());
    ASSERT_TRUE(waitFor([&] { return a.inSidebar(url(d("one"))); }));
    EXPECT_TRUE(waitFor([&] { return b.inSidebar(url(d("one"))); })) << "the other process shows the edit (the settings file is watched)";
    b.addToSidebar({url(d("two"))}, -1, QUrl(), QString());
    ASSERT_TRUE(waitFor([&] { return b.inSidebar(url(d("two"))); }));
    EXPECT_TRUE(b.inSidebar(url(d("one")))) << "b's edit kept a's";
    QSettings stored(QStringLiteral("Grassfield"), QStringLiteral("Files"));
    stored.sync();
    const QStringList favorites = stored.value(QStringLiteral("sidebar/favorites")).toStringList();
    EXPECT_TRUE(favorites.contains(url(d("one")).toString())) << favorites.join(QLatin1Char('|')).toStdString();
    EXPECT_TRUE(favorites.contains(url(d("two")).toString())) << favorites.join(QLatin1Char('|')).toStdString();
    // Removed in one, gone from the other's next edit too.
    a.removeFromSidebar(url(d("one")));
    EXPECT_TRUE(waitFor([&] { return !b.inSidebar(url(d("one"))); }));
    a.removeFromSidebar(url(d("two")));
    EXPECT_TRUE(waitFor([&] { return !b.inSidebar(url(d("two"))); }));
}

TEST_F(FileOps, DeleteImmediatelyDeletesAnyItemAndNeverAnApplication)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("a.txt"));
    write(d("folder/inner/b.txt"));
    write(d("keep.txt"));
    // Not in the Trash, a file and a folder with content: both go, the neighbour stays.
    app.deletePermanently({url(d("a.txt")), url(d("folder"))});
    ASSERT_TRUE(waitFor([&] { return !present(d("a.txt")) && !present(d("folder")); }));
    EXPECT_TRUE(present(d("keep.txt")));
    EXPECT_EQ(KIO::FileUndoManager::self()->currentCommandSerialNumber(), m_serialBefore) << "never undoable: nothing was recorded";
    EXPECT_EQ(app.canUndo(), m_kioUndoBefore);
    EXPECT_TRUE(told.messages.isEmpty());
    // An application of the Applications location is refused with the permission message, whatever the window asked.
    app.deletePermanently({ApplicationsLogic::entryUrl(QStringLiteral("org.example.Nothing"))});
    ASSERT_EQ(told.messages.size(), 1);
    EXPECT_TRUE(told.messages.first().contains(QStringLiteral("permission")));
    // Nothing to delete: nothing happens.
    app.deletePermanently({});
    EXPECT_EQ(told.messages.size(), 1);
}

TEST_F(FileOps, MakeAliasIsOneUndoStepAndNeverReplacesAName)
{
    // Make Link (cahier R-4.8.5: Alias -> Lien / Link; makeAlias keeps its name, R-4.8.3): "report.txt link", then "link 2".
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("report.txt"), "r");
    write(d("notes.txt"), "n");
    write(d("report.txt link"), "the user's own file");
    app.makeAlias({url(d("report.txt")), url(d("notes.txt"))}, nullptr);
    EXPECT_TRUE(told.messages.isEmpty());
    EXPECT_EQ(read(d("report.txt link")), QByteArray("the user's own file")) << "a name that exists is never replaced";
    EXPECT_EQ(QFileInfo(d("report.txt link 2")).symLinkTarget(), d("report.txt"));
    EXPECT_EQ(QFileInfo(d("notes.txt link")).symLinkTarget(), d("notes.txt"));
    EXPECT_TRUE(app.canUndo());
    // One Undo removes both links (the Finder's one step per command); the originals stay.
    app.undo();
    EXPECT_FALSE(present(d("report.txt link 2")));
    EXPECT_FALSE(present(d("notes.txt link")));
    EXPECT_EQ(read(d("report.txt")), QByteArray("r"));
    EXPECT_EQ(read(d("report.txt link")), QByteArray("the user's own file"));
    EXPECT_EQ(app.canUndo(), m_kioUndoBefore) << "the command was ONE step";
    EXPECT_TRUE(app.canRedo());
    app.redo();
    EXPECT_TRUE(QFileInfo(d("report.txt link 2")).isSymLink());
    EXPECT_TRUE(QFileInfo(d("notes.txt link")).isSymLink());
    EXPECT_FALSE(app.canRedo());
    // An item on a server has no link here.
    app.makeAlias({QUrl(QStringLiteral("sftp://host/file"))}, nullptr);
    ASSERT_EQ(told.messages.size(), 1);
    EXPECT_TRUE(told.messages.first().contains(QStringLiteral("on this computer")));
    // An application is refused.
    app.makeAlias({ApplicationsLogic::entryUrl(QStringLiteral("org.example.Nothing"))}, nullptr);
    EXPECT_EQ(told.messages.size(), 2);
}

TEST_F(FileOps, NewFolderWithSelectionIsOneUndoStep)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("a.txt"), "a");
    write(d("b.txt"), "b");
    write(d("New Folder With Items/old.txt"), "o");
    app.newFolderWithItems({url(d("a.txt")), url(d("b.txt"))}, url(m_dir.path()), nullptr);
    EXPECT_TRUE(told.messages.isEmpty());
    // The name is taken: the next one is made, the items move into it, the other folder is untouched.
    EXPECT_EQ(read(d("New Folder With Items 2/a.txt")), QByteArray("a"));
    EXPECT_EQ(read(d("New Folder With Items 2/b.txt")), QByteArray("b"));
    EXPECT_FALSE(present(d("a.txt")));
    EXPECT_EQ(read(d("New Folder With Items/old.txt")), QByteArray("o"));
    // One Undo: the items back, the new folder gone.
    app.undo();
    EXPECT_EQ(read(d("a.txt")), QByteArray("a"));
    EXPECT_EQ(read(d("b.txt")), QByteArray("b"));
    EXPECT_FALSE(present(d("New Folder With Items 2")));
    EXPECT_TRUE(present(d("New Folder With Items/old.txt")));
    EXPECT_EQ(app.canUndo(), m_kioUndoBefore) << "the command was ONE step, not a folder and a move";
    app.redo();
    EXPECT_EQ(read(d("New Folder With Items 2/a.txt")), QByteArray("a"));
    // Items of another folder are refused before anything is made.
    write(d("elsewhere/c.txt"), "c");
    app.newFolderWithItems({url(d("elsewhere/c.txt"))}, url(m_dir.path()), nullptr);
    ASSERT_EQ(told.messages.size(), 1);
    EXPECT_TRUE(told.messages.first().contains(QStringLiteral("items of the shown folder")));
    EXPECT_TRUE(present(d("elsewhere/c.txt")));
    EXPECT_FALSE(present(d("New Folder With Items 3")));
}

TEST_F(FileOps, RenameNItemsIsAllOrNothingAndOneUndoStep)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    for (const char *n : {"a.txt", "b.txt", "c.txt"})
        write(d(n), QByteArray(n));
    QVariantMap add;
    add.insert(QStringLiteral("mode"), 1);        // Add Text
    add.insert(QStringLiteral("addText"), QStringLiteral("-new"));
    add.insert(QStringLiteral("where"), 0);       // after the name
    EXPECT_EQ(app.renameItems({url(d("a.txt")), url(d("b.txt")), url(d("c.txt"))}, add, nullptr), QString());
    for (const char *n : {"a-new.txt", "b-new.txt", "c-new.txt"})
        EXPECT_TRUE(present(d(n))) << n;
    EXPECT_FALSE(present(d("a.txt")));
    // One Undo puts all three back.
    EXPECT_TRUE(app.canUndo());
    app.undo();
    for (const char *n : {"a.txt", "b.txt", "c.txt"})
        EXPECT_EQ(read(d(n)), QByteArray(n)) << n;
    EXPECT_FALSE(present(d("b-new.txt")));
    EXPECT_EQ(app.canUndo(), m_kioUndoBefore) << "N renames were ONE step";
    app.redo();
    EXPECT_TRUE(present(d("c-new.txt")));
    app.undo();

    // A name taken on the disk by something else: nothing at all is renamed, and the user is told.
    write(d("b-new.txt"), "the user's own file");
    const QString why = app.renameItems({url(d("a.txt")), url(d("b.txt")), url(d("c.txt"))}, add, nullptr);
    EXPECT_TRUE(why.contains(QStringLiteral("already taken"))) << why.toStdString();
    EXPECT_EQ(read(d("a.txt")), QByteArray("a.txt"));
    EXPECT_EQ(read(d("c.txt")), QByteArray("c.txt"));
    EXPECT_FALSE(present(d("a-new.txt")));
    EXPECT_FALSE(present(d("c-new.txt")));
    EXPECT_EQ(read(d("b-new.txt")), QByteArray("the user's own file")) << "never replaced";
    EXPECT_EQ(app.canUndo(), m_kioUndoBefore) << "a refused command records nothing";
    // A source that vanished since the window listed it: the others are not renamed either.
    ASSERT_TRUE(QFile::remove(d("b-new.txt")));
    ASSERT_TRUE(QFile::remove(d("b.txt")));
    EXPECT_FALSE(app.renameItems({url(d("a.txt")), url(d("b.txt")), url(d("c.txt"))}, add, nullptr).isEmpty());
    EXPECT_EQ(read(d("a.txt")), QByteArray("a.txt"));
    EXPECT_EQ(read(d("c.txt")), QByteArray("c.txt"));
    EXPECT_FALSE(present(d("a-new.txt")));
    EXPECT_FALSE(present(d("c-new.txt")));
    EXPECT_EQ(app.canUndo(), m_kioUndoBefore);
}

// "Photo 1, Photo 2" numbered from 2: each one takes the name the next one leaves; and two that exchange their names.
TEST_F(FileOps, RenameNItemsCanTakeTheNamesTheyLeave)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    for (const char *n : {"P 1.txt", "P 2.txt", "P 3.txt"})
        write(d(n), QByteArray(n));
    const QList<QUrl> three = {url(d("P 1.txt")), url(d("P 2.txt")), url(d("P 3.txt"))};
    EXPECT_EQ(app.renameItems(three, {{QStringLiteral("mode"), 2}, {QStringLiteral("customFormat"), QStringLiteral("P")}, {QStringLiteral("startAt"), 2}}, nullptr), QString());
    EXPECT_FALSE(present(d("P 1.txt")));
    EXPECT_EQ(read(d("P 2.txt")), QByteArray("P 1.txt"));
    EXPECT_EQ(read(d("P 4.txt")), QByteArray("P 3.txt"));
    app.undo();
    for (const char *n : {"P 1.txt", "P 2.txt", "P 3.txt"})
        EXPECT_EQ(read(d(n)), QByteArray(n)) << n;
    EXPECT_FALSE(present(d("P 4.txt")));

    EXPECT_EQ(app.renameTo({three.at(0), three.at(1)}, {QStringLiteral("P 2.txt"), QStringLiteral("P 1.txt")}, nullptr), QString());
    EXPECT_EQ(read(d("P 1.txt")), QByteArray("P 2.txt"));
    EXPECT_EQ(read(d("P 2.txt")), QByteArray("P 1.txt"));
    EXPECT_EQ(QDir(m_dir.path()).entryList({QStringLiteral(".grassfield-*")}, QDir::AllEntries | QDir::Hidden).size(), 0) << "nothing left of the passage";
    app.undo();
    EXPECT_EQ(read(d("P 1.txt")), QByteArray("P 1.txt"));
    app.redo();
    EXPECT_EQ(read(d("P 1.txt")), QByteArray("P 2.txt"));
    app.undo();
    EXPECT_EQ(app.canUndo(), m_kioUndoBefore) << "one step each";
}

// A card's Name field (docs/specs/files.md "The card's name"): the command answers whoever asked, and only them.
TEST_F(FileOps, ARenameAnswersWhoeverAsked)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    QJSEngine engine;
    engine.globalObject().setProperty(QStringLiteral("out"), engine.newArray());
    const QJSValue record = engine.evaluate(QStringLiteral("(function (sentence) { out.push(sentence); })"));
    ASSERT_TRUE(record.isCallable());
    const auto answers = [&] { return engine.globalObject().property(QStringLiteral("out")).toVariant().toStringList(); };

    write(d("letter.txt"), "l");
    write(d("taken.txt"), "t");
    app.rename(url(d("letter.txt")), QStringLiteral("report.txt"), nullptr, record);
    ASSERT_TRUE(waitFor([&] { return answers().size() == 1; }));
    EXPECT_EQ(answers().constLast(), QString()) << "it has its name";
    EXPECT_EQ(read(d("report.txt")), QByteArray("l"));
    EXPECT_FALSE(present(d("letter.txt")));

    // The name it has already: answered, or the field would wait for ever.
    app.rename(url(d("report.txt")), QStringLiteral("report.txt"), nullptr, record);
    ASSERT_EQ(answers().size(), 2);
    EXPECT_EQ(answers().constLast(), QString());
    app.rename(url(d("report.txt")), QStringLiteral("taken.txt"), nullptr, record);
    ASSERT_EQ(answers().size(), 3);
    EXPECT_TRUE(answers().constLast().contains(QStringLiteral("already taken"))) << answers().constLast().toStdString();
    app.rename(url(d("report.txt")), QStringLiteral("a/b"), nullptr, record);
    ASSERT_EQ(answers().size(), 4);
    EXPECT_TRUE(answers().constLast().contains(QStringLiteral("can’t be used"))) << answers().constLast().toStdString();
    // Gone since the card was opened: the reason is KIO's.
    app.rename(url(d("letter.txt")), QStringLiteral("other.txt"), nullptr, record);
    ASSERT_TRUE(waitFor([&] { return answers().size() == 5; }));
    EXPECT_FALSE(answers().constLast().isEmpty());
    EXPECT_TRUE(told.messages.isEmpty()) << "said once, in the card: " << told.messages.join(QLatin1Char('|')).toStdString();
    EXPECT_EQ(read(d("report.txt")), QByteArray("l"));
    EXPECT_EQ(read(d("taken.txt")), QByteArray("t"));

    // Nobody to answer (a view): the window says it.
    app.rename(url(d("report.txt")), QStringLiteral("taken.txt"), nullptr);
    EXPECT_EQ(told.messages.size(), 1);
}

TEST_F(FileOps, ARenamedItemIsFollowedByWhateverShowsIt)
{
    if (!QDBusConnection::sessionBus().isConnected())
        GTEST_SKIP() << "KIO says what it moves on the session bus, and there is none here";
    FilesApp app(QList<QUrl>{});
    QList<std::pair<QUrl, QUrl>> moves;
    QObject::connect(&app, &FilesApp::itemsMoved, &app, [&](const QList<QUrl> &from, const QList<QUrl> &to) {
        ASSERT_EQ(from.size(), to.size());
        for (qsizetype i = 0; i < from.size(); ++i)
            moves.append({from.at(i), to.at(i)});
    });
    write(d("one.txt"), "1");
    write(d("a.txt"), "a");
    write(d("b.txt"), "b");
    // One item, by KIO; and its undo, which puts the old name back.
    app.rename(url(d("one.txt")), QStringLiteral("uno.txt"), nullptr);
    ASSERT_TRUE(waitFor([&] { return moves.contains({url(d("one.txt")), url(d("uno.txt"))}); }));
    ASSERT_TRUE(waitFor([&] { return kioRecorded(); }));
    app.undo();
    ASSERT_TRUE(waitFor([&] { return moves.contains({url(d("uno.txt")), url(d("one.txt"))}); }));
    // Several at once, by Files itself, which KIO knows nothing about.
    QVariantMap add;
    add.insert(QStringLiteral("mode"), 1);
    add.insert(QStringLiteral("addText"), QStringLiteral("-x"));
    ASSERT_EQ(app.renameItems({url(d("a.txt")), url(d("b.txt"))}, add, nullptr), QString());
    EXPECT_TRUE(moves.contains({url(d("a.txt")), url(d("a-x.txt"))}));
    EXPECT_TRUE(moves.contains({url(d("b.txt")), url(d("b-x.txt"))}));
    app.undo();
    EXPECT_TRUE(moves.contains({url(d("b-x.txt")), url(d("b.txt"))}));
}

TEST_F(FileOps, ACardGoesWithItsItem)
{
    FilesApp app(QList<QUrl>{});
    const QVariantMap info{{QStringLiteral("url"), url(QStringLiteral("/data/work/letter.txt"))}, {QStringLiteral("name"), QStringLiteral("letter.txt")},
                           {QStringLiteral("where"), QStringLiteral("/data/work")}, {QStringLiteral("size"), 12}};
    QVariantMap now = app.infoAfterMove(info, {url(QStringLiteral("/data/work/letter.txt"))}, {url(QStringLiteral("/data/old/report.txt"))});
    EXPECT_EQ(now.value(QStringLiteral("url")).toUrl(), url(QStringLiteral("/data/old/report.txt")));
    EXPECT_EQ(now.value(QStringLiteral("name")).toString(), QStringLiteral("report.txt"));
    EXPECT_EQ(now.value(QStringLiteral("where")).toString(), QStringLiteral("/data/old"));
    EXPECT_EQ(now.value(QStringLiteral("size")).toInt(), 12) << "the rest of the card stays";
    // A folder above it: the item keeps its name, and has another place. The addresses may end with a slash.
    now = app.infoAfterMove(info, {url(QStringLiteral("/data/work/"))}, {url(QStringLiteral("/data/done"))});
    EXPECT_EQ(now.value(QStringLiteral("url")).toUrl(), url(QStringLiteral("/data/done/letter.txt")));
    EXPECT_EQ(now.value(QStringLiteral("name")).toString(), QStringLiteral("letter.txt"));
    EXPECT_EQ(now.value(QStringLiteral("where")).toString(), QStringLiteral("/data/done"));
    // Not this item: a neighbour whose name begins alike, a folder beside its own.
    EXPECT_TRUE(app.infoAfterMove(info, {url(QStringLiteral("/data/work/letter.txt.bak"))}, {url(QStringLiteral("/data/x"))}).isEmpty());
    EXPECT_TRUE(app.infoAfterMove(info, {url(QStringLiteral("/data/wor"))}, {url(QStringLiteral("/data/x"))}).isEmpty());
    // Numbers shifted by one: the item takes its own new name, and is not taken along by the next.
    now = app.infoAfterMove(info, {url(QStringLiteral("/data/work/letter.txt")), url(QStringLiteral("/data/work/2.txt"))},
                            {url(QStringLiteral("/data/work/2.txt")), url(QStringLiteral("/data/work/3.txt"))});
    EXPECT_EQ(now.value(QStringLiteral("name")).toString(), QStringLiteral("2.txt"));
    // A place's title is not its name on the disk: it stays.
    const QVariantMap home{{QStringLiteral("url"), url(QStringLiteral("/data/alex"))}, {QStringLiteral("name"), QStringLiteral("Home")}};
    now = app.infoAfterMove(home, {url(QStringLiteral("/data/alex"))}, {url(QStringLiteral("/data/sam"))});
    EXPECT_EQ(now.value(QStringLiteral("name")).toString(), QStringLiteral("Home"));
    EXPECT_EQ(now.value(QStringLiteral("where")).toString(), QStringLiteral("/data"));
}

TEST_F(FileOps, WhyANameCannotBeChanged)
{
    FilesApp app(QList<QUrl>{});
    write(d("shut/f.txt"));
    EXPECT_EQ(app.renameUnavailable(url(d("shut/f.txt"))), QString());
    // The folder decides, not the item: a read-only item has a name that can be changed.
    ASSERT_TRUE(setMode(d("shut/f.txt"), 0444));
    EXPECT_EQ(app.renameUnavailable(url(d("shut/f.txt"))), QString());
    EXPECT_FALSE(app.renameUnavailable(QUrl(QStringLiteral("trash:/0-f.txt"))).isEmpty());
    EXPECT_EQ(app.renameUnavailable(QUrl(QStringLiteral("sftp://host/f.txt"))), QString()) << "a server says it when it is asked";
    if (::geteuid() == 0)
        GTEST_SKIP() << "a read-only folder holds nothing back from root";
    ASSERT_TRUE(setMode(d("shut"), 0555));
    EXPECT_FALSE(app.renameUnavailable(url(d("shut/f.txt"))).isEmpty());
    ASSERT_TRUE(setMode(d("shut"), 0755));
}

TEST_F(FileOps, AMeasureThatIsStoppedAnswersNothing)
{
    FilesApp app(QList<QUrl>{});
    QJSEngine engine;
    engine.globalObject().setProperty(QStringLiteral("out"), engine.newArray());
    const QJSValue first = engine.evaluate(QStringLiteral("(function (bytes) { out.push('first ' + bytes); })"));
    const QJSValue second = engine.evaluate(QStringLiteral("(function (bytes) { out.push('second ' + bytes); })"));
    const auto answers = [&] { return engine.globalObject().property(QStringLiteral("out")).toVariant().toStringList(); };
    write(d("big/one"), "12345");
    const int walk = app.directorySize(url(d("big")), first);
    const int other = app.directorySizes({url(d("big"))}, second);
    EXPECT_NE(walk, other);
    app.stopMeasuring(walk);
    ASSERT_TRUE(waitFor([&] { return !answers().isEmpty(); }));
    // Time for the first one to answer too, had it gone on.
    waitFor([] { return false; }, 300);
    EXPECT_EQ(answers(), QStringList{QStringLiteral("second 5")});
    // One that has answered, one there never was: nothing to stop.
    app.stopMeasuring(other);
    app.stopMeasuring(0);
}

// A quarter turn is a command like the others (R-6.13.7): undone by the other quarter, on its own thread.
TEST_F(FileOps, ATurnIsUndoneAndRedone)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    QImage picture(40, 20, QImage::Format_RGB32);
    picture.fill(Qt::blue);
    for (int y = 0; y < 20; ++y)
        for (int x = 0; x < 20; ++x)
            picture.setPixelColor(x, y, Qt::red);
    ASSERT_TRUE(picture.save(d("a.png")));
    ASSERT_TRUE(picture.save(d("b.jpg"), "JPEG", 95));
    write(d("notes.txt"), "n");
    const auto size = [&](const char *name) { QImageReader reader(d(name)); reader.setAutoTransform(true); return reader.read().size(); };
    app.rotateImages({url(d("a.png")), url(d("b.jpg"))}, true);
    EXPECT_FALSE(app.canUndo()) << "not before the pictures are written";
    app.undo(); // and pressed all the same, it takes back nothing else
    ASSERT_TRUE(waitFor([&] { return app.undoText() == QLatin1String("Undo Rotate Right") && app.canUndo(); }));
    EXPECT_EQ(size("a.png"), QSize(20, 40));
    EXPECT_EQ(size("b.jpg"), QSize(20, 40));
    const QByteArray turnedJpeg = read(d("b.jpg"));

    app.undo();
    EXPECT_FALSE(app.canUndo() || app.canRedo()) << "waits for its pictures";
    ASSERT_TRUE(waitFor([&] { return app.canRedo(); }));
    EXPECT_EQ(QImage(d("a.png")).convertToFormat(QImage::Format_RGB32), picture) << "every pixel as before";
    EXPECT_EQ(size("b.jpg"), QSize(40, 20));
    EXPECT_EQ(app.canUndo(), m_kioUndoBefore) << "one step for both";
    EXPECT_EQ(app.redoText(), QStringLiteral("Redo Rotate Right"));
    app.redo();
    ASSERT_TRUE(waitFor([&] { return app.undoText() == QLatin1String("Undo Rotate Right") && app.canUndo(); }));
    EXPECT_EQ(size("a.png"), QSize(20, 40));
    EXPECT_EQ(read(d("b.jpg")), turnedJpeg);
    EXPECT_FALSE(app.canRedo());
    EXPECT_TRUE(told.messages.isEmpty()) << told.messages.join(QLatin1Char('|')).toStdString();

    // One of them is gone: it is said, the other one turns back, and Redo is about that one only.
    ASSERT_TRUE(QFile::remove(d("a.png")));
    app.undo();
    ASSERT_TRUE(waitFor([&] { return app.canRedo(); }));
    EXPECT_EQ(size("b.jpg"), QSize(40, 20));
    ASSERT_EQ(told.messages.size(), 1);
    EXPECT_TRUE(told.messages.constFirst().contains(QStringLiteral("a.png")));
    app.redo();
    ASSERT_TRUE(waitFor([&] { return app.undoText() == QLatin1String("Undo Rotate Right") && app.canUndo(); }));
    EXPECT_EQ(told.messages.size(), 1);
    // None left: the command goes, and does not stand before the ones made earlier.
    ASSERT_TRUE(QFile::remove(d("b.jpg")));
    app.undo();
    ASSERT_TRUE(waitFor([&] { return told.messages.size() == 2; }));
    EXPECT_EQ(app.canUndo(), m_kioUndoBefore);
    EXPECT_FALSE(app.canRedo());
    // Nothing to turn: no command.
    app.rotateImages({url(d("notes.txt"))}, false);
    EXPECT_EQ(app.canUndo(), m_kioUndoBefore);
}

TEST_F(FileOps, UndoFollowsTheOrderOfTheCommandsWhoeverRecordedThem)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("one.txt"), "1");
    write(d("a.txt"), "a");
    write(d("b.txt"), "b");
    // A single rename (a KIO job, recorded by KIO), then a batch (Files' own command), then a link (Make Link).
    app.rename(url(d("one.txt")), QStringLiteral("uno.txt"), nullptr);
    ASSERT_TRUE(waitFor([&] { return present(d("uno.txt")); }));
    ASSERT_TRUE(waitFor([&] { return kioRecorded(); }));
    QVariantMap add;
    add.insert(QStringLiteral("mode"), 1);
    add.insert(QStringLiteral("addText"), QStringLiteral("-x"));
    ASSERT_EQ(app.renameItems({url(d("a.txt")), url(d("b.txt"))}, add, nullptr), QString());
    app.makeAlias({url(d("uno.txt"))}, nullptr);
    ASSERT_TRUE(present(d("uno.txt link")));
    // Undo, newest first: the link, the batch, then the single rename (KIO's).
    app.undo();
    EXPECT_FALSE(present(d("uno.txt link")));
    EXPECT_TRUE(present(d("a-x.txt")));
    app.undo();
    EXPECT_TRUE(present(d("a.txt")));
    EXPECT_TRUE(present(d("b.txt")));
    EXPECT_FALSE(present(d("a-x.txt")));
    EXPECT_TRUE(present(d("uno.txt")));
    EXPECT_TRUE(app.canUndo());
    app.undo();
    ASSERT_TRUE(waitFor([&] { return present(d("one.txt")); }));
    EXPECT_FALSE(present(d("uno.txt")));
    ASSERT_TRUE(waitFor([&] { return app.canRedo(); }));
    // Redo goes back in the order undo went.
    app.redo();
    ASSERT_TRUE(waitFor([&] { return present(d("uno.txt")); }));
    app.redo();
    EXPECT_TRUE(present(d("a-x.txt")));
    app.redo();
    EXPECT_TRUE(QFileInfo(d("uno.txt link")).isSymLink());
    EXPECT_FALSE(app.canRedo());
    // A new command ends the redo history.
    app.undo();
    EXPECT_TRUE(app.canRedo());
    app.makeAlias({url(d("a-x.txt"))}, nullptr);
    EXPECT_FALSE(app.canRedo());
    EXPECT_TRUE(told.messages.isEmpty()) << told.messages.join(QLatin1Char('|')).toStdString();
}

// Go to Folder's Return (FP-76; review of PR #98): what is typed wins when it exists, so "/" and "~/" open the root and the home
// folder themselves while the "Go to:" list of the same text has their subfolders; a partial name has no target (the panel then
// completes it); a missing path has none and no match. The panel's use of this is tests/unit/tst_filesgoto.qml.
TEST_F(FileOps, GoToFolderTargetsAreTheTypedFolderWhenItExists)
{
    FilesApp app(QList<QUrl>{});
    const QString home = QDir::homePath(); // the scratch home of this binary
    ASSERT_TRUE(QDir().mkpath(home + QStringLiteral("/Documents")));
    ASSERT_TRUE(QDir().mkpath(home + QStringLiteral("/Desktop")));
    write(home + QStringLiteral("/notes.txt"));
    const QUrl base = url(home);
    const auto folderOf = [&](const QString &text) { return app.goToTarget(text, base).value(QStringLiteral("folder")).toUrl(); };
    const auto selectOf = [&](const QString &text) { return app.goToTarget(text, base).value(QStringLiteral("select")).toUrl(); };

    EXPECT_EQ(folderOf(QStringLiteral("/")), url(QStringLiteral("/"))) << "the root itself, not /bin";
    EXPECT_EQ(folderOf(QStringLiteral("~/")), url(home)) << "the home folder itself, not ~/Desktop";
    EXPECT_EQ(folderOf(QStringLiteral("~")), url(home));
    EXPECT_EQ(folderOf(QStringLiteral("~/Documents")), url(home + QStringLiteral("/Documents"))) << "an existing folder without a trailing slash";
    EXPECT_EQ(folderOf(QStringLiteral("~/Documents/")), url(home + QStringLiteral("/Documents")));
    EXPECT_EQ(folderOf(QStringLiteral("Documents")), url(home + QStringLiteral("/Documents"))) << "relative to the shown folder";
    // A file opens its folder with the file selected.
    EXPECT_EQ(folderOf(QStringLiteral("~/notes.txt")), url(home));
    EXPECT_EQ(selectOf(QStringLiteral("~/notes.txt")), url(home + QStringLiteral("/notes.txt")));
    // Partial or missing: no target (the panel completes the first, tells the second).
    EXPECT_TRUE(folderOf(QStringLiteral("~/Doc")).isEmpty());
    EXPECT_TRUE(folderOf(QStringLiteral("~/Nowhere")).isEmpty());
    EXPECT_TRUE(folderOf(QStringLiteral("/nowhere/at/all")).isEmpty());
    EXPECT_TRUE(folderOf(QString()).isEmpty());

    // The list of the same texts: "~/" lists the home's subfolders (which is why Return must not take the first), "~/Doc"
    // completes to Documents.
    QStringList names;
    QString answeredFor;
    QObject::connect(&app, &FilesApp::folderCompletions, &app, [&](const QString &text, const QVariantList &matches) {
        answeredFor = text;
        names.clear();
        for (const QVariant &m : matches)
            names << m.toMap().value(QStringLiteral("name")).toString();
    });
    app.completeFolder(QStringLiteral("~/"), base);
    ASSERT_TRUE(waitFor([&] { return answeredFor == QStringLiteral("~/"); }));
    EXPECT_TRUE(names.contains(QStringLiteral("Desktop")));
    EXPECT_TRUE(names.contains(QStringLiteral("Documents")));
    app.completeFolder(QStringLiteral("~/Doc"), base);
    ASSERT_TRUE(waitFor([&] { return answeredFor == QStringLiteral("~/Doc"); }));
    EXPECT_EQ(names, QStringList{QStringLiteral("Documents")});
    app.completeFolder(QStringLiteral("~/Nowhere"), base);
    ASSERT_TRUE(waitFor([&] { return answeredFor == QStringLiteral("~/Nowhere"); }));
    EXPECT_TRUE(names.isEmpty());
}

// A failed undo keeps the command on the stack (review of PR #98, mutant U3), a command of KIO's ends Files' redo history (U4), a
// New Folder with Selection that fails records nothing (U5), and a rollback that failed too says which items stayed changed and
// keeps them undoable.
TEST_F(FileOps, AFailedUndoKeepsTheCommandAndAKioCommandEndsTheRedoHistory)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("report.txt"), "r");
    app.makeAlias({url(d("report.txt"))}, nullptr);
    ASSERT_TRUE(QFileInfo(d("report.txt link")).isSymLink());
    // The user replaced the link by a file of their own: the undo is refused, nothing is removed, the command stays.
    ASSERT_TRUE(QFile::remove(d("report.txt link")));
    write(d("report.txt link"), "mine");
    app.undo();
    ASSERT_EQ(told.messages.size(), 1);
    EXPECT_TRUE(told.messages.first().contains(QStringLiteral("can’t be undone")));
    EXPECT_EQ(read(d("report.txt link")), QByteArray("mine"));
    EXPECT_TRUE(app.canUndo());
    EXPECT_FALSE(app.canRedo()) << "nothing was undone";
    // Put the link back: the same command undoes now.
    ASSERT_TRUE(QFile::remove(d("report.txt link")));
    ASSERT_TRUE(QFile::link(d("report.txt"), d("report.txt link")));
    app.undo();
    EXPECT_FALSE(present(d("report.txt link")));
    ASSERT_TRUE(app.canRedo());
    // A command of KIO's (a single rename) ends the redo history at once.
    app.rename(url(d("report.txt")), QStringLiteral("rapport.txt"), nullptr);
    EXPECT_FALSE(app.canRedo());
    ASSERT_TRUE(waitFor([&] { return present(d("rapport.txt")); }));
    app.redo();
    EXPECT_FALSE(present(d("report.txt link"))) << "the old redo is gone";
}

TEST_F(FileOps, AFailedNewFolderWithSelectionRecordsNothing)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("a.txt"), "a");
    write(d("b.txt"), "b");
    ASSERT_TRUE(QFile::remove(d("b.txt"))); // gone since the window listed it
    // Other tests of this binary may have left steps in the history: what counts is that this command adds none.
    const quint64 serial = KIO::FileUndoManager::self()->currentCommandSerialNumber();
    const QString undoBefore = app.undoText();
    app.newFolderWithItems({url(d("a.txt")), url(d("b.txt"))}, url(m_dir.path()), nullptr);
    ASSERT_EQ(told.messages.size(), 1);
    EXPECT_TRUE(told.messages.first().contains(QStringLiteral("Nothing was changed")));
    EXPECT_FALSE(present(d("New Folder With Items"))) << "the folder was made and taken away again";
    EXPECT_EQ(read(d("a.txt")), QByteArray("a"));
    EXPECT_EQ(app.undoText(), undoBefore) << "no undo step for a command that did nothing";
    EXPECT_EQ(KIO::FileUndoManager::self()->currentCommandSerialNumber(), serial);
    app.undo(); // nothing of this command to undo: no folder comes back from nowhere, a.txt stays where it is
    EXPECT_EQ(read(d("a.txt")), QByteArray("a"));
}

TEST_F(FileOps, ARollbackThatFailedToSaysWhatStayedChangedAndKeepsItUndoable)
{
    FilesApp app(QList<QUrl>{});
    write(d("a.txt"), "a");
    write(d("b.txt"), "b");
    write(d("c.txt"), "c");
    ASSERT_TRUE(QFile::remove(d("b.txt"))); // the second rename fails; the first cannot be put back (the folder is read-only by then)
    BatchOps::setStepHook([&](int step) {
        if (step == 0)
            ::chmod(QFile::encodeName(m_dir.path()).constData(), 0500);
    });
    QVariantMap add;
    add.insert(QStringLiteral("mode"), 1);
    add.insert(QStringLiteral("addText"), QStringLiteral("-x"));
    const QString why = app.renameItems({url(d("a.txt")), url(d("b.txt")), url(d("c.txt"))}, add, nullptr);
    BatchOps::setStepHook({});
    ::chmod(QFile::encodeName(m_dir.path()).constData(), 0700);
    EXPECT_TRUE(why.contains(QStringLiteral("These stayed changed"))) << why.toStdString();
    EXPECT_TRUE(why.contains(QStringLiteral("a-x.txt"))) << "it names the item";
    EXPECT_FALSE(why.contains(QStringLiteral("Nothing was changed")));
    EXPECT_EQ(read(d("a-x.txt")), QByteArray("a"));
    // What stayed done is one undo step.
    ASSERT_TRUE(app.canUndo());
    EXPECT_EQ(app.undoText(), QStringLiteral("Undo Rename 1 Item")) << "the singular";
    app.undo();
    EXPECT_EQ(read(d("a.txt")), QByteArray("a"));
    EXPECT_FALSE(present(d("a-x.txt")));
}

// A command whose undo stops half way keeps only the steps that were not undone (review of PR #98, A3): what was undone is not
// undone twice, and Undo again finishes it.
TEST_F(FileOps, APartlyUndoneCommandKeepsOnlyTheStepsNotUndone)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("a.txt"), "a");
    write(d("b.txt"), "b");
    QVariantMap add;
    add.insert(QStringLiteral("mode"), 1);
    add.insert(QStringLiteral("addText"), QStringLiteral("-x"));
    ASSERT_EQ(app.renameItems({url(d("a.txt")), url(d("b.txt"))}, add, nullptr), QString());
    ASSERT_EQ(app.undoText(), QStringLiteral("Undo Rename 2 Items"));
    // The undo puts b-x.txt back (its newest step first), then the folder turns read-only and a-x.txt cannot move.
    BatchOps::setStepHook([&](int step) {
        if (step == 0)
            ::chmod(QFile::encodeName(m_dir.path()).constData(), 0500);
    });
    app.undo();
    BatchOps::setStepHook({});
    ::chmod(QFile::encodeName(m_dir.path()).constData(), 0700);
    // The failing step reverted the one done before it (the folder is read-only: it could not), so one step stays undone.
    ASSERT_EQ(told.messages.size(), 1);
    EXPECT_TRUE(told.messages.first().contains(QStringLiteral("Part of it was undone")));
    const bool bBack = present(d("b.txt"));
    EXPECT_TRUE(bBack);
    EXPECT_TRUE(present(d("a-x.txt")));
    EXPECT_EQ(app.undoText(), QStringLiteral("Undo Rename 2 Items")) << "the command stays on the stack";
    // Undo again: only the step not undone runs (a second b-x.txt -> b.txt would fail), and the command is finished.
    app.undo();
    EXPECT_EQ(told.messages.size(), 1) << told.messages.last().toStdString();
    EXPECT_EQ(read(d("a.txt")), QByteArray("a"));
    EXPECT_EQ(read(d("b.txt")), QByteArray("b"));
    EXPECT_FALSE(present(d("a-x.txt")));
    EXPECT_TRUE(app.canRedo());
}

// The Copy window of a paste (FP-68): KIO's PasteJob forwards no amounts, so a pasted copy showed a bar that stayed empty and no
// "X of Y" line. Files follows the copy the paste runs inside: the published job tells the bytes, and names the items asked for
// and the folder they go to.
TEST_F(FileOps, APastedCopyShowsItsAmountsInTheCopyWindow)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    // The rows wait 250 ms before they are published, and a copy of this size ends sooner on a fast disk (tmpfs): the
    // test shortens that wait, which is not what it checks (it checks that the amounts reach the row).
    app.setProgressDelayForTests(1);
    const QByteArray block(1024, 'x');
    for (int i = 0; i < 8000; ++i)
        write(d("src/big/f") + QString::number(i), block);
    QDir().mkpath(d("dst"));
    app.copyToClipboard({url(d("src/big"))}, false);
    app.paste(url(d("dst")), nullptr);
    bool shown = false;
    QString detail;
    QString title;
    int percent = -1;
    waitFor([&] {
        const QVariantList rows = app.jobs();
        if (!rows.isEmpty()) {
            const QVariantMap row = rows.first().toMap();
            const QString line = row.value(QStringLiteral("detail")).toString();
            // The first row with amounts (a row before the sub-copy is found says "Preparing…").
            if (line.contains(QStringLiteral(" of "))) {
                shown = true;
                detail = line;
                title = row.value(QStringLiteral("title")).toString();
                percent = row.value(QStringLiteral("percent")).toInt();
            }
        }
        return shown || (rows.isEmpty() && present(d("dst/big/f7999")));
    });
    EXPECT_TRUE(shown) << "the paste published no amounts";
    EXPECT_TRUE(title.contains(QStringLiteral("big"))) << title.toStdString();
    EXPECT_TRUE(title.contains(QStringLiteral("dst"))) << title.toStdString();
    EXPECT_GE(percent, 0);
    // Let the job end before the scratch folder goes.
    waitFor([&] { return app.jobs().isEmpty() && present(d("dst/big/f7999")); }, 60000);
    EXPECT_TRUE(told.messages.isEmpty());
}

// A drop that is no move: on the folder the item is in (the release over the source's own column), or of a folder on itself or
// into its own tree. Nothing is moved or copied, no job runs, and a folder dropped into itself says why.
TEST_F(FileOps, ADropOnTheSourcesOwnPlaceMovesNothing)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("a.txt"), "a");
    write(d("dir/b.txt"), "b");
    QDir().mkpath(d("dir/sub"));
    app.drop({url(d("a.txt"))}, url(m_dir.path()), nullptr);
    app.drop({url(d("dir"))}, url(d("dir")), nullptr);
    app.drop({url(d("dir"))}, url(d("dir/sub")), nullptr);
    EXPECT_TRUE(app.jobs().isEmpty());
    EXPECT_EQ(told.messages.size(), 2) << "the two drops into itself say so, the one on its own folder is quiet";
    EXPECT_EQ(read(d("a.txt")), QByteArray("a"));
    EXPECT_EQ(read(d("dir/b.txt")), QByteArray("b"));
    EXPECT_FALSE(present(d("dir/sub/dir")));
    EXPECT_FALSE(present(d("dir/dir")));
}

// Move Item Here has a drop's checks: into the items' own folder nothing happens (KIO raised a conflict sheet for a move
// onto itself), and a folder moved into its own tree says why. No job runs.
TEST_F(FileOps, MoveItemHereOnTheItemsOwnPlaceMovesNothing)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("a.txt"), "a");
    QDir().mkpath(d("dir/sub"));
    app.copyToClipboard({url(d("a.txt"))}, false);
    app.moveHere(url(m_dir.path()), nullptr);
    EXPECT_TRUE(app.jobs().isEmpty());
    EXPECT_TRUE(told.messages.isEmpty()) << "its own folder is quiet";
    app.copyToClipboard({url(d("dir"))}, false);
    app.moveHere(url(d("dir/sub")), nullptr);
    EXPECT_TRUE(app.jobs().isEmpty());
    EXPECT_EQ(told.messages.size(), 1) << "into itself says so";
    EXPECT_EQ(read(d("a.txt")), QByteArray("a"));
    EXPECT_FALSE(present(d("dir/sub/dir")));
}

// Copy and Move to the Other Folder: the items go in, the clipboard keeps what it holds, one Undo each; what is already there, or would go into
// itself, is said and nothing runs.
TEST_F(FileOps, ItemsGoStraightIntoTheOtherFolder)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("a.txt"), "a");
    write(d("b.txt"), "b");
    QDir().mkpath(d("other"));
    app.copyToClipboard({url(d("b.txt"))}, true);
    app.transfer({url(d("a.txt"))}, url(d("other/")), nullptr, false);
    ASSERT_TRUE(waitFor([&] { return read(d("other/a.txt")) == QByteArray("a") && app.jobs().isEmpty(); }));
    EXPECT_TRUE(present(d("a.txt")));
    EXPECT_TRUE(app.cutPending()) << "what was cut is still cut";
    write(d("c.txt"), "c");
    app.transfer({url(d("c.txt"))}, url(d("other")), nullptr, true);
    ASSERT_TRUE(waitFor([&] { return read(d("other/c.txt")) == QByteArray("c") && !present(d("c.txt")) && app.jobs().isEmpty(); }));
    EXPECT_TRUE(app.cutPending());
    app.undo();
    EXPECT_TRUE(waitFor([&] { return present(d("c.txt")) && !present(d("other/c.txt")); }));
    EXPECT_TRUE(told.messages.isEmpty()) << told.messages.join(QLatin1Char('\n')).toStdString();

    app.transfer({url(d("other/a.txt"))}, url(d("other")), nullptr, true);
    app.transfer({url(d("other/a.txt"))}, url(d("other")), nullptr, false);
    EXPECT_EQ(told.messages.size(), 2) << "already there";
    app.transfer({url(d("other"))}, url(d("other")), nullptr, false);
    EXPECT_EQ(told.messages.size(), 3) << "into itself";
    EXPECT_TRUE(app.jobs().isEmpty());
    EXPECT_EQ(read(d("other/a.txt")), QByteArray("a"));
    app.cancelCut();
}

// Pause, Resume and One at a time on real copies (docs/specs/files.md, "Transfers"): a paused copy writes nothing, gives its turn, and ends once
// it goes on.
TEST_F(FileOps, APausedCopyWaitsAndGivesItsTurn)
{
    FilesApp app(QList<QUrl>{});
    const bool before = app.oneTransferAtATime();
    app.setOneTransferAtATime(true);
    QDir().mkpath(d("first"));
    QDir().mkpath(d("to"));
    QDir().mkpath(d("other"));
    for (int i = 0; i < 40; ++i)
        write(d("first") + QStringLiteral("/%1").arg(i), QByteArray(1000, 'x'));
    write(d("second.txt"), "2");
    const auto states = [&app] {
        QStringList out;
        for (const QVariant &job : app.jobs())
            out << job.toMap().value(QStringLiteral("state")).toString();
        return out.join(QLatin1Char(' ')).toStdString();
    };
    app.transfer({url(d("first"))}, url(d("to")), nullptr, false);
    ASSERT_TRUE(waitFor([&] { return app.jobs().size() == 1; }));
    const int first = app.jobs().constFirst().toMap().value(QStringLiteral("id")).toInt();
    app.pauseJob(first);
    EXPECT_EQ(states(), "paused");
    app.transfer({url(d("second.txt"))}, url(d("other")), nullptr, true);
    ASSERT_TRUE(waitFor([&] { return read(d("other/second.txt")) == QByteArray("2") && app.jobs().size() == 1; })) << "the second one has the turn";
    EXPECT_EQ(states(), "paused");
    waitFor([] { return false; }, 300);
    EXPECT_FALSE(present(d("to/first/39")));

    app.resumeJobs();
    ASSERT_TRUE(waitFor([&] { return app.jobs().isEmpty(); }));
    EXPECT_EQ(QDir(d("to/first")).entryList(QDir::Files).size(), 40);

    // Two that start together: the second waits, and Stop takes it out of the order.
    app.transfer({url(d("first"))}, url(d("other")), nullptr, false);
    app.transfer({url(d("to/first/1"))}, url(d("other")), nullptr, false);
    ASSERT_TRUE(waitFor([&] { return app.jobs().size() == 2; }));
    EXPECT_EQ(states(), "running waiting");
    app.cancelJob(app.jobs().constLast().toMap().value(QStringLiteral("id")).toInt());
    ASSERT_TRUE(waitFor([&] { return app.jobs().isEmpty(); }));
    EXPECT_EQ(QDir(d("other/first")).entryList(QDir::Files).size(), 40);
    waitFor([] { return false; }, 300);
    EXPECT_FALSE(present(d("other/1"))) << "stopped before it had started";

    // Stopped once it waits.
    app.transfer({url(d("first"))}, url(d("other/first")), nullptr, false);
    app.transfer({url(d("to/first/2"))}, url(d("other")), nullptr, false);
    ASSERT_TRUE(waitFor([&] { return app.jobs().size() == 2; }));
    app.pauseJob(app.jobs().constFirst().toMap().value(QStringLiteral("id")).toInt());
    app.pauseJob(app.jobs().constLast().toMap().value(QStringLiteral("id")).toInt());
    waitFor([] { return false; }, 300);
    EXPECT_EQ(states(), "paused paused");
    EXPECT_FALSE(present(d("other/2")));
    for (int left = 2; left > 0; --left)
        app.cancelJob(app.jobs().constFirst().toMap().value(QStringLiteral("id")).toInt());
    waitFor([] { return false; }, 300);
    EXPECT_TRUE(app.jobs().isEmpty());
    EXPECT_FALSE(present(d("other/2")));
    app.setOneTransferAtATime(before);
}

// The report of a copy that left items where they were (docs/specs/files.md, "Transfers").
TEST_F(FileOps, WhatWasLeftIsReported)
{
    FilesApp app(QList<QUrl>{});
    KioPrompts *prompts = KioDialogs::installed();
    ASSERT_NE(prompts, nullptr);
    prompts->setResponder([](const QVariantMap &) { return QVariantMap{{QStringLiteral("button"), QStringLiteral("skip")}, {QStringLiteral("applyToAll"), true}}; });
    QDir().mkpath(d("from"));
    QDir().mkpath(d("to"));
    QList<QUrl> sources;
    for (const char *name : {"a.txt", "b.txt", "c.txt"}) {
        write(d("from/") + QLatin1String(name), name);
        sources << url(d("from/") + QLatin1String(name));
    }
    write(d("to/a.txt"), "old");
    write(d("to/c.txt"), "old");
    for (const bool move : {false, true}) {
        app.transfer(sources, url(d("to")), nullptr, move);
        ASSERT_TRUE(waitFor([&] { return app.reports().size() == 1 && app.jobs().isEmpty(); })) << move;
        const QVariantMap report = app.reports().constFirst().toMap();
        const int left = report.value(QStringLiteral("left")).toInt();
        // The second time, "b.txt" is there too.
        EXPECT_EQ(left, move ? 3 : 2);
        const QVariantList items = report.value(QStringLiteral("items")).toList();
        ASSERT_EQ(items.size(), left);
        EXPECT_EQ(items.constFirst().toMap().value(QStringLiteral("name")).toString(), QStringLiteral("a.txt"));
        EXPECT_EQ(items.constFirst().toMap().value(QStringLiteral("url")).toUrl(), sources.constFirst());
        EXPECT_FALSE(items.constFirst().toMap().value(QStringLiteral("reason")).toString().isEmpty());
        EXPECT_TRUE(report.value(QStringLiteral("detail")).toString().endsWith(move ? QLatin1String("Nothing was moved") : QLatin1String("1 item copied")))
            << report.value(QStringLiteral("detail")).toString().toStdString();
        app.dismissReport(report.value(QStringLiteral("id")).toInt());
        EXPECT_TRUE(app.reports().isEmpty());
    }
    prompts->setResponder({});
    EXPECT_EQ(read(d("to/a.txt")), QByteArray("old"));

    // Nothing left behind: no report.
    app.transfer({sources.at(1)}, url(d("from/..")).adjusted(QUrl::NormalizePathSegments), nullptr, false);
    ASSERT_TRUE(waitFor([&] { return present(d("b.txt")) && app.jobs().isEmpty(); }));
    EXPECT_TRUE(app.reports().isEmpty());
}

// New File: an empty text file or a copy of a template, under a free name, twice in a row too; one Undo moves it to the Trash with
// what was written in it, Redo brings it back.
TEST_F(FileOps, ANewFileIsAFreeNameAndOneUndoStep)
{
    const QString templates = Templates::userFolder();
    // The scratch home of tst_kiodialogs.cpp's main(), never the person's.
    ASSERT_EQ(templates, qEnvironmentVariable("HOME") + QStringLiteral("/Templates"));
    write(templates + QStringLiteral("/Letter.v2.odt"), "Dear");
    QFile::setPermissions(templates + QStringLiteral("/Letter.v2.odt"), QFile::ReadOwner);
    FilesApp app(QList<QUrl>{});
    Told told(app);
    ASSERT_TRUE(waitFor([&] { return !app.templates().isEmpty(); }));
    EXPECT_EQ(app.templates().constFirst().toMap().value(QStringLiteral("name")).toString(), QStringLiteral("Letter.v2"));
    // On the disk of the scratch home: KIO has no Trash for a file in memory (tmpfs).
    const QTemporaryDir made(QDir::homePath() + QStringLiteral("/new-XXXXXX"));
    ASSERT_TRUE(made.isValid());
    const QUrl folder = url(made.path());
    const QString letter = made.filePath(QStringLiteral("Letter.v2.odt"));
    const auto entries = [&] { return QDir(made.path()).entryList(QDir::Files | QDir::NoDotAndDotDot, QDir::Name); };
    app.newFile(folder, {}, nullptr);
    app.newFile(folder, {}, nullptr);
    ASSERT_TRUE(waitFor([&] { return entries().size() == 2; })) << entries().join(QLatin1Char(' ')).toStdString();
    EXPECT_EQ(entries(), QStringList({QStringLiteral("untitled 2.txt"), QStringLiteral("untitled.txt")}));
    EXPECT_EQ(read(made.filePath(QStringLiteral("untitled.txt"))), QByteArray());
    const quint64 before = KIO::FileUndoManager::self()->currentCommandSerialNumber();
    app.newFile(folder, QStringLiteral("Letter.v2.odt"), nullptr);
    ASSERT_TRUE(waitFor([&] { return KIO::FileUndoManager::self()->currentCommandSerialNumber() != before; }));
    EXPECT_EQ(read(letter), QByteArray("Dear"));
    EXPECT_TRUE(QFileInfo(letter).isWritable()) << "a read-only template gives a file that can be written";
    EXPECT_TRUE(told.messages.isEmpty()) << told.messages.join(QLatin1Char('\n')).toStdString();
    // A template that went away meanwhile: said, nothing made.
    app.newFile(folder, QStringLiteral("Gone.odt"), nullptr);
    EXPECT_EQ(told.messages.size(), 1);
    EXPECT_EQ(entries().size(), 3);
    QDir(templates).removeRecursively();
    if (QStorageInfo(made.path()).fileSystemType() == "tmpfs")
        GTEST_SKIP() << "no Trash in memory: set GRASSFIELD_TEST_TMP to a folder on a disk";
    // Written in, then Undo: in the Trash, not lost.
    write(letter, "Dear Ada");
    app.undo();
    ASSERT_TRUE(waitFor([&] { return entries().size() == 2 && app.canRedo(); }));
    app.redo();
    ASSERT_TRUE(waitFor([&] { return read(letter) == QByteArray("Dear Ada"); }));
    // Moved out of the Trash: the next tests find it as it was.
    const QDir trash(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash/files"));
    EXPECT_TRUE(waitFor([&] { return !app.canRedo() && trash.entryList(QDir::AllEntries | QDir::NoDotAndDotDot).isEmpty(); }))
        << trash.entryList(QDir::AllEntries | QDir::NoDotAndDotDot).join(QLatin1Char(' ')).toStdString();
    EXPECT_EQ(told.messages.size(), 1);
}

// Duplicate twice in a row: the second run does not take the name the first one chose while that copy is not made yet (it
// raised a conflict sheet). Two copies, no message.
TEST_F(FileOps, DuplicateTwiceInARowGivesTwoCopies)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("dup/a.txt"), "a");
    app.duplicate({url(d("dup/a.txt"))}, nullptr);
    app.duplicate({url(d("dup/a.txt"))}, nullptr);
    const auto entries = [&] { return QDir(d("dup")).entryList(QDir::Files | QDir::NoDotAndDotDot); };
    EXPECT_TRUE(waitFor([&] { return entries().size() == 3; })) << entries().join(QLatin1Char(' ')).toStdString();
    EXPECT_TRUE(told.messages.isEmpty());
    // To the end of both: a copy whose folder goes under it asks what to do, and keeps the next test's application running.
    EXPECT_TRUE(waitFor([&] { return app.activity().isEmpty(); }));
}

// Share > Send with LocalSend… (ADR-0045 OC-13): FilesApp runs nothing but Omarchy's vector with existing local paths, and a
// development session runs nothing at all (systemd-run --user would open LocalSend on the owner's real desktop; security
// review LOW 2). The dev refusal comes before LocalSend is looked up, so the test needs no LocalSend.
// R-6.13.7: the person copies, and closes the window. The copy goes on to its end, and only then does Files stop.
TEST_F(FileOps, ACopyOutlivesTheLastWindowThenFilesStops)
{
    const QString original = m_dir.filePath(QStringLiteral("film.bin"));
    write(original, QByteArray(48 * 1024 * 1024, 'f'));
    FilesApp app({url(m_dir.path())});
    Told told(app);
    QWindow window;
    window.show();
    app.duplicate({url(original)}, nullptr);
    bool copyingWhenClosed = false;
    QTimer::singleShot(0, &window, [&] {
        copyingWhenClosed = !app.activity().isEmpty();
        window.close();
    });
    QTimer tooLong;
    tooLong.setSingleShot(true);
    QObject::connect(&tooLong, &QTimer::timeout, &tooLong, [] { QCoreApplication::exit(1); });
    tooLong.start(30000);
    EXPECT_EQ(QCoreApplication::exec(), 0); // it stops by itself
    Workers::startAgainForTests();
    EXPECT_TRUE(copyingWhenClosed);
    QStringList names = QDir(m_dir.path()).entryList(QDir::Files);
    EXPECT_EQ(names.removeAll(QStringLiteral("film.bin")), 1);
    ASSERT_EQ(names.size(), 1) << qPrintable(names.join(QLatin1Char(' ')));
    EXPECT_EQ(read(m_dir.filePath(names.first())), read(original));
    EXPECT_TRUE(told.messages.isEmpty()) << qPrintable(told.messages.join(QLatin1Char('\n')));
}

TEST_F(FileOps, SendWithLocalSendRefusesOtherVectorsAndADevSession)
{
    const QByteArray devBefore = qgetenv("GRASSFIELD_DEV");
    const QByteArray sessionBefore = qgetenv("GRASSFIELD_SESSION");
    const bool hadDev = qEnvironmentVariableIsSet("GRASSFIELD_DEV");
    const bool hadSession = qEnvironmentVariableIsSet("GRASSFIELD_SESSION");
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    FilesApp app(QList<QUrl>{});
    Told told(app);
    write(d("a.txt"));
    const QStringList prefix = {QStringLiteral("systemd-run"), QStringLiteral("--user"), QStringLiteral("--quiet"), QStringLiteral("--collect"),
                                QStringLiteral("localsend"), QStringLiteral("--headless"), QStringLiteral("send")};
    app.sendWithLocalSend(QStringList{QStringLiteral("sh"), QStringLiteral("-c"), QStringLiteral("true")});
    app.sendWithLocalSend(prefix + QStringList{QStringLiteral("relative.txt")});
    app.sendWithLocalSend(prefix + QStringList{d("missing.txt")});
    EXPECT_EQ(told.messages.size(), 3) << "another program, a relative path, a missing item: refused";
    told.messages.clear();
    app.sendWithLocalSend(prefix + QStringList{d("a.txt")});
    ASSERT_EQ(told.messages.size(), 1) << "a dev session sends nothing";
    EXPECT_TRUE(told.messages.first().contains(QStringLiteral("development session"))) << told.messages.first().toStdString();
    hadDev ? qputenv("GRASSFIELD_DEV", devBefore) : qunsetenv("GRASSFIELD_DEV");
    hadSession ? qputenv("GRASSFIELD_SESSION", sessionBefore) : qunsetenv("GRASSFIELD_SESSION");
}

// Owner report 2026-11-22 ("make WordCraft the default for Word files"): Change All… in the Grassfield session writes the session's
// own list through the shared writer, also for an application whose desktop file lists no type at all (an Omarchy web app picked
// with Other…), and KIO's lookup (what Files opens a document with) then answers that application; the user's mimeapps.list is
// never touched.
TEST_F(FileOps, ChangeAllMakesAnyApplicationTheSessionDefaultEvenOneThatListsNoType)
{
    const QByteArray desktopBefore = qgetenv("XDG_CURRENT_DESKTOP");
    qputenv("XDG_CURRENT_DESKTOP", "Grassfield:Hyprland");
    const QString apps = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/applications");
    write(apps + QStringLiteral("/gf-test-webapp-docs.desktop"),
          "[Desktop Entry]\nType=Application\nName=Docs Web App\nExec=/usr/bin/env true %u\n");
    // Asked until it answers: KSycoca looks at its folders at most every 1.5 s, and the test before this one may just have asked.
    ASSERT_TRUE(waitFor([] {
        KSycoca::self()->ensureCacheValid();
        return bool(KService::serviceByStorageId(QStringLiteral("gf-test-webapp-docs.desktop")));
    })) << "KService sees the scratch entry";
    FilesApp app(QList<QUrl>{});
    const QString type = QStringLiteral("application/msword");
    ASSERT_TRUE(app.setDefaultApplication(type, QStringLiteral("gf-test-webapp-docs.desktop")));
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    EXPECT_TRUE(read(config + QStringLiteral("/grassfield-mimeapps.list")).contains("application/msword=gf-test-webapp-docs.desktop;"));
    EXPECT_FALSE(read(config + QStringLiteral("/mimeapps.list")).contains("gf-test-webapp-docs")) << "the user's own list is not written";
    EXPECT_EQ(app.defaultApplication(type), QStringLiteral("gf-test-webapp-docs.desktop"));
    // KIO's own lookup once KService read the list again (what OpenUrlJob uses), not only Files' short memory of the choice.
    EXPECT_TRUE(waitFor([&type] {
        KSycoca::self()->ensureCacheValid();
        const KService::Ptr s = KApplicationTrader::preferredService(type);
        return s && s->storageId() == QLatin1String("gf-test-webapp-docs.desktop");
    }, 10000)) << "KApplicationTrader honours the session list for an application that lists no type";
    QFile::remove(apps + QStringLiteral("/gf-test-webapp-docs.desktop"));
    QFile::remove(config + QStringLiteral("/grassfield-mimeapps.list"));
    desktopBefore.isNull() ? qunsetenv("XDG_CURRENT_DESKTOP") : qputenv("XDG_CURRENT_DESKTOP", desktopBefore);
}

// Owner report 2026-11-22 (Trash view slow to refresh after Empty Trash): every change in the home trash, made by Files, the
// Dock's trash command or any other program, tells the listings of trash:/ to list it again (PlacesModel::trashChanged,
// FolderModel::trashChanged), and while a large Trash is emptied item after item the listing follows as they go: the watch is
// throttled, never postponed by a steady stream of changes.
TEST_F(FileOps, AChangeInTheHomeTrashTellsTheTrashListingsAtOnceAndKeepsTellingDuringALongEmpty)
{
    if (grassfield::apps::runmode::dev())
        GTEST_SKIP() << "a dev session never watches the trash (ADR-0011)";
    const QString files = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash/files");
    write(files + QStringLiteral("/one"));
    FilesApp app(QList<QUrl>{});
    auto *places = qobject_cast<PlacesModel *>(app.places());
    ASSERT_NE(places, nullptr);
    ASSERT_TRUE(waitFor([places] { return !places->trashEmpty(); })) << "the trash holds an item";
    int told = 0;
    QObject::connect(places, &PlacesModel::trashChanged, places, [&told] { ++told; });

    // Emptied by another program (nothing tells KIO's listers): the listings hear of it, and the Trash place shows empty.
    ASSERT_TRUE(QFile::remove(files + QStringLiteral("/one")));
    EXPECT_TRUE(waitFor([&told] { return told > 0; }, 3000)) << "a removal outside Files reaches the Trash listings";
    EXPECT_TRUE(waitFor([places] { return places->trashEmpty(); }, 3000));

    // A save elsewhere (the configuration folder, where KIO keeps trashrc, or the data folder) never lists the Trash again.
    told = 0;
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    const QString data = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    for (int i = 0; i < 5; ++i) {
        write(config + QStringLiteral("/unrelated-%1.conf").arg(i));
        write(data + QStringLiteral("/unrelated-%1.data").arg(i));
        QDeadlineTimer pause(80);
        while (!pause.hasExpired())
            QCoreApplication::processEvents(QEventLoop::AllEvents, 10);
    }
    waitFor([] { return false; }, 600);
    EXPECT_EQ(told, 0) << "an unrelated save told the Trash listings " << told << " times";
    const QString home = QStringLiteral("/h/.local/share/Trash/files");
    const QStringList volumes{QStringLiteral("/run/media/h/STICK/.Trash-1000/files")};
    EXPECT_TRUE(PlacesModel::trashListingPath(QStringLiteral("/h/.local/share/Trash/files"), home, volumes));
    EXPECT_TRUE(PlacesModel::trashListingPath(QStringLiteral("/h/.local/share/Trash"), home, volumes));
    EXPECT_TRUE(PlacesModel::trashListingPath(QStringLiteral("/run/media/h/STICK/.Trash-1000/files"), home, volumes));
    EXPECT_FALSE(PlacesModel::trashListingPath(QStringLiteral("/h/.config/trashrc"), home, volumes)) << "KIO's record is not a trash";
    EXPECT_FALSE(PlacesModel::trashListingPath(QStringLiteral("/h/.local/share"), home, volumes));
    EXPECT_FALSE(PlacesModel::trashListingPath(QStringLiteral("/run/media/h/STICK"), home, volumes));
    for (int i = 0; i < 5; ++i) {
        QFile::remove(config + QStringLiteral("/unrelated-%1.conf").arg(i));
        QFile::remove(data + QStringLiteral("/unrelated-%1.data").arg(i));
    }

    // A long stream of changes (an item every 40 ms for 1.2 s): the listings are told during the stream, not only after it.
    told = 0;
    QDeadlineTimer stream(1200);
    int n = 0;
    while (!stream.hasExpired()) {
        write(files + QStringLiteral("/item-%1").arg(n++));
        QDeadlineTimer pause(40);
        while (!pause.hasExpired())
            QCoreApplication::processEvents(QEventLoop::AllEvents, 10);
    }
    EXPECT_GE(told, 3) << "told " << told << " times during the stream";
    for (int i = 0; i < n; ++i)
        QFile::remove(files + QStringLiteral("/item-%1").arg(i));
}
