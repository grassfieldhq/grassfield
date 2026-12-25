#pragma once

#include "glancewire.h"

#include <QHash>
#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QUrl>
#include <QVariantMap>

class QProcess;

// The Glance a window of Files opened (ADR-0084): its process, held for as long as it shows, told what to show as the selection moves,
// and heard when its arrows go to another item. Qt Core only; the paths are of this computer (FilesApp drops the others).
// tests/unit/files/tst_glancelink.cpp.
class GlanceLink : public QObject
{
    Q_OBJECT

public:
    explicit GlanceLink(QObject *parent = nullptr);
    ~GlanceLink() override;

    bool open() const { return m_process != nullptr; }
    // A selection as FolderModel::glanceList gives it: `urls` (the items of the window), `places` (where each lies: a trashed item's
    // file), `current` (the one to show) and `several`.
    static grassfield::apps::glancewire::Items itemsOf(const QVariantMap &list);

    // Starts `command` (a program and its arguments, before the Glance's own) on these items, or shows them in the Glance that is open.
    void show(const QStringList &command, const QVariantMap &list);
    // The selection moved: the Glance shows its item, or only learns what is around the one it shows already.
    void follow(const QVariantMap &list);
    // The Glance ends by itself: its input is closed.
    void close();

signals:
    void openChanged();
    // The Glance went to `url`, an item of the window; `several`: one of a selection, which stays.
    void moved(const QUrl &url, bool several);
    // It did not start, or ended by a crash.
    void failed(bool started);

private:
    void send(grassfield::apps::glancewire::Items items);
    void read();
    void remember(const QVariantMap &list);

    QPointer<QProcess> m_process;
    grassfield::apps::glancewire::Items m_sent; // `look`: the item it shows
    int m_lookSerial = 0;                       // the last message that named one to show
    QHash<QString, QUrl> m_urls;                // the window's item for each path sent
    QByteArray m_heard;
};
