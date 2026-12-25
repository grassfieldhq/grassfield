// Large folders (docs/specs/files.md, "Large folders"; plan of the Files audit, E2.8): a folder being read fills the list a few times
// and not at each batch, and the keys a whole sort compares give the order the comparison of two items gives. Over the real
// FolderModel and KIO, in a scratch folder. Part of files-kio-tests.
#include "filelogic.h"
#include "foldermodel.h"

#include <KFileItem>

#include <QCollator>
#include <QCoreApplication>
#include <QDateTime>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QThread>

#include <gtest/gtest.h>

#include <functional>
#include <memory>

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 20000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        QThread::msleep(2);
    }
    return done();
}

class LargeFolder : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(dir.isValid());
        model = std::make_unique<FolderModel>();
        QObject::connect(model.get(), &QAbstractItemModel::rowsInserted, model.get(), [this] { ++fills; });
        QObject::connect(model.get(), &QAbstractItemModel::layoutChanged, model.get(), [this] { ++sorts; });
    }

    void put(const QString &name, int size = 0)
    {
        QFile f(dir.filePath(name));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(QByteArray(size, 'x'));
        // Dates that follow neither the names nor the sizes.
        f.setFileTime(QDateTime(QDate(2024, 1, 1), QTime(8, 0)).addSecs(qint64(qHash(name) % 5000) * 3600), QFileDevice::FileModificationTime);
    }

    // Names a sort can get wrong: numbers, capitals, accents, equal but for the case.
    void putMixed(int count)
    {
        const QStringList words{QStringLiteral("Été"), QStringLiteral("ete"), QStringLiteral("photo"), QStringLiteral("Photo"), QStringLiteral("zèbre"), QStringLiteral("_note"), QStringLiteral("10")};
        for (int i = 0; i < count; ++i)
            put(words.at(i % words.size()) + QLatin1Char(' ') + QString::number(i / 7) + (i % 3 ? QStringLiteral(".txt") : QStringLiteral(".png")), (i * 37) % 50);
    }

    void openFolder(int count)
    {
        model->setUrl(QUrl::fromLocalFile(dir.path()));
        ASSERT_TRUE(waitFor([&] { return model->count() == count && !model->loading(); })) << model->count();
    }

    // The first two rows the comparison of two items would put the other way round, or nothing.
    std::string misplaced(FileLogic::SortKey key, bool descending) const
    {
        QCollator collator(QLocale(QLocale::English, QLocale::UnitedStates));
        collator.setNumericMode(true);
        collator.setCaseSensitivity(Qt::CaseInsensitive);
        const auto entry = [&](int row) {
            const KFileItem item(model->urlAt(row));
            FileLogic::SortEntry e;
            e.name = item.text();
            e.isDir = item.isDir();
            e.size = qint64(item.size());
            e.modified = item.time(KFileItem::ModificationTime);
            return e;
        };
        for (int row = 1; row < model->count(); ++row) {
            if (FileLogic::compareEntries(entry(row - 1), entry(row), key, descending, model->foldersFirst(), collator) > 0)
                return (model->nameAt(row - 1) + QStringLiteral(" before ") + model->nameAt(row)).toStdString();
        }
        return {};
    }

    QTemporaryDir dir;
    std::unique_ptr<FolderModel> model;
    int fills = 0;
    int sorts = 0;
};
} // namespace

TEST_F(LargeFolder, IsShownInAFewTimesNotAtEachBatch)
{
    for (int i = 0; i < 6000; ++i)
        put(QStringLiteral("file %1").arg(i));
    fills = sorts = 0;
    openFolder(6000);
    // KIO hands them over in some thirty batches.
    EXPECT_LE(fills, 5);
    EXPECT_LE(sorts, 5);
    EXPECT_EQ(model->nameAt(0), QStringLiteral("file 0"));
    EXPECT_EQ(model->nameAt(5999), QStringLiteral("file 5999"));
}

TEST_F(LargeFolder, EveryOrderIsTheOneOfTwoItemsCompared)
{
    putMixed(700);
    openFolder(700);
    EXPECT_EQ(misplaced(FileLogic::SortKey::Name, false), "");
    for (const auto key : {FileLogic::SortKey::Size, FileLogic::SortKey::Date, FileLogic::SortKey::Name}) {
        model->setSortKey(int(key));
        EXPECT_EQ(misplaced(key, model->sortDescending()), "") << int(key);
        model->setSortDescending(!model->sortDescending());
        EXPECT_EQ(misplaced(key, model->sortDescending()), "") << int(key) << " the other way";
    }
}

TEST_F(LargeFolder, WhatTheFilterHidComesBackInOrder)
{
    putMixed(700);
    openFolder(700);
    model->setFilterText(QStringLiteral("photo"));
    EXPECT_EQ(model->count(), 200);
    EXPECT_EQ(misplaced(FileLogic::SortKey::Name, false), "");
    model->setFilterText(QStringLiteral("10"));
    EXPECT_GT(model->count(), 100);
    EXPECT_EQ(misplaced(FileLogic::SortKey::Name, false), "");
    model->setFilterText(QString());
    EXPECT_EQ(model->count(), 700);
    EXPECT_EQ(misplaced(FileLogic::SortKey::Name, false), "");
}

TEST_F(LargeFolder, OneFileMoreIsPutInItsPlaceAlone)
{
    putMixed(700);
    openFolder(700);
    fills = sorts = 0;
    put(QStringLiteral("photo 50 bis"));
    ASSERT_TRUE(waitFor([&] { return model->count() == 701; }));
    EXPECT_EQ(fills, 1);
    EXPECT_EQ(sorts, 0) << "the list is not sorted again for one file";
    EXPECT_EQ(misplaced(FileLogic::SortKey::Name, false), "");
}

TEST_F(LargeFolder, ALargeFolderExpandedInPlaceIsPutInOnce)
{
    ASSERT_TRUE(QDir(dir.path()).mkdir(QStringLiteral("Album")));
    for (int i = 0; i < 600; ++i)
        put(QStringLiteral("Album/picture %1").arg(i));
    for (int i = 0; i < 40; ++i)
        put(QStringLiteral("note %1").arg(i));
    model->setExpandable(true);
    openFolder(41);
    fills = sorts = 0;
    model->setExpanded(model->rowForUrl(QUrl::fromLocalFile(dir.filePath(QStringLiteral("Album")))), true);
    ASSERT_TRUE(waitFor([&] { return model->count() == 641; }));
    EXPECT_LE(fills, 3);
    const int album = model->rowForUrl(QUrl::fromLocalFile(dir.filePath(QStringLiteral("Album"))));
    for (int i = 0; i < 600; ++i)
        ASSERT_EQ(model->nameAt(album + 1 + i), QStringLiteral("picture %1").arg(i));
}

TEST_F(LargeFolder, AFolderLeftBeforeItIsReadLeavesNothingBehind)
{
    for (int i = 0; i < 3000; ++i)
        put(QStringLiteral("file %1").arg(i));
    QTemporaryDir other;
    QFile one(other.filePath(QStringLiteral("alone.txt")));
    ASSERT_TRUE(one.open(QIODevice::WriteOnly));
    model->setUrl(QUrl::fromLocalFile(dir.path()));
    QCoreApplication::processEvents(QEventLoop::AllEvents, 15);
    model->setUrl(QUrl::fromLocalFile(other.path()));
    ASSERT_TRUE(waitFor([&] { return model->count() == 1 && !model->loading(); })) << model->count();
    waitFor([] { return false; }, 700);
    EXPECT_EQ(model->count(), 1);
    EXPECT_EQ(model->nameAt(0), QStringLiteral("alone.txt"));
}

// What a Glance goes through (ADR-0084): around one item, the items the window shows on each side, in its order and never more than
// a Glance takes; for a selection, the selection. The keyboard can go to an item without the selection.
TEST_F(LargeFolder, GivesAGlanceWhatIsAroundAnItem)
{
    for (int i = 0; i < 500; ++i)
        put(QStringLiteral("file %1").arg(i));
    openFolder(500);
    model->setSortDescending(true);
    ASSERT_TRUE(waitFor([&] { return model->nameAt(0) == QStringLiteral("file 499"); }));
    EXPECT_TRUE(model->glanceList().isEmpty()) << "nothing selected";
    const auto names = [this] {
        QStringList out;
        const auto urls = model->glanceList().value(QStringLiteral("urls")).value<QList<QUrl>>();
        for (const QUrl &url : urls)
            out << url.fileName();
        return out;
    };
    model->select(250);
    QVariantMap list = model->glanceList();
    EXPECT_FALSE(list.value(QStringLiteral("several")).toBool());
    EXPECT_EQ(names().size(), 200);
    EXPECT_EQ(names().value(list.value(QStringLiteral("current")).toInt()), QStringLiteral("file 249"));
    EXPECT_EQ(names().constFirst(), QStringLiteral("file 349"));
    model->select(499);
    EXPECT_EQ(names().constLast(), QStringLiteral("file 0"));
    EXPECT_EQ(names().size(), 200);
    model->select(3);
    model->select(7, Qt::ControlModifier);
    list = model->glanceList();
    EXPECT_TRUE(list.value(QStringLiteral("several")).toBool());
    EXPECT_EQ(names(), (QStringList{QStringLiteral("file 496"), QStringLiteral("file 492")}));
    EXPECT_EQ(list.value(QStringLiteral("current")).toInt(), 1) << "the one the keyboard is on";
    model->lookAt(model->urlAt(3));
    EXPECT_EQ(model->currentRow(), 3);
    EXPECT_EQ(model->selectedCount(), 2);
    model->lookAt(QUrl(QStringLiteral("file:///nowhere")));
    EXPECT_EQ(model->currentRow(), 3);
    model->selectAll();
    list = model->glanceList();
    EXPECT_EQ(list.value(QStringLiteral("total")).toInt(), 500);
    EXPECT_EQ(names().size(), 200);
}
