#include "backend.h"
#include <QStringDecoder>

#include <algorithm>
#include <cmath>
#include <cerrno>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <unistd.h>
#include <numeric>

#include "runmode.h"
#include "shellcall.h"
// The session's default applications: Files' one writer (DefaultApps::writeSessionDefaults), shared (owner report 2026-11-22).
#include "files/src/applicationslogic.h"

#include <QCollator>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <mutex>
#include <QThreadPool>
#include <QJsonObject>
#include <QThread>
#include <QElapsedTimer>
#include <QProcess>
#include <QProcessEnvironment>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSaveFile>
#include <QScreen>
#include <QSet>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QTemporaryDir>
#include <QTimeZone>
#include <QUuid>
#include <QDateTime>
#include <QLocale>
#include <QTimer>

#include "busjobs.h"
#include "colorprofiles.h"
#include "fontfiles.h"
#include "mocatalog.h"
#include "accounts.h"
#include "connectbus.h"
#include "qtbuscaller.h"
#include "systemguard.h"
#include "../../../ui/i18n/translationloader.h"


#ifndef GRASSFIELD_DEV_BINDINGS
#define GRASSFIELD_DEV_BINDINGS ""
#endif

namespace {
constexpr qint64 kMaxRead = 4 * 1024 * 1024;
constexpr int kRunTimeoutMs = 3000;
constexpr int kMaxReason = 160;
constexpr int kMaxDetail = 400; // the raw text behind a page's Show Details (failureDetail)
constexpr int kQueryJobMs = 10000;  // a D-Bus state read: past this the page gets "timed out"
constexpr int kActionJobMs = 60000; // a D-Bus action: its look-ups are 3 s reads (kReadMs), then exactly one call of up to kActMs (30 s)
constexpr int kPrivilegedJobMs = 370000; // three calls that may each wait for the polkit dialog (kPrivilegedMs, 120 s): Add Printer, ADR-0030
// A join followed until it is up (systembus.h awaitActivation): a polkit dialog for a new profile (120 s), the session's password
// sheet while NetworkManager asks for secrets (150 s), the activation itself (30 s) and a failed join's Delete (120 s).
constexpr int kJoinJobMs = 440000;
constexpr int kNetworkPollMs = 250;
constexpr int kUpdateCheckMs = 200000;   // the checker stops itself after 180 s (SIGTERM, then SIGKILL 5 s later): U1
// fprintd's enrolment (ADR-0045 OC-0.7): it ends itself after a minute without a status from the reader (the person left), and
// the job gets room for Claim and EnrollStart, which may each wait for the polkit dialog (120 s), and for a slow enrolment.
// It also ends 300 s after EnrollStart answered whatever the reader sends (someone else's touches cannot keep it going), well
// before the job's own limit, so a job the jobs gave up on has always ended by itself (security review of ADR-0045, L-5).
constexpr int kEnrollIdleMs = 60000;
constexpr int kEnrollTotalMs = 300000;
constexpr int kEnrollJobMs = 600000;
// A Keep still waiting when the window closes: the shell answers within a moment (it applies the mark on the file's change).
constexpr qint64 kKeepAtExitMs = 1500;
constexpr unsigned long kKeepPollMs = 50;

// Every tool runs in the C locale: the parsers (qml/System.js) read the English, untranslated output.
QProcessEnvironment cLocaleEnvironment()
{
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    env.insert(QStringLiteral("LANG"), QStringLiteral("C"));
    env.remove(QStringLiteral("LANGUAGE"));
    return env;
}

const QString kConnectSet = QStringLiteral("/usr/lib/grassfield/grassfield-connect-set");

// The tool's own words about a failure: the first non-empty line of stderr, else of stdout (bluetoothctl reports errors there).
// English and a developer's (wpctl, bluetoothctl, pkexec): the journal and Show Details only, never the reason a page shows.
QString toolMessage(const QByteArray &err, const QByteArray &out)
{
    for (const QByteArray &src : {err, out}) {
        for (const QString &line : QString::fromUtf8(src).split(QLatin1Char('\n'))) {
            QString t = line.simplified();
            t.remove(QRegularExpression(QStringLiteral("[\\x00-\\x1f\\x7f]")));
            if (!t.isEmpty())
                return t.left(kMaxReason);
        }
    }
    return QString();
}

// The person closed the password request (pkexec's exit 126, "Request dismissed", and what Grassfield's own tools say of it): no
// failure to report, whatever the page. SystemService.cancelMark; nothing is shown for it.
const QString kCancelled = QStringLiteral("\u0001cancelled");

bool closedByPerson(const QString &message)
{
    static const QRegularExpression dismissed(QStringLiteral("request dismissed|password request was dismissed"), QRegularExpression::CaseInsensitiveOption); // i18n-ignore: a match on the tool's English
    return dismissed.match(message).hasMatch();
}

// The written reason for a tool that ended with an error, from what it said (UI audit 2026-12-09, section 10.6: one written,
// translated sentence per kind of failure): refused by the system (polkit, permissions), or not done.
QString writtenToolFailure(const QString &message)
{
    static const QRegularExpression refused(QStringLiteral("not authori[sz]ed|not allowed|permission denied|access denied|authentication failed|dismissed"), // i18n-ignore: a match on the tool's English
                                            QRegularExpression::CaseInsensitiveOption);
    if (closedByPerson(message))
        return kCancelled;
    if (refused.match(message).hasMatch())
        return QCoreApplication::translate("SystemBus", "not allowed: the system refused the request");
    return QCoreApplication::translate("SystemBus", "the system did not complete it");
}

// The written reason for grassfield-connect-set's exit status (ADR-0103 D5; its header lists them). Its 6 covers a password request that
// was closed and one that was refused: pkexec's own line, which it lets through, tells the two apart.
QString writtenConnectFailure(int code, const QString &errors)
{
    switch (code) {
    case 3:
        return QCoreApplication::translate("SystemBus", "another installation is running");
    case 4:
        return QCoreApplication::translate("SystemBus", "the last system update did not finish: update the system first");
    case 5:
        return QCoreApplication::translate("SystemBus", "KDE Connect cannot be installed on this system as it is: update the system first");
    case 6:
        if (closedByPerson(errors))
            return kCancelled;
        return QCoreApplication::translate("SystemBus", "not allowed: the system refused the request");
    case 7:
        return QCoreApplication::translate("SystemBus", "KDE Connect cannot be installed without the Grassfield Store: install one or the other first");
    }
    return QCoreApplication::translate("SystemBus", "the system did not complete it");
}

QString resolveConfigFile()
{
    // GRASSFIELD_CONFIG_HOME wins, like the shell; else $XDG_CONFIG_HOME/grassfield (runmode.h).
    return grassfield::apps::runmode::configDir() + "/grassfield.json";
}

QString resolveBindingsFile()
{
    // Installed file first; GRASSFIELD_CONFIG_DIR (set in the dev session) and the build-time
    // repository path serve a repo session.
    const QString installed = QStringLiteral("/usr/share/grassfield/hypr/grassfield/bindings.lua");
    if (QFile::exists(installed))
        return installed;
    const QString dir = qEnvironmentVariable("GRASSFIELD_CONFIG_DIR");
    const QStringList dev = {dir.isEmpty() ? QString() : dir + "/grassfield/bindings.lua", QStringLiteral(GRASSFIELD_DEV_BINDINGS)};
    for (const QString &c : dev) {
        if (!c.isEmpty() && QFile::exists(c))
            return c;
    }
    return installed;
}
} // namespace

struct Backend::EntryReads {
    std::mutex lock;
    Backend *target = nullptr;
    struct Read {
        qint64 size = -1;
        qint64 mtime = 0;
        QString text;
    };
    QHash<QString, Read> cache; // path -> what was read
};

Backend::Backend(QObject *parent)
    : QObject(parent)
    , m_configFile(resolveConfigFile())
    , m_bindingsFile(resolveBindingsFile())
    , m_dev(grassfield::settings::devSession())
{
    grassfield::settings::registerBusTypes();
    m_bus = std::make_unique<Bus>();
    m_entryReads = std::make_shared<EntryReads>();
    m_entryReads->target = this;
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, &Backend::onPath);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &Backend::onPath);
    // A Keep waiting for the shell (keepDisplayTrial) is settled by the state file's changes, whatever page is shown.
    m_keepTimer = new QTimer(this);
    m_keepTimer->setSingleShot(true);
    connect(m_keepTimer, &QTimer::timeout, this, [this] {
        if (settleDisplayKeep() || m_keepId.isEmpty())
            return;
        // The answer may still come (a slow or busy computer): it is taken then, and said (audit 2, A2a-16).
        m_keepLate = true;
        const QString id = m_keepId;
        emit displayKeepSettled(id, QStringLiteral("silent"), QString());
    });
    m_elevator = QStringLiteral("/usr/bin/pkexec");
    m_connectSet = kConnectSet;
    m_dropped.follow(QCoreApplication::instance());
    connect(this, &Backend::fileChanged, this, [this](const QString &path) {
        if (!m_keepId.isEmpty() && path == displaysStateFile())
            settleDisplayKeep();
    });
    if (m_dev) {
        // The dev binary sits in <worktree>/.dev/build: the helper next to it, the cache and the pictures under .dev.
        const QString dev = QDir(QCoreApplication::applicationDirPath() + QStringLiteral("/..")).canonicalPath();
        m_devRoot = QFileInfo(dev).dir().absolutePath();
        m_wallpaperTool = QCoreApplication::applicationDirPath() + QStringLiteral("/grassfield-wallpaper");
        m_wallpaperCache = dev + QStringLiteral("/cache/wallpapers");
        m_backupTool = QCoreApplication::applicationDirPath() + QStringLiteral("/grassfield-backup");
        m_agendaTool = QCoreApplication::applicationDirPath() + QStringLiteral("/grassfield-agenda");
        const QString pictures = grassfield::apps::runmode::devValue("PICTURES_DIR");
        m_picturesDir = pictures.isEmpty() ? dev + QStringLiteral("/wallpapers") : pictures;
        // Under .dev, where the dev guard lets a wallpaper be (the package installs them under /usr/share).
        m_wallpaperPhotosDir = dev + QStringLiteral("/photos");
    } else {
        m_wallpaperTool = QStringLiteral("/usr/lib/grassfield/grassfield-wallpaper");
        m_backupTool = QStringLiteral("/usr/lib/grassfield/grassfield-backup");
        m_agendaTool = QStringLiteral("/usr/lib/grassfield/grassfield-agenda");
        const QString xdg = qEnvironmentVariable("XDG_CACHE_HOME");
        m_wallpaperCache = (xdg.isEmpty() ? QDir::homePath() + QStringLiteral("/.cache") : xdg) + QStringLiteral("/grassfield/wallpapers");
        const QString pictures = grassfield::apps::runmode::devValue("PICTURES_DIR");
        m_picturesDir = pictures.isEmpty() ? QStandardPaths::writableLocation(QStandardPaths::PicturesLocation) : pictures;
        m_wallpaperPhotosDir = QStringLiteral("/usr/share/grassfield/wallpapers/photos");
    }
}

QString Backend::wallpaperStatusFile() const
{
    return QFileInfo(m_configFile).absolutePath() + QStringLiteral("/wallpaper-state.json");
}

QString Backend::wallpaperRecentFile() const
{
    return QFileInfo(m_configFile).absolutePath() + QStringLiteral("/wallpaper-recent.json");
}

struct Backend::Bus {
    grassfield::settings::SystemBusConnection connection;
    grassfield::settings::BusJobs jobs{[this] { return connection.caller(); }};
    // The session bus: the user's own service manager (Login Items).
    grassfield::settings::SystemBusConnection sessionConnection{QDBusConnection::SessionBus, QStringLiteral("gf-settings-session-bus")}; // i18n-ignore: a connection name
    grassfield::settings::BusJobs sessionJobs{[this] { return sessionConnection.caller(); }};
};

Backend::~Backend()
{
    // No answer of a .desktop read reaches this object once it goes (a read still running posts nowhere).
    {
        std::lock_guard<std::mutex> hold(m_entryReads->lock);
        m_entryReads->target = nullptr;
    }
    // A Keep the shell has not answered yet (the window closed right after Keep): its answer comes within a moment, and
    // displays.conf is written then; without one in kKeepAtExitMs nothing is (the shell's countdown takes the trial back).
    if (!m_keepId.isEmpty()) {
        QElapsedTimer waited;
        waited.start();
        while (!settleDisplayKeep() && !m_keepId.isEmpty() && waited.elapsed() < kKeepAtExitMs)
            QThread::msleep(kKeepPollMs);
    }
    // Never destroy a running QProcess. This comes first: the D-Bus jobs below may abandon the process (_Exit), which skips every
    // destructor, and a wpctl or the wallpaper helper still running would be left behind.
    const auto procs = findChildren<QProcess *>(QString(), Qt::FindDirectChildrenOnly);
    for (QProcess *p : procs) {
        p->disconnect(this);
        if (p->state() != QProcess::NotRunning) {
            p->kill();
            p->waitForFinished(1000);
        }
    }
    // An enrolment under way stops at its next quarter-second wait and releases the reader (fprintd would anyway once this
    // process leaves the bus).
    stopEnroll();
    m_bus.reset(); // waits for a D-Bus job a moment at most, then abandons it (busjobs.h): the window closes promptly
}

void Backend::start(const QStringList &argv, const QString &tag, int timeoutMs, Track track)
{
    start(argv, tag, timeoutMs, track, cLocaleEnvironment());
}

void Backend::start(const QStringList &argv, const QString &tag, int timeoutMs, Track track, const QProcessEnvironment &env,
                    const std::function<QString(const QByteArray &)> &reduce)
{
    auto *p = new QProcess(this);
    // Once, whichever way the process ends: the query or action it held is over.
    const auto settle = [this, tag, track] {
        if (track == Track::Query)
            m_queries.end(tag);
        else if (track == Track::Action)
            endAction(tag);
    };
    p->setProcessEnvironment(env);
    auto *timer = new QTimer(p);
    timer->setSingleShot(true);
    connect(timer, &QTimer::timeout, p, [p] {
        p->setProperty("timedOut", true);
        p->kill();
    });
    const QString program = argv.first();
    connect(p, &QProcess::errorOccurred, this, [this, p, tag, settle, program](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) {
            settle();
            fail(tag, QCoreApplication::translate("SystemBus", "a program it needs is missing"), program + QStringLiteral(": ") + p->errorString());
            emit finished(tag, false, QString());
            p->deleteLater();
        }
    });
    connect(p, &QProcess::finished, this, [this, p, tag, settle, reduce, program, argv](int code, QProcess::ExitStatus status) {
        settle();
        const QByteArray out = p->readAllStandardOutput();
        const QByteArray errors = p->readAllStandardError();
        const bool ok = status == QProcess::NormalExit && (code == 0 || grassfield::settings::isEmptyAnswer(argv, code, errors));
        if (!ok) {
            if (p->property("timedOut").toBool()) {
                fail(tag, QCoreApplication::translate("SystemBus", "timed out"), program + QStringLiteral(": stopped after its time limit")); // i18n-ignore: a log line
            } else {
                // grassfield-connect-set speaks last, after pacman and its own helper.
                const bool connect = program == kConnectSet;
                const QByteArray err = errors.trimmed();
                const QString message = toolMessage(connect ? err.mid(err.lastIndexOf('\n') + 1) : errors, out);
                const QString said = message.isEmpty() ? QStringLiteral("exit status %1").arg(code) : message; // i18n-ignore: a log line
                fail(tag, connect ? writtenConnectFailure(code, QString::fromUtf8(errors)) : writtenToolFailure(message), program + QStringLiteral(": ") + said);
            }
        }
        emit finished(tag, ok, reduce ? reduce(out) : QString::fromUtf8(out));
        p->deleteLater();
    });
    p->start(program == kConnectSet ? m_connectSet : program, argv.mid(1), QIODevice::ReadOnly);
    timer->start(timeoutMs);
}

// Every failure a page hears of: the written reason it shows, and the tool's or the service's own words (`detail`, "" for none)
// to the journal first, then to the page for its Show Details (failureDetail before failed).
void Backend::fail(const QString &tag, const QString &reason, const QString &detail)
{
    // Once per tag while the same failure repeats (a page that polls a missing service would fill the journal).
    const QString line = detail.isEmpty() ? reason : reason + QStringLiteral(" | ") + detail;
    if (m_loggedFailures.value(tag) != line) {
        m_loggedFailures.insert(tag, line);
        qWarning().noquote() << "settings:" << tag << "failed:" << line;
    }
    if (!detail.isEmpty())
        emit failureDetail(tag, detail.left(kMaxDetail));
    emit failed(tag, reason);
}

// A command that names the wallpaper helper runs only as one of the vectors of systemguard.h::isWallpaperQuery, with the
// helper at its exact path, in every session.
bool Backend::wallpaperAllowed(const QStringList &argv) const
{
    return grassfield::settings::isWallpaperQuery(argv, {m_wallpaperTool, m_wallpaperCache, m_devRoot});
}

void Backend::query(const QStringList &argv, const QString &tag, int timeoutMs, bool shared)
{
    const bool helper = !argv.isEmpty() && grassfield::settings::namesWallpaperTool(argv.first());
    if (argv.isEmpty() || (helper ? !wallpaperAllowed(argv) : (m_dev && !grassfield::settings::isReadOnlyQuery(argv)))) {
        if (!argv.isEmpty())
            qWarning().noquote() << "dev guard: refused a command that is not a read-only query:" << argv.first();
        emit finished(tag, false, QString());
        return;
    }
    if (argv == QStringList{kConnectSet} && !connectFixture().isEmpty()) {
        answerFrom(tag, connectFixture(), QStringLiteral("way"));
        return;
    }
    // Only by opt-in: a caller that counts its requests needs one answer each (counter-review of PR #6: a thumbnail asked for
    // again while in flight left WallpaperPage's count one too high, and after two such requests no thumbnail loaded).
    if (!shared) {
        start(argv, tag, timeoutMs, Track::None);
        return;
    }
    // A page shown again asks for what still runs (Storage's counts, up to two minutes each): it gets that answer.
    const QString key = argv.join(QChar(0x1f));
    if (m_queries.runs(tag, key))
        return;
    start(argv, tag, timeoutMs, m_queries.begin(tag, key) ? Track::Query : Track::None);
}

void Backend::readOnlyQuery(const QStringList &argv, const QString &tag, int timeoutMs, bool shared)
{
    // A query whose answer is a secret (systemguard.h isPrivateQuery: Share Network's QR code) runs in a real session only.
    if (!grassfield::settings::isReadOnlyQuery(argv) && (m_dev || !grassfield::settings::isPrivateQuery(argv))) {
        if (!argv.isEmpty())
            qWarning().noquote() << (m_dev && grassfield::settings::isPrivateQuery(argv) ? "dev guard: refused a query that answers with a secret:"
                                                                                         : "refused a read-only query that is not one:")
                                 << argv.first();
        emit finished(tag, false, QString());
        return;
    }
    query(argv, tag, timeoutMs, shared);
}

qint64 Backend::installedBytes(const QByteArray &pacmanQi)
{
    static const QHash<QByteArray, double> units{{"B", 1.0}, {"KiB", 1024.0}, {"MiB", 1048576.0}, {"GiB", 1073741824.0}, {"TiB", 1099511627776.0}};
    double sum = 0;
    for (const QByteArray &raw : pacmanQi.split('\n')) {
        if (!raw.startsWith("Installed Size")) // i18n-ignore: pacman -Qi field name
            continue;
        const int colon = raw.indexOf(':');
        const QList<QByteArray> parts = colon < 0 ? QList<QByteArray>{} : raw.mid(colon + 1).simplified().split(' ');
        if (raw.left(colon).trimmed() != "Installed Size" || parts.size() != 2 || !units.contains(parts.at(1))) // i18n-ignore: pacman -Qi field name
            continue;
        bool ok = false;
        const double value = parts.at(0).toDouble(&ok);
        if (ok && value >= 0)
            sum += value * units.value(parts.at(1));
    }
    return qint64(std::llround(sum));
}

void Backend::installedSize(const QString &tag, int timeoutMs)
{
    const QStringList argv{QStringLiteral("pacman"), QStringLiteral("-Qi")};
    if (!grassfield::settings::isReadOnlyQuery(argv)) {
        emit finished(tag, false, QString());
        return;
    }
    const QString key = argv.join(QChar(0x1f));
    if (m_queries.runs(tag, key))
        return;
    start(argv, tag, timeoutMs, m_queries.begin(tag, key) ? Track::Query : Track::None, cLocaleEnvironment(),
          [](const QByteArray &out) { return QString::number(installedBytes(out)); });
}

bool Backend::beginAction(const QString &tag, const QString &what)
{
    if (!m_actions.begin(tag, what)) {
        qWarning().noquote() << "refused" << what << "while the previous action of" << tag << "still runs";
        return false;
    }
    emit pendingActionsChanged();
    return true;
}

void Backend::endAction(const QString &tag)
{
    m_actions.end(tag);
    emit pendingActionsChanged();
}

bool Backend::act(const QString &what, const QStringList &argv, const QString &tag, int timeoutMs)
{
    if (m_dev) {
        qInfo().noquote() << "dev guard:" << what << "suppressed";
        emit suppressed(what);
        return false;
    }
    if (!grassfield::settings::isAllowedAction(argv)) {
        qWarning().noquote() << "refused an action with an unknown program:" << what;
        return false;
    }
    // One at a time per tag when it may wait for a password (a page shown again cannot start a second prompt) or takes minutes.
    const bool latch = grassfield::settings::runsAlone(argv);
    if (latch && !beginAction(tag, what))
        return false;
    start(argv, tag, grassfield::settings::actionTimeoutMs(argv, timeoutMs), latch ? Track::Action : Track::None);
    return true;
}

bool Backend::launch(const QString &what, const QStringList &argv)
{
    if (m_dev) {
        qInfo().noquote() << "dev guard:" << what << "suppressed";
        emit suppressed(what);
        return false;
    }
    if (!grassfield::settings::isLaunch(argv) && !grassfield::settings::isRevealInFiles(argv, homeDir())) {
        qWarning().noquote() << "refused a launch that is not one of Settings':" << what;
        return false;
    }
    // Omarchy's terminal and grassfield-session-end speak to the user: the session's own language, not the C locale.
    QProcess p;
    p.setProgram(argv.first());
    p.setArguments(argv.mid(1));
    p.setStandardInputFile(QProcess::nullDevice());
    p.setStandardOutputFile(QProcess::nullDevice());
    p.setStandardErrorFile(QProcess::nullDevice());
    if (!p.startDetached()) {
        qWarning().noquote() << "could not start" << what;
        return false;
    }
    return true;
}

bool Backend::omarchyUpdate() const
{
    return !QStandardPaths::findExecutable(QStringLiteral("omarchy-launch-floating-terminal-with-presentation")).isEmpty()
        && !QStandardPaths::findExecutable(QStringLiteral("omarchy-update")).isEmpty();
}

bool Backend::reportTool() const
{
    return QFileInfo(QStringLiteral("/usr/lib/grassfield/grassfield-report")).isExecutable();
}

bool Backend::backupTool() const
{
    return !backupFixture().isEmpty() || (QFileInfo(m_backupTool).isExecutable() && (m_dev || QFileInfo(QStringLiteral("/usr/bin/restic")).isExecutable()));
}

QString Backend::backupFixture()
{
    return grassfield::apps::runmode::devValue("BACKUP_FIXTURE");
}

bool Backend::backup(const QString &verb, const QStringList &args, const QVariantMap &request, const QString &tag)
{
    using namespace grassfield::settings;
    return askTool({QStringLiteral("backup"), m_backupTool, backupFixture()}, isBackupCall(verb, args, !request.isEmpty()), isBackupQuery(verb), verb, args, request, tag, // i18n-ignore: a word of a log line
                   backupTimeoutMs(verb));
}

bool Backend::agendaTool() const
{
    return !agendaFixture().isEmpty() || QFileInfo(m_agendaTool).isExecutable();
}

QString Backend::agendaFixture()
{
    return grassfield::apps::runmode::devValue("AGENDA_FIXTURE");
}

bool Backend::agenda(const QString &verb, const QStringList &args, const QVariantMap &request, const QString &tag)
{
    using namespace grassfield::settings;
    return askTool({QStringLiteral("agenda"), m_agendaTool, agendaFixture()}, isAgendaCall(verb, args, !request.isEmpty()), isAgendaQuery(verb), verb, args, request, tag, // i18n-ignore: a word of a log line
                   agendaTimeoutMs(verb));
}

bool Backend::askTool(const Tool &tool, bool allowed, bool query, const QString &verb, const QStringList &args, const QVariantMap &request, const QString &tag, int timeoutMs)
{
    if (m_dev && !query) {
        qInfo().noquote() << "dev guard:" << tool.what << verb << "suppressed"; // i18n-ignore: a log line
        emit suppressed(verb);
        return false;
    }
    if (!allowed) {
        qWarning().noquote() << "refused a call of" << tool.what << "that is not one of Settings':" << verb; // i18n-ignore: a log line
        return false;
    }
    if (!tool.fixture.isEmpty()) {
        const QVariantMap r = readText(tool.fixture);
        const bool ok = r.value(QStringLiteral("ok")).toBool();
        const QString text = r.value(QStringLiteral("text")).toString();
        QTimer::singleShot(0, this, [this, tag, ok, text] { emit finished(tag, ok, text); });
        return true;
    }
    if (!query && !beginAction(tag, verb))
        return false;
    askProgram(tool.program, QStringList{verb} + args, request.isEmpty() ? QByteArray() : QJsonDocument(QJsonObject::fromVariantMap(request)).toJson(QJsonDocument::Compact), verb, tag,
               !query, timeoutMs);
    return true;
}

void Backend::askProgram(const QString &program, const QStringList &args, const QByteArray &input, const QString &verb, const QString &tag, bool pending, int timeoutMs)
{
    // Not start(): the answer is JSON whatever the exit status, a refusal is a reason of its own that the page words, and the program
    // writes the recovery sheet and names folders in the session's language, so it keeps the environment.
    auto *p = new QProcess(this);
    const auto answer = [this, p, tag, pending](bool ok, const QString &out) {
        if (pending)
            endAction(tag);
        emit finished(tag, ok, out);
        p->deleteLater();
    };
    auto *timer = new QTimer(p);
    timer->setSingleShot(true);
    connect(timer, &QTimer::timeout, p, [p] { p->kill(); });
    connect(p, &QProcess::errorOccurred, this, [answer, verb](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart)
            return;
        qWarning().noquote() << "settings: the program of" << verb << "could not start"; // i18n-ignore: a log line
        answer(false, QStringLiteral("{\"ok\":false,\"reason\":\"program\"}"));
    });
    connect(p, &QProcess::finished, this, [this, p, answer, verb](int code, QProcess::ExitStatus status) {
        const QByteArray out = p->readAllStandardOutput();
        const QByteArray said = p->readAllStandardError().trimmed().left(2048); // the program's own line for the journal: a reason, never a key
        // pkexec's own statuses: the person closed the dialog, or polkit said no.
        if (p->program() == m_elevator && status == QProcess::NormalExit && (code == 126 || code == 127)) {
            answer(false, code == 126 ? QStringLiteral("{\"ok\":false,\"reason\":\"cancelled\"}") : QStringLiteral("{\"ok\":false,\"reason\":\"denied\"}"));
            return;
        }
        if (!said.isEmpty())
            qWarning().noquote() << "settings:" << verb << QString::fromUtf8(said);
        answer(status == QProcess::NormalExit && code == 0, QString::fromUtf8(out));
    });
    p->start(program, args);
    if (!input.isEmpty())
        p->write(input);
    p->closeWriteChannel();
    timer->start(timeoutMs);
}

bool Backend::snapshotTool() const
{
    if (!snapshotFixture().isEmpty())
        return true;
    const auto runs = [](const QString &path) { return QFileInfo(path).isExecutable(); };
    return runs(QStringLiteral("/usr/bin/pkexec")) && runs(QStringLiteral("/usr/lib/grassfield/grassfield-snapshot-helper")) && runs(QStringLiteral("/usr/bin/snapper"))
        && QFileInfo::exists(QStringLiteral("/etc/snapper/configs/root"));
}

QString Backend::snapshotFixture()
{
    return grassfield::apps::runmode::devValue("SNAPSHOT_FIXTURE");
}

int Backend::runningSnapshot() const
{
    return grassfield::settings::runningSnapshotOf(readText(QStringLiteral("/proc/cmdline")).value(QStringLiteral("text")).toString());
}

bool Backend::snapshots(const QString &verb, int number, const QString &tag)
{
    const QStringList argv = grassfield::settings::snapshotCommand(verb, number);
    if (argv.isEmpty()) {
        qWarning().noquote() << "refused a snapshot call that is not one of Settings':" << verb; // i18n-ignore: a log line
        return false;
    }
    if (m_dev) {
        if (verb == QLatin1String("list") && !snapshotFixture().isEmpty()) {
            const QVariantMap r = readText(snapshotFixture());
            QTimer::singleShot(0, this, [this, tag, r] { emit finished(tag, r.value(QStringLiteral("ok")).toBool(), r.value(QStringLiteral("text")).toString()); });
            return true;
        }
        qInfo().noquote() << "dev guard: snapshot" << verb << "suppressed"; // i18n-ignore: a log line
        emit suppressed(verb);
        return false;
    }
    if (!beginAction(tag, verb))
        return false;
    // The time a person has to give the password. Past it the program is root's: Settings cannot end it, and it answers by itself,
    // since each of its steps is bounded.
    constexpr int kPromptMs = 130000;
    askProgram(m_elevator, argv.mid(1), QByteArray(), verb, tag, true, kPromptMs);
    return true;
}

bool Backend::updateRunner() const
{
    return QFileInfo(QStringLiteral("/usr/lib/grassfield/grassfield-update-run")).isExecutable()
        && QFileInfo(QStringLiteral("/usr/lib/grassfield/grassfield-update-helper")).isExecutable()
        && QFileInfo(QStringLiteral("/usr/bin/pkexec")).isExecutable();
}

QVariantMap Backend::userFolders() const
{
    const auto path = [](QStandardPaths::StandardLocation where) { return QDir::cleanPath(QStandardPaths::writableLocation(where)); };
    return {{QStringLiteral("documents"), path(QStandardPaths::DocumentsLocation)},
            {QStringLiteral("downloads"), path(QStandardPaths::DownloadLocation)},
            {QStringLiteral("desktop"), path(QStandardPaths::DesktopLocation)},
            {QStringLiteral("pictures"), path(QStandardPaths::PicturesLocation)},
            {QStringLiteral("music"), path(QStandardPaths::MusicLocation)},
            {QStringLiteral("videos"), path(QStandardPaths::MoviesLocation)},
            {QStringLiteral("trash"), path(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash")}};
}

QString Backend::softwareUpdateFile() const
{
    return grassfield::apps::runmode::stateDir() + QStringLiteral("/software-update.json");
}

void Backend::openEmojiPanel()
{
    grassfield::apps::openEmojiPanel();
}

QStringList Backend::shellIpc(const QString &tag, QProcessEnvironment *env)
{
    const QStringList ipc = grassfield::apps::runmode::shellIpcArgs();
    if (ipc.isEmpty()) {
        // Answered on the next turn of the event loop, like a run: the pane asks while it is being built (its Component.onCompleted),
        // before its connections to this signal exist, and a refusal emitted at once was lost and left it on "Checking" for good.
        const QString refusal = grassfield::apps::runmode::shellIpcRefusal().left(kMaxReason);
        QTimer::singleShot(0, this, [this, tag, refusal] {
            fail(tag, QCoreApplication::translate("SystemBus", "this development session has no shell to ask"), refusal);
            emit finished(tag, false, QString());
        });
        return {};
    }
    // The running shell is named by its directory (-p), never by a configuration Quickshell would look up from QS_*.
    *env = cLocaleEnvironment();
    for (const QString &key : env->keys()) {
        if (key.startsWith(QLatin1String("QS_")))
            env->remove(key);
    }
    // A UTF-8 one: in the C locale Quickshell writes a warning about it on its standard output, before the shell's answer.
    env->insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8"));
    env->insert(QStringLiteral("LANG"), QStringLiteral("C.UTF-8"));
    return ipc;
}

void Backend::askShellToCheck(const QString &tag)
{
    QProcessEnvironment env;
    const QStringList ipc = shellIpc(tag, &env);
    if (ipc.isEmpty())
        return;
    start(QStringList{QStringLiteral("qs")} + ipc + QStringList{QStringLiteral("update"), QStringLiteral("check"), QStringLiteral("user")}, tag,
          grassfield::apps::runmode::kShellIpcMs, Track::None, env);
}

void Backend::askShellForLayoutEditor(const QString &tag)
{
    QProcessEnvironment env;
    const QStringList ipc = shellIpc(tag, &env);
    if (ipc.isEmpty())
        return;
    start(QStringList{QStringLiteral("qs")} + ipc + QStringList{QStringLiteral("layouts"), QStringLiteral("edit")}, tag, grassfield::apps::runmode::kShellIpcMs, Track::None, env);
}

void Backend::askShellForWirelessDisplay(bool on, const QString &tag)
{
    QProcessEnvironment env;
    const QStringList ipc = shellIpc(tag, &env);
    if (ipc.isEmpty())
        return;
    // Each call in full: the inventory of the shell's IPC reads them here (tests/security/ipc_inventory.sh).
    const QStringList asked = on ? ipc + QStringList{QStringLiteral("wirelessDisplay"), QStringLiteral("open")}
                                 : ipc + QStringList{QStringLiteral("wirelessDisplay"), QStringLiteral("disconnect")};
    start(QStringList{QStringLiteral("qs")} + asked, tag, grassfield::apps::runmode::kShellIpcMs, Track::None, env);
}

void Backend::askShellForPhoneCamera(const QString &use, const QString &tag)
{
    QProcessEnvironment env;
    const QStringList ipc = shellIpc(tag, &env);
    if (ipc.isEmpty())
        return;
    start(QStringList{QStringLiteral("qs")} + ipc + QStringList{QStringLiteral("phonecamera"), QStringLiteral("open"), use}, tag, grassfield::apps::runmode::kShellIpcMs, Track::None, env);
}

void Backend::askShellForModels(const QString &tag)
{
    QProcessEnvironment env;
    const QStringList ipc = shellIpc(tag, &env);
    if (ipc.isEmpty())
        return;
    start(QStringList{QStringLiteral("qs")} + ipc + QStringList{QStringLiteral("search"), QStringLiteral("localModels")}, tag,
          grassfield::apps::runmode::kShellIpcMs, Track::None, env);
}

void Backend::askShellForServices(const QString &tag)
{
    QProcessEnvironment env;
    const QStringList ipc = shellIpc(tag, &env);
    if (ipc.isEmpty())
        return;
    start(QStringList{QStringLiteral("qs")} + ipc + QStringList{QStringLiteral("search"), QStringLiteral("askServices")}, tag,
          grassfield::apps::runmode::kShellIpcMs, Track::None, env);
}

void Backend::askShellForKept(const QString &tag)
{
    QProcessEnvironment env;
    const QStringList ipc = shellIpc(tag, &env);
    if (ipc.isEmpty())
        return;
    start(QStringList{QStringLiteral("qs")} + ipc + QStringList{QStringLiteral("jose"), QStringLiteral("kept")}, tag,
          grassfield::apps::runmode::kShellIpcMs, Track::None, env);
}

void Backend::askShellToForget(const QString &which, const QString &tag)
{
    static const QRegularExpression known(QStringLiteral("\\A(?:all|[1-9][0-9]{0,9})\\z"));
    if (!known.match(which).hasMatch())
        return;
    QProcessEnvironment env;
    const QStringList ipc = shellIpc(tag, &env);
    if (ipc.isEmpty())
        return;
    start(QStringList{QStringLiteral("qs")} + ipc + QStringList{QStringLiteral("jose"), QStringLiteral("forget"), which}, tag,
          grassfield::apps::runmode::kShellIpcMs, Track::None, env);
}

void Backend::askShellAirplane(bool on, const QString &tag)
{
    QProcessEnvironment env;
    const QStringList ipc = shellIpc(tag, &env);
    if (ipc.isEmpty())
        return;
    start(QStringList{QStringLiteral("qs")} + ipc + QStringList{QStringLiteral("network"), QStringLiteral("airplane"), on ? QStringLiteral("on") : QStringLiteral("off")}, tag, // i18n-ignore: the call's own words
          grassfield::apps::runmode::kShellIpcMs, Track::None, env);
}

bool Backend::installScreenReader(const QString &tag)
{
    const QString what = QStringLiteral("install the screen reader"); // i18n-ignore: a log line
    if (m_dev) {
        qInfo().noquote() << "dev guard:" << what << "suppressed";
        emit suppressed(what);
        return false;
    }
    if (!beginAction(tag, what))
        return false;
    auto *p = new QProcess(this);
    p->setProcessEnvironment(cLocaleEnvironment());
    const auto over = [this, p, tag](const QString &reason, const QString &detail) {
        endAction(tag);
        if (!reason.isEmpty())
            fail(tag, reason, detail);
        emit finished(tag, reason.isEmpty() && p->exitStatus() == QProcess::NormalExit && p->exitCode() == 0, QString());
        p->deleteLater();
    };
    connect(p, &QProcess::errorOccurred, this, [over, p](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart)
            over(QCoreApplication::translate("SystemBus", "a program it needs is missing"), p->errorString());
    });
    // The helper's exit codes (its header); its own messages are in its log. No time limit: pacman runs in a system unit of its own and
    // ends by itself.
    connect(p, &QProcess::finished, this, [over](int code, QProcess::ExitStatus status) {
        const QString detail = QStringLiteral("grassfield-store-helper: exit status %1").arg(code); // i18n-ignore: a log line
        if (status != QProcess::NormalExit)
            over(QCoreApplication::translate("SystemBus", "the installation was interrupted"), detail);
        else if (code == 0 || code == 126) // done, or the password dialog was dismissed: the person knows
            over(QString(), detail);
        else if (code == 127)
            over(QCoreApplication::translate("SystemBus", "the password was not accepted"), detail);
        else if (code == 3)
            over(QCoreApplication::translate("SystemBus", "another installation is still in progress"), detail);
        else if (code == 4 || code == 5)
            over(QCoreApplication::translate("SystemBus", "the system needs its updates first: open Updates and install them"), detail);
        else
            over(QCoreApplication::translate("SystemBus", "the package could not be downloaded or installed"), detail);
    });
    // The operation's name: 32 lowercase hexadecimal digits, made for this run (the helper refuses one used before).
    p->start(QStringLiteral("/usr/bin/pkexec"), {QStringLiteral("/usr/lib/grassfield/grassfield-store-helper"), QStringLiteral("install"),
                                                 QUuid::createUuid().toString(QUuid::Id128), QStringLiteral("orca")}, QIODevice::ReadOnly);
    return true;
}

QString Backend::updateCheckerProgram()
{
    const QString command = grassfield::apps::runmode::devValue("UPDATE_CHECK_CMD");
    return command.isEmpty() ? QStringLiteral("/usr/lib/grassfield/grassfield-update-check") : command;
}

QString Backend::updateFixture()
{
    return grassfield::apps::runmode::devValue("UPDATE_FIXTURE");
}

QString Backend::powerFixture()
{
    return grassfield::apps::runmode::devValue("POWER_FIXTURE");
}

QString Backend::accountsFixture()
{
    return grassfield::apps::runmode::devValue("ACCOUNTS_FIXTURE");
}

QString Backend::connectFixture()
{
    return grassfield::apps::runmode::devValue("CONNECT_FIXTURE");
}

// A dev session's canned answer (ADR-0019 dev plumbing): read here, answered on the next turn of the event loop like a bus
// answer. `key`: that member of the file's object, as text.
void Backend::answerFrom(const QString &tag, const QString &file, const QString &key)
{
    const QVariantMap r = readText(file);
    bool ok = r.value(QStringLiteral("ok")).toBool();
    QString text = r.value(QStringLiteral("text")).toString().trimmed();
    if (!key.isEmpty()) {
        const QJsonValue v = QJsonDocument::fromJson(text.toUtf8()).object().value(key);
        ok = ok && !v.isUndefined();
        text = v.isObject() ? QString::fromUtf8(QJsonDocument(v.toObject()).toJson(QJsonDocument::Compact)) : v.toString();
    }
    QTimer::singleShot(0, this, [this, tag, ok, text] {
        if (!ok)
            emit failed(tag, QCoreApplication::translate("SystemBus", "the answer file cannot be read"));
        emit finished(tag, ok, ok ? text : QString());
    });
}

void Backend::runUpdateChecker(const QString &tag)
{
    using namespace grassfield::apps;
    // A dev session's canned answer (ADR-0019 dev plumbing): read here, answered on the next turn of the event loop like a run.
    const QString fixture = updateFixture();
    if (!fixture.isEmpty()) {
        const QVariantMap r = readText(fixture);
        const bool ok = r.value(QStringLiteral("ok")).toBool();
        const QString text = r.value(QStringLiteral("text")).toString();
        QTimer::singleShot(0, this, [this, tag, ok, text] {
            if (!ok)
                emit failed(tag, QCoreApplication::translate("SystemBus", "the answer file cannot be read"));
            emit finished(tag, ok, ok ? text : QString());
        });
        return;
    }
    QProcessEnvironment env = cLocaleEnvironment();
    // A dev session's checker keeps its cache under the dev state (ADR-0033 "Dev sessions"), as the shell's does.
    if (m_dev)
        env.insert(QStringLiteral("XDG_CACHE_HOME"), runmode::stateDir() + QStringLiteral("/cache"));
    start({updateCheckerProgram()}, tag, kUpdateCheckMs, Track::None, env);
}

// One D-Bus job on a worker thread, on the app's one connection to the system bus (a blocked service never blocks the window, and
// nothing a job holds outlives the Backend: busjobs.h). `job` returns "" on success, else the reason; its second argument
// receives the output (JSON) of a query.
void Backend::runBus(const QString &tag, std::function<QString(grassfield::settings::BusCaller &, QString *)> job, int timeoutMs, bool session,
                     bool action, bool finish)
{
    const bool dev = m_dev;
    (session ? m_bus->sessionJobs : m_bus->jobs).start(
        [dev, job = std::move(job)](grassfield::settings::BusCaller &real, QString *output) {
            grassfield::settings::GuardedCaller guarded(real, dev);
            return job(guarded, output);
        },
        [this, tag, action](const QString &reason, const QString &output) {
            if (action)
                endAction(tag);
            if (!reason.isEmpty()) {
                // A service's own message is marked raw (systembus.h rawReason): the page gets the written part only.
                QString detail;
                const QString written = grassfield::settings::writtenReason(reason, &detail);
                fail(tag, written, detail);
                emit finished(tag, false, QString());
            } else {
                emit finished(tag, true, output);
            }
        },
        timeoutMs, finish ? grassfield::settings::BusJobs::Finish::BeforeQuit : grassfield::settings::BusJobs::Finish::Droppable);
}

namespace {
constexpr int kBusChangeMs = 1500;
constexpr int kConnectChangeMs = 200; // its service gathers its own changes for 100 ms already, and one reading is one call
const QString kPropertiesIface = QStringLiteral("org.freedesktop.DBus.Properties");
const QString kObjectManagerIface = QStringLiteral("org.freedesktop.DBus.ObjectManager");
} // namespace

void Backend::followBus(const QString &what)
{
    if (what == QLatin1String("connect")) {
        m_followed.insert(what);
        followConnect();
        return;
    }
    if (what != QLatin1String("nm") && what != QLatin1String("bt") && what != QLatin1String("power") && what != QLatin1String("accounts"))
        return;
    m_followed.insert(what);
    if (m_busSignals || m_subscribing)
        return;
    m_subscribing = true;
    // The connection is made on a worker (a stalled bus blocks that worker only); the match rules are added once it exists.
    m_bus->jobs.start([](grassfield::settings::BusCaller &, QString *) { return QString(); },
                      [this](const QString &reason, const QString &) {
                          m_subscribing = false;
                          if (reason.isEmpty())
                              subscribeBus();
                      },
                      kQueryJobMs);
}

void Backend::subscribeBus()
{
    QDBusConnection bus(m_bus->connection.name());
    if (!bus.isConnected())
        return;
    const QString any;
    bool ok = bus.connect(QStringLiteral("org.freedesktop.NetworkManager"), any, kPropertiesIface, QStringLiteral("PropertiesChanged"), this,
                          SLOT(nmSignal(QDBusMessage)));
    ok = bus.connect(QStringLiteral("org.bluez"), any, kPropertiesIface, QStringLiteral("PropertiesChanged"), this, SLOT(bluezSignal(QDBusMessage))) && ok;
    ok = bus.connect(QStringLiteral("org.bluez"), any, kObjectManagerIface, QStringLiteral("InterfacesAdded"), this, SLOT(bluezSignal(QDBusMessage))) && ok;
    ok = bus.connect(QStringLiteral("org.bluez"), any, kObjectManagerIface, QStringLiteral("InterfacesRemoved"), this, SLOT(bluezSignal(QDBusMessage))) && ok;
    ok = bus.connect(QStringLiteral("org.freedesktop.UPower"), any, kPropertiesIface, QStringLiteral("PropertiesChanged"), this,
                     SLOT(upowerSignal(QDBusMessage)))
        && ok;
    // Users (ADR-0077): an account added or removed, or one of its properties changed, by this pane or anything else.
    const QString accounts = QStringLiteral("org.freedesktop.Accounts");
    const QString accountsPath = QStringLiteral("/org/freedesktop/Accounts");
    ok = bus.connect(accounts, accountsPath, accounts, QStringLiteral("UserAdded"), this, SLOT(accountsSignal(QDBusMessage))) && ok;
    ok = bus.connect(accounts, accountsPath, accounts, QStringLiteral("UserDeleted"), this, SLOT(accountsSignal(QDBusMessage))) && ok;
    ok = bus.connect(accounts, any, QStringLiteral("org.freedesktop.Accounts.User"), QStringLiteral("Changed"), this, SLOT(accountsSignal(QDBusMessage))) && ok;
    if (!ok)
        return;
    m_busSignals = true;
    emit busSignalsChanged();
}

void Backend::followConnect()
{
    if (m_connectSignals || m_connectSubscribing)
        return;
    m_connectSubscribing = true;
    m_bus->sessionJobs.start([](grassfield::settings::BusCaller &, QString *) { return QString(); },
                             [this](const QString &reason, const QString &) {
                                 m_connectSubscribing = false;
                                 QDBusConnection bus(m_bus->sessionConnection.name());
                                 if (!reason.isEmpty() || !bus.isConnected())
                                     return;
                                 const QString service = QStringLiteral("org.grassfield.Connect1"), dbus = QStringLiteral("org.freedesktop.DBus");
                                 const bool ok = bus.connect(service, QStringLiteral("/org/grassfield/Connect1"), service, QStringLiteral("Changed"), this,
                                                             SLOT(connectSignal(QDBusMessage)))
                                     && bus.connect(dbus, QStringLiteral("/org/freedesktop/DBus"), dbus, QStringLiteral("NameOwnerChanged"), {service}, QString(), this,
                                                    SLOT(connectSignal(QDBusMessage)));
                                 if (!ok)
                                     return;
                                 m_connectSignals = true;
                                 emit connectSignalsChanged();
                             },
                             kQueryJobMs);
}

void Backend::connectSignal(const QDBusMessage &)
{
    busChange(QStringLiteral("connect"));
}

void Backend::nmSignal(const QDBusMessage &)
{
    busChange(QStringLiteral("nm"));
}

void Backend::bluezSignal(const QDBusMessage &)
{
    busChange(QStringLiteral("bt"));
}

void Backend::upowerSignal(const QDBusMessage &)
{
    busChange(QStringLiteral("power"));
}

void Backend::accountsSignal(const QDBusMessage &)
{
    busChange(QStringLiteral("accounts"));
}

void Backend::busChange(const QString &what)
{
    if (!m_followed.contains(what))
        return;
    QTimer *&timer = m_changeTimers[what];
    if (!timer) {
        timer = new QTimer(this);
        timer->setSingleShot(true);
        timer->setInterval(what == QLatin1String("connect") ? kConnectChangeMs : kBusChangeMs);
        connect(timer, &QTimer::timeout, this, [this, what] {
            // Changes came meanwhile: one more, and the window starts again.
            if (m_changedMeanwhile.remove(what)) {
                emit busChanged(what);
                m_changeTimers.value(what)->start();
            }
        });
    }
    if (timer->isActive()) {
        m_changedMeanwhile.insert(what);
        return;
    }
    emit busChanged(what);
    timer->start();
}

void Backend::busQuery(const QString &what, const QString &tag)
{
    using namespace grassfield::settings;
    static const QStringList known{QStringLiteral("wifi.state"),    QStringLiteral("bt.state"),      QStringLiteral("host.state"),    QStringLiteral("time.state"),
                                   QStringLiteral("time.zones"),    QStringLiteral("locale.state"),  QStringLiteral("user.units"),    QStringLiteral("net.state"),
                                   QStringLiteral("power.state"),   QStringLiteral("privacy.state"), QStringLiteral("sharing.state"), QStringLiteral("disk.state"),
                                   QStringLiteral("fprint.state"),  QStringLiteral("accounts.state"), QStringLiteral("hotspot.state"),
                                   QStringLiteral("hotspot.secret"), QStringLiteral("connect.state")};
    if (!known.contains(what)) {
        qWarning().noquote() << "refused a bus query that is not known:" << what;
        emit finished(tag, false, QString());
        return;
    }
    // A dev session's canned battery (ADR-0019 dev plumbing). The pages check it as they check UPower's (Power.js parseState).
    // So does a dev session's canned list of accounts (GRASSFIELD_ACCOUNTS_FIXTURE, ADR-0077: the visual tests show Users without
    // AccountsService, and never the owner's own accounts). The page checks it as AccountsService's (Users.js parseState).
    const QString fixture = what == QLatin1String("power.state") ? powerFixture() : what == QLatin1String("accounts.state") ? accountsFixture() : QString();
    if (!fixture.isEmpty()) {
        answerFrom(tag, fixture);
        return;
    }
    if (what == QLatin1String("connect.state") && !connectFixture().isEmpty()) {
        answerFrom(tag, connectFixture(), QStringLiteral("state"));
        return;
    }
    const QStringList own = userUnitDirs();
    runBus(tag, [what, own](BusCaller &bus, QString *output) {
        const StateResult r = what == QLatin1String("accounts.state") ? accountsState(bus, systemAccountsHost().selfUid, systemAccountsHost().pictureOk)
            : what == QLatin1String("wifi.state")                ? wifiState(bus)
            : what == QLatin1String("bt.state")                  ? bluetoothState(bus)
            : what == QLatin1String("host.state")                ? hostState(bus)
            : what == QLatin1String("time.state")                ? timeState(bus)
            : what == QLatin1String("time.zones")                ? timeZones(bus)
            : what == QLatin1String("locale.state")              ? localeState(bus)
            : what == QLatin1String("net.state")                 ? networkState(bus)
            : what == QLatin1String("hotspot.state")             ? hotspotState(bus)
            : what == QLatin1String("hotspot.secret")            ? hotspotSecret(bus)
            : what == QLatin1String("power.state")               ? powerState(bus)
            : what == QLatin1String("privacy.state")             ? privacyState(bus)
            : what == QLatin1String("sharing.state")             ? sharingState(bus)
            : what == QLatin1String("disk.state")                ? diskState(bus)
            : what == QLatin1String("fprint.state")              ? fingerprintState(bus)
            : what == QLatin1String("connect.state")             ? connectState(bus)
                                                                 : userUnits(bus, own);
        if (!r.ok)
            return r.error.isEmpty() ? QCoreApplication::translate("SystemBus", "no answer") : r.error;
        *output = QString::fromUtf8(QJsonDocument(r.json).toJson(QJsonDocument::Compact));
        return QString();
    }, kQueryJobMs, what == QLatin1String("user.units") || what == QLatin1String("privacy.state") || what == QLatin1String("connect.state"));
}

QStringList Backend::userUnitDirs() const
{
    // The user's own unit directories (systemd.unit(5), the user manager's search path): config, then data.
    using grassfield::settings::xdgHome;
    const QString config = xdgHome(qEnvironmentVariable("XDG_CONFIG_HOME"), QDir::homePath() + QStringLiteral("/.config"));
    const QString data = xdgHome(qEnvironmentVariable("XDG_DATA_HOME"), QDir::homePath() + QStringLiteral("/.local/share"));
    return {QDir::cleanPath(config + QStringLiteral("/systemd/user")), QDir::cleanPath(data + QStringLiteral("/systemd/user"))};
}

bool Backend::busAct(const QString &what, const QVariantMap &op, const QString &tag)
{
    using namespace grassfield::settings;
    if (m_dev) {
        qInfo().noquote() << "dev guard:" << what << "suppressed";
        emit suppressed(what);
        return false;
    }
    if (!validAction(op)) {
        qWarning().noquote() << "refused a bus action that is not well formed:" << what;
        return false;
    }
    // A polkit action runs one at a time per tag: a page shown again while the dialog is up cannot send a second one, and
    // blocked calls cannot fill the jobs' kMaxInFlight (integrator review of PR #6).
    // So does a join or a VPN followed until it is up (it may wait for the session's password sheet): one at a time per page.
    const bool joins = followsActivation(op);
    const bool latch = privilegedAction(op) || joins;
    if (latch && !beginAction(tag, what))
        return false;
    // fprintd's enrolment (ADR-0045 OC-0.7): each status reaches the page as it comes (progress), through the jobs' mailbox, so
    // the functor that emits it runs on this thread and only while the jobs live (busjobs.h poster); the job keeps no pointer
    // it would follow. The sheet closed or the window going ends it between two waits (stopEnroll).
    if (op.value(QStringLiteral("op")).toString() == QLatin1String("fprint.enroll")) {
        // An older enrolment that may still run (its job timed out for the jobs, not for itself) stops first: no stop flag is
        // ever left without a way to set it (security review of ADR-0045, L-5).
        stopEnroll();
        const auto stop = std::make_shared<std::atomic<bool>>(false);
        m_enrollStop = stop;
        const BusJobs::Post post = m_bus->jobs.poster();
        const QString finger = op.value(QStringLiteral("finger")).toString();
        const auto emitProgress = [this, tag](const QString &status) { emit progress(tag, status); };
        runBus(tag, [finger, stop, post, emitProgress](BusCaller &bus, QString *) {
            return enrollFinger(bus, finger, [post, emitProgress](const QString &status) { post([emitProgress, status] { emitProgress(status); }); },
                                [stop] { return stop->load(); }, kEnrollIdleMs, kEnrollTotalMs);
        }, kEnrollJobMs, false, true); // not a change to finish: the window going stops it (stopEnroll)
        return true;
    }
    // One's own password (ADR-0077 section 1b): passwd(1) through PAM, then the Vault on the session bus; the page learns
    // what became of the Vault ("updated", "none", "kept") as the output of finished.
    if (op.value(QStringLiteral("op")).toString() == QLatin1String("account.setOwnPassword")) {
        runBus(tag, [op](BusCaller &bus, QString *output) {
            QString vault;
            const QString reason = runOwnPassword(bus, op, systemAccountsHost(), &vault);
            *output = vault;
            return reason;
        }, kPrivilegedJobMs, true, true, true);
        return true;
    }
    // An address of one's own (A2a-10): the answer says when the internet no longer answers with it.
    if (op.value(QStringLiteral("op")).toString() == QLatin1String("net.configure")) {
        runBus(tag, [op](BusCaller &bus, QString *output) { return configureNetwork(bus, op, output, kNetworkPollMs); }, kJoinJobMs, false, true, true);
        return true;
    }
    // Every change ends before the application quits by itself (stability audit 2026-12-30, ST-F06): several are more than one
    // call, each after its own password dialog (Remote Login: enabled, then started; a name: the written one, then the host's;
    // a login item: enabled, reloaded, started), and a window closed between two left the first done alone.
    const QStringList own = userUnitDirs();
    runBus(tag, [op, own](BusCaller &bus, QString *) { return runAction(bus, op, own); }, joins ? kJoinJobMs : latch ? kPrivilegedJobMs : kActionJobMs,
           sessionAction(op), latch, true);
    return true;
}

namespace {
constexpr int kVpnImportMs = 130000; // NetworkManager may ask for the administrator's password (polkit) before it saves the profile
constexpr qint64 kMaxVpnFile = 1024 * 1024;
} // namespace

QString Backend::importVpn(const QString &path, const QString &tag)
{
    using namespace grassfield::settings;
    if (m_dev) {
        qInfo().noquote() << "dev guard: import a VPN suppressed";
        emit suppressed(QStringLiteral("import a VPN")); // i18n-ignore: a log line
        return QCoreApplication::translate("SystemBus", "nothing is changed in a development session");
    }
    const QFileInfo info(path);
    QFile file(path);
    if (!path.startsWith(QLatin1Char('/')) || !info.isFile() || info.size() > kMaxVpnFile || !file.open(QIODevice::ReadOnly))
        return QCoreApplication::translate("SystemBus", "the file cannot be read");
    const QByteArray text = file.read(kMaxVpnFile);
    const QString kind = vpnFileKind(text);
    if (kind.isEmpty())
        return QCoreApplication::translate("SystemBus", "it is not a WireGuard or OpenVPN configuration file");
    QString source = info.absoluteFilePath();
    // WireGuard's file gives its name to the network interface: "Bureau de Douala.conf" is copied under a name that can.
    std::shared_ptr<QTemporaryDir> scratch;
    const QString name = vpnInterfaceName(info.completeBaseName());
    if (kind == QLatin1String("wireguard") && info.fileName() != name + QStringLiteral(".conf")) {
        const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
        scratch = std::make_shared<QTemporaryDir>((runtime.isEmpty() ? QDir::tempPath() : runtime) + QStringLiteral("/grassfield-vpn-XXXXXX"));
        source = scratch->filePath(name + QStringLiteral(".conf"));
        QFile copy(source);
        if (!scratch->isValid() || !copy.open(QIODevice::WriteOnly | QIODevice::NewOnly, QFileDevice::ReadOwner | QFileDevice::WriteOwner) || copy.write(text) != text.size())
            return QCoreApplication::translate("SystemBus", "the file cannot be read");
    }
    if (!beginAction(tag, QStringLiteral("import a VPN"))) // i18n-ignore: a log line
        return QCoreApplication::translate("SystemBus", "another change is still in progress");
    // The scratch copy lives as long as the answer it is needed for (`reduce` goes with the process).
    start({QStringLiteral("nmcli"), QStringLiteral("connection"), QStringLiteral("import"), QStringLiteral("type"), kind, QStringLiteral("file"), source}, tag, kVpnImportMs,
          Track::Action, cLocaleEnvironment(), [scratch](const QByteArray &out) { return importedUuid(QString::fromUtf8(out)); });
    return QString();
}

QPair<QString, QString> Backend::proxyTexts(const QVariantMap &proxy)
{
    using namespace grassfield::settings;
    const QString mode = proxy.value(QStringLiteral("mode")).toString();
    const QString host = proxy.value(QStringLiteral("host")).toString();
    const int port = proxy.value(QStringLiteral("port")).toInt();
    const QString script = proxy.value(QStringLiteral("script")).toString();
    const QStringList exceptions = proxy.value(QStringLiteral("exceptions")).toStringList();
    if (exceptions.size() > 64 || !std::all_of(exceptions.cbegin(), exceptions.cend(), isProxyException))
        return {};
    // Values without a quote or a backslash (systemguard.h): they stand in both files as they are.
    if (mode == QLatin1String("none"))
        return {QStringLiteral("[/]\nmode='none'\n"), QString()};
    if (mode == QLatin1String("auto") && isProxyScript(script)) // Chromium reads auto_proxy; curl and git know no such file.
        return {QStringLiteral("[/]\nmode='auto'\nautoconfig-url='%1'\n").arg(script), QStringLiteral("export auto_proxy='%1'\n").arg(script)}; // i18n-ignore: a name, not a text
    if (mode != QLatin1String("manual") || !isProxyHost(host) || !isProxyPort(port))
        return {};
    QStringList quoted, plain;
    for (const QString &e : exceptions) {
        quoted << QLatin1Char('\'') + e + QLatin1Char('\'');
        plain << (e.startsWith(QLatin1Char('*')) ? e.mid(1) : e); // ".example.org": the environment's form of "*.example.org"
    }
    QString dconf = QStringLiteral("[/]\nmode='manual'\nignore-hosts=%1\n").arg(quoted.isEmpty() ? QStringLiteral("@as []") : QLatin1Char('[') + quoted.join(QStringLiteral(", ")) + QLatin1Char(']'));
    for (const char *kind : {"http", "https"})
        dconf += QStringLiteral("\n[%1]\nhost='%2'\nport=%3\n").arg(QLatin1String(kind), host).arg(port);
    QString env;
    for (const char *name : {"http_proxy", "https_proxy", "HTTP_PROXY", "HTTPS_PROXY"})
        env += QStringLiteral("export %1='http://%2:%3/'\n").arg(QLatin1String(name), host).arg(port);
    for (const char *name : {"no_proxy", "NO_PROXY"})
        env += QStringLiteral("export %1='%2'\n").arg(QLatin1String(name), plain.join(QLatin1Char(',')));
    return {dconf, env};
}

QString Backend::setProxy(const QVariantMap &proxy, const QString &tag)
{
    if (m_dev) {
        qInfo().noquote() << "dev guard: set the proxy suppressed";
        emit suppressed(QStringLiteral("set the proxy")); // i18n-ignore: a log line
        return QCoreApplication::translate("SystemBus", "nothing is changed in a development session");
    }
    const auto [dconf, env] = proxyTexts(proxy);
    if (dconf.isEmpty())
        return QCoreApplication::translate("SystemBus", "invalid request");
    const QString path = xdgConfigDir() + QStringLiteral("/uwsm/env.d/60-grassfield-proxy");
    if (env.isEmpty()) {
        if (QFile::exists(path) && !QFile::remove(path))
            return QCoreApplication::translate("SystemBus", "the file cannot be written");
    } else if (!writeText(path, QStringLiteral("# Grassfield: Settings > Network > Proxy writes this file.\n") + env).isEmpty()) { // i18n-ignore: a comment in a file
        return QCoreApplication::translate("SystemBus", "the file cannot be written");
    }
    auto *p = new QProcess(this);
    p->setProcessEnvironment(cLocaleEnvironment());
    connect(p, &QProcess::errorOccurred, this, [this, p, tag](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart)
            return;
        fail(tag, QCoreApplication::translate("SystemBus", "a program it needs is missing"), QStringLiteral("dconf")); // i18n-ignore: a program's name
        emit finished(tag, false, QString());
        p->deleteLater();
    });
    connect(p, &QProcess::finished, this, [this, p, tag](int code, QProcess::ExitStatus status) {
        const bool ok = status == QProcess::NormalExit && code == 0;
        if (!ok)
            fail(tag, QCoreApplication::translate("SystemBus", "the system did not complete it"), toolMessage(p->readAllStandardError(), QByteArray()));
        emit finished(tag, ok, QString());
        p->deleteLater();
    });
    p->start(QStringLiteral("dconf"), {QStringLiteral("load"), QStringLiteral("/system/proxy/")});
    p->write(dconf.toUtf8());
    p->closeWriteChannel();
    return QString();
}

namespace {
const QString kFingerprintHelper = QStringLiteral("/usr/bin/omarchy-setup-security-fingerprint-enroll");
}

bool Backend::fingerprintSetup() const
{
    return QFileInfo(kFingerprintHelper).isExecutable()
        && QFileInfo::exists(QStringLiteral("/usr/share/polkit-1/actions/org.omarchy.setup-security-fingerprint-enroll.policy"));
}

bool Backend::setUpFingerprint(const QString &finger, const QString &tag)
{
    const QString what = QStringLiteral("set up the fingerprint"); // i18n-ignore: a log line
    if (m_dev) {
        qInfo().noquote() << "dev guard:" << what << "suppressed";
        emit suppressed(what);
        return false;
    }
    if (!grassfield::settings::isFingerName(finger) || !fingerprintSetup() || !beginAction(tag, what))
        return false;
    auto *p = new QProcess(this);
    m_fingerprintSetup = p;
    p->setProcessEnvironment(cLocaleEnvironment());
    connect(p, &QProcess::readyReadStandardOutput, this, [this, p, tag] {
        // One event per line; nothing the helper prints is longer than a name and a number.
        while (p->canReadLine())
            emit progress(tag, QString::fromLatin1(p->readLine(256)).trimmed());
    });
    const auto over = [this, p, tag](bool ok, const QString &reason) {
        endAction(tag);
        if (!ok)
            fail(tag, reason, QString::fromUtf8(p->readAllStandardError()).trimmed().right(kMaxDetail));
        emit finished(tag, ok, QString());
        p->deleteLater();
    };
    connect(p, &QProcess::errorOccurred, this, [over](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart)
            over(false, QCoreApplication::translate("SystemBus", "a program it needs is missing"));
    });
    connect(p, &QProcess::finished, this, [over](int code, QProcess::ExitStatus status) {
        // 126: the password dialog was dismissed; 130: cancelled. The page's own word for a stop.
        const bool stopped = status == QProcess::NormalExit && (code == 126 || code == 130);
        const bool refused = status == QProcess::NormalExit && code == 127;
        over(status == QProcess::NormalExit && code == 0,
             stopped ? QStringLiteral("enroll-stopped") // i18n-ignore: a state the page reads, not shown
                 : refused ? QCoreApplication::translate("SystemBus", "the password was not accepted")
                           : QString());
    });
    p->start(QStringLiteral("/usr/bin/pkexec"), {kFingerprintHelper, QStringLiteral("enroll"), finger}, QIODevice::ReadWrite);
    return true;
}

void Backend::stopEnroll()
{
    // Omarchy's set-up: a line on its input, or the end of it, cancels (root's process takes no signal of ours).
    if (m_fingerprintSetup)
        m_fingerprintSetup->closeWriteChannel();
    if (m_enrollStop)
        m_enrollStop->store(true);
}

bool Backend::hasCommand(const QString &name) const
{
    static const QRegularExpression plain(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9][A-Za-z0-9._+-]{0,63}")));
    return plain.match(name).hasMatch() && !QStandardPaths::findExecutable(name).isEmpty();
}

bool Backend::programExists(const QString &program) const
{
    if (program.isEmpty() || program.size() > 4096 || program.contains(QChar(0)))
        return false;
    if (program.startsWith(QLatin1Char('/'))) {
        const QFileInfo info(program);
        return info.isFile() && info.isExecutable();
    }
    return !program.contains(QLatin1Char('/')) && !QStandardPaths::findExecutable(program).isEmpty();
}

QVariantList Backend::screens() const
{
    QVariantList out;
    const QScreen *primary = QGuiApplication::primaryScreen();
    for (const QScreen *s : QGuiApplication::screens()) {
        const QRect g = s->geometry();
        const qreal dpr = s->devicePixelRatio();
        out.append(QVariantMap{{"name", s->name()},
                               {"model", s->model()},
                               {"manufacturer", s->manufacturer()},
                               {"serial", s->serialNumber()},
                               {"x", g.x()},
                               {"y", g.y()},
                               {"width", g.width()},
                               {"height", g.height()},
                               {"scale", dpr},
                               {"pixelWidth", qRound(g.width() * dpr)},
                               {"pixelHeight", qRound(g.height() * dpr)},
                               {"refreshRate", s->refreshRate()},
                               // The panel's size in millimetres as the output reports it (About: the diagonal in inches).
                               {"physicalWidth", s->physicalSize().width()},
                               {"physicalHeight", s->physicalSize().height()},
                               {"primary", s == primary}});
    }
    return out;
}

QVariantList Backend::volumes() const
{
    // Local volumes only (systemguard.h isLocalVolume): this runs on the GUI thread, and the statfs of a network or FUSE mount
    // whose server or daemon does not answer would block the window. The mount table is /proc/self/mounts (reading it stats
    // nothing); the volume of the home is found in it, not by a statfs of the home. The start-up volume first, then the others
    // by mount point; a btrfs subvolume mounted twice is one volume.
    using namespace grassfield::settings;
    QFile table(QStringLiteral("/proc/self/mounts"));
    QList<Mount> mounts = table.open(QIODevice::ReadOnly) ? parseMounts(table.readAll()) : QList<Mount>{};
    const QString homeMount = mountPointOf(mounts, QDir::homePath());
    QVariantList out;
    QStringList seen;
    auto entry = [&homeMount](const QStorageInfo &v) {
        return QVariantMap{{"root", v.rootPath()},
                           {"name", v.name()},
                           {"device", QString::fromUtf8(v.device())},
                           {"type", QString::fromUtf8(v.fileSystemType())},
                           {"total", double(v.bytesTotal())},
                           {"available", double(v.bytesAvailable())},
                           {"free", double(v.bytesFree())},
                           {"readOnly", v.isReadOnly()},
                           {"isRoot", v.isRoot()},
                           {"holdsHome", v.rootPath() == homeMount}};
    };
    const QStorageInfo root = QStorageInfo::root();
    if (root.isValid() && root.isReady()) {
        out.append(entry(root));
        seen << QString::fromUtf8(root.device());
    }
    std::sort(mounts.begin(), mounts.end(), [](const Mount &a, const Mount &b) { return a.mountPoint < b.mountPoint; });
    for (const Mount &m : mounts) {
        if (!isLocalVolume(m.device, m.type) || seen.contains(m.device) || m.mountPoint == QLatin1String("/") || m.mountPoint.startsWith(QLatin1String("/boot")))
            continue;
        const QStorageInfo v(m.mountPoint);
        if (!v.isValid() || !v.isReady() || v.bytesTotal() <= 0)
            continue;
        seen << m.device;
        out.append(entry(v));
    }
    return out;
}

namespace {
// One gettext catalogue in the app's language ("fr_FR", then "fr"), {English: translated}, read once: {} in English, or without one.
const QVariantMap &systemCatalog(const QString &domain)
{
    static QHash<QString, QVariantMap> read;
    const QString name = grassfield::i18n::uiLocale().name();
    const QString key = name + QLatin1Char('/') + domain;
    if (const auto it = read.constFind(key); it != read.cend())
        return *it;
    QVariantMap found;
    if (name != QLatin1String("C") && !name.startsWith(QLatin1String("en"))) {
        for (const QString &lang : {name, name.section(QLatin1Char('_'), 0, 0)}) {
            QFile f(QStringLiteral("/usr/share/locale/%1/LC_MESSAGES/%2.mo").arg(lang, domain));
            constexpr qint64 kMaxCatalog = 4 * 1024 * 1024;
            if (found.isEmpty() && f.size() <= kMaxCatalog && f.open(QIODevice::ReadOnly))
                found = grassfield::settings::readMoCatalog(f.read(kMaxCatalog));
        }
    }
    return *read.insert(key, found);
}

// A country's name in the app's language: iso-codes' everyday name for its two letters ("Tanzania", not "Tanzania, United Republic
// of"), translated by its own catalogue; Qt's (English) without iso-codes.
QString countryName(QLocale::Territory territory)
{
    static const QHash<QString, QString> names = [] {
        QHash<QString, QString> out;
        QFile f(QStringLiteral("/usr/share/iso-codes/json/iso_3166-1.json"));
        if (!f.open(QIODevice::ReadOnly))
            return out;
        for (const QJsonValue &v : QJsonDocument::fromJson(f.read(1024 * 1024)).object().value(QStringLiteral("3166-1")).toArray()) {
            const QJsonObject o = v.toObject();
            const QString common = o.value(QStringLiteral("common_name")).toString();
            out.insert(o.value(QStringLiteral("alpha_2")).toString(), common.isEmpty() ? o.value(QStringLiteral("name")).toString() : common);
        }
        return out;
    }();
    const QString plain = QLocale::territoryToString(territory);
    const QString english = names.value(QLocale::territoryToCode(territory));
    const QString own = systemCatalog(QStringLiteral("iso_3166-1")).value(english).toString();
    return !own.isEmpty() ? own : plain;
}
} // namespace

QStringList Backend::interfaceLanguages() const
{
    QStringList out{QStringLiteral("en")}; // i18n-ignore: a language code
    for (const QString &file : QDir(grassfield::i18n::translationsDir()).entryList({QStringLiteral("grassfield_*.qm")}, QDir::Files))
        out << file.mid(11).chopped(3); // i18n-ignore: "grassfield_" and ".qm"
    out.removeDuplicates();
    return out;
}

QStringList Backend::languageNames(const QStringList &english) const
{
    const QVariantMap names = systemCatalog(QStringLiteral("iso_639-3"));
    QStringList out;
    for (const QString &name : english) {
        // ISO 639 knows the language, not its variant; it says "Greek, Modern (1453-)" for Greek.
        const QString plain = name.section(QLatin1String(" ("), 0, 0);
        const QString own = names.value(plain).toString();
        QString shown = (!own.isEmpty() ? own : names.value(plain + QStringLiteral(", Modern (1453-)")).toString()).section(QLatin1String(" ("), 0, 0); // i18n-ignore: iso-codes' name
        if (shown.endsWith(QLatin1String(" moderne")))
            shown.chop(8);
        // French writes a language's name in lower case, iso-codes at the start of a line.
        if (grassfield::i18n::uiLocale().language() == QLocale::French && !shown.isEmpty())
            shown[0] = shown.at(0).toLower();
        out << shown;
    }
    return out;
}

QVariantMap Backend::zoneInfo(const QString &zone) const
{
    // Names of a time zone in the UI language (Date & Time: "Central European Summer Time", "France", "UTC+02:00"); pure, no
    // privilege: Qt's own time zone data.
    const QTimeZone tz(zone.toUtf8());
    if (zone.isEmpty() || !tz.isValid())
        return {};
    const QDateTime now = QDateTime::currentDateTime();
    const QLocale locale = grassfield::i18n::uiLocale();
    const QLocale::Territory territory = tz.territory();
    return {{"longName", tz.displayName(now, QTimeZone::LongName, locale)},
            {"shortName", tz.displayName(now, QTimeZone::ShortName, locale)},
            {"offset", tz.displayName(now, QTimeZone::OffsetName, locale)},
            {"offsetSeconds", tz.offsetFromUtc(now)},
            {"territory", territory == QLocale::AnyTerritory ? QString() : countryName(territory)}};
}

int Backend::zoneOffsetAt(const QString &zone, double ms) const
{
    const QTimeZone tz(zone.toUtf8());
    if (zone.isEmpty() || !tz.isValid() || !std::isfinite(ms))
        return 0;
    return tz.offsetFromUtc(QDateTime::fromMSecsSinceEpoch(qint64(ms)));
}

QVariantMap Backend::layoutNames() const
{
    // The app's language ("fr_FR", then "fr"); English is the source, so it has nothing to translate.
    const QString name = grassfield::i18n::uiLocale().name();
    if (name == QLatin1String("C") || name.startsWith(QLatin1String("en")))
        return {};
    // xkeyboard-config 2.45 and later name the catalogue after the major version, and keep the plain name beside it.
    for (const QString &lang : {name, name.section(QLatin1Char('_'), 0, 0)}) {
        for (const QLatin1String domain : {QLatin1String("xkeyboard-config-2"), QLatin1String("xkeyboard-config")}) { // i18n-ignore: catalogue names
            QFile f(QStringLiteral("/usr/share/locale/%1/LC_MESSAGES/%2.mo").arg(lang, domain));
            constexpr qint64 kMaxCatalog = 4 * 1024 * 1024;
            if (f.size() > kMaxCatalog || !f.open(QIODevice::ReadOnly))
                continue;
            const QVariantMap found = grassfield::settings::readMoCatalog(f.read(kMaxCatalog));
            if (!found.isEmpty())
                return found;
        }
    }
    return {};
}

QVariantList Backend::regionLocales() const
{
    // The regions of the UI language, never of the default locale's (which follows the region chosen). A region's name carries the script only when it is not
    // the one the language and territory imply ("sr_Latn_RS", but "fr_CH").
    const QLocale ui = grassfield::i18n::uiLocale();
    QList<QLocale> found;
    QStringList names;
    for (const QLocale &l : QLocale::matchingLocales(ui.language(), QLocale::AnyScript, QLocale::AnyTerritory)) {
        if (l.territory() == QLocale::AnyTerritory)
            continue;
        const QString base = QLocale::languageToCode(l.language()) + QLatin1Char('_') + QLocale::territoryToCode(l.territory());
        const QString name = QLocale(base).script() == l.script() ? base
            : QLocale::languageToCode(l.language()) + QLatin1Char('_') + QLocale::scriptToCode(l.script()) + QLatin1Char('_') + QLocale::territoryToCode(l.territory());
        if (names.contains(name))
            continue;
        names << name;
        found << l;
    }
    QCollator collator(ui);
    QList<int> order(found.size());
    std::iota(order.begin(), order.end(), 0);
    std::sort(order.begin(), order.end(), [&](int a, int b) { return collator.compare(found[a].nativeTerritoryName(), found[b].nativeTerritoryName()) < 0; });
    QVariantList out;
    for (int i : order)
        out << QVariantMap{{"name", names[i]}, {"territory", found[i].nativeTerritoryName()}};
    return out;
}

void Backend::applyRegion(const QString &formats) const
{
    grassfield::i18n::applyRegion(QJsonObject{{QStringLiteral("region"), QJsonObject{{QStringLiteral("formats"), formats}}}});
}

bool Backend::omarchyLanguage() const
{
    return !QStandardPaths::findExecutable(QStringLiteral("omarchy-language")).isEmpty();
}

QString Backend::autostartDir() const
{
    const QString config = grassfield::settings::xdgHome(qEnvironmentVariable("XDG_CONFIG_HOME"), QDir::homePath() + QStringLiteral("/.config"));
    return QDir::cleanPath(config + QStringLiteral("/autostart"));
}

QStringList Backend::systemAutostartDirs() const
{
    // $XDG_CONFIG_DIRS (default /etc/xdg), each with autostart/ (the XDG Autostart specification).
    QStringList out;
    for (const QString &d : grassfield::settings::xdgDirs(qEnvironmentVariable("XDG_CONFIG_DIRS"), QStringLiteral("/etc/xdg")))
        out << QDir::cleanPath(d + QStringLiteral("/autostart"));
    return out;
}

QString Backend::xdgConfigDir() const
{
    return QDir::cleanPath(grassfield::settings::xdgHome(qEnvironmentVariable("XDG_CONFIG_HOME"), QDir::homePath() + QStringLiteral("/.config")));
}

QString Backend::grassfieldStateDir() const
{
    return QDir::cleanPath(grassfield::apps::runmode::stateDir());
}

QStringList Backend::applicationDirs() const
{
    // The XDG Base Directory folders of the desktop entries: $XDG_DATA_HOME (default ~/.local/share) first, then $XDG_DATA_DIRS
    // (default /usr/local/share:/usr/share), each with applications/.
    using namespace grassfield::settings;
    const QString home = xdgHome(qEnvironmentVariable("XDG_DATA_HOME"), QDir::homePath() + QStringLiteral("/.local/share"));
    QStringList out;
    for (const QString &d : QStringList{home} + xdgDirs(qEnvironmentVariable("XDG_DATA_DIRS"), QStringLiteral("/usr/local/share:/usr/share"))) {
        const QString dir = QDir::cleanPath(d + QStringLiteral("/applications"));
        if (!out.contains(dir))
            out << dir;
    }
    return out;
}

QStringList Backend::currentDesktops() const
{
    return qEnvironmentVariable("XDG_CURRENT_DESKTOP").split(QLatin1Char(':'), Qt::SkipEmptyParts);
}

namespace {
constexpr qint64 kMaxEntryBytes = 256 * 1024;
constexpr int kMaxEntries = 4096;
} // namespace

void Backend::readDesktopEntries(const QStringList &dirs, const QString &tag, const QString &needle)
{
    QStringList clean;
    for (const QString &d : dirs) {
        if (d.startsWith(QLatin1Char('/')) && !clean.contains(QDir::cleanPath(d)))
            clean << QDir::cleanPath(d);
    }
    const std::shared_ptr<EntryReads> reads = m_entryReads;
    QThreadPool::globalInstance()->start([reads, clean, tag, needle] {
        QVariantList out;
        QSet<QString> wanted;
        struct Found {
            QString dir, file, text;
        };
        QList<Found> found;
        int count = 0;
        for (const QString &dir : clean) {
            const QFileInfoList files = QDir(dir).entryInfoList({QStringLiteral("*.desktop")}, QDir::Files | QDir::Readable, QDir::Name);
            for (const QFileInfo &info : files) {
                if (++count > kMaxEntries || info.size() > kMaxEntryBytes)
                    continue;
                const QString path = info.absoluteFilePath();
                const qint64 mtime = info.lastModified().toMSecsSinceEpoch();
                QString text;
                bool cached = false;
                {
                    std::lock_guard<std::mutex> hold(reads->lock);
                    const auto it = reads->cache.constFind(path);
                    if (it != reads->cache.cend() && it->size == info.size() && it->mtime == mtime) {
                        text = it->text;
                        cached = true;
                    }
                }
                if (!cached) {
                    QFile f(path);
                    if (!f.open(QIODevice::ReadOnly))
                        continue;
                    QStringDecoder utf8(QStringDecoder::Utf8, QStringConverter::Flag::Stateless);
                    text = utf8(f.read(kMaxEntryBytes));
                    if (utf8.hasError())
                        text.clear();
                    std::lock_guard<std::mutex> hold(reads->lock);
                    reads->cache.insert(path, {info.size(), mtime, text});
                }
                if (needle.isEmpty() || text.contains(needle))
                    wanted.insert(info.fileName());
                found.append({dir, info.fileName(), text});
            }
        }
        for (const Found &f : std::as_const(found)) {
            if (wanted.contains(f.file))
                out.append(QVariantMap{{QStringLiteral("dir"), f.dir}, {QStringLiteral("file"), f.file}, {QStringLiteral("text"), f.text}});
        }
        std::lock_guard<std::mutex> hold(reads->lock);
        if (Backend *target = reads->target)
            QMetaObject::invokeMethod(target, [target, tag, out] { emit target->desktopEntriesRead(tag, out); }, Qt::QueuedConnection);
    });
}

QStringList Backend::desktopEntries(const QString &dir) const
{
    // The .desktop files of one folder (no recursion, regular files only), sorted.
    QDir d(dir);
    if (!dir.startsWith(QLatin1Char('/')) || !d.exists())
        return {};
    return d.entryList({QStringLiteral("*.desktop")}, QDir::Files | QDir::Readable, QDir::Name);
}

bool Backend::autostartWriteAllowed(const QString &path) const
{
    // systemguard.h: a plain <name>.desktop of the user's autostart folder, never a symlink, under <worktree>/.dev in a dev
    // session (the isolated XDG_CONFIG_HOME of isolated.sh).
    return grassfield::settings::isAutostartWrite(path, autostartDir(), m_devRoot, m_dev);
}

QString Backend::writeAutostart(const QString &path, const QString &text) const
{
    if (!autostartWriteAllowed(path))
        return QStringLiteral("refused"); // i18n-ignore: a reason the page maps to its own sentence
    return writeText(path, text);
}

QString Backend::writeDefaultAppsFile(const QString &path, const QString &text) const
{
    if (!grassfield::settings::isDefaultAppsWrite(path, xdgConfigDir(), grassfieldStateDir(), m_devRoot, m_dev))
        return QStringLiteral("refused"); // i18n-ignore: a reason the page maps to its own sentence
    return writeText(path, text);
}

QString Backend::setDefaultApps(const QStringList &types, const QString &desktopId) const
{
    const QString path = xdgConfigDir() + QLatin1Char('/') + QLatin1String(DefaultApps::kListName);
    if (!grassfield::settings::isDefaultAppsWrite(path, xdgConfigDir(), grassfieldStateDir(), m_devRoot, m_dev))
        return QStringLiteral("refused"); // i18n-ignore: a reason the page maps to its own sentence
    return DefaultApps::writeSessionDefaults(path, types, desktopId) ? QString() : QStringLiteral("not written"); // i18n-ignore: same
}

QString Backend::setDefaultTerminal(const QString &desktopId) const
{
    const QString path = xdgConfigDir() + QLatin1Char('/') + QLatin1String(DefaultApps::kTerminalListName);
    const QString text = DefaultApps::terminalListText(desktopId);
    if (text.isEmpty() || !grassfield::settings::isDefaultAppsWrite(path, xdgConfigDir(), grassfieldStateDir(), m_devRoot, m_dev))
        return QStringLiteral("refused"); // i18n-ignore: a reason the page maps to its own sentence
    return writeText(path, text);
}

QString Backend::newPassword() const
{
    static const QString letters = QStringLiteral("abcdefghjkmnpqrstuvwxyz23456789"); // i18n-ignore: letters of a password
    QString out;
    for (int i = 0; i < 12; ++i) {
        if (i > 0 && i % 4 == 0)
            out += QLatin1Char('-');
        out += letters.at(QRandomGenerator::system()->bounded(int(letters.size())));
    }
    return out;
}

QVariantMap Backend::installColorProfile(const QString &path)
{
    if (m_dev) {
        emit suppressed(QStringLiteral("copy a colour profile")); // i18n-ignore: a log line
        return {{QStringLiteral("path"), QString()}, {QStringLiteral("error"), QCoreApplication::translate("SystemBus", "nothing is changed in a development session")}};
    }
    QString error;
    const QString copy = grassfield::settings::colorprofiles::install(path, QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/icc"), &error);
    return {{QStringLiteral("path"), copy}, {QStringLiteral("error"), error}};
}

QString Backend::fontsDir() const
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/fonts");
}

void Backend::readFonts(const QString &path, const QString &tag)
{
    using namespace grassfield::settings;
    const QStringList files = path.isEmpty() ? fontfiles::filesIn(fontsDir()) : path.startsWith(QLatin1Char('/')) && QFileInfo(path).isFile() ? QStringList{path} : QStringList();
    if (files.isEmpty()) {
        // No font of one's own; or a file that is not there, which says nothing.
        QMetaObject::invokeMethod(this, [this, tag, path] { emit finished(tag, path.isEmpty(), QString()); }, Qt::QueuedConnection);
        return;
    }
    start(QStringList{QStringLiteral("fc-scan"), QStringLiteral("--format"), QStringLiteral("%{file}\t%{family[0]}\t%{style[0]}\n")} + files, tag, 15000, Track::None);
}

QString Backend::installFont(const QString &path)
{
    if (m_dev) {
        emit suppressed(QStringLiteral("install a font")); // i18n-ignore: a log line
        return QCoreApplication::translate("SystemBus", "nothing is changed in a development session");
    }
    return grassfield::settings::fontfiles::install(path, fontsDir());
}

QString Backend::removeFont(const QString &path)
{
    if (m_dev) {
        emit suppressed(QStringLiteral("remove a font")); // i18n-ignore: a log line
        return QCoreApplication::translate("SystemBus", "nothing is changed in a development session");
    }
    return grassfield::settings::fontfiles::remove(path, fontsDir());
}

QString Backend::removeAutostart(const QString &path) const
{
    if (!autostartWriteAllowed(path))
        return QStringLiteral("refused"); // i18n-ignore: a reason the page maps to its own sentence
    QFile f(path);
    if (!f.exists())
        return QString();
    return f.remove() ? QString() : f.errorString();
}

QString Backend::qtVersion() const
{
    return QString::fromLatin1(qVersion());
}

QString Backend::entryLanguage() const
{
    return grassfield::i18n::entryLocale().name();
}

QString Backend::appVersion() const
{
    return QCoreApplication::applicationVersion();
}

QVariantMap Backend::readText(const QString &path) const
{
    QVariantMap out{{"exists", false}, {"ok", false}, {"text", QString()}};
    QFile f(path);
    if (!f.exists())
        return out;
    out["exists"] = true;
    if (!f.open(QIODevice::ReadOnly))
        return out;
    // Strictly UTF-8: a file in another encoding is not read and rewritten as replacement characters (ok stays false).
    QStringDecoder utf8(QStringDecoder::Utf8, QStringConverter::Flag::Stateless);
    const QString text = utf8(f.read(kMaxRead));
    if (utf8.hasError())
        return out;
    out["text"] = text;
    out["ok"] = true;
    return out;
}

QString Backend::writeText(const QString &path, const QString &text) const
{
    if (!QDir().mkpath(QFileInfo(path).absolutePath()))
        return QCoreApplication::translate("SystemBus", "cannot create the directory of %1").arg(path);
    QSaveFile f(path);
    if (!f.open(QIODevice::WriteOnly))
        return f.errorString();
    // All of the text, or the file as it was (stability audit 2026-12-30, ST-F10): a disk that takes only a part of a text larger
    // than Qt's buffer (16 KiB) reports no error, and commit() then put the cut file in place of the whole one (seen with Qt 6.12).
    const QByteArray bytes = text.toUtf8();
    if (f.write(bytes) != bytes.size()) {
        f.cancelWriting();
        return QCoreApplication::translate("SystemBus", "the file cannot be written");
    }
    if (!f.commit())
        return f.errorString();
    return QString();
}

namespace {
constexpr int kFolderLockMs = 2000;   // the other writer holds it for one look at the file and one rename
constexpr int kFolderLockPollMs = 5;

// The lock the writers of a shared file take on its folder, the folder of what the path leads to (a link is followed, as the
// shell's writeScript does). The descriptor that holds it, or -1 when it cannot be had within kFolderLockMs: the window never
// waits longer for a setting, and the check of replaceText alone remains.
int lockFolderOf(const QString &path)
{
    const QString real = QFileInfo(path).canonicalFilePath();
    const QString folder = QFileInfo(real.isEmpty() ? path : real).absolutePath();
    const int fd = ::open(QFile::encodeName(folder).constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (fd < 0)
        return -1;
    QElapsedTimer waited;
    waited.start();
    while (::flock(fd, LOCK_EX | LOCK_NB) != 0) {
        if ((errno != EWOULDBLOCK && errno != EINTR) || waited.elapsed() >= kFolderLockMs) {
            ::close(fd);
            return -1;
        }
        QThread::msleep(kFolderLockPollMs);
    }
    return fd;
}
} // namespace

QString Backend::replaceText(const QString &path, bool existed, const QString &expected, const QString &text) const
{
    if (!QDir().mkpath(QFileInfo(path).absolutePath()))
        return QCoreApplication::translate("SystemBus", "cannot create the directory of %1").arg(path);
    const int lock = lockFolderOf(path);
    const QVariantMap now = readText(path);
    const bool same = now.value(QStringLiteral("exists")).toBool() == existed
        && (!existed || (now.value(QStringLiteral("ok")).toBool() && now.value(QStringLiteral("text")).toString() == expected));
    const QString failure = same ? writeText(path, text) : staleText();
    if (lock >= 0)
        ::close(lock); // the lock goes with its descriptor
    return failure;
}

namespace {
// An absolute directory from the environment, cleaned; "" otherwise.
QString envDir(const char *name)
{
    const QString v = qEnvironmentVariable(name);
    return v.startsWith(QLatin1Char('/')) ? QDir::cleanPath(v) : QString();
}

constexpr int kMaxDisplayLines = 16;
constexpr qint64 kMaxTrialSeconds = 60;
} // namespace

QString Backend::softwareUpdateRunFile() const
{
    const QString run = envDir("XDG_RUNTIME_DIR");
    return run.isEmpty() ? QString() : run + QStringLiteral("/grassfield/software-update-run.json");
}

bool Backend::flockHeld(const QString &path, const QByteArray &procLocks)
{
    struct stat st {};
    if (path.isEmpty() || ::stat(QFile::encodeName(path).constData(), &st) != 0 || !S_ISREG(st.st_mode))
        return false;
    const quint64 major = ::major(st.st_dev);
    const quint64 minor = ::minor(st.st_dev);
    const quint64 inode = st.st_ino;
    // "1: FLOCK  ADVISORY  WRITE 4242 00:1f:123456 0 EOF"; a waiter's line has "->" after the number.
    for (const QByteArray &line : procLocks.split('\n')) {
        const QList<QByteArray> f = line.simplified().split(' ');
        if (f.size() < 6 || f.at(1) != "FLOCK")
            continue;
        for (const QByteArray &field : f) {
            const QList<QByteArray> id = field.split(':');
            if (id.size() != 3)
                continue;
            bool ok1 = false, ok2 = false, ok3 = false;
            if (id.at(0).toULongLong(&ok1, 16) == major && id.at(1).toULongLong(&ok2, 16) == minor && id.at(2).toULongLong(&ok3, 10) == inode && ok1
                && ok2 && ok3)
                return true;
            break;
        }
    }
    return false;
}

bool Backend::updateLockHeld() const
{
    // Cannot tell (no runtime folder, no /proc/locks): the checker's answer stands, as before U41.
    const QString run = envDir("XDG_RUNTIME_DIR");
    if (run.isEmpty())
        return true;
    QFile locks(QStringLiteral("/proc/locks"));
    if (!locks.open(QIODevice::ReadOnly))
        return true;
    return flockHeld(run + QStringLiteral("/omarchy-update.lock"), locks.readAll());
}

QString Backend::displaysStateFile() const
{
    if (m_dev) {
        const QString state = envDir("GRASSFIELD_STATE_HOME");
        return state.isEmpty() ? QString() : state + QStringLiteral("/displays.json");
    }
    const QString run = envDir("XDG_RUNTIME_DIR");
    return run.isEmpty() ? QString() : run + QStringLiteral("/grassfield-displays.json");
}

QString Backend::displaysConfFile() const
{
    if (m_dev) {
        const QString config = envDir("GRASSFIELD_CONFIG_HOME");
        return config.isEmpty() ? QString() : config + QStringLiteral("/displays.conf");
    }
    return QFileInfo(m_configFile).absolutePath() + QStringLiteral("/displays.conf");
}

QString Backend::displayTrialFile() const
{
    if (m_dev) {
        const QString state = envDir("GRASSFIELD_STATE_HOME");
        return state.isEmpty() ? QString() : state + QStringLiteral("/display-trial.conf");
    }
    const QString run = envDir("XDG_RUNTIME_DIR");
    return run.isEmpty() ? QString() : run + QStringLiteral("/grassfield-display-trial.conf");
}

QString Backend::displayLinesProblem(const QStringList &lines) const
{
    if (lines.size() > kMaxDisplayLines)
        return QCoreApplication::translate("SystemBus", "too many displays");
    QSet<QString> seen;
    for (const QString &line : lines) {
        if (!grassfield::settings::isDisplayLine(line))
            return QCoreApplication::translate("SystemBus", "a display line is not well formed");
        const bool use = line.startsWith(QLatin1Char('#')); // a display has one line of each kind at most
        const QString desc = line.startsWith(QLatin1String("#icc\t")) ? QStringLiteral("#icc ") + line.section(QLatin1Char('\t'), 1, 1)
            : use ? QLatin1Char('#') + line.section(QLatin1Char('\t'), 2, 2) : line.section(QLatin1Char('\t'), 1, 1);
        if (seen.contains(desc))
            return QCoreApplication::translate("SystemBus", "a display appears twice");
        seen.insert(desc);
    }
    return QString();
}

QStringList Backend::displaysConf() const
{
    const QString path = displaysConfFile();
    QStringList out;
    if (path.isEmpty())
        return out;
    const QVariantMap r = readText(path);
    for (const QString &line : r.value(QStringLiteral("text")).toString().split(QLatin1Char('\n'))) {
        if (grassfield::settings::isDisplayLine(line) && out.size() < kMaxDisplayLines)
            out.append(line);
    }
    return out;
}

QString Backend::writeDisplaysConf(const QStringList &lines) const
{
    const QString path = displaysConfFile();
    if (path.isEmpty())
        return QCoreApplication::translate("SystemBus", "no folder for the display settings in this session");
    const QString problem = displayLinesProblem(lines);
    if (!problem.isEmpty())
        return problem;
    const QString head = QStringLiteral("# Grassfield displays (Settings > Displays, ADR-0031): one display per line.\n"); // i18n-ignore: a file comment
    return writeText(path, head + lines.join(QLatin1Char('\n')) + (lines.isEmpty() ? QString() : QStringLiteral("\n")));
}

QString Backend::writeDisplayTrial(const QString &id, qint64 until, const QStringList &lines) const
{
    const QString path = displayTrialFile();
    if (path.isEmpty())
        return QCoreApplication::translate("SystemBus", "no folder for a display trial in this session");
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    if (!grassfield::settings::isDisplayTrialId(id) || until <= now || until > now + kMaxTrialSeconds)
        return QCoreApplication::translate("SystemBus", "the trial is not well formed");
    const QString problem = displayLinesProblem(lines);
    if (!problem.isEmpty())
        return problem;
    return writeText(path, QStringLiteral("trial %1 until %2\n").arg(id).arg(until) + lines.join(QLatin1Char('\n'))
                               + (lines.isEmpty() ? QString() : QStringLiteral("\n")));
}

QString Backend::markDisplayTrial(const QString &state, const QString &id) const
{
    const QString path = displayTrialFile();
    if (path.isEmpty())
        return QCoreApplication::translate("SystemBus", "no folder for a display trial in this session");
    if ((state != QLatin1String("kept") && state != QLatin1String("revert")) || !grassfield::settings::isDisplayTrialId(id))
        return QCoreApplication::translate("SystemBus", "the trial is not well formed");
    return writeText(path, state + QLatin1Char(' ') + id + QLatin1Char('\n'));
}

void Backend::dropFile(const QList<QUrl> &urls, QObject *page)
{
    m_dropped.with(urls, [target = QPointer<QObject>(page)](const QList<QUrl> &files) {
        // The person may have gone to another page while the portal answered.
        if (target)
            QMetaObject::invokeMethod(target, "dropped", Q_ARG(QString, files.isEmpty() ? QString() : files.first().toLocalFile()));
    });
}

QString Backend::keepDisplayTrial(const QString &id, const QStringList &lines, int answerMs)
{
    if (!m_keepId.isEmpty() && !m_keepLate)
        return QCoreApplication::translate("SystemBus", "another change is still being kept");
    const QString problem = displayLinesProblem(lines);
    if (!problem.isEmpty())
        return problem;
    const QString mark = markDisplayTrial(QStringLiteral("kept"), id);
    if (!mark.isEmpty())
        return mark;
    m_keepId = id;
    m_keepLines = lines;
    m_keepLate = false;
    const QString state = displaysStateFile();
    if (!state.isEmpty())
        watch(state);
    m_keepTimer->start(std::clamp(answerMs, 1, int(kMaxTrialSeconds * 1000)));
    return QString();
}

bool Backend::settleDisplayKeep()
{
    if (m_keepId.isEmpty())
        return false;
    const QString path = displaysStateFile();
    if (path.isEmpty())
        return false;
    const QVariantMap r = readText(path);
    const QJsonObject trial = QJsonDocument::fromJson(r.value(QStringLiteral("text")).toString().toUtf8()).object().value(QStringLiteral("trial")).toObject();
    if (trial.value(QStringLiteral("id")).toString() != m_keepId)
        return false;
    const QString state = trial.value(QStringLiteral("state")).toString();
    if (state != QLatin1String("kept") && state != QLatin1String("reverted"))
        return false;
    const QString id = m_keepId;
    const QStringList lines = m_keepLines;
    m_keepId.clear();
    m_keepLines.clear();
    m_keepLate = false;
    m_keepTimer->stop();
    // Kept: the next login reads it. Taken back first (a Keep after the shell's deadline): nothing is written.
    const QString error = state == QLatin1String("kept") ? writeDisplaysConf(lines) : QString();
    emit displayKeepSettled(id, state, error);
    return true;
}

QString Backend::run(const QStringList &argv) const
{
    // Same allow-list as query(), in every session: nothing else runs through this door.
    const bool helper = !argv.isEmpty() && grassfield::settings::namesWallpaperTool(argv.first());
    if (argv.isEmpty() || !(helper ? wallpaperAllowed(argv) : grassfield::settings::isReadOnlyQuery(argv))) {
        if (!argv.isEmpty())
            qWarning().noquote() << "refused run() of a command that is not a read-only query:" << argv.first();
        return QString();
    }
    QProcess p;
    p.setProcessEnvironment(cLocaleEnvironment());
    p.start(argv.first(), argv.mid(1), QIODevice::ReadOnly);
    if (!p.waitForFinished(kRunTimeoutMs) || p.exitStatus() != QProcess::NormalExit || p.exitCode() != 0) {
        // Never destroy a running QProcess: terminate, then kill, each with a bounded wait.
        if (p.state() != QProcess::NotRunning) {
            p.terminate();
            if (!p.waitForFinished(500)) {
                p.kill();
                p.waitForFinished(1000);
            }
        }
        return QString();
    }
    return QString::fromUtf8(p.readAllStandardOutput());
}

namespace {
// What tells one state of a file from the next: inode, size and modification time ("" while it is missing). A directory
// event names no file, so onPath compares this to know which watched file really changed.
QString watchStamp(const QString &path)
{
    struct stat st;
    if (::stat(QFile::encodeName(path).constData(), &st) != 0)
        return QString();
    return QString::number(qulonglong(st.st_ino)) + QLatin1Char(':') + QString::number(qlonglong(st.st_size)) + QLatin1Char(':')
        + QString::number(qlonglong(st.st_mtim.tv_sec)) + QLatin1Char('.') + QString::number(qlonglong(st.st_mtim.tv_nsec));
}
} // namespace

bool Backend::watch(const QString &path)
{
    // The file is replaced by rename on every atomic write, so its directory is watched too.
    const QString dir = QFileInfo(path).absolutePath();
    // Pages ask again at every visit: one entry per file, or each change would be announced once per visit.
    if (m_watched.contains(path))
        return true;
    m_watched.append(path);
    // A folder in $XDG_RUNTIME_DIR (Grassfield's own, where the shell writes the capabilities file) is made private, as
    // the shell makes it (0700): the first of them to start makes it. Anything else as before.
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (!QFileInfo(dir).isDir() && !runtime.isEmpty() && QDir::cleanPath(QFileInfo(dir).absolutePath()) == QDir::cleanPath(QFileInfo(runtime).absoluteFilePath()))
        QDir().mkdir(dir, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    else
        QDir().mkpath(dir);
    m_watcher.addPath(dir);
    if (QFile::exists(path))
        m_watcher.addPath(path);
    m_watchStamps.insert(path, watchStamp(path));
    return true;
}

void Backend::onPath(const QString &path)
{
    for (const QString &w : std::as_const(m_watched)) {
        // After a rename the old inode is gone from the watcher: add the new file.
        if (QFile::exists(w) && !m_watcher.files().contains(w))
            m_watcher.addPath(w);
        if (path != w && path != QFileInfo(w).absolutePath())
            continue;
        // A directory changes for any of its files (the runtime directory holds many): only the file whose own state
        // moved is announced, and a rename is announced once although the file and its directory both report it.
        const QString stamp = watchStamp(w);
        if (stamp == m_watchStamps.value(w))
            continue;
        m_watchStamps.insert(w, stamp);
        emit fileChanged(w);
    }
}
