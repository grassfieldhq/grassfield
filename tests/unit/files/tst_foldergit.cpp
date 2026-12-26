// The signs Git gives the rows of a folder (docs/specs/files.md, "Git"; plan of the Files audit, E3.7): over the real FolderModel and KIO,
// in a scratch project, with a program that answers in Git's place (tst_gitwatch.cpp has Git itself).
// Part of files-kio-tests.
#include "foldermodel.h"
#include "gitwatch.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QThread>

#include <gtest/gtest.h>

#include <functional>
#include <memory>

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

class FolderGit : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(dir.isValid());
        for (const char *path : {"project/.git/HEAD", "project/src/main.c", "project/src/util.c", "project/notes.txt", "project/kept.txt", "outside/notes.txt"})
            put(QString::fromLatin1(path));
        says({"1 .M N... 1 2 3 4 5 src/main.c", "? notes.txt"});
        GitWatch::answerForTests([this](const GitLogic::Repository &, int) {
            ++asked;
            return QStringList{QStringLiteral("/usr/bin/cat"), dir.filePath(QStringLiteral("answer"))};
        });
        model = std::make_unique<FolderModel>();
        model->setExpandable(true);
    }
    void TearDown() override
    {
        model.reset();
        GitWatch::answerForTests({});
    }

    void put(const QString &path, const QByteArray &text = "x")
    {
        const QString whole = dir.filePath(path);
        QDir().mkpath(QFileInfo(whole).path());
        QFile f(whole);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(text);
    }
    void says(const QList<QByteArray> &lines)
    {
        QByteArray text = QByteArray("# branch.head main") + '\0';
        for (const QByteArray &line : lines)
            text += line + '\0';
        put(QStringLiteral("answer"), text);
    }
    void show(const QString &path) { model->setUrl(QUrl::fromLocalFile(dir.filePath(path))); }

    // "name: what Git says", for each row it says something of.
    QStringList signs() const
    {
        QStringList out;
        for (int r = 0; r < model->count(); ++r) {
            const QString text = model->data(model->index(r, 0), FolderModel::GitTextRole).toString();
            if (text.isEmpty() != model->data(model->index(r, 0), FolderModel::GitSignRole).toString().isEmpty())
                return {QStringLiteral("a sign without a name, or a name without a sign")};
            if (!text.isEmpty())
                out << model->nameAt(r) + QStringLiteral(": ") + text;
        }
        return out;
    }
    bool shows(const QStringList &wanted) const
    {
        return waitFor([&] { return !model->loading() && signs() == wanted; });
    }

    QTemporaryDir dir;
    int asked = 0;
    std::unique_ptr<FolderModel> model;
};
} // namespace

TEST_F(FolderGit, TheRowsOfAProjectHaveTheirSigns)
{
    model->setReadsGit(true);
    show(QStringLiteral("project"));
    ASSERT_TRUE(shows({"src: Changes Inside", "notes.txt: New"})) << signs().join(QStringLiteral(" | ")).toStdString();
    EXPECT_EQ(model->gitSummary(), QStringLiteral("Branch main, 2 changes"));
    EXPECT_EQ(model->info(-1).value(QStringLiteral("git")).toString(), QStringLiteral("Branch main, 2 changes"));
    EXPECT_EQ(model->info(model->rowForUrl(QUrl::fromLocalFile(dir.filePath(QStringLiteral("project/notes.txt"))))).value(QStringLiteral("git")).toString(), QStringLiteral("New"));
    EXPECT_EQ(model->info(model->rowForUrl(QUrl::fromLocalFile(dir.filePath(QStringLiteral("project/kept.txt"))))).value(QStringLiteral("git")).toString(), QString());
    // What an expanded folder holds, too.
    model->setExpanded(0, true);
    EXPECT_TRUE(shows({"src: Changes Inside", "main.c: Modified", "notes.txt: New"})) << signs().join(QStringLiteral(" | ")).toStdString();
    // A folder further in is of the same project; one beside it is of none.
    show(QStringLiteral("project/src"));
    EXPECT_TRUE(shows({"main.c: Modified"})) << signs().join(QStringLiteral(" | ")).toStdString();
    show(QStringLiteral("outside"));
    EXPECT_TRUE(waitFor([&] { return model->count() == 1 && model->gitSummary().isEmpty(); }));
    EXPECT_EQ(signs(), QStringList());
}

TEST_F(FolderGit, TheSignsFollowTheFolderAndGit)
{
    model->setReadsGit(true);
    show(QStringLiteral("project"));
    ASSERT_TRUE(shows({"src: Changes Inside", "notes.txt: New"}));
    // A file written in the folder: the listing says it, and Git is asked again.
    says({"1 .M N... 1 2 3 4 5 src/main.c", "? notes.txt", "? fresh.txt"});
    put(QStringLiteral("project/fresh.txt"));
    EXPECT_TRUE(shows({"src: Changes Inside", "fresh.txt: New", "notes.txt: New"})) << signs().join(QStringLiteral(" | ")).toStdString();
    // A commit made in a terminal changes no file of the folder: Git's own folder says it.
    says({});
    put(QStringLiteral("project/.git/index"));
    EXPECT_TRUE(shows({})) << signs().join(QStringLiteral(" | ")).toStdString();
    EXPECT_EQ(model->gitSummary(), QStringLiteral("Branch main, no change"));
}

TEST_F(FolderGit, AProjectThatIsNoMoreLeavesNoSign)
{
    model->setReadsGit(true);
    show(QStringLiteral("project"));
    ASSERT_TRUE(shows({"src: Changes Inside", "notes.txt: New"}));
    put(QStringLiteral("answer"), "fatal: not a git repository");
    ASSERT_TRUE(QDir(dir.filePath(QStringLiteral("project/.git"))).removeRecursively());
    EXPECT_TRUE(waitFor([&] { return signs().isEmpty() && model->gitSummary().isEmpty(); })) << model->gitSummary().toStdString();
}

TEST_F(FolderGit, NothingIsAskedUnlessItIsWanted)
{
    show(QStringLiteral("project"));
    ASSERT_TRUE(waitFor([&] { return model->count() == 3; }));
    waitFor([] { return false; }, 300);
    EXPECT_EQ(asked, 0) << "an Open or Save panel";
    model->setReadsGit(true);
    EXPECT_TRUE(shows({"src: Changes Inside", "notes.txt: New"}));
    model->setReadsGit(false);
    EXPECT_TRUE(shows({}));
    EXPECT_EQ(model->gitSummary(), QString());
}

TEST_F(FolderGit, AProjectThatCantBeReadIsSaid)
{
    put(QStringLiteral("answer"), "fatal: nothing to read");
    model->setReadsGit(true);
    show(QStringLiteral("project"));
    EXPECT_TRUE(waitFor([&] { return model->gitSummary() == QStringLiteral("Git doesn’t answer for this project."); })) << model->gitSummary().toStdString();
    EXPECT_EQ(signs(), QStringList());
}
