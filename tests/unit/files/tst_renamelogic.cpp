// Rename N Items (RenameLogic): Replace Text, Add Text, Format, and the checks before KIO renames anything.
#include "renamelogic.h"

#include <QElapsedTimer>
#include <QMap>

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
    EXPECT_EQ(check({QStringLiteral("a"), QStringLiteral("b")}, {QStringLiteral("b"), QStringLiteral("x")}, folders, &name), Problem::None)
        << "the name another item leaves is free (inOrder)";
    EXPECT_EQ(check({QStringLiteral("a")}, {QStringLiteral("a/b")}, {QStringLiteral("/d")}), Problem::InvalidName);
    EXPECT_EQ(check({QStringLiteral("a")}, {QString()}, {QStringLiteral("/d")}), Problem::InvalidName);
    EXPECT_EQ(check({QStringLiteral("a")}, {QStringLiteral("a")}, {QStringLiteral("/d")}), Problem::NothingChanges);
}

TEST(RenameItems, EveryItemInTroubleIsMarked)
{
    const QStringList folders(4, QStringLiteral("/d"));
    EXPECT_EQ(problems({QStringLiteral("c"), QStringLiteral("d"), QStringLiteral("c"), QStringLiteral("..")}, folders),
              (QList<Problem>{Problem::Duplicate, Problem::None, Problem::Duplicate, Problem::InvalidName}));
}

TEST(RenameItems, ReplaceInAnyPartAndAnyCase)
{
    Options o;
    o.find = QStringLiteral("img");
    o.replaceWith = QStringLiteral("Trip");
    o.matchCase = false;
    const QStringList names = {QStringLiteral("IMG_1.JPEG"), QStringLiteral("img"), QStringLiteral("a.img")};
    const QList<bool> files(3, false);
    EXPECT_EQ(newNames(names, files, o, kNow), (QStringList{QStringLiteral("Trip_1.JPEG"), QStringLiteral("Trip"), QStringLiteral("a.img")}));
    o.part = Part::Extension;
    EXPECT_EQ(newNames(names, files, o, kNow), (QStringList{QStringLiteral("IMG_1.JPEG"), QStringLiteral("img"), QStringLiteral("a.Trip")})) << "no extension, nothing to change";
    o.part = Part::All;
    EXPECT_EQ(newNames(names, files, o, kNow), (QStringList{QStringLiteral("Trip_1.JPEG"), QStringLiteral("Trip"), QStringLiteral("a.Trip")}));
}

TEST(RenameItems, ReplaceWithARegularExpression)
{
    Options o;
    o.expression = true;
    o.find = QStringLiteral("^(\\d{2})-(\\d{2}) (.*)$");
    o.replaceWith = QStringLiteral("\\3 (\\2.\\1)");
    EXPECT_EQ(newNames({QStringLiteral("24-12 Kribi.txt"), QStringLiteral("Kribi.txt")}, {false, false}, o, kNow),
              (QStringList{QStringLiteral("Kribi (12.24).txt"), QStringLiteral("Kribi.txt")}));
    EXPECT_EQ(expressionError(o), -1);
    // One that isn't complete changes nothing, and says where.
    o.find = QStringLiteral("a(b");
    EXPECT_EQ(expressionError(o), 3);
    EXPECT_EQ(newNames({QStringLiteral("ab")}, {false}, o, kNow), QStringList{QStringLiteral("ab")});
    // Without the box, the same text is only text.
    o.expression = false;
    EXPECT_EQ(expressionError(o), -1);
    EXPECT_EQ(newNames({QStringLiteral("a(b).txt")}, {false}, o, kNow), QStringList{QStringLiteral("\\3 (\\2.\\1)).txt")});
}

TEST(RenameItems, AnExpressionThatNeverEndsIsGivenUp)
{
    Options o;
    o.expression = true;
    o.find = QStringLiteral("(x+x+)+[yz]|w");
    o.replaceWith = QStringLiteral("z");
    QElapsedTimer timer;
    timer.start();
    bool tooLong = false;
    const QStringList names(1000, QString(200, QLatin1Char('x')));
    EXPECT_EQ(newNames(names, QList<bool>(1000, false), o, kNow, {}, &tooLong), names);
    EXPECT_TRUE(tooLong);
    EXPECT_LT(timer.elapsed(), 2000);
    // What it found before it gave up isn't kept.
    const QString half = QLatin1Char('w') + names.first();
    EXPECT_EQ(newNames({half}, {false}, o, kNow, {}, &tooLong), QStringList{half});
    EXPECT_TRUE(tooLong);
    EXPECT_EQ(newNames({QStringLiteral("xxxy")}, {false}, o, kNow, {}, &tooLong), QStringList{QStringLiteral("z")});
    EXPECT_FALSE(tooLong);
}

TEST(RenameItems, ChangeCase)
{
    Options o;
    o.mode = Mode::Case;
    const QStringList names = {QStringLiteral("RAPPORT de l’ÉTÉ 2026.PDF"), QStringLiteral("été-2 noël.txt")};
    const QList<bool> files(2, false);
    EXPECT_EQ(newNames(names, files, o, kNow), (QStringList{QStringLiteral("rapport de l’été 2026.PDF"), QStringLiteral("été-2 noël.txt")}));
    o.letters = Case::Upper;
    EXPECT_EQ(newNames(names, files, o, kNow), (QStringList{QStringLiteral("RAPPORT DE L’ÉTÉ 2026.PDF"), QStringLiteral("ÉTÉ-2 NOËL.txt")}));
    o.letters = Case::Words;
    EXPECT_EQ(newNames(names, files, o, kNow), (QStringList{QStringLiteral("Rapport De L’été 2026.PDF"), QStringLiteral("Été-2 Noël.txt")}));
    o.letters = Case::First;
    EXPECT_EQ(newNames(names, files, o, kNow), (QStringList{QStringLiteral("Rapport de l’été 2026.PDF"), QStringLiteral("Été-2 noël.txt")}));
    o.letters = Case::Lower;
    o.part = Part::Extension;
    EXPECT_EQ(newNames(names, files, o, kNow), (QStringList{QStringLiteral("RAPPORT de l’ÉTÉ 2026.pdf"), QStringLiteral("été-2 noël.txt")}));
}

TEST(RenameItems, TheDateThePictureWasTaken)
{
    Options o;
    o.mode = Mode::Format;
    o.format = Format::NameAndTaken;
    const QDateTime one(QDate(2026, 8, 14), QTime(9, 5, 1)), two(QDate(2025, 1, 2), QTime(23, 59, 59));
    const QStringList names = {QStringLiteral("IMG_1.jpg"), QStringLiteral("IMG_2.JPG"), QStringLiteral("IMG_3.jpg"), QStringLiteral("IMG_4.jpg")};
    EXPECT_EQ(newNames(names, QList<bool>(4, false), o, kNow, {one, one, two, one}),
              (QStringList{QStringLiteral("2026-08-14 09.05.01.jpg"), QStringLiteral("2026-08-14 09.05.01 2.JPG"), QStringLiteral("2025-01-02 23.59.59.jpg"), QStringLiteral("2026-08-14 09.05.01 3.jpg")}))
        << "a burst: the same second gets an index";
    o.customFormat = QStringLiteral("Kribi");
    o.where = Where::BeforeName;
    EXPECT_EQ(newNames({names.first()}, {false}, o, kNow, {one}), QStringList{QStringLiteral("2026-08-14 09.05.01 Kribi.jpg")});
    EXPECT_EQ(newNames({names.first()}, {false}, o, kNow), QStringList{names.first()}) << "not read yet";
}

namespace
{
// Does the renames of inOrder on a set of names, as the disk would: none may be taken.
QStringList renamed(const QStringList &from, const QStringList &to)
{
    QMap<QString, QString> disk; // name -> the item it was
    for (const QString &f : from)
        disk.insert(f, f);
    const auto steps = inOrder(from, to, [](const QString &, int n) { return QStringLiteral(".through%1").arg(n); });
    for (const auto &[a, b] : steps) {
        EXPECT_TRUE(disk.contains(a)) << a.toStdString();
        EXPECT_FALSE(disk.contains(b)) << b.toStdString() << " is taken";
        disk.insert(b, disk.take(a));
    }
    QStringList out;
    for (const QString &f : from)
        out << disk.key(f);
    return out;
}
} // namespace

TEST(RenameItems, ANameAnotherItemLeavesCanBeTaken)
{
    const auto list = [](const char *text) { return QString::fromLatin1(text).split(QLatin1Char(' ')); };
    EXPECT_EQ(renamed(list("1 2 3"), list("2 3 4")), list("2 3 4")) << "a renumbering";
    EXPECT_EQ(renamed(list("a b"), list("b a")), list("b a")) << "an exchange";
    EXPECT_EQ(renamed(list("a b c d e"), list("b c a d f")), list("b c a d f")) << "a round of three, one that stays, one apart";
    EXPECT_EQ(renamed(list("a b c d"), list("b a d c")), list("b a d c")) << "two exchanges";
    // As long as a big folder: no recursion.
    QStringList from, to;
    for (int i = 0; i < 20000; ++i) {
        from << QString::number(i);
        to << QString::number((i + 1) % 20000);
    }
    EXPECT_EQ(renamed(from, to), to);
}
