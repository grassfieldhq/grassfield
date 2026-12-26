#pragma once

#include <QAbstractListModel>
#include <QHash>
#include <QSet>
#include <QUrl>

#include <KFileItem>

#include <functional>
#include <memory>
#include <vector>

class KDirLister;

// The rows a FolderModel sorts and filters: one flat list, in no order. The items of the listed folder, the matches of a search,
// and, under the folders expanded in place (docs/specs/files.md F4), the items those hold: a row knows the expanded folder it is
// in (its Branch), so the order can keep it under that folder (FolderModel::lessThan). It reads nothing: KDirLister and the
// searches feed it.
class ListingModel : public QAbstractListModel
{
    Q_OBJECT

public:
    // A folder expanded in place.
    struct Branch {
        KFileItem folder;
        Branch *parent = nullptr; // the expanded folder this one is in; null: the listed folder
        int depth = 1; // of the rows inside
        bool busy = true; // listed for the first time
        KDirLister *lister = nullptr; // the caller's (FolderModel)
    };

    explicit ListingModel(QObject *parent = nullptr);
    ~ListingModel() override;

    int rowCount(const QModelIndex &parent = QModelIndex()) const override { return parent.isValid() ? 0 : int(m_rows.size()); }
    QVariant data(const QModelIndex &index, int role) const override;

    KFileItem item(int row) const { return row >= 0 && row < m_rows.size() ? m_rows.at(row).item : KFileItem(); }
    int rowOf(const QUrl &url) const;

    // Items already listed are left as they are. `branch`: the expanded folder that holds them. `ready`: called once the rows can be
    // read here, before anyone is told of them.
    void append(const KFileItemList &items, Branch *branch = nullptr, const std::function<void()> &ready = {});
    void remove(const QList<QUrl> &urls);
    // The item at `url` is now `item` (its address may have changed).
    void replace(const QUrl &url, const KFileItem &item) { replace({{url, item}}); }
    void replace(const QList<std::pair<QUrl, KFileItem>> &changes);
    // Every row goes, the expanded folders with them.
    void clear();
    void touch(const QUrl &url, const QList<int> &roles);

    bool branched() const { return !m_branches.empty(); }
    Branch *branchAt(const QUrl &folder) const { return m_branchOf.value(folder); }
    Branch *branchHolding(int row) const { return row >= 0 && row < m_rows.size() ? m_rows.at(row).branch : nullptr; }
    QList<Branch *> branches() const;
    Branch *expand(int row);
    // Rows of `branch` and of the folders expanded inside it, and what those are.
    QList<QUrl> inside(const Branch *branch) const;
    // Whether `branch` is `outer` or expanded somewhere inside it.
    static bool within(const Branch *branch, const Branch *outer);
    // The rows inside go; so do the branches expanded there.
    void collapse(Branch *branch);

    // Two rows to sort: -1 when the first is a folder that holds the second, 1 the other way round, else 0 and the two rows to
    // compare: themselves, or the folders side by side that hold them.
    int kinship(int left, int right, int *a, int *b) const;
    // The row of the listed folder itself that holds `row` (`row` when nothing is expanded over it).
    int topmost(int row) const;

private:
    struct Row {
        KFileItem item;
        Branch *branch = nullptr;
    };
    void removeRows(QList<int> rows);

    QList<Row> m_rows;
    // url -> row, made again when it is asked for after a removal.
    mutable QHash<QUrl, int> m_index;
    mutable bool m_indexed = true;
    std::vector<std::unique_ptr<Branch>> m_branches;
    QHash<QUrl, Branch *> m_branchOf;
};
