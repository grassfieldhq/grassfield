#include "listingmodel.h"

#include <algorithm>

ListingModel::ListingModel(QObject *parent)
    : QAbstractListModel(parent)
{
}

ListingModel::~ListingModel() = default;

QVariant ListingModel::data(const QModelIndex &index, int role) const
{
    if (role != Qt::DisplayRole || index.row() < 0 || index.row() >= m_rows.size())
        return {};
    return m_rows.at(index.row()).item.text();
}

int ListingModel::rowOf(const QUrl &url) const
{
    if (!m_indexed) {
        m_index.clear();
        m_index.reserve(m_rows.size());
        for (int i = 0; i < m_rows.size(); ++i)
            m_index.insert(m_rows.at(i).item.url(), i);
        m_indexed = true;
    }
    return m_index.value(url, -1);
}

void ListingModel::append(const KFileItemList &items, Branch *branch)
{
    QList<Row> fresh;
    fresh.reserve(items.size());
    QSet<QUrl> twice;
    for (const KFileItem &item : items) {
        const QUrl url = item.url();
        if (rowOf(url) >= 0 || twice.contains(url))
            continue;
        if (items.size() > 1)
            twice.insert(url);
        fresh.append({item, branch});
    }
    if (fresh.isEmpty())
        return;
    const int first = int(m_rows.size());
    beginInsertRows(QModelIndex(), first, first + int(fresh.size()) - 1);
    for (int i = 0; i < fresh.size(); ++i)
        m_index.insert(fresh.at(i).item.url(), first + i);
    m_rows.append(fresh);
    endInsertRows();
}

void ListingModel::remove(const QList<QUrl> &urls)
{
    QList<int> rows;
    rows.reserve(urls.size());
    for (const QUrl &url : urls) {
        const int row = rowOf(url);
        if (row >= 0)
            rows.append(row);
    }
    removeRows(rows);
}

void ListingModel::removeRows(QList<int> rows)
{
    std::sort(rows.begin(), rows.end());
    rows.erase(std::unique(rows.begin(), rows.end()), rows.end());
    // Runs of rows, from the end: the ones before keep their place.
    for (qsizetype i = rows.size() - 1; i >= 0;) {
        const int last = rows.at(i);
        int first = last;
        for (--i; i >= 0 && rows.at(i) == first - 1; --i)
            first = rows.at(i);
        beginRemoveRows(QModelIndex(), first, last);
        if (last == m_rows.size() - 1 && m_indexed) {
            for (int r = first; r <= last; ++r)
                m_index.remove(m_rows.at(r).item.url());
        } else {
            m_indexed = false;
        }
        m_rows.remove(first, last - first + 1);
        endRemoveRows();
    }
}

void ListingModel::replace(const QList<std::pair<QUrl, KFileItem>> &changes)
{
    QList<int> rows;
    for (const auto &[from, item] : changes) {
        const QUrl to = item.url();
        // Renamed over another item: that one is gone.
        if (from != to && rowOf(from) >= 0 && rowOf(to) >= 0)
            remove({to});
        const int row = rowOf(from);
        if (row < 0)
            continue;
        m_rows[row].item = item;
        if (from != to) {
            m_index.remove(from);
            m_index.insert(to, row);
        }
        if (Branch *branch = m_branchOf.value(from)) {
            branch->folder = item;
            if (from != to) {
                m_branchOf.remove(from);
                m_branchOf.insert(to, branch);
            }
        }
        rows.append(row);
    }
    std::sort(rows.begin(), rows.end());
    for (qsizetype i = 0; i < rows.size();) {
        const int first = rows.at(i);
        int last = first;
        for (++i; i < rows.size() && rows.at(i) <= last + 1; ++i)
            last = rows.at(i);
        emit dataChanged(index(first), index(last));
    }
}

void ListingModel::clear()
{
    m_branchOf.clear();
    if (m_rows.isEmpty()) {
        m_branches.clear();
        return;
    }
    beginRemoveRows(QModelIndex(), 0, int(m_rows.size()) - 1);
    m_rows.clear();
    m_index.clear();
    m_indexed = true;
    m_branches.clear();
    endRemoveRows();
}

void ListingModel::touch(const QUrl &url, const QList<int> &roles)
{
    const int row = rowOf(url);
    if (row >= 0)
        emit dataChanged(index(row), index(row), roles);
}

QList<ListingModel::Branch *> ListingModel::branches() const
{
    QList<Branch *> all;
    all.reserve(qsizetype(m_branches.size()));
    for (const auto &branch : m_branches)
        all.append(branch.get());
    return all;
}

ListingModel::Branch *ListingModel::expand(int row)
{
    const QUrl url = item(row).url();
    if (url.isEmpty() || m_branchOf.contains(url))
        return nullptr;
    auto branch = std::make_unique<Branch>();
    branch->folder = m_rows.at(row).item;
    branch->parent = m_rows.at(row).branch;
    branch->depth = branch->parent ? branch->parent->depth + 1 : 1;
    Branch *made = branch.get();
    m_branches.push_back(std::move(branch));
    m_branchOf.insert(url, made);
    return made;
}

bool ListingModel::within(const Branch *branch, const Branch *outer)
{
    for (; branch; branch = branch->parent) {
        if (branch == outer)
            return true;
    }
    return false;
}

QList<QUrl> ListingModel::inside(const Branch *branch) const
{
    QList<QUrl> urls;
    for (const Row &row : m_rows) {
        if (within(row.branch, branch))
            urls.append(row.item.url());
    }
    return urls;
}

void ListingModel::collapse(Branch *branch)
{
    QList<int> rows;
    for (int i = 0; i < m_rows.size(); ++i) {
        if (within(m_rows.at(i).branch, branch))
            rows.append(i);
    }
    removeRows(rows);
    // Now that no row points at them.
    for (auto it = m_branchOf.begin(); it != m_branchOf.end();)
        it = within(it.value(), branch) ? m_branchOf.erase(it) : std::next(it);
    // Kept until the end: `within` reads the parents, which go too.
    std::vector<std::unique_ptr<Branch>> gone;
    for (auto it = m_branches.begin(); it != m_branches.end();) {
        if (within(it->get(), branch)) {
            gone.push_back(std::move(*it));
            it = m_branches.erase(it);
        } else {
            ++it;
        }
    }
}

int ListingModel::kinship(int left, int right, KFileItem *a, KFileItem *b) const
{
    *a = item(left);
    *b = item(right);
    const Branch *l = branchHolding(left);
    const Branch *r = branchHolding(right);
    if (l == r)
        return 0;
    const auto climb = [](const Branch *&at, KFileItem *shown) {
        *shown = at->folder;
        at = at->parent;
    };
    const auto depth = [](const Branch *branch) { return branch ? branch->depth : 0; };
    const bool deeperLeft = depth(l) > depth(r);
    const bool deeperRight = depth(r) > depth(l);
    while (depth(l) > depth(r))
        climb(l, a);
    while (depth(r) > depth(l))
        climb(r, b);
    while (l != r) {
        climb(l, a);
        climb(r, b);
    }
    if (a->url() == b->url())
        return deeperLeft ? 1 : deeperRight ? -1 : 0;
    return 0;
}

KFileItem ListingModel::topmost(int row) const
{
    KFileItem shown = item(row);
    for (const Branch *branch = branchHolding(row); branch; branch = branch->parent)
        shown = branch->folder;
    return shown;
}
