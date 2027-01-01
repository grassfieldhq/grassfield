#pragma once

#include <QFileSystemWatcher>
#include <QHash>
#include <QMutex>
#include <QObject>
#include <QQuickImageProvider>
#include <QQuickTextDocument>
#include <QSet>
#include <QStringList>
#include <QThread>
#include <QThreadPool>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>
#include <QWindow>

#include <atomic>
#include <functional>
#include <memory>
#include <optional>

class QProcess;
class FolderStyleStore;

#include "archivecontents.h"
#include "glancewire.h"
#include "officepreview.h"
#include "previewlogic.h"
#include "shortcutstyle.h"

// Backend of Grassfield Preview: the validated file list, per-file inspection (kind, caps, text)
// and appearance. Files are only read, but for what the person asks for: a turn, a copy saved beside the picture, the Trash.
class PreviewApp : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool glance READ glance CONSTANT)
    // The list is what is around the one file that was opened (browsing with the arrow keys), not what the command line or a
    // selection in Files named.
    Q_PROPERTY(bool browsing READ browsing NOTIFY filesChanged)
    // Index in `files` of the file that was opened, or that Files asked for (setItems).
    Q_PROPERTY(int startIndex READ startIndex NOTIFY filesChanged)
    // --page: the page the opened document shows first, from 1; 0 without it.
    Q_PROPERTY(int startPage READ startPage CONSTANT)
    Q_PROPERTY(QString passage READ passage CONSTANT)
    // Starts as the opened file alone; the folder is listed in a worker thread and replaces it when done.
    Q_PROPERTY(QVariantList files READ files NOTIFY filesChanged)
    // The folder is still being listed (the arrows and "n of N" wait for it).
    Q_PROPERTY(bool listing READ listing NOTIFY listingChanged)
    Q_PROPERTY(QStringList errors READ errors CONSTANT)
    // Why there is no file to show, for the window: {title, text}, in the session's language (the errors are the terminal's); empty
    // when every argument was taken.
    Q_PROPERTY(QVariantMap refusal READ refusal CONSTANT)
    Q_PROPERTY(bool dark READ dark NOTIFY appearanceChanged)
    Q_PROPERTY(bool reduceMotion READ reduceMotion NOTIFY appearanceChanged)
    // accessibility.increaseContrast and accessibility.textSize (1 to 1.3) of grassfield.json, as every app reads them.
    Q_PROPERTY(bool increaseContrast READ increaseContrast NOTIFY appearanceChanged)
    Q_PROPERTY(qreal textScale READ textScale NOTIFY appearanceChanged)
    // The top-level density setting: comfort, compact or dense (apps/density.h; cahier des charges R-5.4).
    Q_PROPERTY(QString density READ density NOTIFY appearanceChanged)
    // windows.controlsSide: "left" or "right", the side of the capsule (apps/controlsside.h; cahier des charges R-4.1.5).
    Q_PROPERTY(QString controlsSide READ controlsSide NOTIFY appearanceChanged)
    // windows.titlebarDoubleClick of grassfield.json: zoom (default), minimize or none (the toolbar's double-click).
    Q_PROPERTY(QString titlebarDoubleClick READ titlebarDoubleClick NOTIFY appearanceChanged)
    // False when the shell says the compositor plugin is absent: the minimize light is greyed (ADR-0015 Q4b, chromecaps.h).
    Q_PROPERTY(bool canMinimize READ canMinimize NOTIFY appearanceChanged)
    // accent.color: multicolor (the Grassfield green), blue, purple, pink, red, orange, yellow, green or graphite.
    Q_PROPERTY(QString accentColor READ accentColor NOTIFY appearanceChanged)
    Q_PROPERTY(QString accentHighlight READ accentHighlight NOTIFY appearanceChanged)
    // keyboard.shortcutStyle resolved for this device: "mac" (keycap symbols in menus) or "pc" (text), shortcutstyle.h.
    Q_PROPERTY(QString shortcutStyle READ shortcutStyle NOTIFY appearanceChanged)
    // icons.mode, icons.tint and icons.folderColor, as Files reads them: a card's icons look as they do there.
    Q_PROPERTY(QString iconMode READ iconMode NOTIFY appearanceChanged)
    Q_PROPERTY(QString iconTint READ iconTint NOTIFY appearanceChanged)
    Q_PROPERTY(QString folderColor READ folderColor NOTIFY appearanceChanged)
    // preview.textInImages of grassfield.json (default true): Select Text in Images (ADR-0045 OC-2), off when it is false.
    Q_PROPERTY(bool textInImages READ textInImages NOTIFY appearanceChanged)
    // The computer runs on its battery (no power adapter online): Select Text in Images waits longer before it reads an
    // image (ImageText.qml), as tesseract keeps a core busy for seconds. Read again at each recognition.
    Q_PROPERTY(bool onBattery READ onBattery NOTIFY powerChanged)
    // Counts the sidebar snippets read so far (snippetFor): a binding that reads it reads its snippet again.
    Q_PROPERTY(int snippetRevision READ snippetRevision NOTIFY snippetsChanged)

public:
    // `away`: what is known of the paths that are the keys of items not on this computer (glancewire::Away).
    PreviewApp(const QStringList &paths, const QStringList &errors, bool glance, int startIndex = 0, bool browsing = false, QObject *parent = nullptr,
               const QList<grassfield::apps::glancewire::Away> &away = {});
    ~PreviewApp() override;

    bool listing() const { return m_listing; }
    // List the folder of the only file in a worker thread (GUI thread never blocks); the list replaces the file when ready.
    void startBrowse(preview::BrowseKinds kinds);
    // What a Glance opened by Files goes through (ADR-0084), in place of the folder: `paths`, `wanted` shown ("": what is shown stays).
    // The files' kinds are read on a worker; an item of the list there is shows at once (asked()).
    void setItems(const QStringList &paths, const QString &wanted, bool browsing);
    // What Files knows of items that are not on this computer. One that is there now takes the place its key had, and shows if the key did.
    void setAway(const QList<grassfield::apps::glancewire::Away> &items);
    // Asks Files for a copy of file `index`, an item of another place (`wanted` in what inspect says).
    Q_INVOKABLE void fetch(int index);
    // Glance shows file `index` now: said to Files when its own arrows went there (looked()).
    Q_INVOKABLE void look(int index);
    // Stop a running listing (window closing). It is waited for kBrowseWaitMs at most: one that does not end (a folder on a
    // disk that does not answer) stays for drain() and the destructor.
    void cancelBrowse();
    // The end of the app is bounded (stability audit ST-A09). Every worker is told to stop and waited for: `ms` at most in
    // all for those that only read, `editMs` at most for a turn or a copy the person asked for, which is written however
    // soon the window closed (whole, by rename: one given up leaves nothing half-written). False when one is still at
    // work, on a disk that does not answer: the caller then leaves the process without destroying this object, whose
    // destructor waits for them all (they use it).
    static constexpr int kQuitWaitMs = 5000;
    static constexpr int kEditWaitMs = 30000;
    static constexpr int kBrowseWaitMs = 1000;
    bool drain(int ms = kQuitWaitMs, int editMs = kEditWaitMs);

    bool glance() const { return m_glance; }
    bool browsing() const { return m_browsing; }
    int startIndex() const { return m_startIndex; }
    int startPage() const { return m_startPage; }
    void setStartPage(int page) { m_startPage = page; } // before any QML
    QString passage() const { return m_passage; }
    void setPassage(const QString &text) { m_passage = text; } // before any QML
    // [{path, name, url, kind, token, icon}]
    QVariantList files() const { return m_files; }
    QStringList errors() const { return m_errors; }
    QVariantMap refusal() const;
    // Before the window: preview::Arguments' refusal and refused.
    void setRefusal(const QString &kind, const QString &name);
    bool dark() const { return m_dark; }
    bool reduceMotion() const { return m_reduceMotion; }
    bool increaseContrast() const { return m_increaseContrast; }
    qreal textScale() const { return m_textScale; }
    QString density() const { return m_density; }
    QString controlsSide() const { return m_controlsSide; }
    QString titlebarDoubleClick() const { return m_titlebarDoubleClick; }
    bool canMinimize() const { return m_canMinimize; }
    QString accentColor() const { return m_accentColor; }
    QString accentHighlight() const { return m_accentHighlight; }
    QString shortcutStyle() const { return m_shortcutStyle; }
    QString iconMode() const { return m_iconMode; }
    QString iconTint() const { return m_iconTint; }
    QString folderColor() const { return m_folderColor; }
    bool textInImages() const { return m_textInImages; }
    bool onBattery() const { return m_onBattery; }
    int snippetRevision() const { return m_snippets.size(); }

    // Path of file `index` for the image provider (render thread): empty when out of range.
    QString pathAt(int index) const;
    // A number that stands for this path as long as the app runs (the image provider's URLs carry it: the folder listing
    // changes a file's index, never its token), and the path it stands for. Thread-safe, as pathAt().
    int tokenFor(const QString &path) const;
    QString pathForToken(int token) const;

    // {ok, error, kind, name, url, size(Text), width, height, frames, animated, text, chunks, type, modified, folder}
    // An item that is not on this computer has its card, with `away`; `wanted`: its content could show, fetch() asks for it; `coming`: it is on
    // its way, `progress` from 0 to 1, or below 0.
    // Without `ok`, what the item's card says (ItemCard.qml, ADR-0083): icon (image://typeicon), weight (its size as Files writes it),
    // changed (its date), action and mimeType (preview::Opener), and for a folder items and first ([{name, kind, token, icon}]).
    // `office`: a document whose pages requestPages() can make (its first `mostPages`); it has its card until they are there.
    // `archive`: what it holds is asked with requestContents(); it has its card until it is there.
    // `chunks`: a long text in pieces of whole lines (TextView lays out only the pieces on screen, P7).
    // Synchronous (the tests; Glance's first file before its window is sized).
    Q_INVOKABLE QVariantMap inspect(int index) const;
    // The same on a worker thread (P4 of the 2026-11 audit: content sniffing, an image's size, a whole SVG parsed or a HEIC
    // decoded for it, 2 MiB of text, a slow mount: never on the window's thread any more). Returns its number; the answer
    // comes as inspected(). A request made while an older one waits makes the older one start nothing.
    Q_INVOKABLE int requestInspect(int index);
    // The pages of an office document (`office` in what inspect says), made by LibreOffice in its sandbox (ADR-0085). Returns its number;
    // the answer comes as pagesReady(), unless another request or cancelPages() takes its place.
    Q_INVOKABLE int requestPages(int index);
    Q_INVOKABLE void cancelPages();
    // What an archive holds (`archive` in what inspect says), listed in the sandbox (archivecontents.h, ADR-0089). Its number; the answer comes as
    // contentsReady(), unless another request or cancelContents() takes its place.
    Q_INVOKABLE int requestContents(int index);
    Q_INVOKABLE void cancelContents();
    // The first lines of a text file for its sidebar thumbnail (at most 12 lines of 40 characters, control characters
    // replaced); "" for any other kind, an unreadable file or an empty one. Synchronous (tests).
    Q_INVOKABLE QString textSnippet(int index) const;
    // The snippet of file `index` read on a worker thread, kept by token: "" until it is in (snippetsChanged() then; the
    // sidebar's delegates read it again). Never reads on the window's thread.
    Q_INVOKABLE QString snippetFor(int index);
    // What the Glance needs to size its window for the file that was opened first (stays that file when the folder list
    // replaces the files): {ok, kind}, and a picture's width and height (its header only). Synchronous, as the window is sized
    // before it maps, so it never reads a text, never renders Markdown and never probes a document's pictures: the content's
    // full inspection runs on the worker (requestInspect, Content.qml; review 2026-11-22).
    Q_INVOKABLE QVariantMap inspectFirst() const;
    // Fits the pictures of a rendered Markdown document in `document` (TextEdit.textDocument) to `maxWidth`, changing only
    // their formats (preview::fitMarkdownImages): a resize never parses the text again and keeps the selection.
    Q_INVOKABLE int fitMarkdownImages(QQuickTextDocument *document, qreal maxWidth) const;
    // The name of the application that opens this type by default ("" when none does, and for the Viewer itself: it could not show the
    // item). KService, as Files asks it.
    Q_INVOKABLE QString applicationFor(const QString &mimeType) const;
    // {color, glyph}: a folder's own look (Customize Folder), "" fields for none.
    Q_INVOKABLE QVariantMap folderStyle(int token) const;
    // What folder `index` holds, summed up on a worker thread; returns its number, the answer comes as weighed(). A new request, and
    // cancelWeigh(), end the one that runs.
    Q_INVOKABLE int requestWeight(int index);
    Q_INVOKABLE void cancelWeigh();
    // Hands item `index` to Files with preview::Opener's action, which decides by its own check (ADR-0083): Glance opens nothing itself.
    // Whether Files started.
    Q_INVOKABLE bool openItem(int index, const QString &action);
    // Start the full viewer (Glance "Open with Preview"); detached. When the list is the folder of one file (browsing)
    // only file `current` is passed (the viewer browses its folder again); otherwise every file, the viewer starting at
    // `current`.
    Q_INVOKABLE void openInPreview(int current = 0);

    // Select Text in Images (ADR-0045 OC-2, docs/specs/preview.md P13). Starts one recognition in the background
    // (preview::recognitionCommand: "languages", "text" with tesseract's -l value, or "qr") and returns its number; the
    // answer comes as recognized(). For "text" and "qr", file `index` (an image of the list) is decoded in a worker thread
    // and handed to the tool on its standard input. 0, and no answer, when nothing starts: the tool is not installed (one
    // journal line per tool and process, nothing on screen), the tool or the languages are refused, or the file is not a
    // regular image file of the list.
    Q_INVOKABLE int recognize(const QString &tool, int index, const QString &languages = QString());
    // Stops recognition `request` (another image is shown, the setting went off): no answer comes for it.
    Q_INVOKABLE void cancelRecognition(int request);
    // Puts `text` on the clipboard. `concealed` adds the password-manager hint (x-kde-passwordManagerHint "secret", what
    // Omarchy's `wl-copy --sensitive` sets): a QR code may hold a one-time-password secret, which the clipboard history
    // (ADR-0034) then never records.
    Q_INVOKABLE void copyText(const QString &text, bool concealed) const;
    // Opens a QR code's link in the user's browser: `xdg-open <link>` (scoped in a real session) for a link that passes
    // preview::isOpenableLink, never from a dev session (ADR-0019). Returns whether it started.
    Q_INVOKABLE bool openLink(const QString &link) const;

    // File > Print… (owner decision Q-32; docs/specs/preview.md P14). Whether file `index` can be printed: a picture, a PDF or
    // a text (by its kind; nothing is read).
    Q_INVOKABLE bool canPrint(int index) const;
    // "Use as Wallpaper": the picture of the list at `index`, taken by the shell.
    Q_INVOKABLE void useAsWallpaper(int index) const;
    // Makes file `index` a PDF and sends it to the session's Print portal, which opens Grassfield's print sheet with its
    // preview (apps/printdocument.h): a PDF as it is; a picture on one page and a text or Markdown document laid out on pages,
    // each made on a worker thread. False when it cannot be printed (canPrint, or the file is no longer a regular file of the
    // list); printFailed(name) follows when it could not reach the sheet (the reason in the journal). Not named print: QML keeps
    // that name for its own print().
    Q_INVOKABLE bool printFile(int index);

    // Tests: how many recognition pictures were decoded (one per image for both tools, P5).
    int recognitionDecodes() const { return m_recognitionDecodes; }

    // One entry of files (the list may hold the thousands of files of a folder).
    Q_INVOKABLE QVariantMap fileAt(int index) const { return m_files.value(index).toMap(); }

    // What is done with the file shown (audit of 2026-12-26, A5-46). Each acts only on a file of the list that is still a regular file
    // of the person's (never under /proc, /sys, /dev); what fails is said by actionFailed().
    // Edit > Copy of a picture: the picture (turned by `turns` quarter turns, when they are the view's alone) and the file itself, so a
    // message takes the one and a folder the other. copied() follows.
    Q_INVOKABLE void copyImage(int index, int turns = 0);
    // File > Move to Trash: the freedesktop.org Trash (QFile::moveToTrash), as Files; the file leaves the list. Nothing in a dev session.
    Q_INVOKABLE bool trashFile(int index);
    // File > Open With…: the session's application panel, through the portal. File > Show in Files: selected in its folder.
    Q_INVOKABLE void openWith(int index);
    Q_INVOKABLE void showInFiles(int index);
    // Edit > Ask José… (apps/shellcall.h): about `selected`, else about the file, when she can read it.
    Q_INVOKABLE bool joseReads(int index) const;
    Q_INVOKABLE void askJose(int index, const QString &selected);
    // A button of José's capsule beside the selection (ADR-0127 D-7).
    Q_INVOKABLE void askJoseBeside(const QString &what, const QString &selected, double x, double y, double top, bool writes) const;
    // File > Send with LocalSend…: as Files' Share, there while LocalSend is installed.
    Q_INVOKABLE bool localSendAvailable() const;
    Q_INVOKABLE void sendWithLocalSend(int index);
    // Rotate Left and Right write the picture, as in Files (ImageRotate: a JPEG's orientation tag, a PNG or a BMP written again;
    // nothing is lost): whether this file can be, and the turn, one after the other on a worker. rotated() follows, `error` "" when done.
    Q_INVOKABLE bool canRotateFile(int index) const;
    Q_INVOKABLE void rotateFile(int index, bool clockwise);
    // The formats a picture can be saved in here: "jpeg", "png", "webp".
    Q_INVOKABLE QStringList imageFormats() const;
    // Crop, resize, convert (A11-48): a copy of the picture beside it, never the file itself: `options` {x, y, w, h: the part kept, in
    // the picture's pixels as shown; width: of the copy; format; turns}. Written whole under another name, or not at all: saved()
    // follows, and the copy is in the list after the picture.
    Q_INVOKABLE void saveCopy(int index, const QVariantMap &options);
    // A slideshow runs or a film plays in `window` (audit of 2026-12-26, S2-09): the displays stay on, through the session's
    // org.freedesktop.ScreenSaver, for as long as the window is on screen. Let go when `on` is false, and when the app ends.
    Q_INVOKABLE void keepAwake(QWindow *window, bool on);

signals:
    void appearanceChanged();
    void filesChanged();
    void copied();
    void rotated(const QString &path, const QString &error);
    void saved(const QString &name, int index);
    // `what`: "copy", "trash", "rotate", "save", "open"; `name`: the file's.
    void actionFailed(const QString &what, const QString &name);
    // Files asks for file `index` of the list there is.
    void asked(int index);
    void looked(const QString &path);
    // What Files is asked for an item that is not on this computer (glancewire::Report::ask).
    void asks(const QString &path, const QString &what);
    // More is known of file `index`, an item that is not on this computer: inspect says it at once.
    void awayChanged(int index);
    // The window was made for the card of an item that is not on this computer, and one that is shows now: inspectFirst says its size.
    void firstArrived();
    void listingChanged();
    // The answer of recognition `request` of `tool`: the tool's exit code (-1 when it could not start, crashed, ran past
    // preview::kRecognitionTimeoutMs, wrote more than preview::kRecognitionOutputMax, or the image could not be decoded)
    // and its standard output as UTF-8.
    void recognized(int request, const QString &tool, int exitCode, const QString &output);
    void inspected(int request, const QVariantMap &info);
    // `pages`: the PDF of the document's first pages; "" with `error` when they could not be made.
    void pagesReady(int request, const QString &pages, const QString &error);
    // `contents`: what ArchiveContents::done says; empty with `error` when the archive can't be read.
    void contentsReady(int request, const QVariantMap &contents, const QString &error);
    // `text`: the folder's size, as Files writes it; `complete` false: at least that (preview::kMeasureLimitMs).
    void weighed(int request, const QString &text, bool complete);
    void snippetsChanged();
    void powerChanged();
    // A print of the file named `name` could not reach the print sheet (printFile()).
    void printFailed(const QString &name);

private:
    QVariantMap inspectPath(const QString &path) const;
    QVariantMap inspectContent(const QString &path, preview::Kind kind) const;
    QVariantMap inspectAway(const grassfield::apps::glancewire::Away &item) const;
    QVariantMap fileEntry(const QString &path, bool byName = false) const;
    QVariantList filesFor(const QStringList &paths, const QString &opened = {}, const QVariantList &known = {}, const std::function<bool()> &stale = {}) const;
    // The item that is not on this computer whose key, or whose copy, is `path`.
    std::optional<grassfield::apps::glancewire::Away> awayAt(const QString &path) const;
    QStringList placed(const QStringList &paths) const;
    void settleFirst();
    void describeItem(const QString &path, preview::Kind kind, QVariantMap &out) const;
    void readAppearance();
    void applyBrowse(const preview::Browse &browse, const QVariantList &files);
    void startTool(int request, const QString &tool, const preview::Recognition &command, const QByteArray &image);
    void decoded(const QString &path, const QByteArray &image);
    void readPower();
    // The path of file `index` when it may be acted on, else "". A folder that does not answer is not waited for (ST-A09): `action` has
    // then failed, and is said to have (actionFailed).
    QString actionPath(int index, const QString &action);
    // `paths` becomes the list, `files` its entries.
    void setList(const QStringList &paths, const QVariantList &files);
    // The displays are asked to stay on, or let go, as m_awakeWanted and m_awakeShown say.
    void applyAwake();

    mutable QMutex m_lock; // guards m_paths (written on the GUI thread, read by the image provider), m_away and the tokens
    QHash<QString, grassfield::apps::glancewire::Away> m_away; // by key
    QStringList m_paths;
    mutable QHash<QString, int> m_tokens;
    mutable QStringList m_tokenPaths;
    QStringList m_errors;
    QString m_refusal;
    QString m_refused;
    QVariantList m_files;
    bool m_glance = false;
    bool m_browsing = false;
    int m_startIndex = 0;
    int m_startPage = 0;
    QString m_passage;
    QString m_firstPath;
    QString m_shown; // the item Glance shows (look())
    QThreadPool m_itemsPool;
    std::atomic_int m_lastItems{0};
    bool m_listing = false;
    std::atomic_bool m_cancel{false};
    QThread *m_worker = nullptr;
    bool m_dark = true;
    bool m_autoAppearance = false;
    QTimer m_autoTimer;
    bool m_reduceMotion = false;
    bool m_increaseContrast = false;
    qreal m_textScale = 1;
    QString m_density = QStringLiteral("comfort");
    QString m_controlsSide = QStringLiteral("left");
    QString m_titlebarDoubleClick = QStringLiteral("zoom");
    bool m_canMinimize = true;
    QString m_accentColor = QStringLiteral("multicolor");
    QString m_accentHighlight = QStringLiteral("automatic");
    const bool m_macDevice = grassfield::apps::macDeviceHere();
    QString m_shortcutStyle = QStringLiteral("pc");
    QString m_iconMode = QStringLiteral("default");
    QString m_iconTint = QStringLiteral("accent");
    QString m_folderColor = QStringLiteral("theme");
    bool m_textInImages = true;
    QFileSystemWatcher m_watcher;
    // Recognitions: the last number given, those whose image a worker is decoding, the tools running, the decoders still
    // alive (joined when the backend goes), and the tools found missing (logged once).
    int m_lastRequest = 0;
    QSet<int> m_decoding;
    QHash<int, QProcess *> m_tools;
    QList<QThread *> m_decoders;
    QSet<QString> m_missingTools;
    // One decode per image for its recognitions (P5): the requests waiting for the picture of each path, and the pictures
    // decoded, kept for the image shown (the last few).
    struct Waiting {
        int request;
        QString tool;
        preview::Recognition command;
    };
    QHash<QString, QList<Waiting>> m_waiting;
    QList<QPair<QString, QByteArray>> m_decodedImages;
    bool m_onBattery = false;
    int m_recognitionDecodes = 0;
    // Inspections and snippets: one worker each (one at a time: the newest inspection is the one that counts), the last
    // inspection asked, the snippets read and those on their way (by token).
    OfficePreview m_office;
    ArchiveContents m_archive;
    QThreadPool m_inspectPool;
    QThreadPool m_snippetPool;
    // The writes (a turn, a copy saved) and the picture copied: one at a time, and all of them done before the app goes.
    QThreadPool m_editPool;
    // keepAwake: the windows watched, what is wanted, and the cookie held (0: none; -1: asked, its answer on the way).
    QSet<QWindow *> m_watched;
    bool m_awakeWanted = false;
    bool m_awakeShown = false;
    qint64 m_awakeCookie = 0;
    std::atomic_int m_lastInspect{0};
    QThreadPool m_weighPool;
    std::atomic_int m_lastWeigh{0};
    mutable std::unique_ptr<FolderStyleStore> m_folderStyles;
    QHash<int, QString> m_snippets;
    QSet<int> m_snippetsAsked;
};

// image://typeicon/<name>/<name>…: the first of these names the current icon theme has (preview::iconNames). On the window's thread,
// the only one QIcon may be used on: a card has at most six, and the list of an archive as many as it has kinds of files in sight.
class TypeIconProvider : public QQuickImageProvider
{
public:
    TypeIconProvider();
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;
};

// image://preview/<frame>/<file token>: decoded with the allocation and size caps, EXIF rotation applied.
// image://preview/thumb/<file token>: the same at the requested (source) size, for the sidebar thumbnails.
// The token is PreviewApp::tokenFor(path) (the "token" of inspect() and of each entry of files).
class PreviewImageProvider : public QQuickImageProvider
{
public:
    explicit PreviewImageProvider(const PreviewApp *app);
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
    const PreviewApp *m_app;
};
