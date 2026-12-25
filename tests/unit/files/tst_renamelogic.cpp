// Rename N Items (RenameLogic): Replace Text, Add Text, Format, and the checks before KIO renames anything.
#include "renamelogic.h"

#include <QElapsedTimer>
#include <QRegularExpression>

#include <gtest/gtest.h>

using namespace RenameLogic;

namespace
{
const QDateTime kNow(QDate(2026, 11, 1), QTime(10, 5, 9));
}

TEST(RenameItems, ReplaceTextInTheNameOnly)
{
    Options o;
    o.mode = Mode::Replace;
    o.find = QStringLiteral("IMG");
    o.replaceWith = QStringLiteral("Trip");
    EXPECT_EQ(newNames({QStringLiteral("IMG_01.jpg"), QStringLiteral("img_02.jpg"), QStringLiteral("IMG IMG")}, {false, false, true}, o, kNow),
              (QStringList{QStringLiteral("Trip_01.jpg"), QStringLiteral("img_02.jpg"), QStringLiteral("Trip Trip")}))
        << "case-sensitive, every occurrence, a folder's whole name";
    o.find = QStringLiteral("jpg");
    EXPECT_EQ(newNames({QStringLiteral("jpg.jpg")}, {false}, o, kNow), QStringList{QStringLiteral("Trip.jpg")}) << "the extension stays";
    o.find.clear();
    EXPECT_EQ(newNames({QStringLiteral("a.txt")}, {false}, o, kNow), QStringList{QStringLiteral("a.txt")});
}

// Match Case (R-6.14.6), off: capitals and small letters are the same, for plain text and for a pattern.
TEST(RenameItems, ReplaceTextWithoutMatchCase)
{
    Options o;
    o.find = QStringLiteral("img");
    o.replaceWith = QStringLiteral("Trip");
    o.matchCase = false;
    const QStringList names = {QStringLiteral("IMG_01.jpg"), QStringLiteral("img_02.jpg")};
    const QStringList trips = {QStringLiteral("Trip_01.jpg"), QStringLiteral("Trip_02.jpg")};
    EXPECT_EQ(newNames(names, {false, false}, o, kNow), trips);
    o.pattern = true;
    EXPECT_EQ(newNames(names, {false, false}, o, kNow), trips);
    o.matchCase = true;
    EXPECT_EQ(newNames(names, {false, false}, o, kNow), (QStringList{QStringLiteral("IMG_01.jpg"), QStringLiteral("Trip_02.jpg")}));
}

TEST(RenameItems, ReplaceAPatternWithItsGroups)
{
    Options o;
    o.pattern = true;
    o.find = QStringLiteral("^(\\w+)_(\\d+)$");
    o.replaceWith = QStringLiteral("\\2 \\1");
    PatternProblem problem;
    EXPECT_EQ(newNames({QStringLiteral("été_07.jpg"), QStringLiteral("no number.jpg"), QStringLiteral("a_1.b_2")}, {false, false, true}, o, kNow, &problem),
              (QStringList{QStringLiteral("07 été.jpg"), QStringLiteral("no number.jpg"), QStringLiteral("a_1.b_2")}))
        << "the name without its extension, letters of every script, a folder's whole name";
    EXPECT_EQ(problem.kind, PatternProblem::Kind::None);

    // Every occurrence; an empty match too (a pattern may only say where).
    o.find = QStringLiteral("(\\d)");
    o.replaceWith = QStringLiteral("<\\1>");
    EXPECT_EQ(newNames({QStringLiteral("a1b2")}, {true}, o, kNow), QStringList{QStringLiteral("a<1>b<2>")});
    o.find = QStringLiteral("^");
    o.replaceWith = QStringLiteral("2026 ");
    EXPECT_EQ(newNames({QStringLiteral("a.txt")}, {false}, o, kNow), QStringList{QStringLiteral("2026 a.txt")});

    // What is no group of the pattern stays as typed; ten groups or more are read with two digits.
    o.find = QStringLiteral("(a)");
    o.replaceWith = QStringLiteral("\\1\\2\\x\\");
    EXPECT_EQ(newNames({QStringLiteral("a")}, {true}, o, kNow), QStringList{QStringLiteral("a\\2\\x\\")});
    o.find = QStringLiteral("(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)");
    o.replaceWith = QStringLiteral("\\10\\1\\11");
    EXPECT_EQ(newNames({QStringLiteral("abcdefghij")}, {true}, o, kNow), QStringList{QStringLiteral("jaa1")});

    // Not a pattern: the same characters are plain text.
    o.pattern = false;
    o.find = QStringLiteral("(1)");
    o.replaceWith = QStringLiteral("\\1");
    EXPECT_EQ(newNames({QStringLiteral("copy (1).txt")}, {false}, o, kNow), QStringList{QStringLiteral("copy \\1.txt")});
}

// The groups are read as Qt's own replacement reads them.
TEST(RenameItems, ThePatternReplacesAsQtDoes)
{
    const QStringList finds = {QStringLiteral("o"), QStringLiteral("(o)(x)?"), QStringLiteral("x*"), QStringLiteral("(?<=f)o"), QStringLiteral("\\b(.)")};
    const QStringList withs = {QString(), QStringLiteral("\\1"), QStringLiteral("[\\2\\1]"), QStringLiteral("\\\\1"), QStringLiteral("\\0")};
    const QString text = QStringLiteral("foo foxx oxo");
    for (const QString &find : finds) {
        for (const QString &with : withs) {
            Options o;
            o.pattern = true;
            o.find = find;
            o.replaceWith = with;
            const QString qt = QString(text).replace(QRegularExpression(find, QRegularExpression::UseUnicodePropertiesOption), with);
            EXPECT_EQ(newNames({text}, {true}, o, kNow), QStringList{qt}) << find.toStdString() << " -> " << with.toStdString();
        }
    }
}

TEST(RenameItems, APatternThatCantBeUsedGivesNoName)
{
    Options o;
    o.pattern = true;
    o.find = QStringLiteral("IMG_(");
    PatternProblem problem;
    EXPECT_TRUE(newNames({QStringLiteral("IMG_01.jpg")}, {false}, o, kNow, &problem).isEmpty());
    EXPECT_EQ(problem.kind, PatternProblem::Kind::Invalid);
    EXPECT_FALSE(problem.reason.isEmpty());
    EXPECT_EQ(problem.offset, 5);

    // The engine stops at its match limit: no name at all, not the names matched before it.
    o.find = QStringLiteral("^(x+)+$");
    const QString hard = QString(200, QLatin1Char('x')) + QLatin1Char('!');
    problem = {};
    EXPECT_TRUE(newNames({QStringLiteral("xx"), hard}, {true, true}, o, kNow, &problem).isEmpty());
    EXPECT_EQ(problem.kind, PatternProblem::Kind::MatchLimit);
    EXPECT_EQ(problem.name, hard);

    // Work that stays under the engine's limit on each name adds up: the names together have a time too (300 of these take seconds).
    o.find = QStringLiteral("(\\w+\\s?)+(\\d+)$");
    QStringList many;
    for (int i = 0; i < 300; ++i)
        many << QStringLiteral("IMG_20240101_%1 (1)").arg(i, 6, 10, QLatin1Char('0'));
    problem = {};
    QElapsedTimer took;
    took.start();
    EXPECT_TRUE(newNames(many, QList<bool>(300, true), o, kNow, &problem).isEmpty());
    EXPECT_EQ(problem.kind, PatternProblem::Kind::MatchLimit);
    EXPECT_LT(took.elapsed(), patternBudgetMs * 4);

    // The pattern counts only in Replace Text.
    o.mode = Mode::Add;
    o.addText = QStringLiteral("!");
    EXPECT_EQ(newNames({QStringLiteral("a")}, {true}, o, kNow, &problem), QStringList{QStringLiteral("a!")});
}

TEST(RenameItems, AddTextBeforeOrAfterTheName)
{
    Options o;
    o.mode = Mode::Add;
    o.addText = QStringLiteral(" (old)");
    EXPECT_EQ(newNames({QStringLiteral("report.pdf"), QStringLiteral("Folder.v2")}, {false, true}, o, kNow),
              (QStringList{QStringLiteral("report (old).pdf"), QStringLiteral("Folder.v2 (old)")}));
    o.where = Where::BeforeName;
    o.addText = QStringLiteral("2026 ");
    EXPECT_EQ(newNames({QStringLiteral(".bashrc")}, {false}, o, kNow), QStringList{QStringLiteral("2026 .bashrc")});
}

TEST(RenameItems, FormatWithIndexCounterOrDate)
{
    Options o;
    o.mode = Mode::Format;
    o.customFormat = QStringLiteral("Photo");
    o.startAt = 3;
    const QStringList names = {QStringLiteral("a.jpg"), QStringLiteral("b.png")};
    EXPECT_EQ(newNames(names, {false, false}, o, kNow), (QStringList{QStringLiteral("Photo 3.jpg"), QStringLiteral("Photo 4.png")}));
    o.format = Format::NameAndCounter;
    o.startAt = 1;
    EXPECT_EQ(newNames(names, {false, false}, o, kNow), (QStringList{QStringLiteral("Photo 00001.jpg"), QStringLiteral("Photo 00002.png")}));
    o.format = Format::NameAndDate;
    EXPECT_EQ(newNames(names, {false, false}, o, kNow),
              (QStringList{QStringLiteral("Photo 2026-11-01 at 10.05.09.jpg"), QStringLiteral("Photo 2026-11-01 at 10.05.09 2.png")}))
        << "the same date: the index after the first";
    o.format = Format::NameAndIndex;
    o.where = Where::BeforeName;
    EXPECT_EQ(newNames({QStringLiteral("x")}, {true}, o, kNow), QStringList{QStringLiteral("1 Photo")});
}

TEST(RenameItems, ChecksBeforeRenaming)
{
    const QStringList folders = {QStringLiteral("/d"), QStringLiteral("/d")};
    QString name;
    EXPECT_EQ(check({QStringLiteral("a"), QStringLiteral("b")}, {QStringLiteral("c"), QStringLiteral("d")}, folders, &name), Problem::None);
    EXPECT_EQ(check({QStringLiteral("a"), QStringLiteral("b")}, {QStringLiteral("c"), QStringLiteral("c")}, folders, &name), Problem::Duplicate);
    EXPECT_EQ(name, QStringLiteral("c"));
    EXPECT_EQ(check({QStringLiteral("a"), QStringLiteral("b")}, {QStringLiteral("c"), QStringLiteral("c")}, {QStringLiteral("/d"), QStringLiteral("/e")}),
              Problem::None) << "the same name in two folders (a search)";
    EXPECT_EQ(check({QStringLiteral("a"), QStringLiteral("b")}, {QStringLiteral("b"), QStringLiteral("x")}, folders, &name), Problem::TakenInBatch);
    EXPECT_EQ(check({QStringLiteral("a")}, {QStringLiteral("a/b")}, {QStringLiteral("/d")}), Problem::InvalidName);
    EXPECT_EQ(check({QStringLiteral("a")}, {QString()}, {QStringLiteral("/d")}), Problem::InvalidName);
    EXPECT_EQ(check({QStringLiteral("a")}, {QStringLiteral("a")}, {QStringLiteral("/d")}), Problem::NothingChanges);
}
