// The passwords in a KeePass file that the person's own programs carry between their devices (docs/specs/passwords.md section "Between devices"; ADR-0120).
// No network here: a file is read, brought together with the Vault (syncplan.h), and written when it changed. What this keeps of its own is a small
// state without a name or a password, and the file's password, which is in the Vault.
#pragma once

#include "syncplan.h"
#include "vault.h"

#include <QLockFile>
#include <QObject>

#include <memory>
#include <mutex>

namespace passwords {

// The one item of ours in the Vault: no list finds it (passwordlogic.h searches()).
Attributes filePasswordAttributes();

class Sync : public QObject
{
    Q_OBJECT

public:
    enum class Problem {
        None,
        NoFile, // it is not where it was
        Unreadable,
        NotKdbx, Older, Unsupported, TooHeavy, TooBig, Damaged, // kdbx::Error
        Password,
        CannotWrite,
        NoSpace,
        ReadOnly, // something in it is not known here: what is new in it comes, and nothing goes
        Changing, // another program writes it over and over
        Exists, // create(): there is a file there
        VaultLocked,
        Vault,
        GoneFromFile, GoneFromVault, // logins are gone from one side, and it may be no wish of the person's: they are asked
        Copy, // done, but a copy that another program made of the file could not be brought in
        Behind, // done, but whoever carries the file puts older ones in its place, again and again
        Slow, // it took more time than the run without a window has
    };
    Q_ENUM(Problem)
    struct Report
    {
        Problem problem = Problem::None;
        int sent = 0;
        int received = 0;
        int removed = 0;
        int gone = 0; // with GoneFromFile and GoneFromVault
        bool busy = false; // another process is at it: nothing was done
    };
    using Done = std::function<void(Problem)>;

    // `folder`: where the state is kept.
    Sync(Vault *vault, const QString &folder, QObject *parent = nullptr);
    ~Sync() override;

    static QString stateFolder();

    bool on() const { return !m_state.file.isEmpty(); }
    QString file() const { return m_state.file; }
    qint64 last() const { return m_state.last; } // when it last went well, in seconds since 1970
    Problem problem() const { return m_state.problem; }
    int gone() const { return m_state.gone; }
    // How many passwords of the file this Vault would change: they stay there alone.
    int unfit() const { return m_state.unfit; }
    bool running() const { return m_running; }

    // A new file, or one that exists: its password is tried, kept in the Vault, and the first run follows. The same file again keeps what was known
    // (its password was changed on another device).
    void create(const QString &path, const QByteArray &password, Done done);
    void join(const QString &path, const QByteArray &password, Done done);
    // The file stays; its password leaves the Vault and the state goes.
    void turnOff(Done done);
    // finished() always follows; asked for during a run, one more run follows it. An answer is for the logins that the question names at this moment.
    void run(SyncPlan::Gone gone = SyncPlan::Gone::Ask);
    // The session locks: the run ends before its next step. One that wrote in the Vault says first what it wrote, or that would be taken for a change of the
    // person's.
    void stop();
    // The run without a window has no more time: what is known is kept.
    void giveUp();
    // The app made another item of a login (a user name changed): the same login. `password`: with a new password too.
    void moved(const Entry &from, const Entry &to, bool password = false);

    // Tests only.
    std::function<qint64()> now;
    kdbx::Kdf kdf; // of a new file
    std::function<void()> beforeWriting, beforeReplacing, beforeCopy; // on the other thread
    int moveToTrashFails = 0;
    int copiesMs; // for all the copies of a run: the first one is always looked at

signals:
    void changed();
    void finished(const passwords::Sync::Report &report);

private:
    using Result = Vault::Result;
    // What tells a file from the one that was read, without reading it.
    struct Stamp
    {
        qint64 size = -1, changed = 0, number = 0;
        bool operator==(const Stamp &other) const { return size == other.size && changed == other.changed && number == other.number; }
    };
    struct State
    {
        QString file;
        Stamp stamp;
        QString items; // a digest of the Vault's items and dates
        QList<Pair> pairs;
        QList<Pair> begun; // what is being written in the Vault (SyncPlan), until it is known to be there
        // The copies beside the file, by their place, size and date: those that were brought in and could not go to the Trash, and how many times the
        // others were tried (kGivenUp: not again).
        QStringList merged;
        QHash<QString, int> tried;
        qint64 newest = 0; // the latest date that was seen in the file
        int older = 0; // how many times in a row the file was one from before
        qint64 last = 0;
        Problem problem = Problem::None;
        int gone = 0;
        int unfit = 0;
    };
    struct Copy
    {
        QString path;
        QString mark;
    };
    struct Run;
    struct Gate;

    static Stamp stampOf(const QString &path);
    QString digestOf(const QList<Entry> &items) const;
    static QList<Copy> copiesOf(const QString &path);
    static Problem replace(const QString &path, const QByteArray &bytes, Stamp *stamp, const std::function<void()> &before, bool *kept);
    void load();
    bool save() const;
    void uncount(const QString &mark);
    QString statePath() const;
    void work(std::function<void()> job, std::function<void()> then);
    void keep(const QString &path, const QByteArray &password, Done done);

    std::shared_ptr<QLockFile> takeLock() const;
    void turnOff(Done done, int tries);
    void start();
    void begin();
    void list(const std::shared_ptr<Run> &run);
    void unseal(const std::shared_ptr<Run> &run);
    void open(const std::shared_ptr<Run> &run);
    void opened(const std::shared_ptr<Run> &run);
    void readNext(const std::shared_ptr<Run> &run, int at);
    void compared(const std::shared_ptr<Run> &run);
    void write(const std::shared_ptr<Run> &run);
    void written(const std::shared_ptr<Run> &run);
    bool note(const std::shared_ptr<Run> &run);
    void change(const std::shared_ptr<Run> &run, int at);
    void settle(const std::shared_ptr<Run> &run);
    void readBack(const std::shared_ptr<Run> &run, const QList<Entry> &all, int at);
    void settled(const std::shared_ptr<Run> &run, const QList<Entry> &all);
    void keepResult(Problem problem);
    void end(const std::shared_ptr<Run> &run, Problem problem);
    bool over(const std::shared_ptr<Run> &run);

    Vault *m_vault;
    QString m_folder;
    State m_state;
    std::shared_ptr<QLockFile> m_lock;
    std::shared_ptr<Gate> m_gate;
    std::shared_ptr<Run> m_run;
    bool m_running = false;
    bool m_again = false;
    SyncPlan::Gone m_gone = SyncPlan::Gone::Ask;
    QSet<QString> m_named; // the entries that the question named, when m_gone is an answer
    int m_turn = 0;
};

} // namespace passwords
