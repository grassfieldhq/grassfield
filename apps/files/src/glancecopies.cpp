#include "glancecopies.h"

#include "filelogic.h"
#include "launchguard.h"
#include "localcopy.h"

#include <KIO/ListJob>
#include <KIO/UDSEntry>

#include <QCollator>
#include <QDateTime>
#include <QFileInfo>
#include <QMimeDatabase>

#include <algorithm>
#include <memory>
#include <utility>

using grassfield::apps::glancewire::Away;

GlanceCopies::GlanceCopies(QObject *parent)
    : QObject(parent)
{
}

GlanceCopies::~GlanceCopies()
{
    clear();
}

QVariantMap GlanceCopies::placed(QVariantMap list)
{
    const auto urls = list.value(QStringLiteral("urls")).value<QList<QUrl>>();
    auto places = list.value(QStringLiteral("places")).value<QList<QUrl>>();
    const QVariantList facts = list.value(QStringLiteral("facts")).toList();
    if (!m_getting.isEmpty() && urls.value(list.value(QStringLiteral("current")).toInt()) != m_getting)
        stop();
    QList<Away> away;
    for (qsizetype i = 0; i < places.size(); ++i) {
        if (places.at(i).isLocalFile())
            continue;
        const QUrl url = urls.value(i);
        const QVariantMap known = facts.value(i).toMap();
        Away fresh;
        fresh.name = known.value(QStringLiteral("name"), url.fileName()).toString();
        fresh.mimeType = known.value(QStringLiteral("mimeType")).toString();
        fresh.folder = known.value(QStringLiteral("folder")).toBool();
        fresh.size = known.value(QStringLiteral("size"), -1).toLongLong();
        if (const QDateTime when = known.value(QStringLiteral("changed")).toDateTime(); when.isValid())
            fresh.changed = FileLogic::formatDate(when, QDateTime::currentDateTime());
        auto it = m_items.find(url);
        if (it == m_items.end()) {
            fresh.key = QStringLiteral("away:%1").arg(++m_last);
            it = m_items.insert(url, fresh);
        } else if (it->size != fresh.size || it->changed != fresh.changed || it->folder != fresh.folder) {
            // Written again since: what was got is of before.
            drop(url);
            const QString was = it->place();
            fresh.key = it->key;
            *it = fresh;
            emit changed(*it, was);
        }
        places[i] = it->path.isEmpty() ? QUrl(it->key) : QUrl::fromLocalFile(it->path);
        away.append(*it);
    }
    list.insert(QStringLiteral("places"), QVariant::fromValue(places));
    list.insert(QStringLiteral("away"), QVariant::fromValue(away));
    return list;
}

QString GlanceCopies::tooLarge()
{
    return tr("Too large for Glance to get a copy of (%1 at most).").arg(FileLogic::formatSize(kMost));
}

void GlanceCopies::get(const QUrl &url)
{
    const auto it = m_items.constFind(url);
    if (it == m_items.constEnd() || it->coming || !it->path.isEmpty() || it->count >= 0)
        return;
    stop();
    if (it->folder)
        list(url);
    else if (it->size > kMost)
        failed(url, tooLarge());
    else
        copy(url);
}

void GlanceCopies::started(const QUrl &url, KJob *job)
{
    m_job = job;
    m_getting = url;
    Away &item = m_items[url];
    item.why.clear();
    item.coming = true;
    item.progress = -1;
    emit changed(item, item.key);
}

void GlanceCopies::copy(const QUrl &url)
{
    auto *job = new LocalCopy(url, this);
    job->setMost(kMost, tooLarge());
    connect(job, &KJob::percentChanged, this, [this, url, job](KJob *, unsigned long percent) {
        if (m_job != job)
            return;
        m_items[url].progress = double(percent) / 100;
        emit changed(m_items[url], m_items[url].key);
    });
    connect(job, &KJob::result, this, [this, url, job] {
        if (m_job != job)
            return;
        if (job->error()) {
            failed(url, job->errorString());
            return;
        }
        m_job = nullptr;
        m_getting.clear();
        Away &item = m_items[url];
        item.coming = false;
        item.path = job->path();
        m_held.append(url);
        emit changed(item, item.key);
        while (m_held.size() > kHeld)
            drop(m_held.constFirst());
    });
    started(url, job);
    job->start();
}

void GlanceCopies::list(const QUrl &url)
{
    KIO::ListJob *job = KIO::listDir(url, KIO::HideProgressInfo);
    job->setUiDelegate(nullptr);
    constexpr qsizetype kMostSorted = 20000; // past these the folder is counted, and its first items are those of what was read
    const auto inside = std::make_shared<QList<Away::Inside>>();
    const auto count = std::make_shared<int>(0);
    connect(job, &KIO::ListJob::entries, this, [inside, count](KIO::Job *, const KIO::UDSEntryList &entries) {
        for (const KIO::UDSEntry &entry : entries) {
            const QString name = entry.stringValue(KIO::UDSEntry::UDS_NAME);
            const QString shown = entry.stringValue(KIO::UDSEntry::UDS_DISPLAY_NAME);
            if (name.startsWith(QLatin1Char('.')))
                continue;
            if (++*count <= kMostSorted)
                inside->append({shown.isEmpty() ? name : shown, entry.stringValue(KIO::UDSEntry::UDS_MIME_TYPE), entry.isDir()});
        }
    });
    connect(job, &KJob::result, this, [this, url, job, inside, count] {
        if (m_job != job)
            return;
        if (job->error()) {
            failed(url, job->errorString());
            return;
        }
        m_job = nullptr;
        m_getting.clear();
        constexpr qsizetype kFirst = 5; // as many as the card of a folder of this computer shows
        QCollator collator;
        collator.setNumericMode(true);
        collator.setCaseSensitivity(Qt::CaseInsensitive);
        const auto before = [&collator](const Away::Inside &a, const Away::Inside &b) { return a.folder != b.folder ? a.folder : collator.compare(a.name, b.name) < 0; };
        const qsizetype shown = qMin(kFirst, inside->size());
        std::partial_sort(inside->begin(), inside->begin() + shown, inside->end(), before);
        Away &item = m_items[url];
        item.coming = false;
        item.count = *count;
        item.first = inside->first(shown);
        for (Away::Inside &one : item.first) {
            if (one.mimeType.isEmpty())
                one.mimeType = QMimeDatabase().mimeTypeForFile(one.name, QMimeDatabase::MatchExtension).name();
        }
        emit changed(item, item.key);
    });
    started(url, job);
}

void GlanceCopies::failed(const QUrl &url, const QString &why)
{
    m_job = nullptr;
    m_getting.clear();
    Away &item = m_items[url];
    item.coming = false;
    item.why = why;
    emit changed(item, item.key);
}

void GlanceCopies::stop()
{
    if (m_getting.isEmpty())
        return;
    const QUrl url = std::exchange(m_getting, QUrl());
    if (KJob *job = std::exchange(m_job, nullptr))
        job->kill();
    Away &item = m_items[url];
    item.coming = false;
    emit changed(item, item.key);
}

void GlanceCopies::drop(QUrl url) // its own: the caller may name it by where it is held
{
    Away &item = m_items[url];
    if (!m_held.removeOne(url))
        return;
    const QString was = std::exchange(item.path, QString());
    LaunchGuard::removeTree(QFileInfo(was).path());
    emit changed(item, was);
}

void GlanceCopies::keep(const QUrl &url)
{
    m_held.removeOne(url);
}

void GlanceCopies::clear()
{
    const QSignalBlocker quiet(this);
    stop();
    while (!m_held.isEmpty())
        drop(m_held.constFirst());
    m_items.clear();
}
