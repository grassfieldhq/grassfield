#pragma once

#include <QObject>
#include <QString>

// The index that searches inside documents (localsearch; ADR-0027): an optional package, which Files offers to install
// where a search of contents could not be answered. The Store's helper installs it (its own password question, as Settings does for the
// screen reader); its indexer then starts in this session, and with the first search
// of the next ones.
class DocumentIndex : public QObject
{
    Q_OBJECT
    // Being installed.
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    // Turned on in this run of Files: the first reading of the person's documents takes a while.
    Q_PROPERTY(bool reading READ reading NOTIFY changed)
    // Why the last installation did not end well: a sentence, "" otherwise.
    Q_PROPERTY(QString problem READ problem NOTIFY changed)

public:
    using QObject::QObject;

    bool busy() const { return m_busy; }
    bool reading() const { return m_reading; }
    QString problem() const { return m_problem; }

    Q_INVOKABLE void turnOn();
    // What the helper's exit code says to a person ("" when it is done, or when the password question was dismissed).
    static QString sentence(int exitCode);

signals:
    void changed();

private:
    void ended(int exitCode, bool crashed);

    bool m_busy = false;
    bool m_reading = false;
    QString m_problem;
};
