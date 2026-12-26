// What an archive holds, for Glance (R-6.13.5, R-6.13.6, ADR-0089): bsdtar lists it inside bubblewrap (confine.h), nothing is written, and the
// names it gives are put back in their folders. Only the names, the kinds and the sizes; tests/unit/preview/tst_archivecontents.cpp.
#pragma once

#include <QByteArray>
#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QThreadPool>
#include <QTimer>
#include <QVariantMap>

#include <atomic>
#include <functional>

class QProcess;

namespace preview::archive {

// What is read of a listing, and shown of it: past these Glance says there is more.
constexpr qint64 kAnswerBytes = 12 * 1024 * 1024;
constexpr int kMaxItems = 50000;
constexpr int kMaxRows = 2000;
constexpr int kMaxDepth = 32;     // folders in folders; the rest of the path is in the name
constexpr int kDeadlineMs = 8000; // a compressed tar has its list all along: it is unpacked to be read
constexpr quint64 kDataBytes = 512ull * 1024 * 1024;
constexpr quint64 kCpuSeconds = 10;

// An item, under the folder it is in: the row above it of a lesser depth.
struct Row {
    QString name;
    int depth = 0;
    bool folder = false;
    qint64 size = 0;
};
struct Contents {
    QList<Row> rows; // folders first, each with what it holds, in the order of names; kMaxRows at most
    qint64 files = 0;
    qint64 folders = 0;
    qint64 bytes = 0;    // once expanded
    bool whole = true;   // all of the listing was read
};
// A listing of `bsdtar -tv --numeric-owner`, in the C.UTF-8 locale.
Contents read(const QByteArray &listing);

// The command that lists the descriptor `file`; `calls`: confine::refusedCalls().
QStringList command(int file, int calls);

} // namespace preview::archive

class ArchiveContents : public QObject
{
    Q_OBJECT

public:
    // What the tests change: the command, and the bounds.
    struct Means {
        std::function<QStringList(int file, int calls)> command; // the sandbox's when empty
        int settleMs = 150; // the arrows go through a folder without starting anything
        int deadlineMs = preview::archive::kDeadlineMs;
        qint64 answerBytes = preview::archive::kAnswerBytes;
    };

    explicit ArchiveContents(QObject *parent = nullptr);
    explicit ArchiveContents(Means means, QObject *parent = nullptr);
    ~ArchiveContents() override;

    // The contents of `path`, answered by done() with the number returned here. Takes the place of the request before it, which says nothing.
    int request(const QString &path);
    void cancel();

signals:
    // `contents`: {rows: [{name, depth, folder, size, icon}], files, folders, weight, more, left}; empty, with what the card says otherwise.
    void done(int request, const QVariantMap &contents, const QString &error);

private:
    void start();
    void stop();
    // The listing ended: `well` when all of it was read without an error.
    void end(bool well, bool bounded);
    void fail(const QString &error);

    Means m_means;
    std::atomic<int> m_request{0};
    bool m_waited = false;
    QString m_path;
    QByteArray m_answer;
    QProcess *m_process = nullptr;
    QTimer m_settle;
    QTimer m_deadline;
    QThreadPool m_pool; // one thread: a long listing is put in order there
};
