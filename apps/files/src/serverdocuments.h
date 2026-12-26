#pragma once

#include "networkplace.h"

#include <QByteArray>
#include <QDateTime>
#include <QElapsedTimer>
#include <QFileSystemWatcher>
#include <QHash>
#include <QList>
#include <QLockFile>
#include <QObject>
#include <QPointer>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QUrl>

#include <KService>

#include <functional>
#include <memory>

class KJob;
namespace KIO
{
class Job;
}

// A document of a server (smb, sftp, ftp, webdav, a phone) opened in an app that only reads files of this computer (ADR-0093,
// docs/specs/files.md "A document of a server"). KIO's own way (kioexec) kept its copy in a cache, asked in a window of its own
// whether to send it back, failed to, and deleted it: the work was lost. Here the app gets a working copy in a folder of its own, each
// save goes back to the server by itself, and a copy is deleted only once the server gave back what it holds. What can't be sent stays,
// is tried again, and the person is told where it is. A server that can't prove who it is (SMB, FTP, plain WebDAV) gets nothing by itself
// on another network than the one the document was opened on (networkplace.h): there the person sends it, or it waits.
//
//   <root>/<id>.json   what the folder is a copy of, and what the server was last given
//   <root>/<id>.network  the marks of the network it was opened on (written by Files, read by the process that sends)
//   <root>/<id>/…      the document, under its own name, and what the app saves beside it (it goes to the document's folder too)
namespace ServerDocuments
{
struct Document {
    QString name; // in the folder
    QUrl url; // on the server
    QByteArray sent; // SHA-256 of what the server was last given of it; empty: nothing yet
    QByteArray held; // the same, once the server gave it back equal (over a network where it is known to be the server)
    qint64 size = -1; // the server's size and time for it, to see a change someone else made (-1: not known)
    qint64 time = -1;
};
struct Folder {
    QString id;
    QUrl url; // the folder on the server
    QString session; // the session it was opened in
    QList<Document> documents;
};

// How to know the network and the servers (networkplace.h; tests have their own).
struct Network {
    std::function<QStringList()> here = &NetworkPlace::here;
    std::function<bool(const QUrl &)> proved = &NetworkPlace::proved;
};

// $XDG_DATA_HOME/grassfield/server-documents
QString root();
// This session (a copy is not deleted while an app of this session may still have it open).
QString currentSession();
QList<Folder> read(const QString &root);
bool write(const QString &root, const Folder &folder);
QByteArray digest(const QString &path);
QString pathOf(const QString &root, const Folder &folder, const Document &document);
// The network a copy was opened on: none for a record without it, which no network is the same as.
QStringList networkOf(const QString &root, const QString &id);
bool writeNetwork(const QString &root, const QString &id, const QStringList &marks);
// What to call the folder of a working copy (its own name is a number): "Document of the server “nas”"; "" for any other folder.
QString folderTitle(const QString &path);
// Whether a server refused because a question of its own had no answer: a password, whether it is the right server. KIO reports as
// "cancelled" a question that could not be asked.
bool asksThePerson(int error);
// What systemd-run is given to start `program` in a unit of its own, as the Dock does (`uwsmApp`: uwsm-app is there).
QStringList sessionCommand(const QString &program, const QStringList &arguments, bool uwsmApp);
// What the app leaves beside a document that is none of the person's: hidden files, locks, backups, half-written files.
bool isScratch(const QString &name);
// Whether `service` reads the address itself (its desktop entry says so), so that a film plays without being copied first.
bool readsAddress(const KService &service, const QUrl &url);
// Whether an app needs a working copy of `url`: not a file of this computer, nor one of the Trash or of Files' own lists.
bool isOnServer(const QUrl &url);
// The name of a version that can't take the document's name on the server, someone else having changed it meanwhile.
QString versionName(const QString &name, const QDateTime &now);
} // namespace ServerDocuments

// Makes the working copy of a document, or finds the one there is.
class ServerDocumentFetch : public QObject
{
    Q_OBJECT

public:
    ServerDocumentFetch(const QString &root, QObject *parent = nullptr);
    // `then` runs once: the local path, or an empty one with KIO's error.
    using Then = std::function<void(const QString &path, KJob *failed)>;
    void fetch(const QUrl &url, const Then &then);
    // Tests: the network, and which servers prove who they are.
    void setNetwork(const ServerDocuments::Network &network) { m_network = network; }

signals:
    // The download runs (its progress, its Stop).
    void started(KJob *job, const QUrl &url);

private:
    void download(const QUrl &url, const Then &then, qint64 size, qint64 time, bool readOnly, const QStringList &marks);
    // The network, off the interface's thread; at once and none for a server that proves who it is.
    void whereWeAre(const QUrl &url, const std::function<void(const QStringList &marks)> &then);
    QString m_root;
    ServerDocuments::Network m_network;
};

// Sends the working copies back: one at a time, each one a moment after it was saved. A process of its own does it
// (`grassfield-files --server-documents`, grassfield-server-documents.service), so that it goes on when Files' windows are closed.
class ServerDocumentKeeper : public QObject
{
    Q_OBJECT

public:
    ServerDocumentKeeper(const QString &root, const QString &session, QObject *parent = nullptr);
    ~ServerDocumentKeeper() override;
    // False when another keeper is at work.
    bool start();
    // Sends again what failed, now and often, and asks for a password if one is needed (the person pressed Try Again, or has just opened the server
    // in Files to answer it).
    void tryAgain();
    // The person sends this document from here, whatever the network: this version, once.
    void sendHere(const QString &path);
    // Tests: the pauses; the network, and which servers prove who they are.
    void setPauses(int settleMs, int retryMs);
    void setNetwork(const ServerDocuments::Network &network) { m_network = network; }

public slots:
    // Another network, perhaps: what waits is looked at again.
    void networkMoved();

signals:
    // The server has it. `late`: after a failure that was told.
    void saved(const QString &path, const QUrl &url, bool late);
    // It stays here; `error` and `text` are KIO's.
    void notSaved(const QString &path, const QUrl &url, int error, const QString &text);
    // It waits: this is not the network it was opened on, and the server can't prove who it is.
    void waits(const QString &path, const QUrl &url);
    // Someone else changed it on the server: this version is there beside it.
    void savedBeside(const QString &path, const QUrl &url, const QUrl &beside);
    // No working copy is left.
    void nothingLeft();

private:
    struct Seen {
        qint64 size = -1;
        qint64 timeNs = -1;
        quint64 inode = 0;
        bool operator==(const Seen &o) const { return size == o.size && timeNs == o.timeNs && inode == o.inode; }
    };
    struct Item {
        Seen last; // at the last look
        Seen clean; // the state the server holds
        bool told = false; // a failure was told
        int toldError = 0; // for this reason
        int tries = 0;
        qint64 again = 0; // not before (m_clock)
        qint64 elsewhere = -1; // since when this is not its network
        bool toldWaits = false;
        QStringList approved; // the network the person sends it from, for a moment
        qint64 approvedUntil = 0;
    };
    void look();
    static bool holdsMore(const QString &dir, const ServerDocuments::Folder &folder);
    void attend(KIO::Job *job);
    void send(const QString &id, const QString &name);
    void stat(const QUrl &url, const std::function<void(int error, const QString &text, qint64 size, qint64 time)> &then);
    void upload(const QString &id, const QString &name, const QString &snapshot, const QByteArray &digest, const QUrl &target, bool overwrite, bool beside);
    // Whether this document may go now: told as waiting once this has not been its network for a moment. `next`: when to look again.
    bool mayGo(const ServerDocuments::Folder &folder, const ServerDocuments::Document &document, int *next);
    bool onItsNetwork(const QString &id, const QUrl &url) const;
    bool mayStill(const QString &item) const;
    // Reads the server's file: whether it is `digest`, or KIO's error.
    void readBack(const QUrl &url, const std::function<void(int error, const QString &text, const QByteArray &digest)> &then);
    void verify(const QString &id, const QString &name);
    void record(const QString &id, const QString &name, const std::function<void(ServerDocuments::Document &)> &change);
    void failed(const QString &id, const QString &name, const QUrl &url, int error, const QString &text);
    void finished();
    static Seen seen(const QString &path);
    static QString key(const QString &id, const QString &name) { return id + QLatin1Char('/') + name; }

    QString m_root;
    QString m_session;
    std::unique_ptr<QLockFile> m_lock;
    QFileSystemWatcher m_watcher;
    QTimer m_timer;
    QElapsedTimer m_clock;
    QHash<QString, Item> m_items;
    bool m_sending = false;
    bool m_lookAgain = false;
    QString m_going; // what is on its way, and where
    QUrl m_goingTo;
    QPointer<KIO::Job> m_job;
    bool m_mayAsk = false; // the person is there: a server may ask for its password
    int m_settleMs = 700;
    int m_retryMs = 15000;
    ServerDocuments::Network m_network;
};
