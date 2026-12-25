// Folders expanded in place in the list view (docs/specs/files.md F4; plan of the Files audit, E2.1): what an expanded folder holds
// follows it whatever the order, the changes on disk show there, and what is selected, deleted or renamed goes by address as for any
// row. Over the real FolderModel and KIO, in a scratch folder.
// Part of files-kio-tests.
#include "foldermodel.h"
#include "listingmodel.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QThread>

#include <KDirNotify>

#include <gtest/gtest.h>

#include <functional>
#include <memory>
#include <sys/stat.h>
#include <unistd.h>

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

class ExpandInPlace : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(dir.isValid());
        for (const char *path : {"Album/2024/b.txt", "Album/2024/a.txt", "Album/cover.txt", "Zoo/lion.txt", "note.txt"})
            put(QString::fromLatin1(path));
        model = std::make_unique<FolderModel>();
        model->setExpandable(true);
        model->setUrl(QUrl::fromLocalFile(dir.path()));
        ASSERT_TRUE(shows({"Album", "Zoo", "note.txt"})) << rows();
    }

    void put(const QString &path, int size = 1)
    {
        const QString whole = dir.filePath(path);
        QDir().mkpath(QFileInfo(whole).path());
        QFile f(whole);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(QByteArray(size, 'x'));
    }

    QUrl at(const QString &path) const { return QUrl::fromLocalFile(dir.filePath(path)); }
    int row(const QString &path) const { return model->rowForUrl(at(path)); }

    // The rows as they are read: one dash for each folder over them.
    QStringList list() const
    {
        QStringList out;
        for (int r = 0; r < model->count(); ++r)
            out << QString(model->data(model->index(r, 0), FolderModel::DepthRole).toInt(), QLatin1Char('-')) + model->nameAt(r);
        return out;
    }
    std::string rows() const { return list().join(QStringLiteral(" | ")).toStdString(); }
    bool shows(const QStringList &wanted) const
    {
        return waitFor([&] { return list() == wanted; });
    }
    void expandAlbum()
    {
        model->setExpanded(row(QStringLiteral("Album")), true);
        ASSERT_TRUE(shows({"Album", "-2024", "-cover.txt", "Zoo", "note.txt"})) << rows();
        model->setExpanded(row(QStringLiteral("Album/2024")), true);
        ASSERT_TRUE(shows({"Album", "-2024", "--a.txt", "--b.txt", "-cover.txt", "Zoo", "note.txt"})) << rows();
    }

    QTemporaryDir dir;
    std::unique_ptr<FolderModel> model;
};
} // namespace

TEST_F(ExpandInPlace, AFolderShowsWhatItHoldsUnderIt)
{
    EXPECT_FALSE(model->isExpanded(0));
    expandAlbum();
    EXPECT_TRUE(model->isExpanded(0));
    EXPECT_TRUE(model->data(model->index(0, 0), FolderModel::ExpandedRole).toBool());
    EXPECT_EQ(model->holderRow(0), -1);
    EXPECT_EQ(model->holderRow(1), 0);
    EXPECT_EQ(model->holderRow(3), 1);
    EXPECT_EQ(model->holderRow(4), 0);
    EXPECT_EQ(model->holderRow(99), -1);
    // Closed with the folder expanded inside it: open again, that one is closed.
    model->setExpanded(0, false);
    EXPECT_EQ(list(), (QStringList{"Album", "Zoo", "note.txt"}));
    model->setExpanded(0, true);
    EXPECT_TRUE(shows({"Album", "-2024", "-cover.txt", "Zoo", "note.txt"})) << rows();
    // A file has nothing to show.
    model->setExpanded(row(QStringLiteral("note.txt")), true);
    EXPECT_FALSE(model->isExpanded(row(QStringLiteral("note.txt"))));
}

TEST_F(ExpandInPlace, EveryOrderKeepsWhatAFolderHoldsUnderIt)
{
    put(QStringLiteral("Album/2024/a.txt"), 900);
    expandAlbum();
    model->setSortDescending(true);
    EXPECT_TRUE(shows({"Zoo", "Album", "-2024", "--b.txt", "--a.txt", "-cover.txt", "note.txt"})) << rows();
    model->setFoldersFirst(false);
    EXPECT_TRUE(shows({"Zoo", "note.txt", "Album", "-cover.txt", "-2024", "--b.txt", "--a.txt"})) << rows();
    model->setSortDescending(false);
    for (int key = 0; key < 8; ++key) {
        model->setSortKey(key);
        for (const bool descending : {false, true}) {
            model->setSortDescending(descending);
            const QStringList l = list();
            const auto holds = [&](const QString &path, int count) {
                const int first = row(path);
                for (int r = first + 1; r <= first + count; ++r) {
                    if (!model->urlAt(r).path().startsWith(at(path).path() + QLatin1Char('/')))
                        return false;
                }
                return true;
            };
            EXPECT_TRUE(holds(QStringLiteral("Album"), 4)) << "key " << key << " descending " << descending << ": " << rows();
            EXPECT_TRUE(holds(QStringLiteral("Album/2024"), 2)) << "key " << key << " descending " << descending << ": " << rows();
        }
    }
    // Groups: what a folder holds is in the folder's.
    model->setSortKey(0);
    model->setSortDescending(false);
    model->setGroupBy(2);
    const auto group = [&](const QString &path) { return model->data(model->index(row(path), 0), FolderModel::GroupRole).toString(); };
    EXPECT_EQ(group(QStringLiteral("Album/2024/a.txt")), group(QStringLiteral("Album")));
    EXPECT_NE(group(QStringLiteral("note.txt")), group(QStringLiteral("Album")));
    EXPECT_EQ(model->groups().size(), 2) << "folders and texts, once each: " << rows();
}

TEST_F(ExpandInPlace, ChangesOnDiskShow)
{
    expandAlbum();
    put(QStringLiteral("Album/2024/aa.txt"));
    EXPECT_TRUE(shows({"Album", "-2024", "--a.txt", "--aa.txt", "--b.txt", "-cover.txt", "Zoo", "note.txt"})) << rows();
    ASSERT_TRUE(QFile::remove(dir.filePath(QStringLiteral("Album/2024/a.txt"))));
    EXPECT_TRUE(shows({"Album", "-2024", "--aa.txt", "--b.txt", "-cover.txt", "Zoo", "note.txt"})) << rows();
    ASSERT_TRUE(QDir(dir.filePath(QStringLiteral("Album/2024"))).removeRecursively());
    EXPECT_TRUE(shows({"Album", "-cover.txt", "Zoo", "note.txt"})) << rows();
    ASSERT_TRUE(QDir(dir.filePath(QStringLiteral("Album"))).removeRecursively());
    EXPECT_TRUE(shows({"Zoo", "note.txt"})) << rows();
}

TEST_F(ExpandInPlace, ListedAgainTheFoldersStayExpanded)
{
    expandAlbum();
    model->reload();
    EXPECT_TRUE(shows({"Album", "-2024", "--a.txt", "--b.txt", "-cover.txt", "Zoo", "note.txt"})) << rows();
}

TEST_F(ExpandInPlace, TheSelectionFollows)
{
    expandAlbum();
    model->select(row(QStringLiteral("Album/2024/a.txt")));
    // Out of sight, it is not selected any more: the folder closed over it is.
    model->setExpanded(row(QStringLiteral("Album")), false);
    EXPECT_EQ(model->selectedUrls(), QList<QUrl>{at(QStringLiteral("Album"))});
    EXPECT_EQ(model->currentRow(), 0);
    // A folder and what it holds, selected together, are the folder: a move or a copy takes the items once.
    expandAlbum();
    model->selectAll();
    EXPECT_EQ(model->selectedCount(), 7);
    EXPECT_EQ(model->selectedUrls(), (QList<QUrl>{at(QStringLiteral("Album")), at(QStringLiteral("Zoo")), at(QStringLiteral("note.txt"))}));
    model->selectUrls({at(QStringLiteral("Album/2024")), at(QStringLiteral("Album/2024/b.txt")), at(QStringLiteral("Album/cover.txt"))});
    EXPECT_EQ(model->selectedUrls(), (QList<QUrl>{at(QStringLiteral("Album/2024")), at(QStringLiteral("Album/cover.txt"))}));
}

// A view reads what a row says when the model tells it changed, and only then.
TEST_F(ExpandInPlace, ARenamedItemStaysSelectedInTheView)
{
    expandAlbum();
    QHash<QString, bool> drawn;
    QObject::connect(model.get(), &QAbstractItemModel::dataChanged, model.get(), [&](const QModelIndex &first, const QModelIndex &last, const QList<int> &roles) {
        for (int r = first.row(); r <= last.row() && (roles.isEmpty() || roles.contains(FolderModel::SelectedRole)); ++r)
            drawn.insert(model->nameAt(r), model->isSelected(r));
    });
    for (const auto &[from, to] : {std::pair("note.txt", "letter.txt"), std::pair("Album/2024/a.txt", "Album/2024/c.txt"), std::pair("Album", "Pictures")}) {
        const QString name = QFileInfo(QString::fromLatin1(to)).fileName();
        model->select(row(QString::fromLatin1(from)));
        ASSERT_TRUE(QFile::rename(dir.filePath(QString::fromLatin1(from)), dir.filePath(QString::fromLatin1(to))));
        OrgKdeKDirNotifyInterface::emitFileRenamed(at(QString::fromLatin1(from)), at(QString::fromLatin1(to)));
        EXPECT_TRUE(waitFor([&] { return row(QString::fromLatin1(to)) >= 0; })) << rows();
        EXPECT_EQ(model->selectedUrls(), QList<QUrl>{at(QString::fromLatin1(to))});
        EXPECT_TRUE(drawn.value(name)) << name.toStdString() << " is drawn unselected";
    }
    // A folder renamed while it is expanded stays so, over the new addresses, and so do those inside it.
    EXPECT_TRUE(shows({"Pictures", "-2024", "--b.txt", "--c.txt", "-cover.txt", "Zoo", "letter.txt"})) << rows();
}

TEST_F(ExpandInPlace, TheFilterKeepsTheFoldersOverAMatch)
{
    expandAlbum();
    model->setFilterText(QStringLiteral("b.txt"));
    EXPECT_TRUE(shows({"Album", "-2024", "--b.txt"})) << rows();
    model->setFilterText(QString());
    EXPECT_TRUE(shows({"Album", "-2024", "--a.txt", "--b.txt", "-cover.txt", "Zoo", "note.txt"})) << rows();
}

TEST_F(ExpandInPlace, HiddenItemsShowThereToo)
{
    put(QStringLiteral("Zoo/.cage"));
    model->setExpanded(row(QStringLiteral("Zoo")), true);
    ASSERT_TRUE(shows({"Album", "Zoo", "-lion.txt", "note.txt"})) << rows();
    model->setShowHidden(true);
    EXPECT_TRUE(shows({"Album", "Zoo", "-.cage", "-lion.txt", "note.txt"})) << rows();
}

TEST_F(ExpandInPlace, OnlyWhereTheViewShowsIt)
{
    expandAlbum();
    // Another view: everything closes.
    model->setExpandable(false);
    EXPECT_EQ(list(), (QStringList{"Album", "Zoo", "note.txt"}));
    model->setExpanded(0, true);
    EXPECT_FALSE(model->isExpanded(0));
    // Another folder: nothing of the first stays.
    model->setExpandable(true);
    model->setExpanded(0, true);
    model->setUrl(at(QStringLiteral("Zoo")));
    EXPECT_TRUE(shows({"lion.txt"})) << rows();
    model->setUrl(QUrl::fromLocalFile(dir.path()));
    EXPECT_TRUE(shows({"Album", "Zoo", "note.txt"})) << rows();
    EXPECT_FALSE(model->isExpanded(0));
    // An Open or Save panel answers for one folder.
    model->setChooser({{QStringLiteral("foldersOnly"), true}});
    EXPECT_FALSE(model->expandable());
}

TEST_F(ExpandInPlace, AFolderThatCannotBeReadSaysWhy)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "root reads every folder";
    ASSERT_EQ(::chmod(QFile::encodeName(dir.filePath(QStringLiteral("Zoo"))).constData(), 0), 0);
    QList<std::pair<QString, QString>> failed;
    QObject::connect(model.get(), &FolderModel::expandFailed, model.get(), [&](const QString &name, const QString &sentence) { failed.append({name, sentence}); });
    model->setExpanded(row(QStringLiteral("Zoo")), true);
    EXPECT_TRUE(waitFor([&] { return failed.size() == 1; }));
    EXPECT_FALSE(model->isExpanded(row(QStringLiteral("Zoo"))));
    ASSERT_EQ(failed.size(), 1);
    EXPECT_EQ(failed.at(0).first, QStringLiteral("Zoo"));
    EXPECT_FALSE(failed.at(0).second.isEmpty());
    EXPECT_TRUE(model->error().isEmpty()) << "the folder shown has no error of its own";
    ::chmod(QFile::encodeName(dir.filePath(QStringLiteral("Zoo"))).constData(), 0700);
}

// Two folders the order finds equal, both expanded: what they hold never mixes, and the order holds for every pair of rows.
TEST(ListingModel, KinshipIsAnOrder)
{
    ListingModel rows;
    const auto item = [](const char *path, bool folder) {
        return KFileItem(QUrl::fromLocalFile(QString::fromLatin1(path)), folder ? QStringLiteral("inode/directory") : QStringLiteral("text/plain"), folder ? S_IFDIR : S_IFREG);
    };
    rows.append({item("/r/a", true), item("/r/b", true), item("/r/c", false)});
    ListingModel::Branch *a = rows.expand(0);
    ASSERT_NE(a, nullptr);
    EXPECT_EQ(rows.expand(0), nullptr) << "expanded once";
    rows.append({item("/r/a/x", true), item("/r/a/y", false)}, a);
    ListingModel::Branch *x = rows.expand(rows.rowOf(QUrl::fromLocalFile(QStringLiteral("/r/a/x"))));
    ASSERT_NE(x, nullptr);
    EXPECT_EQ(x->depth, 2);
    rows.append({item("/r/a/x/z", false)}, x);
    KFileItem l;
    KFileItem r;
    const auto kin = [&](const char *left, const char *right) {
        return rows.kinship(rows.rowOf(QUrl::fromLocalFile(QString::fromLatin1(left))), rows.rowOf(QUrl::fromLocalFile(QString::fromLatin1(right))), &l, &r);
    };
    EXPECT_EQ(kin("/r/a", "/r/a/x/z"), -1);
    EXPECT_EQ(kin("/r/a/x/z", "/r/a"), 1);
    EXPECT_EQ(kin("/r/a/x/z", "/r/a/y"), 0);
    EXPECT_EQ(l.url().fileName(), QStringLiteral("x"));
    EXPECT_EQ(r.url().fileName(), QStringLiteral("y"));
    EXPECT_EQ(kin("/r/a/x/z", "/r/b"), 0);
    EXPECT_EQ(l.url().fileName(), QStringLiteral("a"));
    EXPECT_EQ(rows.topmost(rows.rowOf(QUrl::fromLocalFile(QStringLiteral("/r/a/x/z")))).url().fileName(), QStringLiteral("a"));
    EXPECT_EQ(rows.inside(a).size(), 3);
    // Renamed over another item, that one goes; the folder keeps what it is.
    rows.replace(QUrl::fromLocalFile(QStringLiteral("/r/c")), item("/r/b", false));
    EXPECT_EQ(rows.rowCount(), 5);
    rows.collapse(a);
    EXPECT_EQ(rows.rowCount(), 2);
    EXPECT_FALSE(rows.branched());
    EXPECT_EQ(rows.rowOf(QUrl::fromLocalFile(QStringLiteral("/r/b"))), 1);
}
