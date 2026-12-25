#include "trashage.h"

#include <KIO/DeleteJob>
#include <KIO/ListJob>
#include <KIO/UDSEntry>

#include <memory>

TrashAge::TrashAge(QObject *parent)
    : TrashAge(Options(), parent)
{
}

TrashAge::TrashAge(const Options &options, QObject *parent)
    : QObject(parent)
    , m_options(options)
{
    m_first.setSingleShot(true);
    m_first.setInterval(m_options.firstMs);
    m_tick.setTimerType(Qt::VeryCoarseTimer);
    m_tick.setInterval(m_options.tickMs);
    const auto today = [this] {
        if (m_last != m_options.now().date())
            run();
    };
    connect(&m_first, &QTimer::timeout, this, today);
    connect(&m_tick, &QTimer::timeout, this, today);
}

bool TrashAge::due(const QDateTime &deleted, const QDateTime &now)
{
    return deleted.isValid() && deleted.addDays(kDays) < now;
}

void TrashAge::start(const QDate &last)
{
    m_last = last;
    m_on = true;
    m_first.start();
    m_tick.start();
}

void TrashAge::stop()
{
    m_on = false;
    m_first.stop();
    m_tick.stop();
    m_items.clear(); // what is left of a run under way stays in the Trash
}

void TrashAge::look(std::function<void(const std::optional<QList<QUrl>> &items)> then)
{
    KIO::ListJob *job = KIO::listDir(QUrl(QStringLiteral("trash:/")), KIO::HideProgressInfo, KIO::ListJob::ListFlag::IncludeHidden);
    job->setUiDelegate(nullptr); // nobody asked for this now: no dialog
    auto found = std::make_shared<QList<QUrl>>();
    connect(job, &KIO::ListJob::entries, this, [this, found](KIO::Job *, const KIO::UDSEntryList &entries) {
        const QDateTime now = m_options.now();
        for (const KIO::UDSEntry &entry : entries) {
            const QString name = entry.stringValue(KIO::UDSEntry::UDS_NAME);
            // kio_trash's own fields: the path the item had, then the day it was deleted.
            if (name.isEmpty() || name == QLatin1String(".") || name == QLatin1String("..")
                || !due(QDateTime::fromString(entry.stringValue(KIO::UDSEntry::UDS_EXTRA + 1), Qt::ISODate), now))
                continue;
            QUrl item(entry.stringValue(KIO::UDSEntry::UDS_URL));
            if (item.scheme() != QLatin1String("trash")) {
                item = QUrl(QStringLiteral("trash:/"));
                item.setPath(QLatin1Char('/') + name);
            }
            if (!m_options.only || m_options.only(item))
                found->append(item);
        }
    });
    connect(job, &KJob::result, this, [found, then = std::move(then)](KJob *done) { then(done->error() ? std::nullopt : std::optional(*found)); });
}

void TrashAge::run()
{
    if (m_running)
        return;
    m_running = true;
    look([this](const std::optional<QList<QUrl>> &items) {
        if (!items) {
            m_running = false; // the next hour
            return;
        }
        m_items = m_on ? *items : QList<QUrl>();
        m_deleted = 0;
        m_kept = 0;
        m_why.clear();
        next();
    });
}

// One at a time: an item that cannot be deleted keeps no other.
void TrashAge::next()
{
    if (m_items.isEmpty()) {
        m_running = false;
        if (!m_on)
            return;
        m_last = m_options.now().date();
        emit done(m_deleted, m_kept, m_why);
        return;
    }
    KIO::DeleteJob *job = KIO::del(m_items.takeFirst(), KIO::HideProgressInfo);
    job->setUiDelegate(nullptr);
    connect(job, &KJob::result, this, [this](KJob *finished) {
        if (finished->error()) {
            if (m_kept++ == 0)
                m_why = finished->errorString();
        } else {
            ++m_deleted;
        }
        next();
    });
}
