// The system's update before an install (apps/store/src/systemupdate.h, ADR-0080 s3): the runner's state read, the process it
// names followed, and every way a run ends told. The whole path, with a plan and an install, is in tst_storebackend.cpp.
#include "storetest.h"
#include "systemupdate.h"

#include <QEventLoop>
#include <QTemporaryDir>
#include <QTimer>

#include <gtest/gtest.h>

using namespace grassfield::store;

TEST(SystemUpdate, State)
{
    const QByteArray op(32, 'a');
    const UpdateRun run = parseUpdateRun("{\"version\":1,\"op\":\"" + op + "\",\"pid\":12,\"startTime\":\"345\",\"phase\":\"done\",\"result\":\"up-to-date\"}");
    EXPECT_EQ(run.op, QString::fromLatin1(op));
    EXPECT_EQ(run.phase, QStringLiteral("done"));
    EXPECT_EQ(run.result, QStringLiteral("up-to-date"));
    EXPECT_EQ(run.pid, 12);
    // Another version, an operation id or a phase that is none: nothing is read. A result that is no token: "".
    EXPECT_TRUE(parseUpdateRun("{\"version\":2,\"op\":\"" + op + "\",\"phase\":\"done\"}").op.isEmpty());
    EXPECT_TRUE(parseUpdateRun("{\"version\":1,\"op\":\"../x\",\"phase\":\"done\"}").op.isEmpty());
    EXPECT_TRUE(parseUpdateRun("{\"version\":1,\"op\":\"" + op + "\",\"phase\":\"Done\"}").op.isEmpty());
    EXPECT_TRUE(parseUpdateRun("{\"version\":1,\"op\":\"" + op + "\",\"phase\":\"done\",\"result\":\"<b>x</b>\"}").result.isEmpty());
    EXPECT_TRUE(parseUpdateRun("").op.isEmpty());
}

TEST(SystemUpdate, Ends)
{
    storetest::ensureApp();
    QTemporaryDir dir;
    const auto ended = [&dir](const QStringList &runner, int startMs) {
        SystemUpdate update({runner, dir.filePath(QStringLiteral("run.json")), startMs, 20});
        QString result = QStringLiteral("(none)");
        QEventLoop loop;
        QObject::connect(&update, &SystemUpdate::finished, &loop, [&](const QString &r) { result = r; loop.quit(); });
        QTimer::singleShot(10000, &loop, &QEventLoop::quit);
        if (!update.start())
            return QStringLiteral("(not started)");
        EXPECT_FALSE(update.start()) << "one at a time";
        EXPECT_EQ(update.phase(), QStringLiteral("starting"));
        loop.exec();
        EXPECT_FALSE(update.running());
        EXPECT_EQ(update.phase(), QString());
        return result;
    };
    EXPECT_EQ(ended({}, 100), QStringLiteral("(not started)"));
    EXPECT_EQ(ended({dir.filePath(QStringLiteral("missing"))}, 100), QStringLiteral("(not started)"));
    // It never writes a state; the state there is an older run's.
    storetest::writeFile(dir.filePath(QStringLiteral("run.json")), "{\"version\":1,\"op\":\"" + QByteArray(32, 'b') + "\",\"phase\":\"done\",\"result\":\"done\"}");
    EXPECT_EQ(ended({storetest::script(dir.filePath(QStringLiteral("mute")), "exit 0")}, 200), QStringLiteral("failed"));
    // It says `busy`; it dies while it installs (its process is gone, whatever has its number now).
    const auto says = [&dir](const char *name, const QByteArray &state) {
        return QStringList{storetest::script(dir.filePath(QLatin1String(name)), "printf '%s' '" + state + "' >'" + dir.path().toUtf8() + "/run.json'")};
    };
    EXPECT_EQ(ended(says("busy", "{\"version\":1,\"op\":\"" + QByteArray(32, 'c') + "\",\"phase\":\"done\",\"result\":\"busy\"}"), 5000), QStringLiteral("busy"));
    EXPECT_EQ(ended(says("dies", "{\"version\":1,\"op\":\"" + QByteArray(32, 'd') + "\",\"pid\":1,\"startTime\":\"1\",\"phase\":\"installing\",\"result\":\"\"}"), 5000),
              QStringLiteral("failed"));
}
