// Copies of pictures and PDFs, made beside the originals (apps/files/src/picturejob.h), and their Undo and Redo in Files. The child
// process is this binary (main, tst_kiodialogs.cpp). Real files in a scratch folder; part of files-kio-tests.
#include "filesapp.h"
#include "foldermodel.h"
#include "picturejob.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QImage>
#include <QImageReader>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QThread>
#include <QUrl>

#include <KIO/FileUndoManager>
#include <KService>
#include <KSycoca>

#include <algorithm>

#include <gtest/gtest.h>

#include <sys/stat.h>
#include <unistd.h>

using PictureCopy::Format;
using PictureCopy::Order;

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 20000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        QThread::msleep(5);
    }
    return done();
}

struct Told {
    explicit Told(FilesApp &app) { QObject::connect(&app, &FilesApp::operationFailed, &app, [this](const QString &m) { messages << m; }); }
    QStringList messages;
};

class PictureJobs : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(m_dir.isValid());
        for (const char *name : {"Kribi.png", "Limbe.png"}) {
            QImage image(400, 200, QImage::Format_RGB32);
            image.fill(Qt::red);
            ASSERT_TRUE(image.save(d(name)));
        }
    }
    void TearDown() override
    {
        PictureJob::setMakerForTests({}, {}, 0);
        PictureJob::forceNamedForTests(false);
    }
    QString d(const char *name) const { return m_dir.filePath(QString::fromUtf8(name)); }
    QUrl url(const char *name) const { return QUrl::fromLocalFile(d(name)); }
    // Everything there, hidden files too.
    QStringList names() const { return QDir(m_dir.path()).entryList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot, QDir::Name); }
    QByteArray bytes(const char *name) const
    {
        QFile file(d(name));
        return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
    }
    struct Outcome {
        int error = -1;
        QString text;
        QStringList made;
    };
    Outcome run(const QStringList &pictures, const Order &order, const QString &title = QStringLiteral("Pictures"))
    {
        Outcome out;
        auto *job = new PictureJob(pictures, order, title);
        job->setAutoDelete(false);
        QObject::connect(job, &KJob::result, job, [&out, job] {
            out.error = job->error();
            out.text = job->errorText();
            for (const PictureJob::Made &one : job->made())
                out.made.append(QFileInfo(one.path).fileName());
        });
        job->start();
        EXPECT_TRUE(waitFor([&out] { return out.error >= 0; }));
        delete job;
        return out;
    }
    QTemporaryDir m_dir;
};
} // namespace

TEST_F(PictureJobs, CopiesStandBesideTheOriginals)
{
    const QByteArray original = bytes("Kribi.png");
    QFile::copy(d("Kribi.png"), d("Kribi.jpg"));
    const Outcome out = run({d("Kribi.png"), d("Limbe.png")}, {Format::Jpeg, 100});
    EXPECT_EQ(out.error, 0) << out.text.toStdString();
    EXPECT_EQ(out.made, (QStringList{QStringLiteral("Kribi 2.jpg"), QStringLiteral("Limbe.jpg")})) << "nothing is replaced";
    EXPECT_EQ(names(), (QStringList{QStringLiteral("Kribi 2.jpg"), QStringLiteral("Kribi.jpg"), QStringLiteral("Kribi.png"), QStringLiteral("Limbe.jpg"), QStringLiteral("Limbe.png")}));
    EXPECT_EQ(QImageReader(d("Kribi 2.jpg")).size(), QSize(100, 50));
    EXPECT_EQ(bytes("Kribi.png"), original);
    EXPECT_EQ(bytes("Kribi.jpg"), original);
    // As a file any other application makes.
    struct stat st = {};
    ASSERT_EQ(::stat(QFile::encodeName(d("Limbe.jpg")).constData(), &st), 0);
    const mode_t mask = ::umask(0);
    ::umask(mask);
    EXPECT_EQ(st.st_mode & 07777, 0666 & ~mask);
}

// FAT, exFAT: a hidden name while the file is made, gone once it is, or when it can't be.
TEST_F(PictureJobs, ADiskWithoutUnnamedFiles)
{
    PictureJob::forceNamedForTests(true);
    QFile::copy(d("Kribi.png"), d("Kribi.webp"));
    EXPECT_EQ(run({d("Kribi.png")}, {Format::WebP, 0}).made, QStringList{QStringLiteral("Kribi 2.webp")});
    QFile broken(d("broken.png"));
    ASSERT_TRUE(broken.open(QIODevice::WriteOnly));
    broken.write("no picture");
    broken.close();
    const Outcome out = run({d("broken.png")}, {Format::Jpeg, 0});
    EXPECT_EQ(out.error, int(KJob::UserDefinedError));
    EXPECT_TRUE(out.made.isEmpty());
    EXPECT_EQ(names(), (QStringList{QStringLiteral("Kribi 2.webp"), QStringLiteral("Kribi.png"), QStringLiteral("Kribi.webp"), QStringLiteral("Limbe.png"), QStringLiteral("broken.png")}));
}

TEST_F(PictureJobs, OnePictureThatCantBeReadLeavesTheOthers)
{
    QFile broken(d("broken.png"));
    ASSERT_TRUE(broken.open(QIODevice::WriteOnly));
    broken.write("no picture");
    broken.close();
    const Outcome out = run({d("broken.png"), d("Kribi.png")}, {Format::Jpeg, 0});
    EXPECT_EQ(out.made, QStringList{QStringLiteral("Kribi.jpg")});
    EXPECT_EQ(out.text, QStringLiteral("No copy of “broken.png” was created: it can’t be read as a picture."));
    EXPECT_TRUE(run({d("broken.png"), d("gone.png"), d("Kribi.png")}, {Format::Jpeg, 0}).text.contains(QStringLiteral("broken.png")));

    // A PDF has every page, or is not made: the picture at fault is named.
    const Outcome pdf = run({d("Kribi.png"), d("broken.png"), d("Limbe.png")}, {Format::Pdf, 0});
    EXPECT_TRUE(pdf.made.isEmpty());
    EXPECT_EQ(pdf.text, QStringLiteral("The PDF wasn’t created. “broken.png”: it can’t be read as a picture."));
    EXPECT_FALSE(names().contains(QStringLiteral("Pictures.pdf")));
    EXPECT_EQ(run({d("Kribi.png"), d("Limbe.png")}, {Format::Pdf, 0}).made, QStringList{QStringLiteral("Pictures.pdf")});
    EXPECT_TRUE(bytes("Pictures.pdf").startsWith("%PDF-"));
}

TEST_F(PictureJobs, AFolderThatCantBeWrittenIsSaid)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "root writes everywhere";
    ASSERT_EQ(::chmod(QFile::encodeName(m_dir.path()).constData(), 0500), 0);
    const Outcome out = run({d("Kribi.png")}, {Format::Jpeg, 0});
    ::chmod(QFile::encodeName(m_dir.path()).constData(), 0700);
    EXPECT_EQ(out.text, QStringLiteral("No copy of “Kribi.png” was created: nothing can be written in its folder."));
}

// The child is bounded in time, and its loss is said (R-6.13.6).
TEST_F(PictureJobs, AChildThatHangsOrDies)
{
    PictureJob::setMakerForTests(QStringLiteral("/usr/bin/sleep"), {QStringLiteral("60")}, 300);
    QElapsedTimer clock;
    clock.start();
    EXPECT_EQ(run({d("Kribi.png")}, {Format::Jpeg, 0}).text, QStringLiteral("No copy of “Kribi.png” was created: it took too long to read."));
    EXPECT_LT(clock.elapsed(), 10000);
    PictureJob::setMakerForTests(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), QStringLiteral("kill -SEGV $$")}, 5000);
    EXPECT_EQ(run({d("Kribi.png")}, {Format::Jpeg, 0}).text, QStringLiteral("No copy of “Kribi.png” was created: it can’t be read as a picture."));
    EXPECT_EQ(names(), (QStringList{QStringLiteral("Kribi.png"), QStringLiteral("Limbe.png")}));
}

TEST_F(PictureJobs, AStopEndsAtOnce)
{
    PictureJob::setMakerForTests(QStringLiteral("/usr/bin/sleep"), {QStringLiteral("60")}, 60000);
    auto *job = new PictureJob({d("Kribi.png"), d("Limbe.png")}, {Format::Jpeg, 0}, {});
    int error = -1;
    QObject::connect(job, &KJob::result, job, [&error, job] { error = job->error(); });
    job->start();
    waitFor([] { return false; }, 300);
    EXPECT_EQ(error, -1);
    job->kill(KJob::EmitResult);
    ASSERT_TRUE(waitFor([&error] { return error >= 0; }, 5000));
    EXPECT_EQ(error, int(KJob::KilledJobError));
    EXPECT_EQ(names(), (QStringList{QStringLiteral("Kribi.png"), QStringLiteral("Limbe.png")}));
}

TEST_F(PictureJobs, UndoRemovesTheCopiesAndRedoMakesThemAgain)
{
    FilesApp app(QList<QUrl>{});
    Told told(app);
    const bool before = app.canUndo();
    EXPECT_EQ(app.copiablePictures({url("Kribi.png"), url("gone.png"), QUrl::fromLocalFile(m_dir.path()), QUrl(QStringLiteral("sftp://host/a.png"))}), QList<QUrl>{url("Kribi.png")});
    EXPECT_EQ(app.pictureCopyName(url("Kribi.png"), QStringLiteral("png")), QStringLiteral("Kribi 2.png"));

    app.copyPictures({url("Kribi.png"), url("Limbe.png")}, QStringLiteral("jpeg"), 100);
    ASSERT_TRUE(waitFor([&] { return app.undoText() == QLatin1String("Undo Convert or Resize"); }));
    const QStringList originals{QStringLiteral("Kribi.png"), QStringLiteral("Limbe.png")};
    const QStringList all{QStringLiteral("Kribi.jpg"), QStringLiteral("Kribi.png"), QStringLiteral("Limbe.jpg"), QStringLiteral("Limbe.png")};
    EXPECT_EQ(names(), all);

    app.undo();
    ASSERT_TRUE(waitFor([&] { return app.canRedo(); }));
    EXPECT_EQ(names(), originals);
    EXPECT_EQ(app.canUndo(), before) << "one step for both";
    app.redo();
    EXPECT_FALSE(app.canUndo() || app.canRedo()) << "waits for its pictures";
    ASSERT_TRUE(waitFor([&] { return app.canUndo() && app.undoText() == QLatin1String("Undo Convert or Resize"); }));
    EXPECT_EQ(names(), all);
    EXPECT_EQ(QImageReader(d("Limbe.jpg")).size(), QSize(100, 50));
    EXPECT_TRUE(told.messages.isEmpty()) << told.messages.join(QLatin1Char('|')).toStdString();

    // What was done to a copy since is not lost, nor the only picture left.
    QImage drawn(50, 50, QImage::Format_RGB32);
    drawn.fill(Qt::green);
    ASSERT_TRUE(drawn.save(d("Kribi.jpg")));
    ASSERT_TRUE(QFile::remove(d("Limbe.png")));
    app.undo();
    ASSERT_TRUE(waitFor([&] { return app.canRedo(); }));
    EXPECT_EQ(names(), (QStringList{QStringLiteral("Kribi.jpg"), QStringLiteral("Kribi.png"), QStringLiteral("Limbe.jpg")}));
    EXPECT_EQ(told.messages, (QStringList{QStringLiteral("“Kribi.jpg” stays: it has changed since it was created."), QStringLiteral("“Limbe.jpg” stays: its original is gone.")}));
}

TEST_F(PictureJobs, APdfIsNamedAfterItsPicture)
{
    FilesApp app(QList<QUrl>{});
    app.createPdf({url("Kribi.png")});
    ASSERT_TRUE(waitFor([&] { return app.undoText() == QLatin1String("Undo Create PDF"); }));
    app.createPdf({url("Kribi.png"), url("Limbe.png")});
    ASSERT_TRUE(waitFor([&] { return QFile::exists(d("Pictures.pdf")); }));
    EXPECT_TRUE(QFile::exists(d("Kribi.pdf")));
    waitFor([&] { return false; }, 200);
    // Nothing to copy: no command, no file.
    app.createPdf({url("Pictures.pdf")});
    waitFor([&] { return false; }, 200);
    EXPECT_EQ(names().size(), 4);
}

// Annotate a Copy opens a copy in the editor of Capture, never the picture itself; without that editor it is not offered.
TEST_F(PictureJobs, TheEditorOpensACopy)
{
    FilesApp app(QList<QUrl>{});
    const QString applications = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/applications");
    const QString entryPath = applications + QStringLiteral("/org.grassfield.Screenshot.desktop");
    const auto installed = [](bool wanted) {
        return waitFor([wanted] {
            KSycoca::self()->ensureCacheValid();
            return bool(KService::serviceByStorageId(QStringLiteral("org.grassfield.Screenshot.desktop"))) == wanted;
        });
    };
    if (!KService::serviceByStorageId(QStringLiteral("org.grassfield.Screenshot.desktop")))
        EXPECT_FALSE(app.canAnnotate({url("Kribi.png")}));
    ASSERT_TRUE(QDir().mkpath(applications));
    QFile entry(entryPath);
    ASSERT_TRUE(entry.open(QIODevice::WriteOnly));
    QTemporaryDir bin;
    const QString editor = bin.filePath(QStringLiteral("editor"));
    {
        QFile script(editor);
        ASSERT_TRUE(script.open(QIODevice::WriteOnly));
        script.write("#!/bin/sh\nprintf %s \"$1\" > \"$1.opened\"\n");
    }
    ASSERT_EQ(::chmod(QFile::encodeName(editor).constData(), 0755), 0);
    entry.write("[Desktop Entry]\nType=Application\nName=Editor\nExec=" + QFile::encodeName(editor) + " %f\n");
    entry.close();
    ASSERT_TRUE(installed(true));
    EXPECT_TRUE(app.canAnnotate({url("Kribi.png")}));
    EXPECT_FALSE(app.canAnnotate({url("Kribi.png"), url("Limbe.png")}));
    EXPECT_FALSE(app.canAnnotate({QUrl::fromLocalFile(m_dir.path())}));
    const QByteArray original = bytes("Kribi.png");
    app.annotateCopy(url("Kribi.png"));
    ASSERT_TRUE(waitFor([&] { return !bytes("Kribi 2.png.opened").isEmpty(); })) << names().join(QLatin1Char(' ')).toStdString();
    EXPECT_EQ(QFile::decodeName(bytes("Kribi 2.png.opened")), d("Kribi 2.png"));
    EXPECT_EQ(bytes("Kribi.png"), original);
    EXPECT_FALSE(names().contains(QStringLiteral("Kribi.png.opened")));
    EXPECT_EQ(app.undoText(), QStringLiteral("Undo Annotate a Copy"));
    QFile::remove(entryPath);
    EXPECT_TRUE(installed(false));
}

// The copies are selected together, also the ones the folder already lists when the last one is made.
TEST_F(PictureJobs, TheCopiesAreSelected)
{
    FolderModel model;
    model.setUrl(QUrl::fromLocalFile(m_dir.path()));
    ASSERT_TRUE(waitFor([&] { return model.rowForUrl(url("Limbe.png")) >= 0; }));
    model.select(model.rowForUrl(url("Limbe.png")), 0);
    ASSERT_TRUE(QFile::copy(d("Kribi.png"), d("Kribi 2.png")));
    ASSERT_TRUE(QFile::copy(d("Kribi.png"), d("Kribi 3.png")));
    ASSERT_TRUE(waitFor([&] { return model.rowForUrl(url("Kribi 2.png")) >= 0 && model.rowForUrl(url("Kribi 3.png")) >= 0; }));
    ASSERT_TRUE(QFile::copy(d("Kribi.png"), d("Kribi 4.png")));
    const QList<QUrl> made{url("Kribi 2.png"), url("Kribi 3.png"), url("Kribi 4.png")};
    model.expectAll(made);
    EXPECT_TRUE(waitFor([&] {
        QList<QUrl> selected = model.selectedUrls();
        std::sort(selected.begin(), selected.end());
        return selected == made;
    })) << model.selectedCount();
}
