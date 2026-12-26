#include "serverdocuments.h"

#include "kioprompts.h"
#include "searchlogic.h"
#include "serversession.h"
#include "taglogic.h"
#include "workers.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>

#include <KIO/FileCopyJob>
#include <KIO/StatJob>
#include <KIO/TransferJob>
#include <KIO/UDSEntry>
#include <KJobUiDelegate>

#include <algorithm>
#include <sys/stat.h>

namespace
{
constexpr int kIdleLookMs = 20000; // a change the watch of the folder missed
constexpr int kMostRetryMs = 5 * 60 * 1000;
constexpr qint64 kRecordMax = 1024 * 1024;
constexpr int kApprovalMs = 2 * 60 * 1000;
constexpr int kElsewhereLooks = 6; // settle times before a network that is not the document's is told: one may be coming up

void ownFolder(const QString &path)
{
    QDir().mkpath(path);
    QFile::setPermissions(path, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
}
} // namespace

namespace ServerDocuments
{
QString root()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/grassfield/server-documents");
}

QString currentSession()
{
    QFile boot(QStringLiteral("/proc/sys/kernel/random/boot_id"));
    const QString id = boot.open(QIODevice::ReadOnly) ? QString::fromLatin1(boot.readAll()).trimmed() : QString();
    return id + QLatin1Char('.') + qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE", qEnvironmentVariable("XDG_SESSION_ID"));
}

QList<Folder> read(const QString &root)
{
    QList<Folder> out;
    const QStringList records = QDir(root).entryList({QStringLiteral("*.json")}, QDir::Files, QDir::Name);
    for (const QString &record : records) {
        QFile f(root + QLatin1Char('/') + record);
        if (!f.open(QIODevice::ReadOnly))
            continue;
        const QJsonObject o = QJsonDocument::fromJson(f.read(kRecordMax)).object();
        Folder folder;
        folder.id = record.chopped(5);
        folder.url = QUrl(o.value(QStringLiteral("url")).toString());
        folder.session = o.value(QStringLiteral("session")).toString();
        const QJsonArray documents = o.value(QStringLiteral("documents")).toArray();
        for (const QJsonValue &v : documents) {
            const QJsonObject d = v.toObject();
            const QString name = d.value(QStringLiteral("name")).toString();
            if (name.isEmpty() || name.contains(QLatin1Char('/')) || name == QLatin1String(".."))
                continue;
            folder.documents.append({name, QUrl(d.value(QStringLiteral("url")).toString()), d.value(QStringLiteral("sent")).toString().toLatin1(),
                                     d.value(QStringLiteral("held")).toString().toLatin1(),
                                     qint64(d.value(QStringLiteral("size")).toDouble(-1)), qint64(d.value(QStringLiteral("time")).toDouble(-1))});
        }
        if (folder.url.isValid())
            out.append(folder);
    }
    return out;
}

bool write(const QString &root, const Folder &folder)
{
    QJsonArray documents;
    for (const Document &d : folder.documents) {
        // A password typed into the address stays out of the file: the server asks for it again.
        documents.append(QJsonObject{{QStringLiteral("name"), d.name},
                                     {QStringLiteral("url"), d.url.toString(QUrl::FullyEncoded | QUrl::RemovePassword)},
                                     {QStringLiteral("sent"), QString::fromLatin1(d.sent)},
                                     {QStringLiteral("held"), QString::fromLatin1(d.held)},
                                     {QStringLiteral("size"), double(d.size)},
                                     {QStringLiteral("time"), double(d.time)}});
    }
    const QJsonObject o{{QStringLiteral("url"), folder.url.toString(QUrl::FullyEncoded | QUrl::RemovePassword)}, {QStringLiteral("session"), folder.session}, {QStringLiteral("documents"), documents}};
    QSaveFile f(root + QLatin1Char('/') + folder.id + QStringLiteral(".json"));
    return f.open(QIODevice::WriteOnly) && f.setPermissions(QFile::ReadOwner | QFile::WriteOwner) && f.write(QJsonDocument(o).toJson(QJsonDocument::Compact)) > 0 && f.commit();
}

QStringList networkOf(const QString &root, const QString &id)
{
    QFile f(root + QLatin1Char('/') + id + QStringLiteral(".network"));
    return f.open(QIODevice::ReadOnly) ? QString::fromLatin1(f.read(kRecordMax)).split(QLatin1Char('\n'), Qt::SkipEmptyParts) : QStringList();
}

bool writeNetwork(const QString &root, const QString &id, const QStringList &marks)
{
    const QString path = root + QLatin1Char('/') + id + QStringLiteral(".network");
    // One that can't be told from another is none: no network is the same as it.
    if (marks.isEmpty() || marks.contains(QString()))
        return !QFile::exists(path) || QFile::remove(path);
    QSaveFile f(path);
    return f.open(QIODevice::WriteOnly) && f.setPermissions(QFile::ReadOwner | QFile::WriteOwner) && f.write(marks.join(QLatin1Char('\n')).toLatin1()) > 0 && f.commit();
}

QByteArray digest(const QString &path)
{
    QFile f(path);
    QCryptographicHash hash(QCryptographicHash::Sha256);
    if (!f.open(QIODevice::ReadOnly) || !hash.addData(&f))
        return QByteArray();
    return hash.result().toHex();
}

QString pathOf(const QString &root, const Folder &folder, const Document &document)
{
    return root + QLatin1Char('/') + folder.id + QLatin1Char('/') + document.name;
}

QString folderTitle(const QString &path)
{
    const QFileInfo info(QDir::cleanPath(path));
    if (info.path() != root())
        return QString();
    const QList<Folder> folders = read(root());
    for (const Folder &folder : folders) {
        if (folder.id == info.fileName())
            return folder.url.host().isEmpty() ? QCoreApplication::translate("ServerDocuments", "Document of a device")
                                               : QCoreApplication::translate("ServerDocuments", "Document of the server “%1”").arg(folder.url.host());
    }
    return QString();
}

QStringList sessionCommand(const QString &program, const QStringList &arguments, bool uwsmApp)
{
    // systemd-run reads ${NAME} in what it is given, and the arguments bear the names of documents: "$$" is a "$" for it.
    QStringList out{QStringLiteral("--user"), QStringLiteral("--collect"), QStringLiteral("--quiet"), QStringLiteral("--")};
    if (uwsmApp)
        out << QStringLiteral("uwsm-app") << QStringLiteral("--");
    out << program;
    for (QString argument : arguments)
        out << argument.replace(QLatin1Char('$'), QLatin1String("$$"));
    return out;
}

bool asksThePerson(int error)
{
    return error == KIO::ERR_USER_CANCELED || error == KIO::ERR_CANNOT_LOGIN || error == KIO::ERR_CANNOT_AUTHENTICATE;
}

bool isScratch(const QString &name)
{
    if (name.startsWith(QLatin1Char('.')) || name.startsWith(QLatin1Char('~')) || name.startsWith(QLatin1Char('#')) || name.endsWith(QLatin1Char('~')))
        return true;
    for (const char *end : {".tmp", ".part", ".lock", ".swp", ".swx", ".bak", ".crdownload"}) {
        if (name.endsWith(QLatin1String(end), Qt::CaseInsensitive))
            return true;
    }
    return false;
}

bool readsAddress(const KService &service, const QUrl &url)
{
    const QStringList protocols = service.property<QStringList>(QStringLiteral("X-KDE-Protocols"));
    if (!service.exec().contains(QLatin1String("%u"), Qt::CaseInsensitive))
        return false;
    // Only a KDE app finds the password again by itself; another one gets the address alone.
    return protocols.contains(QLatin1String("KIO")) || (url.userName().isEmpty() && protocols.contains(url.scheme()));
}

bool isOnServer(const QUrl &url)
{
    static const QSet<QString> here = {QStringLiteral("file"), QStringLiteral("trash"), QStringLiteral("recentlyused"), QStringLiteral("grassfield-app"), QStringLiteral("remote"), QString()};
    return !here.contains(url.scheme()) && !TagLogic::isSearchUrl(url) && !SearchLogic::isSearchUrl(url);
}

QString versionName(const QString &name, const QDateTime &now)
{
    const qsizetype dot = name.lastIndexOf(QLatin1Char('.'));
    const QString stem = dot > 0 ? name.left(dot) : name;
    return QCoreApplication::translate("ServerDocuments", "%1 (my version of %2)").arg(stem, now.toString(QStringLiteral("yyyy-MM-dd HH-mm-ss"))) + (dot > 0 ? name.mid(dot) : QString());
}
} // namespace ServerDocuments

using namespace ServerDocuments;

ServerDocumentFetch::ServerDocumentFetch(const QString &root, QObject *parent)
    : QObject(parent)
    , m_root(root)
{
}

void ServerDocumentFetch::fetch(const QUrl &urlIn, const Then &then)
{
    const QUrl url = urlIn.adjusted(QUrl::RemovePassword | QUrl::NormalizePathSegments);
    QString there;
    Document known;
    const QList<Folder> folders = read(m_root);
    for (const Folder &folder : folders) {
        for (const Document &d : folder.documents) {
            const QString path = pathOf(m_root, folder, d);
            if (d.url != url || !QFileInfo::exists(path))
                continue;
            if (digest(path) != d.sent) {
                // Work that has not reached the server yet: this is the document.
                then(path, nullptr);
                return;
            }
            there = path;
            known = d;
        }
    }
    KIO::StatJob *stat = KIO::stat(urlIn, KIO::StatJob::SourceSide, KIO::StatDefaultDetails, KIO::HideProgressInfo);
    stat->setUiDelegate(KioDialogs::createDelegate());
    ServerSession::join(stat);
    connect(stat, &KJob::result, this, [this, stat, urlIn, then, there, known] {
        const KIO::UDSEntry entry = stat->statResult();
        const qint64 size = stat->error() ? -1 : entry.numberValue(KIO::UDSEntry::UDS_SIZE, -1);
        const qint64 time = stat->error() ? -1 : entry.numberValue(KIO::UDSEntry::UDS_MODIFICATION_TIME, -1);
        // The copy an app may still have open, when the server's is the same: one document, not two.
        const bool same = !there.isEmpty() && size >= 0 && size == known.size && time == known.time;
        const long long access = stat->error() ? -1 : entry.numberValue(KIO::UDSEntry::UDS_ACCESS, -1);
        const bool readOnly = access >= 0 && (access & (S_IWUSR | S_IWGRP | S_IWOTH)) == 0;
        whereWeAre(urlIn, [=, this](const QStringList &marks) {
            if (!same) {
                download(urlIn, then, size, time, readOnly, marks);
                return;
            }
            // Nothing of it waits: it is opened here now, and goes back here.
            writeNetwork(m_root, QFileInfo(QFileInfo(there).path()).fileName(), marks);
            then(there, nullptr);
        });
    });
}

void ServerDocumentFetch::whereWeAre(const QUrl &url, const std::function<void(const QStringList &)> &then)
{
    if (m_network.proved(url)) {
        then({});
        return;
    }
    auto marks = std::make_shared<QStringList>();
    Workers::run(this, [marks, here = m_network.here] { *marks = here(); }, [marks, then] { then(*marks); });
}

void ServerDocumentFetch::download(const QUrl &url, const Then &then, qint64 size, qint64 time, bool readOnly, const QStringList &marks)
{
    ownFolder(m_root);
    Folder folder;
    folder.id = QUuid::createUuid().toString(QUuid::Id128);
    folder.url = url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash | QUrl::RemovePassword);
    folder.session = currentSession();
    folder.documents = {{url.fileName(), url.adjusted(QUrl::RemovePassword | QUrl::NormalizePathSegments), QByteArray(), QByteArray(), size, time}};
    ownFolder(m_root + QLatin1Char('/') + folder.id);
    const QString path = pathOf(m_root, folder, folder.documents.first());
    KIO::FileCopyJob *job = KIO::file_copy(url, QUrl::fromLocalFile(path), -1, KIO::HideProgressInfo);
    job->setUiDelegate(KioDialogs::createDelegate());
    ServerSession::join(job);
    connect(job, &KJob::result, this, [this, job, then, folder, path, readOnly, url, marks]() mutable {
        Document &document = folder.documents.first();
        if (!job->error())
            document.sent = document.held = digest(path);
        if (document.sent.isEmpty()) {
            QDir(m_root + QLatin1Char('/') + folder.id).removeRecursively();
            then(QString(), job);
            return;
        }
        // The editor says so before the person has worked on it, not the server afterwards.
        QFile::setPermissions(path, readOnly ? QFile::ReadOwner : QFile::ReadOwner | QFile::WriteOwner);
        whereWeAre(url, [this, then, folder, path, marks](const QStringList &now) {
            // The network it came over, if that was one and the same from the first byte to the last.
            writeNetwork(m_root, folder.id, now == marks ? marks : QStringList());
            if (write(m_root, folder)) {
                then(path, nullptr);
                return;
            }
            QDir(m_root + QLatin1Char('/') + folder.id).removeRecursively();
            QFile::remove(m_root + QLatin1Char('/') + folder.id + QStringLiteral(".network"));
            then(QString(), nullptr);
        });
    });
    emit started(job, url);
}

ServerDocumentKeeper::ServerDocumentKeeper(const QString &root, const QString &session, QObject *parent)
    : QObject(parent)
    , m_root(root)
    , m_session(session)
{
    m_clock.start();
    m_timer.setSingleShot(true);
    connect(&m_timer, &QTimer::timeout, this, &ServerDocumentKeeper::look);
    const auto soon = [this] {
        if (!m_timer.isActive() || m_timer.remainingTime() > m_settleMs)
            m_timer.start(m_settleMs);
    };
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, soon);
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, soon);
}

ServerDocumentKeeper::~ServerDocumentKeeper() = default;

void ServerDocumentKeeper::setPauses(int settleMs, int retryMs)
{
    m_settleMs = settleMs;
    m_retryMs = retryMs;
}

bool ServerDocumentKeeper::start()
{
    ownFolder(m_root);
    m_lock = std::make_unique<QLockFile>(m_root + QStringLiteral("/.keeper"));
    m_lock->setStaleLockTime(0);
    if (!m_lock->tryLock(0)) {
        m_lock.reset();
        return false;
    }
    m_watcher.addPath(m_root);
    // What a keeper that was stopped in the middle left: snapshots, never the documents themselves.
    const QStringList cut = QDir(m_root).entryList({QStringLiteral("*.sending")}, QDir::Files);
    for (const QString &name : cut)
        QFile::remove(m_root + QLatin1Char('/') + name);
    look();
    return true;
}

void ServerDocumentKeeper::sendHere(const QString &path)
{
    Item &item = m_items[QDir(m_root).relativeFilePath(path)];
    item.approved = m_network.here();
    item.approvedUntil = m_clock.elapsed() + kApprovalMs;
    item.tries = 0;
    item.again = 0;
    m_mayAsk = true;
    m_timer.start(0);
}

void ServerDocumentKeeper::networkMoved()
{
    for (Item &item : m_items) {
        item.again = 0;
        item.elsewhere = -1;
    }
    if (m_sending) {
        // What is on its way to a server that can't prove who it is stops where it is no longer known.
        if (m_job && !m_going.isEmpty() && !mayStill(m_going))
            m_job->kill(KJob::EmitResult);
        m_lookAgain = true;
        return;
    }
    if (!m_timer.isActive() || m_timer.remainingTime() > m_settleMs)
        m_timer.start(m_settleMs);
}

void ServerDocumentKeeper::tryAgain()
{
    for (Item &item : m_items) {
        item.tries = 0;
        item.again = 0;
    }
    m_mayAsk = true;
    m_timer.start(0);
}

ServerDocumentKeeper::Seen ServerDocumentKeeper::seen(const QString &path)
{
    struct stat st;
    if (::lstat(QFile::encodeName(path).constData(), &st) != 0 || !S_ISREG(st.st_mode))
        return {};
    return {qint64(st.st_size), qint64(st.st_mtim.tv_sec) * 1000000000 + st.st_mtim.tv_nsec, quint64(st.st_ino)};
}

// Something the server does not have and a person may want back: a folder the app made, or what an app that stopped short put
// aside to recover the work (newer than the documents). Its locks, and the backups it made at each save, are not.
bool ServerDocumentKeeper::holdsMore(const QString &dir, const Folder &folder)
{
    QDateTime newest;
    for (const Document &d : folder.documents)
        newest = std::max(newest, QFileInfo(dir + QLatin1Char('/') + d.name).lastModified());
    const QFileInfoList all = QDir(dir).entryInfoList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot);
    return std::any_of(all.cbegin(), all.cend(), [&](const QFileInfo &info) {
        if (info.isDir() && !info.isSymLink())
            return true;
        const QString name = info.fileName();
        if (!isScratch(name) || info.isSymLink() || info.size() == 0 || name.contains(QLatin1String("lock"), Qt::CaseInsensitive))
            return false;
        return !newest.isValid() || info.lastModified() > newest;
    });
}

void ServerDocumentKeeper::look()
{
    if (m_sending) {
        m_lookAgain = true;
        return;
    }
    int next = kIdleLookMs;
    const QList<Folder> folders = read(m_root);
    int left = 0;
    m_going.clear();
    for (Folder folder : folders) {
        const QString dir = m_root + QLatin1Char('/') + folder.id;
        if (!m_watcher.directories().contains(dir) && QFileInfo(dir).isDir())
            m_watcher.addPath(dir);
        // What the app saved beside the document goes to the document's folder.
        const QStringList entries = QDir(dir).entryList(QDir::Files | QDir::NoSymLinks, QDir::Name);
        bool added = false;
        for (const QString &name : entries) {
            if (isScratch(name) || std::any_of(folder.documents.cbegin(), folder.documents.cend(), [&name](const Document &d) { return d.name == name; }))
                continue;
            QUrl url = folder.url;
            url.setPath(url.path().endsWith(QLatin1Char('/')) ? url.path() + name : url.path() + QLatin1Char('/') + name);
            folder.documents.append({name, url, QByteArray(), QByteArray(), -1, -1});
            added = true;
        }
        if (added)
            write(m_root, folder);
        bool allSent = true;
        for (const Document &d : std::as_const(folder.documents)) {
            const QString path = pathOf(m_root, folder, d);
            Item &item = m_items[key(folder.id, d.name)];
            const Seen now = seen(path);
            if (now.size < 0)
                continue; // deleted in the app, or being replaced: the folder's watch tells
            if (!m_watcher.files().contains(path))
                m_watcher.addPath(path);
            if (now == item.clean)
                continue;
            if (!(now == item.last)) {
                // Saved a moment ago, or never looked at: once it has been the same for a while.
                item.last = now;
                item.tries = 0;
                item.again = 0;
                item.toldWaits = false;
                allSent = false;
                next = std::min(next, m_settleMs);
                continue;
            }
            if (digest(path) == d.sent) {
                item.clean = now;
                continue;
            }
            allSent = false;
            const qint64 wait = item.again - m_clock.elapsed();
            if (wait > 0) {
                next = std::min<qint64>(next, wait);
                continue;
            }
            if (!mayGo(folder, d, &next))
                continue;
            send(folder.id, d.name);
            return; // one at a time: finished() looks again
        }
        // A copy of an earlier session that the server holds whole: no app has it open any more.
        if (allSent && folder.session != m_session) {
            // Not before the server gave each one back as it is here, on a network where it is known to be the server.
            const auto unread = std::find_if(folder.documents.cbegin(), folder.documents.cend(), [&](const Document &d) { return d.held != d.sent && seen(pathOf(m_root, folder, d)).size >= 0; });
            if (unread != folder.documents.cend()) {
                Item &item = m_items[key(folder.id, unread->name)];
                const qint64 wait = item.again - m_clock.elapsed();
                if (wait <= 0 && onItsNetwork(folder.id, unread->url)) {
                    verify(folder.id, unread->name);
                    return;
                }
                if (wait > 0)
                    next = std::min<qint64>(next, wait);
                ++left;
                continue;
            }
            m_watcher.removePath(dir);
            if (!holdsMore(dir, folder) && QDir(dir).removeRecursively())
                for (const char *end : {".json", ".network"})
                    QFile::remove(m_root + QLatin1Char('/') + folder.id + QLatin1String(end));
            continue;
        }
        ++left;
    }
    m_mayAsk = false;
    if (left == 0)
        emit nothingLeft();
    m_timer.start(next);
}

bool ServerDocumentKeeper::onItsNetwork(const QString &id, const QUrl &url) const
{
    return m_network.proved(url) || NetworkPlace::same(networkOf(m_root, id), m_network.here());
}

bool ServerDocumentKeeper::mayGo(const Folder &folder, const Document &document, int *next)
{
    Item &item = m_items[key(folder.id, document.name)];
    if (m_network.proved(document.url)) {
        item.elsewhere = -1;
        return true;
    }
    const QStringList here = m_network.here();
    if (NetworkPlace::same(networkOf(m_root, folder.id), here)) {
        item.elsewhere = -1;
        return true;
    }
    if (!item.approved.isEmpty() && item.approved == here && m_clock.elapsed() < item.approvedUntil)
        return true;
    item.approved.clear();
    if (item.elsewhere < 0)
        item.elsewhere = m_clock.elapsed();
    const qint64 wait = item.elsewhere + qint64(m_settleMs) * kElsewhereLooks - m_clock.elapsed();
    if (wait > 0) {
        *next = std::min<qint64>(*next, wait);
        return false;
    }
    if (!std::exchange(item.toldWaits, true)) {
        const QString path = pathOf(m_root, folder, document);
        if (here.isEmpty()) {
            // No network at all: nobody answers, and nothing to choose.
            item.told = true;
            item.toldError = KIO::ERR_CANNOT_CONNECT;
            emit notSaved(path, document.url, KIO::ERR_CANNOT_CONNECT, QString());
        } else {
            emit waits(path, document.url);
        }
    }
    return false;
}

bool ServerDocumentKeeper::mayStill(const QString &item) const
{
    const QString id = item.section(QLatin1Char('/'), 0, 0);
    if (onItsNetwork(id, m_goingTo))
        return true;
    const Item known = m_items.value(item);
    return !known.approved.isEmpty() && known.approved == m_network.here();
}

// KIO asks for no password for a job without a delegate, nor for one that says so.
void ServerDocumentKeeper::attend(KIO::Job *job)
{
    m_job = job;
    job->setUiDelegate(m_mayAsk ? new KJobUiDelegate(KJobUiDelegate::AutoHandlingDisabled) : nullptr);
    ServerSession::join(job);
    if (!m_mayAsk)
        job->addMetaData(QStringLiteral("no-auth-prompt"), QStringLiteral("true"));
}

void ServerDocumentKeeper::readBack(const QUrl &url, const std::function<void(int, const QString &, const QByteArray &)> &then)
{
    KIO::TransferJob *job = KIO::get(url, KIO::Reload, KIO::HideProgressInfo);
    attend(job);
    auto hash = std::make_shared<QCryptographicHash>(QCryptographicHash::Sha256);
    connect(job, &KIO::TransferJob::data, this, [hash](KIO::Job *, const QByteArray &data) { hash->addData(data); });
    connect(job, &KJob::result, this, [job, hash, then] { then(job->error(), job->errorString(), job->error() ? QByteArray() : hash->result().toHex()); });
}

void ServerDocumentKeeper::record(const QString &id, const QString &name, const std::function<void(Document &)> &change)
{
    const QList<Folder> folders = read(m_root);
    for (Folder folder : folders) {
        if (folder.id != id)
            continue;
        for (Document &d : folder.documents) {
            if (d.name == name)
                change(d);
        }
        write(m_root, folder);
    }
}

// A document the server took earlier, whose copy is about to go: whether the server has it.
void ServerDocumentKeeper::verify(const QString &id, const QString &name)
{
    const QList<Folder> folders = read(m_root);
    for (const Folder &folder : folders) {
        for (const Document &d : folder.documents) {
            if (folder.id != id || d.name != name)
                continue;
            m_sending = true;
            m_going = key(id, name);
            m_goingTo = d.url;
            readBack(d.url, [this, id, name, d](int error, const QString &, const QByteArray &found) {
                Item &item = m_items[key(id, name)];
                if (!error && found == d.sent) {
                    item.tries = 0;
                    record(id, name, [&d](Document &known) { known.held = d.sent; });
                } else if (!error || error == KIO::ERR_DOES_NOT_EXIST) {
                    // It has another one, or none: this one goes again, beside whatever is there.
                    item.clean = Seen();
                    record(id, name, [](Document &known) {
                        known.sent.clear();
                        known.size = known.time = -1;
                    });
                } else {
                    item.again = m_clock.elapsed() + std::min<qint64>(qint64(m_retryMs) << std::min(item.tries, 10), kMostRetryMs);
                    ++item.tries;
                }
                finished();
            });
            return;
        }
    }
}

void ServerDocumentKeeper::stat(const QUrl &url, const std::function<void(int, const QString &, qint64, qint64)> &then)
{
    KIO::StatJob *job = KIO::stat(url, KIO::StatJob::DestinationSide, KIO::StatDefaultDetails, KIO::HideProgressInfo);
    attend(job);
    connect(job, &KJob::result, this, [job, then] {
        const KIO::UDSEntry entry = job->statResult();
        then(job->error(), job->errorString(), entry.numberValue(KIO::UDSEntry::UDS_SIZE, -1), entry.numberValue(KIO::UDSEntry::UDS_MODIFICATION_TIME, -1));
    });
}

void ServerDocumentKeeper::send(const QString &id, const QString &name)
{
    const QList<Folder> folders = read(m_root);
    const auto folder = std::find_if(folders.cbegin(), folders.cend(), [&id](const Folder &f) { return f.id == id; });
    if (folder == folders.cend())
        return;
    const auto document = std::find_if(folder->documents.cbegin(), folder->documents.cend(), [&name](const Document &d) { return d.name == name; });
    if (document == folder->documents.cend())
        return;
    m_sending = true;
    m_going = key(id, name);
    m_goingTo = document->url;
    // The first try after a save: the person has just worked on it, and may be asked for the password.
    if (m_items[key(id, name)].tries == 0)
        m_mayAsk = true;
    // As it is now: the app may save again while it goes.
    const QString path = pathOf(m_root, *folder, *document);
    const QString snapshot = m_root + QLatin1Char('/') + id + QStringLiteral(".sending");
    QFile::remove(snapshot);
    const Seen before = seen(path);
    if (!QFile::copy(path, snapshot) || !(seen(path) == before)) {
        QFile::remove(snapshot);
        m_sending = false;
        m_timer.start(m_settleMs);
        return;
    }
    const QByteArray what = digest(snapshot);
    const Document d = *document;
    stat(d.url, [this, id, name, snapshot, what, d](int error, const QString &text, qint64 size, qint64 time) {
        if (error && error != KIO::ERR_DOES_NOT_EXIST) {
            QFile::remove(snapshot);
            failed(id, name, d.url, error, text);
            return;
        }
        // Someone else's change, or a file that had the name already: neither version is lost.
        const bool other = !error && ((d.sent.isEmpty() && d.size < 0 && d.time < 0) || (d.size >= 0 && size >= 0 && size != d.size) || (d.time >= 0 && time >= 0 && time != d.time));
        if (!mayStill(key(id, name))) {
            QFile::remove(snapshot);
            finished();
            return;
        }
        QUrl target = d.url;
        if (other)
            target.setPath(target.path().left(target.path().lastIndexOf(QLatin1Char('/')) + 1) + versionName(d.url.fileName(), QDateTime::currentDateTime()));
        upload(id, name, snapshot, what, target, !other, other);
    });
}

void ServerDocumentKeeper::upload(const QString &id, const QString &name, const QString &snapshot, const QByteArray &what, const QUrl &target, bool overwrite, bool beside)
{
    KIO::FileCopyJob *job = KIO::file_copy(QUrl::fromLocalFile(snapshot), target, -1, KIO::HideProgressInfo | (overwrite ? KIO::Overwrite : KIO::DefaultFlags));
    attend(job);
    connect(job, &KJob::result, this, [this, job, id, name, snapshot, what, target, beside] {
        const qint64 length = QFileInfo(snapshot).size();
        QFile::remove(snapshot);
        if (job->error()) {
            failed(id, name, target, job->error(), job->errorString());
            return;
        }
        stat(target, [this, id, name, what, target, beside, length](int error, const QString &, qint64 size, qint64 time) {
            // The server says it took it all; if its file is shorter, it did not.
            if (!error && size >= 0 && size != length) {
                failed(id, name, target, KIO::ERR_CANNOT_WRITE, QStringLiteral("%1 bytes of %2 are on the server").arg(size).arg(length));
                return;
            }
            // The file there is this one's now, whatever comes next: the next try writes over it, not beside it.
            QUrl was;
            record(id, name, [&](Document &d) {
                was = d.url;
                d.url = target;
                d.size = error ? -1 : size;
                d.time = error ? -1 : time;
            });
            if (!mayStill(key(id, name))) {
                finished();
                return;
            }
            const bool whole = !error && size == length;
            readBack(target, [this, id, name, what, target, beside, was, whole](int error, const QString &text, const QByteArray &found) {
                // A place where one may write and not read: its word for the length is all it gives.
                const bool closed = whole && (error == KIO::ERR_ACCESS_DENIED || error == KIO::ERR_CANNOT_OPEN_FOR_READING || error == KIO::ERR_UNSUPPORTED_ACTION);
                if (!closed && (error || found != what)) {
                    failed(id, name, target, error ? error : KIO::ERR_CANNOT_WRITE, error ? text : QStringLiteral("the server gave back something else"));
                    return;
                }
                // Sent from another network, on the person's word: the copy stays until its own network has it.
                const bool known = onItsNetwork(id, target);
                record(id, name, [&](Document &d) {
                    d.sent = what;
                    d.held = known ? what : QByteArray();
                });
                Item &item = m_items[key(id, name)];
                const bool late = item.told || item.toldWaits;
                item.told = item.toldWaits = false;
                item.toldError = 0;
                item.tries = 0;
                item.approved.clear();
                const QString path = m_root + QLatin1Char('/') + id + QLatin1Char('/') + name;
                if (beside)
                    emit savedBeside(path, was, target);
                else
                    emit saved(path, target, late);
                finished();
            });
        });
    });
}

void ServerDocumentKeeper::failed(const QString &id, const QString &name, const QUrl &url, int errorIn, const QString &text)
{
    if (!mayStill(key(id, name))) {
        finished(); // stopped, or lost with its network: mayGo() says so
        return;
    }
    // A server of Windows answers "denied" to a try that has no password, where the others say that they want one. It is the
    // person's to answer, unless the try that could ask them was denied too.
    const auto denied = [](int e) { return e == KIO::ERR_ACCESS_DENIED || e == KIO::ERR_WRITE_ACCESS_DENIED; };
    const int error = denied(errorIn) && !m_mayAsk && !denied(m_items.value(key(id, name)).toldError) ? KIO::ERR_CANNOT_LOGIN : errorIn;
    qWarning().noquote() << "grassfield-files: a document was not sent to" << url.adjusted(QUrl::RemovePassword).toDisplayString() << errorIn << text;
    Item &item = m_items[key(id, name)];
    item.again = m_clock.elapsed() + std::min<qint64>(qint64(m_retryMs) << std::min(item.tries, 10), kMostRetryMs);
    ++item.tries;
    // Told once, and again when what stands in the way has become the person's to answer: the tries it makes by itself ask nothing.
    const bool newer = !item.told || (asksThePerson(error) && !asksThePerson(item.toldError));
    item.told = true;
    if (newer)
        item.toldError = error;
    if (newer)
        emit notSaved(m_root + QLatin1Char('/') + id + QLatin1Char('/') + name, url, error, text);
    finished();
}

void ServerDocumentKeeper::finished()
{
    m_sending = false;
    m_lookAgain = false;
    m_timer.start(0);
}
