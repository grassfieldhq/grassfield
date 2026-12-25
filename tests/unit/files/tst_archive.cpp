// Compress and Expand (ADR-0029): the Finder's names, bsdtar's command lines, and real round trips with bsdtar on files
// under GRASSFIELD_TEST_TMP (a directory inside .dev/; skipped without it or without bsdtar), with a hostile archive that
// must write nothing outside its folder.
#include "archivejob.h"
#include "archivelogic.h"
#include "workers.h"

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QThread>
#include <QDir>
#include <QEventLoop>
#include <QEventLoopLocker>
#include <QFile>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTimer>

#include <atomic>
#include <memory>

#include <gtest/gtest.h>

using namespace ArchiveLogic;

// ArchiveJob's test hook (a friend): what runs on the removal worker before it removes a staging item.
class ArchiveRemovalTestAccess
{
public:
    static void beforeRemoval(std::function<void()> f) { ArchiveJob::s_beforeRemoval = std::move(f); }
};

namespace
{
void ensureApp()
{
    static int argc = 1;
    static char name[] = "tst_archive";
    static char *argv[] = {name, nullptr};
    if (!QCoreApplication::instance())
        new QCoreApplication(argc, argv);
}

std::unique_ptr<QTemporaryDir> sandbox(QString *why)
{
    const QString base = qEnvironmentVariable("GRASSFIELD_TEST_TMP");
    if (base.isEmpty() || !QDir::cleanPath(base).contains(QLatin1String("/.dev/"))) {
        *why = QStringLiteral("GRASSFIELD_TEST_TMP (a directory under .dev/) is not set");
        return nullptr;
    }
    QDir().mkpath(base);
    // ArchiveJob records its staging names in the state folder (ArchiveJob::stagingRegistry): the test's own, never the
    // session's (a job that can't record its name doesn't start).
    qputenv("GRASSFIELD_STATE_HOME", QFile::encodeName(base + QStringLiteral("/archive-state")));
    auto dir = std::make_unique<QTemporaryDir>(base + QStringLiteral("/archive-XXXXXX"));
    if (!dir->isValid()) {
        *why = QStringLiteral("cannot create a directory in ") + base;
        return nullptr;
    }
    return dir;
}

void write(const QString &path, const QByteArray &bytes)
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

struct Result {
    bool ok = false;
    QString error;
    QString path;
};

Result runJob(ArchiveJob *job)
{
    Result r;
    bool done = false;
    QEventLoop loop;
    QObject::connect(job, &ArchiveJob::finished, &loop, [&](bool ok, const QString &error, const QString &path) {
        r = {ok, error, path};
        done = true;
        loop.quit();
    });
    QTimer::singleShot(20000, &loop, &QEventLoop::quit);
    job->start();
    // A job refused at once (no bsdtar) has finished before the loop runs.
    if (!done)
        loop.exec();
    delete job;
    return r;
}

// The staging items still there once a failed job's removal (on a worker, after the child has ended) had its time.
QStringList hiddenLeftovers(const QString &folder)
{
    QElapsedTimer clock;
    clock.start();
    while (!QDir(folder).entryList({QStringLiteral(".grassfield-*")}, QDir::AllEntries | QDir::Hidden | QDir::System).isEmpty() && clock.elapsed() < 5000)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    return QDir(folder).entryList({QStringLiteral(".grassfield-*")}, QDir::AllEntries | QDir::Hidden | QDir::System);
}
} // namespace

TEST(ArchiveNames, FinderNames)
{
    QStringList taken;
    const auto exists = [&taken](const QString &n) { return taken.contains(n); };
    EXPECT_EQ(compressName({QStringLiteral("report.txt")}, exists), QStringLiteral("report.txt.zip"));
    EXPECT_EQ(compressName({QStringLiteral("a"), QStringLiteral("b")}, exists), QStringLiteral("Archive.zip"));
    taken = {QStringLiteral("Archive.zip")};
    EXPECT_EQ(compressName({QStringLiteral("a"), QStringLiteral("b")}, exists), QStringLiteral("Archive 2.zip"));

    taken.clear();
    EXPECT_EQ(expandName(QStringLiteral("photos.tar.gz"), {QStringLiteral("a"), QStringLiteral("b")}, exists), QStringLiteral("photos"));
    EXPECT_EQ(expandName(QStringLiteral("photos.zip"), {QStringLiteral("Trip")}, exists), QStringLiteral("Trip")) << "one item keeps its name";
    taken = {QStringLiteral("notes.txt"), QStringLiteral("photos")};
    EXPECT_EQ(expandName(QStringLiteral("x.zip"), {QStringLiteral("notes.txt")}, exists), QStringLiteral("notes 2.txt"));
    EXPECT_EQ(expandName(QStringLiteral("photos.7z"), {QStringLiteral("a"), QStringLiteral("b")}, exists), QStringLiteral("photos 2"));

    EXPECT_TRUE(isArchive(QStringLiteral("A.ZIP")));
    EXPECT_TRUE(isArchive(QStringLiteral("x.tar.zst")));
    EXPECT_TRUE(isArchive(QStringLiteral("x.tgz")));
    EXPECT_FALSE(isArchive(QStringLiteral("x.gz"))) << "a lone gzip is left to the applications";
    EXPECT_FALSE(isArchive(QStringLiteral(".zip")));
    EXPECT_EQ(stripArchiveExtension(QStringLiteral("a.b.tar.xz")), QStringLiteral("a.b"));
}

TEST(ArchiveCommands, ArgumentsAndListing)
{
    EXPECT_EQ(compressArgs(QStringLiteral("/d/.t.zip"), QStringLiteral("/d"), {QStringLiteral("@notes"), QStringLiteral("-rf")}),
              (QStringList{QStringLiteral("--format"), QStringLiteral("zip"), QStringLiteral("-s"), QStringLiteral(",^\\./,,S"), QStringLiteral("-cf"),
                           QStringLiteral("/d/.t.zip"), QStringLiteral("-C"), QStringLiteral("/d"), QStringLiteral("--"), QStringLiteral("./@notes"),
                           QStringLiteral("./-rf")}))
        << "every name behind ./ (an @name is an archive to bsdtar)";
    const QStringList x = expandArgs(QStringLiteral("/d/a.zip"), QStringLiteral("/d/.t"));
    EXPECT_FALSE(x.contains(QStringLiteral("-P"))) << "absolute members and .. refused by bsdtar";
    EXPECT_TRUE(x.contains(QStringLiteral("--no-same-owner")));
    EXPECT_TRUE(x.contains(QStringLiteral("--no-same-permissions")));
    EXPECT_EQ(listedSize(QStringLiteral("-rw-r--r--  0 u g    1200 Oct 26 12:00 a\ndrwxr-xr-x  0 u g       0 Oct 26 12:00 d/\n")), qint64(1200));
    EXPECT_FALSE(listedSize(QStringLiteral("-rw-r--r--  0 a user g 12 Oct 26 12:00 a\n")).has_value()) << "an owner with a space";
    EXPECT_EQ(failureOf(QStringLiteral("a.txt: Too many incorrect passphrases: Unknown error -1")), Failure::Password);
    EXPECT_EQ(failureOf(QStringLiteral("bsdtar: The archive header is encrypted, but currently not supported")), Failure::Encrypted);
    EXPECT_EQ(failureOf(QStringLiteral("bsdtar: Error opening archive: Unrecognized archive format")), Failure::Damaged);
    EXPECT_EQ(failureOf(QStringLiteral("bsdtar: Error opening archive")), Failure::Other);
}

// Compress As… (docs/specs/files.md "Archives: formats and passwords").
TEST(ArchiveCommands, FormatsAndPasswords)
{
    EXPECT_EQ(formatOf(QStringLiteral("7z")), QStringLiteral("7z"));
    EXPECT_EQ(formatOf(QStringLiteral("--use-compress-program=sh")), QStringLiteral("zip")) << "never what it is given";
    const auto free = [](const QString &) { return false; };
    EXPECT_EQ(compressName({QStringLiteral("a.txt")}, free, QStringLiteral("tar.xz")), QStringLiteral("a.txt.tar.xz"));
    EXPECT_EQ(compressName({QStringLiteral("a.txt")}, free, QStringLiteral("7z"), QStringLiteral("Été")), QStringLiteral("Été.7z"));
    for (const QString &format : {QStringLiteral("zip"), QStringLiteral("7z"), QStringLiteral("tar.zst"), QStringLiteral("tar.gz"), QStringLiteral("tar.xz")})
        EXPECT_TRUE(isArchive(QStringLiteral("a.") + format)) << "Files opens what it makes: " << format.toStdString();

    const auto args = [](const char *format, bool password) {
        return compressArgs(QStringLiteral("/d/.t.zip"), QStringLiteral("/d"), {QStringLiteral("a")}, QString::fromLatin1(format), password);
    };
    EXPECT_TRUE(args("zip", true).contains(QStringLiteral("zip:encryption=aes256")));
    EXPECT_FALSE(args("zip", false).contains(QStringLiteral("--options")));
    EXPECT_FALSE(args("7z", true).contains(QStringLiteral("--options"))) << "bsdtar makes no other with a password";
    EXPECT_EQ(args("7z", false).at(1), QStringLiteral("7zip"));
    EXPECT_EQ(args("tar.zst", false).mid(1, 2), (QStringList{QStringLiteral("pax"), QStringLiteral("--zstd")}));

    EXPECT_TRUE(passwordFits(QStringLiteral(" un \"mot\" de passé %s $HOME ")));
    EXPECT_FALSE(passwordFits(QString()));
    EXPECT_FALSE(passwordFits(QStringLiteral("a\nb")));
    EXPECT_FALSE(passwordFits(QString(1024, QLatin1Char('x')))) << "bsdtar would cut it without a word";
    EXPECT_TRUE(asksPassword("a.txt: something\nEnter passphrase:"));
    EXPECT_FALSE(asksPassword("x Enter passphrase:\n")) << "a name in one of its lines is no question";
}

TEST(ArchiveJobs, EachFormatComesBackAsItWas)
{
    ensureApp();
    const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
    if (bsdtar.isEmpty())
        GTEST_SKIP() << "bsdtar is not installed";
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString src = dir->path();
    write(src + QStringLiteral("/Été/a.txt"), QByteArray(300000, 'a'));
    write(src + QStringLiteral("/Été/@-rf"), "b");
    const QHash<QString, QByteArray> first = {{QStringLiteral("zip"), "PK"}, {QStringLiteral("7z"), "7z\xbc\xaf"}, {QStringLiteral("tar.zst"), "\x28\xb5\x2f\xfd"},
                                              {QStringLiteral("tar.gz"), "\x1f\x8b"}, {QStringLiteral("tar.xz"), "\xfd" "7zXZ"}};
    for (auto it = first.cbegin(); it != first.cend(); ++it) {
        SCOPED_TRACE(it.key().toStdString());
        Result r = runJob(ArchiveJob::compress(bsdtar, src, {QStringLiteral("Été")}, nullptr, {it.key(), QStringLiteral("Mon archive"), {}}));
        ASSERT_TRUE(r.ok) << r.error.toStdString();
        EXPECT_EQ(QFileInfo(r.path).fileName(), QStringLiteral("Mon archive.") + it.key());
        EXPECT_TRUE(read(r.path).startsWith(it.value()));
        EXPECT_LT(QFileInfo(r.path).size(), 100000) << "it is compressed";
        r = runJob(ArchiveJob::expand(bsdtar, r.path));
        ASSERT_TRUE(r.ok) << r.error.toStdString();
        EXPECT_NE(r.path, src + QStringLiteral("/Été"));
        EXPECT_EQ(read(r.path + QStringLiteral("/a.txt")), QByteArray(300000, 'a'));
        EXPECT_EQ(read(r.path + QStringLiteral("/@-rf")), QByteArray("b"));
    }
    EXPECT_TRUE(hiddenLeftovers(src).isEmpty());
}

TEST(ArchiveJobs, APasswordIsAskedUntilItIsTheOne)
{
    ensureApp();
    const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
    if (bsdtar.isEmpty())
        GTEST_SKIP() << "bsdtar is not installed";
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString src = dir->path();
    const QString secret = QStringLiteral(" un \"mot\" de passé %s $HOME ");
    write(src + QStringLiteral("/a/un.txt"), QByteArray(200000, 'q'));
    write(src + QStringLiteral("/a/deux.txt"), "2");
    Result r = runJob(ArchiveJob::compress(bsdtar, src, {QStringLiteral("a")}, nullptr, {QStringLiteral("zip"), {}, secret}));
    ASSERT_TRUE(r.ok) << r.error.toStdString();
    const QString zip = r.path;
    EXPECT_FALSE(read(zip).contains("qqqqqqqq"));

    // Wrong twice (one that can't even be given), then right: the same Expand goes on.
    auto *job = ArchiveJob::expand(bsdtar, zip);
    QList<bool> asked;
    QObject::connect(job, &ArchiveJob::passwordNeeded, job, [&asked, job, secret](bool wrong) {
        asked << wrong;
        // Later, as a person answers.
        QTimer::singleShot(20, job, [job, secret, n = asked.size()] { job->givePassword(n == 1 ? QStringLiteral("non") : n == 2 ? QStringLiteral("a\nb") : secret); });
    });
    r = runJob(job);
    ASSERT_TRUE(r.ok) << r.error.toStdString();
    EXPECT_EQ(asked, (QList<bool>{false, true, true})) << "once for the whole archive";
    EXPECT_EQ(read(r.path + QStringLiteral("/un.txt")), QByteArray(200000, 'q'));
    EXPECT_EQ(read(r.path + QStringLiteral("/deux.txt")), QByteArray("2"));

    // Given up: no error, and nothing left.
    job = ArchiveJob::expand(bsdtar, zip);
    QObject::connect(job, &ArchiveJob::passwordNeeded, job, [job](bool) { job->cancel(); });
    r = runJob(job);
    EXPECT_FALSE(r.ok);
    EXPECT_TRUE(r.error.isEmpty());
    EXPECT_TRUE(hiddenLeftovers(src).isEmpty());

    // One that a zip can't have makes no archive at all, and neither does a format that takes none.
    for (const ArchiveJob::Making &making : {ArchiveJob::Making{QStringLiteral("zip"), {}, QStringLiteral("a\nb")}, ArchiveJob::Making{QStringLiteral("7z"), {}, secret}}) {
        r = runJob(ArchiveJob::compress(bsdtar, src, {QStringLiteral("a")}, nullptr, making));
        EXPECT_FALSE(r.ok);
        EXPECT_FALSE(r.error.isEmpty());
        EXPECT_FALSE(r.error.contains(secret)) << "no message says a password";
    }
    EXPECT_EQ(QDir(src).entryList(QDir::Files | QDir::Hidden), QStringList{QStringLiteral("a.zip")});

    // Damaged: in words.
    write(src + QStringLiteral("/Abîmée.zip"), "rien");
    r = runJob(ArchiveJob::expand(bsdtar, src + QStringLiteral("/Abîmée.zip")));
    EXPECT_FALSE(r.ok);
    EXPECT_FALSE(r.error.contains(QStringLiteral("bsdtar"))) << r.error.toStdString();
}

TEST(ArchiveJobs, CompressThenExpandRoundTrip)
{
    ensureApp();
    const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
    if (bsdtar.isEmpty())
        GTEST_SKIP() << "bsdtar is not installed";
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString src = dir->path() + QStringLiteral("/src");
    write(src + QStringLiteral("/@notes"), "at sign");
    write(src + QStringLiteral("/Folder/inner.txt"), "inner");
    ASSERT_TRUE(QFile::link(QStringLiteral("./@notes"), src + QStringLiteral("/link")));

    Result r = runJob(ArchiveJob::compress(bsdtar, src, {QStringLiteral("@notes"), QStringLiteral("Folder"), QStringLiteral("link")}));
    ASSERT_TRUE(r.ok) << r.error.toStdString();
    EXPECT_EQ(QFileInfo(r.path).fileName(), QStringLiteral("Archive.zip"));
    EXPECT_TRUE(hiddenLeftovers(src).isEmpty());

    // Expanded next to itself: several items go into a folder named after the archive.
    r = runJob(ArchiveJob::expand(bsdtar, src + QStringLiteral("/Archive.zip")));
    ASSERT_TRUE(r.ok) << r.error.toStdString();
    EXPECT_EQ(r.path, src + QStringLiteral("/Archive"));
    EXPECT_EQ(read(src + QStringLiteral("/Archive/@notes")), QByteArray("at sign"));
    EXPECT_EQ(read(src + QStringLiteral("/Archive/Folder/inner.txt")), QByteArray("inner"));
    EXPECT_EQ(QFileInfo(src + QStringLiteral("/Archive/link")).symLinkTarget(), src + QStringLiteral("/Archive/@notes")) << "a link stays a link, its target untouched";
    EXPECT_TRUE(hiddenLeftovers(src).isEmpty());

    // Again: the name is taken, " 2".
    r = runJob(ArchiveJob::expand(bsdtar, src + QStringLiteral("/Archive.zip")));
    ASSERT_TRUE(r.ok);
    EXPECT_EQ(QFileInfo(r.path).fileName(), QStringLiteral("Archive 2"));

    // Compress again with "Archive.zip" taken: the new archive is "Archive 2.zip" and the existing one is left exactly as it
    // was (Compress never replaces an archive).
    const QByteArray before = read(src + QStringLiteral("/Archive.zip"));
    ASSERT_FALSE(before.isEmpty());
    write(src + QStringLiteral("/@notes"), "changed since");
    r = runJob(ArchiveJob::compress(bsdtar, src, {QStringLiteral("@notes"), QStringLiteral("Folder"), QStringLiteral("link")}));
    ASSERT_TRUE(r.ok) << r.error.toStdString();
    EXPECT_EQ(QFileInfo(r.path).fileName(), QStringLiteral("Archive 2.zip"));
    EXPECT_EQ(read(src + QStringLiteral("/Archive.zip")), before) << "the existing archive is untouched";
    EXPECT_NE(read(src + QStringLiteral("/Archive 2.zip")), before);
    EXPECT_TRUE(hiddenLeftovers(src).isEmpty());

    // One item: it keeps its name.
    r = runJob(ArchiveJob::compress(bsdtar, src, {QStringLiteral("Folder")}));
    ASSERT_TRUE(r.ok);
    EXPECT_EQ(QFileInfo(r.path).fileName(), QStringLiteral("Folder.zip"));
    QDir(src + QStringLiteral("/Folder")).removeRecursively();
    r = runJob(ArchiveJob::expand(bsdtar, src + QStringLiteral("/Folder.zip")));
    ASSERT_TRUE(r.ok);
    EXPECT_EQ(r.path, src + QStringLiteral("/Folder"));
    EXPECT_EQ(read(src + QStringLiteral("/Folder/inner.txt")), QByteArray("inner"));
}

TEST(ArchiveJobs, HostileArchivesWriteNothingOutside)
{
    ensureApp();
    const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
    if (bsdtar.isEmpty())
        GTEST_SKIP() << "bsdtar is not installed";
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString work = dir->path() + QStringLiteral("/work");
    write(dir->path() + QStringLiteral("/payload"), "escaped");
    QDir().mkpath(work);
    // A member named "../payload-out" (bsdtar's -s writes it so).
    QProcess p;
    p.setWorkingDirectory(dir->path());
    p.start(bsdtar, {QStringLiteral("-cf"), work + QStringLiteral("/evil.tar"), QStringLiteral("-s"), QStringLiteral(",^payload$,../payload-out,"), QStringLiteral("payload")});
    ASSERT_TRUE(p.waitForFinished(10000));
    ASSERT_EQ(p.exitCode(), 0) << p.readAllStandardError().toStdString();

    const Result r = runJob(ArchiveJob::expand(bsdtar, work + QStringLiteral("/evil.tar")));
    // An escape lands one level above the temporary folder, which is inside the archive's own folder: `work`. Without
    // bsdtar's refusal of ".." (it is the absence of -P that keeps it) "payload-out" would be written right here.
    EXPECT_FALSE(QFileInfo::exists(work + QStringLiteral("/payload-out"))) << "nothing in the archive's own folder from a ../ member";
    EXPECT_FALSE(QFileInfo::exists(dir->path() + QStringLiteral("/payload-out"))) << "nor two folders up";
    EXPECT_TRUE(hiddenLeftovers(work).isEmpty()) << "no temporary folder left behind";
    if (r.ok) {
        EXPECT_TRUE(r.path.startsWith(work + QLatin1Char('/')));
    }

    // An absolute member name (written with -P, which only the archive's author has): extracting must not follow it.
    const QString absolute = dir->path() + QStringLiteral("/absolute-out");
    p.start(bsdtar, {QStringLiteral("-cPf"), work + QStringLiteral("/abs.tar"), QStringLiteral("-s"), QStringLiteral(",^payload$,") + absolute + QStringLiteral(",") , QStringLiteral("payload")});
    ASSERT_TRUE(p.waitForFinished(10000));
    ASSERT_EQ(p.exitCode(), 0) << p.readAllStandardError().toStdString();
    const Result abs = runJob(ArchiveJob::expand(bsdtar, work + QStringLiteral("/abs.tar")));
    EXPECT_FALSE(QFileInfo::exists(absolute)) << "an absolute member name is not written where it says";
    EXPECT_TRUE(hiddenLeftovers(work).isEmpty());
    if (abs.ok) {
        EXPECT_TRUE(abs.path.startsWith(work + QLatin1Char('/')));
    }

    // Not an archive at all: a failure, the temporary folder removed.
    write(work + QStringLiteral("/broken.zip"), "not a zip");
    const Result broken = runJob(ArchiveJob::expand(bsdtar, work + QStringLiteral("/broken.zip")));
    EXPECT_FALSE(broken.ok);
    EXPECT_FALSE(broken.error.isEmpty());
    EXPECT_TRUE(hiddenLeftovers(work).isEmpty());

    // bsdtar missing: refused at once.
    const Result missing = runJob(ArchiveJob::expand(QString(), work + QStringLiteral("/evil.tar")));
    EXPECT_FALSE(missing.ok);
}

TEST(ArchiveJobs, CancelRemovesTheTemporaryName)
{
    ensureApp();
    const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
    if (bsdtar.isEmpty())
        GTEST_SKIP() << "bsdtar is not installed";
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    write(dir->path() + QStringLiteral("/a"), QByteArray(1024 * 1024, 'x'));
    auto *job = ArchiveJob::compress(bsdtar, dir->path(), {QStringLiteral("a")});
    bool done = false;
    QString error = QStringLiteral("unset");
    QObject::connect(job, &ArchiveJob::finished, [&](bool ok, const QString &e, const QString &) {
        done = !ok;
        error = e;
    });
    // The removal runs on a worker, never on the thread that cancels (audit F3: a large staging tree froze every window).
    std::atomic<Qt::HANDLE> removedOn{nullptr};
    ArchiveRemovalTestAccess::beforeRemoval([&removedOn] { removedOn.store(QThread::currentThreadId()); });
    job->start();
    job->cancel();
    EXPECT_TRUE(done);
    EXPECT_TRUE(error.isEmpty()) << "a cancel is no error";
    delete job;
    // Removed once the killed child has been reaped: the event loop runs meanwhile.
    QElapsedTimer clock;
    clock.start();
    while ((!hiddenLeftovers(dir->path()).isEmpty() || removedOn.load() == nullptr) && clock.elapsed() < 10000)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    ArchiveRemovalTestAccess::beforeRemoval({});
    EXPECT_TRUE(hiddenLeftovers(dir->path()).isEmpty());
    EXPECT_FALSE(QFileInfo::exists(dir->path() + QStringLiteral("/a.zip")));
    ASSERT_NE(removedOn.load(), nullptr) << "the staging item was removed by the removal worker";
    EXPECT_NE(removedOn.load(), QThread::currentThreadId()) << "never on the GUI thread";
}

// Closing the last window releases a quit lock: Files goes on until the archive is made, as it does for a copy. It stopped there, and the archive
// was lost without a word.
TEST(ArchiveJobs, OutlivesTheLastWindow)
{
    ensureApp();
    const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
    if (bsdtar.isEmpty())
        GTEST_SKIP() << "bsdtar is not installed";
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    write(dir->path() + QStringLiteral("/a"), "a");
    auto *job = ArchiveJob::compress(bsdtar, dir->path(), {QStringLiteral("a")});
    bool made = false;
    QObject::connect(job, &ArchiveJob::finished, job, [&made, job](bool ok, const QString &, const QString &) {
        made = ok;
        job->deleteLater();
    });
    job->start();
    { const QEventLoopLocker window; }
    QTimer::singleShot(0, job, [] { const QEventLoopLocker window; });
    QTimer::singleShot(20000, qApp, [] { QCoreApplication::exit(1); });
    EXPECT_EQ(QCoreApplication::exec(), 0) << "it ends by itself once the job is gone";
    Workers::startAgainForTests(); // they stop with the application: not for the next tests
    EXPECT_TRUE(made);
    EXPECT_TRUE(QFileInfo::exists(dir->path() + QStringLiteral("/a.zip")));
}

// Expand's listing is counted as it comes (audit F4): no size or line-count cap, constant memory, any chunking.
TEST(ArchiveCommands, ListingIsCountedAsItComes)
{
    ListingTally tally;
    const QByteArray line = "-rw-r--r--  0 u g    1200 Oct 26 12:00 a\n";
    // 300,000 members (the old 16 MiB buffer refused about 150,000), fed in odd-sized chunks that cut lines anywhere.
    QByteArray block;
    for (int i = 0; i < 1000; ++i)
        block += line;
    for (int i = 0; i < 300; ++i) {
        for (qsizetype from = 0; from < block.size(); from += 7777)
            tally.feed(block.mid(from, 7777));
    }
    tally.finish();
    EXPECT_EQ(tally.entries(), 300000);
    ASSERT_TRUE(tally.total().has_value());
    EXPECT_EQ(*tally.total(), qint64(1200) * 300000);

    ListingTally last;
    last.feed("-rw-r--r--  0 u g    5 Oct 26 12:00 a\n-rw-r--r--  0 u g    7 Oct 26 12:00 b");
    last.finish();
    EXPECT_EQ(last.total(), std::optional<qint64>(12)) << "a last line without a newline counts";

    ListingTally odd;
    odd.feed("-rw-r--r--  0 a user g 12 Oct 26 12:00 a\n");
    odd.finish();
    EXPECT_FALSE(odd.total().has_value()) << "an owner with a space";

    ListingTally huge;
    huge.feed("-rw-r--r--  0 u g    5 Oct 26 12:00 " + QByteArray(ListingTally::kMaxLine + 10, 'n'));
    huge.feed("\n-rw-r--r--  0 u g    5 Oct 26 12:00 b\n");
    huge.finish();
    EXPECT_FALSE(huge.total().has_value()) << "a line past the bound makes the size unknown";
    EXPECT_EQ(huge.entries(), 2) << "and the next line is read as a line of its own";
}
