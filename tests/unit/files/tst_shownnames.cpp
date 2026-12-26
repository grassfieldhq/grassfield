// What a listing shows of its items (FolderModel over a real KIO listing of a scratch folder): the person's own folders under one
// name wherever they appear, the kinds with a capital and short, a launcher's own icon, the dates of a new day.
// Part of files-kio-tests (a scratch home).
#include "filelogic.h"
#include "filesapp.h"
#include "foldermodel.h"

#include <QBuffer>
#include <QClipboard>
#include <QCoreApplication>
#include <QDate>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QMimeData>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QThread>
#include <QTranslator>

#include <gtest/gtest.h>

#include <functional>

namespace {

bool waitFor(const std::function<bool()> &condition)
{
    QDeadlineTimer deadline(10000);
    while (!condition() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        QThread::msleep(5);
    }
    return condition();
}

void write(const QString &path, const QByteArray &bytes)
{
    QFile file(path);
    ASSERT_TRUE(file.open(QIODevice::WriteOnly)) << qPrintable(path);
    file.write(bytes);
}

// French for the two names the test reads.
class French : public QTranslator
{
public:
    QString translate(const char *context, const char *source, const char *, int) const override
    {
        if (qstrcmp(context, "FileLogic") != 0)
            return QString();
        if (qstrcmp(source, "Downloads") == 0)
            return QStringLiteral("Téléchargements");
        if (qstrcmp(source, "Desktop") == 0)
            return QStringLiteral("Bureau");
        return qstrcmp(source, "Pictures") == 0 ? QStringLiteral("Images") : QString();
    }
};

// user-dirs.dirs as xdg-user-dirs writes it, taken away afterwards.
class ShownNames : public ::testing::Test
{
protected:
    void SetUp() override
    {
        const QDir home(QDir::homePath());
        for (const char *name : {"Downloads", "Photos", "work/Downloads"})
            ASSERT_TRUE(home.mkpath(QString::fromLatin1(name)));
        m_userDirs = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/user-dirs.dirs");
        write(m_userDirs, "XDG_DOWNLOAD_DIR=\"$HOME/Downloads\"\nXDG_PICTURES_DIR=\"$HOME/Photos\"\nXDG_DESKTOP_DIR=\"$HOME/\"\n");
        QCoreApplication::installTranslator(&m_french);
    }
    void TearDown() override
    {
        QCoreApplication::removeTranslator(&m_french);
        QFile::remove(m_userDirs);
        QDir home(QDir::homePath());
        for (const char *name : {"Downloads", "Photos", "work"})
            QDir(home.filePath(QString::fromLatin1(name))).removeRecursively();
    }

    French m_french;
    QString m_userDirs;
};

} // namespace

// One folder, one name (A5-41): the sidebar said "Téléchargements" and every other place "Downloads".
TEST_F(ShownNames, APersonsFolderHasOneName)
{
    const QString home = QDir::homePath();
    EXPECT_EQ(FileLogic::shownFolderName(home + QStringLiteral("/Downloads"), QStringLiteral("Downloads")), QStringLiteral("Téléchargements"));
    EXPECT_EQ(FileLogic::shownFolderName(home + QStringLiteral("/work/Downloads"), QStringLiteral("Downloads")), QStringLiteral("Downloads"))
        << "another folder of that name keeps it";
    EXPECT_EQ(FileLogic::shownFolderName(home + QStringLiteral("/Photos"), QStringLiteral("Photos")), QStringLiteral("Photos"))
        << "a name the person chose stays";

    EXPECT_EQ(FileLogic::shownFolderName(home + QStringLiteral("/Desktop"), QStringLiteral("Desktop")), QStringLiteral("Bureau"))
        << "Omarchy's list says the home folder: the desktop's own rule";

    const auto segments = FileLogic::pathSegments(QUrl::fromLocalFile(home + QStringLiteral("/Downloads/work")), home, QStringLiteral("Computer"), QStringLiteral("Trash"));
    ASSERT_EQ(segments.size(), 3);
    EXPECT_EQ(segments.at(1).label, QStringLiteral("Téléchargements"));
    EXPECT_EQ(segments.at(1).url, QUrl::fromLocalFile(home + QStringLiteral("/Downloads"))) << "the address stays";

    FolderModel model;
    model.setUrl(QUrl::fromLocalFile(home));
    const auto rowOf = [&](const QString &path) { return model.rowForUrl(QUrl::fromLocalFile(home + path)); };
    ASSERT_TRUE(waitFor([&] { return !model.loading() && rowOf(QStringLiteral("/Downloads")) >= 0; }));
    const int row = rowOf(QStringLiteral("/Downloads"));
    EXPECT_EQ(model.data(model.index(row, 0), FolderModel::NameRole).toString(), QStringLiteral("Téléchargements"));
    EXPECT_EQ(model.info(row).value(QStringLiteral("name")).toString(), QStringLiteral("Téléchargements"));
    EXPECT_EQ(model.info(row).value(QStringLiteral("diskName")).toString(), QStringLiteral("Downloads")) << "the card tells it";
    EXPECT_FALSE(model.info(rowOf(QStringLiteral("/Photos"))).contains(QStringLiteral("diskName")));
    EXPECT_GT(row, rowOf(QStringLiteral("/Photos"))) << "sorted by the name shown";
    // A rename that keeps the shown name renames nothing.
    FilesApp app(QList<QUrl>{});
    app.rename(QUrl::fromLocalFile(home + QStringLiteral("/Downloads")), QStringLiteral("Téléchargements"), &model);
    QCoreApplication::processEvents(QEventLoop::AllEvents, 200);
    EXPECT_TRUE(QDir(home + QStringLiteral("/Downloads")).exists());
    EXPECT_FALSE(QDir(home + QStringLiteral("/Téléchargements")).exists());
}

// A launcher wears a launcher's icon and says it is one, whatever its Icon= and Comment= ask for (A5-22).
TEST(ShownItems, ALauncherLooksLikeOne)
{
    QTemporaryDir dir;
    write(dir.filePath(QStringLiteral("facture.pdf.desktop")),
          "[Desktop Entry]\nType=Application\nName=facture.pdf\nComment=PDF document\nIcon=application-pdf\nExec=true\n");
    write(dir.filePath(QStringLiteral("facture.pdf")), "%PDF-1.4\n");
    write(dir.filePath(QStringLiteral("notes.txt")), "a\n");
    FolderModel model;
    model.setUrl(QUrl::fromLocalFile(dir.path()));
    ASSERT_TRUE(waitFor([&] { return !model.loading() && model.count() == 3; }));
    const auto at = [&](const char *name, int role) {
        return model.data(model.index(model.rowForUrl(QUrl::fromLocalFile(dir.filePath(QString::fromLatin1(name)))), 0), role);
    };
    EXPECT_NE(at("facture.pdf.desktop", FolderModel::IconNameRole).toString(), at("facture.pdf", FolderModel::IconNameRole).toString());
    EXPECT_FALSE(at("facture.pdf.desktop", FolderModel::IconNameRole).toString().contains(QStringLiteral("pdf")));
    EXPECT_FALSE(at("facture.pdf.desktop", FolderModel::CanPreviewRole).toBool()) << "its thumbnail is the icon it asks for";
    EXPECT_EQ(at("facture.pdf.desktop", FolderModel::KindRole).toString(), QStringLiteral("App launcher"));
    EXPECT_EQ(at("notes.txt", FolderModel::KindRole).toString(), QStringLiteral("Text"));
}

// The dates of a listing left open are written again on a new day, grouped or not (A12-06).
TEST(ShownItems, ANewDayWritesTheDatesAgain)
{
    QTemporaryDir dir;
    write(dir.filePath(QStringLiteral("a.txt")), "a");
    FolderModel model;
    model.setUrl(QUrl::fromLocalFile(dir.path()));
    ASSERT_TRUE(waitFor([&] { return !model.loading() && model.count() == 1; }));
    QList<QList<int>> changed;
    QObject::connect(&model, &QAbstractItemModel::dataChanged, &model, [&changed](const QModelIndex &, const QModelIndex &, const QList<int> &roles) { changed.append(roles); });
    model.lookAtDay();
    EXPECT_TRUE(changed.isEmpty()) << "the same day";
    model.lookAtDay(QDate::currentDate().addDays(1));
    ASSERT_EQ(changed.size(), 1);
    EXPECT_TRUE(changed.first().contains(int(FolderModel::ModifiedTextRole)));
}

// A picture or a text copied in an app is pasted as a new file, under the desktop's names (A11-49); a name that is taken gets a number.
TEST(ShownItems, APictureOrATextIsPastedAsAFile)
{
    QTemporaryDir dir;
    FolderModel model;
    FilesApp app(QList<QUrl>{});
    const QUrl folder = QUrl::fromLocalFile(dir.path());
    model.setUrl(folder);
    ASSERT_TRUE(waitFor([&] { return !model.loading(); }));

    QGuiApplication::clipboard()->setText(QStringLiteral("Bonjour, été"));
    EXPECT_EQ(app.clipboardContent(), QStringLiteral("text"));
    EXPECT_FALSE(app.canPaste()) << "no item";
    app.paste(folder, &model);
    const QString text = dir.filePath(QStringLiteral("Pasted text.txt"));
    ASSERT_TRUE(waitFor([&] { return QFileInfo(text).size() > 0; }));
    QFile written(text);
    ASSERT_TRUE(written.open(QIODevice::ReadOnly));
    EXPECT_EQ(QString::fromUtf8(written.readAll()), QStringLiteral("Bonjour, été"));
    EXPECT_EQ(written.permissions() & (QFileDevice::ReadGroup | QFileDevice::ReadOther), QFileDevice::Permissions()) << "the person's alone";
    app.paste(folder, &model);
    ASSERT_TRUE(waitFor([&] { return QDir(dir.path()).entryList({QStringLiteral("Pasted text*")}, QDir::Files).size() == 2; })) << "never over the first one";

    QImage picture(4, 3, QImage::Format_RGB32);
    picture.fill(Qt::red);
    QGuiApplication::clipboard()->setImage(picture);
    EXPECT_EQ(app.clipboardContent(), QStringLiteral("image"));
    app.paste(folder, &model);
    const QString png = dir.filePath(QStringLiteral("Pasted picture.png"));
    ASSERT_TRUE(waitFor([&] { return QImage(png).size() == QSize(4, 3); }));

    auto *items = new QMimeData;
    items->setUrls({QUrl::fromLocalFile(text)});
    QGuiApplication::clipboard()->setMimeData(items);
    EXPECT_EQ(app.clipboardContent(), QString()) << "items are pasted as items";
    QGuiApplication::clipboard()->clear();
    EXPECT_EQ(app.clipboardContent(), QString());
}
