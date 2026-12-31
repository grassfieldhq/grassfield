#include "sync.h"

#include "kdbxentries.h"
#include "vaulttext.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaEnum>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QTemporaryFile>
#include <QTimer>

#include <algorithm>
#include <atomic>
#include <cerrno>
#include <condition_variable>
#include <cstdio>
#include <fcntl.h>
#include <limits>
#include <malloc.h>
#include <sys/stat.h>
#include <thread>
#include <unistd.h>
#include <utility>

namespace passwords {

namespace {

constexpr int kMaxCopies = 20; // brought in by one run
constexpr int kMaxListed = 200;
constexpr int kCopiesMs = 30 * 1000;
constexpr int kGivenUp = 3;
constexpr int kOften = 3;
constexpr qint64 kClockSlack = 10 * 60; // between the clocks of two devices, in seconds
constexpr int kMaxTries = 3;
constexpr int kMaxWaits = 60;
constexpr int kWaitMs = 500;
constexpr qint64 kMaxState = 8 * 1024 * 1024;
constexpr auto kPrivate = QFile::ReadOwner | QFile::WriteOwner;

Sync::Problem problemOf(kdbx::Error error)
{
    using E = kdbx::Error;
    using P = Sync::Problem;
    switch (error) {
    case E::None:
        return P::None;
    case E::NotKdbx:
        return P::NotKdbx;
    case E::Older:
        return P::Older;
    case E::Unsupported:
        return P::Unsupported;
    case E::TooHeavy:
        return P::TooHeavy;
    case E::TooBig:
        return P::TooBig;
    case E::Password:
        return P::Password;
    case E::Damaged:
        break;
    }
    return P::Damaged;
}

// The whole of a file within the bound; a pipe or a device is no file.
QByteArray readAll(const QString &path, Sync::Problem *problem)
{
    QFile file(path);
    if (!QFileInfo(path).isFile()) {
        *problem = Sync::Problem::NoFile;
        return {};
    }
    if (!file.open(QIODevice::ReadOnly)) {
        *problem = Sync::Problem::Unreadable;
        return {};
    }
    QByteArray bytes = file.read(kdbx::kMaxFile + 1);
    *problem = bytes.size() > kdbx::kMaxFile ? Sync::Problem::TooBig : bytes.isEmpty() ? Sync::Problem::Damaged : Sync::Problem::None;
    return bytes;
}

// Beside the file, on the disk, then in its place: what is there is always a whole file.
Sync::Problem writeAll(const QString &path, const QByteArray &bytes, bool isNew)
{
    QSaveFile file(path);
    if (file.open(QIODevice::WriteOnly) && (!isNew || file.setPermissions(kPrivate)) && file.write(bytes) == bytes.size() && file.commit())
        return Sync::Problem::None;
    return file.error() == QFileDevice::ResourceError ? Sync::Problem::NoSpace : Sync::Problem::CannotWrite;
}

QString hashOf(const QByteArray &bytes)
{
    return QString::fromLatin1(QCryptographicHash::hash(bytes, QCryptographicHash::Sha256).toHex());
}

} // namespace

Attributes filePasswordAttributes()
{
    return {{QStringLiteral("xdg:schema"), QStringLiteral("org.grassfield.PasswordsFile")}, {QStringLiteral("application"), QStringLiteral("grassfield-passwords")}};
}

// One run: what was read, and what is to be done.
struct Sync::Run
{
    int turn = 0;
    int tries = 0;
    SyncPlan::Gone gone = SyncPlan::Gone::Ask;
    QSet<QString> named; // the entries that the answer is for
    QString path;
    QByteArray password;
    QList<Copy> copies; // beside the file when the run began
    QList<Copy> waiting; // those that this run looks at
    QSet<QString> settled; // of the state: the marks of the others
    QSet<QString> counted; // those that `tried` of the state has once more
    std::atomic<int> at = -1; // the one of `waiting` that is being looked at
    bool still = false; // nothing moved since the last run
    QList<Entry> items;

    // By the other thread.
    Problem problem = Problem::None;
    std::unique_ptr<kdbx::File> file;
    QByteArray bytes;
    Stamp read, stamp; // of the file that was read, and of the one that is there
    qint64 newest = 0;
    bool ahead = false; // something in it has a date that is still to come: nothing says how old it is
    QList<Copy> brought; // the copies whose changes are in `file`
    QHash<QString, qint64> deleted; // what the file says was deleted, as it was read
    QHash<QString, int> tried; // the others that were looked at, and how many times that counts for (0: once)
    bool absorbed = false;
    bool wrote = false;
    bool kept = false; // a version that nobody read is beside the file now

    bool older = false;
    std::unique_ptr<SyncPlan> plan;
    QStringList needed;
    QHash<QString, QByteArray> secrets;
    QList<int> doneWrites;
    QSet<int> overtaken; // of these: somebody else wrote the item since
    Problem vaultProblem = Problem::None;
    Report sum;

    ~Run()
    {
        wipe(password);
        forget();
    }
    void forget()
    {
        for (QByteArray &secret : secrets)
            wipe(secret);
        secrets.clear();
    }
    void choose()
    {
        waiting.clear();
        for (const Copy &copy : std::as_const(copies)) {
            if (waiting.size() < kMaxCopies && !settled.contains(copy.mark))
                waiting.append(copy);
        }
    }
    // What this part did, once it is over.
    void count()
    {
        if (!plan)
            return;
        const auto removes = [](const SyncPlan::Write &one) { return one.removes(); };
        sum.sent += wrote ? plan->sent : 0;
        for (const int at : std::as_const(doneWrites))
            ++(plan->writes.at(at).removes() ? sum.removed : sum.received);
        sum.removed += wrote ? std::max(0, plan->removed - int(std::count_if(plan->writes.cbegin(), plan->writes.cend(), removes))) : 0;
        sum.gone = plan->goneFromFile + plan->goneFromVault;
    }
};

// The way back from the other thread. Nothing waits for it for ever: a folder on a server may never answer.
struct Sync::Gate
{
    std::mutex mutex;
    std::condition_variable idle;
    QObject *target = nullptr;
    int jobs = 0;
};

Sync::Sync(Vault *vault, const QString &folder, QObject *parent)
    : QObject(parent)
    , now([] { return QDateTime::currentSecsSinceEpoch(); })
    , copiesMs(kCopiesMs)
    , m_vault(vault)
    , m_folder(folder)
    , m_gate(std::make_shared<Gate>())
{
    m_gate->target = this;
    load();
}

Sync::~Sync()
{
    std::unique_lock lock(m_gate->mutex);
    m_gate->target = nullptr;
    m_gate->idle.wait_for(lock, std::chrono::seconds(5), [this] { return m_gate->jobs == 0; });
}

QString Sync::stateFolder()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + QStringLiteral("/grassfield/passwords");
}

void Sync::work(std::function<void()> job, std::function<void()> then)
{
    {
        const std::lock_guard lock(m_gate->mutex);
        ++m_gate->jobs;
    }
    std::thread([gate = m_gate, job = std::move(job), then = std::move(then)]() mutable {
        job();
        // What the job holds goes before anybody hears that it is done.
        job = nullptr;
        const std::lock_guard lock(gate->mutex);
        if (gate->target)
            QMetaObject::invokeMethod(gate->target, std::move(then), Qt::QueuedConnection);
        then = nullptr;
        --gate->jobs;
        gate->idle.notify_all();
    }).detach();
}

// The state --------------------------------------------------------------------------------------

QString Sync::statePath() const
{
    return m_folder + QStringLiteral("/sync.json");
}

void Sync::load()
{
    QFile file(statePath());
    if (m_folder.isEmpty() || !file.open(QIODevice::ReadOnly) || file.size() > kMaxState)
        return;
    const QJsonObject o = QJsonDocument::fromJson(file.readAll()).object();
    if (o.value(QStringLiteral("version")).toInt() != 1)
        return;
    State state;
    state.file = o.value(QStringLiteral("file")).toString();
    const QJsonArray stamp = o.value(QStringLiteral("stamp")).toArray();
    // (numbers that JSON's own do not hold are texts)
    state.stamp = {stamp.at(0).toString().toLongLong(), stamp.at(1).toString().toLongLong(), stamp.at(2).toString().toLongLong()};
    state.items = o.value(QStringLiteral("items")).toString();
    state.last = o.value(QStringLiteral("last")).toInteger();
    state.gone = o.value(QStringLiteral("gone")).toInt();
    state.unfit = o.value(QStringLiteral("unfit")).toInt();
    bool ok = false;
    const int problem = QMetaEnum::fromType<Problem>().keyToValue(o.value(QStringLiteral("problem")).toString().toLatin1().constData(), &ok);
    state.problem = ok ? Problem(problem) : Problem::None;
    for (const QJsonValue &one : o.value(QStringLiteral("merged")).toArray())
        state.merged.append(one.toString());
    const QJsonObject tried = o.value(QStringLiteral("tried")).toObject();
    for (auto it = tried.begin(); it != tried.end(); ++it)
        state.tried.insert(it.key(), it.value().toInt());
    state.newest = o.value(QStringLiteral("newest")).toInteger();
    state.older = o.value(QStringLiteral("older")).toInt();
    const auto pairsOf = [&o](const QString &key) {
        QList<Pair> out;
        for (const QJsonValue &one : o.value(key).toArray()) {
            const QJsonArray pair = one.toArray();
            // (without the date of its item it could be another one's: the two sides meet by their names again. One that does not say whether a question named it,
            // from before that was kept, was not named.)
            if (pair.size() == 7 || pair.size() == 8)
                out.append({pair.at(0).toString(), pair.at(1).toString(), pair.at(2).toInteger(), pair.at(3).toInteger(), pair.at(4).toInteger(), pair.at(5).toInteger(), pair.at(6).toBool(),
                            pair.at(7).toBool()});
        }
        return out;
    };
    state.pairs = pairsOf(QStringLiteral("pairs"));
    // (beside the pairs, and not in them: an earlier version forgets a pair that says more than it knows)
    const QJsonArray altered = o.value(QStringLiteral("altered")).toArray(), apart = o.value(QStringLiteral("apart")).toArray();
    for (Pair &pair : state.pairs)
        pair.unfit = altered.contains(pair.uuid), pair.apart = apart.contains(pair.uuid);
    state.begun = pairsOf(QStringLiteral("begun"));
    if (QDir::isAbsolutePath(state.file))
        m_state = state;
}

bool Sync::save() const
{
    const auto arrayOf = [](const QList<Pair> &all) {
        QJsonArray out;
        for (const Pair &pair : all)
            out.append(QJsonArray{pair.uuid, pair.item, pair.itemChanged, pair.entryChanged, pair.itemMade, pair.entryPlaced, pair.asked, pair.named});
        return out;
    };
    QJsonArray altered, apart;
    for (const Pair &pair : std::as_const(m_state.pairs)) {
        if (pair.unfit)
            altered.append(pair.uuid);
        if (pair.apart)
            apart.append(pair.uuid);
    }
    QJsonObject tried;
    for (auto it = m_state.tried.cbegin(); it != m_state.tried.cend(); ++it)
        tried.insert(it.key(), it.value());
    const QJsonObject o{{QStringLiteral("version"), 1},
                        {QStringLiteral("file"), m_state.file},
                        {QStringLiteral("stamp"), QJsonArray{QString::number(m_state.stamp.size), QString::number(m_state.stamp.changed), QString::number(m_state.stamp.number)}},
                        {QStringLiteral("items"), m_state.items},
                        {QStringLiteral("last"), m_state.last},
                        {QStringLiteral("problem"), QString::fromLatin1(QMetaEnum::fromType<Problem>().valueToKey(int(m_state.problem)))},
                        {QStringLiteral("gone"), m_state.gone},
                        {QStringLiteral("unfit"), m_state.unfit},
                        {QStringLiteral("altered"), altered},
                        {QStringLiteral("apart"), apart},
                        {QStringLiteral("merged"), QJsonArray::fromStringList(m_state.merged)},
                        {QStringLiteral("tried"), tried},
                        {QStringLiteral("newest"), m_state.newest},
                        {QStringLiteral("older"), m_state.older},
                        {QStringLiteral("begun"), arrayOf(m_state.begun)},
                        {QStringLiteral("pairs"), arrayOf(m_state.pairs)}};
    if (!QDir().mkpath(m_folder) || !QFile::setPermissions(m_folder, kPrivate | QFile::ExeOwner))
        return false;
    return writeAll(statePath(), QJsonDocument(o).toJson(QJsonDocument::Compact), true) == Problem::None;
}

Sync::Stamp Sync::stampOf(const QString &path)
{
    struct stat s;
    if (::stat(QFile::encodeName(path).constData(), &s) != 0)
        return {};
    return {qint64(s.st_size), qint64(s.st_mtim.tv_sec) * 1000000000 + s.st_mtim.tv_nsec, qint64(s.st_ino)};
}

QString Sync::digestOf(const QList<Entry> &items) const
{
    // (a Vault that has a password now, or has none any more, keeps other ones)
    QByteArrayList lines{m_vault->plain() ? "plain" : ""};
    for (const Entry &item : items) {
        if (item.kind == QLatin1String("login"))
            lines.append(item.id.toUtf8() + ' ' + QByteArray::number(item.changed));
    }
    std::sort(lines.begin(), lines.end());
    return hashOf(lines.join('\n'));
}

// "name.sync-conflict-20260102-030405-ABCDEFG.kdbx" (Syncthing), "name (conflicted copy 2026-01-02 030405).kdbx" (Nextcloud, Dropbox),
// "name_conflict-20260102-030405.kdbx" (ownCloud, and replace()).
QList<Sync::Copy> Sync::copiesOf(const QString &path)
{
    // (beside the file itself when `path` is a link to it)
    const QString real = QFileInfo(path).canonicalFilePath();
    if (real.isEmpty())
        return {};
    const QFileInfo info(real);
    const QString end = info.suffix().isEmpty() ? QString() : QStringLiteral("\\.") + QRegularExpression::escape(info.suffix());
    const QRegularExpression wanted(QStringLiteral("^%1(\\.sync-conflict-[0-9]{8}-[0-9]{6}[-A-Z0-9]*| \\([^)]*conflict[^)]*\\)|_conflict-[-0-9]+)%2$").arg(QRegularExpression::escape(info.completeBaseName()), end),
                                    QRegularExpression::CaseInsensitiveOption);
    QList<Copy> out;
    const QFileInfoList files = info.dir().entryInfoList(QDir::Files | QDir::NoSymLinks, QDir::Name);
    for (const QFileInfo &one : files) {
        if (out.size() < kMaxListed && one.absoluteFilePath() != real && wanted.match(one.fileName()).hasMatch()) {
            const Stamp stamp = stampOf(one.absoluteFilePath());
            out.append({one.absoluteFilePath(), one.absoluteFilePath() + QStringLiteral(" %1 %2").arg(stamp.size).arg(stamp.changed)});
        }
    }
    return out;
}

// Beside the file, on the disk, then in its place when what is there is still what was read. Another program may write between that look and the
// rename: where the folder can, the two files change places in one step, and a version that nobody read stays beside, as the copy of a conflict.
Sync::Problem Sync::replace(const QString &path, const QByteArray &bytes, Stamp *stamp, const std::function<void()> &before, bool *kept)
{
    const QFileInfo real(QFileInfo(path).canonicalFilePath());
    QTemporaryFile file(real.filePath() + QStringLiteral(".XXXXXX"));
    const auto problem = [&file] { return file.error() == QFileDevice::ResourceError || errno == ENOSPC || errno == EDQUOT ? Problem::NoSpace : Problem::CannotWrite; };
    errno = 0;
    if (!file.open() || !file.setPermissions(QFile::permissions(real.filePath())) || file.write(bytes) != bytes.size() || !file.flush() || ::fsync(file.handle()) != 0)
        return problem();
    const QString made = file.fileName();
    const QByteArray from = QFile::encodeName(made), to = QFile::encodeName(real.filePath());
    const Stamp ours = stampOf(made);
    if (!(stampOf(path) == *stamp))
        return Problem::Changing;
    if (before)
        before();
    if (::renameat2(AT_FDCWD, from.constData(), AT_FDCWD, to.constData(), RENAME_EXCHANGE) == 0) {
        *kept = !(stampOf(made) == *stamp);
        *stamp = ours;
        if (*kept) {
            file.setAutoRemove(false);
            const QString name = QStringLiteral("%1/%2_conflict-%3").arg(real.path(), real.completeBaseName(), QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmmss")));
            const QString end = real.suffix().isEmpty() ? QString() : QLatin1Char('.') + real.suffix();
            for (int i = 0; i < 10 && !QFile::rename(made, name + (i > 0 ? QStringLiteral("-%1").arg(i) : QString()) + end); ++i) { }
        }
        return Problem::None;
    }
    // (a folder that cannot, as some on a server: the look was just before)
    if (errno != EINVAL && errno != ENOSYS && errno != ENOTSUP)
        return errno == ENOENT ? Problem::Changing : problem();
    if (::rename(from.constData(), to.constData()) != 0)
        return problem();
    file.setAutoRemove(false);
    *stamp = ours;
    return Problem::None;
}

void Sync::moved(const Entry &from, const Entry &to, bool password)
{
    if (!on())
        return;
    // What the other process kept since.
    if (!m_running)
        load();
    // (one that was saved under a name that its entry had left is another login: nothing is known of it, as in SyncPlan)
    if (m_state.pairs.removeIf([&](const Pair &pair) { return pair.item == from.id && !pair.asked && pair.apart && pair.itemChanged > Pair::kSaved && pair.itemChanged != from.changed; }) > 0)
        save();
    for (Pair &pair : m_state.pairs) {
        if (pair.item == from.id && !pair.asked) {
            const bool saved = pair.itemChanged > Pair::kRenamed ? from.changed != pair.itemChanged : !pair.isRenamed(from);
            pair.item = to.id;
            pair.itemMade = to.made;
            // (its name changed: it goes to the file)
            pair.itemChanged = password || saved ? Pair::kSaved : Pair::renamedAt(to.changed);
            save();
        }
    }
}

// On and off -------------------------------------------------------------------------------------

void Sync::create(const QString &path, const QByteArray &password, Done done)
{
    struct Making
    {
        QByteArray password;
        Problem problem = Problem::CannotWrite;
        ~Making() { wipe(password); }
    };
    const auto making = std::make_shared<Making>();
    making->password = QByteArray(password.constData(), password.size());
    work(
        [making, path, kdf = kdf, now = now()] {
            const auto there = [&path] { return QFileInfo::exists(path) || QFileInfo(path).isSymLink(); };
            if (there()) {
                making->problem = Problem::Exists;
                return;
            }
            const auto file = kdbx::File::make(making->password, QFileInfo(path).completeBaseName(), kdf, now);
            const QByteArray bytes = file ? file->write() : QByteArray();
            if (!bytes.isEmpty())
                making->problem = there() ? Problem::Exists : writeAll(path, bytes, true);
        },
        [this, making, path, done] {
            if (making->problem == Problem::None)
                keep(path, making->password, done);
            else
                done(making->problem);
        });
}

void Sync::join(const QString &path, const QByteArray &password, Done done)
{
    struct Trying
    {
        QByteArray password;
        Problem problem = Problem::None;
        ~Trying() { wipe(password); }
    };
    const auto trying = std::make_shared<Trying>();
    trying->password = QByteArray(password.constData(), password.size());
    work(
        [trying, path] {
            const QByteArray bytes = readAll(path, &trying->problem);
            if (trying->problem != Problem::None)
                return;
            kdbx::Error error = kdbx::Error::None;
            kdbx::File::read(bytes, trying->password, &error);
            trying->problem = problemOf(error);
        },
        [this, trying, path, done] {
            if (trying->problem == Problem::None)
                keep(path, trying->password, done);
            else
                done(trying->problem);
        });
}

void Sync::keep(const QString &path, const QByteArray &password, Done done)
{
    const auto held = std::shared_ptr<QByteArray>(new QByteArray(password.constData(), password.size()), [](QByteArray *held) {
        wipe(*held);
        delete held;
    });
    m_vault->list({filePasswordAttributes()}, [this, path, held, done](Result result, const Vault::Contents &contents) {
        // A Vault that does not hold the file's password is not the one that the pairs are of: it was made again, and its items are others.
        const bool known = result == Result::Ok && !contents.items.isEmpty();
        // The label is what a program that shows keyrings says; "" would be refused.
        m_vault->add(QStringLiteral("Grassfield Passwords: the file shared between devices"), filePasswordAttributes(), grassfield::apps::toVault(*held), [this, path, known, done](Result result) {
            if (result != Result::Ok) {
                done(result == Result::Locked ? Problem::VaultLocked : Problem::Vault);
                return;
            }
            // What the other process kept since.
            if (!m_running)
                load();
            if (!known || m_state.file != path)
                m_state = {};
            m_state.file = path;
            m_state.stamp = {};
            m_state.problem = Problem::None;
            // (a copy may open with this password)
            m_state.tried.clear();
            if (!save()) {
                m_state = {};
                done(Problem::CannotWrite);
                return;
            }
            emit changed();
            done(Problem::None);
            run();
        });
    });
}

std::shared_ptr<QLockFile> Sync::takeLock() const
{
    // (nobody else's, whatever the session gives to new files)
    QDir().mkpath(m_folder);
    QFile::setPermissions(m_folder, kPrivate | QFile::ExeOwner);
    const QString path = m_folder + QStringLiteral("/lock");
    auto lock = std::make_shared<QLockFile>(path);
    lock->setStaleLockTime(10 * 60 * 1000);
    if (!lock->tryLock(0))
        return nullptr;
    QFile::setPermissions(path, kPrivate);
    return lock;
}

void Sync::turnOff(Done done)
{
    stop();
    turnOff(std::move(done), 0);
}

void Sync::turnOff(Done done, int tries)
{
    // A run that is under way, here or in the other process, keeps its state at its end: that end comes first.
    const std::shared_ptr<QLockFile> lock = m_running ? nullptr : takeLock();
    if (!lock) {
        if (tries >= kMaxWaits)
            done(Problem::Changing);
        else
            QTimer::singleShot(kWaitMs, this, [this, done, tries] { turnOff(done, tries + 1); });
        return;
    }
    m_vault->list({filePasswordAttributes()}, [this, done, lock](Result result, const Vault::Contents &contents) {
        if (result != Result::Ok || contents.locked) {
            done(contents.locked ? Problem::VaultLocked : Problem::Vault);
            return;
        }
        const auto finish = [this, done, lock](Result result) {
            if (result != Result::Ok) {
                done(result == Result::Locked ? Problem::VaultLocked : Problem::Vault);
                return;
            }
            m_state = {};
            lock->unlock();
            QDir(m_folder).removeRecursively();
            emit changed();
            done(Problem::None);
        };
        if (contents.items.isEmpty())
            finish(Result::Ok);
        else
            m_vault->remove(contents.items.constFirst().id, finish);
    });
}

// A run ------------------------------------------------------------------------------------------

void Sync::run(SyncPlan::Gone gone)
{
    if (!on())
        return;
    // What the window shows now: a run that is going on, or another process, may be about to ask about others.
    if (gone != SyncPlan::Gone::Ask || !m_running) {
        m_gone = gone;
        m_named.clear();
        for (const Pair &pair : std::as_const(m_state.pairs)) {
            if (pair.named)
                m_named.insert(pair.uuid);
        }
    }
    if (m_running)
        m_again = true;
    else
        start();
}

void Sync::start()
{
    // Another process may be at it (the one systemd starts, or the window).
    m_lock = takeLock();
    if (!m_lock) {
        Report report;
        report.busy = true;
        QMetaObject::invokeMethod(this, [this, report] { emit finished(report); }, Qt::QueuedConnection);
        return;
    }
    // What the other one kept since.
    m_state = {};
    load();
    if (!on()) {
        // (it was turned off there)
        m_lock.reset();
        emit changed();
        return;
    }
    m_running = true;
    emit changed();
    begin();
}

void Sync::stop()
{
    ++m_turn;
    m_again = false;
    m_gone = SyncPlan::Gone::Ask;
}

void Sync::giveUp()
{
    stop();
    if (!m_run || !on())
        return;
    // The copy that was being looked at is the one that may have taken the time.
    const int at = m_run->at;
    const QString mark = at >= 0 ? m_run->waiting.at(at).mark : QString();
    for (const QString &one : std::as_const(m_run->counted)) {
        if (one != mark)
            uncount(one);
    }
    keepResult(Problem::Slow);
}

// A copy that was not looked at after all, or that is in the file now, was not tried.
void Sync::uncount(const QString &mark)
{
    const auto it = m_state.tried.find(mark);
    if (it != m_state.tried.end() && --*it <= 0)
        m_state.tried.erase(it);
}

// What a run ends with. A locked Vault, or a locked session, is no trouble to keep: the next run is.
void Sync::keepResult(Problem problem)
{
    if (problem != Problem::VaultLocked) {
        m_state.problem = problem;
        if (problem == Problem::None || problem == Problem::ReadOnly || problem == Problem::Copy || problem == Problem::Behind)
            m_state.last = now();
    }
    save();
}

void Sync::begin()
{
    const auto run = std::make_shared<Run>();
    run->turn = m_turn;
    // (the answer to a question is for this run alone)
    run->gone = std::exchange(m_gone, SyncPlan::Gone::Ask);
    run->named = std::exchange(m_named, {});
    run->path = m_state.file;
    run->settled = QSet<QString>(m_state.merged.cbegin(), m_state.merged.cend());
    for (auto it = m_state.tried.cbegin(); it != m_state.tried.cend(); ++it) {
        if (it.value() >= kGivenUp)
            run->settled.insert(it.key());
    }
    m_run = run;
    list(run);
}

// Stopped by a lock: what was read is let go, and nothing more is done. (Not one that wrote in the Vault: change() stops it, and settle() says what it did.)
bool Sync::over(const std::shared_ptr<Run> &run)
{
    if (run->turn == m_turn || !run->doneWrites.isEmpty())
        return false;
    if (m_run == run)
        end(run, Problem::VaultLocked);
    return true;
}

void Sync::list(const std::shared_ptr<Run> &run)
{
    m_vault->list(searches(), [this, run](Result result, const Vault::Contents &contents) {
        if (over(run))
            return;
        if (result != Result::Ok || contents.locked) {
            end(run, contents.locked || result == Result::Locked ? Problem::VaultLocked : Problem::Vault);
            return;
        }
        run->items.clear();
        for (const Item &item : contents.items) {
            Entry entry;
            if (entryOf(item, &entry))
                run->items.append(entry);
        }
        // Nothing changed on either side since the last time that all went well: the file is not even opened. (Its folder may be on a server that does
        // not answer: it is looked at by the other thread.)
        const Problem last = m_state.problem;
        run->still = (last == Problem::None || last == Problem::ReadOnly || last == Problem::Copy || last == Problem::Behind) && m_state.last > 0 && m_state.items == digestOf(run->items);
        work(
            [run, known = m_state.stamp] {
                run->copies = copiesOf(run->path);
                run->choose();
                run->still = run->still && known == stampOf(run->path);
            },
            [this, run, last] {
                if (over(run))
                    return;
                if (run->still && (run->waiting.isEmpty() || last == Problem::ReadOnly)) {
                    end(run, last);
                    return;
                }
                if (run->password.isEmpty())
                    unseal(run);
                else
                    open(run);
            });
    });
}

// The file's password, then the file.
void Sync::unseal(const std::shared_ptr<Run> &run)
{
    m_vault->list({filePasswordAttributes()}, [this, run](Result result, const Vault::Contents &contents) {
        if (over(run))
            return;
        if (result != Result::Ok || contents.items.isEmpty()) {
            end(run, contents.locked ? Problem::VaultLocked : result == Result::Ok ? Problem::Password : Problem::Vault);
            return;
        }
        m_vault->secret(contents.items.constFirst().id, [this, run](Result result, QByteArray secret) {
            QByteArray text = grassfield::apps::fromVault(secret);
            run->password = QByteArray(text.constData(), text.size());
            wipe(text);
            wipe(secret);
            if (over(run))
                return;
            if (result != Result::Ok)
                end(run, result == Result::Locked ? Problem::VaultLocked : Problem::Vault);
            else
                open(run);
        });
    });
}

void Sync::open(const std::shared_ptr<Run> &run)
{
    // Counted, and kept, before they are looked at: a copy that ends the process is not looked at for ever.
    bool counts = false;
    for (const Copy &copy : std::as_const(run->waiting)) {
        if (!run->counted.contains(copy.mark)) {
            run->counted.insert(copy.mark);
            ++m_state.tried[copy.mark];
            counts = true;
        }
    }
    if (counts)
        save();
    work(
        [run, until = now() + kClockSlack, most = copiesMs, before = beforeCopy] {
            run->brought.clear();
            run->absorbed = false;
            run->problem = Problem::None;
            kdbx::Error error = kdbx::Error::None;
            run->read = run->stamp = stampOf(run->path);
            run->bytes = readAll(run->path, &run->problem);
            if (run->problem != Problem::None)
                return;
            run->file = kdbx::File::read(run->bytes, run->password, &error);
            run->problem = problemOf(error);
            if (!run->file)
                return;
            run->deleted = kdbx::gone(*run->file);
            // First the copies that another program made because two devices wrote at once: together they are what the devices know, and only that is
            // compared with the Vault. The others go on with the next run once the time is up.
            QElapsedTimer clock;
            clock.start();
            for (int i = 0; i < run->waiting.size() && !run->file->readOnly() && (i == 0 || clock.elapsed() < most); ++i) {
                const Copy &one = run->waiting.at(i);
                run->at = i;
                if (before)
                    before();
                Problem problem = Problem::None;
                const QByteArray bytes = readAll(one.path, &problem);
                auto copy = problem == Problem::None ? kdbx::File::read(bytes, run->password, &error, run->file.get()) : nullptr;
                if (copy) {
                    run->absorbed = kdbx::absorb(*run->file, *copy) || run->absorbed;
                    run->brought.append(one);
                } else if (problem != Problem::NoFile) {
                    run->tried.insert(one.mark, problem == Problem::Unreadable ? 0 : kGivenUp);
                }
                copy.reset();
                ::malloc_trim(0); // (what a file was in memory is many small pieces, which would stay with the process, and the next one is as large)
            }
            run->at = -1;
            run->newest = kdbx::newest(*run->file, until);
            run->ahead = kdbx::newest(*run->file, std::numeric_limits<qint64>::max()) > until;
        },
        [this, run] { opened(run); });
}

void Sync::opened(const std::shared_ptr<Run> &run)
{
    if (over(run))
        return;
    if (run->problem != Problem::None) {
        end(run, run->problem);
        return;
    }
    // (a date that is still to come was a clock that was wrong, here or there)
    run->older = !run->ahead && m_state.newest <= now() + kClockSlack && run->newest < m_state.newest;
    QList<Pair> pairs = m_state.pairs;
    for (Pair &pair : pairs)
        pair.named = pair.named && run->named.contains(pair.uuid);
    run->plan = std::make_unique<SyncPlan>(*run->file, run->items, pairs, now(), run->gone, run->older, m_state.begun, m_vault->plain());
    run->needed = run->plan->needed();
    readNext(run, 0);
}

void Sync::readNext(const std::shared_ptr<Run> &run, int at)
{
    if (at >= run->needed.size()) {
        compared(run);
        return;
    }
    m_vault->secret(run->needed.at(at), [this, run, at](Result result, QByteArray secret) {
        if (result == Result::Ok)
            run->secrets.insert(run->needed.at(at), QByteArray(secret.constData(), secret.size()));
        wipe(secret);
        if (over(run))
            return;
        if (result == Result::Locked || result == Result::Absent)
            end(run, result == Result::Locked ? Problem::VaultLocked : Problem::Vault);
        else
            readNext(run, at + 1); // (one that is gone meanwhile is left aside)
    });
}

void Sync::compared(const std::shared_ptr<Run> &run)
{
    run->plan->run(run->secrets);
    run->forget();
    if (run->file->readOnly() || (!run->plan->fileChanged && !run->absorbed))
        written(run);
    else
        write(run);
}

void Sync::write(const std::shared_ptr<Run> &run)
{
    work(
        [run, folder = m_folder, until = now() + kClockSlack, before = beforeWriting, last = beforeReplacing] {
            const QByteArray bytes = run->file->write();
            if (bytes.isEmpty()) {
                run->problem = Problem::Damaged;
                return;
            }
            if (before)
                before();
            // The file as it was before ours, as it was: one version, for a day when something went wrong.
            run->problem = writeAll(folder + QStringLiteral("/previous.kdbx"), run->bytes, true);
            if (run->problem != Problem::None)
                return;
            // Changing: another program wrote it while this one was thinking, and it is read again.
            run->problem = replace(run->path, bytes, &run->stamp, last, &run->kept);
            run->wrote = run->problem == Problem::None;
            if (run->wrote)
                run->newest = kdbx::newest(*run->file, until);
        },
        [this, run] {
            if (run->problem == Problem::Changing && ++run->tries < kMaxTries && run->turn == m_turn) {
                run->plan.reset();
                run->file.reset();
                list(run);
                return;
            }
            written(run);
        });
}

void Sync::written(const std::shared_ptr<Run> &run)
{
    if (over(run))
        return;
    if (run->plan->writes.isEmpty()) {
        settle(run);
        return;
    }
    if (!note(run))
        run->vaultProblem = Problem::CannotWrite;
    change(run, 0);
}

// Kept before the first write, and without it nothing is written: a process that ends between two of them leaves the Vault with passwords of the file that the
// state does not know, and the next run would take them for the person's own changes, later than what the file says meanwhile.
bool Sync::note(const std::shared_ptr<Run> &run)
{
    QHash<QString, qint64> made;
    for (const Entry &item : std::as_const(run->items))
        made.insert(item.id, item.made);
    const auto dated = [](const Pair &pair) { return QStringLiteral("%1 %2 %3 %4 %5 %6 %7%8").arg(pair.uuid, pair.item).arg(pair.itemMade).arg(pair.itemChanged).arg(pair.entryChanged).arg(pair.entryPlaced).arg(pair.unfit).arg(pair.apart); };
    // (beside what an earlier one had begun, which is not in the state yet either)
    const auto nameOf = [](const Pair &pair) { return QStringLiteral("%1 %2 %3 %4").arg(pair.uuid, pair.item).arg(pair.itemMade).arg(pair.entryChanged); };
    QSet<QString> known;
    for (const Pair &pair : std::as_const(m_state.begun))
        known.insert(nameOf(pair));
    const qsizetype before = m_state.begun.size();
    for (const SyncPlan::Write &one : std::as_const(run->plan->writes)) {
        const Pair pair{one.uuid, one.item, 0, one.entryChanged, made.value(one.item), one.entryPlaced};
        if ((run->wrote || !one.needsFile) && !known.contains(nameOf(pair)))
            m_state.begun.append(pair);
    }
    // What is the same on both sides already, in the file as it is on the disk: one of these that is deleted here before the next run was here. (Those that the
    // person is asked about stay as they are.)
    QList<Pair> same = run->wrote ? run->plan->settled + run->plan->waiting : run->plan->settled;
    same.removeIf([](const Pair &pair) { return pair.asked; });
    const auto itemOf = [](const Pair &pair) { return pair.item + QLatin1Char(' ') + QString::number(pair.itemMade); };
    QSet<QString> held, there;
    for (const Pair &pair : std::as_const(m_state.pairs)) {
        for (const QString &name : {pair.uuid, itemOf(pair)}) {
            if (pair.asked)
                held.insert(name);
        }
        there.insert(dated(pair));
    }
    same.removeIf([&](const Pair &pair) { return held.contains(pair.uuid) || held.contains(itemOf(pair)) || there.contains(dated(pair)); });
    QSet<QString> renewed;
    for (const Pair &pair : std::as_const(same))
        renewed << pair.uuid << itemOf(pair);
    m_state.pairs.removeIf([&](const Pair &pair) { return renewed.contains(pair.uuid) || renewed.contains(itemOf(pair)); });
    m_state.pairs += same;
    // And what the person is to be asked: this run puts right what told it.
    QSet<QString> asked;
    for (const Pair &pair : std::as_const(run->plan->settled)) {
        if (pair.asked)
            asked.insert(pair.uuid);
    }
    bool news = m_state.begun.size() > before || !same.isEmpty();
    for (Pair &pair : m_state.pairs) {
        if (!pair.asked && asked.contains(pair.uuid))
            pair.asked = news = true;
    }
    return !news || save();
}

// Each item is looked at again just before it is written over. What a browser saved since the run began stays, and the next run finds that both sides
// changed: the later one is kept, and the other one goes to the history.
void Sync::change(const std::shared_ptr<Run> &run, int at)
{
    QList<SyncPlan::Write> &writes = run->plan->writes;
    for (; at < writes.size() && writes.at(at).needsFile && !run->wrote; ++at)
        writes[at].uuid = QStringLiteral("-");
    if (at >= writes.size() || run->vaultProblem != Problem::None || run->turn != m_turn) {
        settle(run);
        return;
    }
    const auto next = [this, run, at](Result result) {
        if (result == Result::Ok)
            run->doneWrites.append(at);
        else
            run->vaultProblem = result == Result::Locked ? Problem::VaultLocked : Problem::Vault;
        if (!over(run))
            change(run, at + 1);
    };
    const auto write = [this, run, at, next] {
        const SyncPlan::Write &one = run->plan->writes.at(at);
        if (one.removes()) {
            m_vault->remove(one.item, next);
        } else if (one.attributes.isEmpty()) {
            m_vault->setSecret(one.item, one.secret, next);
        } else {
            m_vault->add(loginLabel(one.attributes), one.attributes, one.secret, [this, next, item = one.item](Result result) {
                // Another name: the old item goes once the new one is there.
                if (result == Result::Ok && !item.isEmpty())
                    m_vault->remove(item, next);
                else
                    next(result);
            });
        }
    };
    // What `right` says of the logins that have this name now, then what follows.
    const auto look = [this, run, at, next](const QString &profile, const QString &site, const QString &user, const std::function<bool(const QList<Entry> &)> &right, const std::function<void()> &then) {
        loginsNow(m_vault, profile, site, user, [this, run, at, next, right, then](Result result, const QList<Entry> &found) {
            if (over(run))
                return;
            if (run->turn != m_turn) {
                settle(run);
            } else if (result != Result::Ok) {
                next(result);
            } else if (right(found)) {
                then();
            } else {
                run->plan->writes[at].uuid = QStringLiteral("-");
                change(run, at + 1);
            }
        });
    };
    const SyncPlan::Write &one = writes.at(at);
    const auto name = [look, write, attributes = one.attributes] {
        if (attributes.isEmpty())
            write();
        else
            look(attributes.value(QStringLiteral("profile")), attributes.value(QStringLiteral("site")), attributes.value(QStringLiteral("user")), [](const QList<Entry> &found) { return found.isEmpty(); }, write);
    };
    const auto item = std::find_if(run->items.cbegin(), run->items.cend(), [&](const Entry &entry) { return entry.id == one.item; });
    if (item == run->items.cend())
        name();
    else
        look(item->profile, item->site, item->user,
             [item = *item](const QList<Entry> &found) { return std::any_of(found.cbegin(), found.cend(), [&](const Entry &entry) { return entry.id == item.id && entry.changed == item.changed; }); }, name);
}

// The dates that the Vault gave to what was written there, then the state.
void Sync::settle(const std::shared_ptr<Run> &run)
{
    m_vault->list(searches(), [this, run](Result result, const Vault::Contents &contents) {
        if (over(run))
            return;
        if (result != Result::Ok || contents.locked) {
            end(run, contents.locked ? Problem::VaultLocked : Problem::Vault);
            return;
        }
        QList<Entry> all;
        for (const Item &item : contents.items) {
            Entry entry;
            if (entryOf(item, &entry))
                all.append(entry);
        }
        readBack(run, all, 0);
    });
}

// What was written is read again, now that its date is known: a password that a browser saved since is not taken for the file's.
void Sync::readBack(const std::shared_ptr<Run> &run, const QList<Entry> &all, int at)
{
    const auto &writes = run->plan->writes;
    while (at < run->doneWrites.size() && writes.at(run->doneWrites.at(at)).removes())
        ++at;
    if (at >= run->doneWrites.size()) {
        settled(run, all);
        return;
    }
    const SyncPlan::Write &one = writes.at(run->doneWrites.at(at));
    const auto item = std::find_if(all.cbegin(), all.cend(), [&](const Entry &entry) {
        return one.attributes.isEmpty() ? entry.id == one.item
                                        : entry.profile == one.attributes.value(QStringLiteral("profile")) && entry.site == one.attributes.value(QStringLiteral("site")) && entry.user == one.attributes.value(QStringLiteral("user"));
    });
    if (item == all.cend()) {
        readBack(run, all, at + 1);
        return;
    }
    m_vault->secret(item->id, [this, run, all, at](Result result, QByteArray secret) {
        if (!over(run)) {
            const int write = run->doneWrites.at(at);
            if (result != Result::Ok || secret != run->plan->writes.at(write).secret)
                run->overtaken.insert(write);
            readBack(run, all, at + 1);
        }
        wipe(secret);
    });
}

void Sync::settled(const std::shared_ptr<Run> &run, const QList<Entry> &all)
{
    QHash<QString, Entry> items;
    QHash<QString, QString> names;
    for (const Entry &entry : all) {
        items.insert(entry.id, entry);
        names.insert(entry.profile + QLatin1Char('\n') + entry.site + QLatin1Char('\n') + entry.user, entry.id);
    }
    // What is the same on both sides now; the rest keeps what was known of it, and is looked at again the next time.
    QList<Pair> pairs = run->plan->settled;
    if (run->wrote)
        pairs += run->plan->waiting;
    QSet<QString> known, gone;
    QHash<QString, qint64> ours; // what this run wrote in the Vault
    for (const int at : std::as_const(run->doneWrites)) {
        const SyncPlan::Write &one = run->plan->writes.at(at);
        if (one.removes()) {
            gone.insert(one.item);
            continue;
        }
        const QString id = one.attributes.isEmpty() ? one.item
                                                    : names.value(one.attributes.value(QStringLiteral("profile")) + QLatin1Char('\n') + one.attributes.value(QStringLiteral("site")) + QLatin1Char('\n')
                                                                  + one.attributes.value(QStringLiteral("user")));
        if (items.contains(id)) {
            pairs.append({one.uuid, id, run->overtaken.contains(at) ? Pair::kSaved : items.value(id).changed, one.entryChanged, items.value(id).made, one.entryPlaced});
            ours.insert(id, items.value(id).changed);
        }
    }
    // (an item is its number and when it was made)
    const auto itemOf = [](const Pair &pair) { return pair.item + QLatin1Char(' ') + QString::number(pair.itemMade); };
    const auto there = [&](const Pair &pair) { return items.contains(pair.item) && items.value(pair.item).made == pair.itemMade; };
    for (const Pair &pair : std::as_const(pairs)) {
        known.insert(pair.uuid);
        known.insert(itemOf(pair));
    }
    // (what this run was to delete there is not deleted when the file could not be written)
    const QHash<QString, qint64> goneThere = run->wrote ? kdbx::gone(*run->file) : run->deleted;
    QSet<QString> tookAway; // by an earlier run, which did not say so
    for (const Pair &pair : std::as_const(m_state.begun)) {
        if (pair.uuid.isEmpty())
            tookAway.insert(itemOf(pair));
    }
    const bool stopped = run->turn != m_turn;
    for (const Pair &pair : std::as_const(m_state.pairs)) {
        // (deleted on one side, and on the other one by this run)
        const bool over = gone.contains(pair.item) || run->plan->letGo.contains(pair.uuid) || (!there(pair) && tookAway.contains(itemOf(pair))) || (run->wrote && !there(pair)) || (!there(pair) && goneThere.contains(pair.uuid));
        if (!known.contains(pair.uuid) && !known.contains(itemOf(pair)) && !over) {
            pairs.append(pair);
            // (a question of an earlier run, which is still the one that is shown only when this run did not end)
            pairs.last().named = pair.named && stopped;
        }
    }
    m_state.pairs = pairs;
    // What was not written after all is still as an earlier run may have left it.
    const bool whole = !stopped && run->doneWrites.size() == run->plan->writes.size();
    m_state.begun.removeIf([&](const Pair &pair) { return whole || pair.uuid.isEmpty() || known.contains(pair.uuid); });
    // (the number that is shown is that of the logins that an answer is for)
    m_state.gone = int(std::count_if(pairs.cbegin(), pairs.cend(), [](const Pair &pair) { return pair.named; }));
    m_state.unfit = run->plan->unfit;
    if (run->problem == Problem::None) {
        // The copies whose changes are in the file now go to the Trash; one that cannot go is not brought in again.
        for (const Copy &copy : std::as_const(run->brought)) {
            m_state.tried.remove(copy.mark);
            if (moveToTrashFails > 0 || !QFile::moveToTrash(copy.path))
                m_state.merged.append(copy.mark);
        }
        // Those that are not there any more are nobody's.
        QSet<QString> marks;
        for (const Copy &copy : std::as_const(run->copies))
            marks.insert(copy.mark);
        m_state.merged.removeIf([&](const QString &mark) { return !marks.contains(mark); });
        m_state.tried.removeIf([&](const auto &one) { return !marks.contains(one.key()); });
        if (!(run->read == m_state.stamp))
            m_state.older = run->older ? m_state.older + 1 : 0;
        m_state.newest = std::max(run->newest, m_state.newest <= now() + kClockSlack ? m_state.newest : 0);
        m_state.stamp = run->stamp;
        // What somebody else changed in the Vault during the run was not looked at: then the next run does not take this one for its word.
        QHash<QString, qint64> looked;
        for (const Entry &item : std::as_const(run->items))
            looked.insert(item.id, item.changed);
        // (one that was stopped does not say what it would have asked)
        bool quiet = whole && run->overtaken.isEmpty();
        for (const SyncPlan::Write &one : std::as_const(run->plan->writes))
            quiet = quiet && one.uuid != QLatin1String("-");
        for (const int at : std::as_const(run->doneWrites))
            looked.remove(run->plan->writes.at(at).item);
        looked.insert(ours);
        for (const Entry &item : std::as_const(all))
            quiet = quiet && looked.value(item.id, -1) == item.changed;
        for (auto it = looked.cbegin(); quiet && it != looked.cend(); ++it)
            quiet = items.contains(it.key());
        m_state.items = quiet ? digestOf(all) : QString();
    }
    const Problem done = stopped ? Problem::VaultLocked
        : run->problem != Problem::None               ? run->problem
        : run->vaultProblem != Problem::None          ? run->vaultProblem
        : run->plan->goneFromFile > 0                 ? Problem::GoneFromFile
        : run->plan->goneFromVault > 0                ? Problem::GoneFromVault
        : run->file->readOnly()                       ? Problem::ReadOnly
        : m_state.older >= kOften                     ? Problem::Behind
                                                      : Problem::None;
    // Another program wrote the file at the last moment: what it wrote is a copy now, and is brought in at once.
    if (!std::exchange(run->kept, false) || stopped || run->problem != Problem::None || run->vaultProblem != Problem::None || ++run->tries >= kMaxTries) {
        end(run, done);
        return;
    }
    keepResult(done);
    emit changed();
    run->count();
    run->plan.reset();
    run->file.reset();
    run->doneWrites.clear();
    run->overtaken.clear();
    run->wrote = false;
    run->gone = SyncPlan::Gone::Ask;
    list(run);
}

void Sync::end(const std::shared_ptr<Run> &run, Problem problem)
{
    if (on()) {
        for (const QString &mark : std::as_const(run->counted)) {
            if (const auto it = m_state.tried.find(mark); it != m_state.tried.end() && run->tried.contains(mark))
                *it = std::max(*it, run->tried.value(mark));
            else
                uncount(mark);
        }
        if (problem == Problem::None || problem == Problem::Copy) {
            const bool left = std::any_of(run->copies.cbegin(), run->copies.cend(), [this](const Copy &copy) { return m_state.tried.value(copy.mark) >= kGivenUp; });
            problem = left ? Problem::Copy : Problem::None;
        }
        if (!run->counted.isEmpty() || !run->doneWrites.isEmpty() || problem != Problem::VaultLocked)
            keepResult(problem);
    }
    run->count();
    Report report = run->sum;
    report.problem = problem;
    m_run.reset();
    run->plan.reset();
    if (std::exchange(run->file, nullptr))
        ::malloc_trim(0);
    m_lock.reset();
    m_running = false;
    emit changed();
    emit finished(report);
    if (std::exchange(m_again, false) && on() && !m_running)
        start();
}

} // namespace passwords
