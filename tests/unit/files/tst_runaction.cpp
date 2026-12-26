// The person's own actions run from Files (ADR-0088, docs/specs/files.md "Actions of your own"; apps/files/src/actionjob.h): asked the first time and
// after a change, refused when others can change them, given the items as they are named, stopped with what they started, heard when they fail. Real
// scripts in the scratch data folder; part of files-kio-tests (main, tst_kiodialogs.cpp).
#include "actionjob.h"
#include "filesapp.h"
#include "kioprompts.h"
#include "useractions.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QThread>

#include <gtest/gtest.h>

#include <csignal>

#include <sys/stat.h>

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 10000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        QThread::msleep(5);
    }
    return done();
}

class RunAction : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(m_dir.isValid());
        m_session = qgetenv("GRASSFIELD_SESSION");
        qunsetenv("GRASSFIELD_SESSION"); // no uwsm-app scope from a scratch runtime folder
        m_folder = UserActions::userFolder();
        ASSERT_TRUE(QDir(m_folder).removeRecursively());
        for (const char *name : {"a b.txt", "-rf.txt", "$(touch planted).txt"}) {
            QFile f(d(QString::fromLatin1(name)));
            ASSERT_TRUE(f.open(QIODevice::WriteOnly));
            m_items << QUrl::fromLocalFile(f.fileName());
        }
    }
    void TearDown() override
    {
        QDir(m_folder).removeRecursively();
        if (!m_session.isNull())
            qputenv("GRASSFIELD_SESSION", m_session);
    }
    void script(const QByteArray &body, unsigned mode = 0700)
    {
        ASSERT_TRUE(QDir().mkpath(m_folder));
        ASSERT_EQ(::chmod(QFile::encodeName(m_folder).constData(), 0700), 0);
        QFile f(m_folder + QStringLiteral("/act.sh"));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("#!/bin/sh\n# grassfield-name: Act\n" + body);
        f.close();
        ASSERT_EQ(::chmod(QFile::encodeName(f.fileName()).constData(), mode), 0);
    }
    // An application that knows the script, its questions answered with `answer`.
    std::unique_ptr<FilesApp> start()
    {
        auto app = std::make_unique<FilesApp>(QList<QUrl>{});
        qobject_cast<KioPrompts *>(app->prompts())->setResponder([this](const QVariantMap &request) {
            asked << request;
            if (before)
                before();
            return QVariantMap{{QStringLiteral("button"), answer}};
        });
        QObject::connect(app.get(), &FilesApp::operationFailed, app.get(), [this](const QString &m) { told << m; });
        EXPECT_TRUE(waitFor([&] { return app->hasUserActions(); }));
        return app;
    }
    static QStringList linesOf(const QString &path)
    {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).split(QLatin1Char('\n'), Qt::SkipEmptyParts) : QStringList();
    }
    QString d(const QString &name) const { return m_dir.filePath(name); }

    QTemporaryDir m_dir{QDir(qEnvironmentVariableIsEmpty("GRASSFIELD_TEST_TMP") ? QDir::tempPath() : qEnvironmentVariable("GRASSFIELD_TEST_TMP")).filePath(QStringLiteral("runaction-XXXXXX"))};
    QByteArray m_session;
    QString m_folder;
    QList<QUrl> m_items;
    QList<QVariantMap> asked;
    QStringList told;
    QString answer = QStringLiteral("open");
    std::function<void()> before;
};
} // namespace

TEST_F(RunAction, AsksOnceThenGivesTheItemsAsTheyAre)
{
    script("{ pwd; echo \"$GRASSFIELD_FOLDER\"; for a in \"$@\"; do printf '%s\\n' \"$a\"; done; cat; } > \"" + QFile::encodeName(d(QStringLiteral("out"))) + "\"\n", 0600);
    auto app = start();
    ASSERT_EQ(app->userActions(m_items, nullptr).size(), 1);
    EXPECT_EQ(app->userActions(m_items, nullptr).constFirst().toMap().value(QStringLiteral("name")).toString(), QStringLiteral("Act"));
    EXPECT_TRUE(app->userActions({QUrl(QStringLiteral("sftp://host/a.txt"))}, nullptr).isEmpty()) << "nothing to give it";
    const QUrl shown = QUrl::fromLocalFile(m_dir.path());
    app->runUserAction(QStringLiteral("act.sh"), m_items, shown);
    ASSERT_TRUE(waitFor([&] { return asked.size() == 1; }));
    EXPECT_EQ(asked.constFirst().value(QStringLiteral("what")).toString(), QStringLiteral("action"));
    EXPECT_EQ(asked.constFirst().value(QStringLiteral("file")).toString(), QStringLiteral("act.sh"));
    ASSERT_TRUE(waitFor([&] { return linesOf(d(QStringLiteral("out"))).size() == 5 && app->jobs().isEmpty(); }));
    QStringList expected{QDir::homePath(), m_dir.path()};
    for (const QUrl &url : std::as_const(m_items))
        expected << url.toLocalFile();
    EXPECT_EQ(linesOf(d(QStringLiteral("out"))), expected) << "no shell, no option, nothing on its input";
    EXPECT_FALSE(QFile::exists(QDir::homePath() + QStringLiteral("/planted")));
    // Known now: no question.
    QFile::remove(d(QStringLiteral("out")));
    app->runUserAction(QStringLiteral("act.sh"), m_items, shown);
    ASSERT_TRUE(waitFor([&] { return linesOf(d(QStringLiteral("out"))).size() == 5; }));
    EXPECT_EQ(asked.size(), 1);
    ASSERT_TRUE(waitFor([&] { return app->jobs().isEmpty(); }));
    // Another one under the same name: asked again.
    script("echo changed > \"" + QFile::encodeName(d(QStringLiteral("changed"))) + "\"\n");
    answer = QStringLiteral("cancel");
    app->runUserAction(QStringLiteral("act.sh"), m_items, shown);
    EXPECT_TRUE(waitFor([&] { return asked.size() == 2; }));
    waitFor([] { return false; }, 200);
    EXPECT_TRUE(app->jobs().isEmpty());
    EXPECT_FALSE(QFile::exists(d(QStringLiteral("changed"))));
    EXPECT_TRUE(told.isEmpty()) << told.join(QLatin1Char('\n')).toStdString();
}

TEST_F(RunAction, WhatChangesDuringTheQuestionDoesNotRun)
{
    script("touch \"" + QFile::encodeName(d(QStringLiteral("ran"))) + "\"\n");
    auto app = start();
    before = [this] {
        if (asked.size() == 1)
            script("touch \"" + QFile::encodeName(d(QStringLiteral("ran"))) + "\"; true\n");
    };
    app->runUserAction(QStringLiteral("act.sh"), m_items, {});
    waitFor([] { return false; }, 300);
    EXPECT_FALSE(QFile::exists(d(QStringLiteral("ran"))));
    EXPECT_EQ(asked.size(), 2) << "it is said";
}

TEST_F(RunAction, OneThatOthersCanChangeIsRefusedAloud)
{
    script("touch \"" + QFile::encodeName(d(QStringLiteral("ran"))) + "\"\n", 0777);
    auto app = start();
    app->runUserAction(QStringLiteral("act.sh"), m_items, {});
    ASSERT_TRUE(waitFor([&] { return asked.size() == 1; }));
    EXPECT_NE(asked.constFirst().value(QStringLiteral("kind")).toString(), QStringLiteral("openProgram")) << "a reason, not a question";
    waitFor([] { return false; }, 200);
    EXPECT_FALSE(QFile::exists(d(QStringLiteral("ran"))));
}

TEST_F(RunAction, AFailureSaysTheLastWords)
{
    script("echo one; printf '10%%\\r90%%\\n'; printf '\\033[31mno such server\\033[0m\\n' >&2; exit 3\n");
    auto app = start();
    app->runUserAction(QStringLiteral("act.sh"), m_items, {});
    ASSERT_TRUE(waitFor([&] { return asked.size() == 2; }));
    const QString text = asked.constLast().value(QStringLiteral("text")).toString();
    EXPECT_TRUE(text.endsWith(QStringLiteral("\none\n90%\nno such server"))) << text.toStdString();
    EXPECT_TRUE(told.isEmpty()) << "once is enough";
    EXPECT_TRUE(waitFor([&] { return app->jobs().isEmpty(); }));
}

TEST_F(RunAction, StopEndsWhatItStartedToo)
{
    const QString pids = d(QStringLiteral("pids"));
    script("sleep 60 & echo $! > \"" + QFile::encodeName(pids) + "\"; echo $$ >> \"" + QFile::encodeName(pids) + "\"; wait\n");
    auto app = start();
    app->runUserAction(QStringLiteral("act.sh"), m_items, {});
    ASSERT_TRUE(waitFor([&] { return linesOf(pids).size() == 2; }));
    ASSERT_TRUE(waitFor([&] { return app->jobs().size() == 1; })) << "seen while it runs";
    EXPECT_EQ(app->jobs().constFirst().toMap().value(QStringLiteral("detail")).toString(), QStringLiteral("With 3 items"));
    app->cancelJob(app->jobs().constFirst().toMap().value(QStringLiteral("id")).toInt());
    EXPECT_TRUE(waitFor([&] { return app->jobs().isEmpty(); }));
    for (const QString &pid : linesOf(pids))
        EXPECT_TRUE(waitFor([&] { return ::kill(pid.toInt(), 0) != 0; })) << pid.toStdString();
    EXPECT_EQ(asked.size(), 1) << "stopped on purpose: nothing to say";
}

TEST_F(RunAction, TheFolderIsMadeForThePersonAlone)
{
    FilesApp app(QList<QUrl>{});
    const mode_t mask = ::umask(0);
    const QUrl folder = app.openActionsFolder();
    ::umask(mask);
    EXPECT_EQ(folder.toLocalFile(), m_folder);
    struct stat st{};
    ASSERT_EQ(::stat(QFile::encodeName(m_folder).constData(), &st), 0);
    EXPECT_EQ(st.st_mode & 07777, 0700u);
    const QStringList files = QDir(m_folder).entryList(QDir::Files);
    ASSERT_EQ(files.size(), 1);
    QFile text(m_folder + QLatin1Char('/') + files.constFirst());
    ASSERT_TRUE(text.open(QIODevice::ReadOnly));
    const QByteArray words = text.readAll();
    EXPECT_TRUE(words.contains("grassfield-types: image/*"));
    // The example is an action as it stands.
    const QByteArray example = words.mid(words.indexOf("#!/bin/sh"));
    EXPECT_EQ(UserActions::declared(QStringLiteral("checksum.sh"), example, QStringLiteral("en_US")).types.size(), 2);
    waitFor([] { return false; }, 200);
    EXPECT_FALSE(app.hasUserActions()) << "the text is not one";
}
