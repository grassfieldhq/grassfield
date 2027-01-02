#pragma once

#include "runmode.h"
#include "shortcutstyle.h"

#include <QCoreApplication>
#include <QDBusPendingCallWatcher>
#include <QFileSystemWatcher>
#include <QHash>
#include <QJSValue>
#include <QList>
#include <QMimeData>
#include <QDeadlineTimer>
#include <QElapsedTimer>
#include <QObject>
#include <QPointF>
#include <QDateTime>
#include <QPointer>
#include <QProcess>
#include <QSet>
#include <QSettings>
#include <QThreadPool>
#include <QTimer>
#include <QUrl>
#include <QVariantList>

#include "folderstylestore.h"
#include "folderviews.h"
#include "templates.h"
#include "useractions.h"
#include "transferqueue.h"
#include "windowsstore.h"
#include "glancecopies.h"
#include "glancelink.h"
#include "savedsearches.h"
#include "archivejob.h"
#include "batchops.h"
#include "operationerror.h"
#include "sleepblock.h"
#include "workmarker.h"
#include "desktopnotice.h"
#include "undobook.h"
#include "tagstore.h"
#include "factsreader.h"
#include "picturejob.h"
#include "trashage.h"

#include <functional>

class FolderModel;
class FolderSync;
class KJob;
namespace KIO
{
class CopyJob;
class DirectorySizeJob;
}
namespace LaunchGuard {
struct Facts;
struct RunPlan;
enum class Verdict;
}
namespace ProgramLaunch {
enum class Approval;
}
namespace grassfield::apps {
class OngoingPublisher;
}
class PlacesModel;
class ConnectDevices;
class KioPrompts;
class DocumentIndex;
class ItemVersions;

// Application services for the QML windows. Every file operation is a KIO job (copy, move, trash,
// restore, mkdir, rename, delete, empty trash, paste), recorded in KIO::FileUndoManager where KIO
// supports undo. Opening uses KIO::OpenUrlJob / ApplicationLauncherJob (MIME associations from
// KService). Nothing here reimplements KIO: names and selection are the only app-side logic.
class FilesApp : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QObject *places READ places CONSTANT)
    // KIO's questions (conflicts, skips, certificates…), shown as sheets by the browser window (ADR-0035 D-12 a).
    Q_PROPERTY(QObject *prompts READ prompts CONSTANT)
    // The index that searches inside documents, which Files offers to install (DocumentIndex).
    Q_PROPERTY(QObject *documentIndex READ documentIndex CONSTANT)
    // Files' Choose Application panels (Open With > Other…, KIO's question when a type has no application; ADR-0035 D-5,
    // step 5c): qml/Main.qml makes each one.
    Q_PROPERTY(QObject *applicationChooser READ applicationChooser CONSTANT)
    // The backups' versions of an item (ADR-0104): VersionsWindow.qml and the menus' Previous Versions….
    Q_PROPERTY(QObject *versions READ versions CONSTANT)
    // The Store's answer to `grassfield-store --removable` (JSON text, "" until it came): which applications of the Applications
    // location it may uninstall (ADR-0046). The QML reads it with UninstallLogic.parse and removes nothing itself.
    Q_PROPERTY(QString removableText READ removableText NOTIFY removableTextChanged)
    Q_PROPERTY(QString homePath READ homePath CONSTANT)
    Q_PROPERTY(QObject *glanceOwner READ glanceOwner NOTIFY glanceOwnerChanged)
    Q_PROPERTY(QList<QUrl> initialUrls READ initialUrls CONSTANT)
    // The windows to open at the start: {folder, select: the items to select there} (NavLogic::startWindows).
    Q_PROPERTY(QVariantList startWindows READ startWindows CONSTANT)
    Q_PROPERTY(bool dark READ dark NOTIFY appearanceChanged)
    Q_PROPERTY(bool devSession READ devSession CONSTANT)
    Q_PROPERTY(bool reduceMotion READ reduceMotion NOTIFY appearanceChanged)
    // Settings > Mouse > Open with one click (pointer.openWithOneClick): a plain click opens the item.
    Q_PROPERTY(bool openWithOneClick READ openWithOneClick NOTIFY appearanceChanged)
    Q_PROPERTY(QVariantList connectDevices READ connectDevices NOTIFY connectDevicesChanged)
    // accessibility.increaseContrast and accessibility.textSize (1 to 1.3), as the Store reads them (ADR-0039 step 23).
    Q_PROPERTY(bool increaseContrast READ increaseContrast NOTIFY appearanceChanged)
    Q_PROPERTY(qreal textScale READ textScale NOTIFY appearanceChanged)
    // The top-level density setting: comfort, compact or dense (apps/density.h; cahier des charges R-5.4).
    Q_PROPERTY(QString density READ density NOTIFY appearanceChanged)
    // windows.controlsSide: "left" or "right", the side of the capsule (apps/controlsside.h; cahier des charges R-4.1.5).
    Q_PROPERTY(QString controlsSide READ controlsSide NOTIFY appearanceChanged)
    // The session's Mist (apps/mist.h), for the print sheet alone: every other window here is opaque.
    Q_PROPERTY(qreal mistTransparency READ mistTransparency NOTIFY appearanceChanged)
    Q_PROPERTY(QString mistLevel READ mistLevel NOTIFY appearanceChanged)
    // windows.titlebarDoubleClick of grassfield.json: zoom (default), minimize or none (the toolbar's double-click).
    Q_PROPERTY(QString titlebarDoubleClick READ titlebarDoubleClick NOTIFY appearanceChanged)
    // False when the shell says the compositor plugin is absent: the minimize light is greyed (ADR-0015 Q4b, chromecaps.h).
    Q_PROPERTY(bool canMinimize READ canMinimize NOTIFY appearanceChanged)
    // accent.color: multicolor (the Grassfield green), blue, purple, pink, red, orange, yellow, green or graphite.
    Q_PROPERTY(QString accentColor READ accentColor NOTIFY appearanceChanged)
    Q_PROPERTY(QString accentHighlight READ accentHighlight NOTIFY appearanceChanged)
    // keyboard.shortcutStyle resolved for this device: "mac" (keycap symbols in menus) or "pc" (text), shortcutstyle.h.
    Q_PROPERTY(QString shortcutStyle READ shortcutStyle NOTIFY appearanceChanged)
    Q_PROPERTY(QString iconMode READ iconMode NOTIFY appearanceChanged)
    Q_PROPERTY(QString iconTint READ iconTint NOTIFY appearanceChanged)
    // icons.folderColor: "theme", "accent" or "#rrggbb" (every folder icon).
    Q_PROPERTY(QString folderColor READ folderColor NOTIFY appearanceChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY undoChanged)
    Q_PROPERTY(QString undoText READ undoText NOTIFY undoChanged)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY undoChanged)
    Q_PROPERTY(QString redoText READ redoText NOTIFY undoChanged)
    Q_PROPERTY(bool canPaste READ canPaste NOTIFY clipboardChanged)
    Q_PROPERTY(int clipboardCount READ clipboardCount NOTIFY clipboardChanged)
    // What else the clipboard holds that Paste makes a file of, as on the desktop: "image", "text", or "" (items count first).
    Q_PROPERTY(QString clipboardContent READ clipboardContent NOTIFY clipboardChanged)
    // The clipboard still holds the items Files cut, not pasted yet (decision F-18); another file manager's cut fades its items
    // (cut role) but is not Files' to cancel.
    Q_PROPERTY(bool cutPending READ cutPending NOTIFY clipboardChanged)
    Q_PROPERTY(QString activity READ activity NOTIFY activityChanged)
    Q_PROPERTY(int activityPercent READ activityPercent NOTIFY activityChanged)
    // The progress window (FP-68, Finder-Copy): [{id, title, detail, percent}] of the running copies, moves and deletions,
    // the newest last; cancelJob(id) stops one (KIO undoes nothing of what is done).
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY jobsChanged)
    Q_PROPERTY(QVariantList reports READ reports NOTIFY reportsChanged)
    // Persisted preferences (QSettings "Grassfield/Files").
    Q_PROPERTY(QString viewMode READ viewMode WRITE setViewMode NOTIFY prefsChanged)
    // The default grouping, icon size and list columns, each only once View Options set it: {groupBy, iconSize, columns}.
    Q_PROPERTY(QVariantMap defaultView READ defaultView NOTIFY prefsChanged)
    Q_PROPERTY(int sortKey READ sortKey WRITE setSortKey NOTIFY prefsChanged)
    Q_PROPERTY(bool sortDescending READ sortDescending WRITE setSortDescending NOTIFY prefsChanged)
    Q_PROPERTY(bool foldersFirst READ foldersFirst WRITE setFoldersFirst NOTIFY prefsChanged)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY prefsChanged)
    // The gallery view shows its info panel (name, kind, dates, tags of the shown item).
    Q_PROPERTY(bool galleryInfo READ galleryInfo WRITE setGalleryInfo NOTIFY prefsChanged)
    // View > Show Preview (Shift+Cmd+P) in the icon and list views (view/preview) and the column view's preview column
    // (view/columnPreview); the gallery's is galleryInfo.
    Q_PROPERTY(bool previewPane READ previewPane WRITE setPreviewPane NOTIFY prefsChanged)
    Q_PROPERTY(bool columnPreview READ columnPreview WRITE setColumnPreview NOTIFY prefsChanged)
    // The person's templates, for New File: [{file, name}]; and whether the session has a folder for them.
    Q_PROPERTY(QVariantList templates READ templates NOTIFY templatesChanged)
    Q_PROPERTY(bool hasTemplatesFolder READ hasTemplatesFolder CONSTANT)
    // Whether the person has actions of their own (ADR-0088); says when the list of them changes.
    Q_PROPERTY(bool hasUserActions READ hasUserActions NOTIFY userActionsChanged)
    // Copies and moves one after the other (transfers/oneAtATime), or together.
    Q_PROPERTY(bool oneTransferAtATime READ oneTransferAtATime WRITE setOneTransferAtATime NOTIFY prefsChanged)
    // The share of a window's width the left one of two folders has (view/leftFolderShare); 0: a half.
    Q_PROPERTY(double leftFolderShare READ leftFolderShare WRITE setLeftFolderShare NOTIFY prefsChanged)
    // The widths chosen for the sidebar and the preview pane of every window (view/sidebarWidth, view/previewWidth); 0: the usual one.
    Q_PROPERTY(int sidebarWidth READ sidebarWidth WRITE setSidebarWidth NOTIFY prefsChanged)
    Q_PROPERTY(int previewWidth READ previewWidth WRITE setPreviewWidth NOTIFY prefsChanged)
    // View > Show Tab Bar (Finder, Shift+Cmd+T): the tab bar stays visible with one tab (view/tabBar, every window).
    Q_PROPERTY(bool tabBarShown READ tabBarShown WRITE setTabBarShown NOTIFY prefsChanged)
    // View > Show Path Bar (Alt+Cmd+P), Show Status Bar (Cmd+/), Show Sidebar (Ctrl+Cmd+S): hidden, hidden and shown by
    // default, as in the Finder (decision F-11; view/pathBar, view/statusBar, view/sidebar, every window).
    Q_PROPERTY(bool pathBarShown READ pathBarShown WRITE setPathBarShown NOTIFY prefsChanged)
    Q_PROPERTY(bool statusBarShown READ statusBarShown WRITE setStatusBarShown NOTIFY prefsChanged)
    Q_PROPERTY(bool sidebarShown READ sidebarShown WRITE setSidebarShown NOTIFY prefsChanged)
    // The size of the last browser window resized or closed (ADR-0026 part 1), 0 when none was kept yet. Read when a
    // window opens only: a window never follows another one's size.
    Q_PROPERTY(int windowWidth READ windowWidth NOTIFY windowSizeChanged)
    Q_PROPERTY(int windowHeight READ windowHeight NOTIFY windowSizeChanged)
    // This process keeps its windows for the next start (WindowsMemory.qml, ADR-0086 B): the one that has the name of Files on the bus.
    Q_PROPERTY(bool remembersWindows READ remembersWindows CONSTANT)
    // Files' settings (FilesSettings.qml; docs/specs/files.md, "Settings"), beside those of the View menu.
    // Where new windows and tabs open: the home folder, or the place chosen (windows/newWindow).
    Q_PROPERTY(QUrl newWindowUrl READ newWindowUrl WRITE setNewWindowUrl NOTIFY prefsChanged)
    // Started without a place, Files opens the windows of last time (windows/restore, on).
    Q_PROPERTY(bool restoresWindows READ restoresWindows WRITE setRestoresWindows NOTIFY prefsChanged)
    // A rename that changes the extension of a file asks first (rename/warnExtension, on).
    Q_PROPERTY(bool warnsExtension READ warnsExtension WRITE setWarnsExtension NOTIFY prefsChanged)
    // Opening an archive shows what it holds (ADR-0089) instead of expanding it.
    // The folders of a Git project show what changed in them (docs/specs/files.md, Git); whether Git is there to say it.
    Q_PROPERTY(bool showsGit READ showsGit WRITE setShowsGit NOTIFY prefsChanged)
    Q_PROPERTY(bool hasGit READ hasGit CONSTANT)
    Q_PROPERTY(bool archivesAsFolders READ archivesAsFolders WRITE setArchivesAsFolders NOTIFY prefsChanged)
    // The search field looks in the folder shown (search/inFolder, off: in the home folder).
    Q_PROPERTY(bool searchesFolder READ searchesFolder WRITE setSearchesFolder NOTIFY prefsChanged)
    // What has been in the Trash for more than 30 days is deleted (trash/removeOld, off; TrashAge).
    Q_PROPERTY(bool removesOldTrash READ removesOldTrash WRITE setRemovesOldTrash NOTIFY prefsChanged)
    // This process (a dragged tab names it: a tab dropped into another Files process is refused).
    Q_PROPERTY(qint64 processId READ processId CONSTANT)
    // The key window (QGuiApplication::focusWindow), null while no window of Files has the keyboard. A window's own
    // `active` cannot tell: Qt reports a window and its transient children active together.
    Q_PROPERTY(QObject *focusWindow READ focusWindow NOTIFY focusWindowChanged)
    // Translated names of the seven colour tags, in palette order (tokens files.tagRed ... files.tagGray).
    Q_PROPERTY(QStringList colorTagNames READ colorTagNames CONSTANT)
    // Changes whenever Files writes tags (bindings that show tag states re-read them).
    Q_PROPERTY(int tagRevision READ tagRevision NOTIFY tagRevisionChanged)
    Q_PROPERTY(int factsRevision READ factsRevision NOTIFY factsRevisionChanged)
    // Tags removed from the sidebar (stored names), for the Tags section's menu that lists them again.
    Q_PROPERTY(QStringList hiddenTags READ hiddenTags NOTIFY hiddenTagsChanged)

public:
    UndoBook *undoBook() const { return m_book; }
    explicit FilesApp(const QList<QUrl> &initialUrls, QObject *parent = nullptr);
    // Writes the view settings still pending (the only wait for another process's lock, bounded), and waits for the
    // pictures being turned.
    ~FilesApp() override;

    QObject *places() const;
    // The phones plugged in are among the places from now on (PlacesModel::followPhones).
    void followPhones();
    QObject *prompts() const;
    QObject *documentIndex() const;
    QObject *applicationChooser() const;
    QObject *versions() const;
    QString homePath() const;
    QList<QUrl> initialUrls() const { return m_initialUrls; }
    QVariantList startWindows() const;
    // The windows `urls` ask for, as startWindows, with nothing to expand: a folder each, or with `select` the folder of each item.
    Q_INVOKABLE QVariantList windowsFor(const QList<QUrl> &urls, bool select) const;
    // --select: the initial locations are items to show in their folder. Before the QML is loaded.
    void setSelectInitial(bool select) { m_selectInitial = select; }
    // --open (ADR-0083): the initial locations are opened as a double-click opens them. Whether that needs no window: every one is a
    // document an application opens (no folder, no archive to expand, no program or refusal to answer for).
    void setOpenInitial(bool open) { m_openInitial = open; }
    bool opensWithoutWindow() const;
    // Opens them, folders excepted (their window is the answer). Nothing without --open.
    void openInitialLocations();
    // --select, --folders: nothing of the initial locations is opened, no archive is expanded (ADR-0082). Before the QML is loaded.
    void setShowOnly(bool only) { m_showOnly = only; }
    bool dark() const { return m_dark; }
    bool openWithOneClick() const { return m_openWithOneClick; }
    // A dev session (runmode.h): never offers anything that touches the owner's real trash (ADR-0011).
    bool devSession() const { return grassfield::apps::runmode::dev(); }
    bool reduceMotion() const { return m_reduceMotion; }
    bool increaseContrast() const { return m_increaseContrast; }
    qreal textScale() const { return m_textScale; }
    QString density() const { return m_density; }
    QString controlsSide() const { return m_controlsSide; }
    qreal mistTransparency() const { return m_mistTransparency; }
    QString mistLevel() const { return m_mistLevel; }
    QString titlebarDoubleClick() const { return m_titlebarDoubleClick; }
    bool canMinimize() const { return m_canMinimize; }
    // Icon appearance (ADR-0014): default | dark | clear | tinted, and "accent" or #rrggbb.
    QString accentColor() const { return m_accentColor; }
    QString accentHighlight() const { return m_accentHighlight; }
    QString shortcutStyle() const { return m_shortcutStyle; }
    QString iconMode() const { return m_iconMode; }
    QString iconTint() const { return m_iconTint; }
    QString folderColor() const { return m_folderColor; }
    bool canUndo() const;
    QString undoText() const;
    bool canRedo() const;
    QString redoText() const;
    bool canPaste() const;
    int clipboardCount() const;
    QString clipboardContent() const;
    // A cut Files wrote (its own mark and the same items) is still on the clipboard.
    bool cutPending() const;
    QString activity() const { return m_activity; }
    int activityPercent() const { return m_activityPercent; }
    QVariantList jobs() const { return m_jobList; }
    Q_INVOKABLE void cancelJob(int id);
    // A copy or a move of `jobs` (docs/specs/files.md, "Transfers"): paused; goes on, or starts before the others when it waits; one place
    // earlier. And every paused one goes on: no window is left to show them.
    Q_INVOKABLE void pauseJob(int id);
    Q_INVOKABLE void resumeJob(int id);
    Q_INVOKABLE void moveJobUp(int id);
    Q_INVOKABLE void resumeJobs();
    // The copies and moves that ended without some of their items: {id, title, detail, left, items: [{name, url, reason}]}. A report stays
    // until it is dismissed.
    QVariantList reports() const { return m_reports; }
    Q_INVOKABLE void dismissReport(int id);
    Q_INVOKABLE void dismissReports();
    bool oneTransferAtATime() const { return m_transfers.oneAtATime(); }
    void setOneTransferAtATime(bool on);
    // The Copy window's rows wait this long before they are published (the Finder shows the window for copies that last).
    static constexpr int kProgressDelayMs = 250;
    // Tests only: a shorter wait (0 restores the default), so a copy that ends within 250 ms on a fast disk still publishes.
    void setProgressDelayForTests(int ms);
    // Open With > Change All… (FP-65): `storageId` becomes the default application of the item's type. In the Grassfield
    // session (XDG_CURRENT_DESKTOP names it) the choice goes to the session's own list, $XDG_CONFIG_HOME/grassfield-mimeapps.list,
    // which every toolkit reads there before mimeapps.list (decision F-19: the Omarchy session keeps its defaults);
    // elsewhere to mimeapps.list (KApplicationTrader). defaultApplication() answers the choice at once (KService's cache
    // reads the file again within 1.5 s).
    Q_INVOKABLE QString mimeTypeOf(const QUrl &url) const;
    Q_INVOKABLE QString defaultApplication(const QString &mimeType) const;
    Q_INVOKABLE bool setDefaultApplication(const QString &mimeType, const QString &storageId);
    // Get Info > Open with > Other…: the Choose Application panel for the item's type; `callback(storageId, name)` runs with the
    // application chosen (any installed one, its desktop file need not list the type), not at all for none. Nothing changes
    // until Change All….
    Q_INVOKABLE void chooseDefaultApplication(const QUrl &url, const QJSValue &callback);
    // Open With's Option item, Always Open With: `storageId` becomes the default of every type among `urls` it opens (Linux
    // has no per-document choice, decision F-19), then opens them.
    Q_INVOKABLE void alwaysOpenWith(const QString &storageId, const QList<QUrl> &urls);

    QString viewMode() const;
    QVariantMap defaultView() const;
    void setViewMode(const QString &mode);
    int sortKey() const;
    void setSortKey(int key);
    bool sortDescending() const;
    void setSortDescending(bool on);
    bool foldersFirst() const;
    void setFoldersFirst(bool on);
    bool showHidden() const;
    void setShowHidden(bool on);
    bool galleryInfo() const;
    void setGalleryInfo(bool on);
    bool tabBarShown() const;
    void setTabBarShown(bool on);
    bool pathBarShown() const;
    void setPathBarShown(bool on);
    bool statusBarShown() const;
    void setStatusBarShown(bool on);
    bool sidebarShown() const;
    void setSidebarShown(bool on);
    bool previewPane() const;
    void setPreviewPane(bool on);
    bool columnPreview() const;
    QVariantList templates() const;
    bool hasTemplatesFolder() const { return !m_templates.folder().isEmpty(); }
    bool hasUserActions() const { return !m_userActions.list().isEmpty(); }
    double leftFolderShare() const;
    void setLeftFolderShare(double share);
    int sidebarWidth() const { return keptWidth(QStringLiteral("view/sidebarWidth")); }
    void setSidebarWidth(int width) { keepWidth(QStringLiteral("view/sidebarWidth"), width); }
    int previewWidth() const { return keptWidth(QStringLiteral("view/previewWidth")); }
    void setPreviewWidth(int width) { keepWidth(QStringLiteral("view/previewWidth"), width); }
    void setColumnPreview(bool on);
    int windowWidth() const;
    bool restoresWindows() const;
    void setRestoresWindows(bool on);
    void setNewWindowUrl(const QUrl &url); // empty: the home folder
    bool showsGit() const;
    void setShowsGit(bool on);
    bool hasGit() const;
    // Files' own windows show it, not the Open and Save panels: called by Files' main before its first window.
    void followGit();
    bool archivesAsFolders() const;
    void setArchivesAsFolders(bool on);
    bool warnsExtension() const;
    void setWarnsExtension(bool on);
    bool searchesFolder() const;
    void setSearchesFolder(bool on);
    // What has been in the Trash for more than TrashAge::kDays is deleted (trash/removeOld, off): by the Files that has the name on the
    // bus, never in a dev session.
    bool removesOldTrash() const;
    void setRemovesOldTrash(bool on);
    // How many items that is now: oldTrashCounted answers (-1: the Trash cannot be read).
    Q_INVOKABLE void countOldTrash();
    bool remembersWindows() const { return m_remembersWindows; }
    void setRemembersWindows(bool remembers) { m_remembersWindows = remembers; } // before QML loads
    void startTrashAge(); // this process does it, when it is wanted
    // The windows of last time ({width, height, current, tabs: [{url, view}]}); the same, about to be opened; those to keep in their place.
    Q_INVOKABLE QVariantList savedWindows() const { return m_windowsStore.windows(); }
    Q_INVOKABLE QVariantList openSavedWindows() { return m_windowsStore.open(); }
    Q_INVOKABLE void saveWindows(const QVariantList &windows);
    int windowHeight() const;
    QUrl newWindowUrl() const;
    qint64 processId() const { return QCoreApplication::applicationPid(); }
    QObject *focusWindow() const;
    QStringList colorTagNames() const;
    int tagRevision() const { return m_tagRevision; }
    int factsRevision() const { return m_factsRevision; }
    QStringList hiddenTags() const { return m_hiddenTags; }

    // Keeps the size of a browser window for the next one (bounded; nothing is written for an unchanged size). `own` is called when the person
    // gave it that size, not the session (WindowFrame).
    Q_INVOKABLE void rememberWindowSize(int width, int height, const QJSValue &own = QJSValue());
    // Rename N Items opens on the kind of renaming used last ("0" Replace Text, "1" Add Text, "2" Format: the first time).
    Q_INVOKABLE QString renameMode() const;
    Q_INVOKABLE void keepRenameMode(const QString &mode);
    // Per-folder view settings (FolderViews, docs/specs/files.md F-3): {mode, sortKey, sortDescending} with only the
    // fields set for `url`; an empty map when the folder uses the defaults.
    Q_INVOKABLE QVariantMap folderView(const QUrl &url) const;
    // The folder has no settings of its own any more: it follows the defaults.
    Q_INVOKABLE void forgetFolderView(const QUrl &url);
    // View Options > Use as Default (FP-86): `view`, as folderView gives it, is what a folder without settings of its own gets.
    Q_INVOKABLE void setDefaultView(const QVariantMap &view);
    // Sets the given fields (mode, sortKey, sortDescending) for `url`; other fields stay as stored.
    Q_INVOKABLE void setFolderView(const QUrl &url, const QVariantMap &fields);

    // Quick actions of the preview pane (ImageRotate): the local pictures among `urls` that Files can turn without a loss
    // (JPEG through its orientation tag; PNG, BMP), none for a selection of more than kMaxQuickActionItems (each is looked
    // at on disk as the selection changes); and the turn itself, on a thread of its own (errors in the banner).
    static constexpr int kMaxQuickActionItems = 100;
    Q_INVOKABLE QList<QUrl> rotatableImages(const QList<QUrl> &urls) const;
    Q_INVOKABLE void rotateImages(const QList<QUrl> &urls, bool clockwise);
    // The local pictures among `urls` that copies can be made of (PictureCopy::reads), with the same bound; the name the copy of one gets;
    // and the copies, made beside the originals by a job of the progress window, one Undo step: `format` "jpeg", "png" or "webp", no side
    // longer than `longest` pixels (0: as it is). createPdf: one file, a page for each. `folder` selects what was made.
    Q_INVOKABLE QList<QUrl> copiablePictures(const QList<QUrl> &urls) const;
    Q_INVOKABLE QString pictureCopyName(const QUrl &url, const QString &format) const;
    Q_INVOKABLE void copyPictures(const QList<QUrl> &urls, const QString &format, int longest, QObject *folder = nullptr);
    Q_INVOKABLE void createPdf(const QList<QUrl> &urls, QObject *folder = nullptr);
    // Annotate a Copy: a PNG copy of one picture, made as the others, then opened in the editor of Capture (docs/specs/capture-suite.md
    // section 2.4), where it is drawn on, cropped, turned. False when it is not one picture, or without that editor.
    Q_INVOKABLE bool canAnnotate(const QList<QUrl> &urls) const;
    Q_INVOKABLE void annotateCopy(const QUrl &url, QObject *folder = nullptr);

    // The person's own actions (ADR-0088, docs/specs/files.md "Actions of your own") that take the items at `urls`: {file, name}. None for an
    // item that is not on this computer.
    Q_INVOKABLE QVariantList userActions(const QList<QUrl> &urls, QObject *folder) const;
    // Runs the one of that file with the items: after a question the first time and each time it has changed. `shown`: the folder shown.
    Q_INVOKABLE void runUserAction(const QString &file, const QList<QUrl> &urls, const QUrl &shown);
    // Their folder, made when it is missing, for the person alone, with a text that says how; empty when it can't be made.
    Q_INVOKABLE QUrl openActionsFolder();

    // Makes `parent` the owner of `object` (QObject parent). A tab moved to another window must belong to it: setting an
    // item's visual parent in QML keeps its first owner, whose destruction would take the tab along.
    Q_INVOKABLE void reparent(QObject *object, QObject *parent);

    // A new folder listing owned by `parent` (a QML item: the listing dies with its view).
    Q_INVOKABLE QObject *createFolderModel(QObject *parent);

    // Pure helpers (FileLogic) for QML.
    Q_INVOKABLE QVariantList pathSegments(const QUrl &url) const;
    Q_INVOKABLE QString formatSize(qint64 bytes) const;
    Q_INVOKABLE bool isValidFileName(const QString &name) const;
    Q_INVOKABLE int baseNameLength(const QString &name, bool isDir) const;
    Q_INVOKABLE bool defaultDescending(int sortKey) const;
    Q_INVOKABLE QString uriList(const QList<QUrl> &urls) const;
    // What a drag of `urls` carries: text/uri-list for every app, and the same list under a name of our own, which Files, the desktop and
    // the Dock read first: between two programs Qt asks the documents portal for the first one and, when the portal answers late,
    // hands over its key in place of the list (A4-48).
    Q_INVOKABLE QVariantMap dragData(const QList<QUrl> &urls) const;
    // The items of the drop being delivered: read from the drag itself (readDrop), else `urls`, what Qt read, without what is no
    // address.
    Q_INVOKABLE QList<QUrl> droppedUrls(const QList<QUrl> &urls) const;
    // URL comparisons for QML: QML's url-to-string conversion is not canonical (a QUrl may print
    // percent-encoded or not depending on where it came from), so equality is decided on parsed QUrls.
    Q_INVOKABLE bool sameUrl(const QUrl &a, const QUrl &b) const;
    // `url` is `folder` or something in it, however each is written (QML gives an address encoded or not: "CLE%20AWA").
    Q_INVOKABLE bool isInside(const QUrl &url, const QUrl &folder) const;
    // The address Files lists a location under (NavLogic::canonicalUrl: trash:/// is trash:/).
    Q_INVOKABLE QUrl canonicalUrl(const QUrl &url) const;
    Q_INVOKABLE bool isDirectChild(const QUrl &parent, const QUrl &child) const;
    // "Go to Folder": "~", "~/x", absolute paths, paths relative to `base`, or URLs. Invalid if no such folder.
    Q_INVOKABLE QUrl resolveLocation(const QString &text, const QUrl &base) const;
    // The address resolveLocation reads, without reading the disk (a local URL whether or not a folder is there; invalid for
    // empty text): the panels ask the disk off the GUI thread (grassfield-portal's FileChooser::probe).
    Q_INVOKABLE QUrl locationUrl(const QString &text, const QUrl &base) const;

    // Opening, the Gatekeeper way (LaunchGuard, ProgramLaunch; ADR-0011 amendment 2026-11-08, docs/specs/security.md "Files
    // opens apps the Gatekeeper way"): folders and documents through KIO; a native program or AppImage runs, after a sheet when
    // it came from the Internet or must be allowed to run; a script opens in the text editor; Windows and Java programs and
    // other systems' apps are explained; app launchers are refused.
    Q_INVOKABLE void open(const QList<QUrl> &urls);
    // [{id, name, isDefault}] of the applications registered for the first item's MIME type, the default first. withTerminal
    // (the Open With menus): one executable script on this computer also gets {id: "grassfield:terminal", name: "Terminal",
    // terminal: true} last, which runs it in the session's terminal (never a default application).
    Q_INVOKABLE QVariantList applicationsFor(const QList<QUrl> &urls, bool withTerminal = false) const;
    Q_INVOKABLE void openWith(const QString &storageId, const QList<QUrl> &urls);
    // Open With > Other…: the Choose Application panel for `urls`; the application chosen opens them (openWith).
    Q_INVOKABLE void chooseApplication(const QList<QUrl> &urls);
    // The Applications location (grassfield-apps:/): the installed applications as Finder's Applications folder shows them.
    // launchApplication starts the application of a grassfield-app:/<id> item (nothing else) the way the shell's
    // Apps grid does (ApplicationsLogic::launchCommand: xdg-terminal-exec for Terminal=true, uwsm-app scope in a session).
    Q_INVOKABLE QUrl applicationsUrl() const;
    // An application's item in that location (grassfield-app:/<desktop id>), and the desktop id of such an item ("" for any
    // other URL): grassfield-portal's Choose Application panel answers with it.
    Q_INVOKABLE QUrl applicationUrl(const QString &id) const;
    Q_INVOKABLE QString applicationId(const QUrl &url) const;
    // True (and operationFailed with the permission message) when `urls` hold an item of the Applications location or the
    // location itself: nothing can be done to them but opening. Also true (with its own message) for an item under an Expand
    // or Compress staging name (stagingItem): Files never renames, copies, moves, trashes or changes one.
    bool refuseApplicationItems(const QList<QUrl> &urls);
    // What is said when a folder's file system has not answered a read in time (Workers::within, Workers::answer; stability
    // audit ST-F02): the operation is not started, and nothing is held.
    static QString notAnswering();
    // A local item under an Expand or Compress staging name, by its path or a link's target (LaunchGuard::insideStaging).
    static bool stagingItem(const QUrl &url);
    QList<QUrl> applicationFiles(const QList<QUrl> &urls) const;
    Q_INVOKABLE bool isApplicationUrl(const QUrl &url) const;
    // How many applications the Applications location lists (the location's card shows it as its size).
    Q_INVOKABLE int applicationsCount() const;
    Q_INVOKABLE void launchApplication(const QUrl &url);
    // Asks the Store which applications it may uninstall (one run at a time, again at most once a minute), then removableText.
    Q_INVOKABLE void loadRemovableApplications();
    // Move to Trash on an application: `grassfield-store --page=uninstall:<id>.desktop`. The Store opens its own alert and removes
    // only after Delete there; Files asks nothing and runs nothing else. `id` is an Applications-location id; anything that is not one is refused.
    Q_INVOKABLE void uninstallApplication(const QString &id);
    QString removableText() const { return m_removableText; }
    // Glance at a selection (`list`: FolderModel::glanceList) for `owner`, a tab: starts `grassfield-preview --glance --follow`, or shows
    // it in the Glance that is open; what is not on this computer is copied for it (GlanceCopies). One Glance for all of Files' windows;
    // it closes with its tab (ADR-0084).
    Q_INVOKABLE void glance(const QVariantMap &list, QObject *owner);
    // The selection of the owner's window moved.
    Q_INVOKABLE void followGlance(const QVariantMap &list);
    Q_INVOKABLE void closeGlance();
    // The tab whose selection the open Glance shows; null: none is open.
    QObject *glanceOwner() const { return m_glance.open() ? m_glanceOwner.data() : nullptr; }

    // Operations. `folder` (a FolderModel, may be null) selects the created items when they appear.
    // Copy, or Cut (decision F-18, owner request 2026-11-07): the items fade in every listing until Paste moves them; the
    // clipboard says "cut" the KDE way (application/x-kde-cutselection) and the GNOME way (x-special/gnome-copied-files).
    Q_INVOKABLE void copyToClipboard(const QList<QUrl> &urls, bool cut);
    // Esc after Cut: the clipboard is emptied when it still holds the items Files cut (cutPending; nothing moves, they no
    // longer fade). Another application's cut, or anything copied since, is left alone.
    Q_INVOKABLE void cancelCut();
    Q_INVOKABLE void paste(const QUrl &destination, QObject *folder);
    // Move Item Here (⌥⌘V, decision F-6): the copied items moved into `destination` (undoable); Files has no Cut.
    Q_INVOKABLE void moveHere(const QUrl &destination, QObject *folder);
    // Copy or Move to the Other Folder (docs/specs/files.md, "Two folders"): `urls` into `destination`, the clipboard left alone.
    Q_INVOKABLE void transfer(const QList<QUrl> &urls, const QUrl &destination, QObject *folder, bool move);
    Q_INVOKABLE void trash(const QList<QUrl> &urls);
    // A sheet with what the system said of a failure (the banner's Show Details).
    Q_INVOKABLE void tellDetails(const QString &message, const QString &details);
    // Whether Move to Trash can take `urls`: a server and a phone have no Trash, only Delete.
    Q_INVOKABLE bool hasTrash(const QList<QUrl> &urls) const;
    Q_INVOKABLE void restore(const QList<QUrl> &urls);
    // Delete Immediately: any item (the UI confirms first).
    Q_INVOKABLE void deletePermanently(const QList<QUrl> &urls);
    // The UI confirms first. Never called by automated tests.
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE void newFolder(const QUrl &directory, QObject *folder);
    // New File (docs/specs/files.md, "New files"): an empty text file, or a copy of the template named `file`, in `directory`,
    // under a free name; renamed in place once listed.
    Q_INVOKABLE void newFile(const QUrl &directory, const QString &file, QObject *folder);
    // The Templates folder, made when it is missing; an empty address when the session has none.
    Q_INVOKABLE QUrl openTemplatesFolder();
    // New Folder of the Save panel (grassfield-portal): a folder named `name` in `directory`, then callback(url, error): the
    // new folder's URL, or "" and why it was not made (an invalid name at once; a taken name or KIO's error when KIO answers,
    // never from a look at the disk on the GUI thread).
    Q_INVOKABLE void makeFolder(const QUrl &directory, const QString &name, const QJSValue &callback);
    // `done`, when there is one, is told "" once the item has its name, or the sentence that says why it keeps the old one;
    // without it a refusal goes to operationFailed.
    Q_INVOKABLE void rename(const QUrl &url, const QString &newName, QObject *folder, const QJSValue &done = QJSValue());
    // Why the item's name can't be changed, "" when it can. A server says it only when it is asked.
    Q_INVOKABLE QString renameUnavailable(const QUrl &url) const;
    // What a card shows (FolderModel::info) once `from` has become `to`: the item's new name and place, also when a folder above
    // it moved. Empty when the item is not concerned.
    Q_INVOKABLE QVariantMap infoAfterMove(const QVariantMap &info, const QList<QUrl> &from, const QList<QUrl> &to) const;
    // What `newName` does to the known extension of the file `url`: {from, to, kept: `newName` with the extension it had}, `to` empty when
    // none is left; an empty map when the extension stays (FileLogic::extensionChange) or when no file can have that name.
    Q_INVOKABLE QVariantMap extensionChange(const QUrl &url, const QString &newName) const;

    // File commands (docs/specs/files.md FP-54..FP-59, FP-64, FP-79). Make Alias: a symbolic link "<name> alias" next to
    // each local item, to its absolute path (a link does not survive a move of its target: a known limit). Show Original: the
    // item a local link points to (invalid when it is no link or its target is gone).
    Q_INVOKABLE void makeAlias(const QList<QUrl> &urls, QObject *folder);
    Q_INVOKABLE QUrl linkTarget(const QUrl &url) const;
    // New Folder with Selection: "New Folder With Items" in `directory` (every item must be in it), the items moved into
    // it (local folder: all or nothing, ONE undo step; a server's folder: KIO jobs, two steps), then the new folder
    // renamed in place.
    Q_INVOKABLE void newFolderWithItems(const QList<QUrl> &urls, const QUrl &directory, QObject *folder);
    // Copy as Pathname: the local paths, one per line, as text.
    Q_INVOKABLE void copyPaths(const QList<QUrl> &urls);
    // New Terminal at Folder (decision F-7): the session's terminal (xdg-terminal-exec) opened in a local folder. Nothing
    // of the folder is run: the terminal is an application the user chose.
    Q_INVOKABLE void openTerminal(const QUrl &folder);
    // Share > Send with LocalSend… (ADR-0045 OC-13): whether LocalSend (and systemd-run, which starts it) is on PATH now, and
    // the send. `argv` is ShareLogic.js's vector, Omarchy's own invocation followed by the items; anything else is refused.
    Q_INVOKABLE bool localSendAvailable() const;
    Q_INVOKABLE void sendWithLocalSend(const QStringList &argv);
    // Share > Send to a device paired with this computer (Grassfield Connect, connectdevices.h): [{id, name}] of those that take
    // files now, and the send of local paths (ShareLogic.localPaths).
    QVariantList connectDevices();
    void followConnect();
    // The phone whose files to open once Connect says that they can be ("" for none).
    void setWantedPhone(const QString &id) { m_wantedPhone = id; }
    Q_INVOKABLE void sendToDevice(const QString &id, const QStringList &paths);
    // Used By… (R-6.14.6; UsedBy): the person's own processes that hold the item open, read on a worker thread; usedByRead gives
    // them, [{pid, name}] by name. Files stops none: openStopAnApp opens the shell's Stop an App and returns why it can't ("").
    Q_INVOKABLE void readUsedBy(const QUrl &url);
    Q_INVOKABLE QString openStopAnApp();
    // The name of an item, or of the volume mounted there.
    Q_INVOKABLE QString itemName(const QUrl &url) const;
    // An eject or a removal of `items` failed with `message`: inUse follows when an item is said to be in use (`busy`), or when one
    // of the person's processes holds one.
    void offerUsedBy(const QString &message, const QList<QUrl> &items, bool busy);
    // Compare Folders (docs/specs/files.md, "Comparing two folders"): why these two can't be, "" when they can, and their comparison (a
    // FolderCompare, the caller's).
    Q_INVOKABLE QString compareRefusal(const QUrl &left, const QUrl &right) const;
    Q_INVOKABLE QObject *compareFolders(const QUrl &left, const QUrl &right);
    // Synchronise (docs/specs/files.md, "Synchronising two folders"): what `comparison` has decided is done, as one transfer and one Undo step,
    // then its folders are compared again. There is no Undo when something on a server was replaced or removed.
    Q_INVOKABLE void synchronize(QObject *comparison);
    // Find Duplicates (docs/specs/files.md, "Finding duplicates"): why there is nothing to look for in these folders, "" when there is; what is
    // found (a FolderDuplicates, whose window owns it); and what is marked in it, to the Trash.
    Q_INVOKABLE QString duplicatesRefusal(const QList<QUrl> &folders) const;
    Q_INVOKABLE QObject *findDuplicates(const QList<QUrl> &folders);
    Q_INVOKABLE void trashDuplicates(QObject *duplicates);
    // Rename N Items (docs/specs/files.md, "Renaming several items"): the names the sheet shows (a RenameBatch, the caller's), and the renames to
    // `names`, one for each of `urls`: "", or why nothing was renamed. Local items: all renamed or none (a failure part-way puts back what was
    // done), ONE undo step, in an order that lets one take the name another one leaves; items on a server are renamed one by one through KIO.
    Q_INVOKABLE QObject *renameBatch(const QList<QUrl> &urls, QObject *folder);
    Q_INVOKABLE QString renameTo(const QList<QUrl> &urls, const QStringList &names, QObject *folder);
    // Both at once, with the options of RenameBatch.
    QString renameItems(const QList<QUrl> &urls, const QVariantMap &options, QObject *folder);
    // Compress and Expand (ADR-0029, ArchiveJob): local items of one folder into a zip there; an archive next to itself.
    Q_INVOKABLE bool isArchive(const QUrl &url) const;
    Q_INVOKABLE bool canExpand(const QUrl &url) const;
    // The first folder of an archive of this computer (ADR-0089); "" for anything else.
    Q_INVOKABLE QUrl archiveFolder(const QUrl &url) const;
    // The item a folder is in the folder above it: itself, or the archive for an archive's first folder.
    Q_INVOKABLE QUrl itemOf(const QUrl &folder) const;
    Q_INVOKABLE void compress(const QList<QUrl> &urls, QObject *folder);
    // "Use as Wallpaper": for one picture on this computer.
    Q_INVOKABLE bool isPicture(const QUrl &url) const;
    Q_INVOKABLE void useAsWallpaper(const QUrl &url) const;
    // Ask José… (apps/shellcall.h): whether she can read this file, and her panel over it.
    Q_INVOKABLE bool joseReads(const QUrl &url) const;
    Q_INVOKABLE void askJose(const QUrl &url) const;
    // Compress As…: `making` is {name, format, password} (ArchiveLogic::formatOf; the name without its extension). "" once it has started, else why
    // it can't. compressName: a free name for it, without the extension.
    Q_INVOKABLE QString compressAs(const QList<QUrl> &urls, const QVariantMap &making, QObject *folder);
    Q_INVOKABLE QString compressName(const QList<QUrl> &urls, const QString &format) const;
    Q_INVOKABLE void expand(const QUrl &archive, QObject *folder);
    // Get Info's Sharing & Permissions (ADR-0028 option 1: the user's own items, no privilege). permissionsOf gives
    // {valid, mode, modeText, owner, group, readable, writable, isDir, editable, reason, groups (the user's groups), access: [owner, group,
    // others] (PermissionLogic::Access)}. A symbolic link, an item off the local disks or under /proc, /sys or /dev, and an
    // item someone else owns are shown and not editable, `reason` says why; `takeable`: the card offers Take Ownership….
    // Changes go through the item pinned by an O_PATH descriptor (its /proc/self/fd entry), never a path looked up again;
    // permissionsChanged(url) then asks the window to read the item again (what the system reports, not what was asked).
    Q_INVOKABLE QVariantMap permissionsOf(const QUrl &url) const;
    Q_INVOKABLE void setAccess(const QUrl &url, int who, int access);
    Q_INVOKABLE void setGroup(const QUrl &url, const QString &group);
    // Apply to enclosed items (confirmed by the window): the folder's privileges to everything in it, with chmod's + and -
    // operators (ADR-0028 probe 12: special bits kept); items of other users are left as they are and counted.
    Q_INVOKABLE void applyToEnclosed(const QUrl &url);
    // Take Ownership… (ADR-0092): the item looked at for the card's sheet, an OwnershipChange; null for what is no item of a disk.
    // It is the sheet's to begin() or close(). What goes wrong is said by operationFailed when no card hears it.
    Q_INVOKABLE QObject *takeOwnership(const QUrl &url);
    // Whether a folder of the person's has something of someone else's among its first items; othersFound(url, found) answers.
    Q_INVOKABLE void lookForOthers(const QUrl &url);
    Q_INVOKABLE void duplicate(const QList<QUrl> &urls, QObject *folder);
    // Drag and drop: move on the same filesystem, copy across filesystems or with Ctrl/Alt held.
    Q_INVOKABLE void drop(const QList<QUrl> &urls, const QUrl &destination, QObject *folder);
    // The other places a drop lands on (stability audit ST-F12): a gap of the sidebar (addToSidebar), a tag of the sidebar
    // (addTag), an Open or Save panel (its reveal(urls): nothing is moved or copied there). As drop(), each goes on with the
    // items the documents portal names for a drag from another app, now or when it has answered, and none waits for it.
    Q_INVOKABLE void dropInSidebar(const QList<QUrl> &urls, int position, const QUrl &fallback, const QString &token);
    Q_INVOKABLE void dropOnTag(const QList<QUrl> &urls, const QString &tag);
    Q_INVOKABLE void dropInPanel(const QList<QUrl> &urls, QObject *panel);
    Q_INVOKABLE void undo();
    Q_INVOKABLE void redo();
    // Recursive size through KIO::directorySize; callback(bytes, files, folders), bytes -1 on error. Answers the number that
    // stopMeasuring() takes: a card that closes or turns to another item leaves no walk through a large folder behind.
    Q_INVOKABLE int directorySize(const QUrl &url, const QJSValue &callback);
    Q_INVOKABLE void stopMeasuring(int request);
    // The same for several folders together.
    Q_INVOKABLE int directorySizes(const QList<QUrl> &folders, const QJSValue &callback);

    // The card of several items (E1.6): what they have in common on the disk (permissions, tags), read on a worker, since a
    // selection has no bound. Returns a request number; sharedRead(request, result) then gives {local, owner, ownedByMe, group,
    // access: [owner, group, others], editable, reason, groups, tagStates, tagsReason, tags, someTags}; a value the items do
    // not share is "" or -1. `local` false: nothing is known of a remote item.
    Q_INVOKABLE int readShared(const QList<QUrl> &urls);
    // setAccess and setGroup for every item, on a worker; what could not be changed is counted in one message, and
    // permissionsChanged follows for each item.
    Q_INVOKABLE void setSharedAccess(const QList<QUrl> &urls, int who, int access);
    Q_INVOKABLE void setSharedGroup(const QList<QUrl> &urls, const QString &group);

    // Tags (user.xdg.tags, TagLogic/TagStore). Only local files and folders on filesystems with user extended
    // attributes carry tags; tagsUnavailable() is "" when every item of `urls` can be tagged, else the reason shown in
    // place of the tag controls.
    Q_INVOKABLE QString tagsUnavailable(const QList<QUrl> &urls) const;
    // Per colour (palette order): 0 no item has it, 1 some do, 2 all do.
    Q_INVOKABLE QVariantList colorTagStates(const QList<QUrl> &urls) const;
    // The tags of one local item by their shown names, in display order (colour tags first); empty for anything else.
    // Read now: callers depend on tagRevision to read again after Files' own writes.
    Q_INVOKABLE QStringList tagNamesOf(const QUrl &url) const;
    // Removes colour `index` from every item when all have it, else adds it to those without.
    Q_INVOKABLE void toggleColorTag(const QList<QUrl> &urls, int index);
    // Adds `tag` (a stored tag name) to the local items among `urls` (a drop on a sidebar tag).
    Q_INVOKABLE void addTag(const QList<QUrl> &urls, const QString &tag);
    // Adds a tag the user typed (TagLogic::typedTag: a colour's shown name is that colour tag).
    Q_INVOKABLE void addTypedTag(const QList<QUrl> &urls, const QString &typed);
    // Removes `tag` (a stored tag name) from the local items among `urls`.
    Q_INVOKABLE void removeTag(const QList<QUrl> &urls, const QString &tag);
    // The comment of one item (user.xdg.comment), read now like tagNamesOf; why it can't be changed, "" when it can; and a
    // new one, undoable, "" for none: false when it could not be written (operationFailed says why).
    Q_INVOKABLE QString commentOf(const QUrl &url) const;
    Q_INVOKABLE QString commentUnavailable(const QUrl &url) const;
    Q_INVOKABLE bool setComment(const QUrl &url, const QString &text);
    // What a file of this computer says of itself (ADR-0087): [{key, label, value, more}], the camera of a photo, the length of a film
    // or a song, the pages of a PDF. Empty until it is read, away from the interface: callers depend on factsRevision. `stamp`: the one
    // of FolderModel::info.
    Q_INVOKABLE QVariantList factsOf(const QUrl &url, const QString &stamp);
    // A tag's shown name (colour tags translated).
    Q_INVOKABLE QString tagName(const QString &tag) const;
    // Palette index of a colour tag, -1 for other tags.
    Q_INVOKABLE int tagColor(const QString &tag) const;
    // The location listing the items tagged `tag` in the folder shown at `from` and below: `from` itself when it is a
    // local folder, the folder of a tag search, else the home folder.
    Q_INVOKABLE QUrl tagSearchUrl(const QString &tag, const QUrl &from) const;
    Q_INVOKABLE bool isTagSearch(const QUrl &url) const;
    // Recents (Go > Recents, the sidebar's first place; docs/specs/files.md "Views and selection").
    Q_INVOKABLE bool isRecents(const QUrl &url) const;
    Q_INVOKABLE QUrl recentsUrl() const;
    // Recents is sorted by when the files were last opened unless chosen otherwise for it (Finder).
    Q_PROPERTY(int recentsSortKey READ recentsSortKey CONSTANT)
    int recentsSortKey() const;
    // A spring-loaded folder replaced the view under a drag that has not moved since: the window gets its last drag
    // move again, so the new view under the pointer becomes the drop target (a drop without moving lands in the opened
    // folder, as in the Finder). Nothing happens when no drag is over `window`.
    Q_INVOKABLE void refreshDrag(QObject *window);
    Q_INVOKABLE QString searchedTag(const QUrl &url) const;

    // Search (ADR-0027, SearchLogic): a query is {valid, text, folder (a local folder URL, empty for this computer),
    // criteria: [{attribute, op, value, unit}]}, a search location its URL.
    Q_INVOKABLE bool isFileSearch(const QUrl &url) const;
    Q_INVOKABLE QVariantMap searchQuery(const QUrl &url) const;
    Q_INVOKABLE QUrl searchUrl(const QVariantMap &query) const;
    // The criteria rows' pop-ups, labels translated: [{key, label}] of the attributes; the operators of an attribute
    // [{key, label, value}] (value: "none" | "text" | "number" | "date" | "kind" | "tag"); the units of an attribute
    // [{key, label}] (days… for dates, KB… for sizes, none otherwise); the kinds [{key, label}] ("any" first).
    Q_INVOKABLE QVariantList searchAttributes() const;
    Q_INVOKABLE QVariantList searchOperators(const QString &attribute) const;
    Q_INVOKABLE QVariantList searchUnits(const QString &attribute) const;
    Q_INVOKABLE QVariantList searchKinds() const;
    // A new row for an attribute: its first operator and a usable value (Kind: any; dates: within the last 7 days).
    Q_INVOKABLE QVariantMap searchCriterion(const QString &attribute) const;
    // A date row's value is an ISO day ("2026-10-31"); the field shows it in the locale's short format and reads it back
    // from that format or ISO ("" when it is no date).
    Q_INVOKABLE QString searchDateText(const QString &iso) const;
    Q_INVOKABLE QString searchDateValue(const QString &text) const;
    Q_INVOKABLE QString searchToday() const;
    // Saved searches (the Finder's smart folders): [{name, url, sidebar, file}] by name.
    Q_PROPERTY(QVariantList savedSearches READ savedSearches NOTIFY savedSearchesChanged)
    QVariantList savedSearches() const;
    // Saves the search location `search` as `name` ("" or why not; a search of that name is replaced).
    Q_INVOKABLE QString saveSearch(const QString &name, const QUrl &search, bool sidebar);
    Q_INVOKABLE bool hasSavedSearch(const QString &name) const;
    Q_INVOKABLE void removeSavedSearch(const QString &file);
    Q_INVOKABLE void setSavedSearchInSidebar(const QString &file, bool on);

    // The Go menu (FP-75..FP-77, NavLogic). The Finder's shortcut of a sidebar place ("" for none).
    Q_INVOKABLE QString placeShortcut(const QString &kind, const QUrl &url) const;
    // The Go menu's standard places: "desktop", "documents", "downloads" (XDG user folders), "computer" (the root folder),
    // "network" (remote:/, invalid without a KIO network worker).
    Q_INVOKABLE QUrl standardFolder(const QString &which) const;
    // Go to Folder: lists the local folders matching `text` (relative text in `base`) off the GUI thread, so a slow mount
    // never freezes the window; folderCompletions(text, matches) answers the latest request only, matches
    // [{name, url, parts}] (parts: the path's folder names), at most kMaxCompletions.
    static constexpr int kMaxCompletions = 50;
    static constexpr int kMaxCompletionScan = 5000;
    Q_INVOKABLE void completeFolder(const QString &text, const QUrl &base);
    // The text once `match` completes it ("~/D" + "Downloads" -> "~/Downloads/").
    Q_INVOKABLE QString completedText(const QString &text, const QUrl &base, const QString &match) const;
    // Go to Folder's destination for the typed text (NavLogic::goToTarget): {folder, select}; a file opens its folder
    // with the file selected; an empty folder when nothing is there.
    Q_INVOKABLE QVariantMap goToTarget(const QString &text, const QUrl &base) const;
    // Go > Recent Folders and Go to Folder's list while its field is empty: the folders shown last, newest first
    // ([{url}], at most kMaxRecentFolders; local folders and servers, never a search, the Trash or Recents).
    static constexpr int kMaxRecentFolders = 10;
    Q_PROPERTY(QVariantList recentFolders READ recentFolders NOTIFY recentFoldersChanged)
    QVariantList recentFolders() const;
    Q_INVOKABLE void noteFolder(const QUrl &url);
    Q_INVOKABLE void clearRecentFolders();
    // Connect to Server (decision F-9): an address's URL (invalid: refused), the servers connected to lately and the
    // favourite servers, kept in QSettings servers/* without any password.
    static constexpr int kMaxServers = 20;
    Q_INVOKABLE QUrl serverUrl(const QString &text) const;
    Q_PROPERTY(QStringList recentServers READ recentServers NOTIFY serversChanged)
    Q_PROPERTY(QStringList favoriteServers READ favoriteServers NOTIFY serversChanged)
    QStringList recentServers() const;
    QStringList favoriteServers() const;
    Q_INVOKABLE void noteServer(const QUrl &url);
    Q_INVOKABLE bool addFavoriteServer(const QString &text);
    Q_INVOKABLE void removeFavoriteServer(int index);
    Q_INVOKABLE void clearRecentServers();
    // Remove from Sidebar: hides the tag from the sidebar's Tags section for good (tags/hidden); files keep it
    // and it stays usable. Setting that tag in Files again lists it again.
    Q_INVOKABLE void forgetTag(const QString &tag);
    // The way back: lists a tag removed from the sidebar again (Tags section's menu).
    Q_INVOKABLE void showTag(const QString &tag);

    // Sidebar Favorites (FP-27; owner report 2026-11-07, "there is no way to pin a folder in the sidebar"). Add to Sidebar
    // (File > Add to Sidebar Ctrl+Super+T, the item menu, a drag between Favorites rows): the folders among `urls` (asked of
    // KIO, never read here; a file is refused with a banner) join the user's own folders at `position` (-1: after them), a
    // standard place the user removed is listed again, one already listed stays where it is. Kept in QSettings
    // sidebar/favorites and sidebar/hidden (Files' and the Open and Save panels' sidebar).
    // `fallback`, `token`: a drop at the edge of a place (Sidebar.qml) whose items hold no folder goes into that place instead:
    // sidebarDropFallback(token, urls, fallback) tells the sidebar that asked (integrator review, L4).
    Q_INVOKABLE void addToSidebar(const QList<QUrl> &urls, int position = -1, const QUrl &fallback = QUrl(), const QString &token = QString());
    // Remove from Sidebar: a folder of the user's leaves the list; a standard place (Home, Applications, a user folder) is
    // hidden until Add to Sidebar lists it again. The folder itself is never touched.
    Q_INVOKABLE void removeFromSidebar(const QUrl &url);
    // A standard place (PlacesModel::standardPlaces) shown in the sidebar or not.
    Q_INVOKABLE void setPlaceShown(const QUrl &url, bool shown);
    // A folder of the user's moved to the gap `position` of their list (0: first).
    Q_INVOKABLE void moveInSidebar(const QUrl &url, int position);
    // Whether `url` is in Favorites now (Add to Sidebar is offered for the others).
    Q_INVOKABLE bool inSidebar(const QUrl &url) const;
    // Whether `url` can be added (a folder location, never a search, tag search, Recents or a Locations place; a removed
    // standard place can): File > Add to Sidebar is dimmed in a search.
    Q_INVOKABLE bool sidebarCandidate(const QUrl &url) const;

    // Customize Folder (FolderStyleLogic, FolderStyleStore): a folder's own colour and symbol. Only local folders
    // carry one. folderStyleUnavailable() is "" when every item of `urls` is such a folder, else the reason shown in
    // place of the controls (the menu item is disabled for it).
    Q_INVOKABLE QString folderStyleUnavailable(const QList<QUrl> &urls) const;
    // {color, glyph} of one folder, read now ("" fields: none). Callers depend on folderStyleRevision.
    Q_INVOKABLE QVariantMap folderStyleOf(const QUrl &url) const;
    // Sets the look of the folders among `urls` to exactly `color` ("theme", "accent", "#rrggbb" or "" = follow the
    // global setting) and `glyph` ("" = none). Returns {ok, fellBack, error}: fellBack when a folder's volume can't
    // hold the attribute and the choice went to the per-user store (documented in docs/specs/files.md).
    Q_INVOKABLE QVariantMap applyFolderStyle(const QList<QUrl> &urls, const QString &color, const QString &glyph);
    // Back to the global colour and no symbol.
    Q_INVOKABLE QVariantMap resetFolderStyle(const QList<QUrl> &urls);
    // The shown folders' own looks follow Files' writes and the per-user store's changes.
    Q_PROPERTY(int folderStyleRevision READ folderStyleRevision NOTIFY folderStyleRevisionChanged)
    int folderStyleRevision() const { return m_folderStyleRevision; }

signals:
    void glanceOwnerChanged();
    // The Glance went to `url`, an item of its owner's window; `several`: one of its selection, which stays.
    void glanceMoved(const QUrl &url, bool several);
    // The Glance's button for `url`, an item of its owner's window that is not on this computer: it opens there as with Return.
    void glanceOpens(const QUrl &url);
    // A drop at the edge of a sidebar place held no folder: the sidebar that sent `token` drops `urls` into `destination`.
    void sidebarDropFallback(const QString &token, const QList<QUrl> &urls, const QUrl &destination);
    // The cut items changed (listings fade them).
    void cutUrlsChanged();
    void removableTextChanged();
    void appearanceChanged();
    void undoChanged();
    void clipboardChanged();
    void prefsChanged();
    // A folder's own settings changed here (setFolderView, forgetFolderView).
    void folderViewChanged();
    void templatesChanged();
    void userActionsChanged();
    void windowSizeChanged();
    void focusWindowChanged();
    void activityChanged();
    // An item has another name or another place, through Files or another application of KIO's (the cards follow it).
    // All those of one command at once: in "1 becomes 2, 2 becomes 3", a card on the first must not be taken along by the second.
    void itemsMoved(const QList<QUrl> &from, const QList<QUrl> &to);
    // `detail`: what the tool or the system said, for Show Details (OperationError; never the message itself).
    void operationFailed(const QString &message, const QString &detail = QString());
    void connectDevicesChanged();
    // Something done that nobody asked for this minute: a word in the status bar.
    void noticed(const QString &message);
    void oldTrashCounted(int count);
    // An undo has ended: what it took back, in words, and the folders it changed (a window that shows none of them says it).
    void undone(const QString &what, const QList<QUrl> &folders);
    // The person pressed Files' notification: the window that has something to say comes back.
    void showRequested();
    // rename() did not take `name` (not allowed, already taken, the job failed): `folder`'s tab opens the field again on it.
    void renameRefused(const QUrl &url, const QString &name, QObject *folder);
    // The failure operationFailed just told is about `item`, which is in use: the window offers Used By….
    void inUse(const QString &message, const QUrl &item);
    void usedByRead(const QUrl &url, const QVariantList &holders);
    // Files wrote the tags or the comment of `urls` (every listing reads them again).
    void tagsChanged(const QList<QUrl> &urls);
    void tagRevisionChanged();
    void factsRevisionChanged();
    void hiddenTagsChanged();
    // Files wrote the folder looks of `urls`; allFolderStylesChanged: the per-user store changed under us.
    void folderStylesChanged(const QList<QUrl> &urls);
    void allFolderStylesChanged();
    void folderStyleRevisionChanged();
    // A drag from another application ended over `window`: it left or was canceled (`dropped` false: what it
    // spring-loaded goes back) or was dropped there (it stays, whichever view took the drop).
    void outsideDragEnded(QObject *window, bool dropped);
    // A drag of files is over `window` at (x, y); it left it or was dropped there (DragScroll.qml).
    void dragMoved(QObject *window, qreal x, qreal y);
    void dragGone(QObject *window);
    void savedSearchesChanged();
    void folderCompletions(const QString &text, const QVariantList &matches);
    void recentFoldersChanged();
    void serversChanged();
    void permissionsChanged(const QUrl &url);
    void sharedRead(int request, const QVariantMap &result);
    void othersFound(const QUrl &url, bool found);
    void jobsChanged();
    void reportsChanged();

protected:
    // Remembers the last drag move over each window (refreshDrag).
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void changeOwned(const QList<QUrl> &urls, std::function<bool(int fd, const struct stat &st)> change);
    int m_sharedRequest = 0;
    // Opening the Gatekeeper way (open(), openWith() with the Terminal entry).
    // A RunProgram item: the sheet when LaunchGuard::plan asks, then the execute bit, the approval and the start.
    void requestRun(const QUrl &url, const LaunchGuard::Facts &facts);
    // A program that can't run where it is: copied to ~/Applications (KIO), allowed and approved there, then started.
    void copyToApplicationsAndRun(const LaunchGuard::Facts &facts);
    // Starts `program` (default: `path`) with `args`, in `path`'s folder, watched for its first second (ProgramLaunch::Run);
    // a start that fails gets a plain alert named after `name`.
    void startProgram(const QString &path, const QString &name, bool appImage, const QString &interpreter, const QString &program = QString(),
                      const QStringList &args = {});
    // The sheet of a Windows or Java program, or of another system's app, and what its button does.
    void explainForeign(const QUrl &url, const LaunchGuard::Facts &facts, LaunchGuard::Verdict verdict);
    // An executable script opens in the default text editor (the Choose Application panel when none is set).
    void openInTextEditor(const QUrl &url);
    // Open With > Terminal: an executable script runs in the session's terminal, after the downloaded-file sheet.
    void runInTerminal(const QUrl &url);
    void startScriptInTerminal(const QString &path);
    // Open With after the open rule: a downloaded Windows or Java program asks first (`consented`: the items already agreed to).
    void openWithChecked(const QString &storageId, const QList<QUrl> &urls, const QList<QUrl> &consented);
    // True (with a banner) when Files runs as root: no run path starts anything then.
    bool refuseAsRoot(const QString &name);
    // What the sheet says when an approval could not be written (never the system's error text).
    QString approvalProblem(ProgramLaunch::Approval approval) const;
    // Changes the plan of the next program runs; set only by tst_fileslaunch.cpp through its FilesAppTestAccess (the copy to
    // ~/Applications needs a noexec or read-only disk otherwise). Never set in the app.
    std::function<void(LaunchGuard::RunPlan &)> m_runPlanAdjuster;
    friend class FilesAppTestAccess;
    // Remote copies (sftp, smb, a phone…) into this computer get the download mark of their source (LaunchGuard::remoteOrigin).
    void markRemoteCopies(KJob *job);

    // `verb` ("Copying"), `sources` and `destination` (the folder they go to) name the job in the Copy window: "Copying 12
    // items to “Docs”". A job tracked without them is named by KIO's own descriptions.
    void track(KJob *job, const QString &activity, const QString &verb = QString(), const QList<QUrl> &sources = {}, const QUrl &destination = QUrl());
    // Why `job` failed, in the words of OperationError; KIO's go to the journal.
    QString failureSentence(KJob *job, const OperationError::Place &to = {}, const OperationError::Place &from = {}, bool moving = false, const OperationError::Amounts &amounts = {}) const;
    // Says it, with KIO's words behind the banner's Show Details.
    void reportFailure(KJob *job, const OperationError::Place &to = {}, const OperationError::Place &from = {}, bool moving = false, const OperationError::Amounts &amounts = {});
    // Opens documents of a server through working copies (serverdocuments.h); `storageId`: the application, "" for the default one.
    void openFromServer(const QUrl &url, const QString &storageId);
    void openCopy(const QString &path, const QUrl &url, const QString &storageId);
    void openFromTrash(const QList<QUrl> &urls);
    void keepServerDocuments();
    // The sleep lock, held while an operation runs that waits for nobody (S2-23).
    void holdSleep();
    SleepBlock m_sleep;
    // What holds the end of the session while an operation is listed (ST-F01): logind's delay, and the word to grassfield-session-end.
    SleepBlock m_powerOff{SleepBlock::What::Shutdown};
    WorkMarker m_work;
    DesktopNotice *const m_notice = new DesktopNotice(this);
    // A question or a failure while no window of Files has the keyboard: a notification that brings the window back.
    void noticeElsewhere(const QString &key, const QString &title, const QString &text);
    // Where the items of the Trash came from (trash:/ address of a top-level item → original path).
    void originalsOf(const QList<QUrl> &trashed, const std::function<void(const QHash<QUrl, QString> &)> &then);
    // Put Back, each item to its place: a folder that is gone is made again once the person agrees, a taken name brings the usual
    // question. `then` gets the places of the items that are back.
    void restoreItems(const QList<QUrl> &trashed, const std::function<void(const QList<QUrl> &)> &then);
    void restoreTo(const QList<QPair<QUrl, QString>> &items, const std::function<void(const QList<QUrl> &)> &then);
    // restoreTo once the disk has said which places are taken (`there`, one for each item).
    void restoreWhere(const QList<QPair<QUrl, QString>> &items, const QList<bool> &there, const std::function<void(const QList<QUrl> &)> &then);
    // The progress window's rows (FP-68): what each tracked job did so far.
    struct JobProgress {
        quint64 id = 0;
        QString activity;
        // KIO's own words for what it does now ("Copying", "Moving", "Deleting": its translation) and on what.
        QString verb;
        QString item;
        QString destination;
        // What the user asked for (set by track() when known): the title then names these, not the file KIO copies now.
        int count = 0;
        qulonglong processed = 0;
        qulonglong total = 0;
        qulonglong speed = 0;
        int percent = -1;
        // For a job that says no amounts (an action of the person): what there is to say of it.
        QString detail;
        // For the report at the end: the items left where they were (the first kReportItems of them) and how many.
        bool move = false;
        int left = 0;
        QVariantList leftItems;
        // A Compress or an Expand (ArchiveJob): bsdtar tells no amounts, so its row has a title and a sweeping bar.
        bool archive = false;
        // How many files it goes through, and is through with; how long it has run, without the time it stood still.
        int files = 0;
        int filesDone = 0;
        int written = 0; // files the copy has said are there (KIO tells filesDone a moment late)
        QElapsedTimer clock;
        qint64 waited = 0;
        qint64 stillSince = -1;
        bool asks = false; // for an answer (KioPrompts)
    };
    static QString titleOf(const JobProgress &progress);
    // By job: KIO's (KJob) and the archives' (ArchiveJob).
    QHash<QObject *, JobProgress> m_progress;
    static constexpr int kReportItems = 1000;
    QVariantList m_reports;
    // The tracked job `job` works for: itself, or the paste it is the copy of. nullptr when it is none's.
    KJob *trackedJob(KJob *job) const;
    void leftBehind(KJob *job, const QUrl &source, const QString &name, const QString &reason);
    quint64 m_nextJobId = 1;
    // The copies and moves among them, and their order.
    TransferQueue m_transfers;
    // `job`, just tracked, is a copy or a move the person can pause and order.
    void enqueueTransfer(KJob *job);
    // Each one runs or stops as the queue says.
    void applyTransfers();
    QTimer m_progressTimer;
    // Each job of the Copy window is also an ongoing activity in the menu bar, with Stop (ADR-0052).
    grassfield::apps::OngoingPublisher *m_ongoing = nullptr;
    ConnectDevices *m_connect = nullptr; // made when a browser window first asks
    QString m_wantedPhone;
    void publishJobs();
    // `source`'s amounts, speed and percent are `tracked`'s (the same job, or the copy a paste runs inside).
    void followAmounts(KJob *tracked, KJob *source);
    // The files `copy` has written, for `tracked`.
    void countWritten(KJob *tracked, KIO::CopyJob *copy);
    void forwardSubjobAmounts(const QPointer<KJob> &job, int tries);
    void readAppearance();
    QString configFile() const;
    // Adds `tag` to, or removes it from, each item (TagLogic::applyTag keeps every other entry as stored), as one undo
    // step; reports failures; announces the changed items.
    void rewriteTags(const QList<QUrl> &urls, const QString &tag, bool on);
    void unhideTag(const QString &tag);
    // Why `url` can't be tagged, "" when it can (`support`: what TagStore found).
    QString tagsReason(const QUrl &url, TagStore::Support support) const;
    // What the disk says of each local item of `urls`, in their order (a place for the others too); nothing when their folder does not
    // answer (stability audit ST-F02).
    std::optional<QList<TagStore::Info>> tagInfos(const QList<QUrl> &urls) const;
    QString schemeReason(const QUrl &url) const;
    void styleMoved(const QUrl &from, const QUrl &to);
    // Every folder pair a job moved, in one call (each pair protected before any is handled); and the registration of the
    // sources while the job runs, so a prune that looks at the disk after the rename cannot drop their entries.
    void styleMovedAll(const QList<QPair<QUrl, QUrl>> &pairs);
    // What an undo or a redo of Files' own commands renamed: their looks and their cards follow, as when the command was given.
    void stepsDone(const BatchOps::Steps &steps);
    // The jobs of paste(), moveHere() and drop() once their destination was looked at (at once, or on a worker for a big
    // batch: audit F5).
    // What the Open With menu read of an item (applicationsFor), kept kMenuFactsMs.
    struct MenuFacts {
        QString mimeType;
        bool openScript = false;
        QDeadlineTimer fresh;
        QByteArray signature;
    };
    mutable QHash<QUrl, MenuFacts> m_menuFacts;
    const MenuFacts &menuFacts(const QUrl &url) const;
    void startPaste(const QList<QUrl> &urls, bool cut, const QUrl &destination, const QPointer<QObject> &target);
    // The items of `urls` to put in `dest`: those already there stay. None when one would go into itself, which is said.
    QList<QUrl> goingInto(const QUrl &dest, const QList<QUrl> &urls);
    void startMoveHere(const QList<QUrl> &sources, const QUrl &dest, const QPointer<QObject> &target);
    // drop(), with the keys that were held when the person let go.
    void dropWith(const QList<QUrl> &given, const QUrl &destination, QObject *folder, Qt::KeyboardModifiers mods);
    void startDrop(const QList<QUrl> &sources, const QUrl &dest, Qt::KeyboardModifiers mods, bool sameVolume, const QPointer<QObject> &target);
    QStringList beginStyleMoves(const QList<QUrl> &sources);
    void endStyleMoves(const QStringList &paths);
    QVariantMap changeFolderStyles(const QList<QUrl> &urls, const FolderStyleLogic::Style &style);
    // Tags in use, for the sidebar (kept across sessions, at most kMaxKnownTags).
    void noteTags(const QStringList &tags);
    void publishKnownTags();
    // After a FolderViews write: Busy schedules another try (growing pause), Refused is logged.
    void folderViewsWritten(FolderViews::WriteResult result, const QString &error);
    void writeFolderViewsSoon();
    int keptWidth(const QString &key) const;
    void keepWidth(const QString &key, int width);

    QVariantList windowsList(const QList<QUrl> &urls, bool select, bool open, bool expand) const;
    QList<QUrl> m_initialUrls;
    bool m_selectInitial = false;
    bool m_openInitial = false;
    bool m_showOnly = false;
    bool m_openWithOneClick = false;
    // Before m_places: Grassfield's KIO delegate is in place before the first job (the Trash listing) starts.
    void keepWindowSize(int width, int height);
    void readDrop(const QMimeData *data);
    // The items of the drop being delivered (readDrop), empty when Qt's own reading is to be trusted.
    QList<QUrl> m_dropped;
    // The documents portal's answer for the drop being delivered, while it is awaited (ST-F12), and the drops that go on with it.
    QPointer<QDBusPendingCallWatcher> m_dropAnswer;
    QList<std::function<void()>> m_dropsWaiting;
    // Runs `go` with the items of the drop being delivered (droppedUrls): now, or once the portal has named them. Never waits.
    void withDropped(const QList<QUrl> &given, std::function<void(const QList<QUrl> &)> go);
    static QList<QUrl> portalItems(const QDBusPendingCall &call);
    // The clipboard's picture or text as a new file of `destination`, its name ready to be typed over.
    void pasteContent(const QUrl &destination, QObject *folder);
    KioPrompts *m_prompts = nullptr;
    DocumentIndex *m_documentIndex = nullptr;
    PlacesModel *m_places = nullptr;
    bool m_readsGit = false;
    ItemVersions *m_versions = nullptr;
    SavedSearches *m_savedSearches = nullptr;
    quint64 m_completionGeneration = 0;
    // Stored lists read back: valid URLs only, bounded.
    QStringList storedUrls(const QString &key, int max) const;
    void publishSavedSearches();
    QSettings m_settings;
    QFileSystemWatcher m_watcher;
    bool m_dark = true;
    bool m_autoAppearance = false;
    QTimer m_autoTimer;
    bool m_reduceMotion = false;
    bool m_increaseContrast = false;
    qreal m_textScale = 1;
    QString m_density = QStringLiteral("comfort");
    QString m_controlsSide = QStringLiteral("left");
    qreal m_mistTransparency = -1;
    QString m_mistLevel = QStringLiteral("mist");
    QString m_titlebarDoubleClick = QStringLiteral("zoom");
    bool m_canMinimize = true;
    QString m_accentColor = QStringLiteral("multicolor");
    QString m_accentHighlight = QStringLiteral("automatic");
    const bool m_macDevice = grassfield::apps::macDeviceHere();
    QString m_shortcutStyle = QStringLiteral("pc");
    QString m_iconMode = QStringLiteral("default");
    QString m_iconTint = QStringLiteral("accent");
    QString m_folderColor = QStringLiteral("theme");
    QString m_activity;
    int m_activityPercent = -1;
    // Commands made of several local operations (BatchOps) that are one undo step, kept by Files and ordered against KIO's
    // own commands by serial number (KIO::FileUndoManager::newCommandSerialNumber); m_redoKinds is which of the two the
    // newest undone command belongs to (true: ours), so redo goes back in the order undo went.
    struct CustomCommand {
        quint64 serial = 0;
        QString text;
        BatchOps::Steps steps;
        // Items a command made that nothing but it made (duplicates, an archive, an expanded folder): the way back is the Trash, the way
        // forward brings them out of it. `inTrash` holds their addresses there once undone.
        QList<QUrl> products = {};
        QList<QUrl> inTrash = {};
        // Pictures turned a quarter: the way back is the other quarter.
        QList<QUrl> turned = {};
        bool clockwise = false;
        // Two folders brought together: what was put in them goes to the Trash, then what was moved there comes back. There is no way forward: the
        // folders are compared again.
        QList<QUrl> copied = {};
        QList<std::pair<QUrl, QUrl>> trashed = {};
        QPointer<QObject> comparison = {};
    };
    void unsynchronize(const CustomCommand &command);
    KJob *startTrash(const QList<QUrl> &urls);
    void runSync(FolderSync *job, const QString &activity);
    void recordCustom(const QString &text, const BatchOps::Steps &steps);
    // Makes them and records them; `then`: what follows, with the files made.
    void recordPictures(const QList<QUrl> &urls, const PictureCopy::Order &order, QObject *folder, const std::function<void(const QList<QUrl> &)> &then = {});
    // Pictures are being written: Undo and Redo wait, as what they would take next is not known yet.
    int m_turning = 0;
    // The tags and comments `steps` wrote are read again everywhere.
    void attributesWritten(const BatchOps::Steps &steps);
    void recordCustom(CustomCommand command);
    // The way back (`back`) or forward of a command that is not made of steps; it is moved from one history to the other when done.
    void redoOther(const CustomCommand &command, bool back);
    void turnPictures(const QList<QUrl> &urls, bool clockwise, const std::function<void(const QList<QUrl> &)> &done);
    void undoOfKio(quint64 serial);
    void offerUsedByAfter(KJob *removal, const QList<QUrl> &items);
    bool customUndoIsNext() const;
    QList<CustomCommand> m_undoCustom;
    QList<CustomCommand> m_redoCustom;
    QList<bool> m_redoKinds;
    UndoBook *const m_book = new UndoBook(this);
    QList<quint64> m_undone; // KIO's undone commands, by number, the newest last
    quint64 m_undoing = 0; // the command KIO is taking back
    bool m_undoFailed = false;
    bool m_busyOther = false; // redoOther runs
    QHash<QString, QPair<QDateTime, QDateTime>> m_halves; // unfinished copies on volumes that were pulled out
    // The names given to copies (Duplicate) and new files whose jobs have not ended yet: taken for the next one.
    QSet<QUrl> m_namesOnTheirWay;
    QList<QPointer<KJob>> m_jobs;
    QList<QPointer<ArchiveJob>> m_archiveJobs;
    QVariantList m_jobList;
    // The local items of one folder that Compress takes: their folder and names, or why not.
    static QString compressible(const QList<QUrl> &urls, QString *dir, QStringList *names);
    void startArchiveJob(ArchiveJob *job, const QString &activity, QObject *folder);
    void archiveActivityEnded();
    QStringList m_knownTags;
    // Tags removed from the sidebar (not listed again when seen), persisted as tags/hidden.
    QStringList m_hiddenTags;
    // Defaults chosen in this process (type -> desktop id), answered until KService's cache has read them (a few seconds).
    QHash<QString, QPair<QString, QDeadlineTimer>> m_chosenDefaults;
    // The items the clipboard holds cut (read on each clipboard change), told to every listing.
    QSet<QUrl> m_cutUrls;
    void readClipboardCut();
    // Files' own last cut: its items and the token marking its clipboard data.
    QSet<QUrl> m_ownCutUrls;
    QByteArray m_ownCutToken;
    // The clipboard says these very items were cut (any file manager's mark).
    bool clipboardHoldsCut(const QSet<QUrl> &urls) const;
    // Favorites as the user edited them: their own folders (sidebar/favorites) and the standard places removed
    // (sidebar/hidden).
    QList<QUrl> m_sidebarFolders;
    QList<QUrl> m_sidebarHidden;
    void publishSidebar();
    // The lists Files keeps in QSettings and shares with its other processes and the portal's panels (sidebar favourites and
    // hidden places, known and hidden tags; audit F9): read again from the file before each change (an edit of another
    // process is never written over), and whenever the file changes (m_settingsWatcher). True when a list changed.
    bool rereadShared();
    QFileSystemWatcher m_settingsWatcher;
    QTimer m_settingsTimer;
    void watchSettings();
    // Tag state of the items asked about by the menus (selection), probed once per few seconds.
    mutable TagStore::Cache m_tagCache;
    int m_tagRevision = 0;
    // The folder sizes being measured, by the number directorySize() answered.
    int reportSize(KIO::DirectorySizeJob *job, const QJSValue &callback);
    QHash<int, QPointer<KJob>> m_measures;
    int m_lastMeasure = 0;
    FactsReader m_facts;
    int m_factsRevision = 0;

    // id -> .desktop path of the rows the Applications location listed last (built by a FolderModel on its thread).
    QVariantMap m_applicationPaths;
    QVariantMap m_applicationNames; // id -> the name the Applications location shows (the disambiguated one)
    QString m_removableText;
    QPointer<QProcess> m_removableProcess;
    QDateTime m_removableAt;
    FolderStyleStore m_folderStyles;
    int m_folderStyleRevision = 0;
    // Read on first use and again when it changes (the state directory may not exist before a view is chosen).
    mutable FolderViews m_folderViews;
    WindowsStore m_windowsStore;
    Templates m_templates;
    // Items in an archive, or elsewhere than on this computer, as copies one can open (LocalCopy), one after the other; `then` gets them all, or is
    // not called: what can't be copied, or opened from there, is said.
    void withLocalCopies(const QList<QUrl> &urls, std::function<void(const QList<QUrl> &)> then, const QList<QUrl> &done = {});
    void startUserAction(const QString &name, const QString &program, const QStringList &items, const QUrl &shown);
    UserActions m_userActions;
    bool m_remembersWindows = false;
    TrashAge m_trashAge;
    bool m_keepsTrashAge = false;
    GlanceLink m_glance;
    GlanceCopies m_glanceCopies;
    QPointer<QObject> m_glanceOwner;
    void setGlanceOwner(QObject *owner);
    // The last drag move over each window (refreshDrag); dropped when the drag leaves or drops.
    struct DragState {
        QPointF position;
        Qt::DropActions actions;
        QPointer<const QMimeData> mime;
        Qt::MouseButtons buttons;
        Qt::KeyboardModifiers modifiers;
        // The drag started in Files (its end reaches the views by Drag.onDragFinished).
        bool local = false;
    };
    QHash<QObject *, DragState> m_drags;
    // Pictures are turned here, one batch at a time and in order (two turns of one picture never overlap).
    QThreadPool m_rotations;
    // A view setting that found the lock taken by another Files process is written again by this timer, never waited for
    // on the UI thread; the pause doubles from kFolderViewsRetryFirstMs up to kFolderViewsRetryMaxMs.
    QTimer m_folderViewsRetry;
    int m_folderViewsRetryMs = 0;
    // The last refusal logged: the same reason is logged once until a write succeeds (every view choice tries again).
    QString m_folderViewsRefusal;
};
