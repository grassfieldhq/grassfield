#pragma once

#include "glancewire.h"

#include <QHash>
#include <QList>
#include <QObject>
#include <QPointer>
#include <QUrl>
#include <QVariantMap>

class KJob;

// The items a Glance goes through that are not files of this computer's disks: a server's, a phone's, one inside an archive (R-6.13.5,
// ADR-0084). Each has a key, which the Glance knows it by, never its address; the one it shows is copied when the Glance asks (LocalCopy), one at
// a time and kMost bytes at most, and a folder is listed. The copies go with the Glance. tests/unit/files/tst_glancecopies.cpp.
class GlanceCopies : public QObject
{
    Q_OBJECT

public:
    static constexpr qint64 kMost = 64LL * 1000 * 1000;
    // The copies kept while a Glance goes from one item to another: the oldest goes first.
    static constexpr int kHeld = 8;

    explicit GlanceCopies(QObject *parent = nullptr);
    ~GlanceCopies() override;

    // A selection of FolderModel::glanceList with these items by their copy or their key, and what is known of them in `away`. What was on its way
    // for an item that is no longer the current one stops.
    QVariantMap placed(QVariantMap list);
    void get(const QUrl &url);
    // Its copy is opened elsewhere: it stays, as one Files opens itself does (LocalCopy::sweep).
    void keep(const QUrl &url);
    void clear();

signals:
    // More is known of `item`, which went by the place `was`.
    void changed(const grassfield::apps::glancewire::Away &item, const QString &was);

private:
    static QString tooLarge();
    void copy(const QUrl &url);
    void list(const QUrl &url);
    void started(const QUrl &url, KJob *job);
    void failed(const QUrl &url, const QString &why);
    void stop();
    void drop(QUrl url);

    QHash<QUrl, grassfield::apps::glancewire::Away> m_items;
    QList<QUrl> m_held; // those with a copy of ours, the oldest first
    QPointer<KJob> m_job;
    QUrl m_getting;
    int m_last = 0;
};
