// Undo in Files says what it takes back, gives back what a command replaced, and takes a command back in one step (docs/specs/files.md,
// "Undo"; audit 2, A5-01, A5-06, A5-07); Put Back, a taken name or a folder that is gone (A5-12). Real KIO jobs over files of a
// scratch folder and the Trash of a scratch home; part of files-kio-tests.
#include "archivelogic.h"
#include "filesapp.h"
#include "kioprompts.h"
#include "undobook.h"

#include <QBuffer>
#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QPointer>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QThread>

#include <KIO/FileUndoManager>
#include <KIO/ListJob>

#include <gtest/gtest.h>

#include <functional>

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

class UndoTest : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(m_dir.isValid());
        m_app = std::make_unique<FilesApp>(QList<QUrl>{});
        QObject::connect(m_app.get(), &FilesApp::operationFailed, m_app.get(), [this](const QString &m, const QString &) { m_said << m; });
        QObject::connect(m_app.get(), &FilesApp::undone, m_app.get(), [this](const QString &what, const QList<QUrl> &folders) {
            m_undone << what;
            m_folders = folders;
        });
        // The delegates of this binary have questions of their own (its main): they get this Files' book, as in Files.
        KioDialogs::prompts()->setUndoBook(m_app->undoBook());
        KioDialogs::prompts()->setResponder([this](const QVariantMap &request) {
            m_asked << request;
            return m_reply;
        });
    }
    void TearDown() override
    {
        KioDialogs::prompts()->setResponder({});
        KioDialogs::prompts()->setUndoBook(nullptr);
        m_app.reset();
    }
    QString d(const char *name) const { return m_dir.filePath(QString::fromUtf8(name)); }
    static QUrl url(const QString &path) { return QUrl::fromLocalFile(path); }
    static void write(const QString &path, const QByteArray &bytes)
    {
        QDir().mkpath(QFileInfo(path).absolutePath());
        QFile f(path);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(bytes);
    }
    static QByteArray read(const QString &path)
    {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray("<missing>");
    }
    void paste(const QList<QUrl> &urls, const QString &folder, bool cut = false)
    {
        m_app->copyToClipboard(urls, cut);
        m_app->paste(url(folder), nullptr);
    }
    bool idle() const { return m_app->activity().isEmpty(); }
    void undo()
    {
        const int before = int(m_undone.size() + m_said.size());
        ASSERT_TRUE(m_app->canUndo());
        m_app->undo();
        EXPECT_TRUE(waitFor([&] { return m_undone.size() + m_said.size() > before; }));
    }
    // The address in the Trash of what came from `path`.
    QUrl trashed(const QString &path)
    {
        QUrl found;
        KIO::ListJob *list = KIO::listDir(QUrl(QStringLiteral("trash:/")), KIO::HideProgressInfo);
        QObject::connect(list, &KIO::ListJob::entries, list, [&](KIO::Job *, const KIO::UDSEntryList &entries) {
            for (const KIO::UDSEntry &e : entries) {
                if (e.stringValue(KIO::UDSEntry::UDS_EXTRA) == path)
                    found = QUrl(QStringLiteral("trash:/") + e.stringValue(KIO::UDSEntry::UDS_NAME));
            }
        });
        list->exec();
        return found;
    }
    QTemporaryDir m_dir{QDir::homePath() + QStringLiteral("/undo-XXXXXX")}; // the file system of the scratch home, and of its Trash
    std::unique_ptr<FilesApp> m_app;
    QStringList m_said;
    QStringList m_undone;
    QList<QUrl> m_folders;
    QList<QVariantMap> m_asked;
    QVariantMap m_reply{{QStringLiteral("button"), QStringLiteral("replace")}};
};
} // namespace

TEST_F(UndoTest, AReplacedItemComesBack)
{
    write(d("R1/lettre.txt"), "nouvelle version");
    write(d("R2/lettre.txt"), "ancienne");
    paste({url(d("R1/lettre.txt"))}, d("R2"));
    ASSERT_TRUE(waitFor([&] { return read(d("R2/lettre.txt")) == "nouvelle version"; }));
    ASSERT_TRUE(waitFor([&] { return idle(); }));
    ASSERT_EQ(m_asked.size(), 1);
    EXPECT_TRUE(m_asked.first().value(QStringLiteral("kept")).toBool()) << "the sheet says that it goes to the Trash";
    EXPECT_FALSE(trashed(d("R2/lettre.txt")).isEmpty());
    EXPECT_EQ(m_app->undoText(), QStringLiteral("Undo Copy of “lettre.txt”"));

    undo();
    EXPECT_EQ(read(d("R2/lettre.txt")), "ancienne") << "neither the old one nor the new one was left";
    EXPECT_EQ(read(d("R1/lettre.txt")), "nouvelle version");
    EXPECT_TRUE(trashed(d("R2/lettre.txt")).isEmpty()) << "out of the Trash";
    ASSERT_EQ(m_undone, QStringList{QStringLiteral("Copy of “lettre.txt”")});
    EXPECT_EQ(m_folders, QList<QUrl>{url(d("R2"))});
    EXPECT_TRUE(m_said.isEmpty()) << qPrintable(m_said.join(QLatin1Char('|')));

    // Again: the old one goes to the Trash again, and one more Undo brings it back again.
    EXPECT_EQ(m_app->redoText(), QStringLiteral("Redo Copy of “lettre.txt”"));
    m_app->redo();
    ASSERT_TRUE(waitFor([&] { return read(d("R2/lettre.txt")) == "nouvelle version"; }));
    ASSERT_TRUE(waitFor([&] { return m_app->canUndo(); }));
    undo();
    EXPECT_EQ(read(d("R2/lettre.txt")), "ancienne");
}

TEST_F(UndoTest, ReplaceAllKeepsEachOfThem)
{
    for (const char *name : {"a", "b", "c"}) {
        write(d("R1/") + QLatin1String(name), QByteArray("new ") + name);
        write(d("R2/") + QLatin1String(name), QByteArray("old ") + name);
    }
    m_reply.insert(QStringLiteral("applyToAll"), true);
    paste({url(d("R1/a")), url(d("R1/b")), url(d("R1/c"))}, d("R2"), true);
    ASSERT_TRUE(waitFor([&] { return read(d("R2/a")) == "new a" && read(d("R2/b")) == "new b" && read(d("R2/c")) == "new c"; }));
    ASSERT_TRUE(waitFor([&] { return idle(); }));
    EXPECT_EQ(m_asked.size(), 1) << "asked once";
    EXPECT_EQ(m_app->undoText(), QStringLiteral("Undo Move of 3 Items"));
    undo();
    for (const char *name : {"a", "b", "c"}) {
        EXPECT_EQ(read(d("R2/") + QLatin1String(name)), QByteArray("old ") + name);
        EXPECT_EQ(read(d("R1/") + QLatin1String(name)), QByteArray("new ") + name);
    }
}

TEST_F(UndoTest, WhatNothingKeptIsSaidBeforeUndoTakesTheRest)
{
    // As on a server, which has no Trash.
    write(d("R1/lettre.txt"), "nouvelle");
    auto *book = m_app->undoBook();
    paste({url(d("R1/lettre.txt"))}, m_dir.path());
    ASSERT_TRUE(waitFor([&] { return read(d("lettre.txt")) == "nouvelle"; }));
    ASSERT_TRUE(waitFor([&] { return idle(); }));
    const quint64 serial = KIO::FileUndoManager::self()->currentCommandSerialNumber();
    EXPECT_TRUE(book->lostBy(serial).isEmpty());
    EXPECT_FALSE(UndoBook::canKeep(QUrl(QStringLiteral("smb://nas/photos/lettre.txt")), 3));
    EXPECT_FALSE(UndoBook::canKeep(url(d("lettre.txt")), std::numeric_limits<qint64>::max())) << "no room for both";
    EXPECT_TRUE(UndoBook::canKeep(url(d("lettre.txt")), 3));
}

TEST_F(UndoTest, DuplicateOfSeveralItemsIsOneCommand)
{
    for (const char *name : {"un.txt", "deux.txt", "photos.tar.gz"})
        write(d("D/") + QLatin1String(name), name);
    m_app->duplicate({url(d("D/un.txt")), url(d("D/deux.txt")), url(d("D/photos.tar.gz"))}, nullptr);
    const auto count = [&] { return QDir(d("D")).entryList(QDir::Files).size(); };
    ASSERT_TRUE(waitFor([&] { return count() == 6 && idle(); }));
    EXPECT_TRUE(QFileInfo::exists(d("D/photos copy.tar.gz"))) << "an archive for Files, as its original";
    EXPECT_EQ(m_app->undoText(), QStringLiteral("Undo Duplicate of 3 Items"));
    undo();
    EXPECT_EQ(count(), 3) << "one Undo, not three";
    EXPECT_TRUE(QFileInfo::exists(d("D/un.txt")));
    ASSERT_TRUE(m_app->canRedo());
    m_app->redo();
    EXPECT_TRUE(waitFor([&] { return count() == 6; }));
}

TEST_F(UndoTest, AnArchiveAndATurnedPictureAreCommands)
{
    if (QStandardPaths::findExecutable(QStringLiteral("bsdtar")).isEmpty())
        GTEST_SKIP() << "bsdtar isn't here";
    // An older command elsewhere, which Ctrl+Z took back in their place.
    write(d("A/LISEZMOI.md"), "x");
    QDir().mkpath(d("CLE"));
    paste({url(d("A/LISEZMOI.md"))}, d("CLE"));
    ASSERT_TRUE(waitFor([&] { return QFileInfo::exists(d("CLE/LISEZMOI.md")) && idle(); }));

    m_app->compress({url(d("A/LISEZMOI.md"))}, nullptr);
    ASSERT_TRUE(waitFor([&] { return QFileInfo::exists(d("A/LISEZMOI.md.zip")) && idle(); }));
    EXPECT_EQ(m_app->undoText(), QStringLiteral("Undo Archive “LISEZMOI.md.zip”"));
    undo();
    EXPECT_FALSE(QFileInfo::exists(d("A/LISEZMOI.md.zip")));
    EXPECT_TRUE(QFileInfo::exists(d("CLE/LISEZMOI.md"))) << "the older command stays";

    QImage picture(40, 20, QImage::Format_RGB32);
    picture.fill(Qt::red);
    ASSERT_TRUE(picture.save(d("A/photo.png")));
    m_app->rotateImages({url(d("A/photo.png"))}, true);
    ASSERT_TRUE(waitFor([&] { return QImage(d("A/photo.png")).height() == 40; }));
    ASSERT_TRUE(waitFor([&] { return m_app->undoText() == QStringLiteral("Undo Rotation of “photo.png”"); }));
    undo();
    EXPECT_EQ(QImage(d("A/photo.png")).height(), 20);
    EXPECT_TRUE(QFileInfo::exists(d("CLE/LISEZMOI.md")));
    EXPECT_EQ(m_app->undoText(), QStringLiteral("Undo Copy of “LISEZMOI.md”"));
}

TEST_F(UndoTest, PutBackMakesTheFolderAgainAndAsksForATakenName)
{
    write(d("M/Économies.txt"), "les vieilles");
    write(d("Ancien/note.txt"), "note");
    m_app->trash({url(d("M/Économies.txt")), url(d("Ancien/note.txt"))});
    ASSERT_TRUE(waitFor([&] { return !QFileInfo::exists(d("M/Économies.txt")) && !QFileInfo::exists(d("Ancien/note.txt")) && idle(); }));

    // The name is taken: the question of every copy, and Keep Both loses nothing.
    write(d("M/Économies.txt"), "les nouvelles");
    m_reply = {{QStringLiteral("button"), QStringLiteral("keepBoth")}};
    m_app->restore({trashed(d("M/Économies.txt"))});
    ASSERT_TRUE(waitFor([&] { return QDir(d("M")).entryList(QDir::Files).size() == 2 && idle(); })) << qPrintable(m_said.join(QLatin1Char('|')));
    EXPECT_EQ(read(d("M/Économies.txt")), "les nouvelles");
    EXPECT_TRUE(trashed(d("M/Économies.txt")).isEmpty());

    // The folder was renamed: it is made again, once agreed to (Files' own question, in Files' own prompts).
    ASSERT_TRUE(QDir().rename(d("Ancien"), d("Nouveau")));
    auto *prompts = qobject_cast<KioPrompts *>(m_app->prompts());
    prompts->setResponder([this](const QVariantMap &request) {
        m_asked << request;
        return QVariantMap{{QStringLiteral("button"), QStringLiteral("make")}};
    });
    m_app->restore({trashed(d("Ancien/note.txt"))});
    ASSERT_TRUE(waitFor([&] { return QFileInfo::exists(d("Ancien/note.txt")); })) << qPrintable(m_said.join(QLatin1Char('|')));
    EXPECT_EQ(m_asked.last().value(QStringLiteral("kind")).toString(), QStringLiteral("folderGone"));
    EXPECT_EQ(m_asked.last().value(QStringLiteral("folder")).toString(), QStringLiteral("Ancien"));
    EXPECT_TRUE(m_said.isEmpty()) << qPrintable(m_said.join(QLatin1Char('|')));
}

TEST_F(UndoTest, ADocumentOfTheTrashIsPutBackBeforeItIsOpened)
{
    write(d("M/lettre.txt"), "x");
    m_app->trash({url(d("M/lettre.txt"))});
    ASSERT_TRUE(waitFor([&] { return !QFileInfo::exists(d("M/lettre.txt")) && idle(); }));
    qputenv("GRASSFIELD_FILES_NO_LAUNCH", "1");
    auto *prompts = qobject_cast<KioPrompts *>(m_app->prompts());
    QString button = QStringLiteral("cancel");
    prompts->setResponder([&](const QVariantMap &request) {
        m_asked << request;
        return QVariantMap{{QStringLiteral("button"), button}};
    });
    const QUrl there = trashed(d("M/lettre.txt"));
    m_app->open({there});
    ASSERT_TRUE(waitFor([&] { return m_asked.size() == 1; }));
    EXPECT_EQ(m_asked.first().value(QStringLiteral("kind")).toString(), QStringLiteral("inTrash"));
    EXPECT_EQ(m_asked.first().value(QStringLiteral("name")).toString(), QStringLiteral("lettre.txt"));
    waitFor([] { return false; }, 300);
    EXPECT_FALSE(QFileInfo::exists(d("M/lettre.txt")));
    EXPECT_TRUE(m_said.isEmpty()) << "nothing was opened";
    button = QStringLiteral("open");
    m_app->open({there});
    EXPECT_TRUE(waitFor([&] { return QFileInfo::exists(d("M/lettre.txt")) && !m_said.isEmpty(); }));
    qunsetenv("GRASSFIELD_FILES_NO_LAUNCH");
}
