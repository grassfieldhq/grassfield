#include "foldermodel.h"
#include "listingmodel.h"

#include "applicationslogic.h"
#include "archivefolder.h"
#include "filelogic.h"
#include "filesearch.h"
#include "glancewire.h"
#include "folderstylestore.h"
#include "fskind.h"
#include "gitwatch.h"
#include "imageproviders.h"
#include "imagesize.h"
#include "kiopromptlogic.h"
#include "launchguard.h"
#include "navlogic.h"
#include "phonelogic.h"
#include "recents.h"
#include "runmode.h"
#include "searchlogic.h"
#include "sharedlogic.h"
#include "taglogic.h"
#include "tagsearch.h"
#include "tagstore.h"

#include <QAbstractListModel>
#include <QDBusConnection>
#include <QDebug>
#include <QDeadlineTimer>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QGuiApplication>
#include <QLoggingCategory>
#include <QIcon>
#include <QImage>
#include <QLocale>
#include <QMimeDatabase>
#include <QMimeType>
#include <QPointer>
#include <QScopedValueRollback>
#include <QStandardPaths>
#include <memory>
#include <utility>
#include <QThread>

#include <KApplicationTrader>
#include <KDirLister>
#include <KDirNotify>
#include <KIO/FileSystemFreeSpaceJob>
#include <KIO/Job>
#include <KIO/PreviewJob>
#include <KIO/StatJob>
#include <KIO/UDSEntry>
#include <KProtocolInfo>

#include <sys/stat.h>

// QT_LOGGING_RULES="grassfield.files.debug=true": listing times, selection and expectation traces.
Q_LOGGING_CATEGORY(lcFiles, "grassfield.files", QtInfoMsg)

namespace
{
constexpr int kSelectionBulkThreshold = 64;
// How long the changes of the items are gathered before the selection is measured again.
constexpr int kSelectedSizeMs = 250;
// A listing under way fills the list when its items pause for kGatherQuietMs, and at the latest kGatherMs after the first one that
// waits: the delay after which a folder still empty shows its wait (files.loadingDelay), so that one never comes over a folder being
// read. Most folders are read whole before that: they show once.
constexpr int kGatherQuietMs = 50;
constexpr int kGatherMs = 500;
constexpr int kGatherMaxMs = 2000;
constexpr int kManyRows = 256;
constexpr int kPreviewBatchDelayMs = 30;
// One PreviewJob never holds more than this many items (how many thumbnails are kept: ThumbnailLru::capacityFor).
constexpr int kPreviewBatchSize = 32;
// An expected item that has not appeared by then (failed or slow job) no longer steers the selection.
constexpr int kExpectationLifetimeMs = 10000;

// An application's icon: a theme icon name as is; an absolute path only when it passes the shell's rules for an Icon= file
// (ApplicationsLogic::safeIconFile: a regular file within the size cap under the allowed roots, never a FIFO or a device,
// which the image provider would block the GUI thread on); anything else (a missing or unknown icon) the generic application
// icon.
QString applicationIconName(const QString &name)
{
    static const QStringList roots = ApplicationsLogic::iconRoots();
    if (name.startsWith(QLatin1Char('/'))) {
        const QString file = ApplicationsLogic::safeIconFile(name, roots);
        if (!file.isEmpty())
            return file;
    } else if (!name.isEmpty() && QIcon::hasThemeIcon(name)) {
        return name;
    }
    return QIcon::hasThemeIcon(QStringLiteral("application-x-executable")) ? QStringLiteral("application-x-executable") : QStringLiteral("text-x-generic");
}

QString resolvedIconName(const KFileItem &item)
{
    // Cache per icon name: QIcon::hasThemeIcon walks the theme directories.
    static QHash<QString, QString> cache;
    const QString name = item.iconName();
    const auto it = cache.constFind(name);
    if (it != cache.cend())
        return *it;
    QString resolved = name;
    if (name.isEmpty() || !QIcon::hasThemeIcon(name)) {
        const QString generic = item.currentMimeType().genericIconName();
        if (!generic.isEmpty() && QIcon::hasThemeIcon(generic))
            resolved = generic;
        else
            resolved = item.isDir() ? QStringLiteral("folder") : QStringLiteral("text-x-generic");
    }
    cache.insert(name, resolved);
    return resolved;
}

// Only the fields the active key compares: lessThan runs O(n log n) times while a folder is listed,
// and the MIME comment is a database lookup.
// An item's MIME type name without sniffing its content on the GUI thread: the lister resolves types lazily
// (setDelayedMimeTypes); until an item's type is known, the extension/name guess (memoized per file name: the glob lookup
// is ~100 us and sorting asks O(n log n) times).
QString mimeNameOf(const KFileItem &item)
{
    if (item.isMimeTypeKnown())
        return item.mimetype();
    static QHash<QString, QString> guesses;
    static const QMimeDatabase db;
    const QString name = item.name();
    auto it = guesses.constFind(name);
    if (it == guesses.cend()) {
        if (guesses.size() > 50000)
            guesses.clear();
        it = guesses.insert(name, db.mimeTypeForFile(name, QMimeDatabase::MatchExtension).name());
    }
    return *it;
}

// A MIME type's comment, its name followed by its ancestors, and the name of the application that opens it by
// default: memoized per type (KApplicationTrader reads the service database).
struct MimeFacts {
    QString comment;
    QStringList lineage;
    QString application;
};

const MimeFacts &mimeFacts(const QString &name)
{
    static QHash<QString, MimeFacts> facts;
    auto it = facts.constFind(name);
    if (it == facts.cend()) {
        static const QMimeDatabase db;
        const QMimeType type = db.mimeTypeForName(name);
        MimeFacts f;
        f.comment = type.comment();
        f.lineage = QStringList{type.name()} + type.allAncestors();
        const KService::Ptr service = KApplicationTrader::preferredService(type.name());
        f.application = service ? service->name() : QString();
        it = facts.insert(name, f);
    }
    return *it;
}

struct PreviewMimes {
    QSet<QString> exact;
    QStringList prefixes; // "image/" for "image/*"
};

const PreviewMimes &previewMimes()
{
    static const PreviewMimes mimes = [] {
        PreviewMimes m;
        const QStringList all = KIO::PreviewJob::supportedMimeTypes();
        for (const QString &mime : all) {
            if (mime.endsWith(QLatin1String("/*")))
                m.prefixes << mime.chopped(1);
            else
                m.exact.insert(mime);
        }
        return m;
    }();
    return mimes;
}

const QStringList &previewPlugins()
{
    // Every installed thumbnailer (kf6/thumbcreator plugins and freedesktop .thumbnailer entries).
    static const QStringList plugins = KIO::PreviewJob::availablePlugins();
    return plugins;
}
} // namespace

// The keys of a whole sort, for as long as it lasts: a sort compares each row many times.
class FolderModel::SortKeys
{
public:
    explicit SortKeys(FolderModel *model)
        : m_keys(model->m_sortKeys)
    {
        const ListingModel *rows = model->rows();
        const auto key = FileLogic::SortKey(model->m_sortKey);
        m_keys.reserve(size_t(rows->rowCount()));
        for (int row = 0; row < rows->rowCount(); ++row) {
            const KFileItem item = rows->item(row);
            m_keys.push_back({model->sortEntry(item, key), model->grouped() ? model->groupFor(rows->item(rows->topmost(row))) : FileLogic::Group(), model->m_collator.sortKey(item.text())});
        }
    }
    ~SortKeys() { std::vector<SortKey>().swap(m_keys); }
    Q_DISABLE_COPY(SortKeys)

private:
    std::vector<SortKey> &m_keys;
};

FolderModel::FolderModel(QObject *parent)
    : QSortFilterProxyModel(parent)
{
    m_folder = new ListingModel(this);
    m_lister = new KDirLister(this);
    m_results = new ListingModel(this);
    m_appsTimer.setSingleShot(true);
    m_appsTimer.setInterval(400);
    connect(&m_appsWatcher, &QFileSystemWatcher::directoryChanged, this, [this] { m_appsTimer.start(); });
    connect(&m_appsTimer, &QTimer::timeout, this, [this] {
        if (isApplications())
            loadApplications();
    });

    // Before the proxy's own connections (setSourceModel): the items that changed are grouped afresh when they are sorted again.
    // Items that go, and the old names of renamed ones, leave the cache too: a new item at the same URL is grouped afresh.
    for (ListingModel *rows : {m_folder, m_results}) {
        connect(rows, &QAbstractItemModel::dataChanged, this, [this, rows](const QModelIndex &topLeft, const QModelIndex &bottomRight) {
            for (int row = topLeft.row(); row <= bottomRight.row(); row++)
                forgetSorted(rows->item(row).url());
        });
        connect(rows, &QAbstractItemModel::rowsAboutToBeRemoved, this, [this, rows](const QModelIndex &, int first, int last) {
            for (int row = first; row <= last; row++)
                forgetSorted(rows->item(row).url());
        });
    }
    m_gatherTimer.setSingleShot(true);
    m_gatherWaitMs = kGatherMs;
    connect(&m_gatherTimer, &QTimer::timeout, this, &FolderModel::fill);
    listInto(m_lister, nullptr);
    connect(m_lister, qOverload<>(&KCoreDirLister::clear), this, [this] {
        for (const ListingModel::Branch *branch : m_folder->branches()) {
            branch->lister->disconnect(this);
            branch->lister->deleteLater();
        }
        m_gathered.clear();
        m_folder->clear();
    });
    m_dayTimer.setSingleShot(true);
    connect(&m_dayTimer, &QTimer::timeout, this, &FolderModel::regroupForNewDay);
    m_refreshTimer.setInterval(kRefreshMs);
    connect(&m_refreshTimer, &QTimer::timeout, this, &FolderModel::refreshRemote);
    connect(this, &FolderModel::selectionChanged, this, [this] {
        m_selectedSizeTimer.stop();
        m_selectedSize.reset();
        emit selectedSizeChanged();
    });
    // An item that grows while it is selected (a download): the total follows. The rows can change one by one, so their
    // changes are gathered. A change of named roles is never one of size.
    m_selectedSizeTimer.setSingleShot(true);
    m_selectedSizeTimer.setInterval(kSelectedSizeMs);
    connect(&m_selectedSizeTimer, &QTimer::timeout, this, [this] {
        m_selectedSize.reset();
        emit selectedSizeChanged();
    });
    connect(this, &QAbstractItemModel::dataChanged, this, [this](const QModelIndex &, const QModelIndex &, const QList<int> &roles) {
        if (roles.isEmpty() && !m_selected.isEmpty() && !m_selectedSizeTimer.isActive())
            m_selectedSizeTimer.start();
    });
    if (qGuiApp) {
        // Files in the background updates nothing; back in front, a server folder is updated at once.
        connect(qGuiApp, &QGuiApplication::applicationStateChanged, this, [this](Qt::ApplicationState state) {
            if (state != Qt::ApplicationActive) {
                m_refreshTimer.stop();
                return;
            }
            updateRefreshTimer();
            refreshRemote();
            // Meanwhile a file of a folder that is not shown may have changed, or a project been made here: nothing tells.
            followGit(true);
            if (m_git && !m_gitFolder.isEmpty())
                m_git->ask();
        });
    }
    connect(FsKindCache::instance(), &FsKindCache::known, this, &FolderModel::probeAnswered);
    setSourceModel(m_folder);
    setDynamicSortFilter(true);

    // The C locale collator has no numeric ("file2" < "file10") mode.
    QLocale locale;
    if (locale.language() == QLocale::C)
        locale = QLocale(QLocale::English, QLocale::UnitedStates);
    m_collator = QCollator(locale);
    m_collator.setNumericMode(true);
    m_collator.setCaseSensitivity(Qt::CaseInsensitive);
    sort(0, Qt::AscendingOrder);
    // Rows that come, go or change may change the groups (the list view's sections follow GroupRole by themselves).
    connect(this, &QAbstractItemModel::rowsInserted, this, &FolderModel::groupsDirty);
    connect(this, &QAbstractItemModel::rowsRemoved, this, &FolderModel::groupsDirty);
    connect(this, &QAbstractItemModel::modelReset, this, &FolderModel::groupsDirty);
    connect(this, &QAbstractItemModel::layoutChanged, this, &FolderModel::groupsDirty);
    connect(this, &QAbstractItemModel::dataChanged, this, [this](const QModelIndex &, const QModelIndex &, const QList<int> &roles) {
        // Selection, thumbnails, picture sizes and folder looks do not move an item to another group.
        if (grouped() && !roles.contains(SelectedRole) && !roles.contains(ThumbnailRole) && !roles.contains(LargeThumbnailRole)
            && !roles.contains(DimensionsRole) && !roles.contains(GitSignRole) && roles != QList<int>{SizeTextRole})
            groupsDirty();
    });

    connect(m_lister, &KCoreDirLister::started, this, [this] {
        m_loading = true;
        setError(QString());
        m_listTimer.start();
        emit loadingChanged();
    });
    connect(m_lister, qOverload<>(&KCoreDirLister::completed), this, [this] {
        qCDebug(lcFiles) << "listed" << m_url.toDisplayString() << rowCount() << "items in" << m_listTimer.elapsed() << "ms";
        m_loading = false;
        const bool again = std::exchange(m_listed, true);
        if (std::exchange(m_gitStale, false) && again && m_git)
            m_git->ask();
        emit loadingChanged();
        emit rootChanged();
        refreshFreeSpace();
    });
    connect(m_lister, qOverload<>(&KCoreDirLister::canceled), this, [this] {
        // A server's question (a password, whether it is the right one) was closed: KIO reports it as a listing that was stopped, never as
        // an error, and an empty folder is what stayed. It was not opened (R-6.13.3).
        if (!m_listed && sourceModel() == m_folder && m_error.isEmpty() && onServer())
            setError(tr("The connection was cancelled."), QString(), true);
        m_loading = false;
        emit loadingChanged();
    });
    m_folderCounts = new FolderCounts(this);
    // The views read again the rows they show; looking for each folder's row would walk the whole listing each time.
    connect(m_folderCounts, &FolderCounts::counted, this, [this] {
        if (rowCount() > 0)
            emit dataChanged(index(0, 0), index(rowCount() - 1, 0), {SizeTextRole});
    });
    // A listing that failed: a written sentence for its kind (KioPromptLogic::folderError), KIO's own text to the journal and to
    // errorDetail (the view's Show Details), never on screen as the message (UI audit 2026-12-09, section 10.6).
    connect(m_lister, &KCoreDirLister::jobError, this, [this](KIO::Job *job) {
        if (!job)
            return;
        const QString said = job->errorString();
        qWarning().noquote() << "files: listing" << m_url.toDisplayString() << "failed:" << job->error() << said;
        QString sentence = ArchiveFolder::isInside(m_url) && job->error() != KIO::ERR_ABORTED && job->error() != KIO::ERR_DOES_NOT_EXIST
                             ? tr("This archive can’t be read: it may be damaged, or protected by a password.")
                             : PhoneLogic::trouble(job->error(), m_url);
        if (sentence.isEmpty())
            sentence = KioPromptLogic::folderError(job->error());
        if (!sentence.isEmpty())
            setError(sentence, said, true);
    });
    connect(m_lister, qOverload<const QUrl &, const QUrl &>(&KCoreDirLister::redirection), this, [this](const QUrl &, const QUrl &to) {
        if (to != m_url) {
            const QUrl from = std::exchange(m_url, to);
            emit urlChanged();
            emit sentTo(from, to);
        }
    });

    // Everything that reacts to a structural change runs after the views have processed it. These
    // connections are made before any view connects, so a synchronous reaction would reach QML
    // (count, currentRow -> GridView.currentIndex, selection dataChanged) while the views still hold
    // the previous rows, which shows up as duplicated or stale delegates.
    m_expectTimer.setSingleShot(true);
    m_expectTimer.setInterval(0);
    connect(&m_expectTimer, &QTimer::timeout, this, &FolderModel::checkExpected);
    const auto queueCheck = [this] {
        if ((!m_expected.isEmpty() || !m_expectedAlone.isEmpty()) && !m_checkingExpected)
            m_expectTimer.start();
    };
    m_attrTimer.setSingleShot(true);
    connect(&m_attrTimer, &QTimer::timeout, this, &FolderModel::revalidateStyles);
    // 200 ms of quiet, at the latest kAttrMaxWaitMs after the first change of a burst: steady activity in the folder (a
    // change every 50 ms) must not postpone showing a look set from outside for ever.
    connect(&m_attrTimer, &QTimer::timeout, this, [this] { m_attrBurst.invalidate(); });
    connect(&m_attrWatcher, &QFileSystemWatcher::directoryChanged, this, [this] {
        if (!m_attrBurst.isValid())
            m_attrBurst.start();
        m_attrTimer.start(FolderStyleLogic::debounceDelay(kAttrQuietMs, kAttrMaxWaitMs, m_attrBurst.elapsed()));
    });
    m_structureTimer.setSingleShot(true);
    m_structureTimer.setInterval(0);
    connect(&m_structureTimer, &QTimer::timeout, this, [this] {
        emit countChanged();
        emit currentRowChanged();
    });
    const auto queueStructure = [this, queueCheck] {
        m_structureTimer.start();
        queueCheck();
    };
    connect(this, &QAbstractItemModel::rowsInserted, this, queueStructure);
    connect(this, &QAbstractItemModel::rowsRemoved, this, queueStructure);
    connect(this, &QAbstractItemModel::rowsMoved, this, queueStructure);
    connect(this, &QAbstractItemModel::modelReset, this, queueStructure);
    connect(this, &QAbstractItemModel::layoutChanged, this, queueStructure);
    // A renamed item is refreshed in place (no insertion) and may move when re-sorted.
    connect(this, &QAbstractItemModel::dataChanged, this, queueCheck);

    for (ThumbChannel *channel : {&m_small, &m_large}) {
        channel->timer.setSingleShot(true);
        channel->timer.setInterval(kPreviewBatchDelayMs);
        connect(&channel->timer, &QTimer::timeout, this, [this, channel] { startPreviews(*channel); });
    }

    // Tags seen on shown rows are reported in one batch per event loop turn (data() is const and runs per delegate).
    m_seenTimer.setSingleShot(true);
    m_seenTimer.setInterval(0);
    connect(&m_seenTimer, &QTimer::timeout, this, [this] {
        const QStringList tags(m_seenPending.cbegin(), m_seenPending.cend());
        m_seenPending.clear();
        if (!tags.isEmpty())
            emit tagsSeen(tags);
    });

    // The tag search of a search location; the runner drops every batch of a superseded search.
    m_search = new SearchRunner(this);
    connect(m_search, &SearchRunner::found, this, &FolderModel::addResults);
    connect(m_search, &SearchRunner::done, this, [this](bool limited, int visited) {
        qCDebug(lcFiles) << "tag search" << m_url.toDisplayString() << rowCount() << "matches," << visited << "entries visited, limited" << limited << "in" << m_listTimer.elapsed() << "ms";
        m_searchLacks = limited ? FileSearch::TooManyItems : 0;
        m_loading = false;
        emit loadingChanged();
    });
    // The search of a search location (ADR-0027), the same way.
    m_fileSearch = new FileSearchRunner(this);
    connect(m_fileSearch, &FileSearchRunner::found, this, &FolderModel::addResults);
    connect(m_fileSearch, &FileSearchRunner::done, this, [this](int backend, int lacks) {
        qCDebug(lcFiles) << "search" << m_url.toDisplayString() << rowCount() << "matches, backend" << backend << "lacks" << lacks << "in" << m_listTimer.elapsed() << "ms";
        m_searchLacks = lacks;
        m_searchBackend = backend;
        m_loading = false;
        emit loadingChanged();
    });
}

FolderModel::~FolderModel()
{
    stopSearch();
    clearAllPreviews();
    // A walk of the applications still running needs no wait here (it owns its data and its answer is dropped through the
    // QPointer); main.cpp joins it at quit.
    // The views go first; nothing may reach them while this object is half destroyed.
    m_seenTimer.stop();
}

void FolderModel::setUrl(const QUrl &url)
{
    const bool search = TagLogic::isSearchUrl(url) || Recents::isRecentsUrl(url) || SearchLogic::isSearchUrl(url);
    const bool applications = ApplicationsLogic::isLocationUrl(url);
    // trash:/// is listed as trash:/ (NavLogic::canonicalUrl): the address kio_trash announces its changes under.
    const QUrl clean = search         ? url
                       : applications ? ApplicationsLogic::locationUrl()
                                      : NavLogic::canonicalUrl(url).adjusted(QUrl::StripTrailingSlash | QUrl::NormalizePathSegments);
    if (clean == m_url && (search || applications || m_lister->url().isValid()))
        return;
    m_url = clean;
    if (m_archiveCheck)
        m_archiveCheck->store(true);
    m_archiveCheck.reset();
    applySelection({});
    m_expandAgain.clear();
    collapseAll();
    m_gathered.clear();
    m_current.clear();
    m_anchor.clear();
    m_expected.clear();
    m_expectedAlone.clear();
    m_renameUrl.clear();
    clearAllPreviews();
    m_tags.clear();
    m_comments.clear();
    m_styles.clear();
    m_dimensions.clear();
    m_folderCounts->clear();
    clearGroupCache();
    setError(QString());
    m_listed = false;
    m_freeSpace = -1;
    emit freeSpaceChanged();
    stopSearch();
    stopRecents();
    ++m_appsGeneration; // an Applications build still running is of no use now
    if (search) {
        // The folder listing stops; the matches of the search (or the recent files) are the rows.
        m_lister->stop();
        m_results->clear();
        if (sourceModel() != m_results)
            setSourceModel(m_results);
        if (Recents::isRecentsUrl(m_url))
            startRecents();
        else
            startSearch();
    } else if (applications) {
        // The folder listing stops; the installed applications are the rows.
        m_lister->stop();
        m_results->clear();
        if (sourceModel() != m_results)
            setSourceModel(m_results);
        loadApplications();
    } else if (m_url.isLocalFile() && LaunchGuard::insideStaging(m_url.toLocalFile())) {
        // An Expand or Compress staging folder (".grassfield-expand-…"): its files are not marked yet (second counter-review
        // of fd5823de, m2). Nothing is listed there. A link into one is found by the folder's probe (probeAnswered).
        refuseStaging();
    } else if (ArchiveFolder::isInside(m_url)) {
        enterArchive();
    } else {
        if (sourceModel() != m_folder)
            setSourceModel(m_folder);
        m_results->clear();
        m_apps.clear();
        // A local folder may come from KIO's cache of recent listings (3 minutes): KDirWatch keeps a cached folder up to date.
        // Nothing watches the others (the Trash, a server): a copy kept there can be minutes old (audit 2026-11-30, 3.2: an
        // emptied Trash still listed its items when opened again), so they are always listed afresh.
        m_lister->openUrl(m_url, m_url.isLocalFile() ? KDirLister::NoFlags : KDirLister::Reload);
    }
    m_trashStatAgain = false;
    // The shown folder's file system is probed off the GUI thread (audit F2): nothing here resolves its path or watches it;
    // probeAnswered does, once the kind is known (at once when a recent probe of this folder answered already).
    m_localDir = !search && !applications && m_url.isLocalFile() ? m_url.toLocalFile() : QString();
    m_waitingKind.clear();
    m_gitStale = false;
    followGit();
    watchApplications();
    watchShownFolder();
    if (!m_localDir.isEmpty()) {
        FsKindCache *kinds = FsKindCache::instance();
        if (kinds->kindOf(m_localDir) != FsKind::Kind::Unknown || !kinds->canonicalOf(m_localDir).isEmpty())
            probeAnswered(m_localDir);
    }
    updateRefreshTimer();
    emit urlChanged();
    emit expandableChanged();
    emit rootChanged();
    emit currentRowChanged();
}

bool FolderModel::isSearch() const
{
    return TagLogic::isSearchUrl(m_url) || isRecents() || isFileSearch();
}

bool FolderModel::isFileSearch() const
{
    return SearchLogic::isSearchUrl(m_url);
}

QUrl FolderModel::searchBase() const
{
    if (isFileSearch()) {
        const auto query = SearchLogic::fromUrl(m_url);
        if (query && !query->inComputer())
            return query->folder;
        const QString root = grassfield::apps::runmode::devValue("SEARCH_ROOT");
        return QUrl::fromLocalFile(root.isEmpty() ? QDir::homePath() : root);
    }
    return TagLogic::searchFolder(m_url);
}

QString FolderModel::searchLack() const
{
    if (m_searchLacks & FileSearch::NoContents) {
        const auto query = SearchLogic::fromUrl(m_url);
        // In a folder the text files can be read (FileSearch::readTexts); the whole home would take minutes.
        return query && query->inComputer() && !QStandardPaths::findExecutable(QStringLiteral("rg")).isEmpty()
            ? tr("Text files can be searched in a folder. In the whole home folder, it needs the search index (localsearch), which isn’t available.")
            : tr("Searching the contents of files needs the search index (localsearch), which isn’t available.");
    }
    if (m_searchLacks & FileSearch::TooManyResults)
        return tr("Only the first %1 results are shown: add words or rules to narrow the search.").arg(QLocale().toString(FileSearch::kMaxResults));
    if (m_searchLacks & FileSearch::TooManyItems)
        return tr("The search stopped before the end, there are too many items here: search in a smaller folder to see everything.");
    if (m_searchLacks & FileSearch::OnlyTexts)
        return tr("Only text files were read: other documents need the search index (localsearch).");
    return QString();
}

bool FolderModel::searchUnanswered() const
{
    return m_searchLacks & FileSearch::NoContents;
}

bool FolderModel::isRecents() const
{
    return Recents::isRecentsUrl(m_url);
}

void FolderModel::startRecents()
{
    const quint64 generation = ++m_recentsGeneration;
    if (!m_recentsWatcher) {
        m_recentsWatcher = new QFileSystemWatcher(this);
        // Applications rewrite the file (a new inode): the folder is watched too. A burst of changes reads it once.
        m_recentsTimer.setSingleShot(true);
        m_recentsTimer.setInterval(300);
        connect(&m_recentsTimer, &QTimer::timeout, this, [this] {
            if (isRecents())
                startRecents();
        });
        connect(m_recentsWatcher, &QFileSystemWatcher::fileChanged, &m_recentsTimer, qOverload<>(&QTimer::start));
        connect(m_recentsWatcher, &QFileSystemWatcher::directoryChanged, &m_recentsTimer, qOverload<>(&QTimer::start));
    }
    const QString file = Recents::xbelPath();
    m_recentsWatcher->removePaths(m_recentsWatcher->files() + m_recentsWatcher->directories());
    if (QFileInfo::exists(file))
        m_recentsWatcher->addPath(file);
    if (QFileInfo::exists(QFileInfo(file).absolutePath()))
        m_recentsWatcher->addPath(QFileInfo(file).absolutePath());
    watchChanges();
    m_listTimer.start();
    m_loading = true;
    emit loadingChanged();
    auto *loader = new RecentsLoader(generation, file, Recents::renamed());
    connect(loader, &RecentsLoader::loaded, this, [this](quint64 gen, const QStringList &paths, const QVariantList &used) {
        if (gen != m_recentsGeneration || !isRecents())
            return;
        m_recentTimes.clear();
        for (int i = 0; i < paths.size() && i < used.size(); ++i)
            m_recentTimes.insert(QUrl::fromLocalFile(paths.at(i)), used.at(i).toDateTime());
        // The list as it is now: files that left it go, new ones come (the selection keeps what is still listed).
        QList<QUrl> gone;
        const QSet<QString> now(paths.cbegin(), paths.cend());
        for (int row = 0; row < m_results->rowCount(); ++row) {
            const KFileItem item = m_results->item(row);
            if (!now.contains(item.localPath()))
                gone.append(item.url());
        }
        removeResults(gone);
        QStringList fresh;
        for (const QString &path : paths) {
            if (m_results->rowOf(QUrl::fromLocalFile(path)) < 0)
                fresh.append(path);
        }
        addResults(fresh);
        clearGroupCache();
        sortAgain();
        qCDebug(lcFiles) << "recents" << rowCount() << "files in" << m_listTimer.elapsed() << "ms";
        m_loading = false;
        emit loadingChanged();
    });
    connect(loader, &QThread::finished, loader, &QObject::deleteLater);
    loader->start();
}

void FolderModel::stopRecents()
{
    // A load in flight finishes on its own; its result is dropped (generation).
    ++m_recentsGeneration;
    m_recentTimes.clear();
    m_recentsTimer.stop();
    if (m_recentsWatcher)
        m_recentsWatcher->removePaths(m_recentsWatcher->files() + m_recentsWatcher->directories());
}

void FolderModel::setSortKey(int key)
{
    key = qBound(0, key, FileLogic::kSortKeyCount - 1);
    if (key == m_sortKey)
        return;
    m_sortKey = key;
    QElapsedTimer sortTimer;
    sortTimer.start();
    sortAgain();
    qCDebug(lcFiles) << "sorted by key" << key << rowCount() << "items in" << sortTimer.elapsed() << "ms";
    emit sortChanged();
}

void FolderModel::setSortDescending(bool descending)
{
    if (descending == m_descending)
        return;
    m_descending = descending;
    sortAgain();
    emit sortChanged();
}

void FolderModel::setFoldersFirst(bool on)
{
    if (on == m_foldersFirst)
        return;
    m_foldersFirst = on;
    sortAgain();
    emit sortChanged();
}

bool FolderModel::showHidden() const
{
    return m_lister->showHiddenFiles();
}

void FolderModel::setShowHidden(bool on)
{
    if (on == m_lister->showHiddenFiles())
        return;
    m_lister->setShowHiddenFiles(on);
    m_lister->emitChanges();
    for (const ListingModel::Branch *branch : m_folder->branches()) {
        branch->lister->setShowHiddenFiles(on);
        branch->lister->emitChanges();
    }
    // A folder's number of items counts them too, or no longer does.
    if (rowCount() > 0)
        emit dataChanged(index(0, 0), index(rowCount() - 1, 0), {SizeTextRole});
    emit showHiddenChanged();
}

void FolderModel::setFilterText(const QString &text)
{
    if (text == m_filterText)
        return;
    // Letters added only take rows away; else rows come back, to sort.
    std::optional<SortKeys> keys;
    if (!text.contains(m_filterText, Qt::CaseInsensitive) && rows()->rowCount() >= kManyRows)
        keys.emplace(this);
    beginFilterChange();
    m_filterText = text;
    endFilterChange(QSortFilterProxyModel::Direction::Rows);
    emit filterTextChanged();
}

int FolderModel::currentRow() const
{
    return m_current.isEmpty() ? -1 : rowForUrl(m_current);
}

bool FolderModel::writable() const
{
    // Nothing can be created in a trash or a tag search (its items keep their own folders).
    if (isTrash() || isSearch() || isApplications())
        return false;
    const KFileItem root = m_lister->rootItem();
    return !root.isNull() && root.isWritable();
}

QString FolderModel::title() const
{
    if (isApplications())
        return tr("Applications");
    if (isRecents())
        return tr("Recents");
    if (isFileSearch()) {
        // The scope in the title, by the name the scope bar gives it.
        const auto query = SearchLogic::fromUrl(m_url);
        if (query && !query->inComputer())
            return tr("Searching “%1”").arg(FileLogic::displayName(QFileInfo(query->folder.toLocalFile()).fileName()));
        return tr("Searching “%1”").arg(tr("Home"));
    }
    if (isSearch())
        return TagLogic::displayName(TagLogic::searchTag(m_url));
    if (const QList<FileLogic::Segment> phone = PhoneLogic::segments(m_url); !phone.isEmpty())
        return phone.last().label;
    const QList<FileLogic::Segment> segments = FileLogic::pathSegments(m_url, QDir::homePath(), tr("Computer"), tr("Trash"), tr("Network"), tr("Shared Folders"));
    return segments.isEmpty() ? m_url.toDisplayString() : segments.last().label;
}

void FolderModel::setPreviewSize(int size)
{
    size = qBound(32, size, 512);
    if (size == m_small.size)
        return;
    m_small.size = size;
    m_small.lru.setCapacity(ThumbnailLru::capacityFor(size));
    // The thumbnails there are stay until the ones of the new size take their place (the cells in view ask for them again,
    // PreviewRequest): a picture never goes back to its type's icon while its size changes.
    m_small.timer.stop();
    if (m_small.job) {
        m_small.job->kill(KJob::Quietly);
        m_small.job.clear();
    }
    m_small.queue.clear();
    emit previewSizeChanged();
}

void FolderModel::setLargePreviewSize(int size)
{
    // 1024 px is the largest freedesktop thumbnail cache size (xx-large).
    size = qBound(128, size, 1024);
    if (size == m_large.size)
        return;
    m_large.size = size;
    clearPreviews(m_large);
    emit previewSizeChanged();
    if (rowCount() > 0)
        emit dataChanged(index(0, 0), index(rowCount() - 1, 0), {LargeThumbnailRole});
}

QHash<int, QByteArray> FolderModel::roleNames() const
{
    return {
        {NameRole, "name"},
        {UrlRole, "url"},
        {IconNameRole, "iconName"},
        {IsDirRole, "isDir"},
        {SizeRole, "size"},
        {SizeTextRole, "sizeText"},
        {ModifiedRole, "modified"},
        {ModifiedTextRole, "modifiedText"},
        {KindRole, "kind"},
        {ThumbnailRole, "thumbnail"},
        {SelectedRole, "selected"},
        {HiddenRole, "hidden"},
        {CanPreviewRole, "canPreview"},
        {EmblemRole, "emblem"},
        {GitSignRole, "gitSign"},
        {GitTextRole, "gitText"},
        {LargeThumbnailRole, "largeThumbnail"},
        {TagsRole, "tags"},
        {TagColorsRole, "tagColors"},
        {FolderColorRole, "folderColor"},
        {FolderGlyphRole, "folderGlyph"},
        {GroupRole, "group"},
        {DimmedRole, "dimmed"},
        {CutRole, "cut"},
        {CreatedTextRole, "createdText"},
        {OpenedTextRole, "openedText"},
        {ApplicationRole, "application"},
        {TagsTextRole, "tagsText"},
        {CommentRole, "comment"},
        {IsPictureRole, "isPicture"},
        {DepthRole, "depth"},
        {ExpandedRole, "expanded"},
        {ExpandingRole, "expanding"},
    };
}

QVariant FolderModel::data(const QModelIndex &index, int role) const
{
    if (role < NameRole)
        return QSortFilterProxyModel::data(index, role);
    const KFileItem item = sourceItem(mapToSource(index));
    if (item.isNull())
        return {};
    if (isApplications()) {
        switch (role) {
        case IconNameRole:
            return applicationIconName(item.iconName());
        case SizeTextRole:
        case ModifiedTextRole:
        case CreatedTextRole:
        case OpenedTextRole:
        case ApplicationRole:
            return QString();
        case KindRole:
            return tr("Application");
        }
    }
    // Lazy refinement: the lister only guessed the type from the name (setDelayedMimeTypes). A row a
    // view actually shows reads its content once (a few hundred bytes); sorting never does.
    // Only on a local disk (audit F2): on a network or FUSE mount, or before the folder's probe answered, the name's type stands.
    if ((role == IconNameRole || role == KindRole || role == CanPreviewRole || role == IsPictureRole) && !item.isMimeTypeKnown() && onDisk(item))
        item.determineMimeType();
    switch (role) {
    case NameRole:
        return item.text();
    case UrlRole:
        return item.url();
    case IconNameRole:
        return resolvedIconName(item);
    case IsDirRole:
        return item.isDir();
    case SizeRole:
        return item.isDir() ? qint64(-1) : qint64(item.size());
    case SizeTextRole:
        return item.isDir() ? folderSizeText(item) : FileLogic::formatSize(qint64(item.size()));
    case ModifiedRole:
        return item.time(KFileItem::ModificationTime);
    case ModifiedTextRole:
        return FileLogic::formatDate(item.time(KFileItem::ModificationTime), QDateTime::currentDateTime());
    case CreatedTextRole:
        return FileLogic::formatDate(item.time(KFileItem::CreationTime), QDateTime::currentDateTime());
    case OpenedTextRole:
        return FileLogic::formatDate(isRecents() ? m_recentTimes.value(item.url()) : item.time(KFileItem::AccessTime), QDateTime::currentDateTime());
    case ApplicationRole:
        return item.isDir() ? QString() : mimeFacts(mimeNameOf(item)).application;
    case CommentRole:
        return commentOf(item).simplified();
    case TagsTextRole: {
        QStringList names;
        const QStringList tags = TagLogic::displayOrder(tagsOf(item));
        for (const QString &tag : tags)
            names.append(TagLogic::displayName(tag));
        return names.join(QStringLiteral(", "));
    }
    case KindRole:
        return item.mimeComment();
    case ThumbnailRole:
        return thumbnailFor(m_small, item.url());
    case LargeThumbnailRole:
        return thumbnailFor(m_large, item.url());
    case SelectedRole:
        return m_selected.contains(item.url());
    case HiddenRole:
        return item.isHidden();
    case DimmedRole:
        return dimmed(item);
    case CutRole:
        return !m_cut.isEmpty() && m_cut.contains(item.url().adjusted(QUrl::StripTrailingSlash));
    case CanPreviewRole:
        return previewSupported(item);
    case DepthRole: {
        const ListingModel::Branch *branch = rows()->branchHolding(mapToSource(index).row());
        return branch ? branch->depth : 0;
    }
    case ExpandedRole:
        return m_folder->branchAt(item.url()) != nullptr;
    case ExpandingRole: {
        const ListingModel::Branch *branch = m_folder->branchAt(item.url());
        return branch && branch->busy;
    }
    case IsPictureRole: {
        const QString type = item.isDir() ? QString() : item.currentMimeType().name();
        return type.startsWith(QLatin1String("image/")) || type.startsWith(QLatin1String("video/"));
    }
    case GitSignRole:
        return m_gitFolder.isEmpty() ? QString() : GitLogic::sign(GitLogic::of(m_git->report(), gitPathOf(item)));
    case GitTextRole: {
        const QString path = m_gitFolder.isEmpty() ? QString() : gitPathOf(item);
        return path.isEmpty() ? QString() : GitLogic::name(GitLogic::of(m_git->report(), path), GitLogic::inside(m_git->report(), path));
    }
    case EmblemRole:
        return item.isLink() ? QStringLiteral("emblem-symbolic-link") : QString();
    case TagsRole:
        return TagLogic::displayOrder(tagsOf(item));
    case FolderColorRole:
        return styleOf(item).color;
    case FolderGlyphRole:
        return styleOf(item).glyph;
    case GroupRole:
        return groupFor(rows()->item(rows()->topmost(mapToSource(index).row()))).title;
    case TagColorsRole: {
        QVariantList colors;
        const QList<int> indices = TagLogic::colorIndices(tagsOf(item));
        for (int c : indices)
            colors.append(c);
        return colors;
    }
    }
    return {};
}

ListingModel *FolderModel::rows() const
{
    return sourceModel() == m_results ? m_results : m_folder;
}

KFileItem FolderModel::sourceItem(const QModelIndex &source) const
{
    return source.isValid() ? rows()->item(source.row()) : KFileItem();
}

QModelIndex FolderModel::sourceIndexForUrl(const QUrl &url) const
{
    int row = rows()->rowOf(url);
    // An address as another part of Files writes it: "file:///home/u/Documents/".
    if (row < 0 && url.path().endsWith(QLatin1Char('/')))
        row = rows()->rowOf(url.adjusted(QUrl::StripTrailingSlash | QUrl::NormalizePathSegments));
    return row < 0 ? QModelIndex() : rows()->index(row);
}

QStringList FolderModel::tagsOf(const KFileItem &item) const
{
    const QUrl url = item.url();
    const auto it = m_tags.constFind(url);
    if (it != m_tags.cend())
        return *it;
    // Local items only (trash items have a local path too); links carry no user attributes (TagStore). Read on a local disk
    // only (audit F2): nothing is kept for an item whose folder's probe has not answered yet (read once it has).
    const QString path = item.localPath();
    if (!path.isEmpty() && !item.isLink() && !onDisk(item))
        return {};
    const QStringList tags = path.isEmpty() || item.isLink() ? QStringList() : TagStore::read(path);
    m_tags.insert(url, tags);
    bool fresh = false;
    for (const QString &tag : tags) {
        if (!m_seenPending.contains(tag)) {
            m_seenPending.insert(tag);
            fresh = true;
        }
    }
    if (fresh && !m_seenTimer.isActive())
        m_seenTimer.start();
    return tags;
}

QString FolderModel::commentOf(const KFileItem &item) const
{
    const QUrl url = item.url();
    const auto it = m_comments.constFind(url);
    if (it != m_comments.cend())
        return *it;
    const QString path = item.localPath();
    if (!path.isEmpty() && !item.isLink() && !onDisk(item))
        return {}; // as tagsOf (audit F2)
    const QString comment = path.isEmpty() || item.isLink() ? QString() : TagStore::readComment(path);
    m_comments.insert(url, comment);
    return comment;
}

FolderStyleLogic::Style FolderModel::styleOf(const KFileItem &item) const
{
    if (!m_styleStore || !item.isDir() || item.isLink())
        return {};
    const QUrl url = item.url();
    const auto it = m_styles.constFind(url);
    if (it != m_styles.cend())
        return *it;
    const QString path = item.localPath();
    if (!path.isEmpty() && !onDisk(item))
        return {}; // as tagsOf (audit F2)
    const FolderStyleLogic::Style style = path.isEmpty() ? FolderStyleLogic::Style() : m_styleStore->read(path);
    m_styles.insert(url, style);
    return style;
}

void FolderModel::watchShownFolder()
{
    const QStringList old = m_attrWatcher.directories();
    if (!old.isEmpty())
        m_attrWatcher.removePaths(old);
    m_attrTimer.stop();
    m_attrBurst.invalidate();
    // A folder on a local disk only (a watch on a network mount is KIO's business, and adding one resolves the path on the
    // GUI thread), once its probe said so (audit F2), and only when looks are shown at all.
    if (m_styleStore && !m_localDir.isEmpty() && FsKindCache::instance()->kindOf(m_localDir) == FsKind::Kind::Disk)
        m_attrWatcher.addPath(m_localDir);
}

namespace
{
// The folder that holds `path` ("/" for an item at the root).
QString parentFolder(const QString &path)
{
    const qsizetype slash = path.lastIndexOf(QLatin1Char('/'));
    return slash <= 0 ? QStringLiteral("/") : path.left(slash);
}
} // namespace

bool FolderModel::onDisk(const KFileItem &item) const
{
    const QString path = item.localPath();
    if (path.isEmpty())
        return false;
    const QString dir = parentFolder(path);
    const FsKind::Kind kind = FsKindCache::instance()->kindOf(dir);
    if (kind == FsKind::Kind::Unknown) {
        // Shown again once the probe answers (probeAnswered).
        QSet<QUrl> &waiting = m_waitingKind[dir];
        if (waiting.size() < 4096)
            waiting.insert(item.url());
    }
    return kind == FsKind::Kind::Disk;
}

QString FolderModel::folderSizeText(const KFileItem &item) const
{
    const FolderCount::Count count = onDisk(item) ? m_folderCounts->of(item.localPath()) : FolderCount::Count();
    const int items = showHidden() ? count.all : count.shown;
    if (items < 0)
        return FileLogic::formatSize(-1);
    if (items > FolderCount::kMaxItems)
        return tr("Over %Ln items", "", FolderCount::kMaxItems);
    return items == 1 ? tr("1 item") : tr("%Ln items", "", items);
}

void FolderModel::probeAnswered(const QString &dir)
{
    if (dir == m_localDir) {
        // A link into a staging folder is refused as the folder itself is (setUrl).
        const QString canonical = FsKindCache::instance()->canonicalOf(dir);
        if (!canonical.isEmpty() && canonical != dir && LaunchGuard::insideStaging(canonical) && m_error.isEmpty()) {
            refuseStaging();
            return;
        }
        if (m_attrWatcher.directories().isEmpty())
            watchShownFolder();
        updateRefreshTimer();
        followGit();
    }
    for (ListingModel::Branch *branch : m_folder->branches()) {
        // One refused here takes those inside it along.
        if (m_folder->branches().contains(branch) && branch->lister->url().isEmpty() && branch->folder.targetUrl().adjusted(QUrl::StripTrailingSlash).toLocalFile() == dir)
            openBranch(branch, true);
    }
    const QSet<QUrl> waiting = m_waitingKind.take(dir);
    for (const QUrl &url : waiting)
        emitRowChanged(url, {IconNameRole, SizeTextRole, KindRole, ApplicationRole, CanPreviewRole, IsPictureRole, TagsRole, TagColorsRole, TagsTextRole, CommentRole, FolderColorRole, FolderGlyphRole});
    // A sort or grouping by tags or comments read none of them before: sorted again with what is read now.
    if (!waiting.isEmpty() && (m_sortKey == int(FileLogic::SortKey::Tags) || m_sortKey == int(FileLogic::SortKey::Comment) || m_groupBy == int(FileLogic::GroupBy::Tags))) {
        for (const QUrl &url : waiting)
            forgetSorted(url);
        sortAgain();
    }
}

void FolderModel::enterArchive()
{
    // No row of the folder before while it is looked at.
    m_lister->stop();
    m_results->clear();
    m_apps.clear();
    if (sourceModel() != m_results)
        setSourceModel(m_results);
    m_loading = true;
    emit loadingChanged();
    lookAtArchive();
}

void FolderModel::lookAtArchive()
{
    if (m_archiveCheck)
        m_archiveCheck->store(true);
    m_archiveCheck = ArchiveGate::instance()->ask(m_url, this, [this](ArchiveFolder::Trouble trouble) {
        if (trouble != ArchiveFolder::Trouble::None) {
            m_lister->stop();
            if (sourceModel() != m_results)
                setSourceModel(m_results);
            m_loading = false;
            emit loadingChanged();
            setError(ArchiveFolder::sentence(trouble));
            return;
        }
        if (sourceModel() != m_folder)
            setSourceModel(m_folder);
        m_lister->openUrl(m_url, KDirLister::Reload);
    });
}

void FolderModel::refuseStaging()
{
    m_lister->stop();
    m_results->clear();
    m_apps.clear();
    if (sourceModel() != m_results)
        setSourceModel(m_results);
    setError(tr("This folder can’t be shown: Files is expanding or compressing items in it."));
}

// The rows whose look was read: read again, and only the ones that changed are announced.
void FolderModel::revalidateStyles()
{
    if (!m_styleStore)
        return;
    for (auto it = m_styles.begin(); it != m_styles.end(); ++it) {
        const FolderStyleLogic::Style now = m_styleStore->read(it.key().toLocalFile());
        if (now != *it) {
            *it = now;
            emitRowChanged(it.key(), {FolderColorRole, FolderGlyphRole});
        }
    }
}

void FolderModel::folderStylesChanged(const QList<QUrl> &urls)
{
    for (const QUrl &url : urls) {
        m_styles.remove(url);
        emitRowChanged(url, {FolderColorRole, FolderGlyphRole});
    }
}

void FolderModel::allFolderStylesChanged()
{
    m_styles.clear();
    if (rowCount() > 0)
        emit dataChanged(index(0, 0), index(rowCount() - 1, 0), {FolderColorRole, FolderGlyphRole});
}

void FolderModel::dropTags(const QUrl &url)
{
    if (m_styles.remove(url))
        emitRowChanged(url, {FolderColorRole, FolderGlyphRole});
    if (m_tags.remove(url))
        emitRowChanged(url, {TagsRole, TagColorsRole, TagsTextRole});
    if (m_comments.remove(url))
        emitRowChanged(url, {CommentRole});
}

void FolderModel::emitRowChanged(const QUrl &url, const QList<int> &roles)
{
    const int r = rowForUrl(url);
    if (r >= 0)
        emit dataChanged(index(r, 0), index(r, 0), roles);
}

void FolderModel::tagsChanged(const QList<QUrl> &urls)
{
    const QString tag = TagLogic::searchTag(m_url);
    const QUrl folder = TagLogic::searchFolder(m_url);
    QList<QUrl> gone;
    QStringList joined;
    for (const QUrl &url : urls) {
        m_tags.remove(url);
        m_comments.remove(url);
        m_styles.remove(url);
        // Only a tag search's rows depend on tags; Recents lists its files whatever their tags, and a search shows what
        // its Tags rows matched when it ran (Reload asks again).
        if (!isSearch() || isRecents() || isFileSearch()) {
            emitRowChanged(url, {TagsRole, TagColorsRole, TagsTextRole, CommentRole});
            continue;
        }
        // A tag search follows the changes made in Files: an item that lost the tag leaves it, a local item in the
        // searched folder that got it joins it.
        const bool listed = m_results->rowOf(url) >= 0;
        const bool matches = url.isLocalFile() && TagLogic::hasTag(TagStore::read(url.toLocalFile()), tag);
        if (listed && !matches)
            gone.append(url);
        else if (!listed && matches && (folder == url || folder.isParentOf(url)))
            joined.append(url.toLocalFile());
        else
            emitRowChanged(url, {TagsRole, TagColorsRole, TagsTextRole, CommentRole});
    }
    if (!gone.isEmpty())
        removeResults(gone);
    if (!joined.isEmpty())
        addResults(joined);
    // Tags are read by the proxy, not its source: a sort or grouping by tags is redone here.
    if (m_sortKey == int(FileLogic::SortKey::Tags) || m_sortKey == int(FileLogic::SortKey::Comment) || m_groupBy == int(FileLogic::GroupBy::Tags)) {
        for (const QUrl &url : urls)
            forgetSorted(url);
        sortAgain();
    }
}

FileLogic::SortEntry FolderModel::sortEntry(const KFileItem &item, FileLogic::SortKey key) const
{
    using FileLogic::GroupBy;
    using FileLogic::SortKey;
    const auto by = GroupBy(m_groupBy);
    FileLogic::SortEntry e;
    e.name = item.text();
    e.isDir = item.isDir();
    const bool typed = key == SortKey::Kind || key == SortKey::Application || by == GroupBy::Kind || by == GroupBy::Application;
    if (typed && !e.isDir) {
        const MimeFacts facts = mimeFacts(mimeNameOf(item));
        e.kind = facts.comment;
        e.mimeTypes = facts.lineage;
        e.application = facts.application;
    } else if (key == SortKey::Kind) {
        e.kind = item.mimeComment();
    }
    if (key == SortKey::Date || by == GroupBy::Modified)
        e.modified = item.time(KFileItem::ModificationTime);
    if (key == SortKey::Created || by == GroupBy::Created)
        e.created = item.time(KFileItem::CreationTime);
    if (key == SortKey::Opened || by == GroupBy::Opened)
        e.opened = isRecents() ? m_recentTimes.value(item.url()) : item.time(KFileItem::AccessTime);
    if (key == SortKey::Size || by == GroupBy::Size)
        e.size = e.isDir ? -1 : qint64(item.size());
    if (key == SortKey::Tags || by == GroupBy::Tags)
        e.tags = TagLogic::displayOrder(tagsOf(item));
    if (key == SortKey::Comment)
        e.comment = commentOf(item).simplified();
    return e;
}

bool FolderModel::chooserGrouped() const
{
    return m_chooserRecommendedFirst && m_chooserGroupTitles.size() == 2 && isApplications();
}

FileLogic::Group FolderModel::groupFor(const KFileItem &item) const
{
    // Grassfield's Choose Application: the recommended applications (the candidates and the last choice), then the others.
    if (chooserGrouped()) {
        const bool recommended = m_chooserListed.contains(ApplicationsLogic::entryId(item.url()));
        return {recommended ? 0 : 1, m_chooserGroupTitles.at(recommended ? 0 : 1)};
    }
    if (m_groupBy == 0)
        return {};
    const QUrl url = item.url();
    const auto it = m_groupCache.constFind(url);
    if (it != m_groupCache.cend())
        return *it;
    if (!m_groupClock.isValid() || m_groupClock.elapsed() > 60000) {
        m_groupNow = QDateTime::currentDateTime();
        m_groupClock.restart();
        if (!m_groupDay.isValid()) {
            m_groupDay = m_groupNow.date();
        } else if (m_groupNow.date() != m_groupDay && !m_newDayQueued) {
            // Not now: this may be in the middle of a sort.
            m_newDayQueued = true;
            QTimer::singleShot(0, const_cast<FolderModel *>(this), &FolderModel::regroupForNewDay);
        }
    }
    const FileLogic::Group g = FileLogic::groupOf(sortEntry(item, FileLogic::SortKey::Name), FileLogic::GroupBy(m_groupBy), m_groupNow);
    m_groupCache.insert(url, g);
    return g;
}

void FolderModel::groupsDirty()
{
    m_groupsValid = false;
    if (m_groupsNotifyQueued || !grouped())
        return;
    m_groupsNotifyQueued = true;
    QTimer::singleShot(0, this, [this] {
        m_groupsNotifyQueued = false;
        emit groupsChanged();
    });
}

void FolderModel::forgetSorted(const QUrl &url) const
{
    m_groupCache.remove(url);
}

void FolderModel::clearGroupCache()
{
    m_groupCache.clear();
    m_groupDay = QDate();
}

void FolderModel::regroupForNewDay()
{
    m_newDayQueued = false;
    if (m_groupBy == 0)
        return;
    clearGroupCache();
    m_groupClock.invalidate();
    armDayTimer();
    // Sorted again: the layout change marks the groups dirty.
    sortAgain();
}

void FolderModel::armDayTimer()
{
    if (m_groupBy == 0) {
        m_dayTimer.stop();
        return;
    }
    const QDateTime now = QDateTime::currentDateTime();
    // A second past midnight (a timer may fire a little early); a suspended machine is caught by groupFor on wake.
    m_dayTimer.start(int(qMax<qint64>(1000, now.msecsTo(QDateTime(now.date().addDays(1), QTime(0, 0))) + 1000)));
}

QVariantList FolderModel::groups() const
{
    if (m_groupsValid)
        return m_groups;
    m_groups.clear();
    m_groupsValid = true;
    if (!grouped())
        return m_groups;
    const int n = rowCount();
    QString title;
    int first = 0;
    for (int row = 0; row < n; row++) {
        const QString t = groupFor(rows()->item(rows()->topmost(mapToSource(index(row, 0)).row()))).title;
        if (row > 0 && t != title) {
            m_groups.append(QVariantMap{{QStringLiteral("title"), title}, {QStringLiteral("first"), first}, {QStringLiteral("count"), row - first}});
            first = row;
        }
        title = t;
    }
    if (n > 0)
        m_groups.append(QVariantMap{{QStringLiteral("title"), title}, {QStringLiteral("first"), first}, {QStringLiteral("count"), n - first}});
    return m_groups;
}

void FolderModel::setGroupBy(int by)
{
    by = qBound(0, by, FileLogic::kGroupByCount - 1);
    if (by == m_groupBy)
        return;
    m_groupBy = by;
    clearGroupCache();
    armDayTimer();
    m_groupsValid = false;
    sortAgain();
    emit sortChanged();
    emit groupsChanged();
}

void FolderModel::sortAgain()
{
    const SortKeys keys(this);
    invalidate();
    // The rows are sorted when they are first asked for.
    rowCount();
}

bool FolderModel::lessThan(const QModelIndex &left, const QModelIndex &right) const
{
    return compareRows(left.row(), right.row()) < 0;
}

// Two source rows, by their keys while the whole list is sorted.
int FolderModel::compareRows(int left, int right) const
{
    const auto key = FileLogic::SortKey(m_sortKey);
    const bool keyed = size_t(qMax(left, right)) < m_sortKeys.size();
    if (grouped()) {
        // Groups first, in their own order whatever the sort direction. What an expanded folder holds is in the folder's group.
        const int g = keyed ? FileLogic::compareGroups(m_sortKeys[size_t(left)].group, m_sortKeys[size_t(right)].group, m_collator)
                            : FileLogic::compareGroups(groupFor(rows()->item(rows()->topmost(left))), groupFor(rows()->item(rows()->topmost(right))), m_collator);
        if (g != 0)
            return g;
    }
    int a = left;
    int b = right;
    const bool tree = rows()->branched();
    if (tree) {
        // An expanded folder, then what it holds, whatever the sort direction; two items apart are ordered as the folders side by
        // side that hold them.
        if (const int kin = rows()->kinship(left, right, &a, &b))
            return kin;
    }
    int order = 0;
    if (keyed) {
        const SortKey &x = m_sortKeys[size_t(a)];
        const SortKey &y = m_sortKeys[size_t(b)];
        order = FileLogic::compareEntries(x.entry, y.entry, key, m_descending, m_foldersFirst, m_collator, &x.name, &y.name);
    } else {
        order = FileLogic::compareEntries(sortEntry(rows()->item(a), key), sortEntry(rows()->item(b), key), key, m_descending, m_foldersFirst, m_collator);
    }
    // Two folders the key finds equal ("Photos" and "photos") still have an order when one is expanded: what they hold must not mix.
    return order == 0 && tree ? a - b : order;
}

bool FolderModel::filterAcceptsRow(int sourceRow, const QModelIndex &sourceParent) const
{
    const KFileItem item = sourceItem(sourceModel()->index(sourceRow, 0, sourceParent));
    // An Expand or Compress staging name is never listed, hidden files shown or not: nothing can select it to rename, copy or
    // drag it out while it holds unmarked programs (third counter-review of fd5823de, m-c).
    if (item.name().startsWith(QLatin1Char('.')) && LaunchGuard::insideStaging(item.name()))
        return false;
    // Only remote:/ entries can be hidden, and only that listing has them; the target is looked up for those alone.
    if (m_url.scheme() == QLatin1String("remote") && item.url().scheme() == QLatin1String("remote") && FileLogic::hiddenNetworkEntry(item.url(), item.targetUrl()))
        return false;
    // Grassfield's Choose Application lists the applications it takes until it takes every one (its "Show all apps").
    if (chooserGrouped() && !m_chooserAllApplications && !m_chooserApplications.contains(ApplicationsLogic::entryId(item.url())))
        return false;
    if (m_filterText.isEmpty())
        return true;
    if (FileLogic::nameMatchesFilter(item.text(), m_filterText))
        return true;
    // An expanded folder stays for what it holds that matches.
    const ListingModel::Branch *branch = rows()->branched() ? rows()->branchAt(item.url()) : nullptr;
    if (!branch)
        return false;
    const QList<QUrl> inside = rows()->inside(branch);
    return std::any_of(inside.cbegin(), inside.cend(), [this](const QUrl &url) { return FileLogic::nameMatchesFilter(rows()->item(rows()->rowOf(url)).text(), m_filterText); });
}

void FolderModel::select(int row, int modifiers, bool pointer)
{
    // A panel that takes one item: a click with Shift or Ctrl is a plain click.
    if (m_chooserSingle)
        modifiers = 0;
    const QUrl url = urlAt(row);
    qCDebug(lcFiles) << "select" << row << url.fileName() << "modifiers" << modifiers;
    if (url.isEmpty())
        return;
    dropAloneWish();
    QSet<QUrl> next = m_selected;
    if (modifiers & Qt::ShiftModifier) {
        int anchorRow = rowForUrl(m_anchor);
        if (anchorRow < 0) {
            anchorRow = row;
            m_anchor = url;
        }
        if (!(modifiers & Qt::ControlModifier))
            next.clear();
        for (int r = qMin(row, anchorRow); r <= qMax(row, anchorRow); ++r)
            next.insert(urlAt(r));
    } else if (modifiers & Qt::ControlModifier) {
        if (!next.remove(url))
            next.insert(url);
        m_anchor = url;
    } else {
        // A click on a panel's dimmed item does nothing (a disabled item takes no click; integrator nested pass of
        // f9a25ce, NIT: it cleared the preselected application). A key that lands there selects nothing, as before: no
        // selection left out of sight for Return to take (review of step 5c, MINOR 2).
        if (pointer && !m_chooser.isEmpty() && dimmed(itemAt(row)))
            return;
        next = {url};
        m_anchor = url;
    }
    applySelection(next);
    setCurrent(url);
}

void FolderModel::selectAll()
{
    if (m_chooserSingle)
        return;
    dropAloneWish();
    QSet<QUrl> next;
    for (int r = 0; r < rowCount(); ++r)
        next.insert(urlAt(r));
    applySelection(next);
}

void FolderModel::clearSelection()
{
    dropAloneWish();
    applySelection({});
}

void FolderModel::selectUrls(const QList<QUrl> &urls)
{
    dropAloneWish();
    QSet<QUrl> next;
    for (const QUrl &u : urls) {
        if (rowForUrl(u) >= 0 && !(m_chooserSingle && !next.isEmpty()))
            next.insert(u);
    }
    applySelection(next);
    if (!urls.isEmpty()) {
        m_anchor = urls.first();
        setCurrent(urls.first());
    }
}

QList<QUrl> FolderModel::selectedUrls() const
{
    QList<QUrl> out;
    for (int r : selectedRows()) {
        // What a selected folder holds goes with it: an expanded folder and its items selected together are the folder.
        bool carried = false;
        for (const ListingModel::Branch *b = rows()->branchHolding(mapToSource(index(r, 0)).row()); b && !carried; b = b->parent)
            carried = m_selected.contains(b->folder.url());
        if (!carried)
            out.append(urlAt(r));
    }
    return out;
}

QUrl FolderModel::placeAt(int row) const
{
    const KFileItem item = itemAt(row);
    // The Trash's worker says where the file lies (KIO's UDS_LOCAL_PATH); a server's items have no such place.
    return item.isNull() ? urlAt(row) : item.mostLocalUrl();
}

QVariantMap FolderModel::glanceList() const
{
    constexpr int kMax = grassfield::apps::glancewire::kMaxItems;
    const QList<int> selected = selectedRows();
    if (selected.isEmpty())
        return {};
    const bool several = selected.size() > 1;
    const int count = several ? int(selected.size()) : rowCount();
    const int at = several ? qMax(0, int(selected.indexOf(currentRow()))) : selected.constFirst();
    // The ones around `at`, as many on each side as there are.
    const int first = qBound(0, at - kMax / 2, qMax(0, count - kMax));
    QList<QUrl> urls;
    QList<QUrl> places;
    QVariantList facts;
    int current = 0;
    for (int i = first; i < qMin(count, first + kMax); ++i) {
        const int row = several ? selected.at(i) : i;
        const QUrl url = urlAt(row);
        if (url.isEmpty())
            continue;
        if (i == at)
            current = int(urls.size());
        urls.append(url);
        places.append(placeAt(row));
        QVariantMap known;
        if (const KFileItem item = itemAt(row); !item.isNull() && !places.constLast().isLocalFile())
            known = {{QStringLiteral("name"), item.text()},
                     {QStringLiteral("mimeType"), item.isDir() ? QString() : item.currentMimeType().name()},
                     {QStringLiteral("folder"), item.isDir()},
                     {QStringLiteral("size"), item.entry().contains(KIO::UDSEntry::UDS_SIZE) ? qint64(item.size()) : qint64(-1)},
                     {QStringLiteral("changed"), item.time(KFileItem::ModificationTime)}};
        facts.append(known);
    }
    return {{QStringLiteral("urls"), QVariant::fromValue(urls)},
            {QStringLiteral("places"), QVariant::fromValue(places)},
            {QStringLiteral("facts"), facts},
            {QStringLiteral("current"), current},
            {QStringLiteral("several"), several},
            {QStringLiteral("total"), int(selected.size())}};
}

void FolderModel::lookAt(const QUrl &url)
{
    if (rowForUrl(url) >= 0)
        setCurrent(url);
}

QString FolderModel::selectedSizeText() const
{
    if (m_selectedSize)
        return *m_selectedSize;
    // An application of the Applications location is a launcher: its size says nothing.
    qint64 bytes = 0;
    int files = 0, folders = 0;
    if (!isApplications()) {
        const auto add = [&](const KFileItem &item) {
            if (item.isNull())
                return;
            if (item.isDir()) {
                folders++;
            } else {
                files++;
                bytes += qint64(item.size());
            }
        };
        if (m_selected.size() > kSelectionBulkThreshold) {
            // One pass over the rows, not one look-up per item.
            const QAbstractItemModel *source = sourceModel();
            for (int row = 0, rows = source->rowCount(); row < rows; row++) {
                const KFileItem item = sourceItem(source->index(row, 0));
                if (m_selected.contains(item.url()))
                    add(item);
            }
        } else {
            for (const QUrl &url : m_selected) {
                const QModelIndex source = sourceIndexForUrl(url);
                if (source.isValid())
                    add(sourceItem(source));
            }
        }
    }
    const QString size = files > 0 ? FileLogic::formatSize(bytes) : QString();
    m_selectedSize = files > 0 && folders > 0 ? tr("%1 without the folders").arg(size) : size;
    return *m_selectedSize;
}

bool FolderModel::isSelected(int row) const
{
    return m_selected.contains(urlAt(row));
}

QList<int> FolderModel::selectedRows() const
{
    QList<int> rows;
    rows.reserve(m_selected.size());
    for (const QUrl &u : m_selected) {
        const int r = rowForUrl(u);
        if (r >= 0)
            rows.append(r);
    }
    std::sort(rows.begin(), rows.end());
    return rows;
}

void FolderModel::setChooser(const QVariantMap &chooser)
{
    if (chooser == m_chooser)
        return;
    m_chooser = chooser;
    if (!expandable())
        collapseAll();
    emit expandableChanged();
    m_chooserGlobs = chooser.value(QStringLiteral("globs")).toStringList();
    m_chooserMimeTypes = chooser.value(QStringLiteral("mimeTypes")).toStringList();
    m_chooserFoldersOnly = chooser.value(QStringLiteral("foldersOnly")).toBool();
    m_chooserSingle = chooser.value(QStringLiteral("single")).toBool();
    const bool wasGrouped = chooserGrouped();
    const QSet<QString> previousApplications = m_chooserApplications;
    const bool previousAll = m_chooserAllApplications;
    const QStringList applications = chooser.value(QStringLiteral("applications")).toStringList();
    m_chooserApplications = QSet<QString>(applications.cbegin(), applications.cend());
    m_chooserAllApplications = chooser.value(QStringLiteral("allApplications")).toBool();
    m_chooserRecommendedFirst = chooser.value(QStringLiteral("recommendedFirst")).toBool();
    const QStringList titles = chooser.value(QStringLiteral("groupTitles")).toStringList();
    const bool titlesChanged = titles != m_chooserGroupTitles;
    m_chooserGroupTitles = titles;
    const QStringList listed = chooser.value(QStringLiteral("listed")).toStringList();
    const QSet<QString> nextListed(listed.cbegin(), listed.cend());
    const bool listedChanged = nextListed != m_chooserListed;
    if (listedChanged) {
        m_chooserListed = nextListed;
        // The Applications location lists them too (a listing made before the panel named them is made again).
        if (isApplications())
            loadApplications();
    }
    // Grassfield's Choose Application: what it lists and its groups follow the chooser (Show all apps, UpdateChoices).
    if (wasGrouped != chooserGrouped()
        || (chooserGrouped() && (titlesChanged || listedChanged || previousAll != m_chooserAllApplications || previousApplications != m_chooserApplications))) {
        m_groupsValid = false;
        sortAgain();
        emit groupsChanged();
    }
    if (rowCount() > 0)
        emit dataChanged(index(0, 0), index(rowCount() - 1, 0), {DimmedRole});
    // What the panel can no longer take leaves the selection.
    applySelection(m_selected);
    emit chooserChanged();
}

bool FolderModel::dimmed(const KFileItem &item) const
{
    if (m_chooser.isEmpty() || item.isNull())
        return false;
    // An application of the Applications location is a launcher, not a file an application can open; Choose Application takes
    // the applications it names, or every one.
    if (isApplications())
        return !m_chooserAllApplications && !m_chooserApplications.contains(ApplicationsLogic::entryId(item.url()));
    if (item.isDir())
        return false;
    if (m_chooserFoldersOnly)
        return true;
    if (m_chooserGlobs.isEmpty() && m_chooserMimeTypes.isEmpty())
        return false;
    QStringList types;
    if (!m_chooserMimeTypes.isEmpty()) {
        const QMimeType type = item.currentMimeType();
        types = QStringList{type.name()} + type.allAncestors();
    }
    return !FileLogic::passesFilter(item.text(), types, m_chooserGlobs, m_chooserMimeTypes);
}

void FolderModel::applySelection(QSet<QUrl> next)
{
    if (!m_chooser.isEmpty()) {
        for (auto it = next.begin(); it != next.end();) {
            const int row = rowForUrl(*it);
            it = row >= 0 && dimmed(itemAt(row)) ? next.erase(it) : std::next(it);
        }
        if (m_chooserSingle && next.size() > 1) {
            const QUrl keep = next.contains(m_current) ? m_current : *next.cbegin();
            next = {keep};
        }
    }
    if (next == m_selected)
        return;
    QSet<QUrl> changed = m_selected;
    changed.unite(next);
    changed.subtract(QSet<QUrl>(m_selected).intersect(next));
    m_selected = next;
    qCDebug(lcFiles) << "selection" << m_selected.size() << "changed" << changed.size();
    if (changed.size() > kSelectionBulkThreshold) {
        if (rowCount() > 0)
            emit dataChanged(index(0, 0), index(rowCount() - 1, 0), {SelectedRole});
    } else {
        for (const QUrl &u : std::as_const(changed)) {
            const int r = rowForUrl(u);
            if (r >= 0)
                emit dataChanged(index(r, 0), index(r, 0), {SelectedRole});
        }
    }
    emit selectionChanged();
}

void FolderModel::setCurrent(const QUrl &url)
{
    if (url == m_current)
        return;
    m_current = url;
    emit currentRowChanged();
}

KFileItem FolderModel::itemAt(int row) const
{
    if (row < 0 || row >= rowCount())
        return KFileItem();
    return sourceItem(mapToSource(index(row, 0)));
}

KFileItem FolderModel::rootItem() const
{
    // A tag search or a search stands for its folder (Get Info without a selection).
    if (isSearch() && !isRecents())
        return KFileItem(searchBase());
    return m_lister->rootItem();
}

QUrl FolderModel::urlAt(int row) const
{
    const KFileItem item = itemAt(row);
    return item.isNull() ? QUrl() : item.url();
}

QString FolderModel::nameAt(int row) const
{
    const KFileItem item = itemAt(row);
    return item.isNull() ? QString() : item.text();
}

bool FolderModel::isDirAt(int row) const
{
    const KFileItem item = itemAt(row);
    return !item.isNull() && item.isDir();
}

int FolderModel::rowForUrl(const QUrl &url) const
{
    if (url.isEmpty())
        return -1;
    const QModelIndex source = sourceIndexForUrl(url);
    if (!source.isValid())
        return -1;
    const QModelIndex proxy = mapFromSource(source);
    return proxy.isValid() ? proxy.row() : -1;
}

int FolderModel::findPrefix(const QString &prefix, int from) const
{
    const int n = rowCount();
    if (prefix.isEmpty() || n == 0)
        return -1;
    from = qBound(0, from, n - 1);
    for (int i = 0; i < n; ++i) {
        const int r = (from + i) % n;
        if (nameAt(r).startsWith(prefix, Qt::CaseInsensitive))
            return r;
    }
    return -1;
}

QVariantMap FolderModel::sharedInfo() const
{
    QVariantMap m;
    const QList<int> rows = selectedRows();
    if (rows.isEmpty())
        return m;
    QList<SharedLogic::Item> items;
    items.reserve(rows.size());
    QVariantList urls, measure;
    qint64 bytes = 0;
    // Search results can hold a folder and what is in it: what a selected folder contains is measured with the folder, once.
    const auto inSelectedFolder = [this](const QUrl &url) {
        if (!isSearch() && !m_folder->branched())
            return false;
        for (QUrl up = url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash); up.path().size() > 1;
             up = up.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash)) {
            if (m_selected.contains(up))
                return true;
        }
        return false;
    };
    const bool applications = isApplications();
    for (int row : rows) {
        const KFileItem item = itemAt(row);
        if (item.isNull())
            continue;
        urls.append(item.url());
        const QUrl parent = item.url().adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
        items.append({applications ? tr("Application") : item.mimeComment(),
                      applications ? QString() : parent.isLocalFile() ? parent.toLocalFile() : parent.toDisplayString(), item.isDir(),
                      item.time(KFileItem::CreationTime), item.time(KFileItem::ModificationTime)});
        if (applications || inSelectedFolder(item.url()))
            continue;
        if (item.isDir())
            measure.append(item.url());
        else
            bytes += qint64(item.size());
    }
    const SharedLogic::Common common = SharedLogic::common(items);
    const QDateTime now = QDateTime::currentDateTime();
    m[QStringLiteral("count")] = int(urls.size());
    m[QStringLiteral("urls")] = urls;
    m[QStringLiteral("measure")] = measure;
    m[QStringLiteral("files")] = common.files;
    m[QStringLiteral("folders")] = common.folders;
    m[QStringLiteral("bytes")] = applications ? qint64(-1) : bytes;
    m[QStringLiteral("kind")] = common.kind;
    m[QStringLiteral("contents")] = applications ? QString() : SharedLogic::contents(common.files, common.folders);
    m[QStringLiteral("where")] = common.where;
    m[QStringLiteral("applications")] = applications;
    m[QStringLiteral("created")] = applications ? QString() : SharedLogic::spanText(common.created, now);
    m[QStringLiteral("modified")] = applications ? QString() : SharedLogic::spanText(common.modified, now);
    return m;
}

QVariantMap FolderModel::info(int row) const
{
    if (isApplications()) {
        QVariantMap a;
        if (row < 0) {
            a[QStringLiteral("name")] = title();
            a[QStringLiteral("url")] = m_url;
            a[QStringLiteral("iconName")] = QStringLiteral("folder");
            a[QStringLiteral("thumbnail")] = QString();
            a[QStringLiteral("kind")] = tr("Applications");
            a[QStringLiteral("isDir")] = true;
            a[QStringLiteral("readable")] = true;
            a[QStringLiteral("writable")] = false;
            return a;
        }
        const KFileItem shown = itemAt(row);
        const auto it = m_apps.constFind(shown.url());
        if (shown.isNull() || it == m_apps.cend())
            return a;
        a[QStringLiteral("name")] = it->name;
        a[QStringLiteral("url")] = shown.url();
        a[QStringLiteral("iconName")] = applicationIconName(it->icon);
        a[QStringLiteral("thumbnail")] = QString();
        a[QStringLiteral("kind")] = tr("Application");
        a[QStringLiteral("isApplication")] = true;
        a[QStringLiteral("genericName")] = it->genericName;
        a[QStringLiteral("comment")] = it->comment;
        a[QStringLiteral("where")] = QFileInfo(it->path).absolutePath();
        a[QStringLiteral("desktopEntry")] = it->path;
        a[QStringLiteral("command")] = it->exec;
        a[QStringLiteral("categories")] = it->categories.join(QStringLiteral(", "));
        a[QStringLiteral("readable")] = true;
        a[QStringLiteral("writable")] = false;
        a[QStringLiteral("isDir")] = false;
        a[QStringLiteral("size")] = qint64(-1);
        return a;
    }
    const KFileItem item = row < 0 ? rootItem() : itemAt(row);
    QVariantMap m;
    if (item.isNull())
        return m;
    const QDateTime now = QDateTime::currentDateTime();
    const qint64 size = item.isDir() ? -1 : qint64(item.size());
    // A folder's own info carries its title ("Computer", "Trash", the home folder's name); a tag search shows its folder.
    m[QStringLiteral("name")] = row < 0 && !isSearch() ? title() : item.text();
    m[QStringLiteral("url")] = item.url();
    // The folder that is shown, not an item in it: its name is not changed from inside.
    m[QStringLiteral("shownFolder")] = row < 0;
    m[QStringLiteral("iconName")] = resolvedIconName(item);
    m[QStringLiteral("thumbnail")] = thumbnailFor(m_small, item.url());
    m[QStringLiteral("largeThumbnail")] = thumbnailFor(m_large, item.url());
    m[QStringLiteral("kind")] = item.mimeComment();
    m[QStringLiteral("mimeType")] = item.mimetype();
    m[QStringLiteral("isDir")] = item.isDir();
    m[QStringLiteral("size")] = size;
    m[QStringLiteral("sizeText")] = FileLogic::formatSize(size);
    m[QStringLiteral("bytes")] = QLocale().toString(size);
    // Which state of the file this is (FilesApp::factsOf).
    m[QStringLiteral("stamp")] = QStringLiteral("%1-%2").arg(item.time(KFileItem::ModificationTime).toMSecsSinceEpoch()).arg(size);
    m[QStringLiteral("where")] = FileLogic::placeOf(item.url());
    m[QStringLiteral("created")] = FileLogic::formatDate(item.time(KFileItem::CreationTime), now);
    m[QStringLiteral("modified")] = FileLogic::formatDate(item.time(KFileItem::ModificationTime), now);
    m[QStringLiteral("accessed")] = FileLogic::formatDate(item.time(KFileItem::AccessTime), now);
    m[QStringLiteral("permissions")] = item.permissionsString();
    m[QStringLiteral("owner")] = item.user();
    m[QStringLiteral("group")] = item.group();
    m[QStringLiteral("readable")] = item.isReadable();
    m[QStringLiteral("writable")] = item.isWritable();
    m[QStringLiteral("linkDest")] = item.isLink() ? item.linkDest() : QString();
    // Tags in display order, by their shown names, and the colour dots.
    const QStringList tags = TagLogic::displayOrder(tagsOf(item));
    QStringList names;
    for (const QString &tag : tags)
        names.append(TagLogic::displayName(tag));
    m[QStringLiteral("tags")] = names;
    m[QStringLiteral("tagKeys")] = tags;
    m[QStringLiteral("comment")] = commentOf(item);
    QVariantList colors;
    const QList<int> indices = TagLogic::colorIndices(tags);
    for (int c : indices)
        colors.append(c);
    m[QStringLiteral("tagColors")] = colors;
    const FolderStyleLogic::Style style = styleOf(item);
    m[QStringLiteral("folderColor")] = style.color;
    m[QStringLiteral("folderGlyph")] = style.glyph;
    // The folder shown: its project; an item: what Git says of it.
    const QString inGit = row < 0 || m_gitFolder.isEmpty() ? QString() : gitPathOf(item);
    m[QStringLiteral("git")] = row < 0 ? gitSummary() : inGit.isEmpty() ? QString() : GitLogic::name(GitLogic::of(m_git->report(), inGit), GitLogic::inside(m_git->report(), inGit));
    return m;
}

void FolderModel::setReadsGit(bool on)
{
    if (on == m_readsGit)
        return;
    m_readsGit = on;
    followGit(true);
}

void FolderModel::followGit(bool anew)
{
    const QString folder = m_readsGit && sourceModel() == m_folder && !m_localDir.isEmpty() && FsKindCache::instance()->kindOf(m_localDir) == FsKind::Kind::Disk
                             ? FsKindCache::instance()->canonicalOf(m_localDir)
                             : QString();
    if (folder == m_gitAskedFor && !anew)
        return;
    m_gitAskedFor = folder;
    const quint64 asked = ++m_gitAsked;
    if (folder.isEmpty()) {
        // A folder whose disk is not known yet: its repository may be the one shown until now.
        const auto held = m_git;
        setGit({}, {});
        if (m_readsGit && !m_localDir.isEmpty())
            m_git = held;
        return;
    }
    // In the same project as before, as far as the paths say: its signs show at once.
    if (m_git && (folder + QLatin1Char('/')).startsWith(m_git->repository().top + QLatin1Char('/')))
        setGit(m_git, folder);
    const auto found = std::make_shared<GitLogic::Repository>();
    Workers::run(
        this, [folder, found] { *found = GitWatch::available() ? GitLogic::find(folder) : GitLogic::Repository(); },
        [this, asked, folder, found] {
            if (asked == m_gitAsked)
                setGit(GitWatch::of(*found), folder);
        });
}

void FolderModel::setGit(const std::shared_ptr<GitWatch> &watch, const QString &folder)
{
    const bool same = watch == m_git && watch;
    const bool known = watch && watch->report().read;
    if (same && folder == m_gitFolder)
        return;
    disconnect(m_gitAnswers);
    m_git = watch;
    m_gitFolder = watch ? folder : QString();
    const auto show = [this] {
        if (rowCount() > 0)
            emit dataChanged(index(0, 0), index(rowCount() - 1, 0), {GitSignRole, GitTextRole});
        emit gitChanged();
    };
    if (watch) {
        m_gitAnswers = connect(watch.get(), &GitWatch::changed, this, [this, show] {
            // No answer any more: is there still a project?
            if (m_git->failed())
                followGit(true);
            show();
        });
        // Asked before this folder was shown: nothing told of what changed in it.
        if (known)
            watch->ask();
    }
    show();
}

void FolderModel::itemsMoved(const QList<QUrl> &urls)
{
    if (!m_readsGit || m_localDir.isEmpty())
        return;
    // A project made here, or one that is no more.
    if (std::any_of(urls.cbegin(), urls.cend(), [](const QUrl &url) { return url.fileName() == QLatin1String(".git"); }) && m_listed)
        followGit(true);
    if (m_loading)
        m_gitStale = true;
    else if (m_git && !m_gitFolder.isEmpty())
        m_git->ask();
}

QString FolderModel::gitPathOf(const KFileItem &item) const
{
    const QString path = item.localPath();
    const QString shown = m_localDir.endsWith(QLatin1Char('/')) ? m_localDir.chopped(1) : m_localDir;
    if (!m_git || !path.startsWith(shown + QLatin1Char('/')))
        return {};
    return (m_gitFolder + path.mid(shown.size())).mid(m_git->repository().top.size() + 1);
}

QString FolderModel::gitSummary() const
{
    if (m_gitFolder.isEmpty())
        return {};
    return m_git->failed() ? tr("Git doesn’t answer for this project.") : GitLogic::summary(m_git->report());
}

QString FolderModel::dimensionsAt(int row)
{
    const KFileItem item = itemAt(row);
    // What the listing already knows decides, nothing is looked at here: a local regular file (the listing's mode, links
    // followed) whose type says picture. ImageSize::check() looks again on the worker before anything is opened.
    if (item.isNull() || !item.isLocalFile() || item.isDir() || !item.isRegularFile() || !item.currentMimeType().name().startsWith(QLatin1String("image/")))
        return QString();
    const QString path = item.localPath();
    if (path.isEmpty())
        return QString();
    const QDateTime modified = item.time(KFileItem::ModificationTime);
    const qint64 size = qint64(item.size());
    const auto it = m_dimensions.constFind(path);
    if (it != m_dimensions.cend() && it->modified == modified && it->size == size)
        return it->pending || !it->pixels.isValid() ? QString() : tr("%1 × %2").arg(it->pixels.width()).arg(it->pixels.height());
    if (m_dimensions.size() >= kMaxDimensions)
        m_dimensions.clear();
    m_dimensions.insert(path, {item.url(), modified, size, true, QSize()});
    if (!m_sizeReader)
        m_sizeReader = std::make_unique<ImageSize::Reader>(this, [this](const QString &p, QSize pixels) { dimensionsReady(p, pixels); });
    m_sizeReader->request(path);
    return QString();
}

void FolderModel::dimensionsReady(const QString &path, QSize pixels)
{
    const auto it = m_dimensions.find(path);
    // Dropped meanwhile (another folder, the cache full): a later dimensionsAt asks again.
    if (it == m_dimensions.end() || !it->pending)
        return;
    it->pending = false;
    it->pixels = pixels;
    // A file changed while it was read is asked again by the next dimensionsAt (its time or size no longer match).
    const int r = rowForUrl(it->url);
    if (r >= 0)
        emit dataChanged(index(r, 0), index(r, 0), {DimensionsRole});
}

void FolderModel::requestPreview(int row, bool large)
{
    const KFileItem item = itemAt(row);
    if (item.isNull() || !previewSupported(item))
        return;
    ThumbChannel &c = large ? m_large : m_small;
    if (c.queue.request(item.url()) && !c.timer.isActive())
        c.timer.start();
}

void FolderModel::cancelPreview(const QUrl &url, bool large)
{
    (large ? m_large : m_small).queue.cancel(url);
}

void FolderModel::startPreviews(ThumbChannel &c)
{
    if (c.job || c.queue.isEmpty())
        return;
    KFileItemList batch;
    const QList<QUrl> urls = c.queue.takeBatch(kPreviewBatchSize);
    for (const QUrl &url : urls) {
        const KFileItem item = itemAt(rowForUrl(url));
        if (item.isNull())
            c.queue.forget(url);
        else
            batch.append(item);
    }
    ThumbChannel *channel = &c;
    if (batch.isEmpty()) {
        if (!c.queue.isEmpty())
            QTimer::singleShot(0, this, [this, channel] { startPreviews(*channel); });
        return;
    }
    auto *job = KIO::filePreview(batch, QSize(c.size, c.size), &previewPlugins());
    c.job = job;
    connect(job, &KIO::PreviewJob::generated, this, [this, channel](const KFileItem &item, const QImage &image) {
        if (image.isNull())
            return;
        ThumbChannel &c = *channel;
        const QUrl url = item.url();
        qCDebug(lcFiles) << "thumbnail" << item.name() << c.size << "px, stored" << c.thumbs.size() + 1;
        const QString old = c.thumbs.value(url);
        if (!old.isEmpty())
            ThumbnailStore::remove(old);
        c.thumbs.insert(url, ThumbnailStore::insert(image));
        const int r = rowForUrl(url);
        if (r >= 0)
            emit dataChanged(index(r, 0), index(r, 0), {c.role});
        // Least recently loaded thumbnails go first; they may be asked for again when shown.
        const QList<QUrl> evicted = c.lru.add(url);
        for (const QUrl &gone : evicted)
            forgetThumbnail(c, gone, false);
    });
    connect(job, &KJob::result, this, [this, channel] {
        // The finished job is only deleteLater()'d: release the slot now so the next batch can start.
        channel->job.clear();
        if (!channel->queue.isEmpty())
            QTimer::singleShot(0, this, [this, channel] { startPreviews(*channel); });
    });
}

void FolderModel::forgetThumbnail(ThumbChannel &c, const QUrl &url, bool again)
{
    const QString key = c.thumbs.take(url);
    if (!key.isEmpty())
        ThumbnailStore::remove(key);
    c.lru.remove(url);
    const bool wasAsked = c.queue.asked(url);
    c.queue.cancel(url);
    c.queue.forget(url);
    const int r = rowForUrl(url);
    if (again && wasAsked && r >= 0) {
        // The delegate keeps showing the old picture until the new one replaces it (no flicker).
        requestPreview(r, &c == &m_large);
    } else if (r >= 0 && !key.isEmpty()) {
        emit dataChanged(index(r, 0), index(r, 0), {c.role});
    }
}

void FolderModel::clearPreviews(ThumbChannel &c)
{
    c.timer.stop();
    if (c.job) {
        c.job->kill(KJob::Quietly);
        c.job.clear();
    }
    for (const QString &key : std::as_const(c.thumbs))
        ThumbnailStore::remove(key);
    c.thumbs.clear();
    c.lru.clear();
    c.queue.clear();
}

void FolderModel::clearAllPreviews()
{
    clearPreviews(m_small);
    clearPreviews(m_large);
}

QString FolderModel::thumbnailFor(const ThumbChannel &c, const QUrl &url) const
{
    const QString key = c.thumbs.value(url);
    return key.isEmpty() ? QString() : QStringLiteral("image://thumbnail/") + key;
}

bool FolderModel::previewSupported(const KFileItem &item) const
{
    if (item.isNull() || item.isDir() || item.size() == 0)
        return false;
    // Answered once per type (a delegate asks at creation; allAncestors walks the MIME database each time).
    static QHash<QString, bool> answers;
    const QMimeType type = item.currentMimeType();
    const auto known = answers.constFind(type.name());
    if (known != answers.cend())
        return *known;
    const PreviewMimes &mimes = previewMimes();
    QStringList names = {type.name()};
    names += type.allAncestors();
    bool supported = false;
    for (const QString &name : std::as_const(names)) {
        if (mimes.exact.contains(name))
            supported = true;
        for (const QString &prefix : mimes.prefixes) {
            if (name.startsWith(prefix))
                supported = true;
        }
    }
    answers.insert(type.name(), supported);
    return supported;
}

void FolderModel::reload()
{
    m_tags.clear();
    m_comments.clear();
    if (isApplications()) {
        loadApplications();
        return;
    }
    if (isSearch()) {
        clearAllPreviews();
        stopSearch();
        applySelection({});
        m_current.clear();
        m_results->clear();
        startSearch();
        return;
    }
    // Thumbnails stay: KIO refreshes the rows of a listed folder in place (the delegates are not recreated and would
    // not ask again), and refreshItems renews the thumbnails of the files that changed. Tags are read again.
    if (rowCount() > 0)
        emit dataChanged(index(0, 0), index(rowCount() - 1, 0), {TagsRole, TagColorsRole, TagsTextRole, CommentRole});
    m_styles.clear();
    // An archive that has changed is looked at again before it is listed again.
    if (ArchiveFolder::isInside(m_url)) {
        setError(QString());
        lookAtArchive();
        return;
    }
    if (sourceModel() == m_results)
        return; // a staging folder (setUrl): nothing is listed there
    // The listing starts from nothing: the folders expanded in it are again as their rows come back.
    m_expandAgain.clear();
    for (const ListingModel::Branch *branch : m_folder->branches())
        m_expandAgain.insert(branch->folder.url());
    setError(QString());
    m_listed = false;
    if (m_git && !m_gitFolder.isEmpty())
        m_git->ask();
    m_lister->openUrl(m_url, KDirLister::Reload);
}

void FolderModel::trashChanged()
{
    // trash:/ itself is updated by PlacesModel, once for every listing of it in the process (KIO's listings share one cache):
    // the rows that went leave, the ones that came appear, the others stay as they are (selection, thumbnails), and KIO
    // updates a listing under way once more at its end instead of restarting it.
    if (!isTrash() || sourceModel() != m_folder || m_url == QUrl(QStringLiteral("trash:/")))
        return;
    // A folder inside the Trash (opened from it): when the Trash is emptied or the item put back, KIO's update of it fails
    // and is reported as a cancellation only ("don't bother the user"), so the folder kept its rows (audit 2026-11-30, 3.3).
    // Asked first: gone, the window goes to the Trash; still there, its listing is updated. One question at a time.
    if (m_trashStat) {
        m_trashStatAgain = true;
        return;
    }
    const QUrl shown = m_url;
    KIO::StatJob *job = KIO::stat(shown, KIO::StatJob::SourceSide, KIO::StatBasic, KIO::HideProgressInfo);
    m_trashStat = job;
    connect(job, &KJob::result, this, [this, job, shown] {
        m_trashStat = nullptr; // the job is deleted later: the next question may start now
        const bool again = std::exchange(m_trashStatAgain, false);
        if (shown == m_url) {
            // kio_trash answers ERR_DOES_NOT_EXIST for an item it does not know and ERR_CANNOT_STAT for one whose files are gone.
            if (job->error() == KIO::ERR_DOES_NOT_EXIST || job->error() == KIO::ERR_CANNOT_STAT) {
                qCDebug(lcFiles) << "trash folder gone" << m_url.toDisplayString() << job->errorString();
                emit redirected(QUrl(QStringLiteral("trash:/")));
                return;
            }
            if (!job->error())
                m_lister->updateDirectory(m_url);
        }
        // A change came while it was asked (for this folder or one shown since): asked again.
        if (again)
            QTimer::singleShot(0, this, &FolderModel::trashChanged);
    });
}

void FolderModel::mountsChanged(const QStringList &points)
{
    // A file system mounted or unmounted on the shown folder, above it or right inside it: inotify does not see a mount, so
    // the folder kept showing what it held before (audit 2026-11-30, 3.6). Listed again, with a new watch.
    if (m_localDir.isEmpty() || sourceModel() != m_folder)
        return;
    const QString shown = QDir::cleanPath(m_localDir);
    for (const QString &point : points) {
        const QString p = QDir::cleanPath(point);
        if (p.isEmpty() || p == QLatin1String("/"))
            continue;
        const QUrl holder = QUrl::fromLocalFile(QFileInfo(p).path());
        if (shown == p || shown.startsWith(p + QLatin1Char('/')) || holder == m_url || m_folder->branchAt(holder) || m_folder->branchAt(QUrl::fromLocalFile(p))) {
            qCDebug(lcFiles) << "mount changed at" << p << "- listing" << shown << "again";
            reload();
            return;
        }
    }
}

void FolderModel::phonesChanged(const QList<QUrl> &gone)
{
    if (sourceModel() == m_folder && PhoneLogic::isPhone(m_url) && (!m_error.isEmpty() || gone.contains(PhoneLogic::root(m_url))))
        reload();
}

bool FolderModel::onServer() const
{
    return !m_url.isLocalFile() && KProtocolInfo::protocolClass(m_url.scheme()) == QLatin1String(":internet");
}

void FolderModel::updateRefreshTimer()
{
    // A folder nothing notifies Files about: a server (smb://, sftp://, …) or a local path on a network or FUSE mount
    // (NFS, SMB, sshfs), whose changes made on the server inotify never sees. Updated every kRefreshMs while it is shown
    // and Files is the active application, and once when Files becomes active again (audit 2026-11-30, 3.6).
    bool remote = false;
    if (sourceModel() == m_folder && m_url.isValid()) {
        if (!m_localDir.isEmpty())
            remote = FsKindCache::instance()->kindOf(m_localDir) == FsKind::Kind::Other;
        else if (!m_url.isLocalFile())
            remote = onServer();
    }
    if (remote && !m_refreshTimer.isActive() && qGuiApp && qGuiApp->applicationState() == Qt::ApplicationActive)
        m_refreshTimer.start();
    else if (!remote)
        m_refreshTimer.stop();
    m_refreshRemote = remote;
}

void FolderModel::refreshRemote()
{
    if (!m_refreshRemote || m_loading || sourceModel() != m_folder)
        return;
    // A server that was never listed is asked again by the person alone (Try Again): each try can bring its question back.
    if (!m_listed && !m_error.isEmpty() && onServer())
        return;
    m_lister->updateDirectory(m_url);
    for (const ListingModel::Branch *branch : m_folder->branches())
        branch->lister->updateDirectory(branch->lister->url());
}

void FolderModel::loadApplications()
{
    const quint64 generation = ++m_appsGeneration;
    if (!m_loading && m_apps.isEmpty()) {
        m_loading = true;
        emit loadingChanged();
    }
    QPointer<FolderModel> self(this);
    ApplicationsLogic::Environment env = ApplicationsLogic::processEnvironment();
    env.alsoListed = m_chooserListed;
    ApplicationsLogic::startListing(env, [self, generation](const QList<ApplicationsLogic::Entry> &entries) {
        if (self && generation == self->m_appsGeneration && self->isApplications())
            self->applyApplications(entries);
    });
}

void FolderModel::applyApplications(const QList<ApplicationsLogic::Entry> &entries)
{
    // The location's own list (Get Info's count, Copy, the name of a launch failure): never a Choose Application panel's,
    // which adds the candidates the grid hides (review of fac5bff3: Get Info counted imv once a panel had listed it).
    if (m_chooserListed.isEmpty()) {
        QVariantMap paths, names;
        for (const ApplicationsLogic::Entry &e : entries) {
            paths.insert(e.id, e.path);
            names.insert(e.id, e.name);
        }
        emit applicationsListed(paths, names);
    }
    // Rows that stay keep their selection; the others go.
    QHash<QUrl, ApplicationsLogic::Entry> next;
    KFileItemList items;
    for (const ApplicationsLogic::Entry &e : entries) {
        const QUrl url = ApplicationsLogic::entryUrl(e.id);
        KIO::UDSEntry entry;
        entry.fastInsert(KIO::UDSEntry::UDS_NAME, e.id);
        entry.fastInsert(KIO::UDSEntry::UDS_DISPLAY_NAME, e.name);
        entry.fastInsert(KIO::UDSEntry::UDS_ICON_NAME, e.icon);
        entry.fastInsert(KIO::UDSEntry::UDS_FILE_TYPE, S_IFREG);
        entry.fastInsert(KIO::UDSEntry::UDS_ACCESS, 0444);
        entry.fastInsert(KIO::UDSEntry::UDS_SIZE, 0);
        entry.fastInsert(KIO::UDSEntry::UDS_MIME_TYPE, QStringLiteral("application/x-desktop"));
        items.append(KFileItem(entry, url, true, false));
        next.insert(url, e);
    }
    m_apps = next;
    m_results->clear();
    m_results->append(items);
    // A selected row that is gone leaves the selection.
    QSet<QUrl> keep;
    for (const QUrl &url : std::as_const(m_selected)) {
        if (next.contains(url))
            keep.insert(url);
    }
    if (keep != m_selected)
        applySelection(keep);
    if (m_loading) {
        m_loading = false;
        emit loadingChanged();
    }
    emit countChanged();
}

// New and removed applications show without a reload (a package installed while the window is open).
void FolderModel::watchApplications()
{
    const QStringList old = m_appsWatcher.directories();
    if (!old.isEmpty())
        m_appsWatcher.removePaths(old);
    m_appsTimer.stop();
    if (!isApplications())
        return;
    for (const QString &dir : ApplicationsLogic::processEnvironment().applicationDirs) {
        if (QDir(dir).exists())
            m_appsWatcher.addPath(dir);
    }
}

void FolderModel::startSearch()
{
    if (isFileSearch()) {
        startFileSearch();
        return;
    }
    const QString tag = TagLogic::searchTag(m_url);
    const QUrl folder = TagLogic::searchFolder(m_url);
    m_searchLacks = 0;
    if (!folder.isLocalFile()) {
        // FilesApp only builds searches of local folders; a typed location may name anything.
        setError(tr("Tags are only searched in local folders."));
        m_loading = false;
        emit loadingChanged();
        return;
    }
    watchChanges();
    m_listTimer.start();
    m_loading = true;
    emit loadingChanged();
    m_search->start(folder.toLocalFile(), tag, showHidden());
}

void FolderModel::startFileSearch()
{
    m_searchLacks = 0;
    const auto query = SearchLogic::fromUrl(m_url);
    if (!query) {
        setError(tr("This search can’t be read."));
        m_loading = false;
        emit loadingChanged();
        return;
    }
    if (!SearchLogic::hasTerms(*query)) {
        // Nothing asked yet (a new smart folder, a cleared field with no rows): nothing listed.
        m_loading = false;
        emit loadingChanged();
        return;
    }
    const QUrl base = searchBase();
    if (!QFileInfo(base.toLocalFile()).isDir()) {
        setError(tr("The folder of this search can’t be found."));
        m_loading = false;
        emit loadingChanged();
        return;
    }
    FileSearch::Settings settings;
    settings.query = *query;
    settings.root = base.toLocalFile();
    settings.showHidden = showHidden();
    settings.localsearch = QStandardPaths::findExecutable(QStringLiteral("localsearch"));
    settings.plocate = QStandardPaths::findExecutable(QStringLiteral("plocate"));
    settings.ripgrep = QStandardPaths::findExecutable(QStringLiteral("rg"));
    settings.plocateDb = grassfield::apps::runmode::devValue("SEARCH_PLOCATE_DB");
    watchChanges();
    m_listTimer.start();
    m_loading = true;
    emit loadingChanged();
    m_fileSearch->start(settings);
}

void FolderModel::stopSearch()
{
    m_search->stop();
    m_fileSearch->stop();
}

void FolderModel::watchChanges()
{
    if (m_notify)
        return;
    // KIO announces every change made through it (this app's jobs and other KIO applications') on the session bus.
    m_notify = new OrgKdeKDirNotifyInterface(QString(), QString(), QDBusConnection::sessionBus(), this);
    connect(m_notify, &OrgKdeKDirNotifyInterface::FileRenamedWithLocalPath, this, [this](const QString &src, const QString &dst, const QString &) {
        if (isSearch())
            renameResult(QUrl(src), QUrl(dst));
    });
    connect(m_notify, &OrgKdeKDirNotifyInterface::FileRenamed, this, [this](const QString &src, const QString &dst) {
        if (isSearch())
            renameResult(QUrl(src), QUrl(dst));
    });
    connect(m_notify, &OrgKdeKDirNotifyInterface::FileMoved, this, [this](const QString &src, const QString &dst) {
        if (isSearch())
            renameResult(QUrl(src), QUrl(dst));
    });
    connect(m_notify, &OrgKdeKDirNotifyInterface::FilesRemoved, this, [this](const QStringList &files) {
        if (!isSearch())
            return;
        QList<QUrl> urls;
        for (const QString &f : files)
            urls.append(QUrl(f));
        removeResults(urls);
    });
    connect(m_notify, &OrgKdeKDirNotifyInterface::FilesChanged, this, [this](const QStringList &files) {
        if (!isSearch())
            return;
        for (const QString &f : files) {
            const QUrl url(f);
            if (m_results->rowOf(url) < 0)
                continue;
            m_results->replace(url, KFileItem(url, KFileItem::SkipMimeTypeFromContent));
            forgetThumbnail(m_small, url, true);
            forgetThumbnail(m_large, url, true);
            dropTags(url);
        }
    });
}

void FolderModel::addResults(const QStringList &paths)
{
    KFileItemList items;
    items.reserve(paths.size());
    for (const QString &path : paths) {
        // The type is guessed from the name here; rows that are shown refine it from content (data()).
        const KFileItem item(QUrl::fromLocalFile(path), KFileItem::SkipMimeTypeFromContent);
        if (!item.isNull())
            items.append(item);
    }
    m_results->append(items);
}

void FolderModel::removeResults(const QList<QUrl> &urls)
{
    bool selectionTouched = false;
    for (const QUrl &url : urls) {
        if (m_results->rowOf(url) < 0)
            continue;
        selectionTouched |= m_selected.remove(url);
        if (url == m_current)
            m_current.clear();
        forgetThumbnail(m_small, url, false);
        forgetThumbnail(m_large, url, false);
        m_tags.remove(url);
        m_comments.remove(url);
        m_styles.remove(url);
        m_results->remove({url});
    }
    if (selectionTouched)
        emit selectionChanged();
}

void FolderModel::renameResult(const QUrl &from, const QUrl &to)
{
    if (m_results->rowOf(from) < 0)
        return;
    if (isRecents()) {
        // Still a recent file under its new name; to the Trash, it leaves Recents.
        if (!to.isLocalFile()) {
            removeResults({from});
            return;
        }
        Recents::noteRenamed(from.toLocalFile(), to.toLocalFile());
        m_recentTimes.insert(to, m_recentTimes.take(from));
    } else {
        // Moved out of the searched folder (or to the Trash): it leaves the results.
        const QUrl folder = searchBase();
        if (!to.isLocalFile() || !(folder == to || folder.isParentOf(to))) {
            removeResults({from});
            return;
        }
    }
    const bool selected = m_selected.remove(from);
    forgetSorted(from);
    forgetThumbnail(m_small, from, false);
    forgetThumbnail(m_large, from, false);
    m_tags.remove(from);
    m_comments.remove(from);
    m_styles.remove(from);
    m_results->replace(from, KFileItem(to, KFileItem::SkipMimeTypeFromContent));
    if (selected)
        m_selected.insert(to);
    if (m_current == from)
        m_current = to;
    if (m_anchor == from)
        m_anchor = to;
    if (selected)
        emit selectionChanged();
}

void FolderModel::refreshFreeSpace()
{
    if (m_freeSpaceJob)
        return;
    QUrl target = m_url;
    if (isTrash())
        target = QUrl::fromLocalFile(QDir::homePath());
    if (!target.isLocalFile())
        return;
    auto *job = KIO::fileSystemFreeSpace(target);
    m_freeSpaceJob = job;
    connect(job, &KJob::result, this, [this, job] {
        const qint64 value = job->error() ? -1 : qint64(job->availableSize());
        if (value != m_freeSpace) {
            m_freeSpace = value;
            emit freeSpaceChanged();
        }
    });
}

void FolderModel::expect(const QUrl &url, bool rename)
{
    const QUrl clean = url.adjusted(QUrl::StripTrailingSlash);
    dropExpiredExpectations();
    // A new batch (nothing pending) replaces the selection with its first item.
    if (m_expected.isEmpty())
        m_expectFresh = true;
    m_expected.insert(clean, QDeadlineTimer(kExpectationLifetimeMs));
    qCDebug(lcFiles) << "expect" << clean.fileName() << "rename" << rename << "fresh" << m_expectFresh << "row now" << rowForUrl(clean);
    if (rename)
        m_renameUrl = clean;
    checkExpected();
}

void FolderModel::expectAll(const QList<QUrl> &urls)
{
    dropExpiredExpectations();
    if (m_expected.isEmpty())
        m_expectFresh = true;
    for (const QUrl &url : urls)
        m_expected.insert(url.adjusted(QUrl::StripTrailingSlash), QDeadlineTimer(kExpectationLifetimeMs));
    checkExpected();
}

void FolderModel::expectAlone(const QUrl &url)
{
    m_expectedAlone = url.isEmpty() ? QUrl() : url.adjusted(QUrl::StripTrailingSlash);
    qCDebug(lcFiles) << "expect alone" << m_expectedAlone.fileName() << "row now" << (m_expectedAlone.isEmpty() ? -1 : rowForUrl(m_expectedAlone));
    if (!m_expectedAlone.isEmpty())
        checkExpected();
}

void FolderModel::setCutUrls(const QSet<QUrl> &urls)
{
    if (urls == m_cut)
        return;
    QSet<QUrl> changed = m_cut;
    changed.unite(urls);
    changed.subtract(QSet<QUrl>(m_cut).intersect(urls));
    m_cut = urls;
    if (changed.size() > kSelectionBulkThreshold) {
        if (rowCount() > 0)
            emit dataChanged(index(0, 0), index(rowCount() - 1, 0), {CutRole});
        return;
    }
    for (const QUrl &u : std::as_const(changed)) {
        const int r = rowForUrl(u);
        if (r >= 0)
            emit dataChanged(index(r, 0), index(r, 0), {CutRole});
    }
}

void FolderModel::dropAloneWish()
{
    // The selection checkExpected makes for the wish itself is not a choice of the user's.
    if (!m_checkingExpected)
        m_expectedAlone.clear();
}

void FolderModel::dropExpiredExpectations()
{
    for (auto it = m_expected.begin(); it != m_expected.end();) {
        if (it.value().hasExpired())
            it = m_expected.erase(it);
        else
            ++it;
    }
    if (!m_renameUrl.isEmpty() && !m_expected.contains(m_renameUrl))
        m_renameUrl.clear();
}

void FolderModel::checkExpected()
{
    // select() emits dataChanged, which calls back here.
    if ((m_expected.isEmpty() && m_expectedAlone.isEmpty()) || m_checkingExpected)
        return;
    const QScopedValueRollback<bool> guard(m_checkingExpected, true);
    if (!m_expectedAlone.isEmpty()) {
        const int r = rowForUrl(m_expectedAlone);
        if (r >= 0) {
            qCDebug(lcFiles) << "reveal alone" << r << m_expectedAlone.fileName();
            m_expectedAlone.clear();
            select(r, 0);
            emit revealRequested(r, false);
        }
    }
    dropExpiredExpectations();
    const QList<QUrl> pending = m_expected.keys();
    for (const QUrl &url : pending) {
        const int r = rowForUrl(url);
        if (r < 0)
            continue;
        m_expected.remove(url);
        // The first item of a batch replaces the selection, the others join it.
        if (m_expectFresh) {
            select(r, 0);
            m_expectFresh = false;
        } else if (!m_selected.contains(url)) {
            select(r, Qt::ControlModifier);
        }
        const bool rename = url == m_renameUrl;
        if (rename)
            m_renameUrl.clear();
        qCDebug(lcFiles) << "reveal" << r << url.fileName() << "rename" << rename << "row check" << rowForUrl(url);
        emit revealRequested(r, rename);
    }
}

void FolderModel::listInto(KDirLister *lister, ListingModel::Branch *branch)
{
    lister->setAutoErrorHandlingEnabled(false);
    lister->setDelayedMimeTypes(true);
    connect(lister, &KCoreDirLister::itemsAdded, this, [this, branch](const QUrl &, const KFileItemList &items) {
        gather(items, branch);
        itemsMoved(items.urlList());
    });
    connect(lister, qOverload<>(&KCoreDirLister::completed), this, [this] {
        fill();
        m_gatherWaitMs = kGatherMs;
    });
    connect(lister, qOverload<>(&KCoreDirLister::canceled), this, &FolderModel::fill);
    connect(lister, &KCoreDirLister::itemsDeleted, this, &FolderModel::deleteRows);
    connect(lister, &KCoreDirLister::refreshItems, this, &FolderModel::refreshRows);
}

// The items of a listing under way come a few hundred at a time and in no order. Shown as they come, each batch put rows all over
// the list and had the view draw it again, 186 times for 50,000 files. They wait for the end of the listing, a pause in it, or the
// longest wait: then what is there shows, and the next wait is longer when filling the list took long.
void FolderModel::gather(const KFileItemList &items, ListingModel::Branch *branch)
{
    if (m_gathered.isEmpty())
        m_gatherSince.start();
    m_gathered[branch] += items;
    m_gatherTimer.start(FolderStyleLogic::debounceDelay(kGatherQuietMs, m_gatherWaitMs, m_gatherSince.elapsed()));
}

void FolderModel::fill()
{
    m_gatherTimer.stop();
    if (m_gathered.isEmpty())
        return;
    QElapsedTimer took;
    took.start();
    const auto gathered = std::exchange(m_gathered, {});
    // The listed folder first: the folders expanded in it are rows of it.
    if (const auto own = gathered.constFind(nullptr); own != gathered.cend())
        addRows(*own, nullptr);
    for (auto it = gathered.cbegin(); it != gathered.cend(); ++it) {
        if (it.key() && m_folder->branches().contains(it.key()))
            addRows(*it, it.key());
    }
    qCDebug(lcFiles) << "filled" << rowCount() << "rows in" << took.elapsed() << "ms," << m_listTimer.elapsed() << "ms after the start";
    m_gatherWaitMs = qBound(kGatherMs, int(took.elapsed()) * 4, kGatherMaxMs);
}

void FolderModel::addRows(const KFileItemList &items, ListingModel::Branch *branch)
{
    // Many rows at once: put in as they are, then the whole list sorted once, instead of one insertion for each place they go to.
    std::optional<SortKeys> keys;
    const bool many = items.size() >= kManyRows;
    const bool among = many && rowCount() > 0;
    if (among)
        setDynamicSortFilter(false);
    m_folder->append(items, branch, [&] {
        if (many)
            keys.emplace(this);
    });
    if (among)
        setDynamicSortFilter(true);
    keys.reset();
    // A folder whose name does not match is shown for what it holds that does.
    if (branch && !m_filterText.isEmpty()) {
        beginFilterChange();
        endFilterChange(QSortFilterProxyModel::Direction::Rows);
    }
    if (m_expandAgain.isEmpty())
        return;
    for (const KFileItem &item : items) {
        if (m_expandAgain.remove(item.url()))
            setExpanded(rowForUrl(item.url()), true);
    }
}

void FolderModel::deleteRows(const KFileItemList &items)
{
    fill();
    QList<QUrl> urls;
    urls.reserve(items.size());
    for (const KFileItem &item : items) {
        urls.append(item.url());
        if (ListingModel::Branch *branch = m_folder->branchAt(item.url()))
            collapse(branch);
    }
    m_folder->remove(urls);
    onItemsDeleted(items);
    itemsMoved(urls);
}

void FolderModel::refreshRows(const QList<QPair<KFileItem, KFileItem>> &items)
{
    fill();
    itemsMoved({});
    QList<std::pair<QUrl, KFileItem>> changes;
    changes.reserve(items.size());
    QList<QUrl> again;
    for (const auto &[from, to] : items) {
        forgetSorted(from.url());
        changes.append({from.url(), to});
        ListingModel::Branch *branch = m_folder->branchAt(from.url());
        if (branch && (from.url() != to.url() || !to.isDir())) {
            // Renamed: what it holds has other addresses now, listed again under them, the folders expanded inside it too.
            for (const ListingModel::Branch *inner : m_folder->branches()) {
                if (inner == branch || !to.isDir() || !ListingModel::within(inner, branch))
                    continue;
                // By its names: KIO may have told their new addresses already.
                QString path;
                for (const ListingModel::Branch *b = inner; b != branch; b = b->parent)
                    path.prepend(QLatin1Char('/') + b->folder.url().fileName());
                QUrl moved = to.url();
                moved.setPath(moved.path() + path);
                m_expandAgain.insert(moved);
            }
            collapse(branch);
            if (to.isDir())
                again.append(to.url());
        }
    }
    // An item renamed elsewhere (another window, another application) stays selected under its new name, as a search
    // result does (renameResult): its old URL left in the selection kept the count wrong and selected a later item of
    // that name. Before the rows change: a view reads then whether they are selected.
    bool selectionTouched = false;
    for (const auto &pair : items) {
        const QUrl from = pair.first.url();
        const QUrl to = pair.second.url();
        if (from == to)
            continue;
        if (m_selected.remove(from)) {
            m_selected.insert(to);
            selectionTouched = true;
        }
        if (m_current == from)
            m_current = to;
        if (m_anchor == from)
            m_anchor = to;
    }
    m_folder->replace(changes);
    // Changed files get a fresh thumbnail, and their tags are read again.
    for (const auto &pair : items) {
        const QUrl url = pair.second.url();
        forgetThumbnail(m_small, url, true);
        forgetThumbnail(m_large, url, true);
        dropTags(url);
    }
    if (selectionTouched)
        emit selectionChanged();
    for (const QUrl &url : std::as_const(again))
        setExpanded(rowForUrl(url), true);
}

void FolderModel::setExpandable(bool on)
{
    if (on == m_expandable)
        return;
    m_expandable = on;
    if (!on)
        collapseAll();
    emit expandableChanged();
}

bool FolderModel::expandable() const
{
    // Not the Trash: its items are put back whole. Not a search, whose rows come from everywhere already. Not a panel.
    return m_expandable && sourceModel() == m_folder && !isTrash() && m_chooser.isEmpty();
}

void FolderModel::setExpanded(int row, bool on)
{
    const KFileItem folder = itemAt(row);
    if (folder.isNull() || !folder.isDir())
        return;
    ListingModel::Branch *branch = m_folder->branchAt(folder.url());
    if (!on) {
        if (branch)
            collapse(branch);
        return;
    }
    if (branch || !expandable())
        return;
    branch = m_folder->expand(mapToSource(index(row, 0)).row());
    if (!branch)
        return;
    auto *lister = new KDirLister(this);
    branch->lister = lister;
    lister->setShowHiddenFiles(showHidden());
    listInto(lister, branch);
    const auto settled = [this, branch] {
        if (!std::exchange(branch->busy, false))
            return;
        m_folder->touch(branch->folder.url(), {ExpandingRole});
    };
    connect(lister, qOverload<>(&KCoreDirLister::completed), this, settled);
    connect(lister, qOverload<>(&KCoreDirLister::canceled), this, settled);
    connect(lister, &KCoreDirLister::jobError, this, [this, branch](KIO::Job *job) {
        const QString sentence = job ? KioPromptLogic::folderError(job->error()) : QString();
        if (job)
            qWarning().noquote() << "files: expanding" << branch->folder.url().toDisplayString() << "failed:" << job->error() << job->errorString();
        refuseBranch(branch, sentence);
    });
    m_folder->touch(folder.url(), {ExpandedRole, ExpandingRole});
    openBranch(branch);
}

// KIO resolves a local folder's path on the calling thread: a mount that does not answer would hold the window. So the folder's
// file system is asked first, on a worker (FsKindCache; probeAnswered comes back here), and until it answers the row waits.
void FolderModel::openBranch(ListingModel::Branch *branch, bool probed)
{
    const QUrl url = branch->folder.targetUrl();
    if (url.isLocalFile()) {
        const QString dir = url.adjusted(QUrl::StripTrailingSlash).toLocalFile();
        FsKindCache *kinds = FsKindCache::instance();
        const bool known = probed || kinds->kindOf(dir) != FsKind::Kind::Unknown || !kinds->canonicalOf(dir).isEmpty();
        // As setUrl: nothing is listed of a folder an Expand or a Compress is filling, reached by its name or by a link.
        if (LaunchGuard::insideStaging(dir) || LaunchGuard::insideStaging(kinds->canonicalOf(dir))) {
            refuseBranch(branch, tr("This folder can’t be shown: Files is expanding or compressing items in it."));
            return;
        }
        if (!known)
            return;
    }
    branch->lister->openUrl(url);
}

void FolderModel::refuseBranch(ListingModel::Branch *branch, const QString &sentence)
{
    const QString name = branch->folder.text();
    collapse(branch);
    if (!sentence.isEmpty())
        emit expandFailed(name, sentence);
}

void FolderModel::collapse(ListingModel::Branch *branch)
{
    const QUrl folder = branch->folder.url();
    const QList<QUrl> gone = m_folder->inside(branch);
    for (const ListingModel::Branch *b : m_folder->branches()) {
        if (!ListingModel::within(b, branch) || !b->lister)
            continue;
        m_gathered.remove(const_cast<ListingModel::Branch *>(b));
        // Perhaps from one of its own signals.
        b->lister->disconnect(this);
        b->lister->stop();
        b->lister->deleteLater();
    }
    // What was selected inside is out of sight: the folder takes its place, unless something else is selected too.
    QSet<QUrl> next = m_selected;
    for (const QUrl &url : gone) {
        next.remove(url);
        forgetThumbnail(m_small, url, false);
        forgetThumbnail(m_large, url, false);
        m_tags.remove(url);
        m_comments.remove(url);
        m_styles.remove(url);
    }
    if (next.isEmpty() && !m_selected.isEmpty())
        next = {folder};
    const bool wasCurrent = gone.contains(m_current);
    if (gone.contains(m_anchor))
        m_anchor = folder;
    m_folder->collapse(branch);
    m_folder->touch(folder, {ExpandedRole, ExpandingRole});
    applySelection(next);
    if (wasCurrent)
        setCurrent(folder);
}

void FolderModel::collapseAll()
{
    for (;;) {
        const QList<ListingModel::Branch *> branches = m_folder->branches();
        if (branches.isEmpty())
            return;
        // The first expanded one is in none of the others still there.
        collapse(branches.first());
    }
}

bool FolderModel::isExpanded(int row) const
{
    return m_folder->branchAt(urlAt(row)) != nullptr;
}

int FolderModel::holderRow(int row) const
{
    const ListingModel::Branch *branch = row < 0 || row >= rowCount() ? nullptr : rows()->branchHolding(mapToSource(index(row, 0)).row());
    return branch ? rowForUrl(branch->folder.url()) : -1;
}

void FolderModel::onItemsDeleted(const KFileItemList &items)
{
    bool selectionTouched = false;
    for (const KFileItem &item : items) {
        const QUrl url = item.url();
        if (url.adjusted(QUrl::StripTrailingSlash) == m_url) {
            emit redirected(m_url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash));
            continue;
        }
        selectionTouched |= m_selected.remove(url);
        if (url == m_current)
            m_current.clear();
        forgetThumbnail(m_small, url, false);
        forgetThumbnail(m_large, url, false);
        m_tags.remove(url);
        m_comments.remove(url);
        m_styles.remove(url);
    }
    if (selectionTouched)
        emit selectionChanged();
    m_structureTimer.start();
    refreshFreeSpace();
}

void FolderModel::setError(const QString &error, const QString &detail, bool retries)
{
    if (error == m_error && detail == m_errorDetail && retries == m_errorRetries)
        return;
    m_error = error;
    m_errorRetries = retries;
    m_errorDetail = error.isEmpty() ? QString() : detail;
    emit errorChanged();
}
