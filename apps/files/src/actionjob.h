#pragma once

#include <KJob>

#include <QByteArray>
#include <QPointer>
#include <QStringList>

class QProcess;

// One run of an action of the person (ADR-0088), as a job of the window of the transfers: the program with the items as its arguments, no shell,
// nothing on its input, in the home folder, in a session of its own (and a scope of its own in a real session: appscope.h). It ends as the program
// does: an exit code other than 0 is a failure, with the last lines it wrote. Stop asks the program and its group to end, then ends them. FilesApp
// has asked the person and looked at the file before.
class ActionJob : public KJob
{
    Q_OBJECT

public:
    // `folder`: the one shown, for GRASSFIELD_FOLDER.
    ActionJob(const QString &program, const QStringList &items, const QString &folder, QObject *parent = nullptr);
    ~ActionJob() override;

    void start() override;
    // What it wrote last, on both of its outputs: plain lines, at most kLines of them.
    QString lastLines() const;
    // Its exit code, -1 when it was ended by a signal or did not start.
    int code() const { return m_code; }

    // The most the names of the items may weigh for the system to start a program with them.
    static constexpr qint64 kMaxArguments = 1024 * 1024;
    static constexpr int kKept = 8 * 1024;
    static constexpr int kLines = 5;

protected:
    bool doKill() override;

private:
    void read();
    void ended(int code);

    QString m_program;
    QStringList m_items;
    QString m_folder;
    QPointer<QProcess> m_process;
    QByteArray m_output;
    int m_code = -1;
};
