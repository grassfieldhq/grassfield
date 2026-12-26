#pragma once

#include "filefacts.h"

#include <QHash>
#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QTimer>
#include <QVariantList>

#include <functional>
#include <memory>

class QProcess;

// Reads what the files shown say of themselves (FileFacts, ADR-0087), never on the GUI thread nor for a file elsewhere: a local
// regular file only, decided as ImageSize::check() does. One for the application: the card and the preview pane ask it for the item
// they show and are told when the answer is in (R-6.13.12). Tests: tests/unit/files/tst_factsreader.cpp.
class FactsReader : public QObject
{
    Q_OBJECT

public:
    // What runs the two programs; tests give their own command and delays.
    struct Means {
        std::function<QStringList(FileFacts::Reader reader, int file, int calls)> command; // none: FileFacts::command
        int settleMs = 150;                                                              // items passed over start no program
        int deadlineMs = FileFacts::kDeadlineMs;
    };
    explicit FactsReader(QObject *parent = nullptr);
    FactsReader(Means means, QObject *parent);
    ~FactsReader() override;

    // The facts of the file at `path` as FileFacts::shown gives them; empty until they are read (then changed()) and when there are none.
    // `stamp`: its date and size as listed; another one reads it again.
    QVariantList of(const QString &path, const QString &stamp);

signals:
    void changed();

private:
    struct Kept {
        QString stamp;
        bool pending = true;
        QVariantList shown;
    };
    // A file open for one of the programs.
    struct Waiting {
        QString path;
        QString stamp;
        FileFacts::Reader reader = FileFacts::Reader::None;
        int fd = -1;
    };
    static constexpr int kMaxKept = 256;
    static constexpr int kMaxWaiting = 8;

    void keep(const QString &path, const QString &stamp, const FileFacts::Facts &facts);
    void next();
    void end(const FileFacts::Facts &facts);

    Means m_means;
    QHash<QString, Kept> m_kept;
    QList<Waiting> m_waiting; // the latest asked first
    Waiting m_current;
    QPointer<QProcess> m_process;
    QByteArray m_answer;
    QTimer m_settle;
    QTimer m_deadline;
};
