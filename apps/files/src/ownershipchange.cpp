#include "ownershipchange.h"

#include "filelogic.h"
#include "workers.h"

#include "runmode.h"

#include <QEventLoopLocker>
#include <QFile>
#include <QFileInfo>
#include <QLocale>
#include <QPointer>
#include <QProcess>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include <climits>

namespace
{
constexpr int kPutAway = 126; // pkexec: the question was dismissed
constexpr int kRefused = 127; // pkexec: refused, or no one to ask

QString &askerForTests()
{
    static QString program;
    return program;
}

std::function<Ownership::Surroundings()> &surroundingsForTests()
{
    static std::function<Ownership::Surroundings()> read;
    return read;
}
} // namespace

// Shared with the worker: closed when neither needs it.
struct OwnershipChange::Pin {
    int fd = -1;
    ~Pin()
    {
        if (fd >= 0)
            ::close(fd);
    }
};

OwnershipChange::OwnershipChange(const QUrl &url, QObject *parent)
    : QObject(parent), m_url(url), m_pin(std::make_shared<Pin>())
{
    look(false);
}

OwnershipChange::~OwnershipChange()
{
    if (m_interrupt)
        *m_interrupt = true;
}

QString OwnershipChange::asker()
{
    if (!askerForTests().isEmpty())
        return askerForTests();
    if (grassfield::apps::runmode::dev())
        return grassfield::apps::runmode::devValue("FILES_PKEXEC");
    const QString program = QStringLiteral("/usr/bin/pkexec");
    return QFileInfo(program).isExecutable() ? program : QString();
}

void OwnershipChange::setAskerForTests(const QString &program)
{
    askerForTests() = program;
}

void OwnershipChange::setSurroundingsForTests(std::function<Ownership::Surroundings()> read)
{
    surroundingsForTests() = std::move(read);
}

QString OwnershipChange::name() const
{
    return FileLogic::displayName(m_url.fileName());
}

QString OwnershipChange::owner() const
{
    return m_owner;
}

QString OwnershipChange::place() const
{
    return FileLogic::displayName(QFile::decodeName(m_look.path.left(qMax<qsizetype>(1, m_look.path.lastIndexOf('/')))));
}

QString OwnershipChange::countText() const
{
    if (m_phase != QLatin1String("ready") || !m_enclosed)
        return {};
    return m_look.count == 1 ? tr("1 item changes owner.") : tr("%Ln items change owner.", "", int(qMin<qint64>(m_look.count, INT_MAX)));
}

QString OwnershipChange::warning() const
{
    if (m_phase != QLatin1String("ready"))
        return {};
    QStringList out;
    if (m_look.openToOthers)
        out << tr("Anyone on this computer can write in it. You can change that afterwards.");
    if (m_me.sharedGroup)
        out << tr("Its group becomes “%1”, which has other members.").arg(FileLogic::displayName(m_me.group));
    return out.join(QLatin1Char(' '));
}

QString OwnershipChange::reason() const
{
    return m_phase == QLatin1String("refused") ? sentence(m_look.stop, m_look.at) : QString();
}

void OwnershipChange::setPhase(const QString &phase)
{
    m_phase = phase;
    emit changed();
}

void OwnershipChange::setEnclosed(bool enclosed)
{
    // Not before the first look, which pins the item.
    if (m_enclosed == enclosed || !m_known || m_phase == QLatin1String("asking"))
        return;
    m_enclosed = enclosed;
    look(false);
}

void OwnershipChange::look(bool thenAsk)
{
    if (m_interrupt)
        *m_interrupt = true;
    m_interrupt = std::make_shared<std::atomic<bool>>(false);
    setPhase(thenAsk ? QStringLiteral("asking") : QStringLiteral("looking"));
    struct Found {
        Ownership::Look look;
        Ownership::Account me;
        QString owner;
    };
    auto found = std::make_shared<Found>();
    Workers::run(
        this,
        [found, pin = m_pin, interrupt = m_interrupt, enclosed = m_enclosed, url = m_url] {
            if (pin->fd < 0 && url.isLocalFile())
                pin->fd = Ownership::pin(QFile::encodeName(url.toLocalFile()));
            const Ownership::Surroundings about = surroundingsForTests() ? surroundingsForTests()() : Ownership::surroundings();
            found->me = about.me;
            found->look = Ownership::look(pin->fd, about, enclosed, [&interrupt] { return *interrupt || Workers::stopping(); });
            // Its folder is the person's: what is in it is what there is to take.
            if (!enclosed && found->look.folder && found->look.stop == Ownership::Stop::None && found->look.state.uid == about.me.uid)
                found->look.stop = Ownership::Stop::Nothing;
            // Nothing is known of an item that could not be pinned.
            if (!found->look.path.isEmpty())
                found->owner = Ownership::nameOf(found->look.state.uid);
        },
        [this, found, interrupt = m_interrupt, thenAsk] {
            if (interrupt != m_interrupt)
                return; // looked at again since
            Ownership::Look now = found->look;
            if (thenAsk && now.stop == Ownership::Stop::None && !(now.state == m_look.state))
                now.stop = Ownership::Stop::Changed;
            m_look = now;
            m_me = found->me;
            m_owner = found->owner;
            if (!m_known) {
                m_known = true;
                if (m_look.stop == Ownership::Stop::Nothing && m_look.folder) {
                    setEnclosed(true);
                    return;
                }
            }
            if (m_look.stop == Ownership::Stop::None) {
                if (thenAsk)
                    ask();
                else
                    setPhase(QStringLiteral("ready"));
                return;
            }
            if (!thenAsk) {
                setPhase(QStringLiteral("refused"));
                return;
            }
            // The sheet is gone: the card says it.
            m_keepsFiles.reset();
            emit ended(tr("“%1” wasn’t changed.").arg(name()) + QLatin1Char(' ') + sentence(m_look.stop, m_look.at));
            deleteLater();
        });
}

QString OwnershipChange::begin()
{
    static QPointer<OwnershipChange> asking;
    if (asking && asking->m_phase == QLatin1String("asking"))
        return tr("Files is already taking another item. Try again when it is done.");
    if (asker().isEmpty())
        return tr("There is no way to ask for an administrator here.");
    if (m_phase != QLatin1String("ready"))
        return sentence(Ownership::Stop::Changed, {});
    asking = this;
    m_keepsFiles = std::make_unique<QEventLoopLocker>();
    look(true);
    return {};
}

void OwnershipChange::close()
{
    if (m_phase != QLatin1String("asking"))
        deleteLater();
}

void OwnershipChange::ask()
{
    // Not this object's child: the program goes on if Files ends, and a QProcess that is deleted would kill it.
    auto *process = new QProcess;
    QProcessEnvironment environment;
    environment.insert(QStringLiteral("PATH"), QStringLiteral("/usr/bin"));
    environment.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    environment.insert(QStringLiteral("SHELL"), QStringLiteral("/bin/sh"));
    process->setProcessEnvironment(environment);
    process->setProgram(asker());
    process->setArguments(Ownership::command(m_me, m_enclosed));
    process->setWorkingDirectory(QStringLiteral("/"));
    process->setStandardOutputFile(QProcess::nullDevice());
    process->setStandardErrorFile(QProcess::nullDevice());
    // The pinned item is the program's standard input. dup2 is all the child does before it becomes that program.
    process->setChildProcessModifier([pin = m_pin, process] {
        if (::dup2(pin->fd, STDIN_FILENO) != STDIN_FILENO)
            process->failChildProcessModifier("dup2");
    });
    const auto over = [this, process](int code) {
        process->disconnect(this);
        process->deleteLater();
        after(code);
    };
    connect(process, &QProcess::finished, this, [over](int code, QProcess::ExitStatus status) { over(status == QProcess::NormalExit ? code : -1); });
    connect(process, &QProcess::errorOccurred, this, [over](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            over(kRefused);
    });
    process->start();
}

QString OwnershipChange::outcome(int code, bool taken, bool untouched, bool enclosed, const QString &name)
{
    if (code == 0 && taken)
        return {};
    if (code == kPutAway && untouched)
        return tr("Nothing was changed: the question was put away.");
    if (code == kRefused && untouched)
        return tr("Nothing was changed: the system didn’t allow it, or found no one to ask.");
    return enclosed ? tr("Not everything in “%1” could be made yours.").arg(name) : tr("“%1” couldn’t be made yours.").arg(name);
}

// What is, not what the program said.
void OwnershipChange::after(int code)
{
    auto now = std::make_shared<struct stat>();
    auto read = std::make_shared<bool>(false);
    auto place = std::make_shared<QByteArray>();
    const bool ran = code != kPutAway && code != kRefused;
    Workers::run(
        this,
        [pin = m_pin, now, read, place, ran, me = m_me.uid, enclosed = m_enclosed] {
            *read = ::fstat(pin->fd, now.get()) == 0;
            // Also after a walk that stopped midway: what it had taken by then is the person's.
            if (*read && ran && (enclosed || S_ISREG(now->st_mode)))
                Ownership::clearSpecialBits(pin->fd, me, [] { return Workers::stopping(); });
            // Renamed or moved meanwhile: a card follows its item.
            if (*read && now->st_nlink > 0)
                *place = QFile::symLinkTarget(QStringLiteral("/proc/self/fd/%1").arg(pin->fd)).toUtf8();
        },
        [this, code, now, read, place] {
            const bool taken = *read && now->st_uid == m_me.uid && now->st_gid == m_me.gid;
            const bool untouched = *read && now->st_uid == m_look.state.uid && now->st_gid == m_look.state.gid;
            const QString trouble = outcome(code, taken, untouched, m_enclosed, name());
            m_keepsFiles.reset();
            if (!place->isEmpty())
                m_url = QUrl::fromLocalFile(QString::fromUtf8(*place));
            emit ended(trouble);
            deleteLater();
        });
}

QString OwnershipChange::sentence(Ownership::Stop stop, const QByteArray &at)
{
    using Ownership::Stop;
    const QString inside = FileLogic::displayName(QFile::decodeName(at));
    const bool itself = at.isEmpty();
    switch (stop) {
    case Stop::None:
        break;
    case Stop::Gone:
        return tr("It can’t be found.");
    case Stop::Special:
        return itself ? tr("Only files and folders can be taken.") : tr("“%1”, inside, is neither a file nor a folder.").arg(inside);
    case Stop::Place:
        return tr("Files takes only what is in your home folder or on another disk.");
    case Stop::System:
        return itself ? tr("It belongs to a system, this computer’s or another disk’s.") : tr("“%1”, inside, belongs to a system, this computer’s or another disk’s.").arg(inside);
    case Stop::Home:
        return itself ? tr("It is someone’s home folder, holds one, or is in someone else’s.") : tr("“%1”, inside, is someone’s home folder.").arg(inside);
    case Stop::Names:
        return itself ? tr("It has other names elsewhere, and they would change too.") : tr("“%1”, inside, has another name outside this folder, and it would change too.").arg(inside);
    case Stop::InUse:
        return itself ? tr("The system is using it.") : tr("The system is using “%1”, inside.").arg(inside);
    case Stop::Rules:
        return itself ? tr("It has access rules (ACL) that the card doesn’t show. They are changed in a terminal.")
                      : tr("“%1”, inside, has access rules (ACL) that the card doesn’t show. They are changed in a terminal.").arg(inside);
    case Stop::Disk:
        return tr("Its disk doesn’t keep owners.");
    case Stop::ReadOnly:
        return tr("Its disk is read-only.");
    case Stop::Mounted:
        return tr("“%1”, inside, is another disk.").arg(inside);
    case Stop::Closed:
        return itself ? tr("It can’t be looked into. Take it first, alone.") : tr("“%1”, inside, can’t be looked into. Take it first, alone.").arg(inside);
    case Stop::Unknown:
        return itself ? tr("Files couldn’t look at it.") : tr("Files couldn’t look at “%1”, inside.").arg(inside);
    case Stop::Deep:
        return tr("It has too many folders inside one another.");
    case Stop::Unprotected:
        return tr("This computer lets anyone give a second name to a file of someone else’s. What a folder holds can’t be taken then.");
    case Stop::Changed:
        return tr("It is no longer as it was shown.");
    case Stop::Nothing:
        return tr("Everything in it is already yours.");
    case Stop::Interrupted:
        return tr("Files was closing.");
    }
    return {};
}
