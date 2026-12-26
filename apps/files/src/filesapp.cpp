#include "filesapp.h"
#include "actionjob.h"
#include "applicationslogic.h"
#include "archivefolder.h"
#include "archivelogic.h"
#include "appscope.h"
#include "chromecaps.h"
#include "autoappearance.h"
#include "controlsside.h"
#include "density.h"

#include "filelogic.h"
#include "ongoing.h"
#include "launchguard.h"
#include "localcopy.h"
#include "navlogic.h"
#include "gitwatch.h"
#include "phonelogic.h"
#include "ownershipchange.h"
#include "permissionlogic.h"
#include "programlaunch.h"
#include "foldercompare.h"
#include "folderduplicates.h"
#include "foldermodel.h"
#include "folderstylelogic.h"
#include "fskind.h"
#include "imagerotate.h"
#include "kioprompts.h"
#include "placesmodel.h"
#include "recents.h"
#include "renamebatch.h"
#include "renamelogic.h"
#include "searchlogic.h"
#include "sharedlogic.h"
#include "taglogic.h"
#include "tagstore.h"
#include "workers.h"

#include <QClipboard>
#include <QDateTime>
#include <QLocale>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QDropEvent>
#include <QMimeData>
#include <QMimeDatabase>
#include <QProcess>
#include <QPair>
#include <QPointer>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QUuid>
#include <QThread>
#include <QTimer>
#include <QWindow>

#include <cerrno>
#include <memory>

#include <dirent.h>
#include <fcntl.h>
#include <grp.h>
#include <pwd.h>
#include <sys/stat.h>
#include <unistd.h>

#include <KApplicationTrader>
#include <KDirNotify>
#include <KIO/ApplicationLauncherJob>
#include <KIO/CopyJob>
#include <KIO/DeleteJob>
#include <KIO/DirectorySizeJob>
#include <KIO/EmptyTrashJob>
#include <KIO/FileCopyJob>
#include <KIO/FileUndoManager>
#include <KIO/JobUiDelegateFactory>
#include <KIO/MkdirJob>
#include <KIO/DesktopExecParser>
#include <KIO/OpenUrlJob>
#include <KIO/Paste>
#include <KIO/PasteJob>
#include <KIO/RestoreJob>
#include <KIO/SimpleJob>
#include <KIO/StatJob>
#include <KIO/StoredTransferJob>
#include <KProtocolManager>

namespace
{
const QString kGnomeCopied = QStringLiteral("x-special/gnome-copied-files");
// Files' own mark on a cut it put on the clipboard (a token per cut): Esc cancels only such a cut (integrator review, L1).
const QString kFilesCut = QStringLiteral("application/x-grassfield-files-cut");

// The clipboard says the items were cut, the KDE way or the GNOME way (Nautilus writes only its own list).
bool clipboardSaysCut(const QMimeData *data)
{
    return data && (KIO::isClipboardDataCut(data) || FileLogic::gnomeCopiedFilesCut(data->data(kGnomeCopied)));
}

// The items of the clipboard as compared for a cut (no trailing slash).
QSet<QUrl> clipboardItems(const QMimeData *data)
{
    QSet<QUrl> out;
    for (const QUrl &u : KioDialogs::pastableItems(data))
        out.insert(u.adjusted(QUrl::StripTrailingSlash));
    return out;
}

FolderModel *asFolder(QObject *object)
{
    return qobject_cast<FolderModel *>(object);
}

// Grassfield's delegate asks KIO's questions (a name that exists, an item to skip, a certificate…) as the window's sheets
// (ADR-0035 D-12 a, kioprompts.h); errors are shown by the app itself (operationFailed), so automatic error dialogs stay off.
void attachDelegate(KJob *job)
{
    job->setUiDelegate(KioDialogs::createDelegate(KJobUiDelegate::AutoHandlingDisabled));
}

QUrl childUrl(const QUrl &directory, const QString &name)
{
    QUrl u = directory.adjusted(QUrl::StripTrailingSlash);
    u.setPath(u.path() + QLatin1Char('/') + name);
    return u;
}

bool localExists(const QUrl &url)
{
    return url.isLocalFile() && QFileInfo::exists(url.toLocalFile());
}

// The entries of the local folder `directory`, listed once and indexed by composed name (audit F5); empty for any other.
// Whether a name is taken there is then a lookup: `index.taken(name, except)` (equal or an NFC/NFD twin, other than `except`).
FileLogic::NameIndex folderIndex(const QUrl &directory)
{
    if (!directory.isLocalFile())
        return {};
    return FileLogic::NameIndex(QDir(directory.toLocalFile()).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System));
}

// The one listing per folder of a batch (Rename N Items, Duplicate, Put Back): each parent listed once.
FileLogic::NameIndex &indexFor(QHash<QUrl, FileLogic::NameIndex> &indexes, const QUrl &directory)
{
    auto it = indexes.find(directory);
    if (it == indexes.end())
        it = indexes.insert(directory, folderIndex(directory));
    return *it;
}

// True (after saying why) when an item of `sources` would land next to a name that only differs from its own by Unicode
// normalization in the local folder whose entries are `entries`: the file system would keep both, the person sees two of the
// same name. An exact match is left to the file operation (its conflict handling asks).
bool refuseTwin(FilesApp *app, const FileLogic::NameIndex &entries, const QList<QUrl> &sources)
{
    for (const QUrl &u : sources) {
        const QString twin = entries.twin(u.fileName());
        if (!twin.isEmpty()) {
            emit app->operationFailed(FilesApp::tr("“%1” can’t be copied or moved here: the folder has “%2”, which has the same name once accents are composed. Rename one of them first.")
                                          .arg(FileLogic::displayName(u.fileName()), FileLogic::displayName(twin)));
            return true;
        }
    }
    return false;
}

// A copy, move or drop of at least this many items looks at its destination off the GUI thread (audit F5).
constexpr int kBigBatch = 64;

// What a copy, move or drop needs to know of its destination: its entries (refuseTwin) and, for a drop, whether every
// item comes from the destination's volume (the device of each item's folder, looked up once per folder).
struct DestinationFacts {
    FileLogic::NameIndex names;
    bool sameVolume = false;
};

DestinationFacts destinationFacts(const QUrl &destination, const QList<QUrl> &sources, bool volumes)
{
    DestinationFacts facts;
    facts.names = folderIndex(destination);
    if (!volumes || !destination.isLocalFile())
        return facts;
    const QByteArray device = QStorageInfo(destination.toLocalFile()).device();
    facts.sameVolume = !device.isEmpty();
    QHash<QString, QByteArray> devices;
    for (const QUrl &u : sources) {
        if (!u.isLocalFile()) {
            facts.sameVolume = false;
            break;
        }
        const QString parent = u.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash).toLocalFile();
        auto it = devices.find(parent);
        if (it == devices.end())
            it = devices.insert(parent, QStorageInfo(parent.isEmpty() ? QStringLiteral("/") : parent).device());
        if (*it != device) {
            facts.sameVolume = false;
            break;
        }
    }
    return facts;
}

// Runs `then` with the destination's facts: at once for a few items, after a worker found them for a big batch (one listing
// of a folder of 20,000 entries and a mount table read per folder of the items, never on the GUI thread then). Nothing runs
// when `context` is gone by then.
void withDestination(QObject *context, const QUrl &destination, const QList<QUrl> &sources, bool volumes,
                     const std::function<void(const DestinationFacts &)> &then)
{
    if (sources.size() < kBigBatch || !destination.isLocalFile()) {
        then(destinationFacts(destination, sources, volumes));
        return;
    }
    auto facts = std::make_shared<DestinationFacts>();
    Workers::run(
        context, [facts, destination, sources, volumes] { *facts = destinationFacts(destination, sources, volumes); },
        [facts, then] { then(*facts); });
}

// Scripted scenarios set GRASSFIELD_FILES_NO_LAUNCH=1: opening reports an error instead of starting
// applications (a test must never launch the owner's apps). Logged so the scenario can assert it.
bool launchingBlocked()
{
    if (qEnvironmentVariableIntValue("GRASSFIELD_FILES_NO_LAUNCH") != 1)
        return false;
    qInfo("grassfield-files: launch blocked (GRASSFIELD_FILES_NO_LAUNCH=1)");
    return true;
}

// Tags listed in the sidebar's Tags section at most.
constexpr int kMaxKnownTags = 64;
constexpr int kMaxHiddenTags = 256;
// The editor of Capture, for Annotate a Copy, and the longest side of the copy it is given: it reads at most 256 MB of pixels
// (apps/screenshot/src/screenshotlogic.h, kAllocationLimitMb), a square of this side.
const QString kPictureEditor = QStringLiteral("org.grassfield.Screenshot.desktop");
constexpr int kPictureEditorSide = 8192;

// View settings that found another Files process writing (FolderViews Busy): the first retry, the longest pause, and the
// one bounded wait, at exit.
// How long what a menu read of an item is kept (FilesApp::menuFacts).
constexpr int kMenuFactsMs = 2000;
// A view or sort choice is written this long after the click (FilesApp::setFolderView).
constexpr int kFolderViewsWriteDelayMs = 300;
constexpr int kFolderViewsRetryFirstMs = 50;
constexpr int kFolderViewsRetryMaxMs = 5000;
constexpr int kFolderViewsExitWaitMs = 500;

// Singular/plural pair (no translation catalogs with numerus forms yet, like the Settings app).
// English's one item is its own string; `many` is already a %n plural (tr(..., "", n): each language's forms, docs/specs/i18n.md).
QString countText(const QString &one, const QString &many, qsizetype n)
{
    return n == 1 ? one : many;
}

} // namespace

FilesApp::FilesApp(const QList<QUrl> &initialUrls, QObject *parent)
    : QObject(parent)
    , m_initialUrls(initialUrls)
    , m_prompts(KioDialogs::install(new KioPrompts(this),
                                    [this](const QString &message) {
                                        emit operationFailed(message);
                                    }))
    , m_places(new PlacesModel(this))
    , m_settings(QStringLiteral("Grassfield"), QStringLiteral("Files"))
    , m_folderViews(grassfield::apps::runmode::stateDir() + QStringLiteral("/files-views.json"))
    , m_windowsStore(grassfield::apps::runmode::stateDir() + QStringLiteral("/files-windows.json"))
    , m_templates(Templates::userFolder())
    , m_userActions(UserActions::userFolder())
{
    // What can be written on the item may be something else now; before the cards ask.
    connect(this, &FilesApp::permissionsChanged, this, [this](const QUrl &url) { m_tagCache.invalidate(url.toLocalFile()); });
    m_rotations.setMaxThreadCount(1);
    connect(&m_templates, &Templates::changed, this, &FilesApp::templatesChanged);
    connect(&m_userActions, &UserActions::changed, this, &FilesApp::userActionsChanged);
    m_userActions.refresh();
    // A folder made by hand since: seen when the person comes back.
    connect(qApp, &QGuiApplication::applicationStateChanged, this, [this](Qt::ApplicationState state) {
        if (state == Qt::ApplicationActive && !m_userActions.watched())
            m_userActions.refresh();
    });
    m_templates.refresh();
    // What a Files that was killed during a Compress or an Expand left in its staging names (".grassfield-expand-…", not
    // marked yet), removed off the GUI thread (second counter-review of fd5823de, m2).
    QThreadPool::globalInstance()->start([] {
        ArchiveJob::sweepStaleStaging();
    });
    LocalCopy::sweep();
    // What KIO moves, for Files (an undo too) or another application, is said on the session bus.
    auto *notify = new OrgKdeKDirNotifyInterface(QString(), QString(), QDBusConnection::sessionBus(), this);
    connect(notify, &OrgKdeKDirNotifyInterface::FileRenamedWithLocalPath, this, [this](const QString &from, const QString &to, const QString &) {
        emit itemsMoved({QUrl(from)}, {QUrl(to)});
    });
    connect(notify, &OrgKdeKDirNotifyInterface::FileRenamed, this, [this](const QString &from, const QString &to) {
        emit itemsMoved({QUrl(from)}, {QUrl(to)});
    });
    connect(notify, &OrgKdeKDirNotifyInterface::FileMoved, this, [this](const QString &from, const QString &to) {
        emit itemsMoved({QUrl(from)}, {QUrl(to)});
    });
    auto *undo = KIO::FileUndoManager::self();
    connect(undo, &KIO::FileUndoManager::undoAvailable, this, &FilesApp::undoChanged);
    connect(undo, &KIO::FileUndoManager::redoAvailable, this, &FilesApp::undoChanged);
    connect(undo, &KIO::FileUndoManager::undoTextChanged, this, &FilesApp::undoChanged);
    connect(undo, &KIO::FileUndoManager::redoTextChanged, this, &FilesApp::undoChanged);
    // A new command of KIO's ends the redo history, ours included (KIO clears its own).
    connect(undo, &KIO::FileUndoManager::jobRecordingStarted, this, [this] {
        m_redoCustom.clear();
        m_redoKinds.clear();
        emit undoChanged();
    });
    // An undo of KIO's that failed or was declined leaves nothing to redo, but undo() already noted one: with KIO's redo
    // history empty, that note on top hid Files' own redo commands under it. KIO sends this once the job is over and its
    // history unlocked, after a success has put the command on its redo history.
    connect(undo, &KIO::FileUndoManager::undoJobFinished, this, [this] {
        bool dropped = false;
        while (!m_redoKinds.isEmpty() && !m_redoKinds.last() && !KIO::FileUndoManager::self()->isRedoAvailable()) {
            m_redoKinds.removeLast();
            dropped = true;
        }
        if (dropped)
            emit undoChanged();
    });
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, &FilesApp::readClipboardCut);
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, &FilesApp::clipboardChanged);
    readClipboardCut();
    connect(qGuiApp, &QGuiApplication::focusWindowChanged, this, &FilesApp::focusWindowChanged);
    connect(m_places, &PlacesModel::error, this, &FilesApp::operationFailed);
    connect(&m_facts, &FactsReader::changed, this, [this] {
        ++m_factsRevision;
        emit factsRevisionChanged();
    });
    connect(&m_glance, &GlanceLink::openChanged, this, &FilesApp::glanceOwnerChanged);
    connect(&m_glance, &GlanceLink::openChanged, this, [this] {
        if (!m_glance.open())
            m_glanceCopies.clear();
    });
    connect(&m_glance, &GlanceLink::moved, this, &FilesApp::glanceMoved);
    connect(&m_glance, &GlanceLink::asked, this, [this](const QUrl &url, const QString &what) {
        if (what == QLatin1String("get"))
            m_glanceCopies.get(url);
        else if (what == QLatin1String("keep"))
            m_glanceCopies.keep(url);
        else
            emit glanceOpens(url);
    });
    connect(&m_glanceCopies, &GlanceCopies::changed, &m_glance, &GlanceLink::tell);
    connect(&m_glance, &GlanceLink::failed, this, [this](bool started) {
        emit operationFailed(started ? tr("Glance stopped unexpectedly.") : tr("Glance could not be started."));
    });
    m_savedSearches = new SavedSearches(QString(), this);
    connect(m_savedSearches, &SavedSearches::changed, this, &FilesApp::publishSavedSearches);
    publishSavedSearches();
    // The progress window's rows are published at most four times a second (KIO reports every few kilobytes).
    m_progressTimer.setSingleShot(true);
    m_progressTimer.setInterval(kProgressDelayMs);
    connect(&m_progressTimer, &QTimer::timeout, this, &FilesApp::publishJobs);
    // The jobs in the menu bar (ADR-0052): Stop there stops the job as the Copy window's button does.
    connect(KioDialogs::installed(), &KioPrompts::skipped, this, &FilesApp::leftBehind);
    m_transfers.setOneAtATime(m_settings.value(QStringLiteral("transfers/oneAtATime"), false).toBool());
    m_ongoing = new grassfield::apps::OngoingPublisher(this);
    connect(m_ongoing, &grassfield::apps::OngoingPublisher::actionInvoked, this, [this](const QString &id, const QString &action) {
        bool ok = false;
        const int job = id.startsWith(QLatin1String("copy-")) ? id.mid(5).toInt(&ok) : 0;
        if (!ok)
            return;
        if (action == QLatin1String("stop"))
            cancelJob(job);
        else if (action == QLatin1String("pause"))
            pauseJob(job);
        else if (action == QLatin1String("resume"))
            resumeJob(job);
    });
    qApp->installEventFilter(this);

    // Appearance follows grassfield.json like every Grassfield surface (read only).
    const QString file = configFile();
    // Never create the directory: this app only reads the file (defaults apply until it exists).
    const QString configDir = QFileInfo(file).absolutePath();
    if (QFileInfo(configDir).isDir())
        m_watcher.addPath(configDir);
    if (QFileInfo::exists(file))
        m_watcher.addPath(file);
    // The shell's capabilities file (chromecaps.h, ADR-0015 Q4b): its own folder (Grassfield's runtime folder, not all of
    // $XDG_RUNTIME_DIR) and the file; the parent only until the folder exists.
    const auto watchCapabilities = [this] { grassfield::apps::watchCapabilities(m_watcher); };
    watchCapabilities();
    const auto reread = [this, watchCapabilities] {
        const QString f = configFile();
        if (QFileInfo::exists(f) && !m_watcher.files().contains(f))
            m_watcher.addPath(f);
        watchCapabilities();
        const QString styles = m_folderStyles.fallbackFile();
        if (QFileInfo::exists(styles) && !m_watcher.files().contains(styles))
            m_watcher.addPath(styles);
        readAppearance();
        // The per-user folder style store (same directory) changed under us: every listing reads its folders again.
        if (m_folderStyles.reload()) {
            ++m_folderStyleRevision;
            emit folderStyleRevisionChanged();
            emit allFolderStylesChanged();
        }
    };
    if (QFileInfo::exists(m_folderStyles.fallbackFile()))
        m_watcher.addPath(m_folderStyles.fallbackFile());
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, reread);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, reread);
    readAppearance();
    // Auto appearance: the schedule is re-evaluated each minute while the setting is "auto".
    // On the wall clock's minute, as every process with "auto" (autoappearance.h armOnTheMinute; UI audit of 2026-12-12, M2).
    connect(&m_autoTimer, &QTimer::timeout, this, [this] {
        grassfield::apps::armOnTheMinute(m_autoTimer);
        if (m_autoAppearance)
            readAppearance();
    });
    grassfield::apps::armOnTheMinute(m_autoTimer);

    // The sidebar's Tags section (the tags seen in use: on shown items, set or searched in Files) and the sidebar's Favorites
    // as the user edited them (FP-27), kept across sessions and shared with the other processes (rereadShared).
    rereadShared();
    publishKnownTags();
    m_places->setFavorites(m_sidebarFolders, m_sidebarHidden);
    watchSettings();

    m_folderViewsRetry.setSingleShot(true);
    connect(&m_folderViewsRetry, &QTimer::timeout, this, [this] {
        QString error;
        const FolderViews::WriteResult result = m_folderViews.flush(&error);
        folderViewsWritten(result, error);
    });
}

FilesApp::~FilesApp()
{
    // A picture being turned is finished before Files goes (its replacement is written whole or not at all).
    m_rotations.waitForDone();
    if (!m_folderViews.hasPending())
        return;
    QString error;
    if (m_folderViews.flush(&error, kFolderViewsExitWaitMs) != FolderViews::WriteResult::Written && !error.isEmpty())
        qWarning("grassfield-files: view settings not kept: %s", qUtf8Printable(error));
}

QString FilesApp::configFile() const
{
    return grassfield::apps::runmode::configDir() + QStringLiteral("/grassfield.json");
}

void FilesApp::readAppearance()
{
    QFile f(configFile());
    QJsonObject root;
    if (f.open(QIODevice::ReadOnly))
        root = QJsonDocument::fromJson(f.read(4 * 1024 * 1024)).object();
    // Same rule as the shell and Settings: "light" is light, "auto" follows the local schedule, anything else renders dark.
    const QString setting = root.value(QStringLiteral("appearance")).toString();
    m_autoAppearance = setting == QLatin1String("auto");
    const bool dark = grassfield::apps::isDarkAppearance(setting, QTime::currentTime());
    const QJsonObject a11y = root.value(QStringLiteral("accessibility")).toObject();
    const bool reduce = a11y.value(QStringLiteral("reduceMotion")).toBool(false);
    // Increase Contrast and Text size, read as the Store and Settings read them (ADR-0039 step 23).
    const bool contrast = a11y.value(QStringLiteral("increaseContrast")).toBool(false);
    const qreal scale = qBound(1.0, a11y.value(QStringLiteral("textSize")).toDouble(1), 1.3);
    const QString density = grassfield::apps::densityName(root.value(QStringLiteral("density")).toString());
    const QString controlsSide = grassfield::apps::controlsSideName(root);
    // Icon appearance: the same validation as the shell (unknown values fall back to the defaults).
    const QJsonObject icons = root.value(QStringLiteral("icons")).toObject();
    QString mode = icons.value(QStringLiteral("mode")).toString();
    if (!QStringList{QStringLiteral("dark"), QStringLiteral("clear"), QStringLiteral("tinted")}.contains(mode))
        mode = QStringLiteral("default");
    QString tint = icons.value(QStringLiteral("tint")).toString();
    static const QRegularExpression hex(QStringLiteral("^#[0-9a-fA-F]{6}$"));
    if (!hex.match(tint).hasMatch())
        tint = QStringLiteral("accent");
    QString folderColor = icons.value(QStringLiteral("folderColor")).toString();
    static const QRegularExpression folderHex(QStringLiteral("^(theme|accent|#[0-9a-fA-F]{6})$"));
    if (!folderHex.match(folderColor).hasMatch())
        folderColor = QStringLiteral("theme");
    // Accent colour: same names as ui/Grassfield/Ui/Accent.js; anything else reads as the default.
    QString accent = root.value(QStringLiteral("accent")).toObject().value(QStringLiteral("color")).toString();
    if (!QStringList{QStringLiteral("blue"), QStringLiteral("purple"), QStringLiteral("pink"), QStringLiteral("red"), QStringLiteral("orange"),
                     QStringLiteral("yellow"), QStringLiteral("green"), QStringLiteral("graphite")}.contains(accent))
        accent = QStringLiteral("multicolor");
    // Text highlight colour: "automatic" or one of the same names (ui/Grassfield/Ui/Accent.js highlight).
    QString highlight = root.value(QStringLiteral("accent")).toObject().value(QStringLiteral("highlight")).toString();
    if (!QStringList{QStringLiteral("blue"), QStringLiteral("purple"), QStringLiteral("pink"), QStringLiteral("red"), QStringLiteral("orange"),
                     QStringLiteral("yellow"), QStringLiteral("green"), QStringLiteral("graphite")}.contains(highlight))
        highlight = QStringLiteral("automatic");
    const QString shortcuts = grassfield::apps::shortcutStyle(root.value(QStringLiteral("keyboard")).toObject().value(QStringLiteral("shortcutStyle")).toString(), m_macDevice);
    // Same rule as the compositor plugin: anything but "minimize" and "none" is the default, "zoom".
    QString doubleClick = root.value(QStringLiteral("windows")).toObject().value(QStringLiteral("titlebarDoubleClick")).toString();
    if (doubleClick != QLatin1String("minimize") && doubleClick != QLatin1String("none"))
        doubleClick = QStringLiteral("zoom");
    const bool canMinimize = grassfield::apps::minimizeAvailableInFile();
    if (doubleClick != m_titlebarDoubleClick || canMinimize != m_canMinimize) {
        m_titlebarDoubleClick = doubleClick;
        m_canMinimize = canMinimize;
        emit appearanceChanged();
    }
    if (dark != m_dark || reduce != m_reduceMotion || contrast != m_increaseContrast || scale != m_textScale || density != m_density || controlsSide != m_controlsSide || mode != m_iconMode || tint != m_iconTint
        || folderColor != m_folderColor || accent != m_accentColor || highlight != m_accentHighlight || shortcuts != m_shortcutStyle) {
        m_accentColor = accent;
        m_accentHighlight = highlight;
        m_shortcutStyle = shortcuts;
        m_folderColor = folderColor;
        m_dark = dark;
        m_reduceMotion = reduce;
        m_increaseContrast = contrast;
        m_textScale = scale;
        m_density = density;
        m_controlsSide = controlsSide;
        m_iconMode = mode;
        m_iconTint = tint;
        emit appearanceChanged();
    }
}

QObject *FilesApp::focusWindow() const
{
    return QGuiApplication::focusWindow();
}

QObject *FilesApp::places() const
{
    return m_places;
}

void FilesApp::followPhones()
{
    m_places->followPhones();
}

QObject *FilesApp::prompts() const
{
    return m_prompts;
}

QObject *FilesApp::applicationChooser() const
{
    return m_prompts->applications();
}

QString FilesApp::homePath() const
{
    return QDir::homePath();
}

// Whether Undo would take Files' own newest command rather than KIO's (the newer of the two by serial number).
bool FilesApp::customUndoIsNext() const
{
    auto *kio = KIO::FileUndoManager::self();
    return !m_undoCustom.isEmpty() && (!kio->isUndoAvailable() || m_undoCustom.last().serial > kio->currentCommandSerialNumber());
}

namespace
{
// What the user is told after a command stopped part-way: all was put back, or these items stayed changed (and Undo, which
// the caller keeps for them, puts them back).
QString rollbackNote(const BatchOps::Steps &stayed)
{
    if (stayed.isEmpty())
        return FilesApp::tr("Nothing was changed.");
    QStringList names;
    for (const BatchOps::Step &step : stayed) {
        if (names.size() < 3)
            names << QStringLiteral("“%1”").arg(FileLogic::displayName(QFileInfo(step.to).fileName()));
    }
    QString list = names.join(QStringLiteral(", "));
    if (stayed.size() > names.size())
        list += FilesApp::tr(" and %n more", "", int(stayed.size() - names.size()));
    return FilesApp::tr("These stayed changed: %1. Undo puts them back.").arg(list);
}
} // namespace

bool FilesApp::canUndo() const
{
    return m_turning == 0 && (!m_undoCustom.isEmpty() || KIO::FileUndoManager::self()->isUndoAvailable());
}

QString FilesApp::undoText() const
{
    if (customUndoIsNext())
        return tr("Undo %1").arg(m_undoCustom.last().text);
    return KIO::FileUndoManager::self()->undoText();
}

bool FilesApp::canRedo() const
{
    // The redo history is the undone commands of Files (m_redoKinds): a command made after an undo ends it, whatever KIO
    // still keeps on its own redo stack.
    if (m_redoKinds.isEmpty() || m_turning > 0)
        return false;
    return m_redoKinds.last() ? !m_redoCustom.isEmpty() : KIO::FileUndoManager::self()->isRedoAvailable();
}

QString FilesApp::redoText() const
{
    if (m_redoKinds.isEmpty())
        return {};
    if (m_redoKinds.last())
        return m_redoCustom.isEmpty() ? QString() : tr("Redo %1").arg(m_redoCustom.last().text);
    return KIO::FileUndoManager::self()->redoText();
}

void FilesApp::recordCustom(const QString &text, const BatchOps::Steps &steps)
{
    if (!steps.isEmpty())
        recordCustom(CustomCommand{0, text, steps});
}

void FilesApp::recordCustom(CustomCommand command)
{
    // A new command ends the redo history; KIO's own redo stack stays but is never reached again (m_redoKinds is empty).
    m_redoCustom.clear();
    m_redoKinds.clear();
    command.serial = KIO::FileUndoManager::self()->newCommandSerialNumber();
    m_undoCustom.append(command);
    emit undoChanged();
}

bool FilesApp::canPaste() const
{
    return !KioDialogs::pastableItems(QGuiApplication::clipboard()->mimeData()).isEmpty();
}

int FilesApp::clipboardCount() const
{
    return int(KioDialogs::pastableItems(QGuiApplication::clipboard()->mimeData()).size());
}

void FilesApp::readClipboardCut()
{
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    // Any file manager's cut fades its items here; only Files' own is Esc's (cutPending).
    const QSet<QUrl> cut = clipboardSaysCut(data) ? clipboardItems(data) : QSet<QUrl>();
    if (cut == m_cutUrls)
        return;
    m_cutUrls = cut;
    emit cutUrlsChanged();
}

bool FilesApp::clipboardHoldsCut(const QSet<QUrl> &urls) const
{
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    return !urls.isEmpty() && clipboardSaysCut(data) && clipboardItems(data) == urls;
}

bool FilesApp::cutPending() const
{
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    return !m_ownCutToken.isEmpty() && data && data->data(kFilesCut) == m_ownCutToken && clipboardHoldsCut(m_ownCutUrls);
}

void FilesApp::cancelCut()
{
    // Only a cut Files wrote and the clipboard still holds: another file manager's cut, or anything copied since, stays.
    if (!cutPending())
        return;
    m_ownCutUrls.clear();
    m_ownCutToken.clear();
    QGuiApplication::clipboard()->clear();
    // The clipboard tells its change itself; read it now too (a platform may answer later).
    readClipboardCut();
    emit clipboardChanged();
}

QString FilesApp::viewMode() const
{
    const QString mode = m_settings.value(QStringLiteral("view/mode"), QStringLiteral("icons")).toString();
    return mode == QLatin1String("list") || mode == QLatin1String("columns") || mode == QLatin1String("gallery") ? mode : QStringLiteral("icons");
}

void FilesApp::setViewMode(const QString &mode)
{
    if (mode == viewMode())
        return;
    m_settings.setValue(QStringLiteral("view/mode"), mode);
    emit prefsChanged();
}

int FilesApp::sortKey() const
{
    return qBound(0, m_settings.value(QStringLiteral("view/sortKey"), 0).toInt(), FileLogic::kSortKeyCount - 1);
}

void FilesApp::setSortKey(int key)
{
    if (key == sortKey())
        return;
    m_settings.setValue(QStringLiteral("view/sortKey"), key);
    emit prefsChanged();
}

bool FilesApp::sortDescending() const
{
    return m_settings.value(QStringLiteral("view/sortDescending"), false).toBool();
}

void FilesApp::setSortDescending(bool on)
{
    if (on == sortDescending())
        return;
    m_settings.setValue(QStringLiteral("view/sortDescending"), on);
    emit prefsChanged();
}

bool FilesApp::foldersFirst() const
{
    return m_settings.value(QStringLiteral("view/foldersFirst"), true).toBool();
}

void FilesApp::setFoldersFirst(bool on)
{
    if (on == foldersFirst())
        return;
    m_settings.setValue(QStringLiteral("view/foldersFirst"), on);
    emit prefsChanged();
}

bool FilesApp::showHidden() const
{
    return m_settings.value(QStringLiteral("view/showHidden"), false).toBool();
}

void FilesApp::setShowHidden(bool on)
{
    if (on == showHidden())
        return;
    m_settings.setValue(QStringLiteral("view/showHidden"), on);
    emit prefsChanged();
}

bool FilesApp::galleryInfo() const
{
    return m_settings.value(QStringLiteral("view/galleryInfo"), true).toBool();
}

void FilesApp::setGalleryInfo(bool on)
{
    if (on == galleryInfo())
        return;
    m_settings.setValue(QStringLiteral("view/galleryInfo"), on);
    emit prefsChanged();
}

bool FilesApp::tabBarShown() const
{
    return m_settings.value(QStringLiteral("view/tabBar"), false).toBool();
}

void FilesApp::setTabBarShown(bool on)
{
    if (on == tabBarShown())
        return;
    m_settings.setValue(QStringLiteral("view/tabBar"), on);
    emit prefsChanged();
}

bool FilesApp::pathBarShown() const
{
    return m_settings.value(QStringLiteral("view/pathBar"), false).toBool();
}

void FilesApp::setPathBarShown(bool on)
{
    if (on == pathBarShown())
        return;
    m_settings.setValue(QStringLiteral("view/pathBar"), on);
    emit prefsChanged();
}

bool FilesApp::statusBarShown() const
{
    return m_settings.value(QStringLiteral("view/statusBar"), false).toBool();
}

void FilesApp::setStatusBarShown(bool on)
{
    if (on == statusBarShown())
        return;
    m_settings.setValue(QStringLiteral("view/statusBar"), on);
    emit prefsChanged();
}

bool FilesApp::sidebarShown() const
{
    return m_settings.value(QStringLiteral("view/sidebar"), true).toBool();
}

void FilesApp::setSidebarShown(bool on)
{
    if (on == sidebarShown())
        return;
    m_settings.setValue(QStringLiteral("view/sidebar"), on);
    emit prefsChanged();
}

bool FilesApp::previewPane() const
{
    return m_settings.value(QStringLiteral("view/preview"), false).toBool();
}

void FilesApp::setPreviewPane(bool on)
{
    if (on == previewPane())
        return;
    m_settings.setValue(QStringLiteral("view/preview"), on);
    emit prefsChanged();
}

bool FilesApp::columnPreview() const
{
    return m_settings.value(QStringLiteral("view/columnPreview"), true).toBool();
}

void FilesApp::setColumnPreview(bool on)
{
    if (on == columnPreview())
        return;
    m_settings.setValue(QStringLiteral("view/columnPreview"), on);
    emit prefsChanged();
}

double FilesApp::leftFolderShare() const
{
    const double share = m_settings.value(QStringLiteral("view/leftFolderShare")).toDouble();
    return share > 0 && share < 1 ? share : 0;
}

void FilesApp::setLeftFolderShare(double share)
{
    if (qFuzzyCompare(1 + share, 1 + leftFolderShare()))
        return;
    if (share > 0 && share < 1)
        m_settings.setValue(QStringLiteral("view/leftFolderShare"), share);
    else
        m_settings.remove(QStringLiteral("view/leftFolderShare"));
    emit prefsChanged();
}

int FilesApp::keptWidth(const QString &key) const
{
    const int width = m_settings.value(key).toInt();
    return width > 0 && width <= FolderViews::kMaxColumnWidth ? width : 0;
}

void FilesApp::keepWidth(const QString &key, int width)
{
    if (width == keptWidth(key))
        return;
    if (width > 0)
        m_settings.setValue(key, width);
    else
        m_settings.remove(key);
    emit prefsChanged();
}

QList<QUrl> FilesApp::rotatableImages(const QList<QUrl> &urls) const
{
    QList<QUrl> out;
    if (urls.size() > kMaxQuickActionItems)
        return out;
    static const QMimeDatabase mimes;
    for (const QUrl &url : urls) {
        if (!url.isLocalFile())
            continue;
        const QFileInfo fi(url.toLocalFile());
        if (fi.isSymLink() || !fi.isFile() || !fi.isWritable())
            continue;
        if (ImageRotate::methodFor(mimes.mimeTypeForFile(fi).name().toLatin1()) != ImageRotate::Method::None)
            out.append(url);
    }
    return out;
}

void FilesApp::rotateImages(const QList<QUrl> &urls, bool clockwise)
{
    QStringList paths;
    for (const QUrl &url : rotatableImages(urls))
        paths.append(url.toLocalFile());
    turn(paths, clockwise, [this, clockwise](const QStringList &turned) {
        if (!turned.isEmpty())
            recordCustom(CustomCommand{0, clockwise ? tr("Rotate Right") : tr("Rotate Left"), {}, turned, clockwise});
    });
}

void FilesApp::turn(const QStringList &paths, bool clockwise, const std::function<void(const QStringList &)> &done)
{
    if (paths.isEmpty())
        return;
    ++m_turning;
    emit undoChanged();
    // A large picture or a slow disk must not stop the windows: the files are read and written on m_rotations' thread.
    m_rotations.start([this, paths, clockwise, done] {
        const QMimeDatabase mimes;
        QStringList failures;
        QStringList turned;
        for (const QString &path : paths) {
            const QString error = ImageRotate::rotate(path, mimes.mimeTypeForFile(path).name().toLatin1(), clockwise);
            if (error.isEmpty())
                turned.append(path);
            else
                failures.append(tr("“%1” couldn’t be turned: %2.").arg(FileLogic::displayName(QFileInfo(path).fileName()), error));
        }
        QMetaObject::invokeMethod(this, [this, failures, turned, done] {
            --m_turning;
            for (const QString &failure : failures)
                emit operationFailed(failure);
            // Listings and thumbnails follow (KDirLister refreshes the items, the thumbnails are made again).
            QList<QUrl> changed;
            for (const QString &path : turned)
                changed.append(QUrl::fromLocalFile(path));
            if (!changed.isEmpty())
                org::kde::KDirNotify::emitFilesChanged(changed);
            done(turned);
            emit undoChanged();
        }, Qt::QueuedConnection);
    });
}

void FilesApp::amendCustom(quint64 serial, const std::function<bool(CustomCommand &)> &amend)
{
    const auto is = [serial](const CustomCommand &command) { return command.serial == serial; };
    const auto undo = std::find_if(m_undoCustom.begin(), m_undoCustom.end(), is);
    if (undo != m_undoCustom.end()) {
        if (!amend(*undo))
            m_undoCustom.erase(undo);
        return;
    }
    // Nothing else was undone meanwhile (canUndo): the command is the last of the redo history, unless a new one has ended it.
    if (m_redoCustom.isEmpty() || !is(m_redoCustom.constLast()))
        return;
    if (!amend(m_redoCustom.last())) {
        m_redoCustom.removeLast();
        m_redoKinds.removeLast();
    }
}

void FilesApp::keepTurned(quint64 serial, const QStringList &paths)
{
    amendCustom(serial, [&paths](CustomCommand &command) {
        command.turned = paths;
        return !paths.isEmpty();
    });
}

QList<QUrl> FilesApp::copiablePictures(const QList<QUrl> &urls) const
{
    QList<QUrl> out;
    if (urls.size() > kMaxQuickActionItems)
        return out;
    static const QMimeDatabase mimes;
    for (const QUrl &url : urls) {
        if (!url.isLocalFile())
            continue;
        const QFileInfo fi(url.toLocalFile());
        if (fi.isFile() && PictureCopy::reads(mimes.mimeTypeForFile(fi).name()))
            out.append(url);
    }
    return out;
}

QString FilesApp::pictureCopyName(const QUrl &url, const QString &format) const
{
    const QFileInfo original(url.toLocalFile());
    const QString folder = original.absolutePath() + QLatin1Char('/');
    return PictureCopy::copyName(original.fileName(), PictureCopy::formatNamed(format), [&folder](const QString &name) {
        const QFileInfo fi(folder + name);
        return fi.exists() || fi.isSymLink();
    });
}

void FilesApp::makePictures(const QStringList &pictures, const PictureCopy::Order &order, QObject *folder, const std::function<void(const QList<PictureJob::Made> &)> &done)
{
    const bool pdf = order.format == PictureCopy::Format::Pdf;
    const QString first = QFileInfo(pictures.constFirst()).fileName();
    auto *job = new PictureJob(pictures, order, pictures.size() == 1 ? first.left(FileLogic::baseNameLength(first, false)) : tr("Pictures"), this);
    connect(job, &KJob::result, this, [job, done, target = QPointer<QObject>(folder)] {
        const QList<PictureJob::Made> made = job->made();
        QSet<QString> folders;
        QList<QUrl> urls;
        for (const PictureJob::Made &one : made) {
            folders.insert(QFileInfo(one.path).absolutePath());
            urls.append(QUrl::fromLocalFile(one.path));
        }
        if (auto *f = asFolder(target))
            f->expectAll(urls);
        for (const QString &path : std::as_const(folders))
            org::kde::KDirNotify::emitFilesAdded(QUrl::fromLocalFile(path));
        done(made);
    });
    track(job, pdf ? tr("Creating a PDF…") : countText(tr("Creating a copy of 1 picture…"), tr("Creating copies of %n pictures…", "", int(pictures.size())), pictures.size()));
    job->start();
}

void FilesApp::recordPictures(const QList<QUrl> &urls, const PictureCopy::Order &order, const QString &text, QObject *folder,
                              const std::function<void(const QList<PictureJob::Made> &)> &then)
{
    QStringList pictures;
    const QList<QUrl> found = copiablePictures(urls);
    for (const QUrl &url : found)
        pictures.append(url.toLocalFile());
    if (pictures.isEmpty())
        return;
    makePictures(pictures, order, folder, [this, pictures, order, text, then](const QList<PictureJob::Made> &made) {
        // What a stop, or one picture that can't be read, left made can be undone too.
        if (made.isEmpty())
            return;
        recordCustom(CustomCommand{0, text, {}, {}, false, pictures, order, made});
        if (then)
            then(made);
    });
}

void FilesApp::copyPictures(const QList<QUrl> &urls, const QString &format, int longest, QObject *folder)
{
    recordPictures(urls, {PictureCopy::formatNamed(format), std::max(0, longest)}, tr("Convert or Resize"), folder);
}

void FilesApp::createPdf(const QList<QUrl> &urls, QObject *folder)
{
    recordPictures(urls, {PictureCopy::Format::Pdf, 0}, tr("Create PDF"), folder);
}

bool FilesApp::canAnnotate(const QList<QUrl> &urls) const
{
    return urls.size() == 1 && copiablePictures(urls).size() == 1 && KService::serviceByStorageId(kPictureEditor);
}

void FilesApp::annotateCopy(const QUrl &url, QObject *folder)
{
    if (canAnnotate({url}))
        recordPictures({url}, {PictureCopy::Format::Png, kPictureEditorSide}, tr("Annotate a Copy"), folder, [this](const QList<PictureJob::Made> &made) {
            openWith(kPictureEditor, {QUrl::fromLocalFile(made.constFirst().path)});
        });
}

void FilesApp::unmake(const QList<PictureJob::Made> &made, const std::function<void()> &done)
{
    ++m_turning;
    emit undoChanged();
    m_rotations.start([this, made, done] {
        QStringList changed;
        QStringList orphans;
        QSet<QString> folders;
        for (const PictureJob::Made &one : made) {
            const QFileInfo file(one.path);
            if (!file.exists())
                continue;
            if (!PictureJob::unchanged(one)) {
                changed.append(file.fileName());
            } else if (!one.original.isEmpty() && !QFileInfo::exists(one.original)) {
                orphans.append(file.fileName());
            } else if (::unlink(QFile::encodeName(one.path).constData()) != 0) {
                changed.append(file.fileName());
            } else {
                folders.insert(file.absolutePath());
            }
        }
        QMetaObject::invokeMethod(this, [this, changed, orphans, folders, done] {
            --m_turning;
            for (const QString &path : folders)
                org::kde::KDirNotify::emitFilesAdded(QUrl::fromLocalFile(path));
            // Nothing is lost by an undo (R-6.13.7): what was done to a copy since, or the only picture left.
            if (!changed.isEmpty())
                emit operationFailed(changed.size() == 1 ? tr("“%1” stays: it has changed since it was created.").arg(FileLogic::displayName(changed.constFirst()))
                                                         : tr("%n files stay: they have changed since they were created.", "", int(changed.size())));
            if (!orphans.isEmpty())
                emit operationFailed(orphans.size() == 1 ? tr("“%1” stays: its original is gone.").arg(FileLogic::displayName(orphans.constFirst()))
                                                         : tr("%n files stay: their originals are gone.", "", int(orphans.size())));
            done();
            emit undoChanged();
        }, Qt::QueuedConnection);
    });
}

int FilesApp::windowWidth() const
{
    return FileLogic::keptWindowSide(m_settings.value(QStringLiteral("window/width")));
}

int FilesApp::windowHeight() const
{
    return FileLogic::keptWindowSide(m_settings.value(QStringLiteral("window/height")));
}

void FilesApp::rememberWindowSize(int width, int height)
{
    if (!FileLogic::keepsWindowSize(width, height))
        return;
    if (width == windowWidth() && height == windowHeight())
        return;
    m_settings.setValue(QStringLiteral("window/width"), width);
    m_settings.setValue(QStringLiteral("window/height"), height);
    emit windowSizeChanged();
}

void FilesApp::saveWindows(const QVariantList &windows)
{
    if (!m_windowsStore.save(windows))
        qWarning("grassfield-files: the windows cannot be kept for the next start");
}

QUrl FilesApp::newWindowUrl() const
{
    const QUrl chosen = NavLogic::sidebarUrl(QUrl(m_settings.value(QStringLiteral("windows/newWindow")).toString(), QUrl::StrictMode));
    return chosen.isValid() && !chosen.isRelative() ? chosen : QUrl::fromLocalFile(homePath());
}

void FilesApp::setNewWindowUrl(const QUrl &url)
{
    const QUrl before = newWindowUrl();
    if (url.isEmpty() || sameUrl(url, QUrl::fromLocalFile(homePath())))
        m_settings.remove(QStringLiteral("windows/newWindow"));
    else
        m_settings.setValue(QStringLiteral("windows/newWindow"), url.adjusted(QUrl::RemovePassword).toString(QUrl::FullyEncoded));
    if (newWindowUrl() != before)
        emit prefsChanged();
}

bool FilesApp::restoresWindows() const
{
    return m_settings.value(QStringLiteral("windows/restore"), true).toBool();
}

void FilesApp::setRestoresWindows(bool on)
{
    if (on == restoresWindows())
        return;
    m_settings.setValue(QStringLiteral("windows/restore"), on);
    if (!on && m_remembersWindows)
        saveWindows({}); // nothing is kept that will not come back
    emit prefsChanged();
}

bool FilesApp::warnsExtension() const
{
    return m_settings.value(QStringLiteral("rename/warnExtension"), true).toBool();
}

void FilesApp::setWarnsExtension(bool on)
{
    if (on == warnsExtension())
        return;
    m_settings.setValue(QStringLiteral("rename/warnExtension"), on);
    emit prefsChanged();
}

bool FilesApp::showsGit() const
{
    return m_settings.value(QStringLiteral("git/shown"), true).toBool();
}

void FilesApp::setShowsGit(bool on)
{
    if (on == showsGit())
        return;
    m_settings.setValue(QStringLiteral("git/shown"), on);
    emit prefsChanged();
}

bool FilesApp::hasGit() const
{
    static const bool there = GitWatch::available();
    return there;
}

void FilesApp::followGit()
{
    m_readsGit = true;
    emit prefsChanged();
}

bool FilesApp::archivesAsFolders() const
{
    return m_settings.value(QStringLiteral("archives/asFolders"), false).toBool();
}

void FilesApp::setArchivesAsFolders(bool on)
{
    if (on == archivesAsFolders())
        return;
    m_settings.setValue(QStringLiteral("archives/asFolders"), on);
    emit prefsChanged();
}

bool FilesApp::searchesFolder() const
{
    return m_settings.value(QStringLiteral("search/inFolder"), false).toBool();
}

void FilesApp::setSearchesFolder(bool on)
{
    if (on == searchesFolder())
        return;
    m_settings.setValue(QStringLiteral("search/inFolder"), on);
    emit prefsChanged();
}

namespace
{
// A folder's settings as QML has them: the fields that are set.
QVariantMap viewMap(const FolderViews::Entry &e)
{
    QVariantMap out;
    if (!e.mode.isEmpty())
        out.insert(QStringLiteral("mode"), e.mode);
    if (e.sortKey >= 0)
        out.insert(QStringLiteral("sortKey"), e.sortKey);
    if (e.descending >= 0)
        out.insert(QStringLiteral("sortDescending"), e.descending == 1);
    if (e.groupBy >= 0)
        out.insert(QStringLiteral("groupBy"), e.groupBy);
    if (e.iconSize >= 0)
        out.insert(QStringLiteral("iconSize"), e.iconSize);
    if (e.columnWidth >= 0)
        out.insert(QStringLiteral("columnWidth"), e.columnWidth);
    if (e.columns)
        out.insert(QStringLiteral("columns"), FolderViews::columnsTo(*e.columns));
    return out;
}

FolderViews::Entry viewEntry(const QVariantMap &fields)
{
    FolderViews::Entry e;
    if (fields.contains(QStringLiteral("mode")))
        e.mode = fields.value(QStringLiteral("mode")).toString();
    if (fields.contains(QStringLiteral("sortKey")))
        e.sortKey = fields.value(QStringLiteral("sortKey")).toInt();
    if (fields.contains(QStringLiteral("sortDescending")))
        e.descending = fields.value(QStringLiteral("sortDescending")).toBool() ? 1 : 0;
    if (fields.contains(QStringLiteral("groupBy")))
        e.groupBy = fields.value(QStringLiteral("groupBy")).toInt();
    if (fields.contains(QStringLiteral("iconSize")))
        e.iconSize = fields.value(QStringLiteral("iconSize")).toInt();
    if (fields.contains(QStringLiteral("columnWidth")))
        e.columnWidth = fields.value(QStringLiteral("columnWidth")).toInt();
    if (fields.contains(QStringLiteral("columns")))
        e.columns = FolderViews::columnsFrom(fields.value(QStringLiteral("columns")).toList());
    return e;
}
} // namespace

QVariantMap FilesApp::folderView(const QUrl &url) const
{
    // Another Files process may have written the file since (one stat when nothing changed).
    m_folderViews.refresh();
    return viewMap(m_folderViews.entry(FolderViews::keyFor(url)));
}

void FilesApp::setFolderView(const QUrl &url, const QVariantMap &fields)
{
    // Kept now (folderView reads it at once), written a moment later: the JSON and its fsync never land on the frame of the
    // click, and a burst of clicks (View, then Sort By) is one write. The exit flush writes what is still pending.
    m_folderViews.keep(FolderViews::keyFor(url), viewEntry(fields));
    writeFolderViewsSoon();
    emit folderViewChanged();
}

void FilesApp::forgetFolderView(const QUrl &url)
{
    m_folderViews.forget(FolderViews::keyFor(url));
    writeFolderViewsSoon();
    emit folderViewChanged();
}

void FilesApp::writeFolderViewsSoon()
{
    if (!m_folderViewsRetry.isActive() || m_folderViewsRetryMs == 0)
        m_folderViewsRetry.start(kFolderViewsWriteDelayMs);
}

// The last three have no reader but the views: they are kept as one JSON object, as the folders' own are (FolderViews).
QVariantMap FilesApp::defaultView() const
{
    const QByteArray json = m_settings.value(QStringLiteral("view/defaults")).toString().toUtf8();
    FolderViews::Entry e = FolderViews::parse(QJsonDocument::fromJson(json).object());
    e.mode.clear();
    e.sortKey = e.descending = -1;
    return viewMap(e);
}

void FilesApp::setDefaultView(const QVariantMap &view)
{
    FolderViews::Entry e = FolderViews::merged(FolderViews::Entry(), viewEntry(view));
    if (!e.mode.isEmpty())
        m_settings.setValue(QStringLiteral("view/mode"), e.mode);
    if (e.sortKey >= 0)
        m_settings.setValue(QStringLiteral("view/sortKey"), e.sortKey);
    if (e.descending >= 0)
        m_settings.setValue(QStringLiteral("view/sortDescending"), e.descending == 1);
    e.mode.clear();
    e.sortKey = e.descending = -1;
    QJsonObject json = FolderViews::serialize(QString(), e);
    json.remove(QStringLiteral("url"));
    m_settings.setValue(QStringLiteral("view/defaults"), QString::fromUtf8(QJsonDocument(json).toJson(QJsonDocument::Compact)));
    emit prefsChanged();
}

void FilesApp::folderViewsWritten(FolderViews::WriteResult result, const QString &error)
{
    switch (result) {
    case FolderViews::WriteResult::Written:
        m_folderViewsRetryMs = 0;
        m_folderViewsRetry.stop();
        m_folderViewsRefusal.clear();
        return;
    case FolderViews::WriteResult::Busy:
        // Another Files process is writing (a few ms): try again shortly, then less and less often (a lock held by a
        // stopped process is taken over by QLockFile after 30 s).
        m_folderViewsRetryMs = qBound(kFolderViewsRetryFirstMs, m_folderViewsRetryMs * 2, kFolderViewsRetryMaxMs);
        m_folderViewsRetry.start(m_folderViewsRetryMs);
        return;
    case FolderViews::WriteResult::Refused:
        // The file can't be written (not a regular file, too large, unreadable, a newer version's, a lock path that is
        // not a lock file): the choice holds in this process and is written with the next one once the file is usable.
        // The view itself already changed; the failure is logged once per reason, not shown, and never retried by timer.
        m_folderViewsRetryMs = 0;
        m_folderViewsRetry.stop();
        if (!error.isEmpty() && error != m_folderViewsRefusal) {
            m_folderViewsRefusal = error;
            qWarning("grassfield-files: view settings not kept: %s", qUtf8Printable(error));
        }
        return;
    }
}

void FilesApp::reparent(QObject *object, QObject *parent)
{
    if (object && parent && object != parent)
        object->setParent(parent);
}

QObject *FilesApp::createFolderModel(QObject *parent)
{
    auto *model = new FolderModel(parent ? parent : this);
    connect(model, &FolderModel::tagsSeen, this, &FilesApp::noteTags);
    connect(model, &FolderModel::applicationsListed, this, [this](const QVariantMap &paths, const QVariantMap &names) { m_applicationPaths = paths; m_applicationNames = names; });
    connect(this, &FilesApp::tagsChanged, model, &FolderModel::tagsChanged);
    connect(m_places, &PlacesModel::trashChanged, model, &FolderModel::trashChanged);
    connect(m_places, &PlacesModel::mountsChanged, model, &FolderModel::mountsChanged);
    connect(m_places, &PlacesModel::phonesChanged, model, &FolderModel::phonesChanged);
    connect(model, &FolderModel::sentTo, m_places, &PlacesModel::phoneSentTo);
    const auto readsGit = [this, model] { model->setReadsGit(m_readsGit && showsGit()); };
    readsGit();
    connect(this, &FilesApp::prefsChanged, model, readsGit);
    model->setStyleStore(&m_folderStyles);
    model->setCutUrls(m_cutUrls);
    connect(this, &FilesApp::cutUrlsChanged, model, [this, model] { model->setCutUrls(m_cutUrls); });
    connect(this, &FilesApp::folderStylesChanged, model, &FolderModel::folderStylesChanged);
    connect(this, &FilesApp::allFolderStylesChanged, model, &FolderModel::allFolderStylesChanged);
    return model;
}

QVariantList FilesApp::pathSegments(const QUrl &url) const
{
    QVariantList out;
    if (ApplicationsLogic::isLocationUrl(url)) {
        out.append(QVariantMap{{QStringLiteral("label"), tr("Applications")}, {QStringLiteral("url"), ApplicationsLogic::locationUrl()}});
        return out;
    }
    if (Recents::isRecentsUrl(url)) {
        out.append(QVariantMap{{QStringLiteral("label"), tr("Recents")}, {QStringLiteral("url"), url}});
        return out;
    }
    // A search: one segment, its title (the path bar shows the selected result's path instead: BrowserWindow).
    if (SearchLogic::isSearchUrl(url)) {
        const auto query = SearchLogic::fromUrl(url);
        const QString scope = query && !query->inComputer() ? QFileInfo(query->folder.toLocalFile()).fileName() : tr("Home");
        out.append(QVariantMap{{QStringLiteral("label"), tr("Searching “%1”").arg(FileLogic::displayName(scope))}, {QStringLiteral("url"), url}});
        return out;
    }
    // In an archive: the folders the archive is in, then its own.
    if (const QString archive = ArchiveFolder::archiveOf(url); !archive.isEmpty()) {
        out = pathSegments(QUrl::fromLocalFile(QFileInfo(archive).path()));
        QString path = archive;
        out.append(QVariantMap{{QStringLiteral("label"), QFileInfo(archive).fileName()}, {QStringLiteral("url"), ArchiveFolder::urlOf(archive)}});
        for (const QString &name : url.path(QUrl::FullyDecoded).mid(archive.size()).split(QLatin1Char('/'), Qt::SkipEmptyParts)) {
            path += QLatin1Char('/') + name;
            QUrl folder = url;
            folder.setPath(path, QUrl::DecodedMode);
            out.append(QVariantMap{{QStringLiteral("label"), name}, {QStringLiteral("url"), folder}});
        }
        return out;
    }
    // A tag search: the segments of its folder, then the tag.
    const bool search = TagLogic::isSearchUrl(url);
    const QUrl folder = search ? TagLogic::searchFolder(url) : url;
    QList<FileLogic::Segment> segments = PhoneLogic::segments(folder);
    if (segments.isEmpty())
        segments = FileLogic::pathSegments(folder, QDir::homePath(), tr("Computer"), tr("Trash"), tr("Network"), tr("Shared Folders"));
    for (const FileLogic::Segment &s : segments)
        out.append(QVariantMap{{QStringLiteral("label"), s.label}, {QStringLiteral("url"), s.url}});
    if (search)
        out.append(QVariantMap{{QStringLiteral("label"), TagLogic::displayName(TagLogic::searchTag(url))}, {QStringLiteral("url"), url}});
    return out;
}

QString FilesApp::formatSize(qint64 bytes) const
{
    return FileLogic::formatSize(bytes);
}

bool FilesApp::isValidFileName(const QString &name) const
{
    return FileLogic::isValidFileName(name);
}

int FilesApp::baseNameLength(const QString &name, bool isDir) const
{
    return FileLogic::baseNameLength(name, isDir);
}

bool FilesApp::defaultDescending(int sortKey) const
{
    return FileLogic::defaultDescending(FileLogic::SortKey(qBound(0, sortKey, FileLogic::kSortKeyCount - 1)));
}

QString FilesApp::uriList(const QList<QUrl> &urls) const
{
    QStringList lines;
    for (const QUrl &u : urls) {
        if (!stagingItem(u)) // a drag never carries what an Expand is still writing (m-c)
            lines << QString::fromUtf8(u.toEncoded());
    }
    return lines.join(QStringLiteral("\r\n")) + QStringLiteral("\r\n");
}

bool FilesApp::sameUrl(const QUrl &a, const QUrl &b) const
{
    const auto clean = [](const QUrl &u) { return NavLogic::canonicalUrl(u).adjusted(QUrl::StripTrailingSlash | QUrl::NormalizePathSegments); };
    return a.isValid() && clean(a) == clean(b);
}

QUrl FilesApp::canonicalUrl(const QUrl &url) const
{
    return NavLogic::canonicalUrl(url);
}

bool FilesApp::isDirectChild(const QUrl &parent, const QUrl &child) const
{
    return child.isValid() && sameUrl(child.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash), parent);
}

QUrl FilesApp::resolveLocation(const QString &text, const QUrl &base) const
{
    const QUrl url = locationUrl(text, base);
    if (!url.isLocalFile())
        return url;
    const QFileInfo info(url.toLocalFile());
    return info.isDir() ? QUrl::fromLocalFile(info.absoluteFilePath()) : QUrl();
}

QUrl FilesApp::locationUrl(const QString &text, const QUrl &base) const
{
    const QString t = text.trimmed();
    if (t.isEmpty())
        return {};
    QString path;
    if (t == QLatin1String("~"))
        path = QDir::homePath();
    else if (t.startsWith(QLatin1String("~/")))
        path = QDir::homePath() + t.mid(1);
    else if (t.startsWith(QLatin1Char('/')))
        path = t;
    else if (t.contains(QLatin1String(":/")) || t.endsWith(QLatin1Char(':'))) {
        // trash:/// (as gio writes it) is trash:/ (NavLogic::canonicalUrl).
        const QUrl url = NavLogic::canonicalUrl(QUrl(t.endsWith(QLatin1Char(':')) ? t + QLatin1Char('/') : t));
        if (url.isLocalFile())
            path = url.toLocalFile();
        else
            return url.isValid() ? url : QUrl();
    } else if (base.isLocalFile())
        path = QDir(base.toLocalFile()).filePath(t);
    else {
        QUrl url = base.adjusted(QUrl::StripTrailingSlash);
        url.setPath(url.path() + QLatin1Char('/') + t);
        return url;
    }
    return QUrl::fromLocalFile(QDir::cleanPath(path));
}

namespace
{
QString storeProgram();

// The Open With menu's Terminal entry (FilesApp::applicationsFor): runs an executable script in the session's terminal.
const QString kTerminalEntry = QStringLiteral("grassfield:terminal");

// What the terminal runs for Open With > Terminal: the script (its path is $1, never part of the command text), then Omarchy's
// "Done" prompt so the window stays until a key is pressed (the person can read what the script printed).
const QString kTerminalHold = QStringLiteral(
    "\"$1\"; code=$?; if command -v omarchy-show-done >/dev/null 2>&1; then omarchy-show-done \"$code\"; else read -r -s -n 1; fi");

const char *verdictName(LaunchGuard::Verdict v)
{
    switch (v) {
    case LaunchGuard::Verdict::RefuseLauncher:
        return "app launcher";
    case LaunchGuard::Verdict::RefuseIncompatible:
        return "program for another computer";
    case LaunchGuard::Verdict::RefuseDisguised:
        return "program named as a document";
    case LaunchGuard::Verdict::RefuseNotAnApp:
        return "not an app";
    case LaunchGuard::Verdict::RefuseRemoteProgram:
        return "program on a server";
    case LaunchGuard::Verdict::RefuseElevated:
        return "program with other rights";
    case LaunchGuard::Verdict::RefuseStaging:
        return "being expanded";
    case LaunchGuard::Verdict::RunProgram:
        return "program";
    case LaunchGuard::Verdict::OpenScript:
        return "script";
    case LaunchGuard::Verdict::WindowsFile:
        return "windows";
    case LaunchGuard::Verdict::JavaProgram:
        return "java";
    case LaunchGuard::Verdict::ForeignApp:
        return "another system's app";
    default:
        return "document";
    }
}

// One journal line per decision (name, origin host, decision), never the file's contents.
void logDecision(const char *decision, LaunchGuard::Verdict v, const LaunchGuard::Facts &facts)
{
    const QString host = LaunchGuard::originHost(facts);
    qInfo("grassfield-files: open %s (%s): \"%s\"%s%s", decision, verdictName(v), qPrintable(LaunchGuard::logName(facts.fileName)),
          host.isEmpty() ? "" : " from ", qPrintable(LaunchGuard::logName(host)));
}

// The same file as the one the user decided on (a sheet stays up while the file can change).
bool sameFile(const LaunchGuard::Facts &a, const LaunchGuard::Facts &b)
{
    return a.path == b.path && a.inode == b.inode && a.mtimeNs == b.mtimeNs && a.ctimeNs == b.ctimeNs && a.size == b.size;
}

// The application that opens a Windows file: the default one for its type that names the type itself (Wine, Bottles), never
// one that inherits it from a parent type (any program handler, a text editor).
KService::Ptr windowsHandler(const LaunchGuard::Facts &facts)
{
    const KService::Ptr service = KApplicationTrader::preferredService(facts.mimeType);
    if (!service || service->desktopEntryName() == QLatin1String("org.grassfield.files") || !service->hasMimeType(facts.mimeType))
        return {};
    return service;
}

// java for a Java archive, javaws for a Web Start file; "" when not installed.
QString javaRunner(const LaunchGuard::Facts &facts)
{
    const bool webStart = facts.mimeType == QLatin1String("application/x-java-jnlp-file") || facts.fileName.endsWith(QLatin1String(".jnlp"), Qt::CaseInsensitive);
    return QStandardPaths::findExecutable(webStart ? QStringLiteral("javaws") : QStringLiteral("java"));
}
} // namespace

void FilesApp::withLocalCopies(const QList<QUrl> &urls, std::function<void(const QList<QUrl> &)> then, const QList<QUrl> &done)
{
    const auto next = std::find_if(urls.cbegin(), urls.cend(), ArchiveFolder::isInside);
    if (next == urls.cend()) {
        then(done + urls);
        return;
    }
    const QUrl url = *next;
    const qsizetype at = next - urls.cbegin();
    const QString shown = FileLogic::displayName(url.fileName());
    const auto refuse = [this, shown] { emit operationFailed(tr("“%1” can’t be opened from here. Copy it to a folder on this computer first.").arg(FileLogic::displayName(shown))); };
    // Its name says enough: nothing is fetched to be refused after. An archive in an archive would be expanded where the copies are.
    if (LaunchGuard::verdict(LaunchGuard::inspect(url)) == LaunchGuard::Verdict::RefuseRemoteProgram || ArchiveLogic::isArchive(url.fileName())) {
        refuse();
        return;
    }
    auto *copy = new LocalCopy(url, this);
    connect(copy, &KJob::result, this, [this, copy, urls, at, done, then = std::move(then), refuse] {
        if (copy->error())
            return; // said by track()
        const QUrl local = QUrl::fromLocalFile(copy->path());
        const LaunchGuard::Verdict verdict = LaunchGuard::verdict(LaunchGuard::inspect(local));
        if (verdict != LaunchGuard::Verdict::Open && verdict != LaunchGuard::Verdict::OpenScript && verdict != LaunchGuard::Verdict::OpenWebLinkInBrowser) {
            refuse();
            return;
        }
        withLocalCopies(urls.mid(at + 1), then, done + urls.first(at) + QList<QUrl>{local});
    });
    track(copy, tr("Opening “%1”…").arg(FileLogic::displayName(shown)));
    copy->start();
}

void FilesApp::open(const QList<QUrl> &urls)
{
    if (std::any_of(urls.cbegin(), urls.cend(), ArchiveFolder::isInside)) {
        withLocalCopies(urls, [this](const QList<QUrl> &copies) { open(copies); });
        return;
    }
    // The Gatekeeper model (ADR-0011 amendment 2026-11-08; GF-070, DT-10 as amended): LaunchGuard decides every item, by its
    // content and its execute bit, before KIO sees it and before the test switch below, so a scripted test sees the decision.
    QList<QUrl> allowed;
    QList<QUrl> webLinks; // addresses of web-link files, for the default web browser only
    QList<QUrl> scripts;
    QList<QPair<QUrl, LaunchGuard::Facts>> programs;
    QString refusedName;
    LaunchGuard::Verdict refusedKind = LaunchGuard::Verdict::Open;
    int refused = 0;
    for (const QUrl &url : urls) {
        const LaunchGuard::Facts facts = LaunchGuard::inspect(url);
        const LaunchGuard::Verdict v = LaunchGuard::verdict(facts);
        switch (v) {
        case LaunchGuard::Verdict::Open:
            allowed << url;
            continue;
        case LaunchGuard::Verdict::OpenWebLinkInBrowser:
            webLinks << LaunchGuard::webLink(facts);
            continue;
        case LaunchGuard::Verdict::OpenScript:
            logDecision("in the text editor", v, facts);
            scripts << url;
            continue;
        case LaunchGuard::Verdict::RunProgram:
            programs << qMakePair(url, facts);
            continue;
        case LaunchGuard::Verdict::WindowsFile:
        case LaunchGuard::Verdict::JavaProgram:
        case LaunchGuard::Verdict::ForeignApp:
            // Explained in a sheet; never run by opening (its button runs it, after the sheet, through its own handler).
            logDecision("explained", v, facts);
            explainForeign(url, facts, v);
            continue;
        default:
            break;
        }
        qInfo("grassfield-files: open refused (%s): \"%s\"", verdictName(v), qPrintable(LaunchGuard::logName(facts.fileName)));
        if (refused++ == 0) {
            refusedName = facts.fileName.isEmpty() ? url.fileName() : facts.fileName;
            refusedKind = v;
        }
    }
    const QString shown = FileLogic::displayName(refusedName);
    if (refused > 1)
        emit operationFailed(tr("%1 items were not opened.").arg(refused));
    else if (refused == 1 && refusedKind == LaunchGuard::Verdict::RefuseLauncher)
        emit operationFailed(tr("“%1” was not opened: it is an app launcher, and Files never starts apps from a folder. Open apps from the Dock, Apps or Search.").arg(FileLogic::displayName(shown)));
    else if (refused == 1 && refusedKind == LaunchGuard::Verdict::RefuseIncompatible)
        emit operationFailed(tr("“%1” can’t be opened because it isn’t made for this computer.").arg(FileLogic::displayName(shown)));
    else if (refused == 1 && refusedKind == LaunchGuard::Verdict::RefuseDisguised)
        emit operationFailed(tr("“%1” wasn’t opened: it is an app, but its name makes it look like a document. If you trust it, rename it first.").arg(FileLogic::displayName(shown)));
    else if (refused == 1 && refusedKind == LaunchGuard::Verdict::RefuseNotAnApp)
        emit operationFailed(tr("“%1” can’t be opened: it isn’t a valid app.").arg(FileLogic::displayName(shown)));
    else if (refused == 1 && refusedKind == LaunchGuard::Verdict::RefuseRemoteProgram)
        emit operationFailed(tr("“%1” can’t be opened from here. Copy it to a folder on this computer first.").arg(FileLogic::displayName(shown)));
    else if (refused == 1 && refusedKind == LaunchGuard::Verdict::RefuseStaging)
        emit operationFailed(tr("“%1” can’t be opened while Files is still expanding or compressing it.").arg(FileLogic::displayName(shown)));
    else if (refused == 1)
        emit operationFailed(tr("“%1” wasn’t opened: Files doesn’t open programs that run with other rights.").arg(FileLogic::displayName(shown)));
    // An archive opens by expanding next to itself (the Finder's Archive Utility, ADR-0029); Open With still offers the
    // applications that read it.
    for (auto it = allowed.begin(); it != allowed.end();) {
        if (isArchive(*it) && QFileInfo(it->toLocalFile()).isFile()) {
            expand(*it, nullptr);
            it = allowed.erase(it);
        } else {
            ++it;
        }
    }
    if (allowed.isEmpty() && webLinks.isEmpty() && scripts.isEmpty() && programs.isEmpty())
        return;
    if (launchingBlocked()) {
        emit operationFailed(tr("Opening files is disabled in this session (GRASSFIELD_FILES_NO_LAUNCH)."));
        return;
    }
    // A web link file opens its address in the user's default web browser and nowhere else: never through KIO, which
    // would fetch the address and run whatever handles the type the server announces,
    // and never with the application the file names (X-KDE-LastOpenedWith).
    for (const QUrl &address : std::as_const(webLinks)) {
        const KService::Ptr browser = KApplicationTrader::preferredService(QStringLiteral("x-scheme-handler/") + address.scheme().toLower());
        if (!browser) {
            emit operationFailed(tr("The web link was not opened: no default web browser is set."));
            continue;
        }
        qInfo("grassfield-files: web link opened in the default web browser");
        auto *job = new KIO::ApplicationLauncherJob(browser, this);
        job->setUrls({address});
        attachDelegate(job);
        connect(job, &KJob::result, this, [this, job] {
            if (job->error() && job->error() != KIO::ERR_USER_CANCELED)
                emit operationFailed(job->errorString());
        });
        job->start();
    }
    for (const QUrl &url : std::as_const(scripts))
        openInTextEditor(url);
    for (const auto &program : std::as_const(programs))
        requestRun(program.first, program.second);
    for (const QUrl &url : std::as_const(allowed)) {
        auto *job = new KIO::OpenUrlJob(url, this);
        attachDelegate(job);
        // KIO never runs what Files hands it: programs and scripts were decided above.
        job->setRunExecutables(false);
        connect(job, &KJob::result, this, [this, job] {
            if (job->error() && job->error() != KIO::ERR_USER_CANCELED)
                emit operationFailed(job->errorString());
        });
        job->start();
    }
}

bool FilesApp::refuseAsRoot(const QString &name)
{
    // ADR-0011 amendment: Files never starts a program with rights other than the user's own, on any path.
    if (!ProgramLaunch::filesRunsAsRoot())
        return false;
    qInfo("grassfield-files: open refused (Files runs as root): \"%s\"", qPrintable(LaunchGuard::logName(name)));
    emit operationFailed(tr("“%1” wasn’t opened: Files doesn’t open programs while it runs as the administrator (root).").arg(FileLogic::displayName(name)));
    return true;
}

QString FilesApp::approvalProblem(ProgramLaunch::Approval approval) const
{
    switch (approval) {
    case ProgramLaunch::Approval::Changed:
        return tr("It changed while you were deciding. Open it again to decide on it as it is now.");
    case ProgramLaunch::Approval::NotOwner:
        return tr("It belongs to another user.");
    default:
        return tr("Its permissions couldn’t be changed.");
    }
}

void FilesApp::requestRun(const QUrl &url, const LaunchGuard::Facts &facts)
{
    LaunchGuard::RunPlan plan = LaunchGuard::plan(facts);
    if (m_runPlanAdjuster)
        m_runPlanAdjuster(plan);
    const QString name = FileLogic::displayName(facts.fileName);
    if (refuseAsRoot(name))
        return;
    if (!plan.ask) {
        logDecision("run", LaunchGuard::Verdict::RunProgram, facts);
        startProgram(facts.path, name, facts.appImage, facts.elfInterpreter);
        return;
    }
    logDecision("asked", LaunchGuard::Verdict::RunProgram, facts);
    // Gatekeeper's sheet (KioSheetsLogic.openProgram): where it came from, what Open will do; Return and Esc cancel.
    const QVariantMap request{{QStringLiteral("kind"), QStringLiteral("openProgram")},
                              {QStringLiteral("what"), QStringLiteral("app")},
                              {QStringLiteral("name"), name},
                              {QStringLiteral("downloaded"), plan.downloaded},
                              {QStringLiteral("host"), LaunchGuard::originHost(facts)},
                              {QStringLiteral("allowRun"), plan.allowRun},
                              {QStringLiteral("copy"), plan.copy},
                              {QStringLiteral("nameUntrusted"), plan.nameUntrusted}};
    m_prompts->ask(request, nullptr, [this, url, facts, plan, name](const QVariantMap &reply) {
        if (reply.value(QStringLiteral("button")).toString() != QLatin1String("open")) {
            logDecision("canceled", LaunchGuard::Verdict::RunProgram, facts);
            return;
        }
        // Decided on what the sheet showed: the file must still be that file (and still a program for this computer).
        const LaunchGuard::Facts now = LaunchGuard::inspect(url);
        if (LaunchGuard::verdict(now) != LaunchGuard::Verdict::RunProgram || !sameFile(now, facts)) {
            logDecision("changed", LaunchGuard::Verdict::RunProgram, facts);
            m_prompts->tell(tr("“%1” wasn’t opened.").arg(FileLogic::displayName(name)), approvalProblem(ProgramLaunch::Approval::Changed));
            return;
        }
        logDecision("approved", LaunchGuard::Verdict::RunProgram, facts);
        if (launchingBlocked()) {
            emit operationFailed(tr("Opening files is disabled in this session (GRASSFIELD_FILES_NO_LAUNCH)."));
            return;
        }
        if (plan.copy) {
            copyToApplicationsAndRun(now);
            return;
        }
        qint64 ctimeAfter = 0;
        const ProgramLaunch::Approval approval = ProgramLaunch::approve(now.path, now.inode, now.mtimeNs, now.size, plan.allowRun, &ctimeAfter);
        if (approval == ProgramLaunch::Approval::ExecIgnored) {
            // A FAT or exFAT disk keeps its own modes: the program runs from a copy in the Applications folder. approve()'s
            // chmod moved the file's status time (POSIX; FAT too): the copy is checked against the file as it is after that
            // write, which must be the program the user decided on, with the status time approve() saw (second
            // counter-review of fd5823de, R1).
            const LaunchGuard::Facts after = LaunchGuard::inspect(url);
            if (LaunchGuard::verdict(after) != LaunchGuard::Verdict::RunProgram || after.path != now.path || after.inode != now.inode
                || after.mtimeNs != now.mtimeNs || after.size != now.size || after.ctimeNs != ctimeAfter) {
                logDecision("changed", LaunchGuard::Verdict::RunProgram, facts);
                m_prompts->tell(tr("“%1” wasn’t opened.").arg(FileLogic::displayName(name)), approvalProblem(ProgramLaunch::Approval::Changed));
                return;
            }
            logDecision("copied (no execute bit here)", LaunchGuard::Verdict::RunProgram, facts);
            copyToApplicationsAndRun(after);
            return;
        }
        if (approval != ProgramLaunch::Approval::Approved) {
            m_prompts->tell(tr("“%1” couldn’t be allowed to run.").arg(FileLogic::displayName(name)), approvalProblem(approval));
            return;
        }
        startProgram(now.path, name, now.appImage, now.elfInterpreter);
    });
}

void FilesApp::copyToApplicationsAndRun(const LaunchGuard::Facts &facts)
{
    const QString name = FileLogic::displayName(facts.fileName);
    const QString folder = ProgramLaunch::applicationsFolder();
    const QString free = folder.isEmpty() ? QString() : ProgramLaunch::freeName(folder, facts.fileName);
    if (free.isEmpty()) {
        m_prompts->tell(tr("“%1” couldn’t be copied to your Applications folder.").arg(FileLogic::displayName(name)), QString());
        return;
    }
    const QString destination = QDir(folder).filePath(free);
    // KIO's copy keeps the download marks (a copy of a downloaded app is still one) and runs off the GUI thread.
    KIO::FileCopyJob *job = KIO::file_copy(QUrl::fromLocalFile(facts.path), QUrl::fromLocalFile(destination), -1, KIO::HideProgressInfo);
    attachDelegate(job);
    connect(job, &KJob::result, this, [this, job, destination, name, facts] {
        if (job->error()) {
            m_prompts->tell(tr("“%1” couldn’t be copied to your Applications folder.").arg(FileLogic::displayName(name)), QString());
            return;
        }
        // The copy is of the file the user approved: the source is still that file (inode, time, size) and the copy has its
        // size; otherwise the copy goes and nothing runs.
        const LaunchGuard::Facts source = LaunchGuard::inspect(QUrl::fromLocalFile(facts.path));
        const LaunchGuard::Facts copy = LaunchGuard::inspect(QUrl::fromLocalFile(destination));
        if (!sameFile(source, facts) || copy.size != facts.size || copy.path.isEmpty()) {
            QFile::remove(destination);
            logDecision("changed", LaunchGuard::Verdict::RunProgram, facts);
            m_prompts->tell(tr("“%1” wasn’t opened.").arg(FileLogic::displayName(name)), approvalProblem(ProgramLaunch::Approval::Changed));
            return;
        }
        qInfo("grassfield-files: open copied to the Applications folder: \"%s\"", qPrintable(LaunchGuard::logName(QFileInfo(destination).fileName())));
        if (LaunchGuard::verdict(copy) != LaunchGuard::Verdict::RunProgram || copy.noexecMount) {
            m_prompts->tell(tr("“%1” can’t be opened from this location.").arg(FileLogic::displayName(name)), tr("This disk doesn’t allow apps to run from it."));
            return;
        }
        const ProgramLaunch::Approval approval = ProgramLaunch::approve(copy.path, copy.inode, copy.mtimeNs, copy.size, !copy.executable);
        if (approval == ProgramLaunch::Approval::ExecIgnored) {
            m_prompts->tell(tr("“%1” can’t be opened from this location.").arg(FileLogic::displayName(name)), tr("This disk doesn’t allow apps to run from it."));
            return;
        }
        if (approval != ProgramLaunch::Approval::Approved) {
            m_prompts->tell(tr("“%1” couldn’t be allowed to run.").arg(FileLogic::displayName(name)), approvalProblem(approval));
            return;
        }
        startProgram(copy.path, name, copy.appImage, copy.elfInterpreter);
    });
}

void FilesApp::startProgram(const QString &path, const QString &name, bool appImage, const QString &interpreter, const QString &program,
                            const QStringList &args)
{
    if (refuseAsRoot(name))
        return;
    if (launchingBlocked()) {
        emit operationFailed(tr("Opening files is disabled in this session (GRASSFIELD_FILES_NO_LAUNCH)."));
        return;
    }
    auto *run = new ProgramLaunch::Run(this);
    connect(run, &ProgramLaunch::Run::finished, this, [this, name](const ProgramLaunch::Outcome &o) {
        using ProgramLaunch::Failure;
        if (o.failure == Failure::None)
            return;
        static const char *const kFailures[] = {"none", "exec format", "missing library", "fuse", "cannot run here", "start failed", "quit at once"};
        qInfo("grassfield-files: open failed (%s): \"%s\"", kFailures[qBound(0, int(o.failure), 6)], qPrintable(LaunchGuard::logName(name)));
        switch (o.failure) {
        case Failure::ExecFormat:
            m_prompts->tell(tr("“%1” can’t be opened because it isn’t made for this computer.").arg(FileLogic::displayName(name)),
                            tr("It is a program for another kind of computer. Look for the version made for this one where you got it."));
            break;
        case Failure::MissingLibrary:
            m_prompts->tell(tr("“%1” can’t be opened.").arg(FileLogic::displayName(name)), tr("A component it needs is missing on this computer (%1).").arg(o.library));
            break;
        case Failure::Fuse:
            if (o.componentMissing)
                m_prompts->tell(tr("This AppImage needs a system component (fuse2)."),
                                tr("It isn’t installed on this computer, so “%1” can’t be opened.").arg(FileLogic::displayName(name)));
            else
                m_prompts->tell(tr("“%1” can’t be opened.").arg(FileLogic::displayName(name)), tr("This AppImage couldn’t use FUSE on this computer."));
            break;
        case Failure::CannotRunHere:
            m_prompts->tell(tr("“%1” can’t be opened from this location.").arg(FileLogic::displayName(name)), tr("This disk doesn’t allow apps to run from it."));
            break;
        case Failure::QuitAtOnce:
            m_prompts->tell(tr("“%1” quit right after it opened.").arg(FileLogic::displayName(name)), tr("It ended with the error code %1.").arg(o.exitCode));
            break;
        default:
            m_prompts->tell(tr("“%1” could not be started.").arg(FileLogic::displayName(name)), QString());
            break;
        }
    });
    // Its working folder is the home folder, the one apps started from the Dock have: never the
    // folder it was opened from, so a program finds nothing planted next to it by the folder it happens to be in.
    run->start(program.isEmpty() ? path : program, args, QDir::homePath(), appImage, interpreter);
}

void FilesApp::explainForeign(const QUrl &url, const LaunchGuard::Facts &facts, LaunchGuard::Verdict verdict)
{
    const QString name = FileLogic::displayName(facts.fileName.isEmpty() ? url.fileName() : facts.fileName);
    const LaunchGuard::RunPlan plan = LaunchGuard::plan(facts);
    QVariantMap request{{QStringLiteral("name"), name},
                        {QStringLiteral("downloaded"), plan.downloaded},
                        {QStringLiteral("host"), LaunchGuard::originHost(facts)},
                        {QStringLiteral("nameUntrusted"), plan.nameUntrusted}};
    if (verdict == LaunchGuard::Verdict::ForeignApp) {
        // Another system's app: nothing here runs it. The Store may have an app for this computer that does the same thing.
        const bool store = !storeProgram().isEmpty();
        request.insert(QStringLiteral("kind"), QStringLiteral("foreignApp"));
        request.insert(QStringLiteral("store"), store);
        const QString term = LaunchGuard::storeSearchTerm(facts.fileName.isEmpty() ? url.fileName() : facts.fileName);
        m_prompts->ask(request, nullptr, [this, store, term](const QVariantMap &reply) {
            if (!store || reply.value(QStringLiteral("button")).toString() != QLatin1String("store"))
                return;
            const QString program = storeProgram();
            if (program.isEmpty() || launchingBlocked())
                return;
            if (!grassfield::apps::startApplication(program, {QStringLiteral("--page=search:") + term}))
                emit operationFailed(tr("The Store could not be started."));
        });
        return;
    }
    // A Windows or Java program: explained; its own handler (Wine or Bottles, java) runs it only after Open in this sheet, and
    // only from this computer (a remote one never gets here: RefuseRemoteProgram).
    const bool windows = verdict == LaunchGuard::Verdict::WindowsFile;
    const KService::Ptr handler = windows && facts.local ? windowsHandler(facts) : KService::Ptr();
    const QString java = !windows && facts.local ? javaRunner(facts) : QString();
    request.insert(QStringLiteral("kind"), QStringLiteral("foreignProgram"));
    request.insert(QStringLiteral("platform"), windows ? QStringLiteral("windows") : QStringLiteral("java"));
    request.insert(QStringLiteral("handler"), handler ? handler->name() : (java.isEmpty() ? QString() : QStringLiteral("Java"))); // i18n-ignore: product name
    if (!handler && java.isEmpty()) {
        m_prompts->ask(request, nullptr, [](const QVariantMap &) {});
        return;
    }
    const QString storageId = handler ? handler->storageId() : QString();
    m_prompts->ask(request, nullptr, [this, url, facts, verdict, storageId, java, name](const QVariantMap &reply) {
        if (reply.value(QStringLiteral("button")).toString() != QLatin1String("open")) {
            logDecision("canceled", verdict, facts);
            return;
        }
        const LaunchGuard::Facts now = LaunchGuard::inspect(url);
        if (LaunchGuard::verdict(now) != verdict || !sameFile(now, facts)) {
            m_prompts->tell(tr("“%1” wasn’t opened.").arg(FileLogic::displayName(name)), approvalProblem(ProgramLaunch::Approval::Changed));
            return;
        }
        if (refuseAsRoot(name))
            return;
        logDecision("approved", verdict, facts);
        if (!storageId.isEmpty()) {
            // Consent given in this sheet: Open With's own check does not ask a second time.
            ProgramLaunch::approve(now.path, now.inode, now.mtimeNs, now.size, false);
            openWithChecked(storageId, {url}, {url});
            return;
        }
        const bool webStart = QFileInfo(java).fileName() == QLatin1String("javaws");
        startProgram(now.path, name, false, QString(), java, webStart ? QStringList{now.path} : QStringList{QStringLiteral("-jar"), now.path});
    });
}

void FilesApp::openInTextEditor(const QUrl &url)
{
    // A script opens in the default text editor (text/plain's application), whatever the script's own
    // type would choose (a type's application may be the one that runs it). None set: the Choose Application panel.
    const KService::Ptr editor = KApplicationTrader::preferredService(QStringLiteral("text/plain"));
    if (editor && editor->desktopEntryName() != QLatin1String("org.grassfield.files")) {
        // Files' own choice for a script it opened (the editor shows it, never runs it): no sheet.
        openWithChecked(editor->storageId(), {url}, {url});
        return;
    }
    chooseApplication({url});
}

void FilesApp::runInTerminal(const QUrl &url)
{
    const LaunchGuard::Facts facts = LaunchGuard::inspect(url);
    const QString name = FileLogic::displayName(facts.fileName.isEmpty() ? url.fileName() : facts.fileName);
    if (LaunchGuard::verdict(facts) != LaunchGuard::Verdict::OpenScript) {
        emit operationFailed(tr("“%1” can’t run in Terminal: only a script on this computer that is allowed to run can.").arg(FileLogic::displayName(name)));
        return;
    }
    if (refuseAsRoot(name))
        return;
    if (launchingBlocked()) {
        emit operationFailed(tr("Opening files is disabled in this session (GRASSFIELD_FILES_NO_LAUNCH)."));
        return;
    }
    const LaunchGuard::RunPlan plan = LaunchGuard::plan(facts);
    // Downloaded and not approved as it is now, or a name that can be drawn in another order: the sheet first (seventh check
    // of fd5823de, m1': Open With > Terminal is the other way a script runs).
    if ((!plan.downloaded || facts.approved) && !plan.nameUntrusted) {
        logDecision("run in Terminal", LaunchGuard::Verdict::OpenScript, facts);
        startScriptInTerminal(facts.path);
        return;
    }
    logDecision("asked", LaunchGuard::Verdict::OpenScript, facts);
    const QVariantMap request{{QStringLiteral("kind"), QStringLiteral("openProgram")},
                              {QStringLiteral("what"), QStringLiteral("script")},
                              {QStringLiteral("name"), name},
                              {QStringLiteral("downloaded"), plan.downloaded},
                              {QStringLiteral("host"), LaunchGuard::originHost(facts)},
                              {QStringLiteral("allowRun"), false},
                              {QStringLiteral("copy"), false},
                              {QStringLiteral("nameUntrusted"), plan.nameUntrusted}};
    m_prompts->ask(request, nullptr, [this, url, facts, name](const QVariantMap &reply) {
        if (reply.value(QStringLiteral("button")).toString() != QLatin1String("open")) {
            logDecision("canceled", LaunchGuard::Verdict::OpenScript, facts);
            return;
        }
        const LaunchGuard::Facts now = LaunchGuard::inspect(url);
        if (LaunchGuard::verdict(now) != LaunchGuard::Verdict::OpenScript || !sameFile(now, facts)) {
            m_prompts->tell(tr("“%1” wasn’t opened.").arg(FileLogic::displayName(name)), approvalProblem(ProgramLaunch::Approval::Changed));
            return;
        }
        logDecision("approved", LaunchGuard::Verdict::OpenScript, facts);
        ProgramLaunch::approve(now.path, now.inode, now.mtimeNs, now.size, false);
        if (launchingBlocked())
            return;
        startScriptInTerminal(now.path);
    });
}

void FilesApp::startScriptInTerminal(const QString &path)
{
    if (refuseAsRoot(FileLogic::displayName(QFileInfo(path).fileName())))
        return;
    // Decision F-7: the session's terminal (xdg-terminal-exec), in the uwsm-app scope of a real session; the script's path is
    // an argument of bash, never part of the command text; its folder is the working folder (a script is run where it is,
    // as Terminal runs a .command file).
    const QStringList argv = grassfield::apps::scopedCommand(
        QStringLiteral("xdg-terminal-exec"), {QStringLiteral("--"), QStringLiteral("/bin/bash"), QStringLiteral("-c"), kTerminalHold, QStringLiteral("grassfield-files"), path},
        grassfield::apps::scopedLaunch());
    QProcess process;
    process.setProgram(argv.first());
    process.setArguments(argv.mid(1));
    process.setWorkingDirectory(QFileInfo(path).absolutePath());
    if (!process.startDetached())
        emit operationFailed(tr("The terminal couldn’t be started (xdg-terminal-exec)."));
}

QVariantList FilesApp::applicationsFor(const QList<QUrl> &urls, bool withTerminal) const
{
    QVariantList out;
    if (urls.isEmpty())
        return out;
    const QUrl &first = urls.first();
    if (first.scheme() == QLatin1String("grassfield-app") || ApplicationsLogic::isLocationUrl(first))
        return out; // an application of the Applications location is no file: nothing opens it "with"
    // What the menu needs of the item, read once per item while menus are built for it (menuFacts): its content type and the
    // launch facts of its Terminal entry. Nothing is read of an item whose folder is known not to be on a local disk (FsKind, audit F2):
    // its type comes from its name and it has no Terminal entry.
    const MenuFacts &facts = menuFacts(first);
    const KService::List services = KApplicationTrader::queryByMimeType(facts.mimeType);
    // The default first (the one just chosen, before KService's cache has read it, else KService's first), marked.
    const QString preferred = defaultApplication(facts.mimeType);
    for (const KService::Ptr &s : services) {
        if (s->desktopEntryName() == QLatin1String("org.grassfield.files"))
            continue;
        const bool isDefault = s->storageId() == preferred;
        const QVariantMap entry{{QStringLiteral("id"), s->storageId()}, {QStringLiteral("name"), s->name()}, {QStringLiteral("isDefault"), isDefault}};
        if (isDefault)
            out.prepend(entry);
        else
            out.append(entry);
    }
    // Open With > Terminal: one executable script on this computer runs there.
    if (withTerminal && urls.size() == 1 && facts.openScript)
        out.append(QVariantMap{{QStringLiteral("id"), kTerminalEntry}, {QStringLiteral("name"), tr("Terminal")}, {QStringLiteral("isDefault"), false},
                               {QStringLiteral("terminal"), true}});
    return out;
}

const FilesApp::MenuFacts &FilesApp::menuFacts(const QUrl &url) const
{
    // Kept for a moment: one menu asks several times, a menu opened again on the same item asks again. Never used to open
    // anything (open() and openWith() inspect the item as it is then).
    // The item as it is now (one lstat): a change of its mode, size or contents (its status time) asks again.
    QByteArray signature;
    if (url.isLocalFile()) {
        struct stat st{};
        if (::lstat(QFile::encodeName(url.toLocalFile()).constData(), &st) == 0)
            signature = QByteArray::number(qulonglong(st.st_ino)) + ':' + QByteArray::number(qlonglong(st.st_ctim.tv_sec)) + '.'
                + QByteArray::number(qlonglong(st.st_ctim.tv_nsec)) + ':' + QByteArray::number(uint(st.st_mode));
    }
    auto it = m_menuFacts.find(url);
    if (it != m_menuFacts.end() && !it->fresh.hasExpired() && it->signature == signature)
        return *it;
    if (m_menuFacts.size() > 256)
        m_menuFacts.clear();
    MenuFacts facts;
    facts.fresh = QDeadlineTimer(kMenuFactsMs);
    facts.signature = signature;
    QMimeDatabase db;
    if (url.isLocalFile()) {
        const QString path = url.toLocalFile();
        // A folder known not to be a local disk is not read; one not probed yet is (a menu is opened on an item of a listed
        // folder, whose probe has answered: an unknown kind is a folder Files has not shown, asked about directly).
        const bool onDisk = FsKindCache::instance()->kindOf(QFileInfo(path).absolutePath()) != FsKind::Kind::Other;
        facts.mimeType = db.mimeTypeForFile(path, onDisk ? QMimeDatabase::MatchDefault : QMimeDatabase::MatchExtension).name();
        facts.openScript = onDisk && LaunchGuard::verdict(LaunchGuard::inspect(url)) == LaunchGuard::Verdict::OpenScript;
    } else {
        facts.mimeType = db.mimeTypeForUrl(url).name();
    }
    return *m_menuFacts.insert(url, facts);
}

void FilesApp::openWith(const QString &storageId, const QList<QUrl> &urls)
{
    openWithChecked(storageId, urls, {});
}

void FilesApp::openWithChecked(const QString &storageId, const QList<QUrl> &urls, const QList<QUrl> &consented)
{
    if (storageId == kTerminalEntry) {
        if (urls.size() == 1)
            runInTerminal(urls.first());
        return;
    }
    for (const QUrl &u : urls) {
        if (u.scheme() == QLatin1String("grassfield-app") || ApplicationsLogic::isLocationUrl(u)) {
            emit operationFailed(tr("An application is not a file: it cannot be opened with another application."));
            return;
        }
    }
    const KService::Ptr service = KService::serviceByStorageId(storageId);
    if (!service) {
        emit operationFailed(tr("The application is no longer installed."));
        return;
    }
    if (std::any_of(urls.cbegin(), urls.cend(), ArchiveFolder::isInside)) {
        withLocalCopies(urls, [this, storageId, consented](const QList<QUrl> &copies) { openWithChecked(storageId, copies, consented); });
        return;
    }
    if (launchingBlocked()) {
        emit operationFailed(tr("Opening files is disabled in this session (GRASSFIELD_FILES_NO_LAUNCH)."));
        return;
    }
    // An application that opens a program, an AppImage, a script, or a Windows or Java program may run it (Gear Lever or
    // AppImageLauncher for AppImages, a terminal registered for scripts, Wine or Bottles, java): the open rule applies
    // (ADR-0011 amendment; reviews of 48475cf6 and fd5823de): never as root, never from a server or from a staging name, and
    // a downloaded one only after Open in its sheet, unless it was approved as it is now. One sheet per such item, in turn.
    for (const QUrl &u : urls) {
        if (consented.contains(u))
            continue;
        const LaunchGuard::Facts facts = LaunchGuard::inspect(u);
        const LaunchGuard::Verdict v = LaunchGuard::verdict(facts);
        const QString name = FileLogic::displayName(facts.fileName.isEmpty() ? u.fileName() : facts.fileName);
        if (v == LaunchGuard::Verdict::RefuseRemoteProgram || v == LaunchGuard::Verdict::RefuseStaging) {
            qInfo("grassfield-files: open with refused (%s): \"%s\"", verdictName(v), qPrintable(LaunchGuard::logName(facts.fileName)));
            emit operationFailed(v == LaunchGuard::Verdict::RefuseStaging
                                     ? tr("“%1” can’t be opened while Files is still expanding or compressing it.").arg(FileLogic::displayName(name))
                                     : tr("“%1” can’t be opened from here. Copy it to a folder on this computer first.").arg(FileLogic::displayName(name)));
            return;
        }
        const bool foreign = v == LaunchGuard::Verdict::WindowsFile || v == LaunchGuard::Verdict::JavaProgram;
        if (!foreign && v != LaunchGuard::Verdict::RunProgram && v != LaunchGuard::Verdict::OpenScript)
            continue;
        if (refuseAsRoot(name))
            return;
        // Downloaded and not approved as it is now, or a name that can be drawn in another order (sixth check of fd5823de, m1:
        // the bidi sheet applies here too, approved or not).
        const LaunchGuard::RunPlan plan = LaunchGuard::plan(facts);
        if ((!plan.downloaded || facts.approved) && !plan.nameUntrusted)
            continue;
        logDecision("asked", v, facts);
        QVariantMap request{{QStringLiteral("name"), name},
                            {QStringLiteral("handler"), service->name()},
                            {QStringLiteral("downloaded"), plan.downloaded},
                            {QStringLiteral("host"), LaunchGuard::originHost(facts)},
                            {QStringLiteral("nameUntrusted"), plan.nameUntrusted}};
        if (foreign) {
            request.insert(QStringLiteral("kind"), QStringLiteral("foreignProgram"));
            request.insert(QStringLiteral("platform"), v == LaunchGuard::Verdict::WindowsFile ? QStringLiteral("windows") : QStringLiteral("java"));
        } else {
            // Gatekeeper's sheet with the application's name (KioSheetsLogic.openProgram): Files sets no execute bit here.
            request.insert(QStringLiteral("kind"), QStringLiteral("openProgram"));
            request.insert(QStringLiteral("what"), v == LaunchGuard::Verdict::OpenScript ? QStringLiteral("script") : QStringLiteral("app"));
            request.insert(QStringLiteral("allowRun"), false);
            request.insert(QStringLiteral("copy"), false);
        }
        m_prompts->ask(request, nullptr, [this, storageId, urls, consented, u, facts, v, name, foreign](const QVariantMap &reply) {
            if (reply.value(QStringLiteral("button")).toString() != QLatin1String("open")) {
                logDecision("canceled", v, facts);
                return;
            }
            const LaunchGuard::Facts now = LaunchGuard::inspect(u);
            if (LaunchGuard::verdict(now) != v || !sameFile(now, facts)) {
                m_prompts->tell(tr("“%1” wasn’t opened.").arg(FileLogic::displayName(name)), approvalProblem(ProgramLaunch::Approval::Changed));
                return;
            }
            logDecision("approved", v, facts);
            // A Windows or Java program runs only through such an application: Open is kept for it. For a program or a
            // script, Open covers this open only, never a later run of the file itself (no approval written).
            if (foreign)
                ProgramLaunch::approve(now.path, now.inode, now.mtimeNs, now.size, false);
            openWithChecked(storageId, urls, consented + QList<QUrl>{u});
        });
        return;
    }
    // A terminal application (Terminal=true: nvim, htop…) runs in the session's terminal (decision F-7, FP-80):
    // KIO would look for KDE's terminal setting (konsole, absent on Omarchy). Its command line is KIO's own (the field
    // codes filled with the items), behind xdg-terminal-exec, in the application scope the Apps grid uses.
    if (service->terminal()) {
        KService::Ptr plain(new KService(*service));
        plain->setTerminal(false);
        KIO::DesktopExecParser parser(*plain, urls);
        const QStringList command = parser.resultingArguments();
        if (command.isEmpty()) {
            emit operationFailed(tr("“%1” could not be started.").arg(FileLogic::displayName(service->name())));
            return;
        }
        const QStringList argv = grassfield::apps::scopedCommand(QStringLiteral("xdg-terminal-exec"), command, grassfield::apps::scopedLaunch());
        QProcess process;
        process.setProgram(argv.first());
        process.setArguments(argv.mid(1));
        if (!urls.isEmpty() && urls.first().isLocalFile())
            process.setWorkingDirectory(QFileInfo(urls.first().toLocalFile()).absolutePath());
        if (!process.startDetached())
            emit operationFailed(tr("“%1” could not be started.").arg(FileLogic::displayName(service->name())));
        return;
    }
    auto *job = new KIO::ApplicationLauncherJob(service, this);
    job->setUrls(urls);
    attachDelegate(job);
    connect(job, &KJob::result, this, [this, job] {
        if (job->error() && job->error() != KIO::ERR_USER_CANCELED)
            emit operationFailed(job->errorString());
    });
    job->start();
}

void FilesApp::chooseApplication(const QList<QUrl> &urls)
{
    if (urls.isEmpty())
        return;
    for (const QUrl &u : urls) {
        if (u.scheme() == QLatin1String("grassfield-app") || ApplicationsLogic::isLocationUrl(u)) {
            emit operationFailed(tr("An application is not a file: it cannot be opened with another application."));
            return;
        }
    }
    m_prompts->applications()->ask(urls, {}, nullptr, [this, urls](const QString &id) {
        if (!id.isEmpty())
            openWith(id + QLatin1String(".desktop"), urls);
    });
}

QUrl FilesApp::applicationsUrl() const
{
    return ApplicationsLogic::locationUrl();
}

QUrl FilesApp::applicationUrl(const QString &id) const
{
    return ApplicationsLogic::entryUrl(id);
}

QString FilesApp::applicationId(const QUrl &url) const
{
    return ApplicationsLogic::entryId(url);
}

int FilesApp::applicationsCount() const
{
    return int(m_applicationPaths.size()); // the location lists them (FolderModel::applicationsListed); never walked here
}

bool FilesApp::isApplicationUrl(const QUrl &url) const
{
    return !ApplicationsLogic::entryId(url).isEmpty();
}

void FilesApp::launchApplication(const QUrl &url)
{
    const QString id = ApplicationsLogic::entryId(url);
    if (id.isEmpty())
        return;
    KService::Ptr service = KService::serviceByStorageId(id + QStringLiteral(".desktop"));
    if (!service)
        service = KService::serviceByDesktopName(id);
    if (!service) {
        emit operationFailed(tr("The application is no longer installed."));
        return;
    }
    if (launchingBlocked()) {
        emit operationFailed(tr("Opening files is disabled in this session (GRASSFIELD_FILES_NO_LAUNCH)."));
        return;
    }
    // The way the shell's Apps grid starts it (Apps.launchNow): the Exec line without its field codes, behind xdg-terminal-exec
    // for Terminal=true (KIO would ask KDE's terminal setting: konsole, not installed on Omarchy), in the scope uwsm-app gives a
    // real session. An entry without an Exec line (D-Bus activation only) is left to KIO.
    const QStringList command = ApplicationsLogic::launchCommand(service->exec(), service->terminal());
    if (!command.isEmpty()) {
        const QStringList argv = grassfield::apps::scopedCommand(command.first(), command.mid(1), grassfield::apps::scopedLaunch());
        QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
        if (qEnvironmentVariable("GRASSFIELD_APPS_GTK_USE_PORTAL") == QLatin1String("1"))
            environment.insert(QStringLiteral("GTK_USE_PORTAL"), QStringLiteral("1")); // shell/services/AppLaunch.js portalEnvironment
        QProcess process;
        process.setProgram(argv.first());
        process.setArguments(argv.mid(1));
        process.setProcessEnvironment(environment);
        if (!service->workingDirectory().isEmpty())
            process.setWorkingDirectory(service->workingDirectory());
        if (!process.startDetached())
            emit operationFailed(tr("“%1” could not be started.").arg(FileLogic::displayName(m_applicationNames.value(id).toString().isEmpty() ? service->name() : m_applicationNames.value(id).toString())));
        return;
    }
    auto *job = new KIO::ApplicationLauncherJob(service, this);
    attachDelegate(job);
    connect(job, &KJob::result, this, [this, job] {
        if (job->error() && job->error() != KIO::ERR_USER_CANCELED)
            emit operationFailed(job->errorString());
    });
    job->start();
}

namespace {

// Grassfield Store, when it is there: in a dev session the grassfield-store beside this binary (a dev build, ADR-0019), else the
// PATH's; "" without one.
QString storeProgram()
{
    const QString sibling = QCoreApplication::applicationDirPath() + QStringLiteral("/grassfield-store");
    if (grassfield::apps::runmode::dev() && QFileInfo(sibling).isExecutable())
        return sibling;
    return QStandardPaths::findExecutable(QStringLiteral("grassfield-store"));
}

constexpr qint64 kMaxRemovableBytes = 4 * 1024 * 1024; // the Store's answer is far smaller; anything longer is not its answer
constexpr int kRemovableTimeoutMs = 120000;
constexpr int kRemovableFreshSeconds = 60;

} // namespace

void FilesApp::loadRemovableApplications()
{
    // Dev plumbing (honoured only in a dev session, runmode.h): the Store's answer as given, for captures without pacman.
    const QString given = grassfield::apps::runmode::devValue("FILES_REMOVABLE_JSON");
    if (!given.isEmpty()) {
        if (given != m_removableText) {
            m_removableText = given;
            emit removableTextChanged();
        }
        return;
    }
    if (m_removableProcess || (m_removableAt.isValid() && m_removableAt.secsTo(QDateTime::currentDateTime()) < kRemovableFreshSeconds))
        return;
    const QString program = storeProgram();
    if (program.isEmpty())
        return; // no Store: nothing is offered for removal
    auto *process = new QProcess(this);
    m_removableProcess = process;
    process->setProgram(program);
    process->setArguments({QStringLiteral("--removable")});
    process->setProcessChannelMode(QProcess::SeparateChannels);
    connect(process, &QProcess::finished, this, [this, process](int code, QProcess::ExitStatus status) {
        const QByteArray out = process->readAllStandardOutput();
        const bool ok = status == QProcess::NormalExit && code == 0 && out.size() <= kMaxRemovableBytes;
        m_removableAt = QDateTime::currentDateTime();
        const QString text = ok ? QString::fromUtf8(out) : QString();
        if (text != m_removableText) {
            m_removableText = text;
            emit removableTextChanged();
        }
        process->deleteLater();
    });
    connect(process, &QProcess::errorOccurred, this, [process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            process->deleteLater();
    });
    QTimer::singleShot(kRemovableTimeoutMs, process, [process] {
        if (process->state() != QProcess::NotRunning)
            process->kill();
    });
    process->start();
}

void FilesApp::uninstallApplication(const QString &id)
{
    // An id of the Applications location: what the Store keys an entry by, nothing an option or a path could ride on.
    static const QRegularExpression valid(QStringLiteral(R"(\A[A-Za-z0-9][A-Za-z0-9._+@-]{0,200}\z)"));
    const QString program = storeProgram();
    if (!valid.match(id).hasMatch() || program.isEmpty() || launchingBlocked()) {
        emit operationFailed(tr("The Store can’t uninstall this application."));
        return;
    }
    if (!grassfield::apps::startApplication(program, {QStringLiteral("--page"), QStringLiteral("uninstall:") + id + QStringLiteral(".desktop")}))
        emit operationFailed(tr("The Store could not be started."));
}

void FilesApp::glance(const QVariantMap &selection, QObject *owner)
{
    const QVariantMap list = m_glanceCopies.placed(selection);
    if (GlanceLink::itemsOf(list).look.isEmpty() || launchingBlocked())
        return;
    // GRASSFIELD_PREVIEW_CMD (dev plumbing: honoured only in a dev session, runmode.h) wins, then a grassfield-preview next
    // to this binary, then the PATH.
    QStringList command = grassfield::apps::runmode::devValue("PREVIEW_CMD").split(QLatin1Char(' '), Qt::SkipEmptyParts);
    if (command.isEmpty()) {
        const QString sibling = QCoreApplication::applicationDirPath() + QStringLiteral("/grassfield-preview");
        command << (QFileInfo(sibling).isExecutable() ? sibling : QStringLiteral("grassfield-preview"));
    }
    command.removeAll(QStringLiteral("--glance"));
    if (QStandardPaths::findExecutable(command.constFirst()).isEmpty()) {
        emit operationFailed(tr("Glance could not be started: grassfield-preview was not found."));
        return;
    }
    setGlanceOwner(owner);
    m_glance.show(grassfield::apps::scopedCommand(command.constFirst(), command.mid(1) + QStringList{QStringLiteral("--glance"), QStringLiteral("--follow")}, grassfield::apps::scopedLaunch()), list);
}

void FilesApp::followGlance(const QVariantMap &list)
{
    if (m_glance.open())
        m_glance.follow(m_glanceCopies.placed(list));
}

void FilesApp::closeGlance()
{
    m_glance.close();
}

void FilesApp::setGlanceOwner(QObject *owner)
{
    if (owner == m_glanceOwner)
        return;
    if (m_glanceOwner)
        m_glanceOwner->disconnect(&m_glance);
    m_glanceOwner = owner;
    // The tab goes, its Glance with it.
    if (owner)
        connect(owner, &QObject::destroyed, &m_glance, &GlanceLink::close);
    emit glanceOwnerChanged();
}

// The Applications location is read-only (Finder: the apps of /Applications cannot be renamed, moved or deleted by the
// user): its items are never copied, moved, trashed or renamed, nothing is dropped or pasted into it, and the reason is
// the one Finder gives (no permission).
bool FilesApp::refuseApplicationItems(const QList<QUrl> &urls)
{
    for (const QUrl &u : urls) {
        if (u.scheme() == QLatin1String("grassfield-app") || ApplicationsLogic::isLocationUrl(u)) {
            emit operationFailed(tr("The operation can’t be completed because you don’t have permission to access some of the items."));
            return true;
        }
    }
    // What a Compress or an Expand is still writing (".grassfield-expand-…", or through a link): never renamed, copied, moved,
    // trashed, dropped, given other permissions or used as a destination from Files, so its unmarked programs can't be taken
    // out from under the staging name (third counter-review of fd5823de, m-c).
    for (const QUrl &u : urls) {
        if (!stagingItem(u))
            continue;
        qInfo("grassfield-files: refused on a staging item: \"%s\"", qPrintable(LaunchGuard::logName(u.fileName())));
        emit operationFailed(tr("“%1” can’t be used while Files is still expanding or compressing it.").arg(FileLogic::displayName(u.fileName())));
        return true;
    }
    return false;
}

bool FilesApp::stagingItem(const QUrl &url)
{
    if (!url.isLocalFile())
        return false;
    const QString path = url.toLocalFile();
    return LaunchGuard::insideStaging(path) || LaunchGuard::insideStaging(QFileInfo(path).canonicalFilePath());
}

// Copy of an application: the Finder copies the app, and pasting elsewhere makes a copy of it. Here the application is its desktop
// entry, so Copy puts the entry's file on the clipboard (a launcher to paste somewhere); Cut is refused like a move.
QList<QUrl> FilesApp::applicationFiles(const QList<QUrl> &urls) const
{
    const QVariantMap &paths = m_applicationPaths; // the rows on show: Copy is only possible from the location
    QList<QUrl> files;
    for (const QUrl &u : urls) {
        const QString id = ApplicationsLogic::entryId(u);
        if (id.isEmpty() || !paths.contains(id))
            return {};
        files << QUrl::fromLocalFile(paths.value(id).toString());
    }
    return files;
}

void FilesApp::copyToClipboard(const QList<QUrl> &urlsIn, bool cut)
{
    QList<QUrl> urls = urlsIn;
    if (!cut && !urls.isEmpty() && ApplicationsLogic::entryId(urls.first()).size() > 0) {
        urls = applicationFiles(urlsIn);
        if (urls.isEmpty())
            return;
    } else if (refuseApplicationItems(urls)) {
        return;
    }
    if (urls.isEmpty())
        return;
    auto *data = new QMimeData;
    data->setUrls(urls);
    KIO::setClipboardDataCut(data, cut);
    // Files' own cut: a fresh token, kept with the items (cutPending, cancelCut).
    m_ownCutUrls.clear();
    m_ownCutToken.clear();
    if (cut) {
        static quint64 serial = 0;
        m_ownCutToken = QByteArray::number(QCoreApplication::applicationPid()) + '-' + QByteArray::number(++serial);
        for (const QUrl &u : std::as_const(urls))
            m_ownCutUrls.insert(u.adjusted(QUrl::StripTrailingSlash));
        data->setData(kFilesCut, m_ownCutToken);
    }
    // GNOME file managers read their own format.
    QStringList gnome{cut ? QStringLiteral("cut") : QStringLiteral("copy")};
    for (const QUrl &u : urls)
        gnome << QString::fromUtf8(u.toEncoded());
    data->setData(kGnomeCopied, gnome.join(QLatin1Char('\n')).toUtf8());
    QGuiApplication::clipboard()->setMimeData(data);
}

void FilesApp::paste(const QUrl &destination, QObject *folder)
{
    if (refuseApplicationItems({destination}))
        return;
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    // Items only, as the Finder: text or an image would go to KIO's own file-name dialogs (KioDialogs::pastableItems).
    // The checks below and KIO::paste see the same list: KIO's own (local URLs first, valid ones).
    const QList<QUrl> urls = KioDialogs::pastableItems(data);
    if (urls.isEmpty() || refuseApplicationItems(urls))
        return;
    // A cut, the KDE way or the GNOME way (Nautilus writes only its own list): the items move.
    const bool cut = clipboardSaysCut(data);
    bool sameFolder = true;
    for (const QUrl &u : urls)
        sameFolder &= u.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) == destination.adjusted(QUrl::StripTrailingSlash);
    if (sameFolder) {
        // Cut items pasted into their own folder: nothing to move, and the cut stays for another folder (the Finder's Move Item
        // Here does nothing there either; KIO would refuse a move onto itself with a conflict sheet). Copied ones make "name
        // copy" duplicates instead of a conflict.
        if (!cut)
            duplicate(urls, folder);
        return;
    }
    QPointer<QObject> target = folder;
    withDestination(this, destination, urls, false, [this, urls, cut, destination, target](const DestinationFacts &facts) {
        if (!refuseTwin(this, facts.names, urls))
            startPaste(urls, cut, destination, target);
    });
}

void FilesApp::startPaste(const QList<QUrl> &urls, bool cut, const QUrl &destination, const QPointer<QObject> &target)
{
    // KIO::paste records the copy or move in FileUndoManager itself.
    // KIO::paste reads its data when the job starts, after this returns: the items checked above, owned by the job, not
    // the clipboard's data, which may change or go meanwhile.
    auto *items = new QMimeData;
    items->setUrls(urls);
    KIO::setClipboardDataCut(items, cut);
    KIO::PasteJob *job = KIO::paste(items, destination, KIO::HideProgressInfo);
    if (!job) {
        delete items;
        return;
    }
    items->setParent(job);
    attachDelegate(job);
    // What the job really created: a Rename or Skip answer in the conflict dialog puts a folder elsewhere than
    // destination/name, or nowhere, and a look must not land on a different folder that happens to have that name.
    auto created = std::make_shared<QSet<QUrl>>();
    connect(job, &KIO::PasteJob::itemCreated, this, [target, created](const QUrl &url) {
        created->insert(url);
        if (auto *f = asFolder(target))
            f->expect(url, false);
    });
    if (cut) {
        const QStringList pending = beginStyleMoves(urls);
        QSet<QUrl> pasted;
        for (const QUrl &u : urls)
            pasted.insert(u.adjusted(QUrl::StripTrailingSlash));
        connect(job, &KJob::result, this, [this, job, urls, destination, created, pending, pasted] {
            // A cut selection is consumed by its paste, when the clipboard still holds this very cut, or what KIO's paste put
            // in its place (KF6 swaps a pasted cut for the moved items' new locations, as a copy: a second Paste would copy
            // them). Anything copied while a slow move ran (a link, a password) stays (integrator review, M1).
            QSet<QUrl> moved;
            for (const QUrl &u : std::as_const(*created))
                moved.insert(u.adjusted(QUrl::StripTrailingSlash));
            for (const QUrl &u : pasted)
                moved.insert(childUrl(destination, u.fileName()).adjusted(QUrl::StripTrailingSlash));
            const QMimeData *now = QGuiApplication::clipboard()->mimeData();
            QSet<QUrl> held = clipboardItems(now);
            const bool kiosSwap = !held.isEmpty() && !clipboardSaysCut(now) && held.subtract(moved).isEmpty();
            if (!job->error() && (clipboardHoldsCut(pasted) || kiosSwap)) {
                m_ownCutUrls.clear();
                m_ownCutToken.clear();
                QGuiApplication::clipboard()->clear();
            }
            // What the job really created is listed in `created` whatever its verdict (a cancelled conflict or one failed item
            // leaves the other folders moved): their entries follow them before the protection is lifted.
            QList<QPair<QUrl, QUrl>> pairs;
            for (const auto &pair : FolderStyleLogic::followingPaste(urls, destination, *created))
                pairs.append({pair.first, pair.second});
            styleMovedAll(pairs);
            endStyleMoves(pending);
        });
    }
    track(job, countText(cut ? tr("Moving 1 item…") : tr("Copying 1 item…"), cut ? tr("Moving %n items…", "", int(urls.size())) : tr("Copying %n items…", "", int(urls.size())), urls.size()),
          cut ? tr("Moving") : tr("Copying"), urls, destination);
    enqueueTransfer(job);
}

void FilesApp::trash(const QList<QUrl> &urls)
{
    if (!refuseApplicationItems(urls) && !urls.isEmpty())
        startTrash(urls);
}

KJob *FilesApp::startTrash(const QList<QUrl> &urls)
{
    KIO::CopyJob *job = KIO::trash(urls, KIO::HideProgressInfo);
    attachDelegate(job);
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Trash, urls, QUrl(QStringLiteral("trash:/")), job);
    // A first item trashed on a volume makes its trash folder, which nothing watched yet: the Trash place looks again.
    connect(job, &KJob::result, m_places, &PlacesModel::trashTouched);
    track(job, countText(tr("Moving 1 item to the Trash…"), tr("Moving %n items to the Trash…", "", int(urls.size())), urls.size()));
    return job;
}

void FilesApp::restore(const QList<QUrl> &urls)
{
    QList<QUrl> trashed;
    for (const QUrl &u : urls) {
        if (u.scheme() == QLatin1String("trash"))
            trashed << u;
    }
    if (trashed.isEmpty())
        return;
    // Put Back also refuses to land next to an NFC/NFD twin of the original name (the home trash keeps the original path).
    const QString infoDir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash/info/");
    QHash<QUrl, FileLogic::NameIndex> indexes; // one listing per folder put back into
    for (const QUrl &u : std::as_const(trashed)) {
        // KIO names an item of the Trash "<trash id>-<file id>" (trash:/0-name; 0 is the home trash) and the info file is
        // named after the file id alone: with the whole name the check never found its file.
        const QString name = u.fileName();
        QFile info(infoDir + (name.startsWith(QLatin1String("0-")) ? name.mid(2) : name) + QStringLiteral(".trashinfo"));
        if (!info.open(QIODevice::ReadOnly))
            continue;
        const QString original = FileLogic::trashInfoOriginalPath(info.read(4096));
        if (original.isEmpty())
            continue;
        const QUrl parent = QUrl::fromLocalFile(QFileInfo(original).absolutePath());
        if (refuseTwin(this, indexFor(indexes, parent), {QUrl::fromLocalFile(original)}))
            return;
    }
    KIO::RestoreJob *job = KIO::restoreFromTrash(trashed, KIO::HideProgressInfo);
    attachDelegate(job);
    track(job, countText(tr("Putting back 1 item…"), tr("Putting back %n items…", "", int(trashed.size())), trashed.size()));
}

void FilesApp::deletePermanently(const QList<QUrl> &urls)
{
    if (refuseApplicationItems(urls))
        return;
    // Delete Immediately (⌥⌘⌫, FP-52): any item, in the Trash or not (the window confirmed first); never undoable.
    if (urls.isEmpty())
        return;
    KIO::DeleteJob *job = KIO::del(urls, KIO::HideProgressInfo);
    attachDelegate(job);
    track(job, countText(tr("Deleting 1 item…"), tr("Deleting %n items…", "", int(urls.size())), urls.size()));
}

bool FilesApp::removesOldTrash() const
{
    return m_settings.value(QStringLiteral("trash/removeOld"), false).toBool();
}

void FilesApp::setRemovesOldTrash(bool on)
{
    if (on == removesOldTrash() || devSession())
        return;
    m_settings.setValue(QStringLiteral("trash/removeOld"), on);
    m_settings.remove(QStringLiteral("trash/lastLook"));
    if (m_keepsTrashAge) {
        startTrashAge();
        if (on)
            m_trashAge.run(); // at once: the person has just said so
    }
    emit prefsChanged();
}

void FilesApp::startTrashAge()
{
    // Never the real trash from a dev session (ADR-0011).
    if (devSession())
        return;
    if (!m_keepsTrashAge) {
        m_keepsTrashAge = true;
        connect(&m_trashAge, &TrashAge::done, this, [this](int deleted, int kept, const QString &why) {
            m_settings.setValue(QStringLiteral("trash/lastLook"), QDate::currentDate().toString(Qt::ISODate));
            if (deleted > 0) {
                emit m_places->trashChanged();
                emit noticed(countText(tr("1 item deleted from the Trash after 30 days"), tr("%n items deleted from the Trash after 30 days", "", deleted), deleted));
            }
            if (kept > 0)
                emit operationFailed(countText(tr("1 item could not be deleted from the Trash after 30 days: %1"), tr("%n items could not be deleted from the Trash after 30 days: %1", "", kept), kept).arg(why));
        });
    }
    if (removesOldTrash())
        m_trashAge.start(QDate::fromString(m_settings.value(QStringLiteral("trash/lastLook")).toString(), Qt::ISODate));
    else
        m_trashAge.stop();
}

void FilesApp::countOldTrash()
{
    if (devSession())
        return;
    m_trashAge.look([this](const std::optional<QList<QUrl>> &items) {
        if (!items)
            emit operationFailed(tr("The Trash can’t be read."));
        emit oldTrashCounted(items ? int(items->size()) : -1);
    });
}

namespace {

// The shell plays the "emptied" sound (FileLogic::trashEmptiedCall), not waited for: Quickshell's client, without the QS_*
// variables that would point it at another shell and without this app's activation token (as the Store's askShellToReopen).
void askShell(const QStringList &command)
{
    if (command.isEmpty())
        return;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    for (const QString &key : env.keys()) {
        if (key.startsWith(QLatin1String("QS_")))
            env.remove(key);
    }
    env.remove(QStringLiteral("XDG_ACTIVATION_TOKEN"));
    QProcess process;
    process.setProcessEnvironment(env);
    process.setProgram(command.first());
    process.setArguments(command.mid(1));
    process.setStandardOutputFile(QProcess::nullDevice());
    process.setStandardErrorFile(QProcess::nullDevice());
    process.startDetached();
}

} // namespace

void FilesApp::emptyTrash()
{
    // Dev sessions never touch the real trash (trash:/ is the owner's), even when reached by typing the URL.
    if (devSession())
        return;
    KIO::EmptyTrashJob *job = KIO::emptyTrash();
    attachDelegate(job);
    track(job, tr("Emptying the Trash…"));
    // The listings of the Trash show its end state the moment the job ends, whatever kio_trash tells KIO's listers (only when
    // every trash folder is empty) and whatever the watch of the home trash has seen yet.
    connect(job, &KJob::result, m_places, &PlacesModel::trashChanged);
    // Emptied: the same sound as the Dock's and Search's Empty Trash (ADR-0047 A-1), played by the shell, only on success.
    connect(job, &KJob::result, this, [job] {
        askShell(FileLogic::trashEmptiedCall(grassfield::apps::runmode::shellIpcArgs(), job->error() == 0));
    });
}

void FilesApp::newFolder(const QUrl &directory, QObject *folder)
{
    if (refuseApplicationItems({directory}))
        return;
    const FileLogic::NameIndex names = folderIndex(directory);
    const QString name = FileLogic::uniqueName(tr("untitled folder"), [&names](const QString &n) { return names.taken(n); });
    const QUrl url = childUrl(directory, name);
    KIO::MkdirJob *job = KIO::mkdir(url);
    attachDelegate(job);
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Mkdir, {}, url, job);
    QPointer<QObject> target = folder;
    connect(job, &KJob::result, this, [this, job, url, target] {
        if (job->error()) {
            // Stop in a conflict sheet is the user's own answer, not an error to show (as track()).
            if (job->error() != KIO::ERR_USER_CANCELED)
                emit operationFailed(job->errorString());
            return;
        }
        // A look left at this path by a folder that went away outside Files must not apply to the new folder.
        if (url.isLocalFile())
            m_folderStyles.dropEntry(url.toLocalFile());
        if (auto *f = asFolder(target))
            f->expect(url, true);
    });
}

void FilesApp::newFile(const QUrl &directory, const QString &file, QObject *folder)
{
    if (refuseApplicationItems({directory}))
        return;
    QString original;
    for (const Templates::Template &one : m_templates.list()) {
        if (one.file == file)
            original = one.path;
    }
    if (original.isEmpty() && !file.isEmpty()) {
        emit operationFailed(tr("“%1” is no longer in the Templates folder.").arg(FileLogic::displayName(file)));
        return;
    }
    const QString name = file.isEmpty() ? tr("untitled.txt") : file;
    const QString extension = name.mid(FileLogic::baseNameLength(name, false));
    const FileLogic::NameIndex names = folderIndex(directory);
    const QUrl url = childUrl(directory, FileLogic::uniqueName(name.chopped(extension.size()), [&](const QString &n) {
                         // A name given to a file that is not made yet is taken too (as duplicate()).
                         return names.taken(n + extension) || m_namesOnTheirWay.contains(childUrl(directory, n + extension));
                     }) + extension);
    m_namesOnTheirWay.insert(url);
    // Neither replaces a file that took the name meanwhile.
    KIO::Job *job = file.isEmpty() ? static_cast<KIO::Job *>(KIO::storedPut(QByteArray(), url, -1, KIO::HideProgressInfo))
                                   : static_cast<KIO::Job *>(KIO::file_copy(QUrl::fromLocalFile(original), url, -1, KIO::HideProgressInfo));
    attachDelegate(job);
    // Undo moves it to the Trash, with what was written in it since; Redo brings it back.
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Put, {}, url, job);
    connect(job, &KJob::result, this, [this, job, url, target = QPointer<QObject>(folder)] {
        m_namesOnTheirWay.remove(url);
        if (job->error()) {
            if (job->error() != KIO::ERR_USER_CANCELED)
                emit operationFailed(job->errorString());
            return;
        }
        if (auto *f = asFolder(target))
            f->expect(url, true);
    });
}

QVariantList FilesApp::templates() const
{
    QVariantList out;
    for (const Templates::Template &one : m_templates.list())
        out.append(QVariantMap{{QStringLiteral("file"), one.file}, {QStringLiteral("name"), one.name}});
    return out;
}

QUrl FilesApp::openTemplatesFolder()
{
    if (!hasTemplatesFolder())
        return {};
    if (!QDir().mkpath(m_templates.folder())) {
        emit operationFailed(tr("The Templates folder can’t be created."));
        return {};
    }
    m_templates.refresh();
    return QUrl::fromLocalFile(m_templates.folder());
}

QVariantList FilesApp::userActions(const QList<QUrl> &urls, QObject *folder) const
{
    QVariantList out;
    if (m_userActions.list().isEmpty() || urls.isEmpty())
        return out;
    // The kinds of the items, as their names say them (a menu is made at every selection: nothing is opened). Ten thousand pictures have one name
    // for their kind: it is asked once for each ending.
    static const QMimeDatabase database;
    const auto *listing = asFolder(folder);
    QHash<QString, QString> kinds;
    QSet<QString> types;
    for (const QUrl &url : urls) {
        if (!url.isLocalFile() || LaunchGuard::insideStaging(url.toLocalFile()))
            return out;
        const KFileItem item = listing ? listing->itemAt(listing->rowForUrl(url)) : KFileItem();
        if (item.isNull() ? QFileInfo(url.toLocalFile()).isDir() : item.isDir()) {
            types.insert(QStringLiteral("inode/directory"));
            continue;
        }
        const QString name = url.fileName();
        const QString ending = name.contains(QLatin1Char('.')) ? name.section(QLatin1Char('.'), -2) : name;
        auto kind = kinds.constFind(ending);
        if (kind == kinds.cend())
            kind = kinds.insert(ending, database.mimeTypeForFile(name, QMimeDatabase::MatchExtension).name());
        types.insert(*kind);
    }
    for (const UserActions::Action &action : m_userActions.list()) {
        if (UserActions::takes(action, types, int(urls.size())))
            out.append(QVariantMap{{QStringLiteral("file"), action.file}, {QStringLiteral("name"), action.name}});
    }
    return out;
}

void FilesApp::runUserAction(const QString &file, const QList<QUrl> &urls, const QUrl &shown)
{
    const auto it = std::find_if(m_userActions.list().cbegin(), m_userActions.list().cend(), [&file](const UserActions::Action &one) { return one.file == file; });
    if (it == m_userActions.list().cend()) {
        emit operationFailed(tr("“%1” is no longer in the Actions folder.").arg(FileLogic::displayName(file)));
        return;
    }
    const UserActions::Action action = *it;
    const QString name = FileLogic::displayName(action.name);
    if (refuseAsRoot(name))
        return;
    QStringList items;
    qint64 weight = 0;
    for (const QUrl &url : urls) {
        if (!url.isLocalFile() || LaunchGuard::insideStaging(url.toLocalFile()))
            return;
        items << url.toLocalFile();
        weight += QFile::encodeName(items.constLast()).size() + 1 + qint64(sizeof(char *));
    }
    if (items.isEmpty())
        return;
    const QString refused = tr("“%1” didn’t run.").arg(FileLogic::displayName(name));
    if (weight > ActionJob::kMaxArguments) {
        m_prompts->tell(refused, tr("It can’t take that many items at once. Select fewer of them, or their folder."));
        return;
    }
    LaunchGuard::Facts facts;
    switch (UserActions::look(action, m_userActions.folder(), &facts)) {
    case UserActions::Trouble::None:
        break;
    case UserActions::Trouble::Gone:
        m_prompts->tell(refused, tr("Its program is no longer in the Actions folder."));
        m_userActions.refresh();
        return;
    case UserActions::Trouble::Unsafe:
        logDecision("action refused: others can change it", LaunchGuard::verdict(facts), facts);
        m_prompts->tell(refused, tr("Its program, or the Actions folder, belongs to someone else or can be changed by other users of this computer."));
        return;
    case UserActions::Trouble::Refused:
        logDecision("action refused", LaunchGuard::verdict(facts), facts);
        m_prompts->tell(refused, tr("Its program can’t run on this computer, or isn’t what its name says."));
        return;
    }
    if (launchingBlocked()) {
        emit operationFailed(tr("Opening files is disabled in this session (GRASSFIELD_FILES_NO_LAUNCH)."));
        return;
    }
    const LaunchGuard::RunPlan plan = LaunchGuard::plan(facts);
    if (facts.approved && facts.executable && !plan.nameUntrusted) {
        startUserAction(name, facts.path, items, shown);
        return;
    }
    // New, or changed since: the question of a program that is opened (KioSheetsLogic.openProgram), Cancel by default.
    logDecision("asked", LaunchGuard::verdict(facts), facts);
    const QVariantMap request{{QStringLiteral("kind"), QStringLiteral("openProgram")},
                              {QStringLiteral("what"), QStringLiteral("action")},
                              {QStringLiteral("name"), name},
                              {QStringLiteral("file"), FileLogic::displayName(action.file)},
                              {QStringLiteral("downloaded"), plan.downloaded},
                              {QStringLiteral("host"), LaunchGuard::originHost(facts)},
                              {QStringLiteral("allowRun"), false},
                              {QStringLiteral("copy"), false},
                              {QStringLiteral("nameUntrusted"), plan.nameUntrusted}};
    m_prompts->ask(request, nullptr, [this, action, facts, name, refused, items, shown](const QVariantMap &reply) {
        if (reply.value(QStringLiteral("button")).toString() != QLatin1String("open")) {
            logDecision("canceled", LaunchGuard::verdict(facts), facts);
            return;
        }
        // What runs is what the question was about.
        LaunchGuard::Facts now;
        if (UserActions::look(action, m_userActions.folder(), &now) != UserActions::Trouble::None || !sameFile(now, facts)) {
            m_prompts->tell(refused, approvalProblem(ProgramLaunch::Approval::Changed));
            return;
        }
        const ProgramLaunch::Approval approval = ProgramLaunch::approve(now.path, now.inode, now.mtimeNs, now.size, !now.executable);
        if (approval != ProgramLaunch::Approval::Approved) {
            m_prompts->tell(refused, approvalProblem(approval));
            return;
        }
        logDecision("approved", LaunchGuard::verdict(now), now);
        startUserAction(name, now.path, items, shown);
    });
}

void FilesApp::startUserAction(const QString &name, const QString &program, const QStringList &items, const QUrl &shown)
{
    auto *job = new ActionJob(program, items, shown.isLocalFile() ? shown.toLocalFile() : QString(), this);
    connect(job, &KJob::result, this, [this, job, name] {
        if (job->error() != KJob::UserDefinedError)
            return;
        const QString said = job->lastLines();
        m_prompts->tell(tr("“%1” didn’t finish.").arg(FileLogic::displayName(name)),
                        said.isEmpty() ? tr("It ended with an error and wrote nothing about it.") : tr("The last thing it wrote:") + QLatin1Char('\n') + said);
    });
    track(job, tr("Running “%1”…").arg(FileLogic::displayName(name)));
    m_progress[job].detail = countText(tr("With 1 item"), tr("With %n items", "", int(items.size())), items.size());
    job->start();
}

QUrl FilesApp::openActionsFolder()
{
    const QString folder = m_userActions.folder();
    if (!QFileInfo(folder).isDir()) {
        // The person's alone, whatever their umask: what is written there runs.
        const bool made = QDir().mkpath(QFileInfo(folder).path()) && ::mkdir(QFile::encodeName(folder).constData(), 0700) == 0;
        if (!made) {
            emit operationFailed(tr("The Actions folder can’t be created."));
            return {};
        }
        QFile text(folder + QLatin1Char('/') + tr("Read Me") + QStringLiteral(".txt"));
        if (text.open(QIODevice::WriteOnly | QIODevice::NewOnly))
            text.write(tr("Each program or script in this folder is an action of Files: it is listed under Quick Actions, and gets the selected items as its "
                          "arguments.\n\nThe first lines of a script can say its name, the kinds of items it takes and how many. Save this example here as "
                          "“checksum.sh”:")
                           .toUtf8()
                       + "\n\n#!/bin/sh\n# grassfield-name: " + tr("Write a Checksum").toUtf8()
                       + "\n# grassfield-types: image/*, application/pdf\n# grassfield-items: 1+\nfor file in \"$@\"; do\n    sha256sum \"$file\" > \"$file.sha256\"\ndone\n\n"
                       + tr("Files asks before it runs an action for the first time, and again when the action has changed. An action can do everything you can do, "
                            "and Undo doesn’t take back what it did.")
                             .toUtf8()
                       + '\n');
    }
    m_userActions.refresh();
    return QUrl::fromLocalFile(folder);
}

void FilesApp::makeAlias(const QList<QUrl> &urls, QObject *folder)
{
    if (refuseApplicationItems(urls))
        return;
    QPointer<QObject> target = folder;
    // One command, one undo step: the aliases made are kept together (one that cannot be made is told, the others stay).
    BatchOps::Steps made;
    for (const QUrl &url : urls) {
        if (!url.isLocalFile()) {
            emit operationFailed(tr("Links can only be made to items on this computer."));
            continue;
        }
        const QFileInfo info(url.toLocalFile());
        const QString dir = info.absolutePath();
        // The Finder's "report.txt alias", "report.txt alias 2"… The new file's own name (not a message: kept exactly as the
        // original's, never cleaned for display).
        const QString original = info.fileName();
        const QString name = FileLogic::uniqueName(tr("%1 link").arg(original), [&dir](const QString &n) {
            return QFileInfo::exists(dir + QLatin1Char('/') + n) || QFileInfo(dir + QLatin1Char('/') + n).isSymLink();
        });
        const QString link = dir + QLatin1Char('/') + name;
        const BatchOps::Step step{BatchOps::Step::Kind::Link, info.absoluteFilePath(), link};
        if (!BatchOps::apply({step})) {
            emit operationFailed(tr("The link to “%1” couldn’t be made here.").arg(FileLogic::displayName(info.fileName())));
            continue;
        }
        made.append(step);
        if (auto *f = asFolder(target))
            f->expect(QUrl::fromLocalFile(link), false);
    }
    recordCustom(made.size() == 1 ? tr("Make Link") : tr("Make Links"), made);
}

QUrl FilesApp::linkTarget(const QUrl &url) const
{
    if (!url.isLocalFile())
        return {};
    const QFileInfo info(url.toLocalFile());
    if (!info.isSymLink())
        return {};
    const QString target = info.symLinkTarget();
    return !target.isEmpty() && QFileInfo::exists(target) ? QUrl::fromLocalFile(target) : QUrl();
}

void FilesApp::newFolderWithItems(const QList<QUrl> &urls, const QUrl &directory, QObject *folder)
{
    if (urls.isEmpty() || refuseApplicationItems(urls) || refuseApplicationItems({directory}))
        return;
    for (const QUrl &url : urls) {
        if (!sameUrl(url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash), directory)) {
            emit operationFailed(tr("New Folder with Selection needs items of the shown folder."));
            return;
        }
    }
    const FileLogic::NameIndex names = folderIndex(directory);
    const QString name = FileLogic::uniqueName(tr("New Folder With Items"), [&names](const QString &n) { return names.taken(n); });
    const QUrl url = childUrl(directory, name);
    QPointer<QObject> target = folder;
    bool local = directory.isLocalFile();
    for (const QUrl &u : urls)
        local = local && u.isLocalFile();
    if (local) {
        // The folder and the moves are ONE command: made together or not at all, undone with one step (the Finder's).
        BatchOps::Steps steps{{BatchOps::Step::Kind::Mkdir, QString(), url.toLocalFile()}};
        QList<QPair<QUrl, QUrl>> pairs;
        for (const QUrl &u : urls) {
            const QUrl to = childUrl(url, u.fileName());
            steps.append({BatchOps::Step::Kind::Rename, u.toLocalFile(), to.toLocalFile()});
            pairs.append({u, to});
        }
        // A look left at this path by a folder that went away outside Files must not apply to the new folder.
        m_folderStyles.dropEntry(url.toLocalFile());
        const QStringList pending = beginStyleMoves(urls);
        BatchOps::Failure failure;
        if (!BatchOps::apply(steps, &failure)) {
            // A revert that failed leaves part of it done: the folders that did move keep their look, and that part is a command
            // of its own, so Undo can put it back.
            QList<QPair<QUrl, QUrl>> kept;
            for (const auto &pair : std::as_const(pairs)) {
                for (const BatchOps::Step &step : std::as_const(failure.applied)) {
                    if (step.from == pair.first.toLocalFile())
                        kept.append(pair);
                }
            }
            styleMovedAll(kept);
            endStyleMoves(pending);
            recordCustom(tr("New Folder with Selection"), failure.applied);
            emit operationFailed(tr("“%1” couldn’t be moved into a new folder.").arg(FileLogic::displayName(QFileInfo(failure.path).fileName())) + QLatin1Char(' ') + rollbackNote(failure.applied));
            return;
        }
        styleMovedAll(pairs);
        endStyleMoves(pending);
        recordCustom(tr("New Folder with Selection"), steps);
        if (auto *f = asFolder(target))
            f->expect(url, true);
        return;
    }
    KIO::MkdirJob *mkdir = KIO::mkdir(url);
    attachDelegate(mkdir);
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Mkdir, {}, url, mkdir);
    connect(mkdir, &KJob::result, this, [this, mkdir, urls, url, target] {
        if (mkdir->error()) {
            if (mkdir->error() != KIO::ERR_USER_CANCELED)
                emit operationFailed(mkdir->errorString());
            return;
        }
        if (url.isLocalFile())
            m_folderStyles.dropEntry(url.toLocalFile());
        KIO::CopyJob *move = KIO::move(urls, url);
        attachDelegate(move);
        KIO::FileUndoManager::self()->recordCopyJob(move);
        track(move, tr("Moving…"));
        connect(move, &KJob::result, this, [move, url, target] {
            if (!move->error()) {
                if (auto *f = asFolder(target))
                    f->expect(url, true);
            }
        });
    });
}

void FilesApp::copyPaths(const QList<QUrl> &urls)
{
    QStringList paths;
    for (const QUrl &url : urls)
        paths << (url.isLocalFile() ? url.toLocalFile() : url.toDisplayString(QUrl::RemovePassword | QUrl::PreferLocalFile));
    if (!paths.isEmpty())
        QGuiApplication::clipboard()->setText(paths.join(QLatin1Char('\n')));
}

void FilesApp::openTerminal(const QUrl &folder)
{
    if (!folder.isLocalFile() || !QFileInfo(folder.toLocalFile()).isDir()) {
        emit operationFailed(tr("A terminal can only open in a folder on this computer."));
        return;
    }
    if (launchingBlocked()) {
        emit operationFailed(tr("Opening files is disabled in this session (GRASSFIELD_FILES_NO_LAUNCH)."));
        return;
    }
    // Decision F-7: the session's default terminal, never KIO's konsole lookup; the folder is only its working directory, given
    // as xdg-terminal-exec's --dir too (a terminal running one instance for all its windows ignores the working directory).
    const QStringList terminal = ApplicationsLogic::terminalAtFolder(folder.toLocalFile());
    const QStringList argv = grassfield::apps::scopedCommand(terminal.first(), terminal.mid(1), grassfield::apps::scopedLaunch());
    QProcess process;
    process.setProgram(argv.first());
    process.setArguments(argv.mid(1));
    process.setWorkingDirectory(folder.toLocalFile());
    if (!process.startDetached())
        emit operationFailed(tr("The terminal couldn’t be started (xdg-terminal-exec)."));
}

namespace
{
// Omarchy's invocation (bin/omarchy-menu-share of Omarchy v4.0.6): LocalSend on its send page, in a transient unit of the
// user's service manager. ShareLogic.js (LOCALSEND_ARGV) builds the same vector; the items follow it.
const QStringList kLocalSendArgv = {QStringLiteral("systemd-run"), QStringLiteral("--user"), QStringLiteral("--quiet"), QStringLiteral("--collect"),
                                    QStringLiteral("localsend"), QStringLiteral("--headless"), QStringLiteral("send")};
}

bool FilesApp::localSendAvailable() const
{
    // At each use (OC-0.3): LocalSend installed or removed while Files runs shows or hides the Share menu's item.
    return !QStandardPaths::findExecutable(QStringLiteral("localsend")).isEmpty() && !QStandardPaths::findExecutable(QStringLiteral("systemd-run")).isEmpty();
}

void FilesApp::sendWithLocalSend(const QStringList &argv)
{
    // The vector is checked again here, whatever QML gave: exactly Omarchy's program and options, then at least one item,
    // each an absolute path (so never read as an option: LocalSend takes no `--`) with no NUL that exists on this computer.
    if (argv.size() <= kLocalSendArgv.size() || argv.mid(0, kLocalSendArgv.size()) != kLocalSendArgv) {
        emit operationFailed(tr("These items can’t be sent with LocalSend."));
        return;
    }
    const QStringList paths = argv.mid(kLocalSendArgv.size());
    for (const QString &path : paths) {
        if (!path.startsWith(QLatin1Char('/')) || path.contains(QChar(u'\0')) || !QFileInfo::exists(path)) {
            emit operationFailed(tr("These items can’t be sent with LocalSend: only files and folders on this computer can."));
            return;
        }
    }
    // A dev session sends nothing: `systemd-run --user` starts LocalSend in the user's service manager, with its environment,
    // so it would open on the owner's real desktop with the files (security review of OC-13, LOW 2; as Preview's openLink).
    if (devSession()) {
        emit operationFailed(tr("Not sent: a development session doesn’t start LocalSend (it would open on the real desktop)."));
        return;
    }
    if (!localSendAvailable()) {
        emit operationFailed(tr("LocalSend isn’t installed."));
        return;
    }
    if (launchingBlocked()) {
        emit operationFailed(tr("Opening files is disabled in this session (GRASSFIELD_FILES_NO_LAUNCH)."));
        return;
    }
    QProcess process;
    process.setProgram(argv.first());
    process.setArguments(argv.mid(1));
    process.setStandardInputFile(QProcess::nullDevice());
    if (!process.startDetached())
        emit operationFailed(tr("LocalSend couldn’t be started."));
}

QString FilesApp::compareRefusal(const QUrl &left, const QUrl &right) const
{
    for (const QUrl &url : {left, right}) {
        const bool list = url.scheme() == QLatin1String("trash") || url.scheme() == QLatin1String("remote") || ApplicationsLogic::isLocationUrl(url) || isRecents(url) || isTagSearch(url) || isFileSearch(url);
        if (list || !KProtocolManager::supportsListing(url))
            return tr("Only two folders can be compared.");
    }
    return FolderCompare::refusal(left, right);
}

QObject *FilesApp::compareFolders(const QUrl &left, const QUrl &right)
{
    return compareRefusal(left, right).isEmpty() ? new FolderCompare(left, right) : nullptr; // the window's: JavaScript owns it
}

void FilesApp::synchronize(QObject *comparison)
{
    auto *folders = qobject_cast<FolderCompare *>(comparison);
    const QList<FolderSync::Step> steps = folders && !folders->busy() && folders->phase() == QLatin1String("done") ? folders->steps() : QList<FolderSync::Step>();
    if (steps.isEmpty())
        return;
    const QVariantMap plan = folders->plan();
    // The way back is the Trash: no Undo for what changes where there is none, not even for the copies, which others may have changed since.
    const auto away = [&plan](const char *side) {
        const QVariantMap change = plan.value(QLatin1String(side)).toMap();
        return change.value(QStringLiteral("server")).toBool() && change.value(QStringLiteral("added")).toInt() + change.value(QStringLiteral("replaced")).toInt() + change.value(QStringLiteral("removed")).toInt() > 0;
    };
    const bool wayBack = !away("left") && !away("right");
    auto *job = new FolderSync(steps, plan.value(QStringLiteral("bytes")).toLongLong());
    folders->begin();
    connect(job, &KJob::result, this, [this, job, wayBack, folders = QPointer<FolderCompare>(folders)] {
        // Also when it was stopped, or failed half-way: what was done until then can be undone.
        if (wayBack && !(job->made().isEmpty() && job->trashed().isEmpty())) {
            CustomCommand command{0, tr("Synchronize"), {}};
            command.copied = job->made();
            command.trashed = job->trashed();
            command.comparison = folders;
            recordCustom(command);
        }
        if (folders)
            folders->end();
    });
    runSync(job, tr("Synchronizing “%1” and “%2”").arg(FileLogic::displayName(folders->leftName()), FileLogic::displayName(folders->rightName())));
}

QString FilesApp::duplicatesRefusal(const QList<QUrl> &folders) const
{
    return FolderDuplicates::refusal(folders);
}

QObject *FilesApp::findDuplicates(const QList<QUrl> &folders)
{
    return duplicatesRefusal(folders).isEmpty() ? new FolderDuplicates(folders) : nullptr; // the window's: JavaScript owns it
}

void FilesApp::trashDuplicates(QObject *duplicates)
{
    QPointer<FolderDuplicates> found(qobject_cast<FolderDuplicates *>(duplicates));
    if (!found || found->busy() || found->marked() == 0)
        return;
    found->begin();
    // Looked at again first, on a worker: a file that changed since it was read is no longer a copy.
    const auto urls = std::make_shared<QList<QUrl>>();
    const auto spared = std::make_shared<int>(0);
    Workers::run(
        this, [urls, spared, removals = found->removals()] { *urls = FolderDuplicates::ready(removals, *spared); },
        [this, found, urls, spared] {
            const auto end = [found, spared] {
                if (found)
                    found->end(*spared);
            };
            if (urls->isEmpty() || refuseApplicationItems(*urls)) {
                end();
                return;
            }
            connect(startTrash(*urls), &KJob::result, this, end);
        });
}

void FilesApp::runSync(FolderSync *job, const QString &activity)
{
    connect(job, &FolderSync::running, this, [this, job](KJob *step, KIO::CopyJob *copy) {
        attachDelegate(step);
        if (copy) {
            markRemoteCopies(copy);
            countDone(job, copy);
        } else {
            m_places->trashTouched();
        }
    });
    connect(job, &KJob::result, m_places, &PlacesModel::trashTouched);
    track(job, activity);
    enqueueTransfer(job);
    job->start();
}

void FilesApp::unsynchronize(const CustomCommand &command)
{
    // What is no longer there needs nothing; looked at on a worker: there may be thousands.
    const auto there = std::make_shared<QList<QUrl>>();
    ++m_turning;
    emit undoChanged();
    // Its window follows, unless it is busy with something else.
    QPointer<FolderCompare> folders(qobject_cast<FolderCompare *>(command.comparison.data()));
    if (folders && folders->busy())
        folders.clear();
    if (folders)
        folders->begin();
    Workers::run(
        this,
        [there, copied = command.copied] {
            for (const QUrl &url : copied) {
                const QFileInfo item(url.toLocalFile());
                if (item.exists() || item.isSymLink())
                    there->append(url);
            }
        },
        [this, there, folders, trashed = command.trashed] {
            using Step = FolderSync::Step;
            QList<QUrl> back;
            for (const auto &item : trashed)
                back << item.second;
            QList<Step> steps;
            if (!there->isEmpty())
                steps << Step{Step::Kind::Trash, *there};
            if (!back.isEmpty())
                steps << Step{Step::Kind::PutBack, back};
            auto *job = new FolderSync(steps);
            connect(job, &KJob::result, this, [this, folders] {
                --m_turning;
                if (folders)
                    folders->end();
                emit undoChanged();
            });
            runSync(job, tr("Undoing the synchronization"));
        });
}

QObject *FilesApp::renameBatch(const QList<QUrl> &urls, QObject *folder)
{
    // What the listing knows of them: nothing is looked at on the disk again.
    const auto *listing = asFolder(folder);
    QList<RenameBatch::Item> items;
    items.reserve(urls.size());
    for (const QUrl &url : urls) {
        const KFileItem item = listing ? listing->itemAt(listing->rowForUrl(url)) : KFileItem();
        if (item.isNull())
            items.append({url, url.isLocalFile() && QFileInfo(url.toLocalFile()).isDir(), QDateTime()});
        else
            items.append({url, item.isDir(), item.time(KFileItem::ModificationTime)});
    }
    auto *batch = new RenameBatch(items); // the sheet's: JavaScript owns it
    batch->lookAround();
    return batch;
}

QString FilesApp::renameItems(const QList<QUrl> &urls, const QVariantMap &options, QObject *folder)
{
    const std::unique_ptr<QObject> batch(renameBatch(urls, folder));
    auto *names = static_cast<RenameBatch *>(batch.get());
    names->setOptions(options);
    return renameTo(urls, names->names(), folder);
}

QString FilesApp::renameTo(const QList<QUrl> &urls, const QStringList &next, QObject *folder)
{
    if (refuseApplicationItems(urls))
        return tr("Applications can’t be renamed here.");
    QStringList names;
    QStringList folders;
    for (const QUrl &url : urls) {
        names << url.fileName();
        folders << url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash).toString();
    }
    QString which;
    if (const RenameLogic::Problem problem = RenameLogic::check(names, next, folders, &which); problem != RenameLogic::Problem::None)
        return RenameBatch::textOf(problem, which);
    QList<int> changed;
    bool local = true;
    for (int i = 0; i < urls.size(); ++i) {
        if (next.at(i) == names.at(i))
            continue;
        changed << i;
        local = local && urls.at(i).isLocalFile();
    }
    if (changed.size() < 2 || !local) {
        // One item: the single rename (one KIO step). Items on a server: one KIO job each (no all-or-nothing there).
        // They go at once: one can't wait for the name another one still has.
        if (!local) {
            QSet<QString> held;
            for (int i : std::as_const(changed))
                held.insert(folders.at(i) + QLatin1Char('/') + names.at(i));
            for (int i : std::as_const(changed)) {
                if (held.contains(folders.at(i) + QLatin1Char('/') + next.at(i)))
                    return tr("The name “%1” is taken by another item being renamed. Rename them in two steps.").arg(FileLogic::displayName(next.at(i)));
            }
        }
        for (int i : std::as_const(changed))
            rename(urls.at(i), next.at(i), folder);
        return QString();
    }
    // Every target is looked at first: a name already taken on the disk refuses the whole command.
    // One listing per folder (audit F5), and the listing decides, not a lookup of the new name: on a file system that ignores
    // case (FAT, exFAT) "Photo.JPG" finds "photo.jpg" itself, and a case-only change is a rename in place (audit F19).
    QStringList fromPaths, toPaths;
    QList<QPair<QUrl, QUrl>> pairs;
    QHash<QUrl, FileLogic::NameIndex> indexes;
    // The names that become free: another item of the batch may take one (RenameLogic::inOrder).
    QSet<QString> freed;
    for (int i : std::as_const(changed))
        freed.insert(urls.at(i).toLocalFile());
    for (int i : std::as_const(changed)) {
        const QUrl parent = urls.at(i).adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
        const QUrl to = childUrl(parent, next.at(i));
        if (!freed.contains(to.toLocalFile()) && indexFor(indexes, parent).taken(next.at(i), names.at(i)))
            return tr("The name “%1” is already taken. Please choose a different name.").arg(FileLogic::displayName(next.at(i)));
        fromPaths << urls.at(i).toLocalFile();
        toPaths << to.toLocalFile();
        pairs.append({urls.at(i), to});
    }
    BatchOps::Steps steps;
    const QString own = QUuid::createUuid().toString(QUuid::Id128);
    const auto through = [&own](const QString &path, int number) {
        return QFileInfo(path).path() + QStringLiteral("/.grassfield-rename-%1-%2").arg(own).arg(number);
    };
    const auto ordered = RenameLogic::inOrder(fromPaths, toPaths, through);
    for (const auto &pair : ordered)
        steps.append({BatchOps::Step::Kind::Rename, pair.first, pair.second});
    // All renamed or none (a failure part-way puts back what was done), and one undo step.
    QList<QUrl> sources;
    for (const auto &pair : std::as_const(pairs))
        sources << pair.first;
    const QStringList pending = beginStyleMoves(sources);
    BatchOps::Failure failure;
    if (!BatchOps::apply(steps, &failure)) {
        // The folders that did move keep their look (as in a complete rename), and what stayed renamed is one undo step.
        QList<QPair<QUrl, QUrl>> kept;
        for (const auto &pair : std::as_const(pairs)) {
            for (const BatchOps::Step &step : std::as_const(failure.applied)) {
                if (step.from == pair.first.toLocalFile())
                    kept.append(pair);
            }
        }
        styleMovedAll(kept);
        endStyleMoves(pending);
        recordCustom(countText(tr("Rename 1 Item"), tr("Rename %n Items", "", int(failure.applied.size())), failure.applied.size()), failure.applied);
        return tr("“%1” couldn’t be renamed: %2.").arg(FileLogic::displayName(QFileInfo(failure.path).fileName()), QString::fromLocal8Bit(strerror(failure.error))) + QLatin1Char(' ') + rollbackNote(failure.applied);
    }
    styleMovedAll(pairs);
    endStyleMoves(pending);
    recordCustom(countText(tr("Rename 1 Item"), tr("Rename %n Items", "", int(changed.size())), changed.size()), steps);
    QPointer<QObject> target = folder;
    for (const auto &pair : std::as_const(pairs)) {
        if (auto *f = asFolder(target))
            f->expect(pair.second, false);
    }
    return QString();
}

bool FilesApp::isArchive(const QUrl &url) const
{
    return url.isLocalFile() && ArchiveLogic::isArchive(url.fileName());
}

QUrl FilesApp::itemOf(const QUrl &folder) const
{
    const QString archive = ArchiveFolder::archiveOf(folder);
    return !archive.isEmpty() && sameUrl(folder, ArchiveFolder::urlOf(archive)) ? QUrl::fromLocalFile(archive) : folder;
}

QUrl FilesApp::archiveFolder(const QUrl &url) const
{
    return isArchive(url) ? ArchiveFolder::urlOf(url.toLocalFile()) : QUrl();
}

void FilesApp::startArchiveJob(ArchiveJob *job, const QString &activity, QObject *folder)
{
    m_archiveJobs.append(job);
    m_activity = activity;
    m_activityPercent = -1;
    emit activityChanged();
    QPointer<QObject> target = folder;
    connect(job, &ArchiveJob::finished, this, [this, job, target](bool ok, const QString &error, const QString &result) {
        // A downloaded archive whose marks could not be copied onto every file: nothing was kept, and a sheet says why.
        if (!ok && job->unsafe())
            m_prompts->tell(error, tr("Files couldn’t keep the mark that says its contents came from the Internet on every file it holds, so nothing was expanded."));
        else if (!ok && !error.isEmpty())
            emit operationFailed(error);
        if (ok) {
            if (auto *f = asFolder(target))
                f->expect(QUrl::fromLocalFile(result), false);
        }
        m_archiveJobs.removeAll(job);
        job->deleteLater();
        archiveActivityEnded();
    });
    job->start();
}

void FilesApp::archiveActivityEnded()
{
    m_archiveJobs.removeIf([](const QPointer<ArchiveJob> &p) { return p.isNull(); });
    if (m_jobs.isEmpty() && m_archiveJobs.isEmpty()) {
        m_activity.clear();
        m_activityPercent = -1;
        emit activityChanged();
    }
}

QString FilesApp::compressible(const QList<QUrl> &urls, QString *dir, QStringList *names)
{
    for (const QUrl &url : urls) {
        if (!url.isLocalFile())
            return tr("Only items on this computer can be compressed.");
        const QFileInfo info(url.toLocalFile());
        if (names->isEmpty())
            *dir = info.absolutePath();
        else if (info.absolutePath() != *dir)
            return tr("Items of several folders can’t be compressed together.");
        *names << info.fileName();
    }
    return names->isEmpty() ? tr("Only items on this computer can be compressed.") : QString();
}

QString FilesApp::compressName(const QList<QUrl> &urls, const QString &format) const
{
    QString dir;
    QStringList names;
    if (!compressible(urls, &dir, &names).isEmpty())
        return {};
    const QString name = ArchiveLogic::compressName(names, [&dir](const QString &n) { return QFileInfo::exists(dir + QLatin1Char('/') + n); }, format);
    return name.chopped(ArchiveLogic::formatOf(format).size() + 1);
}

QString FilesApp::compressAs(const QList<QUrl> &urls, const QVariantMap &making, QObject *folder)
{
    QString dir;
    QStringList names;
    if (const QString why = compressible(urls, &dir, &names); !why.isEmpty())
        return why;
    ArchiveJob::Making m{ArchiveLogic::formatOf(making.value(QStringLiteral("format")).toString()), making.value(QStringLiteral("name")).toString().trimmed(),
                         making.value(QStringLiteral("password")).toString()};
    // "Holiday.zip" typed whole is "Holiday" in the zip format.
    const QString extension = QLatin1Char('.') + m.format;
    if (m.stem.size() > extension.size() && m.stem.endsWith(extension, Qt::CaseInsensitive))
        m.stem.chop(extension.size());
    const QString name = m.stem + extension;
    if (m.stem.isEmpty() || !FileLogic::isValidFileName(name))
        return tr("“%1” can’t be the name of a file.").arg(FileLogic::displayName(name));
    if (QFileInfo::exists(dir + QLatin1Char('/') + name))
        return tr("“%1” is already here: choose another name.").arg(FileLogic::displayName(name));
    if (!m.password.isEmpty() && !ArchiveLogic::passwordFits(m.password))
        return tr("This password can’t be used: it is too long, or holds a character no one can type.");
    if (refuseApplicationItems(urls))
        return {};
    auto *job = ArchiveJob::compress(QStandardPaths::findExecutable(QStringLiteral("bsdtar")), dir, names, this, m);
    startArchiveJob(job, tr("Compressing “%1”…").arg(FileLogic::displayName(job->subject())), folder);
    return {};
}

void FilesApp::compress(const QList<QUrl> &urls, QObject *folder)
{
    if (urls.isEmpty() || refuseApplicationItems(urls))
        return;
    QString dir;
    QStringList names;
    if (const QString why = compressible(urls, &dir, &names); !why.isEmpty()) {
        emit operationFailed(why);
        return;
    }
    auto *job = ArchiveJob::compress(QStandardPaths::findExecutable(QStringLiteral("bsdtar")), dir, names, this);
    startArchiveJob(job, tr("Compressing “%1”…").arg(FileLogic::displayName(job->subject())), folder);
}

void FilesApp::expand(const QUrl &archive, QObject *folder)
{
    if (refuseApplicationItems({archive}))
        return;
    if (!isArchive(archive) || !QFileInfo(archive.toLocalFile()).isFile()) {
        emit operationFailed(tr("Only archives on this computer can be expanded."));
        return;
    }
    auto *job = ArchiveJob::expand(QStandardPaths::findExecutable(QStringLiteral("bsdtar")), archive.toLocalFile(), this);
    connect(job, &ArchiveJob::passwordNeeded, this, [this, job](bool wrong) {
        m_prompts->ask({{QStringLiteral("kind"), QStringLiteral("password")}, {QStringLiteral("name"), FileLogic::displayName(job->subject())}, {QStringLiteral("wrong"), wrong}}, job,
                       [job](const QVariantMap &reply) {
                           if (reply.value(QStringLiteral("button")).toString() == QLatin1String("give"))
                               job->givePassword(reply.value(QStringLiteral("password")).toString());
                           else
                               job->cancel();
                       });
    });
    startArchiveJob(job, tr("Expanding “%1”…").arg(FileLogic::displayName(job->subject())), folder);
}

void FilesApp::cancelArchives()
{
    const auto jobs = m_archiveJobs;
    for (const QPointer<ArchiveJob> &job : jobs) {
        if (job)
            job->cancel();
    }
}

namespace
{
QString userName(uid_t uid)
{
    const passwd *pw = getpwuid(uid);
    return pw ? QString::fromLocal8Bit(pw->pw_name) : QString::number(uid);
}

QString groupName(gid_t gid)
{
    const group *gr = getgrgid(gid);
    return gr ? QString::fromLocal8Bit(gr->gr_name) : QString::number(gid);
}

// The groups the user belongs to (by name), the item's group first when it is one of them.
QStringList userGroups()
{
    QStringList out;
    const int n = getgroups(0, nullptr);
    std::vector<gid_t> ids(std::max(n, 0));
    if (n > 0 && getgroups(n, ids.data()) == n) {
        for (gid_t id : ids)
            out << groupName(id);
    }
    const QString primary = groupName(getegid());
    if (!out.contains(primary))
        out.prepend(primary);
    out.removeDuplicates();
    return out;
}

bool systemPath(const QString &path)
{
    for (const char *root : {"/proc", "/sys", "/dev"}) {
        const QString r = QString::fromLatin1(root);
        if (path == r || path.startsWith(r + QLatin1Char('/')))
            return true;
    }
    return false;
}

// The item pinned (O_PATH | O_NOFOLLOW): -1 when it is gone, a link, or no folder or regular file.
int pinItem(const QString &path, struct stat *st)
{
    const int fd = ::open(QFile::encodeName(path).constData(), O_PATH | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0)
        return -1;
    if (::fstat(fd, st) != 0 || !(S_ISDIR(st->st_mode) || S_ISREG(st->st_mode))) {
        ::close(fd);
        return -1;
    }
    return fd;
}

QByteArray procName(int fd)
{
    return QByteArrayLiteral("/proc/self/fd/") + QByteArray::number(fd);
}

// "Apply to enclosed items" (audit F20), on a worker: every item under the folder pinned as `pathFd` (O_PATH) gets
// PermissionLogic::recursiveMode, the deepest first and each folder's own mode last, so a folder whose owner loses read or
// execute is entered before it changes (chmod -R changed the top folder first and could not go on). Everything goes by
// descriptor: each entry is pinned (O_PATH | O_NOFOLLOW) where its folder was read, a link is neither followed nor changed, a
// folder is opened through its pin; another user's item is left as it is (and reported). A folder that the owner may not
// read or enter is given u+rx for the walk. False when something could not be changed.
struct EnclosedAccess {
    PermissionLogic::Access owner;
    PermissionLogic::Access group;
    PermissionLogic::Access others;
};
constexpr int kMaxEnclosedDepth = 200; // two descriptors per level

bool applyEnclosed(int pathFd, const struct stat &st, const EnclosedAccess &access, int depth)
{
    bool complete = true;
    const unsigned mode = st.st_mode & 07777;
    const QByteArray self = procName(pathFd);
    if ((mode & (S_IRUSR | S_IXUSR)) != (S_IRUSR | S_IXUSR) && ::chmod(self.constData(), mode | S_IRUSR | S_IXUSR) != 0)
        complete = false;
    const int fd = depth < kMaxEnclosedDepth ? ::open(self.constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC) : -1;
    DIR *dir = fd >= 0 ? ::fdopendir(fd) : nullptr;
    if (!dir) {
        if (fd >= 0)
            ::close(fd);
        complete = false;
    }
    while (dir) {
        errno = 0;
        const struct dirent *entry = ::readdir(dir);
        if (!entry) {
            if (errno != 0)
                complete = false;
            break;
        }
        if (qstrcmp(entry->d_name, ".") == 0 || qstrcmp(entry->d_name, "..") == 0)
            continue;
        if (Workers::stopping()) {
            complete = false;
            break;
        }
        const int child = ::openat(::dirfd(dir), entry->d_name, O_PATH | O_NOFOLLOW | O_CLOEXEC);
        struct stat cst{};
        if (child < 0 || ::fstat(child, &cst) != 0) {
            if (child >= 0)
                ::close(child);
            complete = false;
            continue;
        }
        if (S_ISLNK(cst.st_mode)) {
            ::close(child);
            continue;
        }
        if (cst.st_uid != geteuid()) {
            complete = false;
        } else if (S_ISDIR(cst.st_mode)) {
            complete = applyEnclosed(child, cst, access, depth + 1) && complete;
        } else {
            const unsigned next = PermissionLogic::recursiveMode(cst.st_mode & 07777, false, access.owner, access.group, access.others);
            if (next != (cst.st_mode & 07777u) && ::chmod(procName(child).constData(), next) != 0)
                complete = false;
        }
        ::close(child);
    }
    if (dir)
        ::closedir(dir);
    const unsigned next = PermissionLogic::recursiveMode(mode, true, access.owner, access.group, access.others);
    if (::chmod(self.constData(), next) != 0)
        complete = false;
    return complete;
}
} // namespace

namespace
{
// Why the permissions of the item can't be changed here (`st` from lstat).
SharedLogic::Refusal refusalOf(const QString &path, const struct stat &st)
{
    using SharedLogic::Refusal;
    if (S_ISLNK(st.st_mode))
        return Refusal::Link;
    if (systemPath(path))
        return Refusal::System;
    if (!S_ISDIR(st.st_mode) && !S_ISREG(st.st_mode))
        return Refusal::Special;
    return st.st_uid != geteuid() ? Refusal::NotOwned : Refusal::None;
}

QString refusalText(SharedLogic::Refusal refusal)
{
    switch (refusal) {
    case SharedLogic::Refusal::None:
        break;
    case SharedLogic::Refusal::Gone:
        return FilesApp::tr("Some of these items are no longer there.");
    case SharedLogic::Refusal::Link:
        return FilesApp::tr("A link keeps its own permissions: change the original item’s.");
    case SharedLogic::Refusal::System:
        return FilesApp::tr("System items can’t be changed here.");
    case SharedLogic::Refusal::Special:
        return FilesApp::tr("Only files and folders can be changed here.");
    case SharedLogic::Refusal::NotOwned:
        return FilesApp::tr("You can only change the permissions of items you own.");
    }
    return QString();
}
} // namespace

// What the card can offer, by the item's name alone: the sheet looks at the item itself.
static bool mayTake(const QString &path)
{
    if (OwnershipChange::asker().isEmpty())
        return false;
    const Ownership::Account me = Ownership::account();
    const QByteArray clean = QFile::encodeName(QDir::cleanPath(path));
    return me.uid != 0 && (Ownership::inPlace(clean, me.home) || Ownership::inPlace(clean, QFile::encodeName(QDir::homePath())));
}

QVariantMap FilesApp::permissionsOf(const QUrl &url) const
{
    if (!url.isLocalFile())
        return {{QStringLiteral("valid"), false}};
    const QString path = url.toLocalFile();
    struct stat st{};
    if (::lstat(QFile::encodeName(path).constData(), &st) != 0)
        return {{QStringLiteral("valid"), false}};
    const unsigned mode = st.st_mode & 07777;
    const bool isDir = S_ISDIR(st.st_mode);
    const SharedLogic::Refusal refusal = refusalOf(path, st);
    const QString reason = refusalText(refusal);
    QVariantList access;
    for (int who = 0; who < 3; ++who)
        access << int(PermissionLogic::accessOf(mode, PermissionLogic::Who(who)));
    return {{QStringLiteral("valid"), true},
            {QStringLiteral("mode"), int(mode)},
            {QStringLiteral("modeText"), PermissionLogic::modeText(mode)},
            {QStringLiteral("owner"), userName(st.st_uid)},
            {QStringLiteral("group"), groupName(st.st_gid)},
            {QStringLiteral("ownedByMe"), st.st_uid == geteuid()},
            {QStringLiteral("readable"), QFileInfo(path).isReadable()},
            {QStringLiteral("writable"), QFileInfo(path).isWritable()},
            {QStringLiteral("isDir"), isDir},
            {QStringLiteral("editable"), reason.isEmpty()},
            {QStringLiteral("reason"), reason},
            {QStringLiteral("takeable"), refusal == SharedLogic::Refusal::NotOwned && mayTake(path)},
            {QStringLiteral("groups"), reason.isEmpty() ? userGroups() : QStringList()},
            {QStringLiteral("access"), access}};
}

QObject *FilesApp::takeOwnership(const QUrl &url)
{
    const auto changes = findChildren<OwnershipChange *>(Qt::FindDirectChildrenOnly);
    for (const OwnershipChange *other : changes) {
        if (other->phase() == QLatin1String("asking"))
            return nullptr;
    }
    auto *change = new OwnershipChange(url, this);
    connect(change, &OwnershipChange::ended, this, [this, url, change](const QString &trouble) {
        if (!trouble.isEmpty() && !change->heard())
            emit operationFailed(trouble);
        org::kde::KDirNotify::emitFilesChanged({url});
        emit permissionsChanged(url);
    });
    return change;
}

void FilesApp::lookForOthers(const QUrl &url)
{
    const QString path = url.toLocalFile();
    if (!url.isLocalFile() || !mayTake(path))
        return;
    auto found = std::make_shared<bool>(false);
    Workers::run(
        this, [found, path] { *found = Ownership::othersIn(QFile::encodeName(path), ::geteuid()); }, [this, found, url] { emit othersFound(url, *found); });
}

void FilesApp::setAccess(const QUrl &url, int who, int access)
{
    if (refuseApplicationItems({url}))
        return;
    if (!permissionsOf(url).value(QStringLiteral("editable")).toBool() || who < 0 || who > 2 || access < 0 || access > 3)
        return;
    struct stat st{};
    const int fd = pinItem(url.toLocalFile(), &st);
    if (fd < 0 || st.st_uid != geteuid()) {
        if (fd >= 0)
            ::close(fd);
        emit operationFailed(tr("The permissions of “%1” couldn’t be changed.").arg(FileLogic::displayName(url.fileName())));
        emit permissionsChanged(url);
        return;
    }
    const unsigned mode = PermissionLogic::withAccess(st.st_mode & 07777, PermissionLogic::Who(who), PermissionLogic::Access(access), S_ISDIR(st.st_mode));
    const int rc = ::chmod(procName(fd).constData(), mode);
    const int error = errno;
    ::close(fd);
    if (rc != 0)
        emit operationFailed(tr("The permissions of “%1” couldn’t be changed: %2").arg(FileLogic::displayName(url.fileName()), QString::fromLocal8Bit(strerror(error))));
    org::kde::KDirNotify::emitFilesChanged({url});
    emit permissionsChanged(url);
}

void FilesApp::setGroup(const QUrl &url, const QString &groupNameText)
{
    if (refuseApplicationItems({url}))
        return;
    if (!permissionsOf(url).value(QStringLiteral("editable")).toBool() || !userGroups().contains(groupNameText))
        return;
    const group *gr = getgrnam(QFile::encodeName(groupNameText).constData());
    if (!gr)
        return;
    const gid_t gid = gr->gr_gid;
    struct stat st{};
    const int fd = pinItem(url.toLocalFile(), &st);
    if (fd < 0 || st.st_uid != geteuid()) {
        if (fd >= 0)
            ::close(fd);
        emit permissionsChanged(url);
        return;
    }
    // The owner stays (-1); a user may give their item to a group they belong to.
    const int rc = ::chown(procName(fd).constData(), uid_t(-1), gid);
    const int error = errno;
    ::close(fd);
    if (rc != 0)
        emit operationFailed(tr("The group of “%1” couldn’t be changed: %2").arg(FileLogic::displayName(url.fileName()), QString::fromLocal8Bit(strerror(error))));
    org::kde::KDirNotify::emitFilesChanged({url});
    emit permissionsChanged(url);
}

int FilesApp::readShared(const QList<QUrl> &urls)
{
    const int request = ++m_sharedRequest;
    struct Read {
        QList<SharedLogic::ItemAccess> access;
        QList<QStringList> tags;
        // The first item that can't carry tags, and why.
        QUrl untaggable;
        TagStore::Support support = TagStore::Support::Supported;
    };
    auto read = std::make_shared<Read>();
    const bool local = !urls.isEmpty() && std::all_of(urls.cbegin(), urls.cend(), [](const QUrl &u) { return u.isLocalFile(); });
    Workers::run(
        this,
        [urls, local, read] {
            if (!local)
                return;
            for (const QUrl &url : urls) {
                if (Workers::stopping())
                    return;
                const QString path = url.toLocalFile();
                struct stat st{};
                SharedLogic::ItemAccess access;
                if (::lstat(QFile::encodeName(path).constData(), &st) != 0)
                    access.refusal = SharedLogic::Refusal::Gone;
                else
                    access = {st.st_uid, st.st_gid, unsigned(st.st_mode & 07777), refusalOf(path, st)};
                read->access.append(access);
                const TagStore::Info tags = TagStore::probe(path);
                read->tags.append(tags.tags);
                if (tags.support != TagStore::Support::Supported && read->support == TagStore::Support::Supported) {
                    read->support = tags.support;
                    read->untaggable = url;
                }
            }
        },
        [this, urls, local, read, request] {
            QVariantMap out{{QStringLiteral("local"), local}};
            if (local) {
                const SharedLogic::CommonAccess common = SharedLogic::commonAccess(read->access);
                QVariantList access;
                for (const auto &a : common.access)
                    access << (a ? int(*a) : -1);
                const QString reason = refusalText(common.refusal);
                out[QStringLiteral("owner")] = common.owner ? userName(*common.owner) : QString();
                out[QStringLiteral("ownedByMe")] = common.owner && *common.owner == geteuid();
                out[QStringLiteral("group")] = common.group ? groupName(*common.group) : QString();
                out[QStringLiteral("access")] = access;
                out[QStringLiteral("editable")] = reason.isEmpty();
                out[QStringLiteral("reason")] = reason;
                out[QStringLiteral("groups")] = reason.isEmpty() ? userGroups() : QStringList();
                QVariantList states;
                for (int state : TagLogic::colorStates(read->tags))
                    states << state;
                const SharedLogic::CommonTags tags = SharedLogic::commonTags(read->tags);
                out[QStringLiteral("tagStates")] = states;
                out[QStringLiteral("tags")] = tags.all;
                out[QStringLiteral("someTags")] = tags.some;
            }
            // Items in the Trash or on a server have their own sentence.
            QString tagsWhy;
            for (int i = 0; tagsWhy.isEmpty() && !local && i < urls.size(); i++)
                tagsWhy = schemeReason(urls.at(i));
            out[QStringLiteral("tagsReason")] = local ? tagsReason(read->untaggable, read->support) : tagsWhy;
            emit sharedRead(request, out);
        });
    return request;
}

void FilesApp::changeOwned(const QList<QUrl> &urls, std::function<bool(int fd, const struct stat &st)> change)
{
    if (refuseApplicationItems(urls))
        return;
    auto failed = std::make_shared<int>(0);
    Workers::run(
        this,
        [urls, change = std::move(change), failed] {
            for (const QUrl &url : urls) {
                if (Workers::stopping())
                    return;
                struct stat st{};
                const QString path = url.toLocalFile();
                const int fd = url.isLocalFile() && !systemPath(path) ? pinItem(path, &st) : -1;
                if (fd < 0 || st.st_uid != geteuid() || !change(fd, st))
                    ++*failed;
                if (fd >= 0)
                    ::close(fd);
            }
        },
        [this, urls, failed] {
            if (*failed > 0)
                emit operationFailed(tr("The permissions of %n items couldn’t be changed.", "", *failed));
            org::kde::KDirNotify::emitFilesChanged(urls);
            for (const QUrl &url : urls)
                emit permissionsChanged(url);
        });
}

void FilesApp::setSharedAccess(const QList<QUrl> &urls, int who, int access)
{
    if (who < 0 || who > 2 || access < 0 || access > 3)
        return;
    changeOwned(urls, [who, access](int fd, const struct stat &st) {
        const unsigned mode = PermissionLogic::withAccess(st.st_mode & 07777, PermissionLogic::Who(who), PermissionLogic::Access(access), S_ISDIR(st.st_mode));
        return ::chmod(procName(fd).constData(), mode) == 0;
    });
}

void FilesApp::setSharedGroup(const QList<QUrl> &urls, const QString &group)
{
    const struct group *gr = userGroups().contains(group) ? getgrnam(QFile::encodeName(group).constData()) : nullptr;
    if (!gr)
        return;
    // The owner stays (-1); a user may give their items to a group they belong to.
    changeOwned(urls, [gid = gr->gr_gid](int fd, const struct stat &) { return ::chown(procName(fd).constData(), uid_t(-1), gid) == 0; });
}

void FilesApp::applyToEnclosed(const QUrl &url)
{
    if (refuseApplicationItems({url}))
        return;
    const QVariantMap p = permissionsOf(url);
    if (!p.value(QStringLiteral("editable")).toBool() || !p.value(QStringLiteral("isDir")).toBool())
        return;
    const QVariantList access = p.value(QStringLiteral("access")).toList();
    const EnclosedAccess wanted{PermissionLogic::Access(access.value(0).toInt()), PermissionLogic::Access(access.value(1).toInt()),
                                PermissionLogic::Access(access.value(2).toInt())};
    // On a worker (a large folder takes a while), by descriptor from the folder pinned here: permissionsOf checked it is the
    // user's own folder and no link. The user's own items only: items of others are left and reported.
    struct stat st{};
    const int fd = pinItem(url.toLocalFile(), &st);
    if (fd < 0 || !S_ISDIR(st.st_mode) || st.st_uid != geteuid()) {
        if (fd >= 0)
            ::close(fd);
        return;
    }
    auto complete = std::make_shared<bool>(false);
    Workers::run(
        this,
        [fd, st, wanted, complete] {
            *complete = applyEnclosed(fd, st, wanted, 0);
            ::close(fd);
        },
        [this, url, complete] {
            if (!*complete)
                emit operationFailed(tr("Some items in “%1” weren’t changed: they belong to someone else or can’t be changed.").arg(FileLogic::displayName(url.fileName())));
            org::kde::KDirNotify::emitFilesChanged({url});
            emit permissionsChanged(url);
        });
}

void FilesApp::setProgressDelayForTests(int ms)
{
    m_progressTimer.setInterval(ms > 0 ? ms : kProgressDelayMs);
}

void FilesApp::publishJobs()
{
    QHash<QString, grassfield::apps::OngoingActivity> activities;
    QVariantList list;
    QList<JobProgress> rows = m_progress.values();
    // The copies and moves in their order, then what else runs, the oldest first.
    std::sort(rows.begin(), rows.end(), [this](const JobProgress &a, const JobProgress &b) {
        const qsizetype pa = m_transfers.place(a.id), pb = m_transfers.place(b.id);
        if (pa >= 0 && pb >= 0)
            return pa < pb;
        return (pa >= 0) != (pb >= 0) ? pa >= 0 : a.id < b.id;
    });
    for (const JobProgress &p : std::as_const(rows)) {
        // Finder-Copy: "Copying “name” to “Desktop”", then "41.9 MB of 111.6 MB – About 10 seconds".
        QString title = FileLogic::copyTitle(p.verb, p.item, p.count, p.destination);
        if (title.isEmpty())
            title = p.activity;
        const bool transfer = m_transfers.contains(p.id);
        const auto state = transfer ? m_transfers.state(p.id) : TransferQueue::State::Running;
        const bool runs = state == TransferQueue::State::Running;
        const QString detail = !p.detail.isEmpty()                     ? p.detail
                               : runs                                  ? FileLogic::copyDetail(p.processed, p.total, p.speed, p.percent)
                               : state == TransferQueue::State::Paused ? FileLogic::pausedDetail(p.processed, p.total)
                                                                       : tr("Waiting for its turn");
        // One that does not run shows no sweep: nothing goes on.
        const int percent = runs ? FileLogic::copyPercent(p.processed, p.total, p.percent) : qMax(0, FileLogic::copyPercent(p.processed, p.total, p.percent));
        list.append(QVariantMap{{QStringLiteral("id"), int(p.id)},
                                {QStringLiteral("title"), title},
                                {QStringLiteral("detail"), detail},
                                {QStringLiteral("percent"), percent},
                                {QStringLiteral("transfer"), transfer},
                                {QStringLiteral("state"), runs ? QStringLiteral("running") : state == TransferQueue::State::Paused ? QStringLiteral("paused") : QStringLiteral("waiting")}});
        // The same row as an ongoing activity (ADR-0052): the bar sweeps while the job tells no amount.
        grassfield::apps::OngoingActivity a;
        a.kind = QStringLiteral("transfer");
        a.title = title;
        a.subtitle = detail;
        a.progress = percent >= 0 ? qBound(0, percent, 100) / 100.0 : -1;
        a.actions = {{QStringLiteral("stop"), tr("Stop")}};
        if (transfer)
            a.actions.append(runs ? grassfield::apps::OngoingButton{QStringLiteral("pause"), tr("Pause")}
                                  : grassfield::apps::OngoingButton{QStringLiteral("resume"), state == TransferQueue::State::Paused ? tr("Resume") : tr("Start Now")});
        activities.insert(QStringLiteral("copy-%1").arg(p.id), a);
    }
    if (m_ongoing)
        m_ongoing->sync(activities);
    if (list == m_jobList)
        return;
    m_jobList = list;
    emit jobsChanged();
}

void FilesApp::cancelJob(int id)
{
    for (auto it = m_progress.cbegin(); it != m_progress.cend(); ++it) {
        if (int(it->id) == id) {
            // A stopped job reports ERR_USER_CANCELED, which track() never shows as an error.
            it.key()->kill(KJob::EmitResult);
            return;
        }
    }
}

void FilesApp::enqueueTransfer(KJob *job)
{
    const auto it = m_progress.constFind(job);
    if (it == m_progress.cend())
        return;
    m_transfers.add(it->id);
    applyTransfers();
}

void FilesApp::applyTransfers()
{
    const auto jobs = m_progress.keys();
    // What stops first, so that no two run together for a moment.
    for (const bool stop : {true, false}) {
        for (KJob *job : jobs) {
            const quint64 id = m_progress.value(job).id;
            if (!m_transfers.contains(id))
                continue;
            const bool runs = m_transfers.state(id) == TransferQueue::State::Running;
            if (stop && !runs && !job->isSuspended())
                job->suspend();
            else if (!stop && runs && job->isSuspended())
                job->resume();
        }
    }
    publishJobs();
}

void FilesApp::pauseJob(int id)
{
    m_transfers.pause(quint64(id));
    applyTransfers();
}

void FilesApp::resumeJob(int id)
{
    m_transfers.resume(quint64(id));
    applyTransfers();
}

void FilesApp::moveJobUp(int id)
{
    m_transfers.moveUp(quint64(id));
    applyTransfers();
}

void FilesApp::resumeJobs()
{
    m_transfers.resumeAll();
    applyTransfers();
}

void FilesApp::setOneTransferAtATime(bool on)
{
    if (on == m_transfers.oneAtATime())
        return;
    m_settings.setValue(QStringLiteral("transfers/oneAtATime"), on);
    m_transfers.setOneAtATime(on);
    emit prefsChanged();
    applyTransfers();
}

void FilesApp::moveHere(const QUrl &destination, QObject *folder)
{
    if (refuseApplicationItems({destination}))
        return;
    const QList<QUrl> urls = KioDialogs::pastableItems(QGuiApplication::clipboard()->mimeData());
    if (urls.isEmpty() || refuseApplicationItems(urls))
        return;
    const QUrl dest = destination.adjusted(QUrl::StripTrailingSlash);
    const QList<QUrl> sources = goingInto(dest, urls);
    if (sources.isEmpty())
        return;
    QPointer<QObject> target = folder;
    withDestination(this, dest, sources, false, [this, sources, dest, target](const DestinationFacts &facts) {
        if (!refuseTwin(this, facts.names, sources))
            startMoveHere(sources, dest, target);
    });
}

void FilesApp::transfer(const QList<QUrl> &urls, const QUrl &destination, QObject *folder, bool move)
{
    if (urls.isEmpty() || refuseApplicationItems({destination}) || refuseApplicationItems(urls))
        return;
    const QUrl dest = destination.adjusted(QUrl::StripTrailingSlash);
    const auto isThere = [&dest](const QUrl &u) { return u.adjusted(QUrl::StripTrailingSlash).adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) == dest; };
    if (std::all_of(urls.cbegin(), urls.cend(), isThere)) {
        emit operationFailed(urls.size() == 1 ? tr("“%1” is already in that folder.").arg(FileLogic::displayName(urls.constFirst().adjusted(QUrl::StripTrailingSlash).fileName()))
                                              : tr("These items are already in that folder."));
        return;
    }
    const QList<QUrl> sources = goingInto(dest, urls);
    if (sources.isEmpty())
        return;
    QPointer<QObject> target = folder;
    withDestination(this, dest, sources, false, [this, sources, dest, target, move](const DestinationFacts &facts) {
        if (refuseTwin(this, facts.names, sources))
            return;
        if (move)
            startMoveHere(sources, dest, target);
        else
            startPaste(sources, false, dest, target);
    });
}

QList<QUrl> FilesApp::goingInto(const QUrl &dest, const QList<QUrl> &urls)
{
    // The checks of a drop (drop()): nothing goes into itself, and an item already in this folder stays (KIO raised a
    // conflict sheet for a move onto itself).
    QList<QUrl> sources;
    for (const QUrl &u : urls) {
        const QUrl clean = u.adjusted(QUrl::StripTrailingSlash);
        if (clean == dest || clean.isParentOf(dest)) {
            emit operationFailed(tr("“%1” can’t be moved or copied into itself.").arg(FileLogic::displayName(clean.fileName())));
            return {};
        }
        if (clean.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) != dest)
            sources << clean;
    }
    return sources;
}

void FilesApp::startMoveHere(const QList<QUrl> &sources, const QUrl &dest, const QPointer<QObject> &target)
{
    KIO::CopyJob *job = KIO::move(sources, dest, KIO::HideProgressInfo);
    attachDelegate(job);
    KIO::FileUndoManager::self()->recordCopyJob(job);
    track(job, countText(tr("Moving 1 item…"), tr("Moving %n items…", "", int(sources.size())), sources.size()), tr("Moving"), sources, dest);
    enqueueTransfer(job);
    // The folders' looks follow them to where the job really put them, as after a drop.
    auto done = std::make_shared<QList<QPair<QUrl, QUrl>>>();
    connect(job, &KIO::CopyJob::copyingDone, this, [target, done](KIO::Job *, const QUrl &from, const QUrl &to, const QDateTime &, bool directory, bool renamed) {
        if (directory || renamed)
            done->append({from, to});
        if (auto *f = asFolder(target))
            f->expect(to, false);
    });
    const QStringList pending = beginStyleMoves(sources);
    connect(job, &KJob::result, this, [this, done, pending] {
        QList<QPair<QUrl, QUrl>> pairs;
        for (const auto &pair : *done)
            pairs.append({pair.first, pair.second});
        styleMovedAll(pairs);
        endStyleMoves(pending);
    });
}

QString FilesApp::mimeTypeOf(const QUrl &url) const
{
    return QMimeDatabase().mimeTypeForUrl(url).name();
}

QString FilesApp::defaultApplication(const QString &mimeType) const
{
    const auto chosen = m_chosenDefaults.constFind(mimeType);
    if (chosen != m_chosenDefaults.constEnd() && !chosen->second.hasExpired())
        return chosen->first;
    const KService::Ptr service = KApplicationTrader::preferredService(mimeType);
    return service ? service->storageId() : QString();
}

bool FilesApp::setDefaultApplication(const QString &mimeType, const QString &storageId)
{
    const KService::Ptr service = KService::serviceByStorageId(storageId);
    if (!service || mimeType.isEmpty() || !QMimeDatabase().mimeTypeForName(mimeType).isValid())
        return false;
    if (DefaultApps::grassfieldDesktop(qEnvironmentVariable("XDG_CURRENT_DESKTOP"))) {
        // The Grassfield session's own list (decision F-19), read and rewritten whole by the session's one writer, shared with
        // Settings > Desktop & Dock > Default Apps (DefaultApps::writeSessionDefaults), which never writes through a link.
        const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
        if (dir.isEmpty() || !DefaultApps::writeSessionDefaults(dir + QLatin1Char('/') + QLatin1String(DefaultApps::kListName), {mimeType}, service->storageId()))
            return false;
    } else {
        // The user's mimeapps.list (XDG): the Finder's Change All… for every document of this type.
        KApplicationTrader::setPreferredService(mimeType, service);
    }
    m_chosenDefaults.insert(mimeType, {service->storageId(), QDeadlineTimer(5000)});
    return true;
}

void FilesApp::chooseDefaultApplication(const QUrl &url, const QJSValue &callback)
{
    QJSValue cb = callback;
    if (url.scheme() == QLatin1String("grassfield-app") || ApplicationsLogic::isLocationUrl(url) || !cb.isCallable())
        return;
    // The Choose Application panel (Recommended or All Applications, as Open With > Other…): any application can be the
    // document type's default, whether its desktop file lists the type or not.
    m_prompts->applications()->ask({url}, mimeTypeOf(url), nullptr, [cb](const QString &id) mutable {
        const KService::Ptr service = id.isEmpty() ? KService::Ptr() : KService::serviceByStorageId(id + QLatin1String(".desktop"));
        if (service)
            cb.call({QJSValue(service->storageId()), QJSValue(service->name())});
    });
}

void FilesApp::alwaysOpenWith(const QString &storageId, const QList<QUrl> &urls)
{
    const KService::Ptr service = KService::serviceByStorageId(storageId);
    if (!service) {
        emit operationFailed(tr("The application is no longer installed."));
        return;
    }
    QSet<QString> types;
    QMimeDatabase db;
    for (const QUrl &u : urls) {
        const QString type = (u.isLocalFile() ? db.mimeTypeForFile(u.toLocalFile()) : db.mimeTypeForUrl(u)).name();
        if (!types.contains(type) && service->hasMimeType(type)) {
            types.insert(type);
            if (!setDefaultApplication(type, storageId))
                emit operationFailed(tr("The default application couldn’t be changed."));
        }
    }
    openWith(storageId, urls);
}

void FilesApp::makeFolder(const QUrl &directory, const QString &name, const QJSValue &callback)
{
    QJSValue cb = callback;
    auto answer = [cb](const QUrl &url, const QString &error) mutable {
        if (cb.isCallable())
            cb.call({QJSValue(url.toString()), QJSValue(error)});
    };
    if (!FileLogic::isValidFileName(name)) {
        answer({}, tr("The name “%1” can’t be used. Names can’t be empty, “.” or “..”, contain “/”, or be longer than 255 bytes.").arg(FileLogic::displayName(name)));
        return;
    }
    // No look at the folder first: the panels never read the disk on the GUI thread (a hung mount would stall every panel,
    // ADR-0035 4b-11); KIO's mkdir says when the name is taken.
    const QUrl url = childUrl(directory, name);
    KIO::MkdirJob *job = KIO::mkdir(url);
    attachDelegate(job);
    connect(job, &KJob::result, this, [this, job, url, name, answer]() mutable {
        if (job->error() == KIO::ERR_DIR_ALREADY_EXIST || job->error() == KIO::ERR_FILE_ALREADY_EXIST) {
            answer({}, tr("The name “%1” is already taken. Please choose a different name.").arg(FileLogic::displayName(name)));
            return;
        }
        if (job->error()) {
            answer({}, job->errorString());
            return;
        }
        if (url.isLocalFile())
            m_folderStyles.dropEntry(url.toLocalFile());
        answer(url, {});
    });
}

QString FilesApp::renameUnavailable(const QUrl &url) const
{
    if (url.scheme() == QLatin1String("trash"))
        return tr("Items in the Trash can’t be renamed.");
    const QUrl folder = url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
    return !url.isLocalFile() || QFileInfo(folder.toLocalFile()).isWritable() ? QString() : tr("Items of a read-only folder can’t be renamed.");
}

QVariantMap FilesApp::infoAfterMove(const QVariantMap &info, const QList<QUrl> &from, const QList<QUrl> &to) const
{
    const QUrl url = info.value(QStringLiteral("url")).toUrl();
    QUrl now;
    for (qsizetype i = 0; i < qMin(from.size(), to.size()); ++i) {
        if (url.matches(from.at(i), QUrl::StripTrailingSlash)) {
            now = to.at(i);
            break;
        }
        // A folder above it; the item itself may still be named further on.
        if (now.isEmpty() && from.at(i).isParentOf(url)) {
            now = to.at(i);
            const QString above = from.at(i).adjusted(QUrl::StripTrailingSlash).path();
            now.setPath(now.adjusted(QUrl::StripTrailingSlash).path() + url.path().mid(above.size()));
        }
    }
    if (now.isEmpty())
        return {};
    QVariantMap moved = info;
    moved[QStringLiteral("url")] = now;
    // A place has a title of its own ("Home"), which is not its name on the disk.
    if (info.value(QStringLiteral("name")).toString() == url.fileName())
        moved[QStringLiteral("name")] = now.fileName();
    moved[QStringLiteral("where")] = FileLogic::placeOf(now);
    return moved;
}

void FilesApp::rename(const QUrl &url, const QString &newName, QObject *folder, const QJSValue &done)
{
    if (refuseApplicationItems({url}))
        return;
    const auto tell = [this, done](const QString &sentence) {
        QJSValue answer = done;
        if (answer.isCallable())
            answer.call({QJSValue(sentence)});
        else if (!sentence.isEmpty())
            emit operationFailed(sentence);
    };
    if (newName == url.fileName()) {
        tell(QString());
        return;
    }
    if (!FileLogic::isValidFileName(newName)) {
        tell(tr("The name “%1” can’t be used. Names can’t be empty, “.” or “..”, contain “/”, or be longer than 255 bytes.").arg(FileLogic::displayName(newName)));
        return;
    }
    const QUrl destination = childUrl(url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash), newName);
    // A case-only change on a case-sensitive filesystem is a different name and fine.
    const QUrl parent = url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
    if ((localExists(destination) && QFileInfo(destination.toLocalFile()).canonicalFilePath() != QFileInfo(url.toLocalFile()).canonicalFilePath())
        || folderIndex(parent).taken(newName, url.fileName())) {
        tell(tr("The name “%1” is already taken. Please choose a different name.").arg(FileLogic::displayName(newName)));
        return;
    }
    // KIO::moveAs (a CopyJob) rather than KIO::rename: FileUndoManager records CopyJob operations only.
    KIO::CopyJob *job = KIO::moveAs(url, destination, KIO::HideProgressInfo);
    attachDelegate(job);
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Rename, {url}, destination, job);
    QPointer<QObject> target = folder;
    const QStringList pending = beginStyleMoves({url});
    connect(job, &KJob::result, this, [this, job, url, destination, target, pending, tell] {
        if (job->error()) {
            endStyleMoves(pending);
            tell(job->error() != KIO::ERR_USER_CANCELED ? job->errorString() : QString());
            return;
        }
        styleMoved(url, destination);
        endStyleMoves(pending);
        if (auto *f = asFolder(target))
            f->expect(destination, false);
        tell(QString());
    });
}

QVariantMap FilesApp::extensionChange(const QUrl &url, const QString &newName) const
{
    const auto change = FileLogic::extensionChange(url.fileName(), newName);
    if (!change || !FileLogic::isValidFileName(newName))
        return {};
    return {{QStringLiteral("from"), FileLogic::displayName(change->from)}, {QStringLiteral("to"), FileLogic::displayName(change->to)}, {QStringLiteral("kept"), change->kept}};
}

// Files moved or renamed a folder: its look follows (the attribute travels by itself; the per-user entry is keyed by path).
void FilesApp::styleMoved(const QUrl &from, const QUrl &to)
{
    emit itemsMoved({from}, {to});
    if (!from.isLocalFile() || !to.isLocalFile() || m_folderStyles.fallbackCount() == 0)
        return;
    if (m_folderStyles.moveEntries(from.toLocalFile(), to.toLocalFile())) {
        ++m_folderStyleRevision;
        emit folderStyleRevisionChanged();
        emit allFolderStylesChanged();
    }
}

void FilesApp::styleMovedAll(const QList<QPair<QUrl, QUrl>> &pairs)
{
    if (pairs.isEmpty())
        return;
    QList<QUrl> from, to;
    for (const auto &pair : pairs) {
        from.append(pair.first);
        to.append(pair.second);
    }
    emit itemsMoved(from, to);
    if (m_folderStyles.fallbackCount() == 0)
        return;
    QList<QPair<QString, QString>> local;
    for (const auto &pair : pairs) {
        if (pair.first.isLocalFile() && pair.second.isLocalFile())
            local.append({pair.first.toLocalFile(), pair.second.toLocalFile()});
    }
    if (m_folderStyles.moveEntries(local)) {
        ++m_folderStyleRevision;
        emit folderStyleRevisionChanged();
        emit allFolderStylesChanged();
    }
}

void FilesApp::stepsDone(const BatchOps::Steps &steps)
{
    QList<QPair<QUrl, QUrl>> pairs;
    for (const auto &move : BatchOps::moves(steps))
        pairs.append({QUrl::fromLocalFile(move.first), QUrl::fromLocalFile(move.second)});
    styleMovedAll(pairs);
}

QStringList FilesApp::beginStyleMoves(const QList<QUrl> &sources)
{
    QStringList paths;
    for (const QUrl &u : sources) {
        if (u.isLocalFile())
            paths.append(u.toLocalFile());
    }
    m_folderStyles.beginMoves(paths);
    return paths;
}

void FilesApp::endStyleMoves(const QStringList &paths)
{
    m_folderStyles.endMoves(paths);
}

void FilesApp::duplicate(const QList<QUrl> &urls, QObject *folder)
{
    if (refuseApplicationItems(urls))
        return;
    QPointer<QObject> target = folder;
    // One listing per folder for the whole command (audit F5), each name given added to it.
    QHash<QUrl, FileLogic::NameIndex> indexes;
    for (const QUrl &url : urls) {
        if (url.scheme() == QLatin1String("trash"))
            continue;
        const QUrl directory = url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
        const bool isDir = url.isLocalFile() && QFileInfo(url.toLocalFile()).isDir();
        FileLogic::NameIndex &names = indexFor(indexes, directory);
        // A name given to a duplicate whose job has not made its file yet is taken too: Duplicate twice in a row gave both
        // runs "name copy", and the second one a conflict sheet.
        const QString name = FileLogic::duplicateName(url.fileName(), isDir, tr("copy"), [this, &directory, &names](const QString &n) {
            return names.taken(n) || m_namesOnTheirWay.contains(childUrl(directory, n));
        });
        names.add(name);
        const QUrl destination = childUrl(directory, name);
        m_namesOnTheirWay.insert(destination);
        KIO::CopyJob *job = KIO::copyAs(url, destination, KIO::HideProgressInfo);
        attachDelegate(job);
        KIO::FileUndoManager::self()->recordCopyJob(job);
        connect(job, &KJob::result, this, [this, job, destination, target] {
            m_namesOnTheirWay.remove(destination);
            if (!job->error()) {
                if (auto *f = asFolder(target))
                    f->expect(destination, false);
            }
        });
        track(job, tr("Duplicating “%1”…").arg(FileLogic::displayName(url.fileName())));
        enqueueTransfer(job);
    }
}

void FilesApp::drop(const QList<QUrl> &urls, const QUrl &destination, QObject *folder)
{
    if (urls.isEmpty() || !destination.isValid())
        return;
    if (refuseApplicationItems(urls) || refuseApplicationItems({destination}))
        return;
    if (destination.scheme() == QLatin1String("trash")) {
        trash(urls);
        return;
    }
    // Recents and search results are lists, not places: nothing can be dropped into them.
    if (Recents::isRecentsUrl(destination) || SearchLogic::isSearchUrl(destination))
        return;
    // A drop on a tag search (its background, its path segment) tags the items, like a drop on the sidebar tag.
    if (TagLogic::isSearchUrl(destination)) {
        addTag(urls, TagLogic::searchTag(destination));
        return;
    }
    const QUrl dest = destination.adjusted(QUrl::StripTrailingSlash);
    QList<QUrl> sources;
    for (const QUrl &u : urls) {
        const QUrl clean = u.adjusted(QUrl::StripTrailingSlash);
        if (clean == dest || clean.isParentOf(dest)) {
            emit operationFailed(tr("“%1” can’t be moved or copied into itself.").arg(FileLogic::displayName(clean.fileName())));
            return;
        }
        // Dropping an item on the folder it is already in does nothing.
        if (clean.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) != dest)
            sources << clean;
    }
    if (sources.isEmpty())
        return;
    // The keys held at the drop decide, read now (a big batch looks at its destination on a worker first).
    const Qt::KeyboardModifiers mods = QGuiApplication::queryKeyboardModifiers();
    QPointer<QObject> target = folder;
    withDestination(this, dest, sources, true, [this, sources, dest, mods, target](const DestinationFacts &facts) {
        if (!refuseTwin(this, facts.names, sources))
            startDrop(sources, dest, mods, facts.sameVolume, target);
    });
}

void FilesApp::startDrop(const QList<QUrl> &sources, const QUrl &dest, Qt::KeyboardModifiers mods, bool sameVolume, const QPointer<QObject> &target)
{
    // Across filesystems a drop copies, so the original stays (unless a modifier says otherwise).
    // Out of the Trash an item moves, wherever it goes: a copy left the original in the Trash.
    bool fromTrash = true;
    for (const QUrl &u : std::as_const(sources)) {
        if (u.scheme() != QLatin1String("trash"))
            fromTrash = false;
    }
    if (fromTrash)
        sameVolume = true;
    const FileLogic::DropAction action = FileLogic::dropAction(mods & Qt::ControlModifier, mods & Qt::AltModifier, sameVolume);
    if (action == FileLogic::DropAction::Link) {
        // Make Alias (decision: an alias is a symbolic link); one per item, named after it.
        KIO::CopyJob *link = KIO::link(sources, dest, KIO::HideProgressInfo);
        attachDelegate(link);
        KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Link, sources, dest, link);
        connect(link, &KJob::result, this, [this, link] {
            if (link->error() && link->error() != KIO::ERR_USER_CANCELED)
                emit operationFailed(link->errorString());
        });
        return;
    }
    const bool copy = action == FileLogic::DropAction::Copy;
    KIO::CopyJob *job = copy ? KIO::copy(sources, dest, KIO::HideProgressInfo) : KIO::move(sources, dest, KIO::HideProgressInfo);
    attachDelegate(job);
    if (copy)
        KIO::FileUndoManager::self()->recordCopyJob(job);
    else
        KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Move, sources, dest, job);
    for (const QUrl &u : std::as_const(sources)) {
        if (auto *f = asFolder(target))
            f->expect(childUrl(dest, u.fileName()), false);
    }
    if (!copy) {
        // The look follows the folder to where the job really put it (copyingDone names the actual destination: a Rename
        // answer in the conflict dialog gives another name, a Skip answer gives nothing, an Overwrite the same one).
        auto done = std::make_shared<QList<QPair<QUrl, QUrl>>>();
        connect(job, &KIO::CopyJob::copyingDone, this, [done](KIO::Job *, const QUrl &from, const QUrl &to, const QDateTime &, bool directory, bool renamed) {
            // A folder moved by a rename is reported as renamed (not as a directory); files are of no interest.
            if (directory || renamed)
                done->append({from, to});
        });
        const QStringList pending = beginStyleMoves(sources);
        connect(job, &KJob::result, this, [this, job, done, pending] {
            // The folders KIO really moved are listed in `done` whatever the job's verdict: a conflict the user cancelled, or one
            // item that failed, leaves the others moved, and their entries must follow them before the protection is lifted.
            QList<QPair<QUrl, QUrl>> pairs;
            for (const auto &pair : *done)
                pairs.append({pair.first, pair.second});
            styleMovedAll(pairs);
            endStyleMoves(pending);
        });
    }
    track(job, countText(copy ? tr("Copying 1 item…") : tr("Moving 1 item…"), copy ? tr("Copying %n items…", "", int(sources.size())) : tr("Moving %n items…", "", int(sources.size())), sources.size()),
          copy ? tr("Copying") : tr("Moving"), sources, dest);
    enqueueTransfer(job);
}

void FilesApp::undo()
{
    if (m_turning > 0)
        return;
    auto *kio = KIO::FileUndoManager::self();
    if (!customUndoIsNext()) {
        if (kio->isUndoAvailable()) {
            m_redoKinds.append(false);
            kio->undo();
        }
        return;
    }
    // One of Files' own commands (Rename N Items, Make Alias, New Folder with Selection, a tag, a comment, a rotation, copies of pictures): all its steps revert, or none.
    const CustomCommand command = m_undoCustom.last();
    if (!command.turned.isEmpty()) {
        m_undoCustom.removeLast();
        m_redoCustom.append(command);
        m_redoKinds.append(true);
        turn(command.turned, !command.clockwise, [this, serial = command.serial](const QStringList &turned) { keepTurned(serial, turned); });
        return;
    }
    if (!command.pictures.isEmpty()) {
        m_undoCustom.removeLast();
        m_redoCustom.append(command);
        m_redoKinds.append(true);
        unmake(command.made, [this, serial = command.serial] {
            amendCustom(serial, [](CustomCommand &undone) {
                undone.made.clear();
                return true;
            });
        });
        return;
    }
    if (!command.copied.isEmpty() || !command.trashed.isEmpty()) {
        m_undoCustom.removeLast();
        m_redoCustom.clear();
        m_redoKinds.clear();
        unsynchronize(command);
        return;
    }
    BatchOps::Failure failure;
    if (!BatchOps::apply(BatchOps::inverse(command.steps), &failure)) {
        // The command stays on the stack. When a revert failed too, part of it is undone: what is still done stays its steps.
        const int undone = int(failure.applied.size());
        if (undone > 0)
            m_undoCustom.last().steps = command.steps.mid(0, command.steps.size() - undone);
        stepsDone(failure.applied);
        attributesWritten(command.steps);
        emit operationFailed(tr("“%1” can’t be undone: something has changed since.").arg(FileLogic::displayName(QFileInfo(failure.path).fileName())) + QLatin1Char(' ')
                             + (undone > 0 ? tr("Part of it was undone; Undo again after fixing the items.") : tr("Nothing was changed.")));
        emit undoChanged();
        return;
    }
    stepsDone(BatchOps::inverse(command.steps));
    attributesWritten(command.steps);
    m_undoCustom.removeLast();
    m_redoCustom.append(command);
    m_redoKinds.append(true);
    emit undoChanged();
}

void FilesApp::redo()
{
    if (m_redoKinds.isEmpty() || m_turning > 0)
        return;
    auto *kio = KIO::FileUndoManager::self();
    if (!m_redoKinds.last()) {
        m_redoKinds.removeLast();
        if (kio->isRedoAvailable())
            kio->redo();
        emit undoChanged();
        return;
    }
    if (m_redoCustom.isEmpty()) {
        m_redoKinds.removeLast();
        emit undoChanged();
        return;
    }
    const CustomCommand command = m_redoCustom.last();
    if (!command.turned.isEmpty()) {
        m_redoCustom.removeLast();
        m_redoKinds.removeLast();
        m_undoCustom.append(command);
        turn(command.turned, command.clockwise, [this, serial = command.serial](const QStringList &turned) { keepTurned(serial, turned); });
        return;
    }
    if (!command.pictures.isEmpty()) {
        m_redoCustom.removeLast();
        m_redoKinds.removeLast();
        m_undoCustom.append(command);
        ++m_turning;
        emit undoChanged();
        makePictures(command.pictures, command.order, nullptr, [this, serial = command.serial](const QList<PictureJob::Made> &made) {
            --m_turning;
            amendCustom(serial, [&made](CustomCommand &redone) {
                redone.made = made;
                return !made.isEmpty();
            });
            emit undoChanged();
        });
        return;
    }
    BatchOps::Failure failure;
    if (!BatchOps::apply(command.steps, &failure)) {
        QString note = tr("Nothing was changed.");
        if (!failure.applied.isEmpty()) {
            // Part of it is done and stays: it is a command of its own now (Undo puts it back) and the rest of the redo is gone.
            m_redoCustom.removeLast();
            m_redoKinds.removeLast();
            m_undoCustom.append({KIO::FileUndoManager::self()->newCommandSerialNumber(), command.text, failure.applied});
            note = rollbackNote(failure.applied);
        }
        stepsDone(failure.applied);
        attributesWritten(command.steps);
        emit operationFailed(tr("“%1” can’t be redone: something has changed since.").arg(FileLogic::displayName(QFileInfo(failure.path).fileName())) + QLatin1Char(' ') + note);
        emit undoChanged();
        return;
    }
    stepsDone(command.steps);
    attributesWritten(command.steps);
    m_redoCustom.removeLast();
    m_redoKinds.removeLast();
    m_undoCustom.append(command);
    emit undoChanged();
}

int FilesApp::reportSize(KIO::DirectorySizeJob *job, const QJSValue &callback)
{
    const int request = ++m_lastMeasure;
    m_measures.insert(request, job);
    QJSValue cb = callback;
    connect(job, &KJob::result, this, [this, request, job, cb]() mutable {
        m_measures.remove(request);
        if (!cb.isCallable())
            return;
        if (job->error())
            cb.call({QJSValue(-1), QJSValue(0), QJSValue(0)});
        else
            cb.call({QJSValue(double(job->totalSize())), QJSValue(double(job->totalFiles())), QJSValue(double(job->totalSubdirs()))});
    });
    return request;
}

void FilesApp::stopMeasuring(int request)
{
    if (KJob *job = m_measures.take(request))
        job->kill(KJob::Quietly);
}

int FilesApp::directorySize(const QUrl &url, const QJSValue &callback)
{
    return reportSize(KIO::directorySize(url), callback);
}

int FilesApp::directorySizes(const QList<QUrl> &folders, const QJSValue &callback)
{
    KFileItemList items;
    // The type is known: no stat here, on the interface's thread.
    for (const QUrl &url : folders)
        items.append(KFileItem(url, QStringLiteral("inode/directory"), S_IFDIR));
    return reportSize(KIO::directorySize(items), callback);
}

QStringList FilesApp::colorTagNames() const
{
    QStringList names;
    for (int i = 0; i < TagLogic::kColorCount; ++i)
        names.append(TagLogic::displayName(TagLogic::colorKey(i)));
    return names;
}

QString FilesApp::tagsReason(const QUrl &url, TagStore::Support support) const
{
    switch (support) {
    case TagStore::Support::Supported:
        break;
    case TagStore::Support::Missing:
        return tr("“%1” is no longer there.").arg(FileLogic::displayName(url.fileName()));
    case TagStore::Support::Link:
        return tr("Links can’t carry tags.");
    case TagStore::Support::NotRegular:
        return tr("Only files and folders can be tagged.");
    case TagStore::Support::ReadOnly:
        return tr("Read-only items can’t be tagged.");
    case TagStore::Support::NoXattr:
        return tr("This volume can’t store tags.");
    }
    return QString();
}

QString FilesApp::schemeReason(const QUrl &url) const
{
    if (url.scheme() == QLatin1String("trash"))
        return tr("Items in the Trash can’t be tagged.");
    if (!url.isLocalFile())
        return tr("Tags are available for files on this computer only.");
    return QString();
}

QString FilesApp::tagsUnavailable(const QList<QUrl> &urls) const
{
    // Answered from the short-lived cache (the selection is asked on every selection change); a write decides afresh.
    for (const QUrl &url : urls) {
        const QString scheme = schemeReason(url);
        if (!scheme.isEmpty())
            return scheme;
        const QString why = tagsReason(url, m_tagCache.info(url.toLocalFile()).support);
        if (!why.isEmpty())
            return why;
    }
    return QString();
}

QVariantList FilesApp::colorTagStates(const QList<QUrl> &urls) const
{
    QList<QStringList> lists;
    for (const QUrl &url : urls) {
        if (url.isLocalFile())
            lists.append(m_tagCache.info(url.toLocalFile()).tags);
    }
    QVariantList out;
    const QList<int> states = TagLogic::colorStates(lists);
    for (int s : states)
        out.append(s);
    return out;
}

QStringList FilesApp::tagNamesOf(const QUrl &url) const
{
    QStringList names;
    if (!url.isLocalFile())
        return names;
    const QStringList tags = TagLogic::displayOrder(TagStore::read(url.toLocalFile()));
    for (const QString &tag : tags)
        names.append(TagLogic::displayName(tag));
    return names;
}

void FilesApp::toggleColorTag(const QList<QUrl> &urls, int index)
{
    const QString key = TagLogic::colorKey(index);
    if (key.isEmpty() || urls.isEmpty())
        return;
    // The same rule as the menu's checkmark (colour names match without regard to case: another application's "red" is
    // Red), read afresh. A read that fails stops everything: nothing is written from a guess.
    bool all = true;
    for (const QUrl &url : urls) {
        if (!url.isLocalFile()) {
            all = false;
            continue;
        }
        QByteArray stored;
        QString error;
        if (!TagStore::readRawChecked(url.toLocalFile(), &stored, &error)) {
            emit operationFailed(tr("The tags of “%1” couldn’t be read: %2").arg(FileLogic::displayName(url.fileName()), error));
            return;
        }
        all = all && TagLogic::ownsTag(stored, key);
    }
    rewriteTags(urls, key, !all);
}

void FilesApp::addTag(const QList<QUrl> &urls, const QString &tag)
{
    if (tag.trimmed().isEmpty())
        return;
    rewriteTags(urls, tag, true);
}

void FilesApp::addTypedTag(const QList<QUrl> &urls, const QString &typed)
{
    addTag(urls, TagLogic::typedTag(typed));
}

void FilesApp::removeTag(const QList<QUrl> &urls, const QString &tag)
{
    if (!tag.trimmed().isEmpty())
        rewriteTags(urls, tag, false);
}

void FilesApp::rewriteTags(const QList<QUrl> &urls, const QString &tag, bool on)
{
    BatchOps::Steps steps;
    QStringList failed;
    QString reason;
    QStringList written;
    for (const QUrl &url : urls) {
        QString why = schemeReason(url);
        if (why.isEmpty())
            why = tagsReason(url, TagStore::support(url.toLocalFile()));
        if (!why.isEmpty()) {
            failed.append(url.fileName());
            reason = why;
            continue;
        }
        const QString path = url.toLocalFile();
        m_tagCache.invalidate(path);
        // A failed read must not become "no tags": the write would replace what other applications stored.
        QByteArray before;
        QString readError;
        if (!TagStore::readRawChecked(path, &before, &readError)) {
            failed.append(url.fileName());
            reason = readError;
            continue;
        }
        const QByteArray after = TagLogic::applyTag(before, tag, on);
        if (after == before)
            continue;
        QString error;
        if (!TagStore::writeRaw(path, after, &error)) {
            failed.append(url.fileName());
            reason = error;
            continue;
        }
        steps.append({BatchOps::Step::Kind::Attribute, {}, path, TagLogic::attributeName(), before, after});
        written += TagLogic::parse(after);
    }
    if (!steps.isEmpty()) {
        // Tagging again is the way back to the sidebar for a tag removed from it (there is no Tags settings pane).
        if (on)
            unhideTag(tag);
        noteTags(written);
        attributesWritten(steps);
        recordCustom((on ? tr("Add Tag “%1”") : tr("Remove Tag “%1”")).arg(TagLogic::displayName(tag)), steps);
    }
    if (failed.size() == 1)
        emit operationFailed(tr("The tags of “%1” couldn’t be changed: %2").arg(FileLogic::displayName(failed.first()), reason));
    else if (failed.size() > 1)
        emit operationFailed(tr("The tags of %1 items couldn’t be changed: %2").arg(failed.size()).arg(reason));
}

void FilesApp::attributesWritten(const BatchOps::Steps &steps)
{
    QList<QUrl> urls;
    for (const BatchOps::Step &step : steps) {
        if (step.kind != BatchOps::Step::Kind::Attribute)
            continue;
        m_tagCache.invalidate(step.to);
        urls.append(QUrl::fromLocalFile(step.to));
    }
    if (urls.isEmpty())
        return;
    ++m_tagRevision;
    emit tagRevisionChanged();
    emit tagsChanged(urls);
}

QString FilesApp::commentOf(const QUrl &url) const
{
    return url.isLocalFile() ? TagStore::readComment(url.toLocalFile()) : QString();
}

QVariantList FilesApp::factsOf(const QUrl &url, const QString &stamp)
{
    return url.isLocalFile() && !stamp.isEmpty() ? m_facts.of(url.toLocalFile(), stamp) : QVariantList();
}

QString FilesApp::commentUnavailable(const QUrl &url) const
{
    if (url.scheme() == QLatin1String("trash"))
        return tr("Items in the Trash can’t have a comment.");
    if (!url.isLocalFile())
        return tr("Comments are available for files on this computer only.");
    switch (m_tagCache.info(url.toLocalFile()).support) {
    case TagStore::Support::Supported:
        break;
    case TagStore::Support::Missing:
        return tr("“%1” is no longer there.").arg(FileLogic::displayName(url.fileName()));
    case TagStore::Support::Link:
        return tr("Links can’t have a comment.");
    case TagStore::Support::NotRegular:
        return tr("Only files and folders can have a comment.");
    case TagStore::Support::ReadOnly:
        return tr("The comment of a read-only item can’t be changed.");
    case TagStore::Support::NoXattr:
        return tr("This volume can’t store comments.");
    }
    return QString();
}

bool FilesApp::setComment(const QUrl &url, const QString &text)
{
    const QString path = url.toLocalFile();
    const auto refuse = [&](const QString &why) {
        emit operationFailed(tr("The comment of “%1” couldn’t be changed: %2").arg(FileLogic::displayName(url.fileName()), why));
        return false;
    };
    m_tagCache.invalidate(path);
    if (const QString why = commentUnavailable(url); !why.isEmpty())
        return refuse(why);
    QByteArray before;
    QString error;
    const TagStore::ReadResult read = TagStore::readAttr(path, TagStore::kCommentAttribute, &before, &error);
    if (read != TagStore::ReadResult::Ok && read != TagStore::ReadResult::NoData)
        return refuse(error);
    const QByteArray after = TagStore::commentValue(text);
    if (after == before)
        return true;
    int code = 0;
    if (!TagStore::writeAttr(path, TagStore::kCommentAttribute, after, &error, &code)) {
        // A long value and no room for it: the file system's own limit (ext4 keeps 4 KiB, with the tags), not a full disk.
        const bool tooLong = code == E2BIG || code == ERANGE || (code == ENOSPC && after.size() > 1024);
        return refuse(tooLong ? tr("it is too long for this volume.") : error);
    }
    const BatchOps::Steps steps = {{BatchOps::Step::Kind::Attribute, {}, path, TagStore::kCommentAttribute, before, after}};
    attributesWritten(steps);
    recordCustom(tr("Change Comment"), steps);
    return true;
}

QString FilesApp::folderStyleUnavailable(const QList<QUrl> &urls) const
{
    if (urls.isEmpty())
        return tr("Nothing is selected.");
    for (const QUrl &url : urls) {
        if (url.scheme() == QLatin1String("trash"))
            return tr("Folders in the Trash can’t be customized.");
        if (!url.isLocalFile())
            return tr("Folders can be customized on this computer only.");
        const QFileInfo info(url.toLocalFile());
        if (info.isSymLink())
            return tr("Links can’t be customized.");
        if (!info.isDir())
            return tr("Only folders can be customized.");
    }
    return QString();
}

QVariantMap FilesApp::folderStyleOf(const QUrl &url) const
{
    QVariantMap m;
    FolderStyleLogic::Style style;
    if (folderStyleUnavailable({url}).isEmpty())
        style = m_folderStyles.read(url.toLocalFile());
    m[QStringLiteral("color")] = style.color;
    m[QStringLiteral("glyph")] = style.glyph;
    return m;
}

QVariantMap FilesApp::applyFolderStyle(const QList<QUrl> &urls, const QString &color, const QString &glyph)
{
    FolderStyleLogic::Style style;
    style.color = FolderStyleLogic::normalizeColor(color);
    style.glyph = FolderStyleLogic::normalizeGlyph(glyph);
    return changeFolderStyles(urls, style);
}

QVariantMap FilesApp::resetFolderStyle(const QList<QUrl> &urls)
{
    return changeFolderStyles(urls, {});
}

QVariantMap FilesApp::changeFolderStyles(const QList<QUrl> &urls, const FolderStyleLogic::Style &style)
{
    QVariantMap out;
    out[QStringLiteral("ok")] = false;
    out[QStringLiteral("fellBack")] = false;
    const QString why = folderStyleUnavailable(urls);
    if (!why.isEmpty()) {
        out[QStringLiteral("error")] = why;
        return out;
    }
    QList<QUrl> changed;
    QStringList failed;
    QString reason;
    bool fellBack = false;
    for (const QUrl &url : urls) {
        const FolderStyleStore::Result r = m_folderStyles.write(url.toLocalFile(), style);
        if (!r.ok) {
            failed.append(url.fileName());
            reason = r.error;
            // A failed reset can still have dropped the entry saved for this account: the views show it.
            if (r.changed)
                changed.append(url);
            continue;
        }
        fellBack = fellBack || r.fellBack;
        if (r.changed)
            changed.append(url);
    }
    if (!changed.isEmpty()) {
        ++m_folderStyleRevision;
        emit folderStyleRevisionChanged();
        emit folderStylesChanged(changed);
    }
    out[QStringLiteral("ok")] = failed.isEmpty();
    out[QStringLiteral("fellBack")] = fellBack;
    if (failed.size() == 1)
        out[QStringLiteral("error")] = tr("The look of “%1” couldn’t be changed: %2").arg(FileLogic::displayName(failed.first()), reason);
    else if (failed.size() > 1)
        out[QStringLiteral("error")] = tr("The look of %1 folders couldn’t be changed: %2").arg(failed.size()).arg(reason);
    return out;
}

QString FilesApp::tagName(const QString &tag) const
{
    return TagLogic::displayName(tag);
}

int FilesApp::tagColor(const QString &tag) const
{
    return TagLogic::colorIndex(tag);
}

QUrl FilesApp::tagSearchUrl(const QString &tag, const QUrl &from) const
{
    QUrl folder;
    if (TagLogic::isSearchUrl(from))
        folder = TagLogic::searchFolder(from);
    else if (from.isLocalFile() && QFileInfo(from.toLocalFile()).isDir())
        folder = from;
    else
        folder = QUrl::fromLocalFile(QDir::homePath());
    return TagLogic::searchUrl(tag, folder);
}

bool FilesApp::isTagSearch(const QUrl &url) const
{
    return TagLogic::isSearchUrl(url);
}

bool FilesApp::isFileSearch(const QUrl &url) const
{
    return SearchLogic::isSearchUrl(url);
}

QVariantMap FilesApp::searchQuery(const QUrl &url) const
{
    const auto query = SearchLogic::fromUrl(url);
    if (!query)
        return {{QStringLiteral("valid"), false}};
    QVariantList criteria;
    for (const SearchLogic::Criterion &c : query->criteria) {
        criteria.append(QVariantMap{{QStringLiteral("attribute"), SearchLogic::attributeKey(c.attribute)},
                                    {QStringLiteral("op"), SearchLogic::opKey(c.op)},
                                    {QStringLiteral("value"), c.value},
                                    {QStringLiteral("unit"), c.unit}});
    }
    return {{QStringLiteral("valid"), true},
            {QStringLiteral("text"), query->text},
            {QStringLiteral("folder"), query->folder},
            {QStringLiteral("criteria"), criteria}};
}

QUrl FilesApp::searchUrl(const QVariantMap &map) const
{
    SearchLogic::Query query;
    query.text = map.value(QStringLiteral("text")).toString();
    const QUrl folder = map.value(QStringLiteral("folder")).toUrl();
    if (folder.isLocalFile())
        query.folder = folder.adjusted(QUrl::StripTrailingSlash | QUrl::NormalizePathSegments);
    for (const QVariant &v : map.value(QStringLiteral("criteria")).toList()) {
        const QVariantMap row = v.toMap();
        const auto attribute = SearchLogic::attributeFromKey(row.value(QStringLiteral("attribute")).toString());
        const auto op = SearchLogic::opFromKey(row.value(QStringLiteral("op")).toString());
        if (!attribute || !op || !SearchLogic::takesOp(*attribute, *op))
            continue;
        query.criteria.append({*attribute, *op, row.value(QStringLiteral("value")).toString(), row.value(QStringLiteral("unit")).toString()});
    }
    return SearchLogic::toUrl(query);
}

QVariantList FilesApp::searchAttributes() const
{
    using SearchLogic::Attribute;
    // The Finder's order of the first pop-up.
    const QList<QPair<Attribute, QString>> labels = {
        {Attribute::Kind, tr("Kind")},           {Attribute::Opened, tr("Last opened date")}, {Attribute::Modified, tr("Last modified date")},
        {Attribute::Created, tr("Created date")}, {Attribute::Name, tr("Name")},              {Attribute::Contents, tr("Contents")},
        {Attribute::Size, tr("File size")},      {Attribute::Tags, tr("Tags")},
    };
    QVariantList out;
    for (const auto &[a, label] : labels)
        out.append(QVariantMap{{QStringLiteral("key"), SearchLogic::attributeKey(a)}, {QStringLiteral("label"), label}});
    return out;
}

QVariantList FilesApp::searchOperators(const QString &attribute) const
{
    using SearchLogic::Attribute;
    using SearchLogic::Op;
    const auto a = SearchLogic::attributeFromKey(attribute);
    if (!a)
        return {};
    auto label = [&](Op op) -> QString {
        switch (op) {
        case Op::Is:
            return tr("is");
        case Op::IsNot:
            return tr("is not");
        case Op::Contains:
            return tr("contains");
        case Op::BeginsWith:
            return tr("begins with");
        case Op::EndsWith:
            return tr("ends with");
        case Op::WithinLast:
            return tr("is within last");
        case Op::Exactly:
            return tr("is exactly");
        case Op::Before:
            return tr("is before");
        case Op::After:
            return tr("is after");
        case Op::Today:
            return tr("is today");
        case Op::Yesterday:
            return tr("is yesterday");
        case Op::ThisWeek:
            return tr("is this week");
        case Op::ThisMonth:
            return tr("is this month");
        case Op::ThisYear:
            return tr("is this year");
        case Op::Greater:
            return tr("is greater than");
        case Op::Less:
            return tr("is less than");
        }
        return QString();
    };
    auto valueKind = [&](Op op) -> QString {
        switch (*a) {
        case Attribute::Kind:
            return QStringLiteral("kind");
        case Attribute::Tags:
            return QStringLiteral("tag");
        case Attribute::Size:
            return QStringLiteral("number");
        case Attribute::Opened:
        case Attribute::Modified:
        case Attribute::Created:
            return op == Op::WithinLast ? QStringLiteral("number")
                   : (op == Op::Exactly || op == Op::Before || op == Op::After) ? QStringLiteral("date")
                                                                               : QStringLiteral("none");
        case Attribute::Name:
        case Attribute::Contents:
            return QStringLiteral("text");
        }
        return QStringLiteral("none");
    };
    QVariantList out;
    for (const Op op : SearchLogic::operatorsFor(*a))
        out.append(QVariantMap{{QStringLiteral("key"), SearchLogic::opKey(op)}, {QStringLiteral("label"), label(op)}, {QStringLiteral("value"), valueKind(op)}});
    return out;
}

QVariantList FilesApp::searchUnits(const QString &attribute) const
{
    const auto a = SearchLogic::attributeFromKey(attribute);
    if (!a)
        return {};
    auto unit = [](const char *key, const QString &label) { return QVariantMap{{QStringLiteral("key"), QString::fromLatin1(key)}, {QStringLiteral("label"), label}}; };
    switch (*a) {
    case SearchLogic::Attribute::Opened:
    case SearchLogic::Attribute::Modified:
    case SearchLogic::Attribute::Created:
        return {unit("days", tr("days")), unit("weeks", tr("weeks")), unit("months", tr("months")), unit("years", tr("years"))};
    case SearchLogic::Attribute::Size:
        return {unit("KB", tr("KB")), unit("MB", tr("MB")), unit("GB", tr("GB"))};
    default:
        return {};
    }
}

QVariantList FilesApp::searchKinds() const
{
    using FileLogic::KindCategory;
    // The Finder's Kind pop-up, in its order (Linux types: Executable and Text are Application and Document here).
    const QList<QPair<QString, QString>> kinds = {
        {QStringLiteral("any"), tr("Any")},
        {SearchLogic::kindKey(KindCategory::Application), tr("Application")},
        {SearchLogic::kindKey(KindCategory::Archive), tr("Archive")},
        {SearchLogic::kindKey(KindCategory::Document), tr("Document")},
        {SearchLogic::kindKey(KindCategory::Folder), tr("Folder")},
        {SearchLogic::kindKey(KindCategory::Image), tr("Image")},
        {SearchLogic::kindKey(KindCategory::Movie), tr("Movie")},
        {SearchLogic::kindKey(KindCategory::Music), tr("Music")},
        {SearchLogic::kindKey(KindCategory::Pdf), tr("PDF")},
        {SearchLogic::kindKey(KindCategory::Presentation), tr("Presentation")},
        {SearchLogic::kindKey(KindCategory::Spreadsheet), tr("Spreadsheet")},
        {SearchLogic::kindKey(KindCategory::Other), tr("Other")},
    };
    QVariantList out;
    for (const auto &[key, label] : kinds)
        out.append(QVariantMap{{QStringLiteral("key"), key}, {QStringLiteral("label"), label}});
    return out;
}

QVariantMap FilesApp::searchCriterion(const QString &attribute) const
{
    const auto a = SearchLogic::attributeFromKey(attribute);
    if (!a)
        return {};
    const SearchLogic::Op op = SearchLogic::operatorsFor(*a).constFirst();
    QString value;
    QString unit;
    switch (*a) {
    case SearchLogic::Attribute::Kind:
        value = QStringLiteral("any");
        break;
    case SearchLogic::Attribute::Opened:
    case SearchLogic::Attribute::Modified:
    case SearchLogic::Attribute::Created:
        value = QStringLiteral("7");
        unit = QStringLiteral("days");
        break;
    case SearchLogic::Attribute::Size:
        unit = QStringLiteral("KB");
        break;
    default:
        break;
    }
    return {{QStringLiteral("attribute"), attribute}, {QStringLiteral("op"), SearchLogic::opKey(op)}, {QStringLiteral("value"), value}, {QStringLiteral("unit"), unit}};
}

QString FilesApp::searchDateText(const QString &iso) const
{
    const QDate day = QDate::fromString(iso.trimmed(), Qt::ISODate);
    return day.isValid() ? QLocale().toString(day, QLocale::ShortFormat) : QString();
}

QString FilesApp::searchDateValue(const QString &text) const
{
    const QString t = text.trimmed();
    QDate day = QLocale().toDate(t, QLocale::ShortFormat);
    if (!day.isValid())
        day = QDate::fromString(t, Qt::ISODate);
    // A two-digit year reads as this century (Qt reads "31/10/26" as 1926).
    if (day.isValid() && day.year() < 1970 && !t.contains(QString::number(day.year())))
        day = day.addYears(100);
    return day.isValid() ? day.toString(Qt::ISODate) : QString();
}

QString FilesApp::searchToday() const
{
    return QDate::currentDate().toString(Qt::ISODate);
}

QString FilesApp::placeShortcut(const QString &kind, const QUrl &url) const
{
    const QStringList xdg = {QStandardPaths::writableLocation(QStandardPaths::DesktopLocation),
                             QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation),
                             QStandardPaths::writableLocation(QStandardPaths::DownloadLocation)};
    return NavLogic::placeShortcut(kind, url.isLocalFile() ? url.toLocalFile() : QString(), QDir::homePath(), xdg);
}

QUrl FilesApp::standardFolder(const QString &which) const
{
    if (which == QLatin1String("desktop"))
        return QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::DesktopLocation));
    if (which == QLatin1String("documents"))
        return QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation));
    if (which == QLatin1String("downloads"))
        return QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::DownloadLocation));
    if (which == QLatin1String("computer"))
        return QUrl::fromLocalFile(QStringLiteral("/"));
    if (which == QLatin1String("network") && m_places && m_places->networkAvailable())
        return QUrl(QStringLiteral("remote:/"));
    return {};
}

void FilesApp::completeFolder(const QString &text, const QUrl &base)
{
    const quint64 generation = ++m_completionGeneration;
    const NavLogic::CompletionTarget target = NavLogic::completionTarget(text, base.isLocalFile() ? base.toLocalFile() : QString(), QDir::homePath());
    if (target.folder.isEmpty()) {
        emit folderCompletions(text, {});
        return;
    }
    const bool hidden = showHidden();
    const QPointer<FilesApp> self(this);
    // Listed on a thread of its own: a folder on a slow or hung mount never blocks the window (the answer is then
    // dropped by the next request's generation).
    QThread *thread = QThread::create([self, generation, text, target, hidden]() {
        QStringList names;
        QDirIterator it(target.folder, QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden);
        for (int seen = 0; it.hasNext() && seen < kMaxCompletionScan; ++seen) {
            it.next();
            names.append(it.fileName());
        }
        const QStringList matches = NavLogic::folderMatches(names, target.prefix, hidden, kMaxCompletions);
        QMetaObject::invokeMethod(
            qApp,
            [self, generation, text, target, matches]() {
                if (!self || generation != self->m_completionGeneration)
                    return;
                QVariantList out;
                const QStringList parts = target.folder.split(QLatin1Char('/'), Qt::SkipEmptyParts);
                for (const QString &name : matches) {
                    const QString path = target.folder == QStringLiteral("/") ? QLatin1Char('/') + name : target.folder + QLatin1Char('/') + name;
                    out.append(QVariantMap{{QStringLiteral("name"), name},
                                           {QStringLiteral("url"), QUrl::fromLocalFile(path)},
                                           {QStringLiteral("parts"), QStringList(parts) << name}});
                }
                emit self->folderCompletions(text, out);
            },
            Qt::QueuedConnection);
    });
    connect(thread, &QThread::finished, thread, &QObject::deleteLater);
    thread->start();
}

QString FilesApp::completedText(const QString &text, const QUrl &base, const QString &match) const
{
    return NavLogic::completedText(NavLogic::completionTarget(text, base.isLocalFile() ? base.toLocalFile() : QString(), QDir::homePath()), match);
}

namespace
{
QVariantList windowsList(const QList<NavLogic::StartWindow> &windows)
{
    QVariantList out;
    for (const NavLogic::StartWindow &window : windows)
        out.append(QVariantMap{{QStringLiteral("folder"), window.folder}, {QStringLiteral("select"), QVariant::fromValue(window.select)}});
    return out;
}
} // namespace

QVariantList FilesApp::windowsFor(const QList<QUrl> &urls, bool select) const
{
    return windowsList(NavLogic::startWindows(urls, select));
}

QVariantList FilesApp::startWindows() const
{
    // --open: a folder is its window; anything else is selected in its folder, where its sheet or its message shows.
    QList<QUrl> folders, items;
    for (const QUrl &url : m_initialUrls)
        (m_openInitial && !(url.isLocalFile() && QFileInfo(url.toLocalFile()).isDir()) ? items : folders).append(url);
    return windowsList(NavLogic::startWindows(folders, m_selectInitial) + NavLogic::startWindows(items, true));
}

bool FilesApp::opensWithoutWindow() const
{
    if (!m_openInitial || m_initialUrls.isEmpty())
        return false;
    return std::all_of(m_initialUrls.cbegin(), m_initialUrls.cend(), [this](const QUrl &url) {
        const LaunchGuard::Facts facts = LaunchGuard::inspect(url);
        if (!facts.regularFile || isArchive(url))
            return false;
        const LaunchGuard::Verdict verdict = LaunchGuard::verdict(facts);
        if (verdict != LaunchGuard::Verdict::Open && verdict != LaunchGuard::Verdict::OpenScript)
            return false;
        // With no application the choice is asked, in a window.
        return bool(KApplicationTrader::preferredService(verdict == LaunchGuard::Verdict::OpenScript ? QStringLiteral("text/plain") : facts.mimeType));
    });
}

void FilesApp::openInitialLocations()
{
    if (!m_openInitial)
        return;
    QList<QUrl> items;
    for (const QUrl &url : std::as_const(m_initialUrls)) {
        if (!(url.isLocalFile() && QFileInfo(url.toLocalFile()).isDir()))
            items << url;
    }
    if (!items.isEmpty())
        open(items);
}

QVariantMap FilesApp::goToTarget(const QString &text, const QUrl &base) const
{
    const NavLogic::GoToTarget target = NavLogic::goToTarget(locationUrl(text, base));
    return {{QStringLiteral("folder"), target.folder}, {QStringLiteral("select"), target.select}};
}

QStringList FilesApp::storedUrls(const QString &key, int max) const
{
    QStringList out;
    for (const QString &s : m_settings.value(key).toStringList()) {
        const QUrl url(s, QUrl::StrictMode);
        if (url.isValid() && !url.scheme().isEmpty() && !out.contains(s))
            out.append(s);
        if (out.size() >= max)
            break;
    }
    return out;
}

QVariantList FilesApp::recentFolders() const
{
    QVariantList out;
    for (const QString &s : storedUrls(QStringLiteral("go/recentFolders"), kMaxRecentFolders))
        out.append(QVariantMap{{QStringLiteral("url"), QUrl(s)}});
    return out;
}

void FilesApp::noteFolder(const QUrl &url)
{
    // Folders one goes back to: local folders and servers; never a search, the Trash, Recents or the Applications list.
    const QString scheme = url.scheme();
    if (scheme != QLatin1String("file") && !NavLogic::serverUrl(url.toString()).isValid())
        return;
    const QString clean = url.adjusted(QUrl::StripTrailingSlash | QUrl::NormalizePathSegments | QUrl::RemovePassword).toString();
    m_settings.sync(); // the list as the other processes left it (audit F9)
    const QStringList before = storedUrls(QStringLiteral("go/recentFolders"), kMaxRecentFolders);
    const QStringList after = NavLogic::pushRecent(before, clean, kMaxRecentFolders);
    if (after == before)
        return;
    m_settings.setValue(QStringLiteral("go/recentFolders"), after);
    emit recentFoldersChanged();
}

void FilesApp::clearRecentFolders()
{
    m_settings.remove(QStringLiteral("go/recentFolders"));
    emit recentFoldersChanged();
}

QUrl FilesApp::serverUrl(const QString &text) const
{
    return NavLogic::serverUrl(text);
}

QStringList FilesApp::recentServers() const
{
    return storedUrls(QStringLiteral("servers/recent"), kMaxServers);
}

QStringList FilesApp::favoriteServers() const
{
    return storedUrls(QStringLiteral("servers/favorites"), kMaxServers);
}

void FilesApp::noteServer(const QUrl &url)
{
    const QUrl clean = NavLogic::serverUrl(url.toString());
    if (!clean.isValid())
        return;
    m_settings.sync();
    m_settings.setValue(QStringLiteral("servers/recent"), NavLogic::pushRecent(recentServers(), clean.toString(), kMaxServers));
    emit serversChanged();
}

bool FilesApp::addFavoriteServer(const QString &text)
{
    const QUrl url = NavLogic::serverUrl(text);
    if (!url.isValid())
        return false;
    m_settings.sync();
    QStringList favorites = favoriteServers();
    if (!favorites.contains(url.toString()) && favorites.size() < kMaxServers)
        favorites.append(url.toString());
    m_settings.setValue(QStringLiteral("servers/favorites"), favorites);
    emit serversChanged();
    return true;
}

void FilesApp::removeFavoriteServer(int index)
{
    m_settings.sync();
    QStringList favorites = favoriteServers();
    if (index < 0 || index >= favorites.size())
        return;
    favorites.removeAt(index);
    m_settings.setValue(QStringLiteral("servers/favorites"), favorites);
    emit serversChanged();
}

void FilesApp::clearRecentServers()
{
    m_settings.remove(QStringLiteral("servers/recent"));
    emit serversChanged();
}

QVariantList FilesApp::savedSearches() const
{
    QVariantList out;
    for (const SavedSearches::Entry &e : m_savedSearches->entries()) {
        out.append(QVariantMap{{QStringLiteral("name"), e.saved.name},
                               {QStringLiteral("url"), SearchLogic::toUrl(e.saved.query)},
                               {QStringLiteral("sidebar"), e.saved.sidebar},
                               {QStringLiteral("file"), e.file}});
    }
    return out;
}

QString FilesApp::saveSearch(const QString &name, const QUrl &search, bool sidebar)
{
    const auto query = SearchLogic::fromUrl(search);
    if (!query)
        return tr("This search can’t be read.");
    return m_savedSearches->save({name, *query, sidebar});
}

bool FilesApp::hasSavedSearch(const QString &name) const
{
    const QString wanted = name.trimmed();
    for (const SavedSearches::Entry &e : m_savedSearches->entries()) {
        if (FileLogic::sameName(e.saved.name, wanted))
            return true;
    }
    return false;
}

void FilesApp::removeSavedSearch(const QString &file)
{
    if (!m_savedSearches->remove(file))
        emit operationFailed(tr("The saved search couldn’t be moved to the Trash."));
}

void FilesApp::setSavedSearchInSidebar(const QString &file, bool on)
{
    if (!m_savedSearches->setSidebar(file, on))
        emit operationFailed(tr("The saved search couldn’t be changed."));
}

void FilesApp::publishSavedSearches()
{
    QList<PlacesModel::SavedSearch> sidebar;
    for (const SavedSearches::Entry &e : m_savedSearches->entries()) {
        if (e.saved.sidebar)
            sidebar.append({e.saved.name, SearchLogic::toUrl(e.saved.query), e.file});
    }
    m_places->setSavedSearches(sidebar);
    emit savedSearchesChanged();
}

bool FilesApp::eventFilter(QObject *watched, QEvent *event)
{
    if (!watched->isWindowType())
        return false;
    switch (event->type()) {
    case QEvent::DragEnter:
    case QEvent::DragMove: {
        const auto *e = static_cast<QDragMoveEvent *>(event);
        m_drags.insert(watched, {e->position(), e->possibleActions(), e->mimeData(), e->buttons(), e->modifiers(), e->source() != nullptr});
        if (e->mimeData() && e->mimeData()->hasUrls())
            emit dragMoved(watched, e->position().x(), e->position().y());
        break;
    }
    case QEvent::DragLeave:
    case QEvent::Drop: {
        const auto it = m_drags.constFind(watched);
        const bool outside = it != m_drags.cend() && !it->local;
        m_drags.remove(watched);
        emit dragGone(watched);
        if (outside)
            emit outsideDragEnded(watched, event->type() == QEvent::Drop);
        break;
    }
    default:
        break;
    }
    return false;
}

void FilesApp::refreshDrag(QObject *window)
{
    const auto it = m_drags.constFind(window);
    if (!window || it == m_drags.cend() || !it->mime)
        return;
    // Qt 6.11's QDragMoveEvent takes a whole-pixel position.
    QDragMoveEvent move(it->position.toPoint(), it->actions, it->mime, it->buttons, it->modifiers);
    QCoreApplication::sendEvent(window, &move);
}

bool FilesApp::isRecents(const QUrl &url) const
{
    return Recents::isRecentsUrl(url);
}

QUrl FilesApp::recentsUrl() const
{
    return Recents::locationUrl();
}

int FilesApp::recentsSortKey() const
{
    return int(FileLogic::SortKey::Opened);
}

QString FilesApp::searchedTag(const QUrl &url) const
{
    return TagLogic::searchTag(url);
}

void FilesApp::noteTags(const QStringList &tags)
{
    rereadShared();
    // A tag removed from the sidebar stays off it (Remove from Sidebar hides it; files keep the tag).
    const QStringList next = TagLogic::mergeKnown(m_knownTags, m_hiddenTags, tags, kMaxKnownTags);
    if (next == m_knownTags)
        return;
    m_knownTags = next;
    m_settings.setValue(QStringLiteral("tags/known"), m_knownTags);
    m_settings.sync();
    publishKnownTags();
}

void FilesApp::forgetTag(const QString &tag)
{
    if (tag.trimmed().isEmpty())
        return;
    rereadShared();
    if (!TagLogic::hasTag(m_hiddenTags, tag)) {
        m_hiddenTags = TagLogic::withTag(m_hiddenTags, tag, true);
        // The oldest entries go first when the list is full.
        while (m_hiddenTags.size() > kMaxHiddenTags)
            m_hiddenTags.removeFirst();
        m_settings.setValue(QStringLiteral("tags/hidden"), m_hiddenTags);
        m_settings.sync();
        emit hiddenTagsChanged();
    }
    const QStringList next = TagLogic::withTag(m_knownTags, tag, false);
    if (next == m_knownTags)
        return;
    m_knownTags = next;
    m_settings.setValue(QStringLiteral("tags/known"), m_knownTags);
    m_settings.sync();
    publishKnownTags();
}

void FilesApp::unhideTag(const QString &tag)
{
    rereadShared();
    if (!TagLogic::hasTag(m_hiddenTags, tag))
        return;
    m_hiddenTags = TagLogic::withTag(m_hiddenTags, tag, false);
    m_settings.setValue(QStringLiteral("tags/hidden"), m_hiddenTags);
    m_settings.sync();
    emit hiddenTagsChanged();
}

void FilesApp::showTag(const QString &tag)
{
    unhideTag(tag);
    // Listed at once, not only when an item holding it is shown next.
    noteTags({tag});
}

bool FilesApp::rereadShared()
{
    // QSettings::sync() reads the file again when another process changed it (and writes what this one changed, under its
    // lock file); the lists below are then what every process sees.
    m_settings.sync();
    const QStringList known = TagLogic::displayOrder(m_settings.value(QStringLiteral("tags/known")).toStringList()).mid(0, kMaxKnownTags);
    const QStringList hidden = m_settings.value(QStringLiteral("tags/hidden")).toStringList().mid(0, kMaxHiddenTags);
    const QList<QUrl> folders = NavLogic::sidebarList(m_settings.value(QStringLiteral("sidebar/favorites")).toStringList());
    QList<QUrl> hiddenPlaces;
    for (const QString &text : m_settings.value(QStringLiteral("sidebar/hidden")).toStringList().mid(0, NavLogic::kMaxSidebarFavorites)) {
        const QUrl url = NavLogic::sidebarUrl(QUrl(text));
        if (url.isValid() && !url.scheme().isEmpty() && !hiddenPlaces.contains(url))
            hiddenPlaces.append(url);
    }
    const bool tags = known != m_knownTags;
    const bool hiddenTags = hidden != m_hiddenTags;
    const bool sidebar = folders != m_sidebarFolders || hiddenPlaces != m_sidebarHidden;
    m_knownTags = known;
    m_hiddenTags = hidden;
    m_sidebarFolders = folders;
    m_sidebarHidden = hiddenPlaces;
    if (tags)
        publishKnownTags();
    if (hiddenTags)
        emit hiddenTagsChanged();
    if (sidebar)
        m_places->setFavorites(m_sidebarFolders, m_sidebarHidden);
    return tags || hiddenTags || sidebar;
}

void FilesApp::watchSettings()
{
    // QSettings replaces its file (a new inode on each write): its folder is watched too, and a burst read once.
    m_settingsTimer.setSingleShot(true);
    m_settingsTimer.setInterval(150);
    connect(&m_settingsTimer, &QTimer::timeout, this, [this] {
        const QString file = m_settings.fileName();
        if (QFileInfo::exists(file) && !m_settingsWatcher.files().contains(file))
            m_settingsWatcher.addPath(file);
        rereadShared();
    });
    const QString file = m_settings.fileName();
    const QString folder = QFileInfo(file).absolutePath();
    QDir().mkpath(folder);
    m_settingsWatcher.addPath(folder);
    if (QFileInfo::exists(file))
        m_settingsWatcher.addPath(file);
    connect(&m_settingsWatcher, &QFileSystemWatcher::fileChanged, &m_settingsTimer, qOverload<>(&QTimer::start));
    connect(&m_settingsWatcher, &QFileSystemWatcher::directoryChanged, &m_settingsTimer, qOverload<>(&QTimer::start));
}

void FilesApp::publishKnownTags()
{
    m_places->setTags(m_knownTags);
}

void FilesApp::publishSidebar()
{
    m_settings.setValue(QStringLiteral("sidebar/favorites"), NavLogic::sidebarStored(m_sidebarFolders));
    m_settings.setValue(QStringLiteral("sidebar/hidden"), NavLogic::sidebarStored(m_sidebarHidden));
    m_settings.sync(); // at once: the other processes read it on their next change
    m_places->setFavorites(m_sidebarFolders, m_sidebarHidden);
}

void FilesApp::addToSidebar(const QList<QUrl> &urls, int position, const QUrl &fallback, const QString &token)
{
    rereadShared();
    QList<QUrl> asked;
    bool unhidden = false;
    bool listed = false; // a dropped item is a folder of Favorites already
    for (const QUrl &raw : urls) {
        const QUrl url = NavLogic::sidebarUrl(raw);
        if (m_sidebarHidden.removeAll(url) > 0) {
            unhidden = true; // a standard place removed before: listed again where it belongs
            continue;
        }
        if (m_places->inFavorites(url)) {
            listed = true;
            continue;
        }
        if (!NavLogic::sidebarCandidate(url) || asked.contains(url))
            continue;
        asked.append(url);
    }
    if (unhidden)
        publishSidebar();
    if (asked.isEmpty()) {
        // Nothing to ask about, and no folder among the items: the drop goes into the row it was made on.
        if (!unhidden && !listed && fallback.isValid() && !urls.isEmpty())
            emit sidebarDropFallback(token, urls, fallback);
        return;
    }
    // Only folders join Favorites: KIO says which items are (a link to a folder is one); nothing is read on this thread.
    struct Pending {
        QList<QUrl> urls;
        QList<bool> folders;
        int left = 0;
    };
    auto pending = std::make_shared<Pending>();
    pending->urls = asked;
    pending->folders = QList<bool>(asked.size(), false);
    pending->left = int(asked.size());
    for (int i = 0; i < asked.size(); ++i) {
        KIO::StatJob *job = KIO::stat(asked.at(i), KIO::StatJob::SourceSide, KIO::StatBasic | KIO::StatResolveSymlink, KIO::HideProgressInfo);
        attachDelegate(job); // Grassfield's delegate, no automatic error dialog: a failed stat is "not a folder"
        connect(job, &KJob::result, this, [this, job, pending, i, position, urls, fallback, token, known = unhidden || listed] {
            pending->folders[i] = !job->error() && job->statResult().isDir();
            if (--pending->left > 0)
                return;
            QList<QUrl> folders;
            for (int k = 0; k < pending->urls.size(); ++k) {
                if (pending->folders.at(k))
                    folders.append(pending->urls.at(k));
            }
            // Items with no folder among them, dropped at the edge of a place: they go into that place, as a drop in its middle
            // would (integrator review, L4: files dropped at Documents' edge were refused).
            if (folders.isEmpty() && !known && fallback.isValid()) {
                emit sidebarDropFallback(token, urls, fallback);
                return;
            }
            if (folders.size() < pending->urls.size())
                emit operationFailed(tr("Only folders can be added to the sidebar."));
            rereadShared(); // another process may have changed the list while KIO looked
            const QList<QUrl> next = NavLogic::withSidebarFolders(m_sidebarFolders, folders, position);
            if (next == m_sidebarFolders)
                return;
            m_sidebarFolders = next;
            publishSidebar();
        });
    }
}

void FilesApp::removeFromSidebar(const QUrl &raw)
{
    rereadShared();
    const QUrl url = NavLogic::sidebarUrl(raw);
    if (m_sidebarFolders.removeAll(url) > 0) {
        publishSidebar();
        return;
    }
    // A standard place: hidden (the folder and its contents are never touched).
    if (m_places->inFavorites(url) && !m_sidebarHidden.contains(url) && m_sidebarHidden.size() < NavLogic::kMaxSidebarFavorites) {
        m_sidebarHidden.append(url);
        publishSidebar();
    }
}

void FilesApp::setPlaceShown(const QUrl &raw, bool shown)
{
    rereadShared();
    const QUrl url = NavLogic::sidebarUrl(raw);
    if (shown ? m_sidebarHidden.removeAll(url) == 0 : m_sidebarHidden.contains(url) || !m_places->isStandard(url) || m_sidebarHidden.size() >= NavLogic::kMaxSidebarFavorites)
        return;
    if (!shown)
        m_sidebarHidden.append(url);
    publishSidebar();
}

void FilesApp::moveInSidebar(const QUrl &url, int position)
{
    rereadShared();
    const QList<QUrl> next = NavLogic::movedInSidebar(m_sidebarFolders, url, position);
    if (next == m_sidebarFolders)
        return;
    m_sidebarFolders = next;
    publishSidebar();
}

bool FilesApp::inSidebar(const QUrl &url) const
{
    return m_places->inFavorites(url);
}

bool FilesApp::sidebarCandidate(const QUrl &raw) const
{
    const QUrl url = NavLogic::sidebarUrl(raw);
    return NavLogic::sidebarCandidate(url) || m_sidebarHidden.contains(url);
}

void FilesApp::followAmounts(KJob *tracked, KJob *source)
{
    connect(source, &KJob::processedAmountChanged, this, [this, tracked](KJob *, KJob::Unit unit, qulonglong amount) {
        auto it = m_progress.find(tracked);
        if (it != m_progress.end() && unit == KJob::Bytes) {
            it->processed = amount;
            if (!m_progressTimer.isActive())
                m_progressTimer.start();
        }
    });
    connect(source, &KJob::totalAmountChanged, this, [this, tracked](KJob *, KJob::Unit unit, qulonglong amount) {
        auto it = m_progress.find(tracked);
        if (it != m_progress.end() && unit == KJob::Bytes)
            it->total = amount;
    });
    connect(source, &KJob::speed, this, [this, tracked](KJob *, unsigned long speed) {
        auto it = m_progress.find(tracked);
        if (it != m_progress.end())
            it->speed = speed;
    });
    connect(source, &KJob::percentChanged, this, [this, tracked](KJob *, unsigned long percent) {
        auto it = m_progress.find(tracked);
        if (it != m_progress.end()) {
            it->percent = int(percent);
            if (!m_progressTimer.isActive())
                m_progressTimer.start();
        }
    });
}

void FilesApp::forwardSubjobAmounts(const QPointer<KJob> &job, int tries)
{
    // The paste starts its copy or move from the event loop: look for it for two seconds (a paste that is a rename ends
    // before and has none).
    if (!job || !m_progress.contains(job))
        return;
    // KCompositeJob::addSubjob makes the subjob its child.
    const auto subs = job->findChildren<KIO::CopyJob *>(Qt::FindDirectChildrenOnly);
    if (!subs.isEmpty()) {
        followAmounts(job, subs.first());
        return;
    }
    if (tries > 0)
        QTimer::singleShot(50, this, [this, job, tries] { forwardSubjobAmounts(job, tries - 1); });
}

void FilesApp::markRemoteCopies(KJob *job)
{
    // A copy or move from a server, a phone or the web lands with the server's permissions and no browser's mark: the copy gets
    // the source's address (without user name or password) as its download mark, so a program among them asks before it runs.
    // Out of an archive (ADR-0089) it gets the archive's own marks, as what Expand makes does.
    auto follow = [](KIO::CopyJob *copy) {
        const auto archives = std::make_shared<QHash<QString, LaunchGuard::DownloadMarks>>();
        QObject::connect(copy, &KIO::CopyJob::copyingDone, copy, [archives](KIO::Job *, const QUrl &from, const QUrl &to, const QDateTime &, bool directory, bool) {
            if (directory || !to.isLocalFile())
                return;
            if (const QString archive = ArchiveFolder::archiveOf(from); !archive.isEmpty()) {
                if (!archives->contains(archive))
                    archives->insert(archive, LaunchGuard::downloadMarks(archive));
                if (archives->value(archive).any())
                    LaunchGuard::markFile(to.toLocalFile(), archives->value(archive));
                return;
            }
            const QByteArray origin = LaunchGuard::remoteOrigin(from);
            if (!origin.isEmpty())
                LaunchGuard::markFile(to.toLocalFile(), LaunchGuard::DownloadMarks{origin, QByteArray()});
        });
    };
    if (auto *copy = qobject_cast<KIO::CopyJob *>(job))
        follow(copy);
    else if (auto *paste = qobject_cast<KIO::PasteJob *>(job))
        connect(paste, &KIO::PasteJob::copyJobStarted, this, follow);
}

void FilesApp::track(KJob *job, const QString &activity, const QString &verb, const QList<QUrl> &sources, const QUrl &destination)
{
    markRemoteCopies(job);
    m_jobs.append(job);
    m_activity = activity;
    m_activityPercent = -1;
    emit activityChanged();
    JobProgress progress;
    progress.id = m_nextJobId++;
    progress.activity = activity;
    // The Copy window names what the user asked for and where it goes; KIO's own item and destination change with every
    // file of a folder ("Copying “faaabgd” to “big”" while it copies the folder “big” to “Docs”).
    progress.count = int(sources.size());
    if (!sources.isEmpty() && !verb.isEmpty()) {
        progress.verb = verb;
        progress.item = sources.first().fileName();
        progress.destination = destination.adjusted(QUrl::StripTrailingSlash).fileName();
    }
    m_progress.insert(job, progress);
    m_progressTimer.start();
    connect(job, &KJob::description, this, [this, job](KJob *, const QString &title, const QPair<QString, QString> &source, const QPair<QString, QString> &destination) {
        auto it = m_progress.find(job);
        if (it == m_progress.end())
            return;
        // A job that was given its words keeps them (KIO's change with each step: "Creating directory", each file).
        if (it->count == 0) {
            it->verb = title;
            it->item = QUrl(source.second).fileName();
            const QUrl to(destination.second);
            it->destination = to.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash).fileName();
        }
        if (!m_progressTimer.isActive())
            m_progressTimer.start();
    });
    followAmounts(job, job);
    // A paste is a job of its own that forwards no amounts (KIO::PasteJob): the copy or move it runs inside does. PasteJob says
    // when it starts that job (copyJobStarted), however late: looking for it for a while missed a copy that a busy machine
    // started after two seconds, and its window then showed no amounts at all. A paste that is a rename, or of data, has none.
    if (auto *paste = qobject_cast<KIO::PasteJob *>(job)) {
        connect(paste, &KIO::PasteJob::copyJobStarted, this, [this, tracked = QPointer<KJob>(job)](KIO::CopyJob *copy) {
            if (!tracked || !copy)
                return;
            // Stopped before it had started its copy: KIO starts it all the same, a moment later. It is held, then stopped too.
            if (!m_progress.contains(tracked)) {
                copy->suspend();
                QTimer::singleShot(0, copy, [copy] { copy->kill(); });
                return;
            }
            followAmounts(tracked, copy);
            countDone(tracked, copy);
            // Paused, or waiting for its turn, before it had started its copy.
            if (tracked->isSuspended())
                copy->suspend();
        });
    } else if (auto *copy = qobject_cast<KIO::CopyJob *>(job)) {
        countDone(job, copy);
    } else if (!qobject_cast<FolderSync *>(job)) { // it adds up its copies itself (runSync)
        forwardSubjobAmounts(job, 40);
    }
    connect(job, &QObject::destroyed, this, [this, job, id = progress.id] {
        m_progress.remove(job);
        m_transfers.remove(id);
        applyTransfers();
    });
    connect(job, &KJob::percentChanged, this, [this, job](KJob *, unsigned long percent) {
        if (!m_jobs.isEmpty() && m_jobs.last() == job) {
            m_activityPercent = int(percent);
            emit activityChanged();
        }
    });
    connect(job, &KJob::result, this, [this, job, id = progress.id] {
        // An action of the person says it in a sheet, with what it wrote (startUserAction).
        if (job->error() && job->error() != KIO::ERR_USER_CANCELED && !qobject_cast<ActionJob *>(job))
            emit operationFailed(job->errorString());
        m_jobs.removeAll(job);
        m_jobs.removeIf([](const QPointer<KJob> &p) { return p.isNull(); });
        m_activity = m_jobs.isEmpty() && m_archiveJobs.isEmpty() ? QString() : m_activity;
        m_activityPercent = -1;
        emit activityChanged();
        const JobProgress p = m_progress.take(job);
        // One the person stopped needs no report: they know it did not end.
        if (p.left > 0 && !job->error()) {
            m_reports.append(QVariantMap{{QStringLiteral("id"), int(id)},
                                         {QStringLiteral("title"), FileLogic::reportTitle(p.left, p.move)},
                                         {QStringLiteral("detail"), FileLogic::reportDetail(p.done, p.move, p.item, p.count, p.destination)},
                                         {QStringLiteral("left"), p.left},
                                         {QStringLiteral("items"), p.leftItems}});
            emit reportsChanged();
        }
        m_transfers.remove(id);
        applyTransfers();
    });
}

KJob *FilesApp::trackedJob(KJob *job) const
{
    for (QObject *o = job; o; o = o->parent()) {
        if (auto *j = qobject_cast<KJob *>(o); j && m_progress.contains(j))
            return j;
    }
    return nullptr;
}

void FilesApp::countDone(KJob *tracked, KIO::CopyJob *copy)
{
    if (const auto it = m_progress.find(tracked); it != m_progress.end())
        it->move = copy->operationMode() == KIO::CopyJob::Move;
    const auto count = [this, tracked] {
        if (const auto it = m_progress.find(tracked); it != m_progress.end())
            ++it->done;
    };
    // A folder counts by what it holds, unless it went in one piece (a rename).
    connect(copy, &KIO::CopyJob::copyingDone, this, [count](KIO::Job *, const QUrl &, const QUrl &, const QDateTime &, bool directory, bool renamed) {
        if (!directory || renamed)
            count();
    });
    connect(copy, &KIO::CopyJob::copyingLinkDone, this, count);
}

void FilesApp::leftBehind(KJob *job, const QUrl &source, const QString &reason)
{
    const auto it = m_progress.find(trackedJob(job));
    if (it == m_progress.end())
        return;
    if (++it->left > kReportItems)
        return;
    const QString name = source.isEmpty() ? reason : source.adjusted(QUrl::StripTrailingSlash).fileName(); // as it is: the window writes it out
    it->leftItems.append(QVariantMap{{QStringLiteral("name"), name}, {QStringLiteral("url"), source}, {QStringLiteral("reason"), source.isEmpty() ? QString() : tr("The name was taken")}});
}

void FilesApp::dismissReport(int id)
{
    if (m_reports.removeIf([id](const QVariant &r) { return r.toMap().value(QStringLiteral("id")).toInt() == id; }) > 0)
        emit reportsChanged();
}

void FilesApp::dismissReports()
{
    if (m_reports.isEmpty())
        return;
    m_reports.clear();
    emit reportsChanged();
}
