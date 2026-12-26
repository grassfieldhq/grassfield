#pragma once

#include <KCompositeJob>

#include <QTimer>
#include <QUrl>

// An item that is not a file of this computer's disks, fetched so that it can be looked at or opened (ADR-0089, docs/specs/files.md "Archives as
// folders"): a copy in a folder of its own under root(), for the person alone and read-only, with the download mark of where it comes from. It ends
// with an error, and leaves nothing, when the disk is about to be full or when that mark can't be kept.
class LocalCopy : public KCompositeJob
{
    Q_OBJECT

public:
    explicit LocalCopy(const QUrl &source, QObject *parent = nullptr);

    void start() override;
    QUrl source() const { return m_source; }
    // Ends, with `sentence`, once more than `bytes` came: a source may not say its size, or not the true one.
    void setMost(qint64 bytes, const QString &sentence);
    // The copy, once it is there.
    QString path() const { return m_path; }

    static QString root();
    // Removes the copies made more than a day ago, on a worker.
    static void sweep();

protected:
    bool doKill() override;
    void slotResult(KJob *job) override;

private:
    void failed(const QString &sentence);
    void discard();

    QUrl m_source;
    QString m_folder;
    QString m_path;
    QTimer m_poll;
    qint64 m_most = -1;
    QString m_tooMuch;
};
