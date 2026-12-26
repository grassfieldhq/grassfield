// The pages of an office document, for Glance (R-6.13.6, ADR-0085): one document at a time goes through LibreOffice in its sandbox
// (officesandbox.h), and a PDF comes back, kept in a folder of this process's own until it ends.
#pragma once

#include "officesandbox.h"

#include <QDateTime>
#include <QElapsedTimer>
#include <QFile>
#include <QList>
#include <QObject>
#include <QTemporaryDir>
#include <QTimer>

#include <functional>
#include <memory>

class QProcess;

class OfficePreview : public QObject
{
    Q_OBJECT

public:
    // What the tests change: the command, and the bounds.
    struct Means {
        std::function<QStringList(const preview::office::Format &, const preview::office::Descriptors &)> command; // the sandbox's when empty
        int settleMs = 150; // the arrows go through a folder without starting anything
        int deadlineMs = preview::office::kDeadlineMs;
        qint64 maxBytes = preview::office::kMaxPagesBytes;
    };

    explicit OfficePreview(QObject *parent = nullptr);
    explicit OfficePreview(Means means, QObject *parent = nullptr);
    ~OfficePreview() override;

    // Why no document can show here, in the card's words; "" when one can.
    static QString missing();

    // The pages of `path`, answered by done() with the number returned here. Takes the place of the request before it, which says nothing.
    int request(const QString &path);
    void cancel();

signals:
    // `pages`: the PDF; "" with what the card says otherwise.
    void done(int request, const QString &pages, const QString &error);

private:
    struct Made {
        QString path;
        QDateTime changed;
        qint64 size = 0;
        QString pages;
    };

    void start();
    void read();
    void end(const QString &pages, const QString &error);
    void stop();
    QString folder();

    Means m_means;
    int m_request = 0;
    bool m_waited = false; // the one under way is answered by done()
    Made m_current;
    QList<Made> m_made; // the last ones, newest first
    int m_count = 0;
    std::unique_ptr<QTemporaryDir> m_folder;
    std::unique_ptr<QFile> m_out;
    QProcess *m_process = nullptr;
    QTimer m_settle;
    QTimer m_deadline;
};
