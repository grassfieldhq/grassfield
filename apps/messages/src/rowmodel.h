// A list of rows, each a map with a "key" of its own (a conversation, a message): replaced as a whole and compared row by row, so
// that a view keeps its place, its selection and its delegates through every answer of the service.
#pragma once

#include <QAbstractListModel>
#include <QVariantMap>

namespace messages {

class RowModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)

public:
    using QAbstractListModel::QAbstractListModel;

    int rowCount(const QModelIndex &parent = {}) const override { return parent.isValid() ? 0 : m_rows.size(); }
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override { return {{Qt::UserRole, "row"}}; }
    int count() const { return m_rows.size(); }

    // `rows`: maps with a unique, non-empty "key".
    void setRows(const QVariantList &rows);
    Q_INVOKABLE QVariantMap at(int index) const { return m_rows.value(index).toMap(); }
    Q_INVOKABLE int indexOf(const QString &key) const;

signals:
    void countChanged();

private:
    QVariantList m_rows;
};

} // namespace messages
