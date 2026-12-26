// Unit tests for the Files search (ADR-0027): the pure logic (apps/files/src/searchlogic.{h,cpp}: the location, the criteria,
// saved searches) and the search on its thread (filesearch.{h,cpp}: the walk, the index programs, generations), gtest, run by
// scripts/dev/test.sh. Files and the stand-in index programs are created under GRASSFIELD_TEST_TMP (a directory inside .dev/);
// those tests skip without it.
#include "filesearch.h"
#include "savedsearches.h"
#include "searchcommand.h"
#include "searchlogic.h"

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>
#include <QTemporaryDir>

#include <memory>
#include <sys/stat.h>
#include <sys/xattr.h>
#include <utime.h>

#include <gtest/gtest.h>

using namespace SearchLogic;

namespace
{
QCoreApplication &app()
{
    static int argc = 1;
    static char name[] = "tst_search";
    static char *argv[] = {name, nullptr};
    static QCoreApplication application(argc, argv);
    return application;
}

std::unique_ptr<QTemporaryDir> sandbox(QString *why)
{
    const QString base = qEnvironmentVariable("GRASSFIELD_TEST_TMP");
    if (base.isEmpty() || !QDir::cleanPath(base).contains(QLatin1String("/.dev/"))) {
        *why = QStringLiteral("GRASSFIELD_TEST_TMP (a directory under .dev/) is not set");
        return nullptr;
    }
    QDir().mkpath(base);
    auto dir = std::make_unique<QTemporaryDir>(base + QStringLiteral("/filesearch-XXXXXX"));
    if (!dir->isValid()) {
        *why = QStringLiteral("cannot create a directory in ") + base;
        return nullptr;
    }
    return dir;
}

void write(const QString &path, const QByteArray &bytes = "x")
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write(bytes);
}

// A stand-in for an index program: prints `lines` and exits with `code` (a shell script under the sandbox).
QString program(const QTemporaryDir &dir, const QString &name, const QStringList &lines, int code = 0, const QString &error = QString())
{
    const QString path = dir.filePath(name);
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly))
        return QString();
    f.write("#!/bin/sh\n");
    for (const QString &line : lines)
        f.write(("printf '%s\\n' '" + line + "'\n").toUtf8());
    if (!error.isEmpty())
        f.write(("printf '%s\\n' '" + error + "' >&2\n").toUtf8());
    f.write(("exit " + QString::number(code) + "\n").toUtf8());
    f.close();
    QFile::setPermissions(path, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    return path;
}

struct Outcome {
    QStringList paths;
    int done = 0;
    int backend = -1;
    int lacks = 0;
};

Outcome run(const FileSearch::Settings &settings)
{
    app();
    Outcome out;
    FileSearchRunner runner;
    QObject::connect(&runner, &FileSearchRunner::found, &runner, [&](const QStringList &p) { out.paths += p; });
    QObject::connect(&runner, &FileSearchRunner::done, &runner, [&](int backend, int lacks) {
        ++out.done;
        out.backend = backend;
        out.lacks = lacks;
    });
    runner.start(settings);
    QElapsedTimer clock;
    clock.start();
    while (out.done == 0 && clock.elapsed() < 10000)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    out.paths.sort();
    return out;
}

QDateTime at(const char *iso)
{
    return QDateTime::fromString(QString::fromLatin1(iso), Qt::ISODate);
}
} // namespace

TEST(SearchLocation, RoundTripsTextFolderAndRows)
{
    Query q;
    q.text = QStringLiteral("rapport & co 50% #1 ?é");
    q.folder = QUrl::fromLocalFile(QStringLiteral("/home/u/Docs & Notes"));
    q.criteria = {{Attribute::Kind, Op::Is, QStringLiteral("pdf"), QString()},
                  {Attribute::Modified, Op::WithinLast, QStringLiteral("7"), QStringLiteral("days")},
                  {Attribute::Name, Op::Contains, QStringLiteral("a:b&c=d"), QString()}};
    const QUrl url = toUrl(q);
    EXPECT_TRUE(isSearchUrl(url));
    EXPECT_EQ(url.scheme(), QStringLiteral("grassfield-search"));
    const auto back = fromUrl(url);
    ASSERT_TRUE(back.has_value());
    EXPECT_EQ(*back, q);
    // Through a string, as history and tabs keep it.
    const auto again = fromUrl(QUrl(url.toString(QUrl::FullyEncoded)));
    ASSERT_TRUE(again.has_value());
    EXPECT_EQ(*again, q);
}

TEST(SearchLocation, ThisComputerHasNoFolder)
{
    Query q;
    q.text = QStringLiteral("notes");
    const auto back = fromUrl(toUrl(q));
    ASSERT_TRUE(back.has_value());
    EXPECT_TRUE(back->inComputer());
}

// The locations the shell's Search writes (shell/search/Find.js; the first is the one of test_location in tests/unit/tst_searchfind.qml).
TEST(SearchLocation, TheShellsSentences)
{
    const auto q = fromUrl(QUrl(QStringLiteral(
        "grassfield-search:/?q=note%2050%25%20%26%20co&c=contents%3Acontains%3A%3Aassurance%20%C3%A0%20100&c=kind%3Ais-not%3A%3Afolder&c=modified%3Ayesterday%3A%3A")));
    ASSERT_TRUE(q.has_value());
    EXPECT_TRUE(q->inComputer());
    EXPECT_EQ(q->text, QStringLiteral("note 50% & co"));
    EXPECT_EQ(q->criteria, (QList<Criterion>{{Attribute::Contents, Op::Contains, QStringLiteral("assurance à 100"), QString()},
                                             {Attribute::Kind, Op::IsNot, QStringLiteral("folder"), QString()},
                                             {Attribute::Modified, Op::Yesterday, QString(), QString()}}));
    for (const char *rule : {"kind:is::pdf", "kind:is::image", "kind:is::movie", "kind:is::music", "kind:is::spreadsheet", "kind:is::presentation",
                             "kind:is::archive", "kind:is::folder", "kind:is::document", "modified:today::", "opened:yesterday::", "created:this-week::",
                             "modified:this-month::", "modified:this-year::", "modified:exactly::2026-06-12", "modified:after::2026-06-12",
                             "modified:before::2026-06-12", "modified:within-last:days:10", "modified:within-last:weeks:2",
                             "modified:within-last:months:2", "modified:within-last:years:1"}) {
        const auto read = fromUrl(QUrl(QStringLiteral("grassfield-search:/?q=&c=") + QString::fromLatin1(QUrl::toPercentEncoding(QString::fromLatin1(rule)))));
        ASSERT_TRUE(read.has_value()) << rule;
        ASSERT_EQ(read->criteria.size(), 1) << rule;
        EXPECT_TRUE(isComplete(read->criteria.first())) << rule;
    }
}

TEST(SearchLocation, MalformedLocationsAreRefused)
{
    EXPECT_FALSE(fromUrl(QUrl(QStringLiteral("file:///tmp"))).has_value());
    EXPECT_FALSE(fromUrl(QUrl(QStringLiteral("grassfield-search:/?q=a&in=smb%253A%252F%252Fhost%252Fshare"))).has_value()) << "a remote folder";
    EXPECT_FALSE(fromUrl(QUrl(QStringLiteral("grassfield-search:/?q=a&c=colour%253Ais%253A%253Ared"))).has_value()) << "an unknown attribute";
    EXPECT_FALSE(fromUrl(QUrl(QStringLiteral("grassfield-search:/?q=a&c=size%253Abegins-with%253A%253A3"))).has_value()) << "an operator the attribute does not take";
    EXPECT_FALSE(fromUrl(QUrl(QStringLiteral("grassfield-search:/?q=a&c=kind"))).has_value()) << "a short row";
}

TEST(SearchCriteria, OperatorsAndCompleteness)
{
    EXPECT_EQ(operatorsFor(Attribute::Kind), (QList<Op>{Op::Is, Op::IsNot}));
    EXPECT_TRUE(takesOp(Attribute::Created, Op::ThisWeek));
    EXPECT_FALSE(takesOp(Attribute::Name, Op::Greater));
    EXPECT_TRUE(isComplete({Attribute::Opened, Op::Today, QString(), QString()})) << "today needs no value";
    EXPECT_FALSE(isComplete({Attribute::Opened, Op::WithinLast, QStringLiteral("0"), QStringLiteral("days")}));
    EXPECT_FALSE(isComplete({Attribute::Modified, Op::Before, QStringLiteral("31/12/2026"), QString()})) << "dates are ISO";
    EXPECT_TRUE(isComplete({Attribute::Modified, Op::Before, QStringLiteral("2026-12-31"), QString()}));
    EXPECT_FALSE(isComplete({Attribute::Name, Op::Contains, QStringLiteral("  "), QString()}));
    EXPECT_FALSE(isComplete({Attribute::Kind, Op::Is, QStringLiteral("spaceship"), QString()}));
    EXPECT_TRUE(isComplete({Attribute::Kind, Op::Is, QStringLiteral("any"), QString()}));
}

TEST(SearchCriteria, RowsHoldOnTheFacts)
{
    const QDateTime now = at("2026-11-01T12:00:00");
    Facts f;
    f.name = QStringLiteral("Résumé Final.PDF");
    f.size = 2500000;
    f.modified = at("2026-10-30T09:00:00");
    f.created = at("2026-01-15T09:00:00");
    f.opened = at("2026-11-01T08:00:00");
    f.kind = FileLogic::KindCategory::Pdf;
    f.tags = {QStringLiteral("Red"), QStringLiteral("Projet X")};
    auto holds = [&](const QList<Criterion> &rows) {
        Query q;
        q.criteria = rows;
        return matchesCriteria(q, f, now);
    };
    EXPECT_TRUE(holds({{Attribute::Kind, Op::Is, QStringLiteral("pdf"), {}}}));
    EXPECT_FALSE(holds({{Attribute::Kind, Op::IsNot, QStringLiteral("pdf"), {}}}));
    EXPECT_TRUE(holds({{Attribute::Kind, Op::Is, QStringLiteral("any"), {}}}));
    EXPECT_TRUE(holds({{Attribute::Name, Op::BeginsWith, QStringLiteral("resume"), {}}})) << "accents and case folded";
    EXPECT_TRUE(holds({{Attribute::Name, Op::EndsWith, QStringLiteral(".pdf"), {}}}));
    EXPECT_FALSE(holds({{Attribute::Name, Op::Is, QStringLiteral("resume"), {}}}));
    EXPECT_TRUE(holds({{Attribute::Modified, Op::WithinLast, QStringLiteral("3"), QStringLiteral("days")}}));
    EXPECT_FALSE(holds({{Attribute::Modified, Op::WithinLast, QStringLiteral("1"), QStringLiteral("days")}}));
    EXPECT_TRUE(holds({{Attribute::Created, Op::Before, QStringLiteral("2026-02-01"), {}}}));
    EXPECT_TRUE(holds({{Attribute::Created, Op::ThisYear, {}, {}}}));
    EXPECT_FALSE(holds({{Attribute::Created, Op::ThisMonth, {}, {}}}));
    EXPECT_TRUE(holds({{Attribute::Opened, Op::Today, {}, {}}}));
    EXPECT_TRUE(holds({{Attribute::Modified, Op::Exactly, QStringLiteral("2026-10-30"), {}}}));
    EXPECT_TRUE(holds({{Attribute::Size, Op::Greater, QStringLiteral("2"), QStringLiteral("MB")}}));
    EXPECT_FALSE(holds({{Attribute::Size, Op::Less, QStringLiteral("2500"), QStringLiteral("KB")}})) << "decimal units, strict";
    EXPECT_TRUE(holds({{Attribute::Tags, Op::Is, QStringLiteral("projet x"), {}}}));
    EXPECT_FALSE(holds({{Attribute::Tags, Op::Is, QStringLiteral("Blue"), {}}}));
    EXPECT_TRUE(holds({{Attribute::Name, Op::Contains, QStringLiteral(""), {}}})) << "an empty row is ignored";
    EXPECT_TRUE(holds({{Attribute::Kind, Op::Is, QStringLiteral("pdf"), {}}, {Attribute::Tags, Op::Is, QStringLiteral("red"), {}}}));
    EXPECT_FALSE(holds({{Attribute::Kind, Op::Is, QStringLiteral("pdf"), {}}, {Attribute::Tags, Op::Is, QStringLiteral("blue"), {}}})) << "every row";
    Facts folder;
    folder.name = QStringLiteral("Big");
    folder.isDir = true;
    folder.kind = FileLogic::KindCategory::Folder;
    Query q;
    q.criteria = {{Attribute::Size, Op::Greater, QStringLiteral("0"), QStringLiteral("KB")}};
    EXPECT_FALSE(matchesCriteria(q, folder, now)) << "folders have no size here";
}

TEST(SearchCriteria, HugeNumbersSaturateInsteadOfOverflowing)
{
    const QDateTime now = at("2026-11-01T12:00:00");
    Facts f;
    f.name = QStringLiteral("a.bin");
    f.size = 2500000;
    f.modified = at("2026-10-30T09:00:00");
    auto holds = [&](const Criterion &row) {
        Query q;
        q.criteria = {row};
        return matchesCriteria(q, f, now);
    };
    // 10^10 GB is 10^19 bytes, more than a signed 64-bit size holds: it is "bigger than any file", never a negative size
    // (which made every file "greater than" it).
    for (const char *unit : {"GB", "MB", "KB"}) {
        const QString big = QStringLiteral("9999999999999999");
        EXPECT_FALSE(holds({Attribute::Size, Op::Greater, big, QString::fromLatin1(unit)})) << unit;
        EXPECT_TRUE(holds({Attribute::Size, Op::Less, big, QString::fromLatin1(unit)})) << unit;
    }
    EXPECT_FALSE(holds({Attribute::Size, Op::Greater, QStringLiteral("9223372036854775807"), QStringLiteral("GB")}));
    // The largest number that still fits is exact.
    EXPECT_TRUE(holds({Attribute::Size, Op::Less, QStringLiteral("9223372036"), QStringLiteral("GB")}));
    // A huge span of days, months or years reaches back past every file and does not wrap the date.
    for (const char *unit : {"days", "weeks", "months", "years"})
        EXPECT_TRUE(holds({Attribute::Modified, Op::WithinLast, QStringLiteral("9999999999999999"), QString::fromLatin1(unit)})) << unit;
}

TEST(SearchCriteria, TextAndTerms)
{
    EXPECT_TRUE(textMatchesName(QStringLiteral("final resume"), QStringLiteral("Résumé Final.pdf"))) << "every word, any order";
    EXPECT_FALSE(textMatchesName(QStringLiteral("final draft"), QStringLiteral("Résumé Final.pdf")));
    EXPECT_TRUE(textMatchesName(QString(), QStringLiteral("anything")));
    Query q;
    q.criteria = {{Attribute::Name, Op::BeginsWith, QStringLiteral("Report"), {}}, {Attribute::Contents, Op::Contains, QStringLiteral("budget"), {}}};
    EXPECT_EQ(nameTerm(q), QStringLiteral("Report"));
    EXPECT_EQ(contentsPhrases(q), QStringList{QStringLiteral("budget")});
    EXPECT_FALSE(needsFacts(q)) << "names and contents need no lstat";
    q.text = QStringLiteral(" notes ");
    EXPECT_EQ(nameTerm(q), QStringLiteral("notes"));
    q.criteria.append({Attribute::Size, Op::Greater, QStringLiteral("1"), QStringLiteral("MB")});
    EXPECT_TRUE(needsFacts(q));

    // A new smart folder (no text, no complete row) asks for nothing.
    Query empty;
    EXPECT_FALSE(hasTerms(empty));
    empty.text = QStringLiteral("  ");
    empty.criteria = {{Attribute::Name, Op::Contains, QString(), {}}};
    EXPECT_FALSE(hasTerms(empty)) << "blank text and an unfinished row";
    empty.criteria.append({Attribute::Kind, Op::Is, QStringLiteral("pdf"), {}});
    EXPECT_TRUE(hasTerms(empty));
    EXPECT_TRUE(hasTerms(q));
}

TEST(SavedSearch, JsonRoundTripAndRefusals)
{
    Saved saved;
    saved.name = QStringLiteral("Big PDFs");
    saved.query.text = QStringLiteral("invoice");
    saved.query.folder = QUrl::fromLocalFile(QStringLiteral("/home/u/Documents"));
    saved.query.criteria = {{Attribute::Size, Op::Greater, QStringLiteral("10"), QStringLiteral("MB")}};
    saved.sidebar = true;
    const QJsonObject json = toJson(saved);
    EXPECT_EQ(json.value(QStringLiteral("version")).toInt(), 1);
    EXPECT_EQ(json.value(QStringLiteral("scope")).toString(), QStringLiteral("file:///home/u/Documents"));
    const auto back = fromJson(json);
    ASSERT_TRUE(back.has_value());
    EXPECT_EQ(back->name, saved.name);
    EXPECT_EQ(back->query, saved.query);
    EXPECT_TRUE(back->sidebar);
    QJsonObject newer = json;
    newer.insert(QStringLiteral("version"), 2);
    EXPECT_FALSE(fromJson(newer).has_value()) << "a newer version is left alone";
    QJsonObject nameless = json;
    nameless.insert(QStringLiteral("name"), QStringLiteral("  "));
    EXPECT_FALSE(fromJson(nameless).has_value());
    QJsonObject remote = json;
    remote.insert(QStringLiteral("scope"), QStringLiteral("sftp://host/home"));
    EXPECT_FALSE(fromJson(remote).has_value());
    QJsonObject computer = json;
    computer.insert(QStringLiteral("scope"), QStringLiteral("computer"));
    ASSERT_TRUE(fromJson(computer).has_value());
    EXPECT_TRUE(fromJson(computer)->query.inComputer());
}

TEST(SavedSearch, FileNames)
{
    EXPECT_EQ(savedFileName(QStringLiteral("Big PDFs")), QStringLiteral("Big PDFs.json"));
    EXPECT_EQ(savedFileName(QStringLiteral("a/b\x01" "c")), QStringLiteral("abc.json"));
    EXPECT_EQ(savedFileName(QStringLiteral(".hidden")), QStringLiteral("hidden.json")) << "never a hidden file";
    EXPECT_EQ(savedFileName(QStringLiteral("  ")), QStringLiteral("Search.json"));
    EXPECT_LE(savedFileName(QString(300, QChar(0x00e9))).toUtf8().size(), 205);
}

TEST(FileSearchWalk, FolderScopeMatchesNamesAndRows)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    write(dir->filePath(QStringLiteral("docs/Report 2026.pdf")), QByteArray(3000, 'x'));
    write(dir->filePath(QStringLiteral("docs/report-notes.txt")));
    write(dir->filePath(QStringLiteral("docs/deep/a/b/Report old.pdf")));
    write(dir->filePath(QStringLiteral("docs/.hidden/Report secret.pdf")));
    write(dir->filePath(QStringLiteral("docs/Other.pdf")));
    ASSERT_EQ(::symlink("Report 2026.pdf", QFile::encodeName(dir->filePath(QStringLiteral("docs/Report link.pdf"))).constData()), 0);
    FileSearch::Settings s;
    s.query.text = QStringLiteral("report");
    s.query.folder = QUrl::fromLocalFile(dir->filePath(QStringLiteral("docs")));
    Outcome out = run(s);
    EXPECT_EQ(out.done, 1);
    EXPECT_EQ(out.backend, FileSearch::Walk);
    EXPECT_EQ(out.paths, (QStringList{dir->filePath(QStringLiteral("docs/Report 2026.pdf")), dir->filePath(QStringLiteral("docs/deep/a/b/Report old.pdf")),
                                      dir->filePath(QStringLiteral("docs/report-notes.txt"))}))
        << "no hidden entry, no link";
    s.query.criteria = {{Attribute::Kind, Op::Is, QStringLiteral("pdf"), {}}, {Attribute::Size, Op::Greater, QStringLiteral("2"), QStringLiteral("KB")}};
    out = run(s);
    EXPECT_EQ(out.paths, QStringList{dir->filePath(QStringLiteral("docs/Report 2026.pdf"))});
    s.showHidden = true;
    s.query.criteria.clear();
    out = run(s);
    EXPECT_TRUE(out.paths.contains(dir->filePath(QStringLiteral("docs/.hidden/Report secret.pdf"))));
}

TEST(FileSearchWalk, TagRowsReadTheAttribute)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString red = dir->filePath(QStringLiteral("a.txt"));
    write(red);
    write(dir->filePath(QStringLiteral("b.txt")));
    if (::lsetxattr(QFile::encodeName(red).constData(), "user.xdg.tags", "Red", 3, 0) != 0)
        GTEST_SKIP() << "no user extended attributes here";
    FileSearch::Settings s;
    s.query.folder = QUrl::fromLocalFile(dir->path());
    s.query.criteria = {{Attribute::Tags, Op::Is, QStringLiteral("red"), {}}};
    EXPECT_EQ(run(s).paths, QStringList{red});
}

TEST(FileSearchIndex, AnswersAreCheckedAndKeptUnderTheRoot)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString home = dir->filePath(QStringLiteral("home"));
    write(home + QStringLiteral("/notes.txt"));
    write(home + QStringLiteral("/Work/notes-old.txt"));
    write(home + QStringLiteral("/.cache/notes.txt"));
    write(dir->filePath(QStringLiteral("elsewhere/notes.txt")));
    FileSearch::Settings s;
    s.query.text = QStringLiteral("notes");
    s.root = home;
    s.localsearch = program(*dir, QStringLiteral("localsearch"),
                            {QStringLiteral("Results:"), QStringLiteral("  \x1b[32mfile://") + home + QStringLiteral("/notes.txt\x1b[0m"),
                             QStringLiteral("  file://") + home + QStringLiteral("/Work/notes-old.txt"), QStringLiteral("  file://") + home + QStringLiteral("/.cache/notes.txt"),
                             QStringLiteral("  file://") + dir->filePath(QStringLiteral("elsewhere/notes.txt")), QStringLiteral("  file://") + home + QStringLiteral("/gone.txt")});
    Outcome out = run(s);
    EXPECT_EQ(out.backend, FileSearch::Index);
    EXPECT_EQ(out.paths, (QStringList{home + QStringLiteral("/Work/notes-old.txt"), home + QStringLiteral("/notes.txt")}))
        << "outside the root, under a hidden folder or gone: left out";
}

TEST(FileSearchIndex, PlocateWhenTheIndexHasNothing)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString home = dir->filePath(QStringLiteral("home"));
    write(home + QStringLiteral("/Annual report.odt"));
    write(home + QStringLiteral("/report card.png"));
    FileSearch::Settings s;
    s.query.text = QStringLiteral("annual report");
    s.root = home;
    s.localsearch = program(*dir, QStringLiteral("localsearch"), {});
    s.plocate = program(*dir, QStringLiteral("plocate"), {home + QStringLiteral("/Annual report.odt"), home + QStringLiteral("/report card.png")});
    Outcome out = run(s);
    EXPECT_EQ(out.backend, FileSearch::Names);
    EXPECT_EQ(out.paths, QStringList{home + QStringLiteral("/Annual report.odt")}) << "plocate matched one word: every word must be in the name";
}

TEST(FileSearchIndex, NoMatchIsNotAnError)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString home = dir->filePath(QStringLiteral("home"));
    write(home + QStringLiteral("/zebra.txt"));
    FileSearch::Settings s;
    s.query.text = QStringLiteral("zebra");
    s.root = home;
    // plocate's "nothing matched" (exit 1, no message) is an answer, not the end: its database is a day old, the disk is asked.
    s.plocate = program(*dir, QStringLiteral("plocate"), {}, 1);
    Outcome out = run(s);
    EXPECT_EQ(out.backend, FileSearch::Names);
    EXPECT_EQ(out.paths, QStringList{home + QStringLiteral("/zebra.txt")});
    EXPECT_EQ(out.lacks, 0);
    // An error (no database): the home folder is walked instead.
    s.plocate = program(*dir, QStringLiteral("plocate2"), {}, 1, QStringLiteral("plocate: /var/lib/plocate/plocate.db: No such file or directory"));
    out = run(s);
    EXPECT_EQ(out.backend, FileSearch::Walk);
    EXPECT_EQ(out.paths, QStringList{home + QStringLiteral("/zebra.txt")});
}

// What exists is found, whatever the indexes know (audit of 25 December 2026, E1.1; R-6.13.4): a document downloaded since
// plocate's daily update, a file in a folder with a .git that localsearch skips; each path once.
TEST(FileSearchIndex, TheDiskCompletesTheIndexes)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString home = dir->filePath(QStringLiteral("home"));
    write(home + QStringLiteral("/Documents/invoice 1.pdf"));
    write(home + QStringLiteral("/Documents/invoice 2.pdf"));
    write(home + QStringLiteral("/project/.git/HEAD"));
    write(home + QStringLiteral("/project/invoice template.odt"));
    write(home + QStringLiteral("/Downloads/invoice of today.pdf"));
    FileSearch::Settings s;
    s.query.text = QStringLiteral("invoice");
    s.root = home;
    s.localsearch = program(*dir, QStringLiteral("localsearch"), {QStringLiteral("file://") + home + QStringLiteral("/Documents/invoice%201.pdf")});
    s.plocate = program(*dir, QStringLiteral("plocate"), {home + QStringLiteral("/Documents/invoice 1.pdf"), home + QStringLiteral("/Documents/invoice 2.pdf"),
                                                          home + QStringLiteral("/project/invoice template.odt")});
    const Outcome out = run(s);
    EXPECT_EQ(out.backend, FileSearch::Index);
    EXPECT_EQ(out.lacks, 0);
    EXPECT_EQ(out.paths, (QStringList{home + QStringLiteral("/Documents/invoice 1.pdf"), home + QStringLiteral("/Documents/invoice 2.pdf"),
                                      home + QStringLiteral("/Downloads/invoice of today.pdf"), home + QStringLiteral("/project/invoice template.odt")}));
}

// The two programs are asked together: one that hangs holds neither the other's answer nor the disk's back past its 2 s.
TEST(FileSearchIndex, AProgramThatHangsHoldsNothingBack)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    app();
    const QString home = dir->filePath(QStringLiteral("home"));
    write(home + QStringLiteral("/known.txt"));
    write(home + QStringLiteral("/known-new.txt"));
    const QString hung = dir->filePath(QStringLiteral("hung"));
    write(hung, "#!/bin/sh\nexec sleep 30\n");
    QFile::setPermissions(hung, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    FileSearch::Settings s;
    s.query.text = QStringLiteral("known");
    s.root = home;
    s.localsearch = hung;
    s.plocate = program(*dir, QStringLiteral("plocate"), {home + QStringLiteral("/known.txt")});
    FileSearchRunner runner;
    QElapsedTimer clock;
    qint64 first = -1;
    QStringList seen;
    bool done = false;
    QObject::connect(&runner, &FileSearchRunner::found, &runner, [&](const QStringList &p) {
        seen += p;
        if (first < 0)
            first = clock.elapsed();
    });
    QObject::connect(&runner, &FileSearchRunner::done, &runner, [&](int, int) { done = true; });
    clock.start();
    runner.start(s);
    while (!done && clock.elapsed() < 10000)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    ASSERT_TRUE(done);
    EXPECT_GE(first, 0);
    EXPECT_LT(first, FileSearch::kProgramMs) << "plocate's answer does not wait for the other program";
    seen.sort();
    EXPECT_EQ(seen, (QStringList{home + QStringLiteral("/known-new.txt"), home + QStringLiteral("/known.txt")}));
}

// A search that stops at a bound says which one: the view tells what to do about it.
TEST(FileSearchWalk, ABoundIsSaid)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    for (int i = 0; i < FileSearch::kMaxResults + 5; ++i)
        write(dir->filePath(QStringLiteral("many/m%1").arg(i)));
    QString deep = dir->filePath(QStringLiteral("deep"));
    for (int i = 0; i < FileSearch::kMaxDepth + 2; ++i)
        deep += QStringLiteral("/d");
    write(deep + QStringLiteral("/mine.txt"));
    FileSearch::Settings s;
    s.query.text = QStringLiteral("m");
    s.query.folder = QUrl::fromLocalFile(dir->filePath(QStringLiteral("many")));
    Outcome out = run(s);
    EXPECT_EQ(out.paths.size(), FileSearch::kMaxResults);
    EXPECT_EQ(out.lacks, FileSearch::TooManyResults);
    s.query.folder = QUrl::fromLocalFile(dir->filePath(QStringLiteral("deep")));
    out = run(s);
    EXPECT_TRUE(out.paths.isEmpty());
    EXPECT_EQ(out.lacks, FileSearch::TooManyItems) << "deeper than the walk goes";
}

TEST(FileSearchIndex, ContentsNeedTheIndex)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString home = dir->filePath(QStringLiteral("home"));
    write(home + QStringLiteral("/budget.ods"));
    write(home + QStringLiteral("/plan.txt"));
    FileSearch::Settings s;
    s.root = home;
    s.query.criteria = {{Attribute::Contents, Op::Contains, QStringLiteral("budget"), {}}};
    Outcome out = run(s);
    EXPECT_EQ(out.lacks, FileSearch::NoContents);
    EXPECT_TRUE(out.paths.isEmpty());
    s.localsearch = program(*dir, QStringLiteral("localsearch"), {QStringLiteral("file://") + home + QStringLiteral("/plan.txt")});
    out = run(s);
    EXPECT_EQ(out.lacks, 0);
    EXPECT_EQ(out.paths, QStringList{home + QStringLiteral("/plan.txt")}) << "what the index matched in the contents";
}

// In a folder, the text files are read without any index (ADR-0027, amendment 1, point 5): the phrase as plain text, whatever
// its case, nothing hidden, no link, no large file, and never the user's own ripgrep configuration, which can name a program to run.
TEST(FileSearchContents, AFoldersTextFilesAreRead)
{
    const QString rg = QStandardPaths::findExecutable(QStringLiteral("rg"));
    if (rg.isEmpty())
        GTEST_SKIP() << "ripgrep is not installed";
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString folder = dir->filePath(QStringLiteral("folder"));
    write(folder + QStringLiteral("/a/notes.txt"), "the Annual Budget (2026)\n");
    write(folder + QStringLiteral("/a/other.txt"), "annual report\nbudget\n");
    write(folder + QStringLiteral("/list.md"), "annual budget (2026) of the team\n");
    write(folder + QStringLiteral("/ignored.log"), "annual budget (2026)\n");
    write(folder + QStringLiteral("/.gitignore"), "*.log\n");
    write(folder + QStringLiteral("/.hidden/secret.txt"), "annual budget (2026)\n");
    write(folder + QStringLiteral("/picture.bin"), QByteArray("\0\1\2annual budget (2026)\n", 25));
    write(folder + QStringLiteral("/large.txt"), QByteArray(17 * 1024 * 1024, 'x') + "\nannual budget (2026)\n");
    write(dir->filePath(QStringLiteral("outside.txt")), "annual budget (2026)\n");
    ASSERT_TRUE(QFile::link(dir->filePath(QStringLiteral("outside.txt")), folder + QStringLiteral("/link.txt")));
    // A configuration that would run a program on every file.
    const QString ran = dir->filePath(QStringLiteral("ran"));
    write(dir->filePath(QStringLiteral("pre")), "#!/bin/sh\n: > '" + QFile::encodeName(ran) + "'\ncat \"$1\"\n");
    QFile::setPermissions(dir->filePath(QStringLiteral("pre")), QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    write(dir->filePath(QStringLiteral("ripgreprc")), "--pre=" + QFile::encodeName(dir->filePath(QStringLiteral("pre"))) + "\n");
    qputenv("RIPGREP_CONFIG_PATH", QFile::encodeName(dir->filePath(QStringLiteral("ripgreprc"))));

    FileSearch::Settings s;
    s.root = dir->path();
    s.ripgrep = rg;
    s.query.folder = QUrl::fromLocalFile(folder);
    s.query.criteria = {{Attribute::Contents, Op::Contains, QStringLiteral("annual budget (2026)"), {}}};
    Outcome out = run(s);
    qunsetenv("RIPGREP_CONFIG_PATH");
    EXPECT_FALSE(QFileInfo::exists(ran));
    EXPECT_EQ(out.lacks, FileSearch::OnlyTexts);
    EXPECT_EQ(out.paths, (QStringList{folder + QStringLiteral("/a/notes.txt"), folder + QStringLiteral("/ignored.log"), folder + QStringLiteral("/list.md")}));

    // The other rows and the typed text still hold.
    s.query.text = QStringLiteral("notes");
    EXPECT_EQ(run(s).paths, QStringList{folder + QStringLiteral("/a/notes.txt")});
    s.query.text.clear();
    s.query.criteria = {{Attribute::Contents, Op::Contains, QStringLiteral("annual"), {}}, {Attribute::Contents, Op::Contains, QStringLiteral("report"), {}}};
    EXPECT_EQ(run(s).paths, QStringList{folder + QStringLiteral("/a/other.txt")}) << "a file that holds every row's words";
    // A phrase that looks like an option is a phrase.
    s.query.criteria = {{Attribute::Contents, Op::Contains, QStringLiteral("--files"), {}}};
    out = run(s);
    EXPECT_TRUE(out.paths.isEmpty());
    EXPECT_EQ(out.lacks, FileSearch::OnlyTexts);
}

// The home folder's text files are read too (amendment 2): those that the other rows keep.
TEST(FileSearchContents, TheHomeFoldersTexts)
{
    const QString rg = QStandardPaths::findExecutable(QStringLiteral("rg"));
    if (rg.isEmpty())
        GTEST_SKIP() << "ripgrep is not installed";
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    const QString home = dir->filePath(QStringLiteral("home"));
    const QString lease = home + QStringLiteral("/a/lease.txt");
    write(lease, "the ten-year Warranty covers it\n");
    write(home + QStringLiteral("/README"), "warranty\n");
    write(home + QStringLiteral("/old.txt"), "warranty\n");
    write(home + QStringLiteral("/other.txt"), "nothing here\n");
    write(home + QStringLiteral("/scan.pdf"), "warranty\n");
    write(home + QStringLiteral("/large.txt"), QByteArray(17 * 1024 * 1024, 'x') + "\nwarranty\n");
    write(home + QStringLiteral("/.hidden/secret.txt"), "warranty\n");
    write(dir->filePath(QStringLiteral("outside.txt")), "warranty\n");
    ASSERT_TRUE(QFile::link(dir->filePath(QStringLiteral("outside.txt")), home + QStringLiteral("/link.txt")));
    const utimbuf old{1000000000, 1000000000};
    ASSERT_EQ(::utime(QFile::encodeName(home + QStringLiteral("/old.txt")).constData(), &old), 0);

    FileSearch::Settings s;
    s.root = home;
    s.ripgrep = rg;
    const Criterion holds{Attribute::Contents, Op::Contains, QStringLiteral("warranty"), {}};
    s.query.criteria = {holds};
    Outcome out = run(s);
    EXPECT_EQ(out.paths, (QStringList{home + QStringLiteral("/README"), lease, home + QStringLiteral("/old.txt")}));
    EXPECT_EQ(out.lacks, FileSearch::OnlyTexts);
    s.query.criteria = {holds, {Attribute::Modified, Op::Today, {}, {}}};
    out = run(s);
    EXPECT_EQ(out.paths, (QStringList{home + QStringLiteral("/README"), lease}));
    EXPECT_EQ(out.lacks, FileSearch::OnlyTexts) << "a PDF is not read, and the answer says so";
    s.query.criteria = {holds, {Attribute::Contents, Op::Contains, QStringLiteral("ten-year"), {}}, {Attribute::Modified, Op::Today, {}, {}}};
    EXPECT_EQ(run(s).paths, QStringList{lease}) << "every phrase";
    s.query.criteria = {holds};
    s.query.text = QStringLiteral("old");
    EXPECT_EQ(run(s).paths, QStringList{home + QStringLiteral("/old.txt")}) << "a name narrows too";
    s.query.text = QStringLiteral("absent");
    out = run(s);
    EXPECT_TRUE(out.paths.isEmpty());
    EXPECT_EQ(out.lacks, FileSearch::OnlyTexts);
    // More files than one ripgrep is given.
    s.query.text = QStringLiteral("many");
    for (int i = 0; i < 4001; i++)
        write(home + QStringLiteral("/m/many%1.txt").arg(i), i % 1000 == 0 ? "warranty\n" : "no\n");
    EXPECT_EQ(run(s).paths.size(), 5);
    // Without ripgrep, the index alone.
    s.ripgrep.clear();
    EXPECT_EQ(run(s).lacks, FileSearch::NoContents);
}

// `grassfield-files --search`: the files of a location, for the shell.
TEST(SearchCommandLine, FilesThenWhatIsMissing)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    app();
    const QString file = dir->filePath(QStringLiteral("a/Devis été \"1\".txt"));
    write(file);
    write(dir->filePath(QStringLiteral("a/other.txt")));
    const utimbuf times{1700000000, 1600000000};
    ASSERT_EQ(::utime(QFile::encodeName(file).constData(), &times), 0);
    const auto lines = [&](const QStringList &arguments, int status) {
        QByteArray printed;
        EXPECT_EQ(SearchCommand::run(arguments, [&](const QByteArray &l) { printed += l; }), status);
        QList<QJsonObject> objects;
        for (const QByteArray &l : printed.split('\n')) {
            if (!l.isEmpty())
                objects.append(QJsonDocument::fromJson(l).object());
        }
        return objects;
    };
    Query query;
    query.folder = QUrl::fromLocalFile(dir->path());
    query.text = QStringLiteral("devis");
    auto found = lines({toUrl(query).toString(QUrl::FullyEncoded)}, 0);
    ASSERT_EQ(found.size(), 2);
    EXPECT_EQ(found.at(0).value(QStringLiteral("path")).toString(), file);
    EXPECT_EQ(found.at(0).value(QStringLiteral("when")).toDouble(), 1600000000000.0) << "its last change";
    EXPECT_TRUE(found.at(1).value(QStringLiteral("done")).toBool());
    EXPECT_TRUE(found.at(1).value(QStringLiteral("lacks")).toArray().isEmpty());
    query.criteria = {{Attribute::Opened, Op::Before, QStringLiteral("2030-01-01"), {}}};
    found = lines({toUrl(query).toString(QUrl::FullyEncoded)}, 0);
    ASSERT_EQ(found.size(), 2);
    EXPECT_EQ(found.at(0).value(QStringLiteral("when")).toDouble(), 1700000000000.0) << "the date the rules speak of";
    // Contents of the home folder that nothing can read: said, not found.
    qunsetenv("GRASSFIELD_DEV");
    query = Query();
    query.criteria = {{Attribute::Contents, Op::Contains, QStringLiteral("x"), {}}};
    const QByteArray path = qgetenv("PATH");
    qputenv("PATH", "/nonexistent");
    found = lines({toUrl(query).toString(QUrl::FullyEncoded)}, 0);
    qputenv("PATH", path);
    ASSERT_EQ(found.size(), 1);
    EXPECT_EQ(found.at(0).value(QStringLiteral("lacks")).toArray(), QJsonArray{QStringLiteral("contents")});
    for (const QStringList &bad : {QStringList{}, QStringList{QStringLiteral("/etc")}, QStringList{QStringLiteral("grassfield-search:/?q=")},
                                   QStringList{QStringLiteral("grassfield-search:/?q=a"), QStringLiteral("b")}, QStringList{QStringLiteral("grassfield-search:/?q=a&c=rm")}})
        EXPECT_TRUE(lines(bad, 2).isEmpty());
}

// A folder opened through a link is the folder the user sees: it is searched like another.
TEST(FileSearchWalk, AFolderReachedThroughALinkIsSearched)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    write(dir->filePath(QStringLiteral("real/deep/mine.txt")), "mine\n");
    const QString link = dir->filePath(QStringLiteral("link"));
    ASSERT_TRUE(QFile::link(dir->filePath(QStringLiteral("real")), link));
    FileSearch::Settings s;
    s.query.folder = QUrl::fromLocalFile(link);
    s.query.text = QStringLiteral("mine");
    EXPECT_EQ(run(s).paths, QStringList{link + QStringLiteral("/deep/mine.txt")});
    s.ripgrep = QStandardPaths::findExecutable(QStringLiteral("rg"));
    if (s.ripgrep.isEmpty())
        return;
    s.query.text.clear();
    s.query.criteria = {{Attribute::Contents, Op::Contains, QStringLiteral("mine"), {}}};
    EXPECT_EQ(run(s).paths, QStringList{link + QStringLiteral("/deep/mine.txt")});
}

TEST(FileSearchRunner, ASupersededSearchReportsNothing)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    for (int i = 0; i < 300; ++i)
        write(dir->filePath(QStringLiteral("old/old-%1.txt").arg(i)));
    write(dir->filePath(QStringLiteral("new/new.txt")));
    app();
    FileSearchRunner runner;
    QStringList seen;
    int done = 0;
    QObject::connect(&runner, &FileSearchRunner::found, &runner, [&](const QStringList &p) { seen += p; });
    QObject::connect(&runner, &FileSearchRunner::done, &runner, [&](int, int) { ++done; });
    FileSearch::Settings first;
    first.query.folder = QUrl::fromLocalFile(dir->filePath(QStringLiteral("old")));
    runner.start(first);
    FileSearch::Settings second;
    second.query.folder = QUrl::fromLocalFile(dir->filePath(QStringLiteral("new")));
    runner.start(second);
    QElapsedTimer clock;
    clock.start();
    while (done == 0 && clock.elapsed() < 10000)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    // Let any late batch of the first search arrive: none may pass.
    for (int i = 0; i < 10; ++i)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    EXPECT_EQ(done, 1);
    EXPECT_EQ(seen, QStringList{dir->filePath(QStringLiteral("new/new.txt"))});
}

TEST(FileSearchRunner, SupersedingASearchNeverWaitsForIt)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    // An index program that never answers: the search is inside it (it notices a cancel at its next poll, up to 50 ms).
    const QString stuck = dir->filePath(QStringLiteral("localsearch"));
    {
        QFile f(stuck);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(("#!/bin/sh\ntouch '" + dir->filePath(QStringLiteral("started")) + "'\nexec sleep 30\n").toUtf8());
    }
    QFile::setPermissions(stuck, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    write(dir->filePath(QStringLiteral("new/new.txt")));
    app();
    FileSearchRunner runner;
    QStringList seen;
    int done = 0;
    QObject::connect(&runner, &FileSearchRunner::found, &runner, [&](const QStringList &p) { seen += p; });
    QObject::connect(&runner, &FileSearchRunner::done, &runner, [&](int, int) { ++done; });
    qint64 total = 0;
    for (int i = 0; i < 8; ++i) {
        QFile::remove(dir->filePath(QStringLiteral("started")));
        FileSearch::Settings slow;
        slow.query.text = QStringLiteral("anything");
        slow.root = dir->path();
        slow.localsearch = stuck;
        runner.start(slow);
        QElapsedTimer wait;
        wait.start();
        while (!QFile::exists(dir->filePath(QStringLiteral("started"))) && wait.elapsed() < 5000)
            QCoreApplication::processEvents(QEventLoop::AllEvents, 5);
        ASSERT_TRUE(QFile::exists(dir->filePath(QStringLiteral("started")))) << "the search is inside the program";
        QElapsedTimer clock;
        clock.start();
        runner.stop();
        total += clock.elapsed();
    }
    // The GUI thread never waits for the old search (it used to wait up to 200 ms each time).
    EXPECT_LT(total, 60) << "eight stops";
    FileSearch::Settings second;
    second.query.folder = QUrl::fromLocalFile(dir->filePath(QStringLiteral("new")));
    runner.start(second);
    QElapsedTimer clock;
    clock.start();
    while (done == 0 && clock.elapsed() < 10000)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    EXPECT_EQ(done, 1);
    EXPECT_EQ(seen, QStringList{dir->filePath(QStringLiteral("new/new.txt"))}) << "nothing of the stopped searches arrives";
}

TEST(SavedSearchStore, SavesReplacesListsAndRemoves)
{
    QString why;
    auto dir = sandbox(&why);
    if (!dir)
        GTEST_SKIP() << why.toStdString();
    app();
    // A search that is removed goes to the Trash: this one is the test's own, never the user's.
    const QByteArray dataHome = qgetenv("XDG_DATA_HOME");
    const QString trash = dir->filePath(QStringLiteral("xdg-data"));
    QDir().mkpath(trash); // Qt's trash needs the data home to exist (it always does for the user)
    qputenv("XDG_DATA_HOME", trash.toLocal8Bit());
    struct Restore {
        QByteArray value;
        ~Restore()
        {
            if (value.isNull())
                qunsetenv("XDG_DATA_HOME");
            else
                qputenv("XDG_DATA_HOME", value);
        }
    } restore{dataHome};
    const QString folder = dir->filePath(QStringLiteral("saved-searches"));
    SavedSearches store(folder);
    EXPECT_TRUE(store.entries().isEmpty()) << "no folder yet";
    Saved a;
    a.name = QStringLiteral("Invoices");
    a.query.text = QStringLiteral("invoice");
    EXPECT_EQ(store.save(a), QString());
    ASSERT_EQ(store.entries().size(), 1);
    EXPECT_EQ(store.entries().first().file, QStringLiteral("Invoices.json"));
    const QFileDevice::Permissions perms = QFile::permissions(folder + QStringLiteral("/Invoices.json"));
    EXPECT_EQ(perms & (QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner), QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    EXPECT_EQ(perms & 0x0077, 0) << "0600: nothing for the group or others";
    // The same name again replaces it.
    a.query.text = QStringLiteral("facture");
    a.sidebar = true;
    EXPECT_EQ(store.save(a), QString());
    ASSERT_EQ(store.entries().size(), 1);
    EXPECT_EQ(store.entries().first().saved.query.text, QStringLiteral("facture"));
    EXPECT_TRUE(store.entries().first().saved.sidebar);
    // Another search whose file name would be taken by a file that is not a search of that name.
    write(folder + QStringLiteral("/Big.json"), "not json");
    Saved b;
    b.name = QStringLiteral("Big");
    EXPECT_EQ(store.save(b), QString());
    QStringList files;
    for (const auto &e : store.entries())
        files << e.file;
    EXPECT_EQ(files, (QStringList{QStringLiteral("Big 2.json"), QStringLiteral("Invoices.json")})) << "the unreadable file stays and is not listed";
    EXPECT_TRUE(QFile::exists(folder + QStringLiteral("/Big.json")));
    EXPECT_TRUE(store.setSidebar(QStringLiteral("Big 2.json"), true));
    EXPECT_FALSE(store.remove(QStringLiteral("Big.json"))) << "only a listed search is removed";
    EXPECT_FALSE(store.remove(QStringLiteral("../Invoices.json")));
    EXPECT_TRUE(store.remove(QStringLiteral("Invoices.json")));
    EXPECT_FALSE(QFile::exists(folder + QStringLiteral("/Invoices.json")));
    EXPECT_TRUE(QFile::exists(trash + QStringLiteral("/Trash/files/Invoices.json"))) << "in the Trash, not deleted";
    EXPECT_TRUE(QFile::exists(trash + QStringLiteral("/Trash/info/Invoices.json.trashinfo"))) << "Put Back knows where it came from";
    ASSERT_EQ(store.entries().size(), 1);
    EXPECT_EQ(store.entries().first().saved.name, QStringLiteral("Big"));
    EXPECT_NE(store.save(Saved{}), QString()) << "a nameless search";
}
