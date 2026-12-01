// What the Trash and the sidebar SHOW after changes made outside Files (audit 2026-11-30, bug 3: "after emptying the Trash you
// must leave and come back to see it gone; same after adding a disk"). The tests before checked that a signal was sent, never
// the rows a window shows nor KIO's cache of listings. Over the real FilesApp, FolderModel, PlacesModel and kio_trash, in the
// scratch home of files-kio-tests, with a private session bus where KIO's notifications are the subject:
// - an emptied Trash opened again lists nothing (KIO kept a 3-minute copy of the old listing, 3.2);
// - the Dock's trash:/// is listed as trash:/, the address of KIO's notifications (3.1);
// - a folder shown inside the Trash goes to the Trash once the Trash is emptied (3.3);
// - the sidebar's full or empty Trash comes from the trash folders, KIO's record aside, other volumes' trashes included (3.4);
// - a favorite on a volume is available once the volume is mounted (3.5); a shown folder is listed again when a file system is
//   mounted on it; an item trashed right after the Trash folder was made is listed (3.6).
// Nothing here empties a real trash: "another program" removes the scratch home trash's own files (KIO's and gio's Empty Trash
// empty the trash of every mounted volume, the owner's too).
// Part of files-kio-tests.
#include "filesapp.h"
#include "foldermodel.h"
#include "navlogic.h"
#include "placesmodel.h"
#include "runmode.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QThread>

#include <KCoreDirLister>

#include <gtest/gtest.h>

#include <functional>
#include <sys/stat.h>
#include <unistd.h>

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 10000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        QThread::msleep(2);
    }
    return done();
}

void spin(int ms)
{
    waitFor([] { return false; }, ms);
}

QStringList names(const FolderModel *m)
{
    QStringList out;
    for (int r = 0; r < m->count(); ++r)
        out << m->nameAt(r);
    return out;
}

QString trashDir()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash");
}

int onDisk()
{
    return int(QDir(trashDir() + QStringLiteral("/files")).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System).size());
}

void write(const QString &path, const QByteArray &bytes = QByteArray("x"))
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write(bytes);
}

// Another program trashes `name` into the home trash (what gio trash and GTK applications write; KIO hears nothing).
void trashOutside(const QString &name)
{
    write(trashDir() + QStringLiteral("/files/") + name);
    write(trashDir() + QStringLiteral("/info/") + name + QStringLiteral(".trashinfo"),
          QByteArray("[Trash Info]\nPath=/tmp/") + name.toUtf8() + QByteArray("\nDeletionDate=2026-11-30T10:00:00\n"));
}

// Another program empties the home trash (what `gio trash --empty` does there; KIO hears nothing).
void emptyOutside()
{
    for (const char *sub : {"files", "info"}) {
        QDir dir(trashDir() + QLatin1Char('/') + QLatin1String(sub));
        for (const QString &entry : dir.entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System)) {
            const QString path = dir.filePath(entry);
            if (QFileInfo(path).isDir() && !QFileInfo(path).isSymLink())
                QDir(path).removeRecursively();
            else
                QFile::remove(path);
        }
    }
}

// Trashes `count` new files through Files (KIO::trash), as a user would, and waits for them.
void trashThroughFiles(FilesApp &app, const QString &tag, int count)
{
    QList<QUrl> urls;
    const QString src = QDir::homePath() + QStringLiteral("/src");
    for (int i = 0; i < count; ++i) {
        const QString path = src + QStringLiteral("/%1-%2.txt").arg(tag).arg(i);
        write(path);
        urls << QUrl::fromLocalFile(path);
    }
    const int before = onDisk();
    app.trash(urls);
    ASSERT_TRUE(waitFor([&] { return onDisk() >= before + count; })) << "KIO trashed the files";
}

void listed(FolderModel *m, const QUrl &url)
{
    m->setUrl(url);
    ASSERT_TRUE(waitFor([m] { return !m->loading(); })) << "listed " << url.toString().toStdString();
}

// Each test starts from an empty home trash and a Trash folder in place (KIO's own Empty Trash is never run here).
class TrashListing : public ::testing::Test
{
protected:
    void SetUp() override
    {
        if (grassfield::apps::runmode::dev())
            GTEST_SKIP() << "a dev session never watches nor lists the trash (ADR-0011)";
        emptyOutside();
    }
};
} // namespace

// 3.2: the Trash left for another folder, emptied by another program (the Dock's `gio trash --empty`), then opened again. KIO
// kept its listing of trash:/ for 3 minutes and gave it back: the window showed every emptied item (3 rows for 0 files).
TEST_F(TrashListing, AnEmptiedTrashOpenedAgainListsNothing)
{
    FilesApp app(QList<QUrl>{});
    auto *m = qobject_cast<FolderModel *>(app.createFolderModel(nullptr));
    ASSERT_NE(m, nullptr);
    trashThroughFiles(app, QStringLiteral("cache"), 3);
    m->setUrl(QUrl(QStringLiteral("trash:/")));
    ASSERT_TRUE(waitFor([m] { return !m->loading() && m->count() == 3; })) << names(m).join(QLatin1Char(',')).toStdString();

    listed(m, QUrl::fromLocalFile(QDir::homePath()));
    emptyOutside();
    spin(800); // the trash watch has seen it by now
    m->setUrl(QUrl(QStringLiteral("trash:/")));
    EXPECT_TRUE(waitFor([m] { return !m->loading() && m->count() == 0; }, 3000))
        << "the emptied Trash lists " << names(m).join(QLatin1Char(',')).toStdString();

    // The other way: an item trashed by another program while the window shows another folder.
    listed(m, QUrl::fromLocalFile(QDir::homePath()));
    trashOutside(QStringLiteral("late.txt"));
    spin(800);
    m->setUrl(QUrl(QStringLiteral("trash:/")));
    EXPECT_TRUE(waitFor([m] { return !m->loading() && names(m) == QStringList{QStringLiteral("late.txt")}; }, 3000))
        << "the Trash lists " << names(m).join(QLatin1Char(',')).toStdString();
    delete m;
}

// 3.2, the same through KIO's cache alone: a listing of trash:/ that no window shows any more is marked out of date when the trash
// changes (PlacesModel's own lister), so another lister of the process (a Files window, a panel) never gets the old copy.
TEST_F(TrashListing, KiosCachedListingIsMarkedOutOfDateWhenTheTrashChanges)
{
    FilesApp app(QList<QUrl>{});
    trashThroughFiles(app, QStringLiteral("kept"), 2);
    {
        KCoreDirLister lister;
        lister.setAutoErrorHandlingEnabled(false);
        lister.openUrl(QUrl(QStringLiteral("trash:/")));
        ASSERT_TRUE(waitFor([&lister] { return lister.isFinished() && lister.items().size() == 2; }));
    } // KIO keeps the listing in its cache
    emptyOutside();
    spin(800);
    KCoreDirLister again;
    again.setAutoErrorHandlingEnabled(false);
    again.openUrl(QUrl(QStringLiteral("trash:/"))); // no Reload: what KIO's cache gives
    EXPECT_TRUE(waitFor([&again] { return again.isFinished() && again.items().isEmpty(); }, 3000))
        << "KIO's cache gave back " << again.items().size() << " emptied items";
}

// 3.1: the Dock opened trash:/// (gio's spelling), a different KIO listing from trash:/, which kio_trash's notifications name.
TEST_F(TrashListing, TheTrashOpenedAsTrashTripleSlashIsListedAsTrash)
{
    EXPECT_EQ(NavLogic::canonicalUrl(QUrl(QStringLiteral("trash:///"))), QUrl(QStringLiteral("trash:/")));
    FilesApp app(QList<QUrl>{});
    auto *m = qobject_cast<FolderModel *>(app.createFolderModel(nullptr));
    m->setUrl(QUrl(QStringLiteral("trash:///")));
    EXPECT_EQ(m->url(), QUrl(QStringLiteral("trash:/")));
    EXPECT_TRUE(m->isTrash());
    EXPECT_EQ(app.locationUrl(QStringLiteral("trash:///"), QUrl()), QUrl(QStringLiteral("trash:/")));
    EXPECT_TRUE(app.sameUrl(QUrl(QStringLiteral("trash:///")), QUrl(QStringLiteral("trash:/"))));
    auto *places = qobject_cast<PlacesModel *>(app.places());
    const int row = places->rowForUrl(QUrl(QStringLiteral("trash:///")));
    ASSERT_GE(row, 0) << "the sidebar's Trash is highlighted";
    EXPECT_EQ(places->data(places->index(row), PlacesModel::KindRole).toString(), QStringLiteral("trash"));
    delete m;
}

// 3.1 over the session bus: KIO's own notification of a Trash change (kded6's trashdirnotify, kio_trash) names trash:/. A window
// opened on trash:/// heard nothing of it and kept the emptied items. No FilesApp here: only KIO's notification can tell it.
TEST_F(TrashListing, KiosNotificationReachesATrashOpenedAsTrashTripleSlash)
{
    if (!QDBusConnection::sessionBus().isConnected())
        GTEST_SKIP() << "no private session bus (dbus-daemon missing)";
    if (QStandardPaths::findExecutable(QStringLiteral("dbus-send")).isEmpty())
        GTEST_SKIP() << "dbus-send missing";
    trashOutside(QStringLiteral("notified.txt"));
    FolderModel m;
    m.setUrl(QUrl(QStringLiteral("trash:///")));
    ASSERT_TRUE(waitFor([&m] { return !m.loading() && m.count() == 1; })) << names(&m).join(QLatin1Char(',')).toStdString();
    emptyOutside();
    spin(300);
    ASSERT_EQ(m.count(), 1) << "nothing but KIO's notification tells this listing";
    // What kded6's trashdirnotify sends when a trash folder changes, from another process.
    QProcess send;
    send.start(QStringLiteral("dbus-send"), {QStringLiteral("--session"), QStringLiteral("--type=signal"), QStringLiteral("/"),
                                             QStringLiteral("org.kde.KDirNotify.FilesChanged"), QStringLiteral("array:string:trash:/")});
    ASSERT_TRUE(send.waitForFinished(5000));
    ASSERT_EQ(send.exitCode(), 0) << send.readAllStandardError().toStdString();
    EXPECT_TRUE(waitFor([&m] { return m.count() == 0; }, 3000)) << "the Trash still lists " << names(&m).join(QLatin1Char(',')).toStdString();
}

// 3.3: a folder opened from the Trash, then the Trash emptied (or the folder put back): KIO's update of it fails and says only
// "canceled", so the window kept the folder's rows. It goes to the Trash.
TEST_F(TrashListing, AFolderShownInsideTheTrashGoesToTheTrashOnceItIsGone)
{
    FilesApp app(QList<QUrl>{});
    auto *m = qobject_cast<FolderModel *>(app.createFolderModel(nullptr));
    const QString folder = QDir::homePath() + QStringLiteral("/src/trashed-folder");
    write(folder + QStringLiteral("/inner-0.txt"));
    write(folder + QStringLiteral("/inner-1.txt"));
    app.trash({QUrl::fromLocalFile(folder)});
    ASSERT_TRUE(waitFor([] { return onDisk() == 1; }));
    m->setUrl(QUrl(QStringLiteral("trash:/")));
    ASSERT_TRUE(waitFor([m] { return !m->loading() && m->count() == 1; }));
    const QUrl inside = m->urlAt(0);
    m->setUrl(inside);
    ASSERT_TRUE(waitFor([m] { return !m->loading() && m->count() == 2; })) << names(m).join(QLatin1Char(',')).toStdString();
    // The window follows a redirection (BrowserTab.onRedirected).
    QList<QUrl> redirected;
    QObject::connect(m, &FolderModel::redirected, m, [&redirected, m](const QUrl &to) {
        redirected << to;
        m->setUrl(to);
    });
    emptyOutside();
    EXPECT_TRUE(waitFor([&redirected] { return !redirected.isEmpty(); }, 3000)) << "still in " << m->url().toString().toStdString();
    EXPECT_EQ(redirected.value(0), QUrl(QStringLiteral("trash:/")));
    EXPECT_TRUE(waitFor([m] { return !m->loading() && m->count() == 0; }, 3000)) << names(m).join(QLatin1Char(',')).toStdString();

    // A change that leaves the shown folder in the Trash keeps the window there.
    redirected.clear();
    write(folder + QStringLiteral("/inner-0.txt"));
    app.trash({QUrl::fromLocalFile(folder)});
    ASSERT_TRUE(waitFor([] { return onDisk() == 1; }));
    listed(m, QUrl(QStringLiteral("trash:/")));
    ASSERT_TRUE(waitFor([m] { return m->count() == 1; }));
    listed(m, m->urlAt(0));
    trashOutside(QStringLiteral("another.txt"));
    spin(1200);
    EXPECT_TRUE(redirected.isEmpty()) << "left a folder that is still in the Trash";
    EXPECT_EQ(m->count(), 1);
    delete m;
}

// 3.4: the sidebar read "empty" from KIO's record ([Status] Empty of trashrc), which only KIO writes: after the Dock's gio empty
// it said "full" for ever (and Empty Trash stayed offered). It reads the trash folders themselves.
TEST_F(TrashListing, TheSidebarTellsFullOrEmptyFromTheTrashFoldersNotFromKiosRecord)
{
    const QString trashrc = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/trashrc");
    write(trashrc, "[Status]\nEmpty=false\n");
    {
        FilesApp app(QList<QUrl>{});
        auto *places = qobject_cast<PlacesModel *>(app.places());
        spin(500);
        EXPECT_TRUE(places->trashEmpty()) << "KIO's record says full, the trash folders are empty";
        trashOutside(QStringLiteral("one.txt"));
        EXPECT_TRUE(waitFor([places] { return !places->trashEmpty(); }, 3000));
        emptyOutside();
        EXPECT_TRUE(waitFor([places] { return places->trashEmpty(); }, 3000)) << "emptied by another program";
    }
    write(trashrc, "[Status]\nEmpty=true\n");
    trashOutside(QStringLiteral("two.txt"));
    FilesApp app(QList<QUrl>{});
    auto *places = qobject_cast<PlacesModel *>(app.places());
    EXPECT_TRUE(waitFor([places] { return !places->trashEmpty(); }, 3000)) << "KIO's record says empty, the trash folder holds an item";
    QFile::remove(trashrc);
}

// 3.4, the inverse case and 3.6: only another volume's trash (<mount point>/.Trash-<uid>) holds items. The sidebar said empty
// (Empty Trash was not offered) while the Trash listed them, and nothing watched that trash.
TEST_F(TrashListing, AnotherVolumesTrashCountsAndIsWatched)
{
    // A folder on another file system than the home stands for the volume (a test cannot mount one); the mount table says it is
    // an ext4 mount.
    struct stat home{}, shm{};
    if (::stat(QFile::encodeName(QDir::homePath()).constData(), &home) != 0 || ::stat("/dev/shm", &shm) != 0 || home.st_dev == shm.st_dev
        || ::access("/dev/shm", W_OK) != 0)
        GTEST_SKIP() << "no writable /dev/shm on another file system than the scratch home";
    QTemporaryDir volume(QStringLiteral("/dev/shm/gf-volume-XXXXXX"));
    ASSERT_TRUE(volume.isValid());
    const QString own = QStringLiteral("/.Trash-") + QString::number(::getuid());
    const QString files = volume.path() + own + QStringLiteral("/files");
    ASSERT_TRUE(QDir().mkpath(files));
    write(files + QStringLiteral("/on-the-stick.txt"));
    const QByteArray table = "25 1 0:21 / / rw - overlay overlay rw\n36 25 8:1 / " + QFile::encodeName(volume.path())
                             + " rw,relatime shared:1 - ext4 /dev/sdz1 rw\n37 25 0:5 / /proc rw - proc proc rw\n";
    PlacesModel::setMountTableForTest([table] { return table; });
    {
        FilesApp app(QList<QUrl>{});
        auto *places = qobject_cast<PlacesModel *>(app.places());
        EXPECT_TRUE(waitFor([places] { return !places->trashEmpty(); }, 3000)) << "the stick's trash holds an item";
        int told = 0;
        QObject::connect(places, &PlacesModel::trashChanged, places, [&told] { ++told; });
        ASSERT_TRUE(QFile::remove(files + QStringLiteral("/on-the-stick.txt")));
        EXPECT_TRUE(waitFor([places] { return places->trashEmpty(); }, 3000)) << "emptied on the stick";
        EXPECT_GT(told, 0) << "the Trash listings were told";
        write(files + QStringLiteral("/again.txt"));
        EXPECT_TRUE(waitFor([places] { return !places->trashEmpty(); }, 3000));
    }
    PlacesModel::setMountTableForTest({});

    // Which folders are candidates: local disk file systems only (never a network, FUSE or pseudo one), both trash forms.
    const QByteArray mixed = "1 0 8:1 / / rw - ext4 /dev/sda1 rw\n"
                             "2 1 8:17 / /run/media/u/STICK\\040A rw - vfat /dev/sdb1 rw\n"
                             "3 1 0:40 / /mnt/nas rw - cifs //nas/share rw\n"
                             "4 1 0:41 / /home/u/remote rw - fuse.sshfs u@h: rw\n"
                             "5 1 0:5 / /proc rw - proc proc rw\n";
    EXPECT_EQ(PlacesModel::volumeTrashCandidates(mixed, 1000),
              QStringList({QStringLiteral("/.Trash/1000/files"), QStringLiteral("/.Trash-1000/files"), QStringLiteral("/run/media/u/STICK A/.Trash/1000/files"),
                           QStringLiteral("/run/media/u/STICK A/.Trash-1000/files")}));
    EXPECT_EQ(PlacesModel::mountPoints(mixed),
              QStringList({QStringLiteral("/"), QStringLiteral("/run/media/u/STICK A"), QStringLiteral("/mnt/nas"), QStringLiteral("/home/u/remote"), QStringLiteral("/proc")}));
}

// 3.5: a favorite on a removable disk stayed dimmed after the disk was mounted until Files started again (only a rebuild asked
// the folders about, and udisks2's mount came as a relist).
TEST_F(TrashListing, AFavoriteOnAVolumeIsAvailableOnceTheVolumeIsMounted)
{
    QTemporaryDir media(QDir::homePath() + QStringLiteral("/media-XXXXXX"));
    ASSERT_TRUE(media.isValid());
    const QString stick = media.filePath(QStringLiteral("STICK"));
    const QUrl photos = QUrl::fromLocalFile(stick + QStringLiteral("/Photos"));
    PlacesModel places;
    QStringList told;
    QObject::connect(&places, &PlacesModel::mountsChanged, &places, [&told](const QStringList &points) { told << points; });
    const auto unavailable = [&places, &photos] {
        for (int r = 0; r < places.rowCount(); ++r) {
            if (places.data(places.index(r), PlacesModel::UrlRole).toUrl() == photos)
                return places.data(places.index(r), PlacesModel::UnavailableRole).toBool();
        }
        return false;
    };
    places.setFavorites({photos}, {});
    ASSERT_TRUE(waitFor(unavailable, 3000)) << "the favorite is dimmed while its disk is not there";
    VolumeLogic::Volume volume;
    volume.path = QStringLiteral("/org/freedesktop/UDisks2/block_devices/sdz1");
    volume.device = QStringLiteral("/dev/sdz1");
    volume.name = QStringLiteral("STICK");
    volume.icon = QStringLiteral("drive-removable-media");
    places.setUdisksVolumes({volume}); // plugged, not mounted
    spin(300);
    EXPECT_TRUE(unavailable());
    ASSERT_TRUE(QDir().mkpath(stick + QStringLiteral("/Photos"))); // what the mount brings
    volume.mountPoint = stick;
    places.setUdisksVolumes({volume}); // udiskie mounted it
    EXPECT_TRUE(waitFor([&unavailable] { return !unavailable(); }, 2000)) << "the favorite stays dimmed after the mount";
    EXPECT_TRUE(waitFor([&told] { return !told.isEmpty(); }, 2000));
    EXPECT_EQ(told, QStringList{stick});
}

// 3.6: a file system mounted on the folder a window shows: inotify does not see a mount, so the window kept the old contents.
// A mount point on, above or right inside the shown folder lists it again; any other is ignored.
TEST_F(TrashListing, AMountOnOrAroundTheShownFolderListsItAgain)
{
    QTemporaryDir dir(QDir::homePath() + QStringLiteral("/shown-XXXXXX"));
    ASSERT_TRUE(dir.isValid());
    const QString shown = dir.filePath(QStringLiteral("mnt"));
    ASSERT_TRUE(QDir().mkpath(shown));
    FolderModel m;
    listed(&m, QUrl::fromLocalFile(shown));
    for (const QString &other : {QStringLiteral("/"), dir.filePath(QStringLiteral("elsewhere")), shown + QStringLiteral("/a/b"), shown + QStringLiteral("x")}) {
        m.mountsChanged({other});
        EXPECT_FALSE(m.loading()) << "listed again for " << other.toStdString();
    }
    for (const QString &point : {shown, dir.path(), shown + QStringLiteral("/stick")}) {
        m.mountsChanged({point});
        EXPECT_TRUE(m.loading()) << "not listed again for " << point.toStdString();
        ASSERT_TRUE(waitFor([&m] { return !m.loading(); }));
    }
}

// 3.6: the items trashed right after the home Trash folder was made (a new account) were missed: nothing watched the folder
// before it existed, and its watch came later.
TEST_F(TrashListing, AnItemTrashedRightAfterTheTrashFolderIsMadeIsListed)
{
    QDir(trashDir()).removeRecursively();
    FilesApp app(QList<QUrl>{});
    auto *m = qobject_cast<FolderModel *>(app.createFolderModel(nullptr));
    auto *places = qobject_cast<PlacesModel *>(app.places());
    spin(300);
    // The first item ever trashed, by another program (gio makes Trash/files and Trash/info as it goes); the Trash is opened.
    trashOutside(QStringLiteral("first.txt"));
    m->setUrl(QUrl(QStringLiteral("trash:/")));
    ASSERT_TRUE(waitFor([m] { return !m->loading() && m->count() == 1; })) << names(m).join(QLatin1Char(',')).toStdString();
    trashOutside(QStringLiteral("other.txt")); // at once
    EXPECT_TRUE(waitFor([m] { return m->count() == 2; }, 3000)) << names(m).join(QLatin1Char(',')).toStdString();
    EXPECT_TRUE(waitFor([places] { return !places->trashEmpty(); }, 3000)) << "the Trash place shows full";
    delete m;
}
