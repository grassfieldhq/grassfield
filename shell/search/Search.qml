pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.lib
import Quickshell.Io
import Grassfield.Ui
import qs.platform
import qs.platform.shortcuts
import qs.services
import "../platform/ScreenChoice.js" as ScreenChoice
import "Actions.js" as Actions
import "Ask.js" as Ask
import "Calc.js" as Calc
import "Commands.js" as Commands
import "ClipboardView.js" as ClipView
import "Details.js" as Details
import "TextCommands.js" as Texts
import "Why.js" as WhyJs
import "Files.js" as Files
import "Find.js" as Find
import "Filters.js" as Filters
import "KeyedRows.js" as KeyedRows
import "Ranking.js" as Ranking
import "Scripts.js" as ScriptsJs
import "SettingsPages.js" as SettingsPages
import "Units.js" as Units
import "../apps/Model.js" as Model // layering-exception: GF-087

// Search (spec docs/specs/search.md): a centered floating field with grouped results.
// This Scope owns the state and all providers; SearchPanel renders it, one overlay window per
// screen, shown on the focused screen only.
//
// Providers: apps (DesktopEntries + Ranking.js), calculator (Calc.js), conversion (Units.js),
// commands (Power service), files (`localsearch search`, falling back to `plocate`, argv only,
// asynchronous, stale queries ignored) and recent documents (recently-used.xbel, read only). Ask, the last row, puts what was typed
// to the person's own Ollama (LocalModel.qml, ADR-0094); nothing else of Search leaves the shell.
// The Clipboard view (ADR-0034, docs/specs/clipboard.md CB-5 to CB-12, CB-15) shows the clipboard history instead: the items
// of the Clipboard service, filtered by the helper's search, pasted, copied, pinned, deleted or previewed (ClipboardView.js).
// Untrusted strings (desktop entries, file names, copied text) are only ever rendered as plain text.
Scope {
    id: root

    property bool open: false
    // Key focus returns to the window that was active when this opened (FocusReturn): the keyboard belongs to the visible
    // top surface, then to the window it came from (docs/specs/search.md S1).
    onOpenChanged: {
        if (open)
            FocusReturn.opened("search");
        else
            FocusReturn.closed("search", true);
    }
    property string query: ""
    property string screenName: ""
    // Groups [{id, title, items}], the flat rows for the list ({item, itemIndex, groupId}: one row per result, the first row of a
    // group carrying its header, cahier des charges section 6.6; the groups order the list and Page Down / Page Up move between
    // them) and the flat items (actionable entries). `selected` indexes `items`.
    property var groups: []
    property var rows: []
    property var items: []
    // The header each row draws above itself: its group's title on the group's first row, "" on the others and in the Clipboard
    // view (whose field already says "Clipboard"). Group headers are Inter 13/600 (docs/design-system.md sections 5 and 12.8).
    property var rowHeaders: []
    // The list's model (KeyedRows.js, audit B-05): one row {key, itemIndex, header} per result, updated in place by key, so a
    // result that stays keeps its delegate from one keystroke to the next. The row shows items[itemIndex].
    readonly property ListModel rowModel: rowStore

    ListModel {
        id: rowStore
    }

    // Sets the results (after `groups`): the items, the headers, the keyed rows of the list (in place), then the flat rows.
    function setResults(flat: var, rowList: var): void {
        items = flat;
        const titles = {};
        for (const g of groups)
            titles[g.id] = g.title;
        rowHeaders = clipboardView ? flat.map(() => "") : KeyedRows.headers(flat.map(it => it.groupId), id => titles[id]);
        KeyedRows.sync(rowStore, flat.map(it => it.key), rowHeaders);
        rows = rowList;
    }
    property int selected: -1
    property var fileHits: []
    // Filter chips under the field: the chip ids the unfiltered results offer, and the selected one ("" = all).
    // Nothing was found: no row, or Ask alone, which is an offer and no result. The "No Results" notice stands above it.
    readonly property bool nothingFound: items.length === 0 || items[0].groupId === "say" || items[0].groupId === "ask"
    // File search still running or about to start: the "No Results" notice waits for it.
    readonly property bool filesPending: fileTimer.running || liveSearches.length > 0
    property var chips: []
    property string filter: ""
    // Chips need something to choose between; a lone category is the list itself.
    readonly property bool chipsShown: query.trim() !== "" && chips.length > 1
    // Keyboard reach of the chips: the field keeps the text focus; in the "chips" zone the ring is on chip `chipIndex`.
    // The Actions panel of the selected row (P3b, ADR-0067 D-1): the row it was opened on and its actions (Actions.js).
    property bool actionsOpen: false
    property var actionsItem: null
    property var actionList: []
    // "field", "chips", "more" (the Clipboard view's More button), "notNow" and "allow" (the first-use prompt's buttons), "detail"
    // (a button of the detail view, `detailAction`): where the keyboard ring is while the field keeps the text focus.
    property string zone: "field"
    property int chipIndex: -1

    // The view: "" for the results, "clipboard" for the clipboard history (⌘4, the Clipboard button, Super+Ctrl+V).
    property string view: ""
    readonly property bool clipboardView: view === "clipboard"
    // The history is off: the view asks first (CB-6, docs/specs/clipboard.md) instead of showing rows.
    readonly property bool clipPrompt: clipboardView && !Clipboard.enabled
    // The ids the helper's search returned for the query (null: every item, as for an empty query) and the request they answer.
    property var clipMatch: null
    property int clipSeq: 0
    // After a delete, the row that takes the selection (ClipView.selectionAfterRemove), -1 when none is pending.
    property int clipSelectAfter: -1
    // The row that says "Copied" for a moment (CB-8), and a short notice under the rows ("Pinned items are full").
    property string clipCopiedKey: ""
    property string clipNotice: ""
    // The preview panel (CB-11): the item it shows and what the helper made for it (a picture path or the plain text).
    property var clipPreview: null
    property string clipPreviewPath: ""
    property string clipPreviewText: ""
    property bool clipPreviewReady: false

    // The detail view (P11, Details.js): the levels open over each other, the one shown, the button its ring is on (-1: none) and
    // whether its copy button says "Copied". It shows beside the results until the query changes, Esc, or Search closes.
    property var details: []
    readonly property var detail: Details.top(details)
    property int detailAction: -1
    property bool detailCopied: false

    // The panel's field shows `query` again (the view changed it).
    signal queryReset
    readonly property var chipLabels: ({
            "apps": qsTr("Applications"),
            "commands": qsTr("Commands"),
            "settings": qsTr("Settings"),
            "documents": qsTr("Documents")
        })

    // Lock Screen: the lock lives in the security process (ADR-0041 S2); the command asks it through SessionState.requestLock
    // (LockClient, `lock lock` on the security instance; REQ-SRCH-PRV-d2), as the Grassfield menu does. It is always on offer:
    // a failed lock stays locked.
    readonly property bool lockAvailable: true

    // The pages of Grassfield Settings the provider offers (REQ-SRCH-PRV-d1); ids are the Settings sections.
    readonly property var settingsPageList: [
        {id: "wifi", title: qsTr("Wi-Fi"), keywords: [qsTr("wireless"), qsTr("network"), qsTr("internet")]},
        {id: "bluetooth", title: qsTr("Bluetooth"), keywords: [qsTr("devices"), qsTr("headphones"), qsTr("pair")]},
        {id: "sound", title: qsTr("Sound"), keywords: [qsTr("volume"), qsTr("output"), qsTr("input"), qsTr("microphone"), qsTr("mute"), qsTr("alert sound"), qsTr("sound effects")]},
        {id: "displays", title: qsTr("Displays"), keywords: [qsTr("monitor"), qsTr("screen"), qsTr("resolution"), qsTr("scale")]},
        {id: "appearance", title: qsTr("Appearance"), keywords: [qsTr("dark"), qsTr("light"), qsTr("auto"), qsTr("theme"), qsTr("accent"), qsTr("transparency"), qsTr("icons")]},
        {id: "wallpaper", title: qsTr("Wallpaper"), keywords: [qsTr("background"), qsTr("picture"), qsTr("shuffle")]},
        {id: "accessibility", title: qsTr("Accessibility"), keywords: [qsTr("pointer"), qsTr("cursor"), qsTr("contrast"), qsTr("reduce motion"), qsTr("text size")]},
        {id: "desktop", title: qsTr("Desktop & Dock"), keywords: [qsTr("dock"), qsTr("dock form"), qsTr("horizon line"), qsTr("mist shelf"), qsTr("screen corners")]},
        // Split from Desktop & Dock (UI audit of 2026-12-09, 5.10): the windows' settings, tiling and Plateaus.
        {id: "windows", title: qsTr("Windows"), keywords: [qsTr("tile"), qsTr("tiling"), qsTr("layouts"), qsTr("plateaus"), qsTr("window groups"), qsTr("window controls"), qsTr("minimize animation")]},
        {id: "menubar", title: qsTr("Menu Bar"), keywords: [qsTr("clock"), qsTr("menu bar background"), qsTr("status items"), qsTr("hide menu bar"), qsTr("battery percentage")]},
        {id: "search", title: qsTr("Search"), keywords: [qsTr("search results"), qsTr("search history")]},
        {id: "notifications", title: qsTr("Notifications"), keywords: [qsTr("calm"), qsTr("do not disturb"), qsTr("previews"), qsTr("banners")]},
        // The lexicon's name (R-4.8.5: Concentration -> Calme / Calm); the former names stay keywords, so a habit still finds it.
        {id: "calm", title: qsTr("Calm"), keywords: [qsTr("focus"), qsTr("quiet"), qsTr("do not disturb"), qsTr("silence"), qsTr("schedule")]},
        {id: "lock", title: qsTr("Lock Screen", "Settings page"), keywords: [qsTr("idle"), qsTr("password")]},
        {id: "privacy", title: qsTr("Privacy & Security"), keywords: [qsTr("permissions"), qsTr("location"), qsTr("camera"), qsTr("screen sharing"), qsTr("disk encryption"), qsTr("disk password")]},
        {id: "fingerprint", title: qsTr("Fingerprint & Key"), keywords: [qsTr("fingerprint"), qsTr("security key"), qsTr("unlock"), qsTr("sign in")]},
        // Q-59, ADR-0077: the accounts of this computer.
        {id: "users", title: qsTr("Users"), keywords: [qsTr("accounts"), qsTr("add account"), qsTr("administrator"), qsTr("change password"), qsTr("account picture")]},
        {id: "sharing", title: qsTr("Sharing"), keywords: [qsTr("remote login"), qsTr("ssh")]},
        {id: "default-apps", title: qsTr("Default Apps"), keywords: [qsTr("default apps"), qsTr("web browser"), qsTr("email"), qsTr("terminal"), qsTr("open with")]},
        {id: "mouse", title: qsTr("Mouse"), keywords: [qsTr("pointer"), qsTr("tracking speed"), qsTr("scrolling")]},
        {id: "trackpad", title: qsTr("Trackpad"), keywords: [qsTr("touchpad"), qsTr("tracking speed"), qsTr("tap to click"), qsTr("gestures")]},
        {id: "printers", title: qsTr("Printers"), keywords: [qsTr("printer"), qsTr("paper size"), qsTr("print")]},
        {id: "keyboard", title: qsTr("Keyboard"), keywords: [qsTr("shortcuts"), qsTr("keys"), qsTr("dictation")]},
        {id: "about", title: qsTr("About"), keywords: [qsTr("version"), qsTr("system"), qsTr("hardware")]},
        // The lexicon's name (R-4.8.5: Mises à jour / Updates); the former name stays a keyword.
        {id: "software-update", title: qsTr("Updates"), keywords: [qsTr("software update"), qsTr("update"), qsTr("upgrade"), qsTr("new version"), qsTr("beta")]}
    ].map(p => Object.assign({icon: SettingsPages.PAGES.find(d => d.id === p.id).icon}, p))

    // Latency log (P4): timestamps taken at the IPC call and at the keystroke.
    property real openStartMs: 0
    property real keyStartMs: 0

    property var appRecords: []
    property var usage: Ranking.newUsage()
    property var recentList: []

    readonly property string home: Quickshell.env("HOME")
    // Dev/test knobs: file results are limited to this root ($HOME; in a dev session GRASSFIELD_SEARCH_ROOT or the dev apps-home's
    // files folder, Apps.searchRoot) and plocate can use
    // another database, so tests do not depend on the owner's index (a test sets its own root).
    property string filesRoot: Apps.searchRoot
    readonly property string plocateDb: Mode.devValue("SEARCH_PLOCATE_DB")
    // Dev session: the dev apps-home, never the owner's recent files.
    readonly property string dataHome: Apps.dataHome
    // GRASSFIELD_STATE_HOME (dev) wins; otherwise $XDG_STATE_HOME/grassfield.
    readonly property string stateDir: Mode.stateDir
    readonly property string usagePath: stateDir + "/search-usage.json"

    // The kinds of results shown (Settings > Search > Search Results; tests set them directly).
    property bool showApps: Settings.searchShowApps
    property bool showDocuments: Settings.searchShowDocuments
    property bool showRecents: Settings.searchShowRecents
    property bool showCalculator: Settings.searchShowCalculator
    property bool showConversions: Settings.searchShowConversions
    property bool showSettings: Settings.searchShowSettings
    property bool showCommands: Settings.searchShowCommands
    // Delete Search History: the results picked before this time are forgotten, in memory and in search-usage.json.
    property real historyResetAt: Settings.searchHistoryResetAt
    onHistoryResetAtChanged: forgetHistory()
    onShowDocumentsChanged: {
        if (!showDocuments) {
            fileTimer.stop();
            cancelFiles();
            fileHits = [];
            find = null;
        }
    }

    function forgetHistory(): void {
        const kept = Ranking.forgetUsageBefore(usage, historyResetAt);
        if (Object.keys(kept).length === Object.keys(usage).length)
            return;
        usage = kept;
        if (usageFile.path !== "")
            usageFile.setText(Ranking.serializeUsage(usage));
    }

    // ---- state changes -------------------------------------------------------------------

    function focusedScreenName(): string {
        return Compositor.activeScreenName;
    }

    // The display the Search panel is on went away (unplugged): the panel moves to a live one.
    Connections {
        target: Screens

        function onListChanged(): void {
            root.screenName = ScreenChoice.replacement(root.screenName, Compositor.focusedScreenName, Screens.list.map(s => s.name));
        }
    }

    function show(text: string): void {
        // Nothing opens over the lock screen (GF-116): SUPER+SPACE, the menu bar item and IPC alike. Refused only while the lock
        // is confirmed: while the UI reads locked only because the security process is down, Search opens, so that its Lock
        // Screen command reaches it (ADR-0041 S2, the opus review of 77a0ceb3, MAJOR-1).
        if (SessionState.refusesConfirmed("search"))
            return;
        openStartMs = Date.now();
        // The Night Light command reads its state as Control Center does when it opens (grassfield-nightshift has no event).
        NightShift.refresh();
        if (Popups.active)
            Popups.close();
        // The window a paste may go to: the one active now, never the desktop (FocusReturn remembers the same one).
        const target = DesktopState.holdsKeyboard ? null : Compositor.activeWindow();
        Clipboard.watchTarget(target ? target.address : "");
        localModel.look();
        screenName = focusedScreenName();
        // A text on the screen that is being chosen is given up.
        about.cancel();
        // Opened again during the fade-out of a Clipboard view: it opens on the results, as after the release.
        released();
        setQuery(text);
        open = true;
    }

    function hide(): void {
        open = false;
        // The notice, sticky or not, stays while the panel fades out (the panel keeps its height) and ends in released().
        closeActions();
        // A question ends with Search, and its text is forgotten; what came stays on the view while it fades out.
        dropQuestion();
        texts.forget();
        // A paste the helper has not confirmed yet ends with Search: a late confirmation pastes nothing (ADR-0034 §4).
        Clipboard.searchClosed();
        leaveChips();
        fileTimer.stop();
        cancelFiles();
        fileHits = [];
    }

    // The panel is gone (its fade-out and keyboard release ran, SearchPanel): the Clipboard view, its preview and notice reset
    // only now, so the glyph, the placeholder and the preview never change while the panel fades out (UI audit 2026-11-05 U9).
    function released(): void {
        if (open)
            return;
        closePreview();
        keeper.cancel();
        const asked = asking;
        closeDetails();
        view = "";
        clipNotice = "";
        noticeSticky = false;
        if (asked)
            showQuery("");
        about.gone();
    }

    // The session locks: Search closes and drops what was typed and what was read, at once.
    function closeForLock(): void {
        hide();
        setQuery("");
        closeDetails();
    }

    function toggle(): void {
        if (open)
            hide();
        else
            show("");
    }

    function setQuery(text: string): void {
        if (clipboardView) {
            setClipQuery(text);
            return;
        }
        if (text === query && groups.length > 0)
            return;
        query = text;
        clearStickyNotice();
        filter = "";
        closeActions();
        // A question about the text on the screen is typed beside that text.
        if (asking)
            showDetails(details.slice(0, 1));
        else
            closeDetails();
        leaveChips();
        fileHits = [];
        cancelFiles();
        const locale = Qt.locale();
        find = showDocuments && filesCommand.length > 0 ? Find.read(text, {now: new Date(), weekStart: locale.firstDayOfWeek % 7, monthFirst: locale.dateFormat(Locale.ShortFormat).startsWith("M"),
            south: Find.south(locale.name)}) : null;
        compute();
        const q = text.trim();
        if (!naming && !asking && showDocuments && q.length >= 2 && !q.startsWith("-"))
            fileTimer.restart();
        else
            fileTimer.stop();
    }

    // ---- providers -----------------------------------------------------------------------

    function rebuildApps(): void {
        const out = [];
        const list = DesktopEntries.applications.values;
        for (const e of list) {
            if (!Apps.isListed(e))
                continue;
            // Name, generic name, comment and keywords in the shell's language (Apps.localized).
            out.push({id: e.id, name: Apps.displayName(e), genericName: Apps.displayGenericName(e), comment: Apps.displayComment(e),
                keywords: Apps.displayKeywords(e), icon: e.icon, entry: e});
        }
        // Two apps of one name are told apart (Files and Files (GNOME)), as in Apps; nothing is hidden.
        appRecords = Model.disambiguate(out);
    }

    // The command catalogue (Commands.js, ADR-0067 D-2): providers hand their entries over, Search only ranks and dispatches.
    // The system provider's five commands each run the function they always ran. Rebuilt when the language changes.
    readonly property var commandRegistry: Commands.build([
        Commands.systemCommands({
            subtitle: qsTr("System command"),
            lock: qsTr("Lock Screen"), lockWord: qsTr("lock"),
            sleep: qsTr("Sleep"), sleepWord: qsTr("suspend"),
            restart: qsTr("Restart"), restartWord: qsTr("reboot"),
            shutdown: qsTr("Shut Down"), shutdownWord: qsTr("power off"), shutdownWord2: qsTr("poweroff"),
            logout: qsTr("Log Out"), logoutWord: qsTr("sign out"), logoutWord2: qsTr("log off")
        }, {
            lock: () => SessionState.requestLock("search"),
            sleep: () => Power.sleepNow(),
            // Restart, Shut Down and Log Out: no message, the dialog shows its countdown (ADR-0040 ID-21).
            restart: () => Popups.confirm(qsTranslate("Search", "Are you sure you want to restart your computer now?"), "", qsTranslate("Search", "Restart"), "restart", {}, true, screenName),
            shutdown: () => Popups.confirm(qsTranslate("Search", "Are you sure you want to shut down your computer now?"), "", qsTranslate("Search", "Shut Down"), "shutdown", {}, true, screenName),
            logout: () => Popups.confirm(qsTranslate("Search", "Are you sure you want to quit all applications and log out %1?").arg(SystemInfo.user), "", qsTranslate("Search", "Log Out"), "logout", {}, true, screenName)
        }, lockAvailable),
        // S1, S3, S6: system extras, window commands for the window Search opened over, and the Control Center toggles.
        builtins.entries,
        // The lists of actions the person kept (ADR-0094 D-13).
        keeper.entries,
        // The diagnosis (ADR-0094 D-11): it opens beside the results.
        why.entries,
        // The text commands (ADR-0094 D-12), with a model: they open beside the results.
        texts.entries,
        // The same on a text of the screen, that the person draws around.
        about.entries,
        // X2: the user's script commands (nothing runs before the approval gate, X7).
        scripts.entries
    ])

    // The Start Screen Saver command: shell.qml connects it to the Saver (Search does not know it).
    signal startScreenSaver

    BuiltinCommands {
        id: builtins
        screenName: root.screenName
        apps: root.appRecords
        pages: root.settingsPageList
        onStartSaver: root.startScreenSaver()
        onKeep: keeper.begin("")
    }

    Kept {
        id: keeper
        store: commandStoreItem
        describe: builtins.describe
        front: builtins.windowAddress
        onAsked: text => root.showQuery(text)
        onTold: text => root.say(text, true)
    }

    // A command changed (kept, renamed, deleted, or edited in the file): the rows follow, and the selection stays on its row.
    Connections {
        target: commandStoreItem

        function onChanged(): void {
            if (!root.open || root.clipboardView || root.naming || root.asking)
                return;
            root.fileHitsOnly = true;
            root.compute();
            root.fileHitsOnly = false;
        }
    }

    // While the person names the list of actions they keep, the field holds the name and the only row is what Return does.
    readonly property bool naming: keeper.naming !== null

    // While a part of the screen or a file is shown, the field asks about it, and the only row is that question.
    readonly property bool asking: about.holding || askingFile
    readonly property bool askingPicture: about.picture !== ""
    readonly property bool askingFile: fileAbout.holding
    // The results' group meanwhile. Translated before it is needed, as the field's names (SearchPanel.qml).
    readonly property var aboutTitles: ({file: qsTr("This File", "the results' group while the field asks about a file"), picture: qsTr("This Picture", "the results' group while the field asks about a part of the screen"),
        text: qsTr("This Text", "the results' group while the field asks about a text read on the screen")})

    // The field shows `text`, as if it had been typed there.
    function showQuery(text: string): void {
        query = text;
        closeDetails();
        clearStickyNotice();
        filter = "";
        closeActions();
        leaveChips();
        fileTimer.stop();
        fileHits = [];
        cancelFiles();
        compute();
        queryReset();
    }

    function cancelNaming(): void {
        keeper.cancel();
        showQuery("");
    }

    Why {
        id: why
        onShown: level => {
            root.dropQuestion();
            root.openDetail(level);
        }
        onChanged: patch => root.updateDetail(why.levelId, patch)
        model: root.localModel.model
        onAsked: text => root.putQuestion({text: text, quick: true}, why.levelId, text => why.wording(text), (how, text) => why.worded(how, text, root.endText(how, text === "")))
        onLeft: root.hide()
    }

    readonly property alias textCommands: texts
    readonly property alias screenText: about
    TextCommands {
        id: texts
        model: root.localModel.model
        place: root.localPlace
        onShown: level => {
            root.dropQuestion();
            root.openDetail(level);
        }
        onChanged: (id, patch) => root.updateDetail(id, patch)
        onAsked: request => root.putQuestion(request, texts.answerId, text => root.updateDetail(texts.answerId, {text: text, message: ""}), (why, text) => root.answerEnded(texts.answerId, why, text))
    }

    About {
        id: about
        model: root.localModel.model
        place: root.localPlace
        reader: root.localModel.reader
        readerPlace: root.placeWords.arg(reader)
        query: root.query
        title: texts.title
        onLeft: root.hide()
        onOpened: root.show("")
        onShown: level => {
            root.dropQuestion();
            root.openDetail(level);
            if (level.id === textId)
                root.compute();
        }
        onChanged: patch => root.updateDetail(textId, patch)
        onAsked: request => root.putQuestion(request, answerId, text => root.updateDetail(about.answerId, {text: text, message: ""}), (why, text) => {
            root.answerEnded(about.answerId, why, text);
            about.answered(why);
        })
        onTold: message => root.updateDetail(answerId, {message: message})
        onCommand: (what, to, text) => texts.ask(what, to, text)
    }

    readonly property alias fileText: fileAbout
    FileAbout {
        id: fileAbout
        model: root.localModel.model
        place: root.localPlace
        query: root.query
        title: texts.title
        onOpened: {
            root.showQuery("");
        }
        onShown: level => {
            root.dropQuestion();
            root.openDetail(level);
            if (level.id === textId)
                root.compute();
        }
        onChanged: (id, patch) => {
            root.updateDetail(id, patch);
            // A file that cannot be read is not asked about.
            if (failed)
                root.compute();
        }
        onAsked: request => root.putQuestion(request, answerId, text => root.updateDetail(fileAbout.answerId, {text: text, message: ""}), (why, text) => {
            root.answerEnded(fileAbout.answerId, why, text);
            fileAbout.answered(text);
        })
        onCommand: (what, to, text) => texts.ask(what, to, text)
        onWanted: path => root.activate(root.mkPath("file", path), false)
    }

    Say {
        id: saying
        model: root.localModel.model
        place: root.localPlace
        apps: root.appRecords
        pages: root.settingsPageList
        front: builtins.windowAddress
        describe: builtins.describe
        onShown: level => {
            root.dropQuestion();
            root.openDetail(level);
        }
        onChanged: patch => root.updateDetail(saying.levelId, patch)
        onAsked: request => root.putQuestion(request, saying.levelId, () => {}, (how, text, answer) => saying.answered(how, answer, root.endText(how, false)))
        onQuestion: text => root.askModel(text)
        onKeep: text => keeper.begin(text)
        onLeft: root.hide()
    }

    // Its level closed: nothing goes on being measured, and no text is kept.
    onDetailsChanged: {
        if (about.holding && !details.some(l => l.id === about.textId))
            about.forget();
        if (fileAbout.path !== "" && !details.some(l => l.id === fileAbout.textId))
            fileAbout.forget();
        if (saying.sentence !== "" && !details.some(l => l.id === saying.levelId))
            saying.forget();
        if (why.running && !details.some(l => l.id === why.levelId))
            why.stop();
        if (texts.current !== null && !details.some(l => l.id === texts.textId || l.id === texts.answerId))
            texts.forget();
    }

    Scripts {
        id: scripts
        showScripts: Settings.searchShowScripts
        folderSettings: Settings.searchScriptFolders
        open: root.open
        screenName: root.screenName
        // The approval gate and the runner (X7, X3) are not connected yet: the request is refused with a message, never silently.
        onRunRequested: root.scriptFailed(-1)
    }

    function mkApp(r: var): var {
        return {kind: "app", key: "app:" + r.app.id, title: r.app.name, subtitle: r.app.genericName !== "" ? r.app.genericName : qsTr("Application"),
            iconSource: "", appIcon: r.app.icon, entry: r.app.entry, appId: r.app.id};
    }

    function mkCommand(c: var): var {
        return {kind: "command", key: "cmd:" + c.id, title: c.title, subtitle: c.subtitle, glyph: c.glyph, command: c.id, window: c.window ?? "", actions: c.actions, stays: c.stays === true};
    }

    function mkSetting(h: var): var {
        return {kind: "setting", key: "setting:" + h.page.id, title: h.page.title, subtitle: qsTr("Settings"), glyph: h.page.icon, page: h.page.id};
    }

    // Where a text goes, in words, on every row that sends one.
    readonly property string placeWords: qsTr("On this computer, with %1", "where a question goes; %1 is a model's name")
    readonly property string localPlace: placeWords.arg(localModel.model)

    // The rows of a text command: on the text typed in the field, which the row shows, or on the copied one, which its view shows first.
    function mkText(t: var): var {
        const name = t.text === "" ? texts.copiedTitle(t.what, t.to) : texts.title(t.what, t.to !== "" ? t.to : texts.ownLanguage);
        return {kind: "text", key: "text", title: t.text === "" ? name : qsTr("%1: %2", "a command, then the text it is done to").arg(name).arg(t.text), subtitle: localPlace, glyph: texts.glyphs[t.what], what: t.what, to: t.to, text: t.text};
    }

    // The row that asks (ADR-0094): what is sent, word for word, and where it goes.
    function mkAsk(text: string): var {
        return {kind: "ask", key: "ask", title: text, subtitle: localPlace, glyph: "lightbulb"};
    }

    function mkPath(kind: string, path: string): var {
        return {kind: kind, key: kind + ":" + path, title: Files.baseName(path), subtitle: Files.tildePath(Files.dirName(path), filesRoot),
            iconSource: Quickshell.iconPath("text-x-generic", true), path: path, asks: fileAbout.reads(path)};
    }

    function compute(): void {
        if (clipboardView) {
            computeClip();
            return;
        }
        if (naming) {
            typedCommand = null;
            chips = [];
            groups = [{id: "keep", title: qsTr("New Command"), items: [keeper.row(query)]}];
            setResults(groups[0].items.map(it => Object.assign({groupId: "keep"}, it)), [{item: groups[0].items[0], itemIndex: 0, groupId: "keep"}]);
            selected = 0;
            return;
        }
        if (asking) {
            typedCommand = null;
            chips = [];
            const title = aboutTitles[askingFile ? "file" : askingPicture ? "picture" : "text"];
            groups = [{id: "about", title: title, items: [askingFile ? fileAbout.row() : about.row()]}];
            setResults(groups[0].items.map(it => Object.assign({groupId: "about"}, it)), [{item: groups[0].items[0], itemIndex: 0, groupId: "about"}]);
            selected = query.trim() === "" ? -1 : 0;
            return;
        }
        const q = query.trim();
        // Each kind of result only when Settings > Search shows it.
        const calc = showCalculator && q !== "" ? Calc.answer(q, Qt.locale()) : null;
        const unit = showConversions && q !== "" ? Units.answer(q, Qt.locale()) : null;
        const lq = Ranking.norm(q);

        let apps = showApps && q !== "" ? Ranking.rank(appRecords, q, usage, 8) : [];
        let cmds = showCommands && q !== "" ? Commands.match(commandRegistry, q) : [];
        // A value the query names ("volume 40") comes before every row that only shares its words.
        typedCommand = showCommands && q !== "" ? builtins.typed(q) : null;
        if (typedCommand !== null)
            cmds.unshift({cmd: typedCommand, score: Infinity});
        // A sentence that asks why the computer is slow: the diagnosis comes first, whatever its words are.
        const diagnosis = showCommands && WhyJs.asks(q) ? Commands.find(commandRegistry, "sys.why") : null;
        if (diagnosis !== null)
            cmds = [{cmd: diagnosis, score: Infinity}].concat(cmds.filter(c => c.cmd.id !== diagnosis.id));
        // A text command said in words: on the copied text ("summarize this") it is the best answer, on a typed one it is with Ask.
        const text = localModel.model !== "" ? Texts.typed(query) : null;
        const copied = showCommands && text !== null && text.text === "";
        if (copied)
            cmds = cmds.filter(c => c.cmd.id !== "text." + text.what);
        let pages = showSettings && q !== "" ? SettingsPages.match(settingsPageList, q) : [];
        // A command and a Settings page that read the same are one row, the command (the action wins; the page is one click
        // away in Settings). In French the page is "Écran verrouillé" and the command "Verrouiller l’écran": both stay.
        const commandTitles = new Set(cmds.map(c => Ranking.norm(c.cmd.title)));
        pages = pages.filter(p => !commandTitles.has(Ranking.norm(p.page.title)));
        const seen = {};
        otherResults = apps.length + cmds.length + pages.length > 0;
        let docs = [];
        for (const p of showDocuments ? fileHits : []) {
            seen[p] = true;
            docs.push(mkPath("file", p));
        }
        // An empty field shows no results (docs/specs/search.md, Implementation notes); documents (recent included) appear from
        // the first keystroke.
        let recents = [];
        for (const r of q === "" || !showRecents ? [] : recentList) {
            if (recents.length >= Tokens.searchRecentCount)
                break;
            if (seen[r.path])
                continue;
            if (Ranking.norm(Files.baseName(r.path)).indexOf(lq) >= 0)
                recents.push(mkPath("recent", r.path));
        }
        if (lq !== "")
            recents = recents.filter(r => docs.every(d => d.path !== r.path));

        // Best Result: best app or command, else a document. Never when an inline answer exists.
        let top = copied ? mkText(text) : null;
        if (top === null && q !== "" && !calc && !unit) {
            const appScore = apps.length > 0 ? apps[0].score : 0;
            const cmdScore = cmds.length > 0 ? cmds[0].score : 0;
            const pageScore = pages.length > 0 ? pages[0].score : 0;
            if (appScore > 0 && appScore >= cmdScore && appScore >= pageScore) {
                top = mkApp(apps[0]);
                apps = apps.slice(1);
            } else if (cmdScore > 0 && cmdScore >= pageScore) {
                top = mkCommand(cmds[0].cmd);
                cmds = cmds.slice(1);
            } else if (pageScore > 0) {
                top = mkSetting(pages[0]);
                pages = pages.slice(1);
            } else if (recents.length > 0) {
                top = recents[0];
                recents = recents.slice(1);
            } else if (docs.length > 0) {
                top = docs[0];
                docs = docs.slice(1);
            }
        }

        let g = [];
        if (calc)
            g.push({id: "calc", title: qsTr("Calculator"), items: [{kind: "calc", key: "calc", title: calc.text, subtitle: qsTr("%1 (Return copies the result)", "the typed expression, then a hint").arg(q), badge: "=", text: calc.text}]});
        if (unit)
            g.push({id: "units", title: qsTr("Conversion"), items: [{kind: "calc", key: "unit", title: unit.text, subtitle: qsTr("%1 (Return copies the result)", "the typed expression, then a hint").arg(q), badge: "↔", text: unit.text}]});
        if (top)
            // The best answer of every kind, first (its own word, not a borrowed one: cahier des charges section 6.6, R-4.8.5).
            g.push({id: "top", title: qsTr("Best Result"), items: [top]});
        if (apps.length > 0)
            g.push({id: "apps", title: qsTr("Applications"), items: apps.map(r => mkApp(r))});
        if (cmds.length > 0)
            g.push({id: "commands", title: qsTr("Commands"), items: cmds.map(c => mkCommand(c.cmd))});
        if (pages.length > 0)
            g.push({id: "settings", title: qsTr("Settings"), items: pages.map(h => mkSetting(h))});
        if (docs.length > 0)
            g.push({id: "files", title: qsTr("Documents"), items: docs});
        // After the files it found. Without a date or a phrase, only once there is one.
        if (finding && !calc && !unit && (find.sure ? findState !== "failed" : foundFiles.length > 0))
            g.push({id: "find", title: findWords.title, items: [mkFind()]});
        if (recents.length > 0)
            // The lexicon's word for recent items (R-4.8.5: Récents / Recents).
            g.push({id: "recent", title: qsTr("Recents"), items: recents});

        // Chips come from the unfiltered results; a chip that no longer has results is dropped with its filter.
        chips = Filters.chipsOf(g);
        if (zone === "chips" && (chips.length < 2 || query.trim() === ""))
            leaveChips();
        if (filter !== "" && chips.indexOf(filter) < 0)
            filter = "";
        g = Filters.apply(g, filter, filter !== "" ? chipLabels[filter] : "");

        // Say, then Ask, always last: a chip narrows to results, and a sentence is none.
        const asked = localModel.model !== "" && filter === "" ? Ask.question(query) : "";
        // What it sets are commands. A sentence that is a command already needs no model to become one.
        const said = showCommands && diagnosis === null && text === null ? saying.row(asked) : null;
        if (said !== null)
            g.push({id: "say", title: qsTr("Say", "the results' group whose row turns a sentence into actions"), items: [said]});
        if (asked !== "")
            g.push({id: "ask", title: qsTr("Ask", "the results' group whose row asks a model"), items: (text !== null && text.text !== "" ? [mkText(text)] : []).concat([mkAsk(asked)])});

        const flat = [];
        const rowList = [];
        let sel = -1;
        const prevKey = selected >= 0 && selected < items.length ? items[selected].key : "";
        for (const grp of g) {
            for (const it of grp.items) {
                // The filters' row was first only until a file is found: then the file is.
                if (prevKey !== "" && it.key === prevKey && fileHitsOnly && !(prevKey === "find" && selected === 0))
                    sel = flat.length;
                rowList.push({item: it, itemIndex: flat.length, groupId: grp.id});
                flat.push(Object.assign({groupId: grp.id}, it));
            }
        }
        groups = g;
        setResults(flat, rowList);
        // Say and Ask are never chosen for the person: Return right after typing opens a result, and sends nothing when there is none.
        selected = sel >= 0 ? sel : nothingFound ? -1 : 0;
        if (keyStartMs > 0)
            console.info("grassfield-shell: search keystroke->results", Date.now() - keyStartMs, "ms,", flat.length, "results");
    }

    // True while only async file results changed: keep the user's selection.
    property bool fileHitsOnly: false

    // ---- files (localsearch and plocate together, then the disk: ADR-0027, amendment 1) --

    property int fileSeq: 0
    property var liveSearches: []
    // What the running search has found so far, and whether the disk was not read to the end (its 2 s, or too many matches).
    property var filePaths: []
    property bool filesStopped: false

    Timer {
        id: fileTimer
        // Reading what files hold is work: only once the sentence is written.
        interval: root.find !== null && root.find.holds !== "" ? 600 : 100
        onTriggered: root.startFiles()
    }

    Component {
        id: searchProc

        Process {
            id: proc
            // "localsearch" or "plocate": asked at the same time.
            property int seq: 0
            property string term: ""
            property string stage: "localsearch"
            stdout: StdioCollector {
                onStreamFinished: root.filesFinished(proc, text)
            }
        }
    }

    // The disk (find): what an index does not know yet or skips. Read line by line, so that a common word is stopped at
    // Files.DISK_LINES instead of filling the shell's memory.
    Component {
        id: diskProc

        Process {
            id: disk
            property int seq: 0
            property string term: ""
            property string stage: "disk"
            property var lines: []
            stdout: SplitParser {
                onRead: line => {
                    if (disk.lines.length < Files.DISK_LINES && disk.lines.push(line) === Files.DISK_LINES)
                        disk.running = false;
                }
            }
            onExited: code => {
                if (disk.seq === root.fileSeq)
                    root.filesStopped = code === Files.TIMED_OUT || disk.lines.length >= Files.DISK_LINES;
                root.filesFinished(disk, disk.lines.join("\n"));
            }
        }
    }

    function spawnSearch(seq: int, term: string, stage: string): void {
        const argv = stage === "localsearch"
            ? ["timeout", "2", "localsearch", "search", "-f", "-l", String(Ranking.FILE_CANDIDATES), "--", term]
            : stage === "plocate" ? ["timeout", "2", "plocate", "-i", "-b", "-l", String(Files.DISK_LINES)].concat(plocateDb !== "" ? ["-d", plocateDb] : [], ["--", term])
            : Files.diskArgv(term, filesRoot);
        const p = (stage === "disk" ? diskProc : searchProc).createObject(root, {seq: seq, term: term, stage: stage, command: argv}) as Process;
        // Reassigned, not pushed: a mutated array does not notify, and filesPending must see the search start.
        liveSearches = liveSearches.concat([p]);
        p.running = true;
    }

    function startFiles(): void {
        const term = query.trim();
        if (!showDocuments || term.length < 2 || term.startsWith("-"))
            return;
        fileSeq++;
        filePaths = [];
        filesStopped = false;
        spawnSearch(fileSeq, term, "localsearch");
        spawnSearch(fileSeq, term, "plocate");
        startFind();
    }

    function cancelFiles(): void {
        fileSeq++;
        for (const p of liveSearches) {
            if (p && p.running)
                p.running = false;
        }
        liveSearches = [];
        findTimer.stop();
        foundFiles = [];
        findLacks = [];
        findState = "";
    }

    // ---- find: a sentence about a file (docs/specs/search.md "Find") -----------------------

    // What the query says of a file (Find.read), null for none; the files found, and the search: "" (not started), "searching", "done", "failed".
    property var find: null
    property var foundFiles: []
    property string findState: ""
    property var findLacks: []
    // An app, a command or a page may have the very words of a sentence without a date ("video editor").
    property bool otherResults: false
    readonly property bool finding: find !== null && (find.sure || !otherResults)
    // Files, whose search it is: the development build in a dev session (GRASSFIELD_FILES_CMD), none without one.
    property var filesCommand: Mode.dev ? Mode.devValue("FILES_CMD").split(" ").filter(w => w !== "") : ["grassfield-files"]

    // Texts in a binding, not in the functions that use them: there they stay in English.
    readonly property var findWords: ({
            holds: qsTr("contains “%1”", "what a file holds, among the filters of a search"),
            kinds: {
                pdf: qsTr("PDF"),
                image: qsTr("Images"),
                movie: qsTr("Movies"),
                music: qsTr("Music"),
                spreadsheet: qsTr("Spreadsheets"),
                presentation: qsTr("Presentations"),
                archive: qsTr("Archives"),
                folder: qsTr("Folders"),
                document: qsTr("Text documents", "a kind of file, among the filters of a search")
            },
            modified: qsTr("Modified %1", "a file; %1 is a date in words: yesterday, last week, in June 2026, since 3 June 2026"),
            opened: qsTr("Opened %1", "a file; %1 is a date in words: yesterday, last week, in June 2026, since 3 June 2026"),
            created: qsTr("Created %1", "a file; %1 is a date in words: yesterday, last week, in June 2026, since 3 June 2026"),
            today: qsTr("today", "after Modified, Opened or Created"),
            yesterday: qsTr("yesterday", "after Modified, Opened or Created"),
            thisWeek: qsTr("this week", "after Modified, Opened or Created"),
            thisMonth: qsTr("this month", "after Modified, Opened or Created"),
            thisYear: qsTr("this year", "after Modified, Opened or Created"),
            lastWeek: qsTr("last week", "after Modified, Opened or Created"),
            lastMonth: qsTr("last month", "after Modified, Opened or Created"),
            lastYear: qsTr("last year", "after Modified, Opened or Created"),
            day: qsTr("on %1", "after Modified, Opened or Created; %1 is a day: 3 June 2026"),
            "in": qsTr("in %1", "after Modified, Opened or Created; %1 is a month or a year: June 2026, 2026"),
            since: qsTr("since %1", "after Modified, Opened or Created; %1 is a day: 3 June 2026"),
            before: qsTr("before %1", "after Modified, Opened or Created; %1 is a day: 3 June 2026"),
            after: qsTr("after %1", "after Modified, Opened or Created; %1 is a day: 3 June 2026"),
            range: qsTr("from %1 to %2", "after Modified, Opened or Created; two days: 3 June 2026"),
            searching: qsTr("Searching…"),
            found: qsTr("Show in Files, where each filter can be changed"),
            none: qsTr("No file found. Show in Files to change the filters"),
            stopped: qsTr("Stopped before the end. Show in Files to search in one folder"),
            contents: qsTr("What files hold can’t be read here. Show in Files to change the filters"),
            title: qsTr("Search in Files")
        })

    Component {
        id: findProc

        Process {
            id: finder
            property int seq: 0
            property string stage: "find"
            property int lines: 0
            // A program that cannot start ends without having started, and says no exit.
            property bool didStart: false
            onStarted: didStart = true
            onRunningChanged: {
                if (!running && !didStart)
                    root.findEnded(finder, -1);
            }
            stdout: SplitParser {
                onRead: line => {
                    if (finder.seq === root.fileSeq && ++finder.lines <= Find.MAX_LINES)
                        root.findLine(Find.line(line));
                }
            }
            onExited: code => root.findEnded(finder, code)
        }
    }

    // Lines come one by one, by the hundred: the rows follow a few times a second.
    Timer {
        id: findTimer
        interval: 100
        onTriggered: root.mergeFiles()
    }

    function startFind(): void {
        foundFiles = [];
        findLacks = [];
        findState = "";
        if (!finding)
            return;
        const p = findProc.createObject(root, {seq: fileSeq, command: filesCommand.concat(["--search", Find.location(find)]), environment: Apps.openEnvironment()}) as Process;
        liveSearches = liveSearches.concat([p]);
        findState = "searching";
        p.running = true;
    }

    function findLine(said: var): void {
        if (said === null)
            return;
        if (said.lacks !== undefined) {
            findLacks = said.lacks;
            findState = "done";
            return;
        }
        const path = Files.homePath(said.path, filesRoot);
        if (path === "")
            return;
        foundFiles.push({path: path, when: said.when});
        if (!findTimer.running)
            findTimer.start();
    }

    function findEnded(proc: var, code: int): void {
        liveSearches = liveSearches.filter(p => p !== proc);
        proc.destroy(200);
        if (proc.seq !== fileSeq)
            return;
        if (findState !== "done")
            findState = "failed";
        findTimer.stop();
        mergeFiles();
    }

    // The files whose name holds the query as it is written, then those of the sentence.
    function mergeFiles(): void {
        const ctx = {home: filesRoot, xdgDirs: xdgDirs, usage: usage, now: Date.now()};
        const literal = Ranking.rankFiles(filePaths, query.trim(), ctx, Tokens.searchMaxFiles);
        const found = find !== null && foundFiles.length > 0 ? Find.order(foundFiles, find, ctx, Tokens.searchMaxFiles) : [];
        fileHits = literal.concat(found.filter(p => literal.indexOf(p) < 0)).slice(0, Tokens.searchMaxFiles);
        fileHitsOnly = true;
        compute();
        fileHitsOnly = false;
    }

    // The filters in words, and what Return does: Files with the same search, where each one is a row to change.
    function mkFind(): var {
        const locale = Qt.locale();
        const told = findState !== "done" ? findWords.searching : findLacks.indexOf("contents") >= 0 ? findWords.contents : foundFiles.length > 0 ? findWords.found
            : findLacks.indexOf("items") >= 0 ? findWords.stopped : findWords.none;
        return {kind: "find", key: "find", title: Find.describe(find, findWords, d => locale.toString(d, "d MMMM yyyy"), d => locale.toString(d, "MMMM yyyy")), subtitle: told, glyph: "search",
            location: Find.location(find)};
    }

    function filesFinished(proc: var, text: string): void {
        liveSearches = liveSearches.filter(p => p !== proc);
        proc.destroy(200);
        if (proc.seq !== fileSeq)
            return;
        // More candidates than are shown: the ranking (junk names, generated folders, depth, XDG folders, usage) keeps the best.
        const limit = Ranking.FILE_CANDIDATES;
        const paths = proc.stage === "localsearch" ? Files.parseLocalsearch(text, filesRoot, limit) : Files.parsePlocate(text, proc.term, filesRoot, limit);
        // Both indexes have answered: the disk completes them, whatever they said.
        if (proc.stage !== "disk" && liveSearches.every(p => p.seq !== proc.seq || p.stage === "find"))
            spawnSearch(proc.seq, proc.term, "disk");
        const more = paths.filter(p => filePaths.indexOf(p) < 0);
        if (more.length === 0)
            return;
        filePaths = filePaths.concat(more);
        const t0 = Date.now();
        mergeFiles();
        console.info("grassfield-shell: search files via", proc.stage, paths.length, "results, merge", Date.now() - t0, "ms");
    }

    // ---- activation ----------------------------------------------------------------------

    function activate(item: var, reveal: bool): void {
        if (!item)
            return;
        switch (item.kind) {
        case "app":
            bumpUsage(item.appId);
            hide();
            Apps.launch(item.entry);
            return;
        case "calc":
            hide();
            // wl-copy stays running to serve the copied text: in a scope of its own (a real session) it outlives a restart of
            // the shell, which stops every process left in the shell's unit (the stability audit of 2026-11-30, G5).
            Quickshell.execDetached(Apps.helperScoped(["wl-copy", "--", item.text], "Grassfield Search copy"));
            return;
        case "command":
            // A script command stays open: nothing runs until the runner is connected (X7), and Search says why under the rows.
            // The diagnosis and the text commands answer here.
            if (isScript(item.command) || item.command === "sys.why" || item.command.startsWith("text.")) {
                runCommand(item.command);
                return;
            }
            if (item.stays) {
                runCommand(item.command);
                return;
            }
            // All of a kept list can run, or none of it does: Search says what is missing.
            const missing = keeper.obstacle(item.command);
            if (missing !== "") {
                say(missing, true);
                return;
            }
            // The window the row is about comes forward, not the one Search opened over.
            if (item.window !== "")
                FocusReturn.choose(item.window);
            hide();
            runCommand(item.command);
            return;
        case "setting":
            hide();
            if (SettingsPages.known(item.page))
                SettingsApp.openSection(item.page);
            return;
        case "file":
        case "recent":
            // The file ranking's usage boost (Ranking.rankFiles: "file:" + path, decayed like the apps').
            bumpUsage("file:" + item.path);
            hide();
            if (reveal)
                Apps.openDetached(["gio", "open", Files.dirName(item.path)]);
            else
                Apps.openDetached(["xdg-open", item.path]);
            return;
        case "keep":
            const name = keeper.save(query);
            if (name !== "") {
                showQuery(name);
                say(qsTr("Kept. Type its name here to run it again"), true);
            }
            return;
        case "find":
            hide();
            Apps.whenScopeKnown(() => Quickshell.execDetached({
                    "command": Apps.scoped(root.filesCommand.concat([item.location])),
                    "environment": Apps.launchEnvironment()
                }));
            return;
        case "clip":
            clipPaste(item, false);
            return;
        case "say":
            saying.start(item.title);
            return;
        case "about":
            if (askingFile)
                fileAbout.action("ask");
            else
                about.action("ask");
            return;
        case "ask":
            askModel(item.title);
            return;
        case "text":
            if (item.text === "")
                texts.open(item.what, item.to);
            else
                texts.ask(item.what, item.to, item.text);
            return;
        }
    }

    function activateSelected(reveal: bool): void {
        if (selected >= 0 && selected < items.length)
            activate(items[selected], reveal);
    }

    function isScript(id: string): bool {
        const e = Commands.find(commandRegistry, id);
        return !!e && e.kind === "script";
    }

    // A short message under the rows (the clipboard notice's place and timing).
    function say(text: string, sticky: bool): void {
        clipNotice = text;
        noticeSticky = sticky;
        if (sticky)
            noticeTimer.stop();
        else
            noticeTimer.restart();
    }

    // Ends a sticky notice (a timed one keeps its own timer).
    function clearStickyNotice(): void {
        if (!noticeSticky)
            return;
        clipNotice = "";
        noticeSticky = false;
    }

    // A sticky notice stays until the query changes or Search closes (the reason a script did not run needs time to read).
    property bool noticeSticky: false

    // How a script run that ended with `code` is told (the runner's own refusals, exit 70 and 71, included).
    function scriptFailed(code: int): void {
        say(ScriptsJs.failureText(code, {
            notRun: qsTr("This script can't run: the script runner isn't connected"),
            refused: qsTr("This script was refused by the runner"),
            noSandbox: qsTr("This script can't run: its sandbox isn't installed"),
            failed: qsTr("The script failed (code %1)")
        }), true);
    }

    // The command made for the query itself (BuiltinCommands.qml `typed`), null for none: not in the registry.
    property var typedCommand: null

    function runCommand(id: string): void {
        if (typedCommand !== null && typedCommand.id === id)
            typedCommand.run([], "row");
        else
            Commands.run(commandRegistry, id, [], "row");
    }

    // Click on a chip: select it, or clear the filter when it is the selected one.
    function leaveChips(): void {
        zone = "field";
        chipIndex = -1;
    }

    // A key of the field's handler while the chips hold the keyboard reach. Returns whether the key was consumed.
    function chipKey(action: string): bool {
        const r = Filters.chipKey(zone, chipIndex, chips.length, action);
        zone = r.zone;
        chipIndex = r.index;
        if (r.toggle && chipIndex >= 0 && chipIndex < chips.length)
            toggleFilter(chips[chipIndex]);
        return r.handled;
    }

    function toggleFilter(id: string): void {
        filter = filter === id ? "" : id;
        compute();
    }

    function move(delta: int): void {
        if (items.length === 0)
            return;
        selected = (selected + delta + items.length) % items.length;
    }

    // Page Down / Page Up, Ctrl+Down / Ctrl+Up: first item of the next / previous group (wrapping).
    function moveGroup(delta: int): void {
        if (items.length === 0 || groups.length === 0)
            return;
        const current = selected >= 0 ? items[selected].groupId : groups[0].id;
        let gi = groups.findIndex(g => g.id === current);
        gi = (gi + delta + groups.length) % groups.length;
        const target = groups[gi].id;
        const idx = items.findIndex(it => it.groupId === target);
        // The list scrolls to the group's start (SearchPanel reads and clears this when the selection changes).
        groupJump = idx !== selected;
        selected = idx;
    }

    // The panel says whether the footer notice had to be cut (more than two lines); shown in the dev status.
    property bool noticeTruncated: false
    // The panel says whether the footer notice is really drawn (visible, opaque, inside the panel); dev status only.
    property bool noticeShown: false
    // {x, y, w, h} of the painted notice text in the window (logical px) while it is drawn, else null; dev status only.
    property var noticeRect: null

    // Set by moveGroup for the selection change it makes; the list reads it and clears it.
    property bool groupJump: false

    // Shift+Tab: the focus ring goes to the last filter chip (reverse order) (search.md F2c). Returns whether there are chips to reach.
    function enterChips(): bool {
        if (!chipsShown)
            return false;
        zone = "chips";
        chipIndex = chips.length - 1;
        return true;
    }

    // ---- the Actions panel (P3b) ----------------------------------------------------------

    // The words the actions are named with (translated here so that lupdate finds them; Actions.js orders them).
    readonly property var actionWords: ({open: qsTr("Open"), run: qsTr("Run"), copy: qsTr("Copy"), reveal: qsTr("Show in Files"), ask: qsTr("Ask About This File…"),
        // The shortcut texts, with their key names translated like every menu shortcut (MenuShortcut draws the symbols in the Mac style).
        keyReturn: qsTr("Return"), keyCtrlReturn: qsTr("Ctrl+Return")})

    // Tab: the Actions of the selected row. Returns whether the row has any (the Clipboard view keeps its own menu).
    function openActions(): bool {
        if (clipboardView || selected < 0 || selected >= items.length)
            return false;
        const list = Actions.forItem(items[selected], actionWords);
        if (list.length === 0)
            return false;
        leaveChips();
        actionsItem = items[selected];
        actionList = list;
        actionsOpen = true;
        return true;
    }

    function closeActions(): void {
        actionsOpen = false;
        actionsItem = null;
        actionList = [];
    }

    // The user chose an action of the open panel: it runs on the row it was opened on.
    function runAction(id: string): void {
        const a = Actions.find(actionList, id);
        const item = actionsItem;
        closeActions();
        if (!a || a.enabled === false || !item)
            return;
        if (id.startsWith("x:")) {
            // An entry's own action goes through the registry's gate (availability), like Run.
            if (a.stays !== true)
                hide();
            Commands.runAction(commandRegistry, item.command, id.slice(2), "row");
        } else if (id === "reveal") {
            activate(item, true);
        } else if (id === "ask") {
            fileAbout.choose(item.path, query);
        } else {
            activate(item, false);
        }
    }

    // ---- the detail view (P11) ------------------------------------------------------------

    // Shows a level (Details.js) beside the results. Refused, and says so, while Search is closed or shows the clipboard, whose
    // preview stands in the same place. Whoever opened it fills it with updateDetail.
    function openDetail(level: var): bool {
        if (!open || clipboardView)
            return false;
        const next = Details.push(details, level);
        if (next === details)
            return false;
        closeActions();
        leaveChips();
        showDetails(next);
        return true;
    }

    // Changes the open level `id`; nothing happens once it closed.
    function updateDetail(id: string, patch: var): void {
        details = Details.update(details, id, patch);
        if (detail !== null && detailAction >= detail.actions.length)
            ringDetail(-1);
    }

    // Esc, Backspace in the empty field: one level back.
    function leaveDetail(): void {
        // Esc over the text of the screen: the question that is typed goes first, then Search. Over a file: then back to where it was found.
        if (asking && details.length === 1 && query !== "") {
            showQuestion("");
            return;
        }
        if (about.holding && details.length === 1) {
            hide();
            return;
        }
        const from = details.length === 1 ? fileAbout.from : "";
        showDetails(Details.pop(details));
        if (from !== "")
            showQuestion(from);
    }

    function showQuestion(text: string): void {
        setQuery(text);
        queryReset();
    }

    function closeDetails(): void {
        if (details.length > 0)
            showDetails([]);
    }

    function showDetails(next: var): void {
        ringDetail(-1);
        detailCopied = false;
        if (question !== null && !next.some(l => l.id === question.level))
            dropQuestion();
        if (!next.some(l => l.id === "ask"))
            askedText = "";
        details = next;
    }

    // The keyboard ring on the button `index` of the detail view, or back in the field (-1).
    function ringDetail(index: int): void {
        detailAction = index;
        if (index >= 0)
            zone = "detail";
        else if (zone === "detail")
            zone = "field";
    }

    // A button of the detail view, by its pointer or its keys. An action the level does not show does nothing.
    function runDetailAction(id: string): void {
        if (detail === null || !detail.actions.some(a => a.id === id))
            return;
        switch (id) {
        case "copy":
            copyDetail(false);
            return;
        case "paste":
            copyDetail(true);
            return;
        case "stop":
            if (question !== null)
                question.handle.stop();
            return;
        }
        if (detail.id === why.levelId)
            why.action(id);
        else if (detail.id === texts.textId || detail.id === texts.answerId)
            texts.action(id);
        else if (detail.id === about.textId || detail.id === about.answerId)
            about.action(id);
        else if (detail.id === fileAbout.textId || detail.id === fileAbout.answerId)
            fileAbout.action(id);
        else if (detail.id === saying.levelId)
            saying.action(id);
        else if (id === "again")
            askModel(askedText);
    }

    // Copies the text and keeps the view open, as the Clipboard view's Copy does (CB-8); `paste`: then closes Search and pastes it into
    // the window it opened over. The text goes to wl-copy on its standard
    // input: it may be long, and the arguments of a process can be read by others. In a scope of its own, as for the calculator.
    function copyDetail(paste: bool): void {
        if (detail === null || detail.text === "" || detailCopy.running)
            return;
        detailCopy.level = detail.id;
        detailCopy.paste = paste;
        detailCopy.pending = detail.text;
        detailCopy.command = Apps.helperScoped(["wl-copy", "--type", "text/plain;charset=utf-8"], "Grassfield Search copy");
        detailCopy.stdinEnabled = true;
        detailCopy.running = true;
    }

    Process {
        id: detailCopy

        property string level: ""
        property string pending: ""
        property bool paste: false

        onStarted: {
            write(pending);
            pending = "";
            stdinEnabled = false; // the end of the text: wl-copy takes the clipboard, then serves it from the background
        }
        onExited: exitCode => {
            pending = "";
            if (root.detail === null || root.detail.id !== level)
                return;
            if (exitCode === 0) {
                root.detailCopied = true;
                detailCopiedTimer.restart();
                if (paste && root.open)
                    Clipboard.pasteCopiedText();
            } else {
                root.updateDetail(level, {message: qsTr("The text could not be copied")});
            }
        }
    }

    Timer {
        id: detailCopiedTimer
        interval: Tokens.searchClipCopiedMs
        onTriggered: root.detailCopied = false
    }

    // ---- Ask (ADR-0094) --------------------------------------------------------------------

    // The person's own Ollama. The Ask row follows it: found a moment after Search opened, it joins the results.
    readonly property LocalModel localModel: LocalModel {
        // Once everything that names the model has followed it: the rows' words and the text commands.
        onModelChanged: Qt.callLater(root.modelChanged)
    }

    function modelChanged(): void {
        if (!open || clipboardView)
            return;
        fileHitsOnly = true; // the selection stays where it is
        compute();
        fileHitsOnly = false;
    }

    // The question being answered: {handle, answer, level (the view it writes in), shown(text), ended(why, text, answer)}, null when none is. A new question, its view closed, Search closed and the lock
    // each end it, and nothing it still sends is read.
    property var question: null
    // The text of the last one, for Try Again (the view's title is shortened).
    property string askedText: ""

    function dropQuestion(): void {
        const q = question;
        question = null;
        askPaint.stop();
        if (q !== null && q.handle !== null)
            q.handle.stop();
    }

    // Shows the view of a question of the person's and puts it to the model. Only from the Ask row and from Try Again, each showing the text.
    function askModel(text: string): void {
        if (localModel.model === "" || SessionState.refuses("search"))
            return;
        dropQuestion();
        if (!openDetail({
            id: "ask",
            title: text,
            subtitle: mkAsk(text).subtitle,
            state: "waiting",
            message: qsTr("Waiting for an answer…"),
            actions: [{id: "stop", text: qsTr("Stop")}]
        }))
            return;
        askedText = text;
        putQuestion({text: text}, "ask", text => root.updateDetail("ask", {text: text, message: ""}), (why, text) => root.answerEnded("ask", why, text));
    }

    // Puts `request` ({text, quick, room}, LocalModel.js) to the model of this computer; its answer goes to the open level `level`: `shown` as it
    // comes, `ended` once, with how it ended (`endText` says it), the text as it is read and the answer as it came.
    function putQuestion(request: var, level: string, shown: var, ended: var): void {
        const q = {handle: null, answer: "", level: level, shown: shown, ended: ended};
        dropQuestion();
        question = q;
        const handle = localModel.ask(request, {
            piece: piece => {
                if (root.question !== q)
                    return;
                q.answer += piece;
                if (q.answer.length > Details.MAX_TEXT)
                    root.questionEnded("long");
                else if (!askPaint.running)
                    askPaint.start();
            },
            end: why => {
                if (root.question === q)
                    root.questionEnded(why);
            }
        });
        // It may have ended at once (Ollama gone since the row was drawn).
        if (question === q)
            q.handle = handle;
    }

    // The words of the answer come one by one: they are drawn a few times a second, not each time.
    Timer {
        id: askPaint
        interval: Tokens.motionFast
        onTriggered: {
            const text = root.question !== null ? Ask.shown(root.question.answer, true) : "";
            if (text !== "")
                root.question.shown(text);
        }
    }

    // The answer ended, `why` as LocalModel.js says it, or "long" (more than the view holds).
    function questionEnded(why: string): void {
        const answer = question.answer;
        const ended = question.ended;
        dropQuestion();
        ended(why, Ask.shown(answer), answer);
    }

    // How an answer ended, in words, "" when there is nothing to say.
    function endText(why: string, empty: bool): string {
        const told = {
            done: empty ? qsTr("The model gave no answer") : "",
            stopped: qsTr("Stopped"),
            long: qsTr("The answer is too long: this is its start"),
            absent: qsTr("Ollama isn’t running on this computer any more"),
            model: qsTr("This model isn’t installed any more"),
            room: qsTr("This is too long for this model"),
            memory: qsTr("There isn’t enough free memory for this model"),
            silent: qsTr("The model stopped answering"),
            cut: qsTr("The answer was interrupted")
        };
        return told[why] ?? qsTr("The model could not answer");
    }

    // The answer of the level `level` ended. What came is kept, whatever the end.
    function answerEnded(level: string, why: string, text: string): void {
        const actions = [];
        if (text !== "") {
            actions.push({id: "copy", text: qsTr("Copy")});
            if (Clipboard.pasteReady)
                actions.push({id: "paste", text: qsTr("Paste")});
        }
        if (text === "" || why !== "done" && why !== "long")
            actions.push({id: "again", text: qsTr("Try Again")});
        updateDetail(level, {
            text: text,
            state: why === "done" && text !== "" || why === "stopped" || why === "long" ? "done" : "failed",
            message: endText(why, text === ""),
            actions: actions
        });
    }

    // ---- the Clipboard view (ADR-0034) ----------------------------------------------------

    // Super+Ctrl+V: Search opens in the Clipboard view, or closes when that view is shown (CB-5). Opening goes through show()
    // (refused while locked, GF-116); while another program holds the session locked (the helper's notifier), nothing opens.
    function toggleClipboard(): void {
        if (open && clipboardView) {
            hide();
            return;
        }
        if (Clipboard.locked)
            return;
        if (!open)
            show("");
        if (open)
            enterClipboard();
    }

    // ⌘4, the Clipboard button and Super+Ctrl+V. Never while either lock source says locked (PV-9).
    function enterClipboard(): void {
        if (!open || SessionState.refuses("search") || Clipboard.locked)
            return;
        fileTimer.stop();
        cancelFiles();
        fileHits = [];
        leaveChips();
        closeDetails();
        filter = "";
        clearStickyNotice();
        keeper.cancel();
        view = "clipboard";
        query = "";
        clipMatch = null;
        clipSelectAfter = -1;
        selected = -1;
        compute();
        queryReset();
    }

    // Backspace in the empty field, and "Not Now": back to the results.
    function leaveClipboard(): void {
        closePreview();
        clipNotice = "";
        noticeSticky = false;
        view = "";
        zone = "field";
        query = "";
        compute();
        queryReset();
    }

    function setClipQuery(text: string): void {
        query = text;
        const q = text.trim();
        if (q === "") {
            clipMatch = null;
            compute();
            return;
        }
        // The helper searches the full text (it never leaves it); the rows follow its answer, stale answers are ignored.
        clipSeq++;
        Clipboard.search(clipSeq, q);
    }

    function computeClip(): void {
        const prevKey = selected >= 0 && selected < items.length ? items[selected].key : "";
        const list = ClipView.visible(Clipboard.items, query.trim() === "" ? null : clipMatch);
        const flat = list.map(it => ({
                    kind: "clip",
                    key: "clip:" + it.id,
                    groupId: "clip",
                    title: it.title,
                    subtitle: "",
                    clip: it
                }));
        let sel = flat.findIndex(it => it.key === prevKey);
        if (sel < 0 && clipSelectAfter >= 0 && flat.length > 0)
            sel = Math.min(clipSelectAfter, flat.length - 1);
        clipSelectAfter = -1;
        chips = [];
        groups = flat.length > 0 ? [{id: "clip", title: qsTr("Clipboard"), items: flat}] : [];
        setResults(flat, flat.map((it, i) => ({item: it, itemIndex: i, groupId: "clip"})));
        selected = flat.length === 0 ? -1 : (sel >= 0 ? sel : 0);
    }

    function selectedClip(): var {
        return clipboardView && selected >= 0 && selected < items.length ? items[selected] : null;
    }

    // Return, Enter, a click, the menu's Paste: copies the item and pastes it into the window Search opened over (Q9, CB-8);
    // `plain` (Shift+Return, Paste as Plain Text) offers its plain text only.
    function clipPaste(item: var, plain: bool): void {
        if (!item || !item.clip)
            return;
        Clipboard.paste(item.clip.id, plain && ClipView.hasPlainVariant(item.clip));
    }

    // The copy button, Ctrl+C, the menu's Copy: copies only; Search stays open and the row says "Copied" once the helper owns
    // the item (CB-8, docs/specs/clipboard.md), or the view says it could not be copied.
    function clipCopy(item: var): void {
        if (!item || !item.clip)
            return;
        Clipboard.copyItem(item.clip.id);
    }

    function clipTogglePin(item: var): void {
        if (!item || !item.clip)
            return;
        if (item.clip.pinned)
            Clipboard.unpin(item.clip.id);
        else
            Clipboard.pin(item.clip.id);
    }

    // The menu's Delete Item, Ctrl+Backspace: the next row takes the selection (CB-9).
    function clipDelete(item: var): void {
        if (!item || !item.clip)
            return;
        const index = items.findIndex(it => it.key === item.key);
        clipSelectAfter = ClipView.selectionAfterRemove(items.length, index);
        if (clipPreview && clipPreview.id === item.clip.id)
            closePreview();
        Clipboard.remove(item.clip.id);
    }

    // Space (empty field), Ctrl+Y: the preview panel shows the selected item, and follows the selection (CB-11).
    function clipTogglePreview(): void {
        if (clipPreview) {
            closePreview();
            return;
        }
        previewItem(selectedClip());
    }

    function previewItem(item: var): void {
        if (clipPreview)
            Clipboard.dropPreview(clipPreview.id);
        if (!item || !item.clip) {
            clipPreview = null;
            return;
        }
        clipPreview = item.clip;
        clipPreviewPath = "";
        clipPreviewText = "";
        clipPreviewReady = false;
        Clipboard.preview(item.clip.id);
    }

    function closePreview(): void {
        if (!clipPreview)
            return;
        Clipboard.dropPreview(clipPreview.id);
        clipPreview = null;
        clipPreviewPath = "";
        clipPreviewText = "";
        clipPreviewReady = false;
    }

    onSelectedChanged: {
        if (clipPreview) {
            const item = selectedClip();
            if (!item)
                closePreview();
            else if (item.clip.id !== clipPreview.id)
                previewItem(item);
        }
    }

    // The More menu's Clear History…: always asked first, as Settings asks (owner decision Q-37; docs/specs/clipboard.md CB-10).
    // The shell's confirmation (docs/specs/system-dialogs.md section 3): Clear is destructive, Cancel is the default and takes
    // Return and Esc. Search closes for it, as for Restart (the dialog takes the keyboard); confirmed, every unpinned item goes
    // (Power.run "clearclipboard" -> Clipboard.clearHistory), pinned items stay.
    function clipClearHistory(): void {
        hide();
        Popups.confirm(qsTranslate("Search", "Clear your clipboard history?"), qsTranslate("Search", "The items you copied are deleted from Search. Pinned items stay."), qsTranslate("Search", "Clear"), "clearclipboard", {}, true, screenName);
    }

    // The More menu's Settings…: Settings > Search.
    function clipOpenSettings(): void {
        hide();
        SettingsApp.openSection("search");
    }

    // The first-use prompt (CB-6): "Allow" turns the history on (recording starts with the next copy), "Not Now" leaves it off.
    function clipAllow(): void {
        zone = "field";
        Settings.setClipboardEnabled(true);
    }

    function clipNotNow(): void {
        zone = "field";
        leaveClipboard();
    }

    Timer {
        id: copiedTimer
        interval: Tokens.searchClipCopiedMs
        onTriggered: root.clipCopiedKey = ""
    }

    Timer {
        id: noticeTimer
        interval: 2 * Tokens.searchClipCopiedMs
        onTriggered: root.clipNotice = ""
    }

    Connections {
        target: Clipboard

        function onItemsChanged(): void {
            if (root.open && root.clipboardView)
                root.compute();
        }

        function onSearched(seq: int, ids: var): void {
            if (seq !== root.clipSeq || !root.clipboardView)
                return;
            root.clipMatch = ids;
            root.compute();
        }

        function onCopyConfirmed(id: string): void {
            if (!root.open || !root.clipboardView)
                return;
            root.clipCopiedKey = "clip:" + id;
            copiedTimer.restart();
        }

        // The helper could not take the clipboard (locked by another program, the item gone, no answer): nothing was copied or
        // pasted, and Search stays open to say so (ADR-0034 Q23).
        function onCopyRefused(): void {
            if (!root.open || !root.clipboardView)
                return;
            root.clipNotice = qsTr("The item could not be copied");
            noticeTimer.restart();
        }

        // The two pin notices speak with one voice, the copy notice's (UI audit 2026-12-09, 10.4).
        function onPinFull(id: string): void {
            root.clipNotice = qsTr("The item could not be pinned: pinned items are full");
            noticeTimer.restart();
        }

        function onPinFailed(id: string): void {
            root.clipNotice = qsTr("The item could not be pinned");
            noticeTimer.restart();
        }

        function onPreviewReady(id: string, path: string, text: string): void {
            if (!root.clipPreview || root.clipPreview.id !== id)
                return;
            root.clipPreviewPath = path;
            root.clipPreviewText = text;
            root.clipPreviewReady = true;
        }

        // The helper owns the chosen item: Search closes and the keyboard goes back to the window the paste goes to.
        function onPasteCopied(): void {
            if (root.open)
                root.hide();
        }

        // Either lock source (this shell's lock or another program's, the helper's notifier): Search closes and drops what was
        // typed, as below (PV-9). This handler may run before SessionState's, which then finds Search closed.
        function onLockedChanged(): void {
            if (Clipboard.locked && root.open)
                root.closeForLock();
        }
    }

    // ---- usage boost persistence (0600, like the notification history) -------------------

    function bumpUsage(id: string): void {
        Ranking.bumpUsage(usage, id, Date.now());
        if (usageFile.path !== "")
            usageFile.setText(Ranking.serializeUsage(usage));
    }

    Process {
        id: prepare
        command: ["sh", "-c", "umask 077; mkdir -p -m 700 \"$1\"; chmod 700 \"$1\"; [ -e \"$2\" ] || install -m 600 /dev/null \"$2\"; chmod 600 \"$2\"", "sh", root.stateDir, root.usagePath]
        onRunningChanged: {
            if (!running)
                usageFile.path = root.usagePath;
        }
    }

    FileView {
        id: usageFile
        printErrors: false
        atomicWrites: true
        // A history deleted while the shell was not running is forgotten now, on disk too.
        onLoaded: {
            root.usage = Ranking.parseUsage(usageFile.text());
            root.forgetHistory();
        }
    }

    // The user's XDG folders (Desktop, Documents, Downloads, Music, Pictures, Videos in the user's language), which file results
    // favour (Ranking.rankFiles); read only, followed when xdg-user-dirs-update rewrites it.
    property var xdgDirs: []
    readonly property string userDirsPath: (Quickshell.env("XDG_CONFIG_HOME") || (root.home + "/.config")) + "/user-dirs.dirs"

    FileView {
        id: userDirsFile
        path: root.userDirsPath
        printErrors: false
        watchChanges: true
        onLoaded: root.xdgDirs = Files.parseUserDirs(userDirsFile.text(), root.home)
        onLoadFailed: root.xdgDirs = []
        onFileChanged: userDirsFile.reload()
    }

    // Recent documents, read only. Read again when the file changes (a moment after the last write: apps rewrite it on each
    // file they open), not on every opening of Search: the whole file was parsed on the GUI thread during the fade-in (audit
    // B-20).
    FileView {
        id: recentFile
        path: root.dataHome + "/recently-used.xbel"
        printErrors: false
        watchChanges: true
        onFileChanged: recentReload.restart()
        onLoaded: {
            root.recentList = Files.parseXbel(recentFile.text(), root.filesRoot);
            if (root.open)
                root.compute();
        }
    }

    Timer {
        id: recentReload
        interval: 1000
        onTriggered: recentFile.reload()
    }

    Connections {
        target: Apps

        function onListChanged(): void {
            root.rebuildApps();
            if (root.open)
                root.compute();
        }
    }

    // The session locks: Search closes (and drops what was typed).
    Connections {
        target: SessionState

        function onLockedChanged(): void {
            if (SessionState.locked && root.open)
                root.closeForLock();
        }

        // Search opened while the lock was unconfirmed (the security process down) closes once the lock is confirmed.
        function onLockConfirmedChanged(): void {
            if (SessionState.locked && SessionState.lockConfirmed && root.open)
                root.closeForLock();
        }
    }

    // qs ipc call search <toggle|open|close|query|status>. toggle is the SUPER+SPACE binding; the others are test hooks,
    // refused outside a dev session (VisualFixtures.dev, SEC-04: `status` returns what the user types).
    // False while shell.qml's `early` handler answers for this target (a surface built by its LazyLoader, ADR-0056
    // amendment): two handlers for one target warn and only one is used, so the loader switches them over in order.
    property bool ipcEnabled: true

    // commands.json: quick keys, shortcuts, favorites, links, replacements, AI commands (E1b). Search and the Settings app change
    // it only through this store.
    readonly property CommandStore commandStore: commandStoreItem

    CommandStore {
        id: commandStoreItem
        // The predicate of SessionState.refuses(): locked (confirmed or not); the request path asks it first, this one covers an import in flight.
        locked: SessionState.locked
    }

    // The Settings app's requests (IPC `addItem`, `updateItem`, `removeItem`, `importFile`, `importResult`), as an answer in JSON:
    // `{"ok": true}` or `{"ok": false, "reason": ...}`. Nothing changes while the session is locked, whichever way the call came.
    function commandRequest(op: string, payload: string): string {
        if (SessionState.refuses("search"))
            return JSON.stringify({ok: false, reason: "locked"});
        return JSON.stringify(commandStoreItem.request(op, payload));
    }

    function commandImportResult(): string {
        if (SessionState.refuses("search"))
            return JSON.stringify({ok: false, reason: "locked"});
        return JSON.stringify(commandStoreItem.lastImport);
    }

    // The handler itself, for the tests that call its functions as a client would.
    property alias ipc: ipcHandler

    IpcHandler {
        target: "search"
        id: ipcHandler
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)
        enabled: root.ipcEnabled

        function toggle(): void {
            root.toggle();
        }

        // Super+Ctrl+V (bindings.lua): Search in the Clipboard view, or closed when that view is shown (CB-5).
        function clipboard(): void {
            root.toggleClipboard();
        }

        function open(text: string): void {
            if (VisualFixtures.dev)
                root.show(text);
        }

        function close(): void {
            if (VisualFixtures.dev)
                root.hide();
        }

        // Sets the query without opening the window (provider tests).
        function query(text: string): void {
            if (!VisualFixtures.dev)
                return;
            root.keyStartMs = Date.now();
            root.setQuery(text);
            root.keyStartMs = 0;
        }

        // Selects (or clears, with the selected chip's id or "") a filter chip (tests).
        function filter(id: string): void {
            if (!VisualFixtures.active)
                return;
            root.toggleFilter(id);
        }

        // Opens the detail view on a level given as JSON (Details.js), for the visual tests.
        function detail(json: string): void {
            if (!VisualFixtures.active)
                return;
            root.openDetail(JSON.parse(json));
        }

        // The Settings app's requests for commands.json (E1b; docs/specs/security.md "IPC surface"). The payload is JSON of at most
        // 64 KiB: {"list": "links" | "replacements" | "aiCommands", "item": {...}}.
        function addItem(json: string): string {
            return root.commandRequest("add", json);
        }

        function updateItem(json: string): string {
            return root.commandRequest("update", json);
        }

        // The id of a link, replacement or AI command.
        function removeItem(id: string): string {
            return root.commandRequest("remove", id);
        }

        // An absolute path of a regular file of the user's: its links, replacements and AI commands with a new id are added.
        function importFile(path: string): string {
            return root.commandRequest("import", path);
        }

        // The outcome of the last importFile.
        function importResult(): string {
            return root.commandImportResult();
        }

        // Settings > Search: whether a model of this computer was found, and which (LocalModel.qml `summary`). Nothing is asked of it.
        function localModels(): string {
            return JSON.stringify(root.localModel.summary());
        }

        // JSON of the visible groups.
        function status(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return JSON.stringify({
                open: root.open,
                query: root.query,
                screen: root.screenName,
                selected: root.selected,
                chips: root.chips,
                filter: root.filter,
                zone: root.zone,
                view: root.view,
                prompt: root.clipPrompt,
                notice: root.clipNotice,
                noticeTruncated: root.noticeTruncated,
                noticeShown: root.noticeShown,
                noticeRect: root.noticeRect,
                copied: root.clipCopiedKey,
                preview: root.clipPreview ? root.clipPreview.id : "",
                detail: root.detail ? root.detail.id : "",
                groups: root.groups.map(g => ({id: g.id, title: g.title, items: g.items.map(i => ({kind: i.kind, title: i.title, subtitle: i.subtitle}))}))
            });
        }
    }

    Component.onCompleted: {
        if (Apps.hiddenReady)
            rebuildApps();
        prepare.running = true;
    }

    SearchPanel {
        controller: root
    }
}
