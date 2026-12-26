// Unit tests for apps/files/src/comparelogic.{h,cpp} (gtest): what differs between two folders (docs/specs/files.md, "Comparing two
// folders"; E3.8). Built and run by scripts/dev/test.sh. The files are made only under GRASSFIELD_TEST_TMP; those tests skip without it.
#include "comparelogic.h"

#include <QDir>
#include <QFile>
#include <QTemporaryDir>

#include <gtest/gtest.h>

#include <memory>

using namespace CompareLogic;

namespace
{
Item file(qint64 size, qint64 modified)
{
    return {false, {}, size, modified};
}
const Item kFolder{true, {}, -1, 100};

const char *const kStates[] = {"same", "only left", "only right", "newer left", "newer right", "other", "kinds", "unread"};

// "path: state" for each row.
QStringList said(const QList<Row> &rows)
{
    QStringList out;
    for (const Row &row : rows)
        out << row.path + QStringLiteral(": ") + QLatin1String(kStates[int(row.state)]) + (row.holds > 0 ? QStringLiteral(" (%1, %2)").arg(row.holds).arg(row.weight) : QString());
    return out;
}
} // namespace

TEST(CompareLogic, EachDifferenceIsSaid)
{
    const Tree left{{"a", kFolder}, {"a/same", file(3, 100)}, {"a/later", file(4, 500)}, {"a/earlier", file(4, 100)}, {"a/size", file(5, 100)}, {"a/here", file(1, 1)}, {"kind", kFolder}, {"kind/in", file(1, 1)}};
    const Tree right{{"a", kFolder}, {"a/same", file(3, 102)}, {"a/later", file(3, 100)}, {"a/earlier", file(4, 500)}, {"a/size", file(6, 101)}, {"a/there", file(1, 1)}, {"kind", file(1, 1)}};
    EXPECT_EQ(said(compare(left, right)), (QStringList{"a/earlier: newer right", "a/here: only left", "a/later: newer left", "a/same: same", "a/size: other", "a/there: only right", "kind: kinds (1, 1)"}));
}

TEST(CompareLogic, AFolderOnlyOneHasIsOneRowForAllItHolds)
{
    const Tree left{{"new", kFolder}, {"new/1.jpg", file(10, 1)}, {"new/deep", kFolder}, {"new/deep/2.jpg", file(20, 1)}, {"new 2.txt", file(1, 1)}, {"empty", kFolder}};
    EXPECT_EQ(said(compare(left, {})), (QStringList{"empty: only left", "new: only left (3, 30)", "new 2.txt: only left"}));
    EXPECT_EQ(said(compare({}, left)), (QStringList{"empty: only right", "new: only right (3, 30)", "new 2.txt: only right"}));
}

TEST(CompareLogic, TheOrderIsTheOneOfAList)
{
    const Tree left{{"Photo 10", file(1, 1)}, {"photo 2", file(1, 1)}, {"Photo 2 bis", file(1, 1)}, {"b", kFolder}, {"b/z", file(1, 1)}, {"b.txt", file(1, 1)}, {"B", file(1, 1)}, {"b/a", file(1, 1)}};
    Tree right = left;
    for (auto it = right.begin(); it != right.end(); ++it)
        it->size = 2;
    QStringList paths;
    for (const Row &row : compare(left, right))
        paths << row.path;
    EXPECT_EQ(paths, (QStringList{"B", "b/a", "b/z", "b.txt", "photo 2", "Photo 2 bis", "Photo 10"}));
}

// What a folder that can't be listed holds is not known: it is never "not there", or a synchronisation would remove it from the other.
TEST(CompareLogic, NothingIsSaidOfWhatCantBeRead)
{
    const Tree left{{"a", kFolder}, {"locked", kFolder}, {"new", kFolder}, {"new/locked", kFolder}, {"new/x", file(1, 1)}};
    const Tree right{{"a", kFolder}, {"locked", kFolder}, {"locked/x", file(1, 1)}, {"locked/y", file(1, 1)}};
    EXPECT_EQ(said(compare(left, right, {"locked", "new/locked"}, {"gone"})), (QStringList{"gone: unread", "locked: unread", "new: only left (2, 1)"}));
}

// "é" is one letter, or an e and an accent: a disk written elsewhere has the other form. The same item, said once, each with its own path.
TEST(CompareLogic, ANameInAnotherUnicodeFormIsTheSameOne)
{
    const QString one = QStringLiteral("été").normalized(QString::NormalizationForm_C);
    const QString two = one.normalized(QString::NormalizationForm_D);
    ASSERT_NE(one, two);
    const Tree left{{one, kFolder}, {one + "/a", file(3, 100)}, {one + "/b", file(3, 100)}, {one + "/locked", kFolder}};
    const Tree right{{two, kFolder}, {two + "/a", file(3, 100)}, {two + "/b", file(4, 900)}, {two + "/locked", kFolder}};
    const QList<Row> rows = compare(left, right, {}, {two + "/locked"});
    EXPECT_EQ(said(rows), (QStringList{one + "/a: same", one + "/b: newer right", one + "/locked: unread"}));
    EXPECT_EQ(rows.at(1).otherPath, two + "/b");
    // Both in one folder: they are two items, and the one with the very name is the same.
    EXPECT_EQ(said(compare({{one, file(3, 1)}, {two, file(4, 1)}}, {{one, file(3, 1)}})), (QStringList{two + ": only left", one + ": same"}));
}

// What only one of them has, in a folder the two spell differently: where it would go is spelt as there.
TEST(CompareLogic, AnItemGoesInTheFolderAsItIsSpeltThere)
{
    const QString one = QStringLiteral("été").normalized(QString::NormalizationForm_C);
    const QString two = one.normalized(QString::NormalizationForm_D);
    const Tree left{{one, kFolder}, {one + "/in", kFolder}, {one + "/in/here", file(3, 100)}};
    const Tree right{{two, kFolder}, {two + "/in", kFolder}, {two + "/in/there", kFolder}, {two + "/in/there/x", file(5, 1)}, {"alone", file(1, 1)}};
    const QList<Row> rows = compare(left, right);
    ASSERT_EQ(said(rows), (QStringList{"alone: only right", one + "/in/here: only left", one + "/in/there: only right (1, 5)"}));
    EXPECT_EQ(rows.at(0).otherPath, QString());
    EXPECT_EQ(rows.at(1).otherPath, two + "/in/here");
    EXPECT_EQ(rows.at(2).otherPath, two + "/in/there");
    const Plan both = plan(rows, {Take::Right, Take::Left, Take::Right});
    ASSERT_EQ(both.right.copies.size(), 1);
    EXPECT_EQ(both.right.copies.at(0).into, two + "/in");
    EXPECT_EQ(both.right.copies.at(0).added, QStringList{one + "/in/here"});
    ASSERT_EQ(both.left.copies.size(), 2);
    EXPECT_EQ(both.left.copies.at(1).into, one + "/in");
    EXPECT_EQ(both.left.copies.at(1).added, QStringList{two + "/in/there"});
}

TEST(CompareLogic, WhatIsProposed)
{
    const auto all = [](Aim aim, bool removes) {
        QString out;
        for (const State state : {State::Same, State::OnlyLeft, State::OnlyRight, State::NewerLeft, State::NewerRight, State::Other, State::Kinds, State::Unread})
            out += QLatin1Char("-LR"[int(proposed(state, aim, removes))]);
        return out;
    };
    EXPECT_EQ(all(Aim::Compare, true), QStringLiteral("--------"));
    EXPECT_EQ(all(Aim::Both, true), QStringLiteral("-LRLR---")) << "nothing is removed, nothing is guessed";
    EXPECT_EQ(all(Aim::LikeLeft, false), QStringLiteral("-L-LLLL-"));
    EXPECT_EQ(all(Aim::LikeLeft, true), QStringLiteral("-LLLLLL-"));
    EXPECT_EQ(all(Aim::LikeRight, false), QStringLiteral("--RRRRR-"));
    EXPECT_EQ(all(Aim::LikeRight, true), QStringLiteral("-RRRRRR-"));
}

TEST(CompareLogic, ThePlanIsByFolder)
{
    const Item link{false, "there", 5, 1};
    const Tree left{{"a", kFolder}, {"a/new", kFolder}, {"a/new/1", file(10, 1)}, {"a/later", file(4, 500)}, {"a/earlier", file(4, 100)}, {"top", file(7, 1)}, {"kind", kFolder}, {"kind/in", file(1, 1)}, {"link", link}, {"locked", kFolder}};
    const Tree right{{"a", kFolder}, {"a/later", file(3, 100)}, {"a/earlier", file(6, 500)}, {"extra", file(1, 1)}, {"kind", file(1, 1)}, {"link", {false, "elsewhere", 9, 1}}, {"locked", kFolder}};
    const QList<Row> rows = compare(left, right, {}, {"locked"});
    QList<Take> takes;
    for (const Row &row : rows)
        takes << proposed(row.state, Aim::LikeLeft, true);
    const Plan p = plan(rows, takes);
    EXPECT_TRUE(p.left.empty());
    ASSERT_EQ(p.right.copies.size(), 2);
    const Change::Copies &a = p.right.copies.at(0);
    EXPECT_EQ(a.into, QStringLiteral("a"));
    EXPECT_EQ(a.added, QStringList{"a/new"});
    EXPECT_EQ(a.replacing, (QStringList{"a/earlier", "a/later"}));
    EXPECT_EQ(a.over, (QList<bool>{true, true}));
    const Change::Copies &top = p.right.copies.at(1);
    EXPECT_EQ(top.into, QString());
    EXPECT_EQ(top.added, QStringList{"top"});
    EXPECT_EQ(top.replacing, (QStringList{"kind", "link"}));
    EXPECT_EQ(top.over, (QList<bool>{false, false})) << "a folder in the place of a file, a link: the other one goes first";
    EXPECT_EQ(p.right.removed, QStringList{"extra"});
    EXPECT_EQ(p.right.added, 2);
    EXPECT_EQ(p.right.replaced, 4);
    EXPECT_EQ(p.right.newer, 1);
    EXPECT_EQ(p.right.bytes, 10 + 4 + 4 + 7 + 1 + 5);
    // The person's own decision for one row, the other way: "extra" comes to the left folder.
    takes.fill(Take::Nothing);
    takes[2] = Take::Right;
    ASSERT_EQ(rows.at(2).path, QStringLiteral("a/new"));
    EXPECT_EQ(plan(rows, takes).left.removed, QStringList{"a/new"});
}

TEST(CompareLogic, ALinkIsWhereItPoints)
{
    const Item one{false, "../there", 4, 1};
    const Item other{false, "/elsewhere", 4, 900};
    EXPECT_EQ(said(compare({{"l", one}, {"m", one}, {"n", one}}, {{"l", {false, "../there", 9, 700}}, {"m", other}, {"n", file(4, 1)}})), (QStringList{"l: same", "m: other", "n: kinds"}));
}

TEST(CompareLogic, ADateThatIsNotKnownSaysNothing)
{
    EXPECT_EQ(said(compare({{"a", file(3, -1)}, {"b", file(3, -1)}}, {{"a", file(3, 100)}, {"b", file(4, 100)}})), (QStringList{"a: same", "b: other"}));
}

TEST(CompareLogic, FilesOfOneSizeAreRead)
{
    QList<Row> rows = compare({{"a", file(3, 1)}, {"b", file(3, 900)}, {"c", file(3, 1)}, {"empty", file(0, 1)}, {"only", file(3, 1)}}, {{"a", file(3, 1)}, {"b", file(3, 1)}, {"c", file(4, 1)}, {"empty", file(0, 900)}});
    ASSERT_EQ(said(rows), (QStringList{"a: same", "b: newer left", "c: other", "empty: newer right", "only: only left"}));
    EXPECT_EQ(toRead(rows), (QList<int>{0, 1}));
    settle(rows[0], false);
    settle(rows[1], true);
    EXPECT_EQ(said(rows).mid(0, 2), (QStringList{"a: other", "b: same"}));
    settle(rows[3], false);
    EXPECT_EQ(rows.at(3).state, State::NewerRight) << "the dates still say which one is newer";
}

TEST(CompareLogic, SameContents)
{
    const QByteArray base = qgetenv("GRASSFIELD_TEST_TMP");
    if (base.isEmpty())
        GTEST_SKIP() << "GRASSFIELD_TEST_TMP is not set";
    QDir().mkpath(QFile::decodeName(base));
    QTemporaryDir dir(QFile::decodeName(base) + QStringLiteral("/compare-XXXXXX"));
    const auto put = [&dir](const QString &name, const QByteArray &text) {
        QFile f(dir.filePath(name));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(text);
    };
    QByteArray big(700 * 1024, 'a');
    put("a", big);
    put("b", big);
    big[600 * 1024] = 'b';
    put("c", big);
    put("d", big.left(256 * 1024));
    put("e", QByteArray(256 * 1024, 'a'));
    std::atomic_bool stop = false;
    qint64 read = 0;
    EXPECT_TRUE(sameContents(dir.filePath("a"), dir.filePath("b"), stop, [&read](qint64 n) { read += n; }));
    EXPECT_EQ(read, 700 * 1024);
    EXPECT_FALSE(sameContents(dir.filePath("a"), dir.filePath("c"), stop));
    EXPECT_TRUE(sameContents(dir.filePath("d"), dir.filePath("e"), stop));
    EXPECT_FALSE(sameContents(dir.filePath("a"), dir.filePath("d"), stop));
    EXPECT_FALSE(sameContents(dir.filePath("a"), dir.filePath("nowhere"), stop));
    EXPECT_FALSE(sameContents(dir.path(), dir.path(), stop)) << "no regular file";
    stop = true;
    EXPECT_FALSE(sameContents(dir.filePath("a"), dir.filePath("b"), stop)) << "not known";
}

TEST(CompareLogic, TheTwoFoldersAreToldApart)
{
    using P = std::pair<QString, QString>;
    EXPECT_EQ(names("/home/u/Photos", "/home/u/Films"), P("Photos", "Films"));
    EXPECT_EQ(names("/home/u/Photos", "/media/Disk/Photos"), P("u/Photos", "Disk/Photos"));
    EXPECT_EQ(names("/a/x/Photos", "/b/x/Photos"), P("a/x/Photos", "b/x/Photos"));
    EXPECT_EQ(names("/x/Photos", "/Photos"), P("x/Photos", "Photos"));
    EXPECT_EQ(names("/", "/a"), P("/", "a"));
    EXPECT_EQ(names("/srv", "/srv"), P("/srv", "/srv"));
}
