// The card of an item whose content cannot show (R-6.13.5, ADR-0083): what its button may do, what a folder holds.
#include "itemcard.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QTemporaryDir>
#include <QUrl>

#include <gtest/gtest.h>

#include <sys/stat.h>
#include <unistd.h>

using namespace preview;

namespace {

QString put(const QTemporaryDir &dir, const QString &name, const QByteArray &bytes = "x", bool executable = false)
{
    const QString path = dir.filePath(name);
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    EXPECT_TRUE(f.open(QIODevice::WriteOnly));
    f.write(bytes);
    f.close();
    if (executable)
        f.setPermissions(f.permissions() | QFile::ExeOwner | QFile::ExeUser);
    return path;
}

QStringList names(const QStringList &paths)
{
    QStringList out;
    for (const QString &p : paths)
        out << QFileInfo(p).fileName();
    return out;
}

} // namespace

TEST(ItemCard, TheButtonIsTheOneThatFitsTheItem)
{
    QTemporaryDir dir;
    // A document: the application of its type, decided by its content and name as Files decides.
    const Opener document = openerOf(put(dir, QStringLiteral("budget.xlsx"), "PK\x03\x04"));
    EXPECT_EQ(document.action, "open");
    EXPECT_EQ(document.mimeType, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet");
    // An archive: Files expands it.
    const Opener archive = openerOf(put(dir, QStringLiteral("photos.zip"), "PK\x03\x04"));
    EXPECT_EQ(archive.action, "open");
    EXPECT_TRUE(archive.mimeType.isEmpty());
    EXPECT_EQ(openerOf(dir.path()).action, "folder");
    // A script opens in the text editor, never in what would run it.
    EXPECT_EQ(openerOf(put(dir, QStringLiteral("run.sh"), "#!/bin/sh\ntrue\n", true)).mimeType, "text/plain");
}

// A program, a launcher, a program under a document's name: Glance offers to show them in Files, never to open them.
TEST(ItemCard, NothingThatRunsIsOfferedToOpen)
{
    QTemporaryDir dir;
    QFile self(QStringLiteral("/proc/self/exe"));
    ASSERT_TRUE(self.open(QIODevice::ReadOnly));
    const QByteArray program = self.read(4 * 1024 * 1024);
    EXPECT_EQ(openerOf(put(dir, QStringLiteral("tool"), program, true)).action, "show");
    EXPECT_EQ(openerOf(put(dir, QStringLiteral("photo.jpg"), program, true)).action, "show");
    EXPECT_EQ(openerOf(put(dir, QStringLiteral("setup.exe"), "MZ")).action, "show");
    EXPECT_EQ(openerOf(put(dir, QStringLiteral("app.desktop"), "[Desktop Entry]\nType=Application\nExec=true\n", true)).action, "show");
    ASSERT_EQ(::mkfifo(QFile::encodeName(dir.filePath(QStringLiteral("pipe"))).constData(), 0600), 0);
    EXPECT_EQ(openerOf(dir.filePath(QStringLiteral("pipe"))).action, "show") << "not opened, not even to look";
    QFile::link(dir.filePath(QStringLiteral("gone")), dir.filePath(QStringLiteral("dangling")));
    EXPECT_EQ(openerOf(dir.filePath(QStringLiteral("dangling"))).action, "show");
    EXPECT_TRUE(openerOf(dir.filePath(QStringLiteral("gone"))).action.isEmpty());
}

TEST(ItemCard, TheTrashIsLookedAtOnly)
{
    QTemporaryDir dir;
    const QString trash = QStringLiteral(".Trash-1000/files/");
    EXPECT_TRUE(inTrash(put(dir, trash + QStringLiteral("a.zip"), "PK\x03\x04")));
    EXPECT_FALSE(inTrash(dir.filePath(QStringLiteral("Trash/files/a.zip"))));
    EXPECT_TRUE(openerOf(dir.filePath(trash + QStringLiteral("a.zip"))).action.isEmpty()) << "nothing is expanded in the Trash";
    QDir(dir.path()).mkpath(trash + QStringLiteral("folder"));
    EXPECT_TRUE(openerOf(dir.filePath(trash + QStringLiteral("folder"))).action.isEmpty());
    EXPECT_EQ(openerOf(put(dir, trash + QStringLiteral("b.xlsx"), "PK\x03\x04")).action, "open");
    EXPECT_TRUE(openerOf(put(dir, trash + QStringLiteral("setup.exe"), "MZ")).action.isEmpty());
}

TEST(ItemCard, AFoldersFirstItemsComeInFilesOrder)
{
    QTemporaryDir dir;
    for (const char *name : {"10.txt", "9.txt", "b.txt", ".hidden", "zoo/x"})
        put(dir, QString::fromLatin1(name));
    const FolderItems shown = folderItems(dir.path(), SortSpec{}, false, 3);
    EXPECT_EQ(shown.count, 4);
    EXPECT_EQ(names(shown.first), (QStringList{QStringLiteral("zoo"), QStringLiteral("9.txt"), QStringLiteral("10.txt")}));
    EXPECT_EQ(folderItems(dir.path(), SortSpec{}, true, 1).count, 5) << "hidden items where Files shows them";
    QTemporaryDir empty;
    EXPECT_EQ(folderItems(empty.path(), SortSpec{}, false, 5).count, 0);
}

TEST(ItemCard, AFoldersWeightCountsEachFileOnceAndFollowsNoLink)
{
    QTemporaryDir dir;
    put(dir, QStringLiteral("a"), QByteArray(1000, 'a'));
    put(dir, QStringLiteral("deep/er/b"), QByteArray(500, 'b'));
    put(dir, QStringLiteral(".h/c"), QByteArray(77, 'c'));
    ASSERT_EQ(::link(QFile::encodeName(dir.filePath(QStringLiteral("a"))).constData(), QFile::encodeName(dir.filePath(QStringLiteral("twin"))).constData()), 0);
    QFile::link(QStringLiteral("/usr"), dir.filePath(QStringLiteral("elsewhere")));
    QFile::link(dir.path(), dir.filePath(QStringLiteral("loop")));
    const FolderWeight whole = folderWeight(dir.path(), {});
    EXPECT_EQ(whole.bytes, 1577) << "what KIO's own sum gives for the same folder (Files' card)";
    EXPECT_TRUE(whole.complete);
    // Asked through a link, the folder itself is looked at.
    QTemporaryDir other;
    QFile::link(dir.path(), other.filePath(QStringLiteral("link")));
    EXPECT_EQ(folderWeight(other.filePath(QStringLiteral("link")), {}).bytes, 1577);
    // Stopped: at once, and said.
    int asked = 0;
    EXPECT_FALSE(folderWeight(dir.path(), [&asked] { return ++asked > 1; }).complete);
    EXPECT_FALSE(folderWeight(dir.path(), {}, -1).complete);
}

// The thumbnail Files made of a file that is no picture, by the shared cache's rules: its address' MD5, its date in the thumbnail.
TEST(ItemCard, TheThumbnailFilesMade)
{
    QTemporaryDir dir;
    const QByteArray cache = qgetenv("XDG_CACHE_HOME");
    qputenv("XDG_CACHE_HOME", dir.filePath(QStringLiteral("cache")).toUtf8());
    const QString path = dir.filePath(QStringLiteral("a film é.mp4"));
    ASSERT_TRUE(QFile(path).open(QIODevice::WriteOnly));
    const auto side = [&](int wanted) { return preview::cachedThumbnail(path, wanted).width(); };
    EXPECT_EQ(side(256), 0);
    const QString name = QString::fromLatin1(QCryptographicHash::hash(QUrl::fromLocalFile(path).toEncoded(QUrl::FullyEncoded), QCryptographicHash::Md5).toHex()) + QStringLiteral(".png");
    const auto keep = [&](const char *folder, int pixels, qint64 date) {
        const QString place = dir.filePath(QStringLiteral("cache/thumbnails/") + QLatin1String(folder));
        QDir().mkpath(place);
        QImage image(pixels, pixels, QImage::Format_RGB32);
        image.fill(Qt::red);
        image.setText(QStringLiteral("Thumb::MTime"), QString::number(date));
        EXPECT_TRUE(image.save(place + QLatin1Char('/') + name));
    };
    const qint64 now = QFileInfo(path).lastModified().toSecsSinceEpoch();
    keep("normal", 128, now);
    EXPECT_EQ(side(256), 128) << "the largest there is";
    keep("large", 256, now);
    keep("x-large", 512, now);
    EXPECT_EQ(side(256), 256) << "the smallest that is large enough";
    EXPECT_EQ(side(300), 512);
    keep("large", 256, now - 60);
    EXPECT_EQ(side(256), 512) << "one of an older version of the file is not shown";
    if (cache.isNull())
        qunsetenv("XDG_CACHE_HOME");
    else
        qputenv("XDG_CACHE_HOME", cache);
}
