#include "undobook.h"

#include "filelogic.h"
#include "kioprompts.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QStorageInfo>

#include <KIO/CopyJob>
#include <KIO/FileUndoManager>
#include <KIO/RestoreJob>

namespace
{
constexpr int kNameLength = 28; // a name in a menu row, its middle left out beyond

bool exists(const QString &path)
{
    return QFileInfo::exists(path) || QFileInfo(path).isSymLink();
}

QString brief(const QUrl &url)
{
    QString name = FileLogic::displayName(url.adjusted(QUrl::StripTrailingSlash).fileName());
    if (name.size() > kNameLength)
        name = name.left(kNameLength / 2) + QChar(0x2026) + name.right(kNameLength / 2 - 1);
    return name;
}
} // namespace

UndoBook::UndoBook(QObject *parent)
    : QObject(parent)
    , m_unrecorded(~quint64(0))
{
    auto *kio = KIO::FileUndoManager::self();
    // KIO gives a command its number as it begins to record its job, and tells no one: it is the one before the next.
    connect(kio, &KIO::FileUndoManager::jobRecordingStarted, this, [this, kio] { m_started = kio->newCommandSerialNumber() - 1; });
}

QString UndoBook::words(Kind kind, const QList<QUrl> &items)
{
    const int n = int(items.size());
    const QString name = items.isEmpty() ? QString() : brief(items.first());
    const bool one = n == 1;
    switch (kind) {
    case Kind::Copy:
        return one ? tr("Copy of “%1”").arg(name) : tr("Copy of %n Items", "", n);
    case Kind::Move:
        return one ? tr("Move of “%1”").arg(name) : tr("Move of %n Items", "", n);
    case Kind::Trash:
        return one ? tr("Move to Trash of “%1”").arg(name) : tr("Move to Trash of %n Items", "", n);
    case Kind::Rename:
        return tr("Rename to “%1”").arg(name);
    case Kind::NewFolder:
        return tr("New Folder “%1”").arg(name);
    case Kind::Link:
        return one ? tr("Link to “%1”").arg(name) : tr("Links to %n Items", "", n);
    case Kind::Duplicate:
        return one ? tr("Duplicate of “%1”").arg(name) : tr("Duplicate of %n Items", "", n);
    case Kind::Compress:
        return tr("Archive “%1”").arg(name);
    case Kind::Expand:
        return tr("Expansion of “%1”").arg(name);
    case Kind::Rotate:
        return one ? tr("Rotation of “%1”").arg(name) : tr("Rotation of %n Pictures", "", n);
    }
    return QString();
}

void UndoBook::describe(KJob *job, Kind kind, const QList<QUrl> &items, const QList<QUrl> &folders)
{
    if (m_started == 0)
        return;
    Command &command = m_commands[m_started];
    command.words = words(kind, items);
    command.folders = folders;
    m_jobs.insert(job, m_started);
    connect(job, &QObject::destroyed, this, [this, job] { m_jobs.remove(job); });
    m_started = 0;
}

QString UndoBook::wordsOf(quint64 serial) const
{
    return m_commands.value(serial).words;
}

QList<QUrl> UndoBook::foldersOf(quint64 serial) const
{
    return m_commands.value(serial).folders;
}

QStringList UndoBook::lostBy(quint64 serial) const
{
    return m_commands.value(serial).lost;
}

void UndoBook::forgetLost(quint64 serial)
{
    m_commands[serial].lost.clear();
}

bool UndoBook::canKeep(const QUrl &url, qint64 size)
{
    if (!url.isLocalFile())
        return false;
    // Kept beside the new one, both take room: a stick too small for the two could no longer have a film replaced.
    const QStorageInfo volume(QFileInfo(url.toLocalFile()).absolutePath());
    return size < 0 || !volume.isValid() || volume.bytesAvailable() > size;
}

UndoBook::Command &UndoBook::commandOf(KJob *job)
{
    auto it = m_jobs.find(job);
    if (it == m_jobs.end()) {
        it = m_jobs.insert(job, --m_unrecorded);
        connect(job, &QObject::destroyed, this, [this, job, serial = it.value()] {
            m_jobs.remove(job);
            m_commands.remove(serial);
        });
    }
    return m_commands[it.value()];
}

void UndoBook::trashNow(const QList<QUrl> &urls, const std::function<void(const QList<Kept> &)> &then)
{
    KIO::CopyJob *job = KIO::trash(urls, KIO::HideProgressInfo);
    job->setUiDelegate(KioDialogs::createDelegate());
    connect(job, &KJob::result, this, [job, urls, then] {
        QList<Kept> kept;
        const KIO::MetaData told = job->metaData();
        for (const QUrl &url : urls) {
            const QString inTrash = told.value(QStringLiteral("trashURL-") + url.path());
            if (!inTrash.isEmpty() && !exists(url.toLocalFile()))
                kept.append({url, QUrl(inTrash)});
        }
        then(kept);
    });
}

void UndoBook::keep(KJob *job, const QUrl &url, const std::function<void(bool)> &then)
{
    trashNow({url}, [this, job = QPointer<KJob>(job), then](const QList<Kept> &kept) {
        if (!job || job->error()) {
            // Stopped meanwhile: nothing takes its place.
            putBack(kept, [](const QStringList &) {});
            return;
        }
        if (kept.isEmpty()) {
            then(false);
            return;
        }
        Command &command = commandOf(job);
        if (command.kept.isEmpty()) {
            // Stopped, or failed: what was taken away for an item that never came goes back.
            connect(job, &KJob::result, this, [this](KJob *job) {
                Command &command = commandOf(job);
                if (!job->error())
                    return;
                QList<Kept> back;
                for (const Kept &k : std::as_const(command.kept)) {
                    if (!exists(k.place.toLocalFile()))
                        back.append(k);
                }
                command.kept.clear();
                putBack(back, [](const QStringList &) {});
            });
        }
        command.kept += kept;
        then(true);
    });
}

void UndoBook::lose(KJob *job, const QUrl &url)
{
    commandOf(job).lost.append(FileLogic::displayName(url.fileName()));
}

void UndoBook::putBack(const QList<Kept> &kept, const std::function<void(const QStringList &)> &then)
{
    QList<QUrl> urls;
    QStringList stayed;
    for (const Kept &k : kept) {
        if (exists(k.place.toLocalFile()))
            stayed << FileLogic::displayName(k.place.fileName());
        else
            urls << k.inTrash;
    }
    if (urls.isEmpty()) {
        then(stayed);
        return;
    }
    KIO::RestoreJob *job = KIO::restoreFromTrash(urls, KIO::HideProgressInfo);
    job->setUiDelegate(KioDialogs::createDelegate());
    connect(job, &KJob::result, this, [job, kept, then, stayed]() mutable {
        for (const Kept &k : kept) {
            const QString name = FileLogic::displayName(k.place.fileName());
            if (job->error() && !exists(k.place.toLocalFile()) && !stayed.contains(name))
                stayed << name;
        }
        then(stayed);
    });
}

void UndoBook::giveBack(quint64 serial, const std::function<void(const QStringList &)> &then)
{
    putBack(m_commands.value(serial).kept, then);
}

void UndoBook::takeAgain(quint64 serial, const std::function<void(bool)> &then)
{
    const QList<Kept> before = m_commands.value(serial).kept;
    QList<QUrl> urls;
    for (const Kept &k : before) {
        if (exists(k.place.toLocalFile()))
            urls << k.place;
    }
    if (urls.isEmpty()) {
        then(true);
        return;
    }
    trashNow(urls, [this, serial, urls, then](const QList<Kept> &kept) {
        m_commands[serial].kept = kept;
        then(kept.size() == urls.size());
    });
}
