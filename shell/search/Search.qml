pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.notifications
import qs.platform.shortcuts
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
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
import "Menus.js" as MenusJs
import "Ranking.js" as Ranking
import "Say.js" as SayJs
import "Scripts.js" as ScriptsJs
import "Units.js" as Units

// Search (spec docs/specs/search.md): a centered floating field with grouped results.
// This Scope owns the state and all providers; SearchPanel renders it, one overlay window per
// screen, shown on the focused screen only.
//
// Providers: apps (DesktopEntries + Ranking.js), calculator (Calc.js), conversion (Units.js),
// commands (Power service), files (find-files.py: the nightly index, localsearch and a short walk of the home folder, in a process of
// its own that ends with the query; stale answers ignored) and recent documents (recently-used.xbel, read only). Ask, the last row,
// puts what was typed to the person's own Ollama (LocalModel.qml, ADR-0094), or to a service they turned on, through their own agent (AskService.qml,
// off by default). The web row gives the browser what was typed; nothing else of Search leaves the shell.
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
    // view (whose field already says "Clipboard"). Group headers are 13/600 (docs/design-system.md sections 5 and 12.8).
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
    // The files of the query, best first: [{path, dir, stamp}]; `filesAnswered`: the query they answer.
    property var fileHits: []
    property string filesAnswered: ""
    // Nothing was found: no row, or Ask alone, which is an offer and no result. The "No Results" notice stands above it.
    readonly property bool nothingFound: items.length === 0 || isOffer(items[0])
    // File search still running or about to start: the "No Results" notice waits for it.
    readonly property bool filesPending: fileTimer.running || liveSearches.length > 0
    // A row that offers to put the words to a model.
    function isOffer(it: var): bool {
        return it.groupId === "say" || it.groupId === "ask";
    }

    // Filter chips under the field: the chip ids the unfiltered results offer, and the selected one ("" = all).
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
            "apps": qsTr("Apps"),
            "commands": qsTr("Commands"),
            "settings": qsTr("Settings"),
            "documents": qsTr("Documents")
        })

    // Lock Screen: the lock lives in the security process (ADR-0041 S2); the command asks it through SessionState.requestLock
    // (LockClient, `lock lock` on the security instance; REQ-SRCH-PRV-d2), as the Grassfield menu does. It is always on offer:
    // a failed lock stays locked.
    readonly property bool lockAvailable: true

    // The pages of Grassfield Settings the provider offers, each under its own name and words.
    readonly property var settingsPageList: StepWords.pages

    function settingsHub(page: var): string {
        const hub = page.parent !== undefined ? settingsPageList.find(p => p.id === page.parent) : undefined;
        return hub ? hub.title : "";
    }

    // Latency log (P4): timestamps taken at the IPC call and at the keystroke.
    property real openStartMs: 0
    property real keyStartMs: 0
    // The keystroke whose files are still to be shown (0: none, or not typed), and what found the first ones, once they are in the
    // results: FilesFrame.qml waits for the frame that shows them.
    property real filesKeyMs: 0
    property string filesListed: ""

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
            filesFound = [];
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
            usageFile.write(Ranking.serializeUsage(usage));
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
        if (SessionState.refusesConfirmed("search") || SessionState.refusesUnderSheet("search"))
            return;
        openStartMs = Date.now();
        // The Night Light command reads its state as Control Center does when it opens (grassfield-nightshift has no event).
        NightShift.refresh();
        if (Popups.active)
            Popups.close();
        // The window a paste may go to: the one active now, never the desktop (FocusReturn remembers the same one).
        const target = DesktopState.holdsKeyboard ? null : Compositor.activeWindow();
        Clipboard.watchTarget(target ? target.address : "");
        Models.look();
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
        filesFound = [];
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
        clipNotice = "";
        noticeSticky = false;
        if (asked)
            showQuery("");
        about.gone();
        if (!clipboardView) {
            // The way back of a deleted command ended with Search (Kept.qml): opened again on the same text, its row would do nothing. And
            // no name of the phone's contacts stays here.
            if (items.some(i => i.command === "kept.back" || i.kind === "call"))
                compute();
            return;
        }
        view = "";
        // Its rows go with it: Search opened again right after would show them under its own empty field.
        query = "";
        compute();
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
        keepFiles(text.trim());
        filesAnswered = "";
        // Files that are there with the key itself have no time to measure.
        filesKeyMs = fileHits.length > 0 ? 0 : keyStartMs;
        filesListed = "";
        renewFiles(text.trim());
        const locale = Qt.locale();
        find = showDocuments && filesCommand.length > 0 ? Find.read(text, {now: new Date(), weekStart: locale.firstDayOfWeek % 7, monthFirst: locale.dateFormat(Locale.ShortFormat).startsWith("M"),
            south: Find.south(locale.name)}) : null;
        compute();
        filesAwaited = true;
        keptRow = selectedFile();
        if (!naming && !asking && wantsFiles(text.trim()))
            fileTimer.restart();
        else
            fileTimer.stop();
    }

    // ---- providers -----------------------------------------------------------------------

    function rebuildApps(): void {
        appRecords = StepWords.apps();
    }

    // The command catalogue (Commands.js, ADR-0067 D-2): providers hand their entries over, Search only ranks and dispatches.
    // The system provider's five commands each run the function they always ran. Rebuilt when the language changes.
    readonly property var commandRegistry: Commands.build([
        Commands.systemCommands({
            subtitle: qsTr("System command"),
            lock: qsTranslate("Search", "Lock Screen"), lockWord: qsTr("lock"),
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
            logout: () => Popups.confirm(qsTranslate("Search", "Are you sure you want to quit all apps and log out?"), "", qsTranslate("Search", "Log Out"), "logout", {}, true, screenName)
        }, lockAvailable),
        // S1, S3, S6: system extras, window commands for the window Search opened over, and the Control Center toggles.
        builtins.entries,
        // The lists of actions the person kept (ADR-0094 D-13).
        keeper.entries,
        // The diagnosis (ADR-0094 D-11): it opens beside the results.
        why.entries,
        // The day in short (ADR-0116): it opens beside the results.
        brief.entries,
        // The text commands (ADR-0094 D-12), with a model: they open beside the results.
        texts.entries,
        // The same on a text of the screen, that the person draws around.
        about.entries,
        // X2: the user's script commands, listed once they can run (scriptRunner).
        scripts.entries
    ])

    // The approval gate and the runner of script commands (X7, X3; docs/specs/command-palette.md) are not connected yet. A row that
    // can only answer "this can't run" is worse than none (usage audit of 2026-12-24): until they are, no script is listed and no
    // folder is scanned.
    property bool scriptRunner: false

    // The Start Screen Saver command: shell.qml connects it to the Saver (Search does not know it).
    signal startScreenSaver

    BuiltinCommands {
        id: builtins
        screenName: root.screenName
        apps: root.appRecords
        onStartSaver: root.startScreenSaver()
        onKeep: keeper.begin("")
    }

    Menus {
        id: menus
        on: root.open && root.showCommands
        window: builtins.windowAddress
        onChanged: root.recompute()
    }

    Callees {
        id: callees
        on: root.open && root.showCommands
        onChanged: root.recompute()
    }

    // What is not of the field changed: the rows are made again, and the selection stays where it is.
    function recompute(): void {
        if (!open || clipboardView || naming || asking)
            return;
        fileHitsOnly = true;
        compute();
        fileHitsOnly = false;
    }

    Kept {
        id: keeper
        store: root.commandStore
        describe: builtins.describe
        front: builtins.windowAddress
        shown: root.open
        onAsked: text => root.showQuery(text)
        onTold: text => root.say(text, true)
    }

    // A command changed (kept, renamed, deleted, or edited in the file): the rows follow, and the selection stays on its row.
    Connections {
        target: root.commandStore

        function onChanged(): void {
            root.recompute();
        }
    }

    // While the person names the list of actions they keep, the field holds the name and the only row is what Return does.
    // The same field asks when a kept command runs by itself.
    readonly property bool naming: keeper.asking
    readonly property bool timing: keeper.timing !== null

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
        place: root.localPlace
        onAsked: text => root.putQuestion({kind: "measures", text: text, quick: true}, why.levelId, text => why.wording(text), (how, text) => why.worded(how, text, Models.endText(how, text === "", root.localPlace)))
        onLeft: root.hide()
    }

    readonly property alias dayBrief: brief
    Brief {
        id: brief
        onShown: level => {
            root.dropQuestion();
            root.openDetail(level);
        }
        onChanged: patch => root.updateDetail(brief.levelId, patch)
        model: root.localModel.model
        place: root.localPlace
        onAsked: text => root.putQuestion({kind: "day", text: text, quick: true}, brief.levelId, text => brief.wording(text), (how, text) => brief.worded(how, text, Models.endText(how, text === "", root.localPlace)))
    }

    readonly property alias keptCommands: keeper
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
        onAsked: request => root.putQuestion(Object.assign({kind: "given"}, request), texts.answerId, text => root.updateDetail(texts.answerId, {text: text, message: ""}), (why, text) => root.answerEnded(texts.answerId, why, text))
    }

    About {
        id: about
        model: root.localModel.model
        place: root.localPlace
        reader: root.localModel.reader
        readerPlace: root.localPlace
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
        onAsked: request => root.putQuestion(Object.assign({kind: request.picture ? "picture" : "given"}, request), answerId, text => root.updateDetail(about.answerId, {text: text, message: ""}), (why, text) => {
            root.answerEnded(about.answerId, why, text, about.here);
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
        onAsked: request => root.putQuestion(Object.assign({kind: "given"}, request), answerId, text => root.updateDetail(fileAbout.answerId, {text: text, message: ""}), (why, text) => {
            root.answerEnded(fileAbout.answerId, why, text);
            fileAbout.answered(text);
        })
        onCommand: (what, to, text) => texts.ask(what, to, text)
        onWanted: path => root.activate(root.mkPath("file", path, false, ""), false)
    }

    // Its level closed: nothing goes on being measured, and no text is kept.
    onDetailsChanged: {
        if (about.holding && !details.some(l => l.id === about.textId))
            about.forget();
        if (fileAbout.path !== "" && !details.some(l => l.id === fileAbout.textId))
            fileAbout.forget();
        if (why.running && !details.some(l => l.id === why.levelId))
            why.stop();
        if (brief.day !== "" && !details.some(l => l.id === brief.levelId))
            brief.forget();
        if (texts.current !== null && !details.some(l => l.id === texts.textId || l.id === texts.answerId))
            texts.forget();
    }

    Scripts {
        id: scripts
        showScripts: Settings.searchShowScripts && root.scriptRunner
        folderSettings: Settings.searchScriptFolders
        open: root.open
        screenName: root.screenName
        // No gate took the request: it is refused with a message, never silently.
        onRunRequested: root.scriptFailed(-1)
    }

    function mkApp(r: var): var {
        // An open app comes forward (activate); its second action opens another window (Ctrl+Return, or Tab and New Window).
        const entry = r.app.entry;
        const actions = Apps.windowsOf(entry).length > 0 ? [{id: "new-window", title: qsTr("New Window"), shortcut: actionWords.keyCtrlReturn, run: () => Apps.newWindow(entry)}] : [];
        return {kind: "app", key: "app:" + r.app.id, title: r.app.name, subtitle: r.app.genericName !== "" ? r.app.genericName : qsTr("App"),
            iconSource: "", appIcon: r.app.icon, entry: entry, appId: r.app.id, actions: actions};
    }

    function mkCommand(c: var): var {
        return {kind: "command", key: "cmd:" + c.id, title: c.title, subtitle: c.subtitle, glyph: c.glyph, command: c.id, window: c.window ?? "", actions: c.actions, stays: c.stays === true,
            // Not a script, nor a row made of the words typed, nor one that passes: keys of the person's own run a command by its id alone.
            keyed: c.kind !== "script" && c.passing !== true && Commands.find(commandRegistry, c.id) === c, keyName: c.name ?? c.title,
            ordered: Commands.ordered(c, query.trim(), SearchIndex.asksForAction(query.trim()))};
    }

    function mkSetting(h: var): var {
        // A sub-pane names its hub (Keyboard is a page, and one of Accessibility's).
        const hub = settingsHub(h.page);
        return {kind: "setting", key: "setting:" + h.page.id, title: h.page.title, subtitle: hub !== "" ? qsTr("Settings › %1").arg(hub) : qsTr("Settings"),
            glyph: h.page.icon, page: h.page.id};
    }

    readonly property string localPlace: Models.localPlace

    // The rows of a text command: on the text typed in the field, which the row shows, or on the copied one, which its view shows first.
    function mkText(t: var): var {
        const name = t.text === "" ? texts.copiedTitle(t.what, t.to) : texts.title(t.what, t.to !== "" ? t.to : texts.ownLanguage);
        return {kind: "text", key: "text", title: t.text === "" ? name : qsTr("%1: %2", "a command, then the text it is done to").arg(name).arg(t.text), subtitle: localPlace, glyph: texts.glyphs[t.what], what: t.what, to: t.to, text: t.text};
    }

    // The row that asks (ADR-0094): what is sent, word for word, and whether it leaves this computer. José answers, and Settings says who that is (Q-193).
    function mkAsk(text: string): var {
        const to = Models.goes("typed");
        return {kind: "ask", key: "ask", to: to, title: text.replace(/\s+/g, " "), text: text, subtitle: josesPlace?.goesOut(text) === true ? Models.servicePlace : Models.placeOf(to), glyph: "jose"};
    }

    // The row that turns a sentence into actions, null when it is no request, or when the one that answers is not offered them (Say.js).
    function mkSay(sentence: string): var {
        const asked = SayJs.asked(sentence);
        const to = Models.goes("typed");
        if (asked === "" || !Models.answers || !(to !== "" ? SayJs.serviceOffered(to) : SayJs.passed(localModel.model)))
            return null;
        return {kind: "say", key: "say", to: to, title: asked, subtitle: qsTr("%1. Shows the actions", "%1: On this computer, or Over the internet; what the row does: nothing runs yet").arg(Models.placeOf(to)), glyph: "jose"};
    }

    // The panel's width: less than the token on a narrow display (SearchPanel.qml).
    property real panelWidth: Tokens.searchWidth

    // Whether a row shows the whole of `text`, on its one line (SearchPanel.qml).
    function whole(text: string): bool {
        rowMetrics.text = text;
        return !/[\n\r]/.test(text) && rowMetrics.advanceWidth <= panelWidth - Tokens.searchRowInset - Tokens.searchRowTextInset - Tokens.spacingMd;
    }

    TextMetrics {
        id: rowMetrics
        font {
            family: Appearance.fontFamily
            pixelSize: Tokens.searchTitleSize
            variableAxes: Appearance.axes(Tokens.searchTitleSize)
            weight: Tokens.typographyMenuWeight
        }
    }

    // The icon the desktop and Files show for the same file (its type in the shared MIME database; audit A4-24), and a picture's own
    // look over it (SearchPanel). `stamp`: the time of its last change.
    function mkPath(kind: string, path: string, dir: bool, stamp: string): var {
        const type = dir ? "folder" : Apps.typeIcon(path);
        return {kind: kind, key: kind + ":" + path, title: Files.baseName(path), subtitle: Files.tildePath(Files.dirName(path), filesRoot),
            iconSource: ThemeIcons.appIcon(type !== "" ? type : "text-x-generic", "text-x-generic"), dir: dir,
            picture: !dir && Files.isPicture(path) ? path : "", stamp: stamp, path: path, asks: !dir && fileAbout.reads(path)};
    }

    // The pages of the Help (its sheet opens on the one chosen): shell.qml gives them, a feature does not import another that
    // leads back to it.
    property var helpPages: []

    function mkHelp(h: var): var {
        return {kind: "help", key: "help:" + h.page, title: h.title, subtitle: h.subtitle, glyph: h.icon, page: h.page, ordered: h.asked};
    }

    // The ways on for words nothing answers: the Store (when it is installed), the web.
    function elsewhere(words: string): var {
        const store = {kind: "elsewhere", key: "elsewhere:store", title: qsTr("Search the Store"), subtitle: qsTr("Apps to install"), iconSource: "", appIcon: "org.grassfield.Store", place: "store", ordered: false};
        const web = {kind: "elsewhere", key: "elsewhere:web", title: qsTr("Search the Web"), subtitle: qsTr("In your browser"), glyph: "globe", place: "web", ordered: false};
        // What is missing may be there all the same (R-6.13.4): a search in one folder reads it to its end.
        const files = {kind: "elsewhere", key: "elsewhere:files", title: qsTr("Search in a Folder with Files"), subtitle: qsTr("The search stopped before the end of the disk"), iconSource: "", appIcon: "org.grassfield.Files", place: "files", ordered: false};
        return (filesStopped ? [files] : []).concat(Apps.hasStore() ? [store] : [], [web]);
    }

    // "minuteur 10 min", "reminder 3 pm call Awa" (Countdowns.read): the row Return sets it with.
    function mkCountdown(asked: var): var {
        const full = Countdowns.items.length >= Countdowns.maxItems;
        return {kind: "countdown", key: "countdown", title: Countdowns.titleOf(asked.kind, asked.label), glyph: "clock", asked: asked, ordered: !full,
            subtitle: full ? qsTr("The list is full: delete one first.") : qsTr("%1 (%2 sets it)", "what is set; a key: Return").arg(Countdowns.askedText(asked)).arg(keyNames.enter)};
    }

    // "task call Ewa tomorrow" (Tasks.asked): the row Return adds it with.
    function mkTask(asked: var): var {
        const more = Tasks.askedText(asked);
        return {kind: "task", key: "task", title: asked.text, glyph: "tasks", asked: asked, ordered: !Tasks.full,
            subtitle: Tasks.full ? qsTr("The list is full: finish one first.") : (more !== "" ? more + " " : "") + qsTr("(%1 adds it)", "a key: Return").arg(keyNames.enter)};
    }

    // Under an answer: the typed expression and what Return does with it.
    function copyHint(expression: string): string {
        return expression + " (" + qsTr("%1 copies the result", "a key: Return").arg(keyNames.enter) + ")";
    }

    function compute(): void {
        rowsBy = localModel.by;
        if (clipboardView) {
            computeClip();
            return;
        }
        if (naming) {
            typedCommand = null;
            chips = [];
            groups = [{id: "keep", title: timing ? qsTr("When It Runs", "a command that runs by itself") : qsTr("New Command"), items: [keeper.row(query)]}];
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
        const countdown = showCommands && q !== "" ? Countdowns.read(q, false) : null;
        const task = countdown === null && showCommands && q !== "" ? Tasks.asked(q) : null;
        const unit = countdown === null && showConversions && q !== "" ? Units.answer(q, Qt.locale()) : null;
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
        let pages = showSettings && q !== "" ? SearchIndex.matchPages(settingsPageList, q) : [];
        // The Help answers a query that asks for it, and the words nothing else here answers.
        let help = showCommands && q !== "" ? Commands.helpPages(root.helpPages, q, {help: qsTr("Help")}) : [];
        // A forgiven typo answers only when nothing answers as typed: never next to a real match of another kind, a document's name
        // among them ("readme" is readme.txt, not the screen reader).
        const named = copied || apps.length > 0 && apps[0].score >= Commands.MIN_SCORE || cmds.some(c => !c.typo) || pages.some(p => !p.typo);
        if (named && help.length > 0 && !help[0].asked)
            help = [];
        // What may have the very words of a sentence about a file (`finding`): a forgiven typo has not.
        otherResults = named || apps.length > 0 || help.length > 0;
        let inMenus = menus.rows(q);
        let calls = callees.rows(q, calc !== null || unit !== null);
        const real = named || help.length > 0 || inMenus.length > 0 || calls.length > 0 || Files.anyNamed((showDocuments ? fileHits : []).concat(showRecents ? recentList : []).map(f => f.path), lq);
        if (real) {
            cmds = cmds.filter(c => !c.typo);
            pages = pages.filter(p => !p.typo);
        } else if (showApps && q !== "") {
            const seenApps = new Set(apps.map(a => a.app.id));
            apps = apps.concat(Ranking.rankTypos(appRecords, q, SearchIndex, 8).filter(a => !seenApps.has(a.app.id)));
        }
        // A command and a Settings page that read the same are one row, the command (the action wins; the page is one click
        // away in Settings). In French the page is "Écran verrouillé" and the command "Verrouiller l’écran": both stay.
        const commandTitles = new Set(cmds.map(c => Ranking.norm(c.cmd.title)));
        pages = pages.filter(p => !commandTitles.has(Ranking.norm(p.page.title)));
        const seen = {};
        let docs = [];
        for (const p of showDocuments ? fileHits : []) {
            seen[p.path] = true;
            docs.push(mkPath("file", p.path, p.dir, p.stamp));
        }
        // An empty field shows no results (docs/specs/search.md, Implementation notes); documents (recent included) appear from
        // the first keystroke.
        let recents = [];
        for (const r of q === "" || !showRecents ? [] : recentList) {
            if (recents.length >= Tokens.searchRecentCount)
                break;
            if (seen[r.path])
                continue;
            if (Files.nameMatches(r.path, lq))
                recents.push(mkPath("recent", r.path, false, String(r.modified)));
        }

        // "wifi" names a thing, "turn wifi off" asks for an action (SearchIndex.asksForAction). A command that cuts what is named
        // (BuiltinCommands: `cuts`), or that the query names only by a word that is not its own ("heure", "ordinateur": `own`), is the
        // best result only when it is asked for, and Return never runs it otherwise: the page of that thing comes first, the command
        // stays in its group.
        const asked = SearchIndex.asksForAction(q);
        const ordered = c => Commands.ordered(c.cmd, q, asked);
        cmds = cmds.filter(c => ordered(c)).concat(cmds.filter(c => !ordered(c)));
        // Best Result: best app or command, else a command of the application's menus, else a document. Never when an inline answer exists.
        let top = copied ? mkText(text) : null;
        // "Call Ewa": nothing else is asked for, unless something here begins with these very words ("Call of Duty").
        const begins = title => Ranking.norm(title).startsWith(Ranking.norm(q));
        if (calls.length > 0 && calls[0].ordered && (apps.some(a => begins(a.app.name)) || docs.concat(recents).some(d => begins(d.title))))
            calls = calls.map(c => Object.assign({}, c, {ordered: false}));
        if (top === null && calls.length > 0 && calls[0].ordered) {
            top = calls[0];
            calls = calls.slice(1);
        }
        if (top === null && q !== "" && !calc && !unit && countdown === null) {
            const appScore = apps.length > 0 ? apps[0].score : 0;
            const cmdScore = cmds.length > 0 && ordered(cmds[0]) ? cmds[0].score : 0;
            const pageScore = pages.length > 0 ? pages[0].score : 0;
            const helpScore = help.length > 0 && help[0].asked ? help[0].score : 0;
            if (helpScore > Math.max(appScore, cmdScore, pageScore)) {
                top = mkHelp(help[0]);
                help = help.slice(1);
            } else if (inMenus.length > 0 && MenusJs.first(inMenus[0].score, appScore, Math.max(cmdScore, pageScore, helpScore))) {
                top = inMenus[0];
                inMenus = inMenus.slice(1);
            } else if (appScore > 0 && appScore >= cmdScore && appScore >= pageScore) {
                top = mkApp(apps[0]);
                apps = apps.slice(1);
            } else if (cmdScore > 0 && (asked || cmdScore >= pageScore)) {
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
        if (countdown !== null)
            g.push({id: "countdown", title: countdown.kind === "timer" ? qsTr("Timer") : qsTr("Reminder"), items: [mkCountdown(countdown)]});
        if (calc)
            g.push({id: "calc", title: qsTr("Calculator"), items: [{kind: "calc", key: "calc", title: calc.text, subtitle: copyHint(q), badge: "=", text: calc.text}]});
        if (unit)
            g.push({id: "units", title: qsTr("Conversion"), items: [{kind: "calc", key: "unit", title: unit.text, subtitle: copyHint(q), badge: "↔", text: unit.text}]});
        if (top)
            // The best answer of every kind, first (its own word, not a borrowed one: cahier des charges section 6.6, R-4.8.5).
            g.push({id: "top", title: qsTr("Best Result"), items: [top]});
        if (apps.length > 0)
            g.push({id: "apps", title: qsTr("Apps"), items: apps.map(r => mkApp(r))});
        if (cmds.length > 0)
            g.push({id: "commands", title: qsTr("Commands"), items: cmds.map(c => mkCommand(c.cmd))});
        if (pages.length > 0)
            g.push({id: "settings", title: qsTr("Settings"), items: pages.map(h => mkSetting(h))});
        if (calls.length > 0)
            g.push({id: "calls", title: qsTr("Calls", "the results' group of the people and the numbers to call"), items: calls});
        if (help.length > 0)
            g.push({id: "help", title: qsTr("Help"), items: help.map(h => mkHelp(h))});
        if (inMenus.length > 0)
            g.push({id: "menus", title: menus.title, items: inMenus});
        if (docs.length > 0)
            g.push({id: "files", title: qsTr("Documents"), items: docs});
        // After the files it found. Without a date or a phrase, only once there is one.
        if (finding && !calc && !unit && countdown === null && (find.sure ? findState !== "failed" : foundFiles.length > 0))
            g.push({id: "find", title: findWords.title, items: [mkFind()]});
        if (recents.length > 0)
            // The lexicon's word for recent items (R-4.8.5: Récents / Recents).
            g.push({id: "recent", title: qsTr("Recents"), items: recents});

        // Nothing on this computer, once the files have answered too: the header says so and the two rows under it take the words
        // elsewhere (audit A13-06). None is selected: Return after a slip of the finger opens nothing.
        if (g.length === 0 && q !== "" && (!wantsFiles(q) || filesAnswered === q) && findState !== "searching")
            g.push({id: "elsewhere", title: qsTr("No Results for “%1”").arg(q), items: elsewhere(q)});

        // Chips come from the unfiltered results; a chip that no longer has results is dropped with its filter.
        chips = Filters.chipsOf(g);
        if (zone === "chips" && (chips.length < 2 || query.trim() === ""))
            leaveChips();
        if (filter !== "" && chips.indexOf(filter) < 0)
            filter = "";
        g = Filters.apply(g, filter, filter !== "" ? chipLabels[filter] : "");

        // Say, then Ask, always last: a chip narrows to results, and a sentence is none.
        const sentence = askable && filter === "" ? Ask.question(query) : "";
        // What it sets are commands. A sentence that is a command already needs no model to become one.
        const said = showCommands && diagnosis === null && text === null && countdown === null ? mkSay(sentence) : null;
        if (said !== null)
            g.push({id: "say", title: qsTr("Tell José", "the results' group whose row turns a sentence into actions; José is the name of the system's AI"), items: [said]});
        const asks = (sentence !== "" && text !== null && text.text !== "" ? [mkText(text)] : []).concat(sentence !== "" && Models.answers ? [mkAsk(sentence)] : []);
        if (asks.length > 0)
            g.push({id: "ask", title: qsTr("Ask José", "the results' group whose row asks a model; José is the name of the system's AI"), items: asks});

        const flat = [];
        const rowList = [];
        let sel = -1;
        const before = selected >= 0 && selected < items.length ? items[selected] : null;
        // The call that came first by itself does no more: a file has these very words.
        const passed = before !== null && before.kind === "call" && before.ordered && calls.length > 0 && !calls[0].ordered;
        const prevKey = before !== null && !passed ? before.key : "";
        const calling = prevKey !== "" && fileHitsOnly && before.kind === "call";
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
        // The first row Return may run: none when all that is left is a command nobody asked for. Say and Ask are never chosen for the
        // person: Return right after typing opens a result, and sends nothing when there is none. Whoever was about to be called is gone:
        // Return does not call somebody else.
        selected = sel >= 0 ? sel : calling ? -1 : flat.findIndex(it => it.ordered !== false && !isOffer(it));
        if (keyStartMs > 0)
            console.info("grassfield-shell: search keystroke->results", Date.now() - keyStartMs, "ms,", flat.length, "results");
    }

    // True while only async file results changed: keep the user's selection.
    property bool fileHitsOnly: false

    // ---- files (find-files.py: the indexes and a short walk, then the disk to its end: ADR-0027, amendment 1) --

    property int fileSeq: 0
    property var liveSearches: []
    // What the running search has found so far, and whether the disk was not read to its end (its 2 s).
    property var filesFound: []
    property bool filesStopped: false
    // Until these very words have their first answer, the files shown are those the words before had found (keepFiles), and `keptRow` is the
    // one of them that was chosen for the person ("" when none is, or when they chose another).
    property bool filesAwaited: false
    property string keptRow: ""

    // The files found for the words before whose name holds these words too answer them as well: they stay on the screen, in their new
    // order, while the search runs again (a letter more would take them all away and bring them back a moment later).
    function keepFiles(q: string): void {
        filesFound = !naming && !asking ? stillFound(q) : [];
        // Those that were shown, then as many as one answer holds: a key waits for this.
        const shown = new Set(fileHits.map(f => f.path));
        const near = filesFound.filter(f => shown.has(f.path)).concat(filesFound.filter(f => !shown.has(f.path)).slice(0, 5 * Tokens.searchMaxFiles));
        const byPath = {};
        for (const f of near)
            byPath[f.path] = f;
        fileHits = Ranking.rankFiles(near.map(f => f.path), q, rankingContext(), Tokens.searchMaxFiles).map(p => byPath[p]);
    }

    function stillFound(q: string): var {
        const words = Ranking.norm(q);
        return wantsFiles(q) ? filesFound.filter(f => Files.nameMatches(f.path, words)) : [];
    }

    function selectedFile(): string {
        return selected >= 0 && selected < items.length && items[selected].kind === "file" ? items[selected].key : "";
    }

    function rankingContext(): var {
        return {home: filesRoot, xdgDirs: xdgDirs, usage: usage, now: Date.now()};
    }

    // Whether the file search answers this query (trimmed): two letters, and Settings > Search shows documents.
    function wantsFiles(q: string): bool {
        return showDocuments && q.length >= 2;
    }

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
            // The second one of a query: the disk, read to its end (find-files.py --whole).
            property bool whole: false
            property int seq: 0
            property string term: ""
            // Whether the whole reading said that it reached the end of the disk.
            property bool reachedEnd: false
            // The program gives each answer as soon as it is there, in parts that an empty line ends.
            stdout: SplitParser {
                splitMarker: "\n\n"
                onRead: part => root.filesRead(proc, part)
            }
            // A program that cannot start ends without having started, and says no exit.
            property bool didStart: false
            onStarted: didStart = true
            onRunningChanged: {
                if (!running && !didStart)
                    root.filesEnded(proc);
            }
            onExited: root.filesEnded(proc)
        }
    }

    // One process at a time for a query, ended with it: `timeout` passes its end on to plocate and localsearch, which it runs, and bounds
    // them all on a computer too busy for the bounds of its own.
    function spawnSearch(seq: int, term: string, whole: bool): void {
        const argv = ["timeout", "-k", "1", "8", "python3", "-I", Quickshell.shellPath("search/find-files.py")]
            .concat(whole ? ["--whole"] : [], plocateDb !== "" ? ["--db", plocateDb] : [], ...xdgDirs.map(d => ["--dir", d]), [filesRoot, term]);
        // The first answer stays in the shell's unit (a scope costs a round trip on every key); reading the whole folder has its own.
        const p = searchProc.createObject(root, {seq: seq, term: term, whole: whole, command: whole ? Apps.readerScoped(argv, "Grassfield Search files") : argv}) as Process;
        // Reassigned, not pushed: a mutated array does not notify, and filesPending must see the search start.
        liveSearches = liveSearches.concat([p]);
        p.running = true;
    }

    function startFiles(): void {
        const term = query.trim();
        if (!wantsFiles(term))
            return;
        cancelFiles();
        filesFound = stillFound(term);
        filesStopped = false;
        spawnSearch(fileSeq, term, false);
        startFind();
    }

    function cancelFiles(): void {
        endSearches([]);
    }

    // For new words. A first search whose words only grew into these (or lost their end) goes on until theirs starts (startFiles): it is the one
    // that can say something between two keys, and what it finds is read with the new words (filesRead).
    function renewFiles(q: string): void {
        endSearches(wantsFiles(q) && !naming && !asking ? liveSearches.filter(p => p.term !== undefined && !p.whole && (q.startsWith(p.term) || p.term.startsWith(q))) : []);
    }

    function endSearches(but: var): void {
        fileSeq++;
        for (const p of liveSearches) {
            if (but.indexOf(p) >= 0)
                p.seq = fileSeq;
            else if (p && p.running)
                p.running = false;
        }
        liveSearches = but;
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

    // Texts in a binding, evaluated once, not at each use in the functions.
    readonly property var findWords: ({
            holds: qsTr("contains “%1”", "what a file holds, among the filters of a search"),
            kinds: {
                pdf: qsTr("PDF"),
                image: qsTr("Images"),
                movie: qsTr("Videos"),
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
            "in": qsTranslate("Search", "in %1", "after Modified, Opened or Created; %1 is a month or a year: June 2026, 2026"),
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
        onTriggered: root.mergeFiles("filters")
    }

    function startFind(): void {
        foundFiles = [];
        findLacks = [];
        findState = "";
        if (!finding)
            return;
        const p = findProc.createObject(root, {seq: fileSeq, command: Apps.readerScoped(filesCommand.concat(["--search", Find.location(find)]), "Grassfield Search in files"), environment: Apps.openEnvironment()}) as Process;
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
        mergeFiles("filters");
    }

    // The files whose name holds the query as it is written, then those of the sentence. `from`: what just answered, for the latency log.
    function mergeFiles(from: string): void {
        const ctx = rankingContext();
        const byPath = {};
        for (const f of filesFound)
            byPath[f.path] = f;
        // More candidates than are shown: the ranking (junk names, generated folders, depth, XDG folders, usage) keeps the best.
        const literal = Ranking.rankFiles(filesFound.map(f => f.path), query.trim(), ctx, Tokens.searchMaxFiles);
        const found = find !== null && foundFiles.length > 0 ? Find.order(foundFiles, find, ctx, Tokens.searchMaxFiles) : [];
        const folders = find !== null && find.kind === "folder";
        const hits = literal.concat(found.filter(p => literal.indexOf(p) < 0)).slice(0, Tokens.searchMaxFiles).map(p => byPath[p] ?? {path: p, dir: folders, stamp: ""});
        // The same files in the same order, as often once the first part is shown: nothing is drawn again.
        if (from !== "filters" && hits.length > 0 && hits.length === fileHits.length && hits.every((h, i) => h.path === fileHits[i].path && h.dir === fileHits[i].dir && h.stamp === fileHits[i].stamp))
            return;
        fileHits = hits;
        // The row chosen for the person gives way to the best one until their words have had their first answer; a row they chose stays.
        const nobodys = keptRow !== "" ? selectedFile() === keptRow : selected < 0;
        if (nobodys)
            selected = -1;
        fileHitsOnly = true;
        compute();
        fileHitsOnly = false;
        keptRow = nobodys && filesAwaited ? selectedFile() : "";
        if (filesKeyMs > 0 && filesListed === "" && items.some(i => i.kind === "file"))
            filesListed = from;
    }

    // The frame that shows the first files of a typed query (P4): one line for each query, without its words.
    function filesShown(): void {
        console.info("grassfield-shell: search keystroke->files", Date.now() - filesKeyMs, "ms,", items.filter(i => i.kind === "file").length, "files via", filesListed);
        filesKeyMs = 0;
        filesListed = "";
    }

    // The filters in words, and what Return does: Files with the same search, where each one is a row to change.
    function mkFind(): var {
        const locale = Qt.locale();
        const told = findState !== "done" ? findWords.searching : findLacks.indexOf("contents") >= 0 ? findWords.contents : foundFiles.length > 0 ? findWords.found
            : findLacks.indexOf("items") >= 0 ? findWords.stopped : findWords.none;
        return {kind: "find", key: "find", title: Find.describe(find, findWords, d => locale.toString(d, "d MMMM yyyy"), d => locale.toString(d, "MMMM yyyy")), subtitle: told, glyph: "search",
            location: Find.location(find)};
    }

    // A part of an answer. Those of the first search show at once; the reading of the whole disk is one part, shown with what it says of it.
    function filesRead(proc: var, part: string): void {
        if (proc.seq !== fileSeq)
            return;
        const t0 = Date.now();
        const known = new Set(filesFound.map(f => f.path));
        const words = proc.term === query.trim() ? "" : Ranking.norm(query.trim());
        const found = Files.parseFound(part, filesRoot).filter(f => !known.has(f.path) && (words === "" || Files.nameMatches(f.path, words)));
        if (found.length > 0)
            filesFound = filesFound.concat(found);
        if (proc.whole) {
            proc.reachedEnd = Files.readToTheEnd(part);
            return;
        }
        if (words === "")
            filesAwaited = false;
        if (found.length > 0)
            mergeFound("index", t0);
        if (!filesAwaited)
            keptRow = "";
    }

    function filesEnded(proc: var): void {
        liveSearches = liveSearches.filter(p => p !== proc);
        proc.destroy(200);
        if (proc.seq !== fileSeq)
            return;
        // What no index knows and the short walk did not reach is read once the first search has ended, to the end of the disk.
        if (!proc.whole) {
            // The words have changed since: theirs starts in a moment (fileTimer).
            if (proc.term !== query.trim())
                return;
            filesAwaited = false;
            keptRow = "";
            spawnSearch(proc.seq, proc.term, true);
            return;
        }
        filesStopped = !proc.reachedEnd;
        filesAnswered = proc.term;
        mergeFound("the disk", Date.now());
    }

    function mergeFound(from: string, since: real): void {
        // A search in what files hold starts later (fileTimer): it is told apart.
        mergeFiles(find !== null && find.holds !== "" ? "contents" : from);
        console.info("grassfield-shell: search files via", from, filesFound.length, "results, merge", Date.now() - since, "ms");
    }

    // ---- activation ----------------------------------------------------------------------

    // The Ask and Say rows open José with their text (ADR-0123 D-1; shell.qml wires it: she is another feature). `to`: the service it goes to, "" for the model of this
    // computer; `act`: the actions of the sentence are wanted. `by`: the way the row said; `whole`: it showed all of the text.
    signal jose(text: string, to: string, act: bool, by: string, whole: bool)
    // José's answer in the view beside the results (shell/jose/InSearch.qml, which knows her: this module does not): {ask(text, to, by), false when it is for her panel; act(id of a button); answer, what
    // draws it; goesOut(text), whether a rule of hers answers it from the internet}. Null: every question goes to her panel.
    property var josesPlace: null
    readonly property string josesLevel: "jose"

    function toJose(text: string, to: string, act: bool): void {
        if (SessionState.refuses("search"))
            return;
        // Opened before this closes: the window that had the keyboard stays the one to give it back to (FocusReturn), and the one a list of actions means by "this window".
        jose(text, to, act, toldBy, whole(text));
        hide();
    }

    // José's Keep…: the list that ran last is named in Search (Kept.qml).
    function keepLast(text: string): void {
        show("");
        if (open)
            keeper.begin(text);
    }

    function activate(item: var, reveal: bool): void {
        if (!item)
            return;
        // The row about a text or a file stands under its view, which said it first.
        toldBy = item.kind === "about" && detail !== null ? viewsBy[detail.id] ?? rowsBy : rowsBy;
        switch (item.kind) {
        case "app":
            bumpUsage(item.appId);
            if (reveal) {
                // Ctrl+Return: another window of an open app (its first one when it is not open).
                hide();
                Apps.newWindow(item.entry);
                return;
            }
            // An open app comes forward on its own Desktop, any other starts (Apps.open; before hide(), whose close gives the keyboard
            // back to the window behind unless another one was chosen).
            Apps.open(item.entry, "grassfield-search");
            hide();
            return;
        case "calc":
            hide();
            // wl-copy stays running to serve the copied text: in a scope of its own (a real session) it outlives a restart of
            // the shell, which stops every process left in the shell's unit (the stability audit of 2026-11-30, G5).
            Quickshell.execDetached(Apps.helperScoped(["wl-copy", "--", item.text], "Grassfield Search copy"));
            return;
        case "countdown":
            hide();
            // Read again: what was typed a while ago starts now.
            Countdowns.add(Countdowns.read(query, false) ?? item.asked);
            return;
        case "task":
            hide();
            Tasks.add(item.asked);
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
        case "menu":
            const refused = menus.choose(item.menu);
            if (refused === "")
                hide();
            else
                say(refused, false);
            return;
        case "call":
            hide();
            Connect.call(item.phone, item.number);
            return;
        case "setting":
            hide();
            if (SearchIndex.known(item.page))
                SettingsApp.openSection(item.page);
            return;
        case "help":
            hide();
            Popups.openCentered("help", {page: item.page}, screenName);
            return;
        case "file":
        case "recent":
            // The file ranking's usage boost (Ranking.rankFiles: "file:" + path, decayed like the apps').
            bumpUsage("file:" + item.path);
            hide();
            if (reveal)
                Apps.showInFiles(item.path);
            else
                Apps.openDetached(["xdg-open", item.path]);
            return;
        case "elsewhere":
            hide();
            if (item.place === "files")
                Apps.openDetached(["gio", "open", filesRoot]);
            else if (item.place === "store")
                Apps.searchStore(query.trim());
            else
                Apps.searchWeb(query.trim());
            return;
        case "keep":
            if (timing) {
                const timed = keeper.timing.name;
                if (keeper.saveTime(query)) {
                    showQuery(timed);
                    say(qsTr("It runs by itself from now on. Press Tab on it to change that or to stop it"), true);
                }
                return;
            }
            const name = keeper.save(query);
            if (name !== "") {
                showQuery(name);
                say(qsTr("Kept. Type its name here to run it again, or press Tab to give it a keyboard shortcut"), true);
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
            toJose(item.title, item.to, true);
            return;
        case "about":
            if (!tooSoon())
                askAbout();
            return;
        case "ask":
            // Read whole in its row, it is answered here; else it waits in her field.
            if (clipboardView || !whole(item.text) || josesPlace?.ask(item.text, item.to, toldBy) !== true)
                toJose(item.text, item.to, false);
            return;
        case "text":
            if (item.text === "")
                texts.open(item.what, item.to);
            else if (rowsBy !== "" && !whole(item.title))
                texts.review(item.what, item.to, item.text);
            else
                texts.ask(item.what, item.to, item.text);
            return;
        }
    }

    function activateSelected(reveal: bool): void {
        if (selected >= 0 && selected < items.length)
            activate(items[selected], reveal);
    }

    // By its id too: the scripts may not have been listed yet.
    function isScript(id: string): bool {
        const e = Commands.find(commandRegistry, id);
        return id.startsWith("script.") || (!!e && e.kind === "script");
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
            notRun: qsTr("This script can’t run: the script runner isn’t connected"),
            refused: qsTr("This script was refused by the runner"),
            noSandbox: qsTr("This script can’t run: its sandbox isn’t installed"),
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

    // The Feed's card asks for the words of the day (Day.wordsAsked): Search opens on that view.
    function openDay(): void {
        if (SessionState.refuses("search"))
            return;
        builtins.holdFront();
        screenName = focusedScreenName();
        show("");
        brief.start();
    }

    // ---- a command by the keys the person gave it (ADR-0097) -------------------------------------------------------------------------

    // The command whose keys were pressed, while what it needs is still being read (a Search that was just built, the models, Night Light):
    // {id, name}, null for none.
    property var byKey: null
    readonly property bool keyReady: {
        if (byKey === null || root.commandStore.status === "loading")
            return false;
        if ((byKey.id.startsWith("text.") && localModel.looking) || (byKey.id === "set.nightlight" && NightShift.reading))
            return false;
        const e = Commands.find(commandRegistry, byKey.id);
        return e !== null && Commands.isAvailable(e);
    }
    onKeyReadyChanged: if (keyReady)
        Qt.callLater(runKeyed)

    // The lock and a password sheet refuse a key as they refuse Search, which opens for what locks or ends the session while the lock is not
    // sure (show). A request to lock is never refused.
    function refusesKey(id: string): bool {
        if (id === "sys.lock")
            return false;
        const ends = id === "sys.logout" || id === "sys.restart" || id === "sys.shutdown";
        return (ends ? SessionState.refusesConfirmed("search") : SessionState.refuses("search")) || SessionState.refusesUnderSheet("search");
    }

    // Only a command that has a line in the person's shortcuts, and never a script.
    function pressed(id: string): void {
        const name = SessionConfig.commandName(id);
        if (name === "" || isScript(id) || refusesKey(id))
            return;
        if (!open) {
            builtins.holdFront();
            screenName = focusedScreenName();
        }
        if (id.startsWith("text."))
            localModel.look();
        if (id === "set.nightlight")
            NightShift.refresh();
        byKey = {id: id, name: name};
        keyWait.restart();
    }

    function runKeyed(): void {
        if (byKey === null || !keyReady)
            return;
        const id = byKey.id;
        keyWait.stop();
        byKey = null;
        // Locked, or a password asked, since the keys were pressed; or a script, which was not listed then.
        if (isScript(id) || refusesKey(id)) {
            builtins.keyWindow = "";
            return;
        }
        const was = open;
        const missing = keeper.obstacle(id);
        // What is missing is said in Search; the diagnosis, the text commands and those that ask for something more answer there. Any other
        // command runs without it.
        if (missing !== "" || id === "sys.why" || Commands.find(commandRegistry, id).stays || texts.entries.some(e => e.id === id)) {
            if (!open || clipboardView)
                show("");
        } else if (open) {
            hide();
        }
        if (missing !== "")
            say(missing, true);
        else
            Commands.run(commandRegistry, id, [], "hotkey");
        // A part of the screen is chosen once Search has left it: it was not there.
        if (!was)
            about.gone();
        builtins.keyWindow = "";
    }

    Timer {
        id: keyWait
        interval: Tokens.searchKeyWaitMs
        onTriggered: {
            const name = root.byKey.name;
            root.byKey = null;
            builtins.keyWindow = "";
            if (SessionState.refuses("search"))
                return;
            if (!root.open)
                root.show("");
            root.say(qsTr("“%1” can’t run now").arg(name), true);
        }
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
        // Nothing selected yet: Down takes the first row, Up the last one.
        selected = selected < 0 ? (delta > 0 ? 0 : items.length - 1) : (selected + delta + items.length) % items.length;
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
    readonly property var actionWords: ({open: qsTranslate("Search", "Open"), run: qsTr("Run"), choose: qsTr("Choose"), call: qsTr("Call", "a verb: places a phone call"), copy: qsTr("Copy"), reveal: qsTr("Show in Files"), ask: qsTr("Ask About This File…"), shortcut: qsTr("Keyboard Shortcut…"),
        keyReturn: keyNames.enter, keyCtrlReturn: keyNames.ctrlEnter})

    // The one table of the key names Search shows (Actions, the Clipboard view's menu, the hint under an answer), translated like every
    // menu shortcut (MenuShortcut draws the symbols in the Mac style): one key has one name everywhere.
    readonly property var keyNames: ({enter: qsTr("Return"), ctrlEnter: qsTr("Ctrl+Return"), shiftEnter: qsTr("Shift+Return"), ctrlBackspace: qsTr("Ctrl+Backspace")})

    // Tab: the Actions of the selected row. Returns whether the row has any (the Clipboard view keeps its own menu).
    function openActions(): bool {
        if (clipboardView || selected < 0 || selected >= items.length)
            return false;
        // The keys are read now: they may have changed since the row was made.
        const item = items[selected];
        const list = Actions.forItem(item.keyed === true ? Object.assign({}, item, {keys: SessionConfig.commandKeys(item.command)}) : item, actionWords);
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
        if (id.startsWith("x:") && item.kind === "app") {
            bumpUsage(item.appId);
            hide();
            a.run();
        } else if (id.startsWith("x:")) {
            // An entry's own action goes through the registry's gate (availability), like Run.
            if (a.stays !== true)
                hide();
            Commands.runAction(commandRegistry, item.command, id.slice(2), "row");
        } else if (id === "reveal") {
            activate(item, true);
        } else if (id === "ask") {
            fileAbout.choose(item.path, query);
        } else if (id === "shortcut") {
            // The keys are recorded in Settings, nowhere else (R-6.14.12).
            hide();
            SettingsApp.openShortcut(OwnShortcuts.commandAction(item.command, item.keyName));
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
        notePlace(level.id, [level.subtitle, level.message], true);
        detailSince = Date.now();
        return true;
    }

    // When the view on top was opened, came back, or got what it waited for.
    property double detailSince: 0

    // What sends a text shown in the view to be read does nothing until it has been there for that: the second of two quick Returns, or clicks, was meant for
    // the row, or came before the text.
    function tooSoon(): bool {
        const shownFor = Date.now() - detailSince;
        return shownFor >= 0 && shownFor < Tokens.panelAlertArmMs;
    }

    // An action that the person chose in the view, by a key or a click.
    function chooseDetailAction(id: string): void {
        if (/^(ask|send|again|explain|summarize|translate|describe)(-|$)/.test(id) && tooSoon())
            return;
        runDetailAction(id);
    }

    // What held Ollama's port (LocalModel.by) when what is on the screen said where a text goes: for the rows, for each view that says it, and
    // for what the person has just chosen there. A text goes that way or not at all (LocalModel.js, "moved").
    property string rowsBy: ""
    property var viewsBy: ({})
    property string toldBy: ""

    // The view `id` says `words` now. `opened`: it was another one before.
    function notePlace(id: string, words: var, opened: bool): void {
        const says = words.some(w => typeof w === "string" && w.includes(localPlace));
        if (says || opened)
            viewsBy[id] = says ? localModel.by : undefined;
    }

    // Nothing was sent, for it would have gone another way: every open view that says where says the new way.
    function sayPlaceAgain(): void {
        for (const l of details) {
            if (viewsBy[l.id] !== undefined && l.id !== why.levelId && l.id !== brief.levelId)
                // A text that waits for Send says it beside Send.
                updateDetail(l.id, l.id === "ask" && l.actions.some(a => a.id === "send") ? {message: unsent()} : {subtitle: l.id === about.textId || l.id === about.answerId ? about.here : localPlace});
        }
    }

    // Changes the open level `id`; nothing happens once it closed.
    function updateDetail(id: string, patch: var): void {
        const waited = detail !== null && detail.id === id && detail.state === "waiting";
        details = Details.update(details, id, patch);
        if (waited && detail.state !== "waiting")
            detailSince = Date.now();
        notePlace(id, [patch.subtitle, patch.message], false);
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
        detailSince = Date.now();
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
        if (asker.busy && !next.some(l => l.id === askedLevel))
            dropQuestion();
        if (!next.some(l => l.id === "ask")) {
            askedText = "";
            askedThen = null;
        }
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
        }
        if (detail.id === josesLevel) {
            josesPlace?.act(id);
            return;
        }
        switch (id) {
        case "stop":
            asker.stop();
            return;
        }
        toldBy = viewsBy[detail.id] ?? localModel.by;
        if (id === "again" && localModel.by !== "" && asker.by !== localModel.by && againWhole())
            return;
        if (id === "ask" && (detail.id === about.textId || detail.id === fileAbout.textId)) {
            askAbout();
            return;
        }
        if (detail.id === why.levelId)
            why.action(id);
        else if (detail.id === brief.levelId)
            brief.action(id);
        else if (detail.id === texts.textId || detail.id === texts.answerId)
            texts.action(id);
        else if (detail.id === about.textId || detail.id === about.answerId)
            about.action(id);
        else if (detail.id === fileAbout.textId || detail.id === fileAbout.answerId)
            fileAbout.action(id);
        else if (id === "send" && askedThen !== null)
            askedThen();
    }

    // The question typed about what is on the screen or a file: its row, or Ask.
    function askAbout(): void {
        const file = askingFile;
        const text = file ? fileAbout.typed : about.typed;
        const from = fileAbout.chosen;
        if (readFirst(text, () => file ? fileAbout.ask(text, from) : about.ask(text)))
            return;
        if (file)
            fileAbout.action("ask");
        else
            about.action("ask");
    }

    // Try Again once it would go another way than the last time: the same rule as for a first time.
    function againWhole(): bool {
        if (detail.id === texts.answerId && texts.current !== null && !whole(mkText(texts.current).title)) {
            texts.review(texts.current.what, texts.current.to, texts.current.text);
            return true;
        }
        if (detail.id === about.answerId)
            return readFirst(about.question, () => about.ask(about.question));
        if (detail.id === fileAbout.answerId)
            return readFirst(fileAbout.question, () => fileAbout.ask(fileAbout.question, fileAbout.given));
        return false;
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

    // The models are Models.qml's, for all of the shell (ADR-0123 D-2). The Ask rows follow them: found a moment after Search opened, one joins the results.
    readonly property LocalModel localModel: Models.local
    readonly property var askServices: Models.services
    readonly property bool askable: Models.any

    Connections {
        target: Models

        // Once everything that names the model has followed it: the rows' words and the text commands.
        function onSignatureChanged(): void {
            Qt.callLater(root.modelChanged);
        }
    }

    function modelChanged(): void {
        if (!open || clipboardView)
            return;
        fileHitsOnly = true; // the selection stays where it is
        compute();
        fileHitsOnly = false;
    }

    // The question of a text command, of the diagnosis, or about the screen or a file; Ask and Say are José's (Jose.qml). A new question, its view closed, Search closed
    // and the lock each end it.
    Asking {
        id: asker
        onMoved: root.sayPlaceAgain()
    }
    readonly property var question: asker.question
    // The text that waits for Send, and what Send does.
    property string askedText: ""
    property var askedThen: null

    function dropQuestion(): void {
        asker.drop();
    }

    // `text` through another program than Ollama, when its row does not show it whole: shown whole first, with Send, which does `then`. False: nothing to show.
    function readFirst(text: string, then: var): bool {
        if (localModel.by === "" || text === "" || whole(text) || SessionState.refuses("search"))
            return false;
        dropQuestion();
        if (!openDetail({
            id: "ask",
            title: qsTr("Read It Before It Leaves"),
            subtitle: qsTr("Not sent yet"),
            state: "done",
            text: text,
            message: unsent(),
            actions: [{id: "send", text: qsTr("Send")}]
        }))
            return false;
        askedText = text;
        askedThen = then;
        return true;
    }

    function unsent(): string {
        return Models.unsent("");
    }

    // Puts `request` ({kind, text, quick, room}, Asking.qml) to the model of this computer; its answer goes to the open level `level`, and ends with it: `shown` as it comes, `ended` once.
    property string askedLevel: ""
    function putQuestion(request: var, level: string, shown: var, ended: var): void {
        askedLevel = level;
        asker.put(Object.assign({by: toldBy}, request), shown, ended);
    }

    // The answer of the level `level` ended. What came is kept, whatever the end. `place`: where it would go now, when it is not localPlace.
    function answerEnded(level: string, why: string, text: string, place: var): void {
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
            state: (why === "done" || why === "long") && text !== "" || why === "stopped" ? "done" : "failed",
            message: Models.endText(why, text === "", place ?? localPlace) || qsTr("José can be wrong.", "under a whole answer"),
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
                    // A picture has no words of its own: its kind names it (audit A4-26).
                    title: it.title !== "" || it.kind !== "image" ? it.title : qsTr("Image"),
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

    // Paste As ›: the item's text in another form (ClipView.forms), copied and pasted as clipPaste does (CB-16).
    function clipPasteAs(item: var, form: string): void {
        if (!item || !item.clip || ClipView.forms(item.clip).indexOf(form) < 0)
            return;
        Clipboard.pasteAs(item.clip.id, form);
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

        // Paste As Indented JSON on a text that only began like JSON: why, in place of the refusal's general words.
        function onNotJson(id: string): void {
            if (!root.open || !root.clipboardView)
                return;
            root.clipNotice = qsTr("The item is not valid JSON");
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
            usageFile.write(Ranking.serializeUsage(usage));
    }

    Process {
        id: prepare
        command: ["sh", "-c", "umask 077; mkdir -p -m 700 \"$1\"; chmod 700 \"$1\"; [ -e \"$2\" ] || install -m 600 /dev/null \"$2\"; chmod 600 \"$2\"", "sh", root.stateDir, root.usagePath]
        onRunningChanged: {
            if (!running)
                usageFile.path = root.usagePath;
        }
    }

    StateFile {
        id: usageFile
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
    // B-20). Read and parsed by recent-documents.py, in a process of its own: nothing caps the file's size, and a large one
    // read here stopped the GUI thread for seconds (stability audit ST-C03). This FileView only watches it (preload off, no
    // text()).
    FileView {
        id: recentFile
        path: root.dataHome + "/recently-used.xbel"
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: recentReload.restart()
    }

    Process {
        id: recentRead
        running: true
        command: Files.recentCommand(Quickshell.shellPath("search/recent-documents.py"), recentFile.path, root.filesRoot)
        stdout: StdioCollector {
            onStreamFinished: {
                // Not an answer (the helper was stopped by its time limit): the list in memory stays.
                const list = Files.parseRecentAnswer(text, root.filesRoot);
                if (list === null)
                    return;
                root.recentList = list;
                root.recompute();
            }
        }
    }

    Timer {
        id: recentReload
        interval: 1000
        onTriggered: {
            // A read that runs has an older file: this one waits for its end.
            if (recentRead.running)
                recentReload.restart();
            else
                recentRead.running = true;
        }
    }

    Connections {
        target: Apps

        function onListChanged(): void {
            root.rebuildApps();
            // An app that comes or goes meanwhile never moves the person's choice to another row.
            root.recompute();
        }
    }

    // The session locks: Search closes (and drops what was typed).
    Connections {
        target: SessionState

        function onLockedChanged(): void {
            if (SessionState.locked && root.open)
                root.closeForLock();
        }

        // A security sheet that may hold the keyboard comes: Search gives it back.
        function onSecurityKeyboardChanged(): void {
            if (SessionState.securityKeyboard && root.open)
                root.hide();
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
    readonly property CommandStore commandStore: OwnCommands.store

    // The Settings app's requests (IPC `addItem`, `updateItem`, `removeItem`, `importFile`, `importResult`), as an answer in JSON:
    // `{"ok": true}` or `{"ok": false, "reason": ...}`. Nothing changes while the session is locked, whichever way the call came.
    function commandRequest(op: string, payload: string): string {
        if (SessionState.refuses("search"))
            return JSON.stringify({ok: false, reason: "locked"});
        return JSON.stringify(root.commandStore.request(op, payload));
    }

    function commandImportResult(): string {
        if (SessionState.refuses("search"))
            return JSON.stringify({ok: false, reason: "locked"});
        return JSON.stringify(root.commandStore.lastImport);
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

        // A command by the keys the person gave it (shortcuts.lua, bindings.lua).
        function run(id: string): void {
            root.pressed(id);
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

        // The same for the services a question can be sent to: whether each is on, and how the person's agent for it is (AskService.qml `summary`). Nothing
        // is sent.
        function askServices(): string {
            return JSON.stringify(root.askServices.map(s => s.summary()));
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
        // The store of the commands is there before Search, and stays after it.
        root.commandStore.look();
    }

    SearchPanel {
        controller: root
    }
}
