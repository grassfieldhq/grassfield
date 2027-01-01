pragma Singleton
pragma ComponentBehavior: Bound
import qs.platform
import qs.platform.shortcuts
import qs.lib
import qs.notifications
import qs.search
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "Changes.js" as Changes
import "Jose.js" as Logic
import "../platform/Minimized.js" as Minimized
import "../search/Ask.js" as Ask
import "../search/Details.js" as Details
import "../search/Menus.js" as MenusJs
import "../search/Models.js" as ModelsJs
import "../search/Passages.js" as Passages
import "../search/TextCommands.js" as Texts
import "../services/ClipboardLogic.js" as ClipboardLogic

// José, the system's AI (Q-179, ADR-0123; docs/specs/jose.md): a question, a request and their answers, whether her panel is open or folded in the menu bar. JosePanel.qml
// draws this, the menu bar says its `phase`. Everything is in memory: New Conversation and the end of the session erase it, and the lock stops the answer that is being
// written. Nothing runs at rest: the models are looked for when the panel opens.
Singleton {
    id: root

    readonly property string kind: "jose"

    // ---- what the panel shows ---------------------------------------------------------------------------------------------------------

    // What the field holds: it stays when the panel folds.
    property string draft: ""
    // Long enough to be a question (Ask.js): Return and the button Ask do nothing before.
    readonly property bool asks: Ask.question(root.draft) !== ""
    // The exchanges (Jose.js), the last one apart: only it changes and has buttons. null when nothing was asked yet.
    property var past: []
    property var last: null
    // A text that goes with the next question, null for none: {kind (Models.js), text, name, words, start}, and for a file {path, file (its passages, Passages.js; null while it is read)}.
    // The person's own affairs (Affairs.qml) are such a file, with no path.
    property var given: null
    // Another text stands there for the time of one request: what waits is not gone, and its file is read on.
    property bool lent: false
    onGivenChanged: {
        if (root.lent)
            return;
        if (root.given === null || root.given.path === undefined)
            fileText.stop();
        if (!root.ofAffairs)
            affairs.stop();
    }
    readonly property bool ofAffairs: root.given !== null && root.given.path === ""
    readonly property bool ofFile: root.given !== null && root.given.path !== undefined
    readonly property bool reading: root.ofFile && root.given.file === null
    // The passages of the file that go with what is typed (Passages.choose), null without a file that is read.
    readonly property var chosen: {
        const file = root.given?.file ?? null;
        const typed = Details.cleanText(root.draft).trim();
        return file === null ? null : typed === "" && (root.ofAffairs || file.length > Texts.MAX_TEXT) ? {passages: [], how: root.ofAffairs ? "ownFirst" : "someFirst", more: false} : Passages.choose(file, typed, root.turn);
    }
    // How many times the person asked for the passages that come after the first ones.
    property int turn: 0
    onDraftChanged: {
        root.turn = 0;
        if (root.riseWrites)
            resting.restart();
        if (idle.running)
            idle.restart();
    }
    readonly property string chosenTitle: root.chosen === null ? "" : fileText.told(root.given.file, root.chosen.how, root.words)
    // What stands under it: nothing for a file that goes whole, whose name says it all.
    readonly property var chosenQuotes: root.chosen === null || root.chosen.how === "all" ? [] : fileText.quotes(root.chosen, null)
    // The whole of what was given, when a text command takes it, "" otherwise.
    readonly property string givenText: root.given === null ? "" : !root.ofFile ? root.given.text
        : root.chosen !== null && root.chosen.how === "all" && root.given.file.whole ? Passages.text(root.given.file) : ""
    readonly property var commands: root.givenText === "" ? [] : Logic.commands(root.givenText, Qt.locale().name, root.terminal).map(c => Object.assign({title: TextWords.title(c.what, c.to)}, c))
    // A selected text that was there the last time already: it goes along only when the person says so. null for none.
    property var offered: null
    // Why the selected text is not there, "" for nothing to say.
    property string note: ""
    // It says that a question goes another way than the last time (`run`).
    property bool movedNote: false
    onNoteChanged: root.movedNote = false
    // The panel is open.
    readonly property bool open: Popups.kind === root.kind
    // Or the same conversation beside a selected text (Beside.qml, ADR-0127 D-7): one of them at a time, or neither.
    readonly property string besideKind: "josebeside"
    readonly property string shownAs: [root.kind, root.besideKind].includes(Popups.kind) ? Popups.kind : ""
    readonly property bool beside: root.shownAs === root.besideKind
    readonly property bool waiting: root.last !== null && root.last.state === "waiting"
    // An answer came while the panel was folded.
    property bool unseen: false
    readonly property string phase: Logic.phase(root.waiting, root.unseen)
    // A whole answer is there: not one that was stopped or failed, whose exchange can read "done" too.
    signal answered
    // "Copied" stands on the copy button for a moment.
    property bool copied: false
    property string copiedBy: ""

    // ---- where a question goes ---------------------------------------------------------------------------------------------------------

    // Who answers is chosen in Settings > José, and nowhere else (Q-193): the panel offers no choice and names no model. "": the model of this computer, which alone gets a text that must
    // stay here. When the chosen one is not ready nobody answers: no other takes its place in silence.
    readonly property string subject: root.given !== null ? root.given.kind : "typed"
    readonly property string to: Models.goes(root.subject)
    readonly property bool able: Models.takes(root.subject, root.to)
    readonly property string at: ModelsJs.destination(root.to, Models.local.by)
    // What the panel says of it, under her name: that a text leaves this computer. "" when it does not.
    readonly property string place: root.understood !== null ? (known.goesOut(root.understood) ? Models.servicePlace : "") : !root.able ? "" : root.to !== "" ? Models.servicePlace : Models.away
    readonly property string way: root.able ? root.at : ""
    // The earlier questions that would go with the next one.
    readonly property var turns: Logic.carried(Logic.shown(root.past, root.last), root.at, known.forgotAt)
    // Since when it goes that way: a text does not go to a place that has just been written there.
    property double placeSince: 0
    onWayChanged: root.placeSince = Date.now()
    // Since when the last exchange shows its first button, the one Return presses: a Return that was on its way when it came is not for it.
    property double since: 0

    function tooSoon(from: double): bool {
        const age = Date.now() - from;
        return age >= 0 && age < Tokens.panelAlertArmMs;
    }

    // In a binding, not in the functions: a function reached from a button of Grassfield.Ui would look its texts up in that file's context.
    readonly property var words: ({
            waiting: qsTr("Waiting for an answer…"),
            stop: qsTr("Stop"),
            nobodyLead: qsTr("José can’t answer this one for now"),
            nobodyText: qsTr("She sets timers and reminders, does sums and tells your day by herself. To talk, explain and translate, she needs something more: Settings says what."),
            web: qsTr("Search the Web"),
            oneWord: qsTr("1 word"),
            partOfScreen: qsTr("Part of the screen"),
            chooseFile: qsTr("Choose a file for José", "the title of the Open panel"),
            noText: qsTr("No text was found there."),
            noTool: qsTr("Text recognition is not installed."),
            notRead: qsTr("It could not be read."),
            quiet: qsTr("Stop Reading", "a button: the answer is being read aloud"),
            noVoice: qsTr("The answer could not be read aloud: no voice answered."),
            again: qsTr("Try Again"),
            copy: qsTr("Copy"),
            paste: qsTr("Paste"),
            send: qsTr("Send"),
            settings: qsTr("Open Settings…"),
            moved: qsTr("José answers another way now: %1. Press Return to ask again.", "%1: On this computer, Over the internet, or Through ssh"),
            movedAway: qsTr("José answers another way now, so nothing was sent."),
            wrong: qsTr("José can be wrong.", "under a whole answer"),
            answerReady: qsTr("The answer is ready", "the title of a note: José has answered while her panel was folded"),
            noAnswer: qsTr("No answer came", "the title of a note: José could not answer while her panel was folded"),
            notCopied: qsTr("The text could not be copied"),
            replace: qsTr("Replace", "a button: the corrected text takes the place of the selected one"),
            onlyCopied: qsTr("Copied, not pasted: this terminal would run its lines at once."),
            hiddenSigns: qsTr("Copied, not pasted: some of its signs do not show."),
            locked: qsTr("Stopped when the screen was locked"),
            selected: qsTr("Selected text"),
            tooLong: qsTr("The selected text is too long: José reads %1 characters at most."),
            secret: qsTr("The selected text is marked as a password: it is not read."),
            holdsPasswords: qsTr("This app holds passwords: the text selected in it is not read."),
            nothing: qsTr("No text is selected, or this app does not let it be read. Copy it, then paste it here."),
            pasteCommand: qsTr("Paste the Command", "a button: writes the command in the terminal, without running it"),
            copyCommand: qsTr("Copy the Command"),
            all: qsTr("The whole file goes with your question."),
            someFirst: qsTr("Type a question: what the file says about it shows here, and goes with it."),
            ownFirst: qsTr("Type a question: what they say about it shows here, and only that goes with it."),
            none: qsTr("None of them has these words."),
            affairs: qsTr("My things"),
            looking: qsTr("Looking through them…"),
            empty: qsTr("There is nothing there yet."),
            late: qsTr("A phone did not say everything in time: some messages may be missing.")
        })

    function counted(words: int): string {
        return words === 1 ? root.words.oneWord : root.manyWords.arg(Number(words).toLocaleString(Qt.locale(), "f", 0));
    }
    readonly property string name: qsTr("José", "the name of the system's AI")
    readonly property string manyWords: qsTr("%1 words", "how long a text is")

    // ---- opening and folding -----------------------------------------------------------------------------------------------------------

    // Under her symbol in the bar of the display in use, at the same place when that bar is hidden or does not show it.
    function show(): void {
        const screen = Compositor.focusedScreenName;
        const bar = Popups.bars[screen] ?? null;
        if (bar !== null)
            bar.popup(root.kind);
        else
            Popups.open(root.kind, screen, Screens.list.find(s => s.name === screen)?.width ?? 0, Tokens.menubarHeight, "right", {});
    }

    function toggle(): void {
        root.press();
        root.release();
    }

    onShownAsChanged: {
        if (root.shownAs !== root.besideKind)
            root.leaveNear();
        if (root.shownAs === "") {
            root.offered = null;
            // What was read of their affairs goes with the panel.
            if (root.ofAffairs)
                root.given = null;
            // The app of a text that was never known is not the one the panel opens over the next time.
            else if (root.given !== null && root.given.from === "")
                root.given = Object.assign({}, root.given, {from: "?"});
            root.note = "";
            root.frontAppId = "";
            selected.drop();
            return;
        }
        root.unseen = false;
        root.since = Date.now();
        root.placeSince = root.since;
        Models.look();
        // Once the popup holds the keyboard: FocusReturn then knows the window it opened over.
        Qt.callLater(root.opened);
    }

    // The window the panel opened over: Paste goes there and nowhere else, and "this window" is that one.
    property string front: ""
    // It is a terminal: a command can be pasted there, never run (ADR-0123 D-7).
    readonly property bool terminal: root.front !== "" && ClipboardLogic.isTerminalClass(root.frontAppId)
    property string frontAppId: ""
    // A text that was read before its app was known is that of the app once it is, and is let go when that one holds passwords.
    onFrontAppIdChanged: {
        const early = t => t !== null && t.from === "";
        // Beside it, before her app was known.
        if (root.near !== null && early(root.near.given) && root.frontAppId !== "") {
            if (ClipboardLogic.isProtectedClass(root.frontAppId, root.passwordApps)) {
                asker.drop();
                if (root.near.asked !== "")
                    root.last = null;
                root.near = null;
                Popups.close();
                return;
            }
            root.near = Object.assign({}, root.near, {given: Object.assign({}, root.near.given, {from: root.frontAppId, kind: root.near.given.near === true ? "own" : Logic.kindOf(root.frontAppId)})});
        }
        // (not `overPasswords`, which may not have followed yet)
        if (root.open && ClipboardLogic.isProtectedClass(root.frontAppId, root.passwordApps) && (early(root.given) || early(root.offered))) {
            if (early(root.given))
                root.given = null;
            root.offered = null;
            selected.seenKind = "secret";
            root.note = root.words.holdsPasswords;
            return;
        }
        if (root.open && root.frontAppId !== "" && selected.seenKind !== "near" && (early(root.given) || early(root.offered)))
            selected.seenKind = Logic.kindOf(root.frontAppId);
        const known = t => early(t) && root.frontAppId !== "" ? Object.assign({}, t, {from: root.frontAppId, kind: t.near === true ? "own" : Logic.kindOf(root.frontAppId)}) : t;
        if (root.open && early(root.given))
            root.given = known(root.given);
        if (early(root.offered))
            root.offered = known(root.offered);
    }
    function opened(): void {
        if (root.shownAs === "" && !root.rises && !root.inSearch)
            return;
        const target = FocusReturn.previous;
        root.front = target ? Minimized.normalizeAddress(target.address) : "";
        root.frontAppId = Compositor.toplevelByAddress(root.front)?.appId ?? root.frontAppId;
        Clipboard.watchTarget(target ? target.address : "");
    }

    // ---- her key (Super+Shift+Space), the voice, the selected text ----------------------------------------------------------------------

    // A tap opens the panel, or folds it when it was open. Held, it opens the microphone of the dictation tool, and she rises by the Dock (`rise`); let go, it closes it.
    property bool wasOpen: false
    // What a tap does once the key is let go. Without a microphone there is only the tap: it is done as the key goes down.
    property var tapped: null
    function atTap(then: var): void {
        if (holding.running && microphone.able)
            root.tapped = then;
        else
            then();
    }

    // Nothing is read, neither a selection nor a file, while the screen is locked or a password sheet is open: here, askSelected and askAbout.
    function press(): void {
        if (SessionState.refuses("jose key") || SessionState.refusesUnderSheet("jose key"))
            return;
        root.wasOpen = root.open;
        holding.restart();
        if (root.open)
            return;
        // By the Dock already: her panel, with what she said there.
        if (root.rises) {
            root.atTap(root.show);
            return;
        }
        // Beside a text already: what she has there goes on in her panel.
        if (root.beside) {
            root.toPanel("");
            return;
        }
        // Before the panel takes the keyboard: some apps drop their selection with it.
        const app = root.appBehind();
        // A text that was just selected: she comes beside it (`nearer`), and anything that waits in her panel goes before.
        root.frontAppId = app;
        if (Settings.joseAtText && !root.overPasswords && root.given === null && root.draft === "" && !root.waiting) {
            nearer.byKey();
            selected.read(false);
            return;
        }
        root.readSelected(app, false);
    }

    // ---- beside a selected text (ADR-0127 D-7; docs/specs/jose.md section 13) ----------------------------------------------------------------

    // What she stands beside, null when she does not: {given, writes, actions ([{id, text, what, to}]), asked (the one that was pressed, "" before)}.
    property var near: null

    // The button of an app's capsule (apps/shellcall.h): the request itself. The text is the selection, as for Ask José….
    function askBeside(what: string, x: int, y: int, top: int, writes: bool): void {
        if (!Logic.BESIDE.includes(what) || SessionState.refuses("jose beside") || SessionState.refusesUnderSheet("jose beside") || root.waiting || root.shownAs !== "")
            return;
        root.frontAppId = root.appBehind();
        if (root.overPasswords) {
            root.readSelected(root.frontAppId, true);
            return;
        }
        nearer.byApp(what, x, y, top, writes);
        selected.read(true);
    }

    Near {
        id: nearer
        onReady: want => root.comeBeside(want)
        // The text came and its place did not, or nothing came: her panel, with what there is.
        onGone: root.fromNear()
    }

    function fromNear(): void {
        const want = nearer.forget();
        root.atTap(() => {
            root.show();
            if (!root.open || want === null || want.given === null)
                return;
            if (want.what !== "")
                root.commandOn(want.given, want, true);
            else
                root.given = want.given;
        });
    }

    readonly property var besideWords: ({explain: TextWords.title("explain", ""), summarize: TextWords.title("summarize", ""), correct: TextWords.title("correct", ""), soften: TextWords.title("soften", ""),
            translate: qsTr("Translate", "a button: the selected text")})

    function comeBeside(want: var): void {
        const terminal = ClipboardLogic.isTerminalClass(root.frontAppId);
        // (the button that was pressed is there, whatever the rule says of the text)
        const found = Logic.beside(want.given.text, Qt.locale().name, terminal, want.writes);
        const acts = found.concat(want.what === "" || found.some(a => a.what === want.what) ? [] : [{what: want.what, to: Texts.targets(Texts.own(Qt.locale().name), want.given.text)[0]}]);
        root.near = {given: want.given, writes: want.writes, actions: acts.map(a => ({id: a.what, text: root.besideWords[a.what], what: a.what, to: a.to})), asked: want.what};
        if (want.what !== "" && root.onlyInPanel(want.given)) {
            root.askNear(want.what, true);
            return;
        }
        Popups.open(root.besideKind, want.at.screen, want.at.x, want.at.y - Tokens.spacingXs, "below", {flipY: want.at.top, over: want.at.over});
        if (!root.beside)
            root.near = null;
        else if (want.what !== "")
            root.askNear(want.what, true);
    }

    // Read whole before a company gets it (Q-183), or with nobody to read it: her panel has the room to say so.
    function onlyInPanel(given: var): bool {
        const waits = root.given;
        root.lent = true;
        root.given = given;
        const only = !root.able || ModelsJs.shownFirst(root.subject, root.to, Models.local.by, false);
        root.given = waits;
        root.lent = false;
        return only;
    }

    // A command on `given`, in her panel when `opens`. What waits there, a text, a file or some words, waits there still; with nothing there the text stays beside the field.
    function commandOn(given: var, act: var, opens: bool): void {
        const waits = root.given, draft = root.draft;
        root.lent = waits !== null;
        root.given = given;
        if (!opens || root.open && root.able) {
            root.commandOf(act);
        } else if (root.open && waits !== null) {
            // (the text that was pressed does not stand there: that nobody can answer does)
            root.draft = root.besideWords[act.what] ?? "";
            root.nobody();
        }
        if (!opens || waits !== null)
            root.given = waits;
        root.lent = false;
        root.draft = draft;
    }

    // One of her buttons there. `pressed`: in the app already, so the press is not one that was meant for what the capsule covers.
    function askNear(id: string, pressed: bool): void {
        const n = root.near, act = n?.actions.find(a => a.id === id);
        if (act === undefined || root.waiting || !pressed && root.tooSoon(root.since))
            return;
        if (root.onlyInPanel(n.given)) {
            root.near = null;
            root.show();
            root.commandOn(n.given, act, true);
            return;
        }
        root.near = Object.assign({}, n, {asked: id});
        root.commandOn(n.given, act, false);
        root.patch({replaces: !root.terminal && Logic.replaces(id, n.writes)});
    }

    function commandOf(act: var): void {
        root.placeSince = 0;
        root.command(act.what, act.to ?? Texts.targets(Texts.own(Qt.locale().name), root.givenText)[0]);
    }

    // The text is not beside her any more: what was to take its place is pasted, as any answer.
    function leaveNear(): void {
        // Closed while it was written: nobody waits for it anywhere else.
        if (root.near !== null && root.near.asked !== "" && root.waiting && root.shownAs === "")
            asker.stop();
        root.near = null;
        if (root.last === null || !root.last.replaces)
            return;
        root.patch({replaces: false, actions: root.last.actions.map(a => a.id === "replace" ? {id: "paste", text: root.words.paste} : a)});
    }

    // Whether she comes beside a selected text in the apps: turned on, and somebody can answer (apps/keywindow.h reads it). Who can is looked for once after the session starts, then each time she or
    // Search is opened.
    Binding {
        target: KeyWindow
        property: "jose"
        value: Settings.joseAtText && Models.takes("given", Models.goes("given")) ? Scarves.worn(Settings.joseScarf) : ""
    }
    Timer {
        interval: Tokens.joseFirstLookMs
        running: Settings.joseAtText
        onTriggered: Models.look()
    }

    // On to her panel: the exchange is there, or the text beside the field with what was typed.
    function toPanel(typed: string): void {
        const n = root.near;
        root.show();
        if (!root.open)
            return;
        if (n !== null && n.asked === "")
            root.given = n.given;
        if (typed !== "")
            root.draft = typed;
    }

    // A word of a correction put back as the person wrote it, or corrected again: what is copied and what replaces the text follow (Changes.js).
    function putBack(change: int): void {
        const e = root.last, parts = e?.changes?.parts ?? [];
        if (e === null || e.state !== "done" || change < 0 || change >= Changes.count(parts))
            return;
        const back = e.changes.back.includes(change) ? e.changes.back.filter(c => c !== change) : e.changes.back.concat([change]);
        root.patch({changes: {parts: parts, back: back}, text: Changes.text(parts, back)});
    }

    // Ask José… in the menu of an app (ADR-0123 D-7): about what is selected there, or about the file it shows. The panel opens; nothing is asked and nothing is answered to the app.
    function askSelected(): void {
        if (!SessionState.refuses("jose selected") && !SessionState.refusesUnderSheet("jose selected"))
            root.readSelected(root.appBehind(), true);
    }

    // The app a selection is taken over: the one in front, or, while a menu or a panel of the shell has the keyboard and no window is active, the one that was.
    function appBehind(): string {
        const behind = FocusReturn.anyOpen() ? FocusReturn.previous : null;
        return behind !== null ? Compositor.toplevelByAddress(Minimized.normalizeAddress(behind.address))?.appId ?? "" : Compositor.focusedAppId;
    }

    // The password managers, read as the session starts; null when they are not known: then no selection is read.
    readonly property var passwordApps: Clipboard.protectedClasses
    readonly property bool overPasswords: ClipboardLogic.isProtectedClass(root.frontAppId, root.passwordApps)
    // One of them was in front since the last reading: what is selected next may be a password it shows, and nothing marks it.
    property bool nearPasswords: false
    readonly property string inFront: Compositor.focusedAppId
    onInFrontChanged: root.passed(root.inFront)
    onPasswordAppsChanged: root.passed(root.inFront)

    function passed(appId: string): void {
        if (root.passwordApps !== null && ClipboardLogic.isProtectedClass(appId, root.passwordApps))
            root.nearPasswords = true;
    }

    // Not over a password manager: what is selected there with the mouse carries no mark (as for the clipboard's history, ClipboardLogic.js).
    function readSelected(appId: string, asked: bool): void {
        root.frontAppId = appId;
        const reads = !root.overPasswords;
        if (reads)
            selected.read(asked);
        const opens = () => {
            root.show();
            if (!reads && root.open)
                root.note = root.passwordApps !== null ? root.words.holdsPasswords : asked ? root.words.nothing : "";
        };
        if (asked)
            opens();
        else
            root.atTap(opens);
    }

    function askAbout(path: string): void {
        const file = Logic.path(path);
        if (file === "" || SessionState.refuses("jose about") || SessionState.refusesUnderSheet("jose about"))
            return;
        root.frontAppId = Compositor.focusedAppId;
        root.show();
        root.offered = null;
        if (!fileText.reads(file)) {
            root.note = fileText.words.kind;
            return;
        }
        root.note = "";
        root.given = {kind: "given", name: Details.cleanText(file.slice(file.lastIndexOf("/") + 1)), path: file, file: null, text: "", words: 0, start: fileText.words.reading};
        fileText.read(file);
    }

    FileText {
        id: fileText
        onOpened: file => {
            if (root.reading)
                root.given = Object.assign({}, root.given, {file: file, words: file.words, start: root.ofAffairs ? affairs.places : Logic.start(file.passages[0]?.text ?? "")});
        }
        onRefused: why => {
            root.given = null;
            root.note = fileText.words[why];
        }
    }

    // ---- the person's own affairs (ADR-0123 D-11): their memos, messages and notifications, those they let her look through. A model of this computer only, and only the passages
    // that hold the words of the question, which the panel shows before anything is asked --------------------------------------------------------------------------------------

    readonly property alias places: affairs.places
    readonly property bool looksThrough: affairs.on && !root.ofAffairs && Models.takes("own", "")

    function lookThrough(): void {
        if (!root.looksThrough || !root.open || SessionState.refuses(root.kind))
            return;
        root.offered = null;
        root.note = "";
        // A file that is still being read would come in their place.
        fileText.stop();
        root.given = {kind: "own", name: root.words.affairs, path: "", file: null, text: "", words: 0, start: root.words.looking};
        affairs.look();
    }

    Affairs {
        id: affairs
        // One of them turned off, or a phone gone: what was read before that is dropped.
        onPlacesChanged: if (root.ofAffairs)
            root.given = null
        onCame: (items, late) => {
            if (!root.ofAffairs || !root.reading)
                return;
            root.note = items.length === 0 && !late ? root.words.empty : late ? root.words.late : "";
            if (items.length === 0)
                root.given = null;
            else
                fileText.open(Passages.openOwn(items));
        }
    }

    function release(): void {
        const tap = holding.running, tapped = root.tapped;
        holding.stop();
        root.tapped = null;
        nearer.release();
        if (!tap)
            microphone.stop();
        else if (root.wasOpen)
            Popups.close();
        else if (tapped !== null)
            tapped();
    }

    Timer {
        id: holding
        interval: Tokens.joseHoldMs
        onTriggered: {
            const tapped = root.tapped;
            root.tapped = null;
            // The microphone does not hear José.
            aloud.stop();
            // With a text, or something that waits there, she listens in her panel; else by the Dock.
            if (nearer.waits && nearer.want.given !== null)
                root.fromNear();
            else if (!root.open && !root.beside && root.given === null && root.draft === "" && !root.waiting && microphone.able)
                root.rise();
            else if (tapped !== null)
                tapped();
            microphone.start();
        }
    }

    readonly property alias voice: microphone

    // The microphone of the panel: it opens it, and closes it when it is open.
    function speak(): void {
        aloud.stop();
        if (microphone.phase === "listening")
            microphone.stop();
        else
            microphone.start();
    }

    Voice {
        id: microphone
        panel: root.open || root.rises || root.riseGuards
        // Said at once when the tool is done; the draft follows the field (`wrote` comes before it).
        onPhaseChanged: if (phase === "")
            Qt.callLater(root.heard)
    }

    // ---- from anywhere (ADR-0127 D-9; docs/specs/jose.md section 14) --------------------------------------------------------------------------

    // Her key held, she rises by the Dock of the display in use and listens there, without her panel (Rise.qml). What a rule understands is done as soon as the words are there, and her answer
    // stays a moment; anything else waits for Return, and goes on in her panel.

    property bool rises: false
    // The display she stands on.
    property string risen: ""
    // She has answered, or nothing was heard: the keyboard is the window's again.
    property bool riseDone: false
    // Her answer is the last exchange.
    property bool riseAnswered: false
    // What was written was read once: what the person changes in it waits for Return.
    property bool riseHeard: false
    // She is done, and the dictation tool may not be: it can still write, or end with its Return. The keys reach nobody until it has ended, and never the window behind.
    property bool riseGuards: false
    // The keyboard of the session is hers (RiseWindow.qml).
    readonly property bool riseHolds: root.rises && !root.riseDone || root.riseGuards

    function rise(): void {
        if (SessionState.refuses("jose rise") || SessionState.refusesUnderSheet("jose rise"))
            return;
        nearer.forget();
        Popups.close();
        root.riseGuards = false;
        root.forgetNote();
        root.offered = null;
        root.note = "";
        root.unseen = false;
        root.riseDone = false;
        root.riseAnswered = false;
        root.riseHeard = false;
        root.risen = Compositor.activeScreenName;
        root.rises = true;
        FocusReturn.opened(root.kind);
        root.opened();
        Models.look();
    }

    // She goes down. What was written stays for her panel.
    function sink(): void {
        if (!root.rises)
            return;
        if (!root.riseDone)
            root.letGo(true);
        root.rises = false;
    }

    // The keyboard goes back to the window, once the dictation tool has ended; at once when another surface takes it. `leaves`: what it writes is not wanted any more, and she stays until it has ended.
    function letGo(leaves: bool): void {
        if (microphone.holdsReturn() && !root.riseTaken()) {
            if (leaves)
                microphone.cancel();
            root.riseGuards = true;
            return;
        }
        root.freeKeys();
    }
    function freeKeys(): void {
        root.riseGuards = false;
        FocusReturn.closed(root.kind, true);
    }
    function riseTaken(): bool {
        return root.open || Popups.active || SessionState.sheetOpen || SessionState.locked;
    }
    // Another surface has the keyboard.
    function makeRoom(): void {
        root.sink();
        if (root.riseGuards)
            root.freeKeys();
    }
    Timer {
        interval: Tokens.joseRiseGuardMs / 20
        repeat: true
        running: root.riseGuards
        onTriggered: if (!microphone.holdsReturn())
            root.freeKeys()
    }
    // It never says that it has ended (its program stopped as it wrote): it is told to, and the keyboard goes back in every case.
    Timer {
        interval: root.riseDone ? Tokens.joseRiseGuardMs : root.riseGuardMost
        running: root.riseGuards
        onTriggered: {
            microphone.cancel();
            root.freeKeys();
        }
    }
    // Nobody speaks and nobody types: she does not keep the keyboard of the session for that.
    property int riseIdleMs: Tokens.joseRiseIdleMs
    // How long the keys reach nobody after Escape, at the most: as long as a dictation tool has to write.
    property int riseGuardMost: Tokens.joseVoiceWriteMs
    Timer {
        id: idle
        interval: root.riseIdleMs
        running: root.rises && !root.riseDone && microphone.phase === ""
        onTriggered: root.sink()
    }

    // Escape, or a press anywhere else: what was said is not wanted. Once more, and the window has the keyboard, whatever the dictation tool still writes.
    function giveUp(): void {
        if (!root.rises) {
            if (root.riseGuards)
                root.freeKeys();
            return;
        }
        root.sink();
        if (!root.riseAnswered)
            root.draft = "";
    }

    // The words are there.
    function heard(): void {
        if (!root.rises || root.riseDone || root.riseHeard)
            return;
        if (root.draft.trim() === "") {
            if (microphone.phase === "")
                root.settle(false);
            return;
        }
        root.riseHeard = true;
        // (where it goes shows from now on)
        root.placeSince = Date.now();
        if (known.forPanel(root.draft.trim()))
            root.riseOn();
        else if (root.know())
            root.settle(true);
    }

    function settle(answered: bool): void {
        root.riseAnswered = answered;
        root.riseDone = true;
        root.letGo(false);
    }

    // Return, or the button: the place it goes to stands beside it.
    function riseEnter(): void {
        if (!root.rises || root.riseDone || root.draft.trim() === "" || microphone.holdsReturn())
            return;
        if (!known.forPanel(root.draft.trim()) && root.know()) {
            root.settle(true);
            return;
        }
        // (a Return that was on its way when the place it goes to was written there)
        if (!root.tooSoon(root.placeSince))
            root.riseOn();
    }

    // It goes on in her panel.
    function riseOn(): void {
        root.show();
        if (!root.open)
            return;
        root.placeSince = 0;
        root.submit();
    }

    // A tool that does not say when it has written: its words have not changed for a moment.
    readonly property bool riseWrites: root.rises && !root.riseDone && !root.riseHeard && microphone.phase === "writing" && root.draft !== ""
    onRiseWritesChanged: if (!root.riseWrites)
        resting.stop()
    Timer {
        id: resting
        interval: Tokens.joseRiseRestMs
        onTriggered: root.heard()
    }

    // Another surface that takes the keyboard, her panel included, or the sheet of a password: she makes room.
    Connections {
        target: Popups

        function onActiveChanged(): void {
            if (Popups.active)
                root.makeRoom();
        }
    }
    Connections {
        target: FocusReturn

        function onSurfaceOpened(name: string): void {
            if (name !== root.kind)
                root.makeRoom();
        }
    }
    Connections {
        target: SessionState

        function onSheetOpenChanged(): void {
            if (SessionState.sheetOpen)
                root.makeRoom();
        }
        function onLockedChanged(): void {
            if (SessionState.locked)
                root.makeRoom();
        }
    }

    // ---- her notes (ADR-0127 D-9) --------------------------------------------------------------------------------------------------------------

    // A banner with her portrait, which is in the Feed only as long as it shows. A press on it opens her panel; `button`: {text, run}, null for none. `always`: it tells what the person has just asked
    // for, so it shows under Calm too.
    property string noteKey: ""
    function tell(title: string, detail: string, button: var, always: bool): void {
        root.forgetNote();
        root.noteKey = Notifications.postJose(title, detail, button, root.show, always);
    }
    function forgetNote(): void {
        const key = root.noteKey;
        root.noteKey = "";
        if (key !== "")
            Notifications.clear(key);
    }
    Connections {
        target: Notifications

        function onBannerGone(key: string): void {
            if (key !== root.noteKey)
                return;
            root.noteKey = "";
            Qt.callLater(Notifications.clear, key);
        }
    }

    // A message that did not leave is said where the person is, once its card is not under their eyes, and stays among the notifications until it is read.
    Connections {
        target: Letter

        function onEnded(id: int, gone: bool): void {
            const it = Letter.all[id];
            if (!gone && (!root.open || it.left))
                Notifications.postJose(qsTr("Your message to %1", "a person").arg(it.to.name), Letter.told(id), null, root.show, true);
        }
    }

    // What was asked shows itself: her panel makes room, and a note says what was done, with its Undo.
    signal folded
    function fold(): void {
        // (by the Dock she is in nobody's way, and her answer stands there)
        if (root.rises)
            return;
        const e = root.last, undo = e?.actions.find(a => a.id === "undo");
        Popups.close();
        root.folded();
        if (undo === undefined)
            return;
        const done = (e.card?.rows ?? []).filter(r => r.state === "done").map(r => r.title);
        const title = done.length === 1 ? done[0] : e.lead !== "" ? e.lead : e.message;
        root.tell(title, done.length === 1 ? "" : done.length > 1 ? done.join(", ") : Logic.start(e.text), {text: undo.text, run: root.takeBack}, true);
    }

    function takeBack(): void {
        root.since = 0;
        root.run("undo");
        root.tell(root.last.lead !== "" ? root.last.lead : root.last.message, "", null, true);
    }

    Selected {
        id: selected
        onCame: (text, isNew, was) => {
            // The window behind is known for sure once the panel is open (`opened`). A text that was the person's own, or a password, when it was seen before is still that over any other window.
            // A new one, with a password manager in front since the last reading, may be a password: it stays on this computer, and does not go along by itself.
            const near = was === "near" || was === "" && root.nearPasswords;
            const is = root.overPasswords ? "secret" : near ? "near" : was === "own" || was === "secret" ? was : Logic.kindOf(root.frontAppId);
            selected.seenKind = is;
            root.nearPasswords = false;
            // Not a text she comes beside: her panel, as without one.
            if (nearer.waits && !(is !== "secret" && !near && (isNew || selected.asked)))
                nearer.gone();
            if (!root.open && !nearer.waits && root.tapped === null)
                return;
            if (is === "secret") {
                root.note = root.overPasswords ? root.words.holdsPasswords : root.words.secret;
                return;
            }
            const given = {kind: near ? "own" : is, near: near, from: was === "own" || was === "near" ? "?" : root.frontAppId, text: text, name: root.words.selected, words: Logic.words(text), start: Logic.start(text)};
            if (nearer.waits) {
                nearer.takes(given);
                return;
            }
            if (selected.asked || isNew && !near && root.given === null)
                root.given = given;
            else if (root.given === null || root.given.text !== text)
                root.offered = given;
        }
        onMissed: why => {
            if (nearer.waits)
                nearer.gone();
            if (root.open || root.tapped !== null)
                root.note = why === "long" ? root.words.tooLong.arg(Number(Texts.MAX_TEXT).toLocaleString(Qt.locale(), "f", 0)) : why === "secret" ? root.words.secret : root.words.nothing;
        }
    }

    function useOffered(): void {
        root.given = root.offered;
        root.offered = null;
    }

    // qs ipc call jose <press|release|toggle>: Super+Shift+Space (bindings.lua), `toggle` where Hyprland has no event dispatcher; <selected|about PATH>: Ask José… in the menus of the
    // apps (apps/shellcall.h). They open the panel, and send nothing to a model. `beside` is a button of the capsule that an app has beside a selection (ADR-0127 D-7): what it asks goes to a
    // model of this computer at once, and is shown whole first when a service answers. None of them answers the one that calls.
    IpcHandler {
        target: "jose"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function press(): void {
            root.press();
        }

        function release(): void {
            root.release();
        }

        function toggle(): void {
            root.toggle();
        }

        function selected(): void {
            root.askSelected();
        }

        function about(path: string): void {
            root.askAbout(path);
        }

        function beside(what: string, x: int, y: int, top: int, writes: bool): void {
            root.askBeside(what, x, y, top, writes);
        }

        // Settings > José: what she keeps, as JSON, and one of them forgotten by its number, or all of them ("all"). "locked" under the lock: nothing of it is said there.
        function kept(): string {
            return SessionState.refuses("jose kept") ? "locked" : JSON.stringify(known.keptItems);
        }

        function forget(id: string): string {
            if (SessionState.refuses("jose forget"))
                return "locked";
            known.forgetKept(id);
            return JSON.stringify(known.keptItems);
        }
    }

    // ---- what the person gives her from the panel ------------------------------------------------------------------------------------------

    readonly property var gives: [
        {id: "file", text: qsTr("A File…"), iconName: "document", enabled: gift.chooser !== ""},
        {id: "screen", text: qsTr("A Part of the Screen…"), iconName: "capture-selection", enabled: gift.screenReady},
        {id: "selection", text: qsTr("The Selected Text"), iconName: "clipboard"}
    ].concat(root.looksThrough ? [{separator: true}, {id: "affairs", text: qsTr("My Things", "memos, messages and notifications the person lets José look through"), iconName: "search"}] : [])

    function give(what: string): void {
        if (SessionState.refuses("jose give"))
            return;
        root.note = "";
        root.sink();
        if (what === "file") {
            gift.file_(root.words.chooseFile);
        } else if (what === "screen") {
            Popups.close();
            gift.screen();
        } else if (what === "selection") {
            if (root.overPasswords)
                root.note = root.words.holdsPasswords;
            else
                selected.read(true);
        } else if (what === "affairs") {
            root.lookThrough();
        }
    }

    Give {
        id: gift
        onFile: path => root.askAbout(path)
        onText: text => {
            root.show();
            if (!root.open)
                return;
            root.offered = null;
            root.given = {kind: "given", from: "?", text: text, name: root.words.partOfScreen, words: Logic.words(text), start: Logic.start(text)};
        }
        onNothing: why => {
            if (why === "")
                return;
            root.show();
            root.note = why === "none" ? root.words.noText : why === "tool" ? root.words.noTool : why === "long" ? root.words.tooLong.arg(Number(Texts.MAX_TEXT).toLocaleString(Qt.locale(), "f", 0)) : root.words.notRead;
        }
    }

    // ---- asking ------------------------------------------------------------------------------------------------------------------------

    // Whether the button that sends does something with what is typed.
    readonly property bool sends: root.knows || !root.able && !Models.looking && root.asks && !root.reading || root.able && root.asks && !root.reading && root.chosen?.how !== "none"
    // José knows it by herself (Known.qml): nothing else is offered for it.
    readonly property var understood: root.given === null && root.draft.trim() !== "" ? known.read(root.draft.trim()) : null
    readonly property bool knows: root.understood !== null
    // The row of Search that would ask it says so too (InSearch.qml).
    function goesOut(sentence: string): bool {
        return known.goesOut(known.read(sentence.trim()));
    }

    // Return in the field: what José knows by herself, else the actions of a sentence that asks for some, else its answer.
    function submit(): void {
        if (root.know())
            return;
        if (!root.able && !Models.looking && root.asks && !root.waiting && !root.reading && !SessionState.refuses(root.kind))
            root.nobody();
        else if (root.actsFirst)
            root.act();
        else
            root.ask();
    }

    // What is typed is read by rule first (Known.qml, ADR-0127 D-1): no model, nothing sent. False when it is not read: a model may answer. Not for a sentence about a text that is given.
    function know(): bool {
        if (root.draft.trim() === "" || root.given !== null || root.waiting || SessionState.refuses(root.kind))
            return false;
        if (!root.replies(root.draft.trim(), known.read(root.draft.trim())))
            return false;
        root.draft = "";
        root.offered = null;
        known.go();
        return true;
    }
    // `read`: what she understood of it (Known.js), null for nothing.
    function replies(asked: string, read: var): bool {
        const answer = read !== null ? known.answer(read) : null;
        if (answer === null)
            return false;
        root.begin(Object.assign(root.exchange(asked, false), {at: "known", to: "", by: "", known: true, sent: ""}, answer));
        return true;
    }

    // A wait that an answer says (Answer.qml) is counted when it is pressed: `name`, what it is for, or "". What is typed meanwhile stays.
    function timer(minutes: int, name: string): void {
        if (root.waiting || root.tooSoon(root.since) || SessionState.refuses(root.kind))
            return;
        const asked = name === "" ? qsTranslate("Jose", "Timer: %1 min").arg(minutes) : Logic.fill(qsTranslate("Jose", "Timer: %1 min, %2", "a number of minutes; what it is for"), [minutes, name]);
        if (root.replies(asked, {what: "do", items: [{do: "timer", ms: minutes * 60000, label: name}]}))
            known.go();
    }

    // A passage of a file, where it stands (Quotes.qml): the Viewer opens on it, over what is there, and the conversation waits.
    function openPassage(path: string, quote: var): void {
        if (SessionState.refuses("jose passage"))
            return;
        Popups.close();
        root.folded();
        Apps.openPassage(path, quote.page, quote.text);
    }

    // Nobody answers: it is said in the conversation, where the question stays.
    function nobody(): void {
        const asked = root.draft.trim();
        root.draft = "";
        root.begin(Object.assign(root.exchange(asked, false), {at: "known", to: "", by: "", sent: "", state: "done", lead: root.words.nobodyLead, text: root.words.nobodyText, message: "",
            actions: [{id: "settings", text: root.words.settings}, {id: "web", text: root.words.web}]}));
    }

    Known {
        id: known
        front: root.front
        given: root.given !== null
        onCame: patch => {
            if (root.last?.known === true)
                root.patch(patch);
        }
        onFind: words => {
            root.sink();
            Popups.close();
            root.find(words);
        }
        onLeft: root.fold()
        onWanted: what => root.give(what)
        onAsks: (asked, read) => {
            if (root.replies(asked, read))
                known.go();
        }
    }
    // Search opens with these words (shell.qml).
    signal find(words: string)

    // Whether what is typed asks for actions, and the one it goes to is offered them (Say.js).
    readonly property bool acts: acting.wants(root.draft)
    // Whether they come before its answer. With a text beside it, it more likely asks about the text; and a sentence that came from Search to be asked is asked.
    readonly property bool actsFirst: root.acts && root.given === null && root.draft !== root.toAsk && acting.first(root.draft)
    property string toAsk: ""

    // A sentence that comes from Search (`by`: the way its row said, `whole`: the row showed all of it). It is asked at once when the person has read all of it and where it
    // goes; else it stands in the field, and Return sends it.
    function receive(text: string, to: string, act: bool, by: string, whole: bool): void {
        root.show();
        if (!root.open)
            return;
        root.given = null;
        root.draft = text;
        if (root.know())
            return;
        root.toAsk = act ? "" : text;
        root.placeSince = Date.now();
        if (root.waiting || root.to !== to || Models.local.by !== by || (to !== "" || by !== "") && !whole)
            return;
        // `front` first, for what the sentence calls "this window".
        root.opened();
        root.placeSince = 0;
        if (act && root.acts)
            root.act();
        else
            root.ask();
    }

    // A question of Search that is answered there (InSearch.qml), when the one that answers is still where the row said. False when something waits in her panel already.
    property bool inSearch: false
    function answerHere(text: string, to: string, by: string): bool {
        if (root.waiting || root.given !== null || root.draft !== "" || known.forPanel(text.trim()) || SessionState.refuses("jose search"))
            return false;
        root.sink();
        root.opened();
        root.draft = text;
        if (root.know())
            return true;
        const asked = root.last;
        if (root.to === to && Models.local.by === by) {
            root.placeSince = 0;
            root.ask();
        }
        root.draft = "";
        return root.last !== asked;
    }

    function refused(): bool {
        return !root.able || root.waiting || root.reading || root.chosen?.how === "none" || root.tooSoon(root.placeSince) || SessionState.refuses(root.kind);
    }

    function ask(): void {
        const asked = Ask.question(root.draft);
        if (asked === "" || root.refused())
            return;
        const given = root.given, chosen = root.chosen;
        const e = root.exchange(asked, false);
        e.kind = root.subject;
        if (chosen !== null) {
            // The request as it was measured (docs/specs/text-commands.md section 7), without the fixed instruction. A later question chooses its own passages.
            const mine = Texts.own(Qt.locale().name);
            e.body = root.ofAffairs ? Passages.requestOwn(asked, chosen.passages, mine, affairs.day(Date.now()), affairs.words.me) : Passages.request(asked, chosen.passages, mine);
            e.given = {name: given.name, words: given.words, text: fileText.quotes(chosen, null).map(q => q.head + "\n" + q.text).join("\n\n"), passages: chosen, path: given.path ?? ""};
            e.brief = false;
        } else if (given !== null) {
            e.body = Logic.about(asked, given.text);
            e.given = {name: given.name, words: given.words, text: given.text};
        }
        root.leave(e);
    }

    // One of `commands` on the whole of the given text (ADR-0094 D-12), with the request that was measured. What was said before does not go with it.
    function command(what: string, to: string): void {
        const text = root.givenText;
        if (text === "" || root.refused())
            return;
        const e = root.exchange(TextWords.title(what, to), false);
        e.kind = root.subject;
        e.body = Texts.request(what, to, text);
        e.given = {name: root.given.name, words: root.given.words, text: text};
        e.room = Texts.room(what, text);
        e.brief = false;
        e.alone = true;
        e.tongue = what === "translate" || what === "explain" ? to : "";
        e.fixes = what === "correct" || what === "soften";
        root.leave(e);
    }

    // `e` goes where it says, or is shown first.
    function leave(e: var): void {
        root.draft = "";
        // A file stays beside the field: the next question is about it too, until the person takes it away.
        if (!root.ofFile)
            root.given = null;
        root.offered = null;
        // A text that is not the person's own typing is read whole before a company gets it (Q-183).
        if (ModelsJs.shownFirst(e.kind, e.to, e.by, e.given === null)) {
            root.begin(Object.assign(e, root.review(e)));
            return;
        }
        root.begin(e);
        root.put();
    }

    // The given text of `e`, whole, before it leaves for where `e` says.
    function review(e: var): var {
        return {state: "review", text: e.given.text, message: Models.unsent(e.to), actions: [{id: "send", text: root.words.send}]};
    }

    function exchange(asked: string, act: bool): var {
        return {asked: asked, given: null, act: act, to: root.to, at: root.at, by: Models.local.by, state: "waiting", text: "", message: root.words.waiting,
            actions: [{id: "stop", text: root.words.stop}], sent: "", kind: "typed", body: asked, brief: true, alone: false, room: 0, terminal: root.terminal, quotesTitle: "", quotes: [], command: "",
            // The language of the answer when it is known ("" otherwise): a translation.
            tongue: "",
            // A correction: what it changes ({parts, back}, Changes.js), null for another answer or for a text written again; and whether it can take the place of the selected text.
            fixes: false, changes: null, replaces: false,
            // What José answered by herself (Known.qml): its heading, what it shows, and whether it came over the internet.
            known: false, lead: "", card: null, away: false,
            // Something she keeps went with it.
            knew: false,
            // When it was asked.
            began: Date.now()};
    }

    function begin(e: var): void {
        aloud.stop();
        asker.drop();
        acting.forget();
        // (an answer of her own forgets the one before by itself)
        if (!e.known)
            known.forget();
        root.forgetNote();
        root.past = Logic.shown(root.past, root.last);
        root.last = e;
        if (root.movedNote) {
            root.movedNote = false;
            root.note = "";
        }
        root.since = Date.now();
        root.copied = false;
    }

    function patch(p: var): void {
        if (root.last === null)
            return;
        const state = root.last.state, first = root.last.actions[0]?.id;
        root.last = Object.assign({}, root.last, p);
        if (root.last.state !== state || root.last.actions[0]?.id !== first)
            root.since = Date.now();
        // The answer is there, or it failed: folded, the menu bar says so.
        if (state === "waiting" && root.last.state !== "waiting")
            root.ready();
    }

    // The answer is there, or it failed. Folded, the menu bar says so; one that was waited for long is told by a note too, not while Calm is on.
    function ready(): void {
        root.unseen = root.shownAs === "" && !root.rises && !root.inSearch && !SessionState.locked;
        if (root.unseen && !root.last.stopped && !Notifications.silenced && Date.now() - root.last.began >= Tokens.joseAnnounceMs)
            root.tell(root.last.state === "failed" ? root.words.noAnswer : root.words.answerReady, Logic.start(root.last.asked), null, false);
    }

    // Puts the last exchange where it said, with what was said before to that same place.
    function put(): void {
        aloud.stop();
        const e = root.last;
        const service = Models.serviceOf(e.to);
        const turns = e.alone ? [] : Logic.carried(root.past, e.at, known.forgotAt);
        const sent = service !== null ? Logic.asText(turns, e.body) : e.body;
        root.patch({state: "waiting", text: "", message: root.words.waiting, actions: [{id: "stop", text: root.words.stop}], sent: e.given?.passages ? e.asked : e.body, turns: turns.length, quotes: [], command: ""});
        // What she keeps (Kept.qml) is the person's own: for a model of this computer alone, and where it goes is the one checked below (`by`).
        const kept = e.brief && e.given === null && ModelsJs.allows("own", e.to, e.by) ? known.along(e.asked) : [];
        root.patch({knew: kept.length > 0 || !e.alone && Logic.knew(root.past, e.at, known.forgotAt)});
        const room = Math.max(Logic.room(turns, e.body + kept.join("")), e.room);
        asker.put(Object.assign({kept: kept, kind: e.kind, service: service, text: sent, by: e.by, quick: true, brief: e.brief, terminal: e.terminal, turns: turns}, room > 0 ? {room: room} : {}),
            text => root.patch({text: Details.cleanText(text), message: ""}), (why, text, answer) => root.ended(why, Details.cleanText(text), answer, service));
    }

    // The answer ended. What came is kept, whatever the end.
    function ended(why: string, came: string, answer: string, service: var): void {
        const e = root.last;
        // In the place of a selected text, with the space that stood around it; a correction is told word by word. Cut short, it is no longer the whole text.
        const text = e.replaces && why === "done" && came !== "" ? Changes.within(e.given.text, came) : came;
        const changes = e.fixes && why === "done" && text !== "" ? Changes.between(e.given.text, text) : null;
        const whole = (why === "done" || why === "long") && text !== "";
        const actions = [];
        // In a terminal, what would run there by itself is not pasted: only one line, and Return stays the person's.
        const pastes = t => Clipboard.pasteReady && (!root.last.terminal || Logic.oneLine(t));
        const command = root.last.terminal && why === "done" ? Logic.command(answer, text) : "";
        // Never first: Return presses the first one, and what it pastes in a terminal is one Return away from running.
        if (command !== "" && command !== text) {
            actions.push({id: "copyCommand", text: root.words.copyCommand});
            if (pastes(command))
                actions.push({id: "pasteCommand", text: root.words.pasteCommand});
        }
        const same = changes !== null && !changes.whole && Changes.count(changes.parts) === 0;
        if (e.replaces && why === "done" && text !== "" && Clipboard.pasteReady && !same)
            actions.push({id: "replace", text: root.words.replace});
        if (text !== "") {
            actions.push({id: "copy", text: root.words.copy});
            if (!e.replaces && pastes(text))
                actions.push({id: "paste", text: root.words.paste});
        }
        const cited = whole && root.last.given?.passages ? fileText.cited(text, root.last.given.passages) : {title: "", quotes: []};
        if (!whole)
            actions.push({id: "again", text: root.words.again});
        if (ModelsJs.settled(why))
            actions.push({id: "settings", text: root.words.settings});
        const told = root.told(why, text === "", service);
        root.patch({changes: changes !== null && !changes.whole ? {parts: changes.parts, back: []} : null, text: text, state: whole || why === "stopped" ? "done" : "failed", message: told !== "" ? told : root.words.wrong, actions: actions, command: command,
            // The new way, when the message above names it.
            told: why === "moved" ? root.at : "",
            stopped: why === "stopped",
            quotesTitle: cited.title, quotes: cited.quotes});
        // The screen reader says the answer already. As it came: with the marks of its code, which is not said.
        if (whole)
            root.answered();
        if (whole && root.readsAloud)
            aloud.read(answer, root.last.tongue || Texts.written(text) || Texts.own(Qt.locale().name));
    }

    function told(why: string, empty: bool, service: var): string {
        return service !== null ? Models.serviceEndText(why, empty) : Models.endText(why, empty, Models.localPlace);
    }

    // ---- an answer read aloud (Aloud.qml): her own words, once they are all there. Never what she was given, never a list of actions --------------------------------------

    readonly property bool readsAloud: Settings.joseReadAloud && !Settings.screenReader
    onReadsAloudChanged: if (!root.readsAloud)
        aloud.stop()
    readonly property alias speaking: aloud.speaking
    // The first button of the answer while it is said.
    onSpeakingChanged: {
        const others = (root.last?.actions ?? []).filter(a => a.id !== "quiet");
        root.patch({actions: root.speaking ? [{id: "quiet", text: root.words.quiet}].concat(others) : others});
    }

    function quiet(): void {
        aloud.stop();
    }

    // Read aloud when the person asks for it, whatever the setting says. Not beside a screen reader, which says it already.
    readonly property bool canRead: !Settings.screenReader && aloud.program !== "" && root.last !== null && root.last.state === "done" && !root.last.act && root.last.text !== ""
    function readLast(): void {
        if (root.canRead)
            aloud.read([root.last.lead, root.last.text].filter(t => t !== "").join("\n"), root.last.tongue || Texts.written(root.last.text) || Texts.own(Qt.locale().name));
    }

    Aloud {
        id: aloud
        onFailedChanged: if (failed)
            root.note = root.words.noVoice
    }

    Asking {
        id: asker
    }

    // ---- doing (Say.qml) --------------------------------------------------------------------------------------------------------------

    function act(): void {
        if (!root.acts || root.refused())
            return;
        const sentence = root.draft;
        acting.apps = StepWords.apps();
        root.draft = "";
        acting.start(Ask.question(sentence));
    }

    Say {
        id: acting
        model: Models.local.model
        service: root.to
        place: Models.placeOf(root.to)
        pages: StepWords.pages
        front: root.front
        describe: StepWords.describe
        menuApp: menus.app
        // Looked in only when their labels may go to the model that answers (Models.js).
        menuCommands: Models.takes("menus", root.to) ? menus.commands : []
        choose: command => menus.choose(MenusJs.key(command))
        onShown: level => root.begin(Object.assign(root.exchange(level.title, true), {state: level.state, message: level.message, actions: level.actions}))
        onChanged: patch => root.patch(patch)
        onAsked: request => asker.put(Object.assign({service: Models.serviceOf(root.last.to), by: root.last.by}, request), () => {}, (how, text, answer) => {
            acting.answered(how, answer, root.told(how, false, Models.serviceOf(root.last.to)));
            if (ModelsJs.settled(how))
                root.patch({actions: root.last.actions.concat([{id: "settings", text: root.words.settings}])});
        })
        // Not something to do after all: the same sentence as a question, in its place.
        onQuestion: text => {
            root.last = null;
            root.draft = text;
            root.placeSince = 0;
            root.ask();
        }
        onKeep: text => root.keep(text)
        onLeft: root.fold()
    }

    // The menus of the window the panel opened over.
    Menus {
        id: menus
        on: root.open
        window: root.front
    }

    // The list that ran last becomes a command, named in Search (Kept.qml): shell.qml opens it there.
    signal keep(text: string)

    // ---- the buttons ------------------------------------------------------------------------------------------------------------------

    // A button of the last exchange, by a click or by Return in the empty field.
    function run(id: string): void {
        const e = root.last;
        if (e === null || !e.actions.some(a => a.id === id) && !(e.card?.rows ?? []).some(x => x.button?.id === id))
            return;
        if (id === "stop") {
            asker.stop();
            return;
        }
        if (id === "quiet") {
            root.quiet();
            return;
        }
        if (root.tooSoon(root.since) || SessionState.refuses(root.kind))
            return;
        if (e.known && id === "again") {
            root.last = null;
            root.draft = e.asked;
            root.know();
            return;
        }
        if (id.startsWith("call:") && (Letter.early(0) || microphone.holdsReturn() || SessionState.refusesUnderSheet("jose call")))
            return;
        if (e.known && known.press(id))
            return;
        if (id === "web") {
            Popups.close();
            Apps.searchWeb(e.asked);
            return;
        }
        if (id === "settings") {
            root.openSettings();
            return;
        }
        if (id === "copy" || id === "paste" || id === "replace") {
            root.copiedBy = "copy";
            root.copy(e.text, id !== "copy");
            return;
        }
        if (id === "copyCommand" || id === "pasteCommand") {
            root.copiedBy = "copyCommand";
            root.copy(e.command, id === "pasteCommand");
            return;
        }
        if ((id === "again" || id === "ask") && e.given === null && root.at !== e.at && root.at !== e.told) {
            // It was asked of another place than this one (Models.destination): one press does not send it here. The question is in the field again, over where it goes now.
            const free = root.draft === "";
            if (free) {
                root.draft = e.asked;
                root.toAsk = id === "ask" || !e.act ? e.asked : "";
            }
            root.placeSince = Date.now();
            root.note = free ? root.words.moved.arg(Models.placeOf(root.to)) : root.words.movedAway;
            root.movedNote = true;
        } else if (e.act) {
            // Tried again: in the place of the one that failed.
            if (id === "again")
                root.last = null;
            acting.action(id);
        } else if (id === "send") {
            root.send();
        } else if (id === "again") {
            root.again();
        }
    }

    // The text that was read leaves for the place that was written over it, or not at all.
    function send(): void {
        const e = root.last;
        if (e.state !== "review")
            return;
        if (!Models.takes(e.kind, e.to)) {
            root.patch({state: "failed", text: "", message: root.told("absent", true, Models.serviceOf(e.to)), actions: [{id: "settings", text: root.words.settings}]});
            return;
        }
        root.put();
    }

    // Who answers, and what she needs for it.
    function openSettings(): void {
        Popups.close();
        SettingsApp.openSection("jose");
    }

    // The same question, to the same place or to the one its message named (`run`). A text that was given is read again first when that is another place.
    function again(): void {
        const e = root.last;
        if (!Models.takes(e.kind, root.to))
            return;
        const moved = e.at !== root.at;
        root.last = Object.assign({}, e, {to: root.to, at: root.at, by: Models.local.by});
        if (moved && e.given !== null && ModelsJs.shownFirst(e.kind, root.to, Models.local.by, false)) {
            root.patch(root.review(root.last));
            return;
        }
        root.put();
    }

    function stop(): void {
        asker.stop();
    }

    // New Conversation: nothing of the last one is left.
    function clear(): void {
        aloud.stop();
        asker.drop();
        acting.forget();
        known.forget();
        Letter.forget();
        root.past = [];
        root.last = null;
        root.given = null;
        root.offered = null;
        root.draft = "";
        root.note = "";
        root.unseen = false;
    }

    // The text goes to wl-copy on its standard input: the arguments of a process can be read by others. `paste`: the panel then folds, and it is pasted into the window it
    // opened over (ADR-0034 section 4). Asked over one window, an answer can be pasted into another: a terminal would run the lines of one that has several, so it is only copied.
    function copy(text: string, paste: bool): void {
        if (text === "" || copier.running)
            return;
        copier.target = paste ? Clipboard.pasteTarget : "";
        copier.refusal = Logic.oneLine(text) ? "" : /[\n\t]/.test(text) ? root.words.onlyCopied : root.words.hiddenSigns;
        copier.pending = text;
        copier.command = Apps.helperScoped(["wl-copy", "--type", "text/plain;charset=utf-8"], "Grassfield Jose copy");
        copier.stdinEnabled = true;
        copier.running = true;
    }

    Process {
        id: copier

        property string pending: ""
        // The window Paste was pressed over, "" for Copy.
        property string target: ""
        // Why a terminal does not get it, "" when it does.
        property string refusal: ""

        onStarted: {
            write(pending);
            pending = "";
            stdinEnabled = false; // the end of the text
        }
        onExited: exitCode => {
            pending = "";
            if (exitCode !== 0) {
                root.patch({message: root.words.notCopied});
                return;
            }
            root.copied = true;
            copiedTimer.restart();
            // The panel can be open over another window by now, or that one be known for a terminal a moment after the press.
            if (target === "" || root.shownAs === "" || Clipboard.pasteTarget !== target)
                return;
            if (root.terminal && refusal !== "") {
                root.patch({message: refusal});
                return;
            }
            Popups.close();
            Clipboard.pasteCopiedText();
        }
    }

    Timer {
        id: copiedTimer
        interval: Tokens.searchClipCopiedMs
        onTriggered: root.copied = false
    }

    // The lock folds the panel (Popups) and stops the answer that is being written; what was answered stays, behind it.
    Connections {
        target: SessionState

        function onLockedChanged(): void {
            root.lockChanged(SessionState.locked);
        }
    }

    function lockChanged(locked: bool): void {
        if (!locked)
            return;
        root.sink();
        aloud.stop();
        if (root.waiting) {
            asker.stop();
            root.patch({message: root.words.locked});
        }
        root.unseen = false;
    }
}
