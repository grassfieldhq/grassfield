#include "rowmodel.h"

#include <QSet>

namespace messages {

namespace {
QString keyOf(const QVariant &row)
{
    return row.toMap().value(QStringLiteral("key")).toString();
}
} // namespace

QVariant RowModel::data(const QModelIndex &index, int role) const
{
    return role == Qt::UserRole ? m_rows.value(index.row()) : QVariant();
}

int RowModel::indexOf(const QString &key) const
{
    for (int i = 0; i < m_rows.size(); ++i) {
        if (keyOf(m_rows.at(i)) == key)
            return i;
    }
    return -1;
}

void RowModel::setRows(const QVariantList &rows)
{
    const int before = m_rows.size();
    QSet<QString> keys;
    for (const QVariant &row : rows)
        keys.insert(keyOf(row));
    for (int i = m_rows.size() - 1; i >= 0; --i) {
        if (keys.contains(keyOf(m_rows.at(i))))
            continue;
        beginRemoveRows({}, i, i);
        m_rows.removeAt(i);
        endRemoveRows();
    }
    for (int i = 0; i < rows.size(); ++i) {
        const int from = indexOf(keyOf(rows.at(i)));
        if (from < 0) {
            beginInsertRows({}, i, i);
            m_rows.insert(i, rows.at(i));
            endInsertRows();
            continue;
        }
        if (from != i) {
            beginMoveRows({}, from, from, {}, i);
            m_rows.move(from, i);
            endMoveRows();
        }
        if (m_rows.at(i) != rows.at(i)) {
            m_rows[i] = rows.at(i);
            emit dataChanged(index(i), index(i));
        }
    }
    if (m_rows.size() != before)
        emit countChanged();
}

} // namespace messages
