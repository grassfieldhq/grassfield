// Unit tests for apps/preview/src/archivecontents.{h,cpp} (gtest): what Glance says an archive holds (ADR-0089, R-6.13.5, R-6.13.6). How a listing is
// read, then real archives through the sandbox where bubblewrap can make one (skipped where it can't), then a listing that never ends.
#include "archivecontents.h"
#include "confine.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QEventLoop>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QTemporaryDir>

#include <gtest/gtest.h>

using namespace preview::archive;

namespace
{

// "d Photos | 1 a.txt 12": the rows, one by one.
QStringList shown(const Contents &contents)
{
    QStringList out;
    for (const Row &row : contents.rows)
        out << QString::number(row.depth) + (row.folder ? QStringLiteral(" d ") : QStringLiteral(" ")) + row.name + (row.folder ? QString() : QLatin1Char(' ') + QString::number(row.size));
    return out;
}

struct Answer {
    int request = 0;
    QVariantMap contents;
    QString error;
};

// What it says of `path`.
Answer ask(ArchiveContents &reader, const QString &path)
{
    QList<Answer> answers;
    const auto link = QObject::connect(&reader, &ArchiveContents::done, &reader, [&](int request, const QVariantMap &contents, const QString &error) { answers.append({request, contents, error}); });
    const int request = reader.request(path);
    QDeadlineTimer limit(20000);
    while (answers.isEmpty() && !limit.hasExpired())
        QCoreApplication::processEvents(QEventLoop::WaitForMoreEvents, 50);
    QObject::disconnect(link);
    EXPECT_EQ(answers.size(), 1);
    EXPECT_EQ(answers.value(0).request, request);
    return answers.value(0);
}

QStringList names(const Answer &answer)
{
    QStringList out;
    const QVariantList rows = answer.contents.value(QStringLiteral("rows")).toList();
    for (const QVariant &row : rows)
        out << QString(row.toMap().value(QStringLiteral("depth")).toInt(), QLatin1Char('>')) + row.toMap().value(QStringLiteral("name")).toString();
    return out;
}

bool run(const QString &program, const QStringList &arguments, const QString &folder)
{
    QProcess process;
    process.setWorkingDirectory(folder);
    process.start(program, arguments);
    return process.waitForFinished(20000) && process.exitStatus() == QProcess::NormalExit && process.exitCode() == 0;
}

void write(const QString &path, const QByteArray &bytes)
{
    QFile file(path);
    ASSERT_TRUE(file.open(QIODevice::WriteOnly));
    file.write(bytes);
}

// Why bubblewrap can't make a sandbox here; "" when it can.
QString noSandbox()
{
    if (!QFileInfo(QStringLiteral("/usr/bin/bwrap")).isExecutable() || !QFileInfo(QStringLiteral("/usr/bin/bsdtar")).isExecutable())
        return QStringLiteral("no bubblewrap or no bsdtar here");
    QProcess probe;
    probe.start(QStringLiteral("/usr/bin/bwrap"), {QStringLiteral("--unshare-user"), QStringLiteral("--unshare-net"), QStringLiteral("--unshare-pid"), QStringLiteral("--unshare-cgroup"),
                                                   QStringLiteral("--ro-bind"), QStringLiteral("/"), QStringLiteral("/"), QStringLiteral("--proc"), QStringLiteral("/proc"), QStringLiteral("/usr/bin/true")});
    return probe.waitForFinished(10000) && probe.exitCode() == 0 ? QString() : QStringLiteral("bubblewrap can't make a sandbox here");
}

} // namespace

TEST(ArchiveListing, PutsTheItemsBackInTheirFolders)
{
    const Contents contents = read("-rw-r--r--  0 1000   1000       12 Dec 25 22:42 notes 10.txt\n"
                                   "-rw-r--r--  0 1000   1000        3 Dec 25  2020 notes 2.txt\n"
                                   "drwxr-xr-x  0 1000   1000        0 Dec 25 22:42 ./Photos/\n"
                                   "-rw-r--r--  0 1000   1000     1000 Dec 25 22:42 ./Photos/b.jpg\n"
                                   "-rw-r--r--  0 0      0           5 Dec 25 22:42 Left out/deep/x\n"
                                   "lrwxrwxrwx  0 1000   1000        0 Dec 25 22:42 link -> to -> /etc/passwd\n"
                                   "hrw-r--r--  0 1000   1000        0 Dec 25 22:42 twin link to notes 2.txt\n"
                                   "crw-r--r--  0 0      0         1,3 Dec 25 22:42 null\n"
                                   "crw-r--r--  0 0      0        1, 5 Dec 25 22:42 zero\n");
    EXPECT_EQ(shown(contents), (QStringList{QStringLiteral("0 d Left out"), QStringLiteral("1 d deep"), QStringLiteral("2 x 5"), QStringLiteral("0 d Photos"), QStringLiteral("1 b.jpg 1000"),
                                            QStringLiteral("0 link -> to 0"), QStringLiteral("0 notes 2.txt 3"), QStringLiteral("0 notes 10.txt 12"), QStringLiteral("0 null 0"),
                                            QStringLiteral("0 twin 0"), QStringLiteral("0 zero 0")}));
    EXPECT_EQ(contents.files, 8);
    EXPECT_EQ(contents.folders, 3) << "the folders the archive leaves out too";
    EXPECT_EQ(contents.bytes, 1020);
    EXPECT_TRUE(contents.whole);
}

TEST(ArchiveListing, ReadsNamesAsTheyAre)
{
    const QByteArray start = "-rw-r--r--  0 1000   1000        1 Dec 25 22:42 ";
    const Contents contents = read(start + "back\\\\slash\n" + start + "two\\nlines\n" + start + "\\303\\251t\\303\\251\n" + start + "  spaces  \n" + start + "../../up\n" + start + "/\n" + start + "bad\\377\n" + "nonsense\n");
    QStringList names;
    for (const Row &row : contents.rows)
        names << row.name;
    names.sort();
    QStringList expected{QStringLiteral("back\\slash"), QStringLiteral("two\nlines"), QStringLiteral("été"), QStringLiteral("  spaces  "), QStringLiteral(".."), QStringLiteral(".."), QStringLiteral("up"), QStringLiteral("bad\uFFFD")};
    expected.sort();
    EXPECT_EQ(names, expected);
}

// The same file twice, a file that is a folder later, a listing that is cut: nothing is counted twice, and what is missing is said.
TEST(ArchiveListing, ToleratesWhatAnArchiveMaySay)
{
    const QByteArray start = "-rw-r--r--  0 1000   1000        7 Dec 25 22:42 ";
    const Contents twice = read(start + "a\n" + start + "a\n" + start + "b\n" + start + "b/c\n");
    EXPECT_EQ(twice.files, 2);
    EXPECT_EQ(twice.folders, 1);
    EXPECT_EQ(twice.bytes, 14);
    const Contents cut = read(start + "a\n" + start + "half of a na");
    EXPECT_EQ(shown(cut), QStringList{QStringLiteral("0 a 7")});
    EXPECT_FALSE(cut.whole);
    EXPECT_TRUE(read({}).whole);
    EXPECT_TRUE(read({}).rows.isEmpty());
}

TEST(ArchiveListing, IsBounded)
{
    QByteArray many;
    for (int i = 0; i < kMaxItems + 10; ++i)
        many += "-rw-r--r--  0 0 0 1 Dec 25 22:42 f" + QByteArray::number(i) + '\n';
    const Contents contents = read(many);
    EXPECT_EQ(contents.rows.size(), kMaxRows);
    EXPECT_EQ(contents.files, kMaxItems);
    EXPECT_FALSE(contents.whole);
    // As deep as a path can be: the last name holds the rest.
    const Contents deep = read("-rw-r--r--  0 0 0 9223372036854775807 Dec 25 22:42 " + QByteArray("d/").repeated(5000) + "x\n-rw-r--r--  0 0 0 9223372036854775807 Dec 25 22:42 y\n");
    EXPECT_EQ(deep.rows.at(kMaxDepth - 1).depth, kMaxDepth - 1);
    EXPECT_TRUE(deep.rows.at(kMaxDepth - 1).name.endsWith(QStringLiteral("d/x")));
    EXPECT_EQ(deep.bytes, std::numeric_limits<qint64>::max());
}

TEST(ArchiveContentsReader, ReadsRealArchives)
{
    if (const QString why = noSandbox(); !why.isEmpty())
        GTEST_SKIP() << qPrintable(why);
    QTemporaryDir dir;
    const QString in = dir.filePath(QStringLiteral("in"));
    ASSERT_TRUE(QDir().mkpath(in + QStringLiteral("/Été/Photos")));
    write(in + QStringLiteral("/Été/Photos/a b.jpg"), QByteArray(2000, 'x'));
    write(in + QStringLiteral("/Été/\u202Egpj.exe"), "x");
    const QString bsdtar = QStringLiteral("/usr/bin/bsdtar");
    ArchiveContents reader;
    for (const auto &[name, options] : {std::pair{QStringLiteral("a.zip"), QStringList{QStringLiteral("--format"), QStringLiteral("zip")}}, std::pair{QStringLiteral("a.7z"), QStringList{QStringLiteral("--format"), QStringLiteral("7zip")}},
                                        std::pair{QStringLiteral("a.tar.xz"), QStringList{QStringLiteral("-J")}}, std::pair{QStringLiteral("a.iso"), QStringList{QStringLiteral("--format"), QStringLiteral("iso9660")}},
                                        std::pair{QStringLiteral("-rf.tar"), QStringList{}}}) {
        ASSERT_TRUE(run(bsdtar, options + QStringList{QStringLiteral("-cf"), dir.filePath(name), QStringLiteral("Été")}, in));
        const Answer answer = ask(reader, dir.filePath(name));
        EXPECT_EQ(answer.error, QString()) << qPrintable(name);
        EXPECT_EQ(names(answer), (QStringList{QStringLiteral("Été"), QStringLiteral(">Photos"), QStringLiteral(">>a b.jpg"), QStringLiteral(">\u202Egpj.exe")})) << qPrintable(name);
        EXPECT_EQ(answer.contents.value(QStringLiteral("files")).toInt(), 2);
        EXPECT_EQ(answer.contents.value(QStringLiteral("folders")).toInt(), 2);
        EXPECT_EQ(answer.contents.value(QStringLiteral("left")).toString(), QString());
        EXPECT_EQ(answer.contents.value(QStringLiteral("rows")).toList().at(2).toMap().value(QStringLiteral("icon")).toString(), QStringLiteral("image://typeicon/image-jpeg/image-x-generic/text-x-generic"));
    }
    // Under a password: a zip still says its names, and nothing waits for an answer.
    ASSERT_TRUE(run(bsdtar, {QStringLiteral("--format"), QStringLiteral("zip"), QStringLiteral("--options"), QStringLiteral("zip:encryption=aes256"), QStringLiteral("--passphrase"), QStringLiteral("x"), QStringLiteral("-cf"), dir.filePath(QStringLiteral("p.zip")), QStringLiteral("Été")}, in));
    EXPECT_EQ(names(ask(reader, dir.filePath(QStringLiteral("p.zip")))).size(), 4);
    // Cut in its middle: what is there, and that it isn't all.
    QByteArray noise(300000, '\0');
    quint32 seed = 1;
    for (char &c : noise)
        c = char((seed = seed * 1103515245 + 12345) >> 16);
    write(in + QStringLiteral("/Été/z"), noise);
    ASSERT_TRUE(run(bsdtar, {QStringLiteral("-czf"), dir.filePath(QStringLiteral("whole.tar.gz")), QStringLiteral("Été/Photos"), QStringLiteral("Été/z"), QStringLiteral("Été/\u202Egpj.exe")}, in));
    QFile whole(dir.filePath(QStringLiteral("whole.tar.gz")));
    ASSERT_TRUE(whole.open(QIODevice::ReadOnly));
    write(dir.filePath(QStringLiteral("cut.tar.gz")), whole.readAll().first(150000));
    const Answer cut = ask(reader, dir.filePath(QStringLiteral("cut.tar.gz")));
    EXPECT_EQ(cut.contents.value(QStringLiteral("left")).toString(), QStringLiteral("broken"));
    EXPECT_TRUE(names(cut).contains(QStringLiteral(">>a b.jpg")));
    // No archive, an empty one, a file that has gone, a folder.
    write(dir.filePath(QStringLiteral("no.zip")), "no archive");
    EXPECT_TRUE(ask(reader, dir.filePath(QStringLiteral("no.zip"))).error.contains(QStringLiteral("may be damaged")));
    ASSERT_TRUE(run(bsdtar, {QStringLiteral("-cf"), dir.filePath(QStringLiteral("empty.tar")), QStringLiteral("-T"), QStringLiteral("/dev/null")}, in));
    EXPECT_EQ(ask(reader, dir.filePath(QStringLiteral("empty.tar"))).error, QStringLiteral("This archive is empty."));
    EXPECT_EQ(ask(reader, dir.filePath(QStringLiteral("gone.zip"))).error, QStringLiteral("This file cannot be read."));
    EXPECT_EQ(ask(reader, dir.path()).error, QStringLiteral("This file cannot be read."));
}

// A tar that says another file is one of its own (mtree's "contents="): the sandbox has no such file, and a listing opens none.
TEST(ArchiveContentsReader, NothingElseIsReached)
{
    if (const QString why = noSandbox(); !why.isEmpty())
        GTEST_SKIP() << qPrintable(why);
    QTemporaryDir dir;
    write(dir.filePath(QStringLiteral("seen")), "seen");
    write(dir.filePath(QStringLiteral("m.tar")), "x");
    // The walls, with a script in bsdtar's place.
    ArchiveContents::Means means;
    const QString seen = dir.filePath(QStringLiteral("seen"));
    means.command = [seen](int file, int calls) {
        QStringList out = command(file, calls);
        out = out.first(out.indexOf(QStringLiteral("/usr/bin/bsdtar")));
        return out << QStringLiteral("/usr/bin/sh") << QStringLiteral("-c")
                   << QStringLiteral("p='-rw-r--r--  0 0 0 1 Dec 25 22:42 '; [ -e \"$1\" ] && echo \"${p}home\"; [ -e /etc/passwd ] && echo \"${p}etc\"; (echo x > /w) 2>/dev/null && echo \"${p}written\"; (echo x > /tmp/w) 2>/dev/null && echo \"${p}tmp\"; ls /sys/class/net 2>/dev/null | grep -v lo | sed \"s/^/$p/\"; [ \"$(cat /file)\" = x ] && echo \"${p}file\"; echo \"${p}end\"")
                   << QStringLiteral("sh") << seen;
    };
    ArchiveContents reader(means);
    EXPECT_EQ(names(ask(reader, dir.filePath(QStringLiteral("m.tar")))), (QStringList{QStringLiteral("end"), QStringLiteral("file")}));
}

TEST(ArchiveContentsReader, EndsWhatNeverEnds)
{
    if (preview::archive::command(3, 4).isEmpty() || grassfield::apps::confine::refusedCalls().isEmpty())
        GTEST_SKIP() << "no list of calls for this processor: nothing is read";
    QTemporaryDir dir;
    write(dir.filePath(QStringLiteral("a.zip")), "x");
    const auto reads = [&](const QString &script, int deadlineMs, qint64 bytes) {
        ArchiveContents::Means means;
        means.command = [script](int, int) { return QStringList{QStringLiteral("/usr/bin/sh"), QStringLiteral("-c"), script}; };
        means.settleMs = 0;
        means.deadlineMs = deadlineMs;
        means.answerBytes = bytes;
        ArchiveContents reader(means);
        return ask(reader, dir.filePath(QStringLiteral("a.zip")));
    };
    const QString line = QStringLiteral("-rw-r--r--  0 0 0 1 Dec 25 22:42 ");
    const Answer endless = reads(QStringLiteral("yes -- '%1x'").arg(line), 20000, 100000);
    EXPECT_EQ(names(endless), QStringList{QStringLiteral("x")}) << qPrintable(endless.error);
    EXPECT_EQ(endless.contents.value(QStringLiteral("left")).toString(), QStringLiteral("more"));
    const Answer slow = reads(QStringLiteral("echo '%1first'; sleep 60").arg(line), 300, 100000);
    EXPECT_EQ(names(slow), QStringList{QStringLiteral("first")});
    EXPECT_EQ(slow.contents.value(QStringLiteral("left")).toString(), QStringLiteral("more"));
    EXPECT_EQ(reads(QStringLiteral("sleep 60"), 200, 100000).error, QStringLiteral("This archive takes too long to read."));
}

// The arrows go on: only the last archive asked for is answered.
TEST(ArchiveContentsReader, AnswersTheLastOneAsked)
{
    if (const QString why = noSandbox(); !why.isEmpty())
        GTEST_SKIP() << qPrintable(why);
    QTemporaryDir dir;
    write(dir.filePath(QStringLiteral("a")), "a");
    write(dir.filePath(QStringLiteral("b")), "b");
    ASSERT_TRUE(run(QStringLiteral("/usr/bin/bsdtar"), {QStringLiteral("-cf"), QStringLiteral("a.tar"), QStringLiteral("a")}, dir.path()));
    ASSERT_TRUE(run(QStringLiteral("/usr/bin/bsdtar"), {QStringLiteral("-cf"), QStringLiteral("b.tar"), QStringLiteral("b")}, dir.path()));
    ArchiveContents::Means means;
    means.settleMs = 0;
    ArchiveContents reader(means);
    int said = 0;
    QObject::connect(&reader, &ArchiveContents::done, &reader, [&said] { ++said; });
    reader.request(dir.filePath(QStringLiteral("a.tar")));
    QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    EXPECT_EQ(names(ask(reader, dir.filePath(QStringLiteral("b.tar")))), QStringList{QStringLiteral("b")});
    reader.request(dir.filePath(QStringLiteral("a.tar")));
    reader.cancel();
    QDeadlineTimer limit(400);
    while (!limit.hasExpired())
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
    EXPECT_EQ(said, 1);
}
