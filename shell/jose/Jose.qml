pragma Singleton
pragma ComponentBehavior: Bound
import qs.platform
import qs.platform.shortcuts
import qs.lib
import qs.search
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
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
    onGivenChanged: {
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
    onDraftChanged: root.turn = 0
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
    // The panel is open.
    readonly property bool open: Popups.kind === root.kind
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

    // Who answers, for the session: a service the person pressed, here or in Search, else "", the model of this computer. A service never answers without that press: when the model of this
    // computer is gone, nobody does until the person chooses.
    property string wanted: ""
    readonly property string subject: root.given !== null ? root.given.kind : "typed"
    // The destinations this very text can go to (Models.destinations): a text that must stay here offers no service.
    readonly property var choices: Models.destinations(root.subject)
    readonly property string to: root.choices.some(c => c.id === root.wanted) ? root.wanted : ""
    readonly property bool able: root.choices.some(c => c.id === root.to)
    // Only services could answer, and the person pressed none of them.
    readonly property bool unchosen: !root.able && root.choices.length > 0 && !Models.local.looking
    // Once the model of this computer answered in the place of the service that was chosen, that service does not come back by itself either.
    onChoicesChanged: if (root.wanted !== "" && root.choices.some(c => c.id === "") && !root.choices.some(c => c.id === root.wanted))
        root.wanted = ""
    readonly property string place: root.choices.find(c => c.id === root.to)?.place ?? ""
    readonly property string at: ModelsJs.destination(root.to, Models.local.by)
    // The earlier questions that would go with the next one.
    readonly property var turns: Logic.carried(Logic.shown(root.past, root.last), root.at)
    // Since when the panel says `place`: a text does not go to a place that has just been written there.
    property double placeSince: 0
    onPlaceChanged: root.placeSince = Date.now()
    // Since when the last exchange shows its first button, the one Return presses: a Return that was on its way when it came is not for it.
    property double since: 0

    function choose(id: string): void {
        if (!root.waiting && root.choices.some(c => c.id === id))
            root.wanted = id;
    }

    function tooSoon(from: double): bool {
        const age = Date.now() - from;
        return age >= 0 && age < Tokens.panelAlertArmMs;
    }

    // In a binding, not in the functions: a function reached from a button of Grassfield.Ui would look its texts up in that file's context.
    readonly property var words: ({
            waiting: qsTr("Waiting for an answer…"),
            stop: qsTr("Stop"),
            quiet: qsTr("Stop Reading", "a button: the answer is being read aloud"),
            noVoice: qsTr("The answer could not be read aloud: no voice answered."),
            again: qsTr("Try Again"),
            copy: qsTr("Copy"),
            paste: qsTr("Paste"),
            send: qsTr("Send"),
            sendTo: qsTr("Send to %1", "%1: a company's name"),
            moved: qsTr("José answers from somewhere else now. Read where, under the field, then press Return."),
            movedAway: qsTr("José answers from somewhere else now, so nothing was sent."),
            wrong: qsTr("%1. A model can be wrong.", "under a whole answer; %1: where the question went, for example On this computer, with llama3.2"),
            notCopied: qsTr("The text could not be copied"),
            onlyCopied: qsTr("Copied, not pasted: this terminal would run its lines at once."),
            hiddenSigns: qsTr("Copied, not pasted: some of its signs do not show."),
            locked: qsTr("Stopped when the screen was locked"),
            selected: qsTr("Selected text"),
            tooLong: qsTr("The selected text is too long: a model gets %1 characters at most."),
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

    onOpenChanged: {
        if (!root.open) {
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
        if (!root.open)
            return;
        const target = FocusReturn.previous;
        root.front = target ? Minimized.normalizeAddress(target.address) : "";
        root.frontAppId = Compositor.toplevelByAddress(root.front)?.appId ?? root.frontAppId;
        Clipboard.watchTarget(target ? target.address : "");
    }

    // ---- her key (Super+Shift+Space), the voice, the selected text ----------------------------------------------------------------------

    // A tap opens the panel, at once, or folds it when it was open. Held, it opens the microphone of the dictation tool; let go, it closes it.
    property bool wasOpen: false

    // Nothing is read, neither a selection nor a file, while the screen is locked or a password sheet is open: here, askSelected and askAbout.
    function press(): void {
        if (SessionState.refuses("jose key") || SessionState.refusesUnderSheet("jose key"))
            return;
        root.wasOpen = root.open;
        holding.restart();
        if (root.open)
            return;
        // Before the panel takes the keyboard: some apps drop their selection with it.
        root.readSelected(root.appBehind(), false);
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
        root.show();
        if (!reads && root.open)
            root.note = root.passwordApps !== null ? root.words.holdsPasswords : asked ? root.words.nothing : "";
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
        const tap = holding.running;
        holding.stop();
        if (!tap)
            microphone.stop();
        else if (root.wasOpen)
            Popups.close();
    }

    Timer {
        id: holding
        interval: Tokens.joseHoldMs
        onTriggered: {
            // The microphone does not hear José.
            aloud.stop();
            microphone.start();
        }
    }

    readonly property alias voice: microphone

    Voice {
        id: microphone
        panel: root.open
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
            if (!root.open)
                return;
            if (is === "secret") {
                root.note = root.overPasswords ? root.words.holdsPasswords : root.words.secret;
                return;
            }
            const given = {kind: near ? "own" : is, near: near, from: was === "own" || was === "near" ? "?" : root.frontAppId, text: text, name: root.words.selected, words: Logic.words(text), start: Logic.start(text)};
            if (selected.asked || isNew && !near && root.given === null)
                root.given = given;
            else if (root.given === null || root.given.text !== text)
                root.offered = given;
        }
        onMissed: why => {
            if (root.open)
                root.note = why === "long" ? root.words.tooLong.arg(Number(Texts.MAX_TEXT).toLocaleString(Qt.locale(), "f", 0)) : why === "secret" ? root.words.secret : root.words.nothing;
        }
    }

    function useOffered(): void {
        root.given = root.offered;
        root.offered = null;
    }

    // qs ipc call jose <press|release|toggle>: Super+Shift+Space (bindings.lua), `toggle` where Hyprland has no event dispatcher; <selected|about PATH>: Ask José… in the menus of the
    // apps (apps/shellcall.h). They open the panel. None of them sends anything to a model, and none answers.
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
    }

    // ---- asking ------------------------------------------------------------------------------------------------------------------------

    // Return in the field: the actions of a sentence that asks for some, else its answer.
    function submit(): void {
        if (root.actsFirst)
            root.act();
        else
            root.ask();
    }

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
        root.toAsk = act ? "" : text;
        // Its row was the press on that service.
        root.wanted = root.choices.some(c => c.id === to) ? to : "";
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
            e.given = {name: given.name, words: given.words, text: fileText.quotes(chosen, null).map(q => q.head + "\n" + q.text).join("\n\n"), passages: chosen};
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
        const service = Models.serviceOf(e.to);
        return {state: "review", text: e.given.text, message: Models.unsent(service, Models.local.model),
            actions: [{id: "send", text: service !== null ? root.words.sendTo.arg(service.service.to) : root.words.send}]};
    }

    function exchange(asked: string, act: bool): var {
        return {asked: asked, given: null, act: act, to: root.to, at: root.at, by: Models.local.by, place: root.place, state: "waiting", text: "", message: root.words.waiting,
            actions: [{id: "stop", text: root.words.stop}], sent: "", kind: "typed", body: asked, brief: true, alone: false, room: 0, terminal: root.terminal, quotesTitle: "", quotes: [], command: "",
            // The language of the answer when it is known ("" otherwise): a translation.
            tongue: ""};
    }

    function begin(e: var): void {
        aloud.stop();
        asker.drop();
        acting.forget();
        root.past = Logic.shown(root.past, root.last);
        root.last = e;
        if (root.note === root.words.moved || root.note === root.words.movedAway)
            root.note = "";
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
            root.unseen = !root.open;
    }

    // Puts the last exchange where it said, with what was said before to that same place.
    function put(): void {
        aloud.stop();
        const e = root.last;
        const service = Models.serviceOf(e.to);
        const turns = e.alone ? [] : Logic.carried(root.past, e.at);
        const sent = service !== null ? Logic.asText(turns, e.body) : e.body;
        root.patch({state: "waiting", text: "", message: root.words.waiting, actions: [{id: "stop", text: root.words.stop}], sent: e.given?.passages ? e.asked : e.body, turns: turns.length, quotes: [], command: ""});
        const room = Math.max(Logic.room(turns, e.body), e.room);
        asker.put(Object.assign({kind: e.kind, service: service, text: sent, by: e.by, quick: true, brief: e.brief, terminal: e.terminal, turns: turns}, room > 0 ? {room: room} : {}),
            text => root.patch({text: Details.cleanText(text), message: ""}), (why, text, answer) => root.ended(why, Details.cleanText(text), answer, service));
    }

    // The answer ended. What came is kept, whatever the end.
    function ended(why: string, text: string, answer: string, service: var): void {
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
        if (text !== "") {
            actions.push({id: "copy", text: root.words.copy});
            if (pastes(text))
                actions.push({id: "paste", text: root.words.paste});
        }
        const cited = whole && root.last.given?.passages ? fileText.cited(text, root.last.given.passages) : {title: "", quotes: []};
        if (!whole)
            actions.push({id: "again", text: root.words.again});
        const told = service !== null ? Models.serviceEndText(why, text === "", service.service) : Models.endText(why, text === "", Models.localPlace);
        root.patch({text: text, state: whole || why === "stopped" ? "done" : "failed", message: told !== "" ? told : root.words.wrong.arg(root.last.place), actions: actions, command: command,
            // The new way, when the message above names it.
            told: why === "moved" ? root.at : "",
            quotesTitle: cited.title, quotes: cited.quotes});
        // The screen reader says the answer already. As it came: with the marks of its code, which is not said.
        if (whole)
            root.answered();
        if (whole && root.readsAloud)
            aloud.read(answer, root.last.tongue || Texts.written(text) || Texts.own(Qt.locale().name));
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
        place: root.place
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
            const service = Models.serviceOf(root.last.to);
            acting.answered(how, answer, service !== null ? Models.serviceEndText(how, false, service.service) : Models.endText(how, false, Models.localPlace));
        })
        // Not something to do after all: the same sentence as a question, in its place.
        onQuestion: text => {
            root.last = null;
            root.draft = text;
            root.placeSince = 0;
            root.ask();
        }
        onKeep: text => root.keep(text)
        onLeft: Popups.close()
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
        if (e === null || !e.actions.some(a => a.id === id))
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
        if (id === "copy" || id === "paste") {
            root.copiedBy = "copy";
            root.copy(e.text, id === "paste");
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
            root.note = free ? root.words.moved : root.words.movedAway;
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
            const service = Models.serviceOf(e.to);
            root.patch({state: "failed", text: "", message: service !== null ? Models.serviceEndText("absent", true, service.service) : Models.endText("absent", true, ""), actions: []});
            return;
        }
        root.put();
    }

    // The same question, to the same place or to the one its message named (`run`). A text that was given is read again first when that is another place.
    function again(): void {
        const e = root.last;
        if (!Models.takes(e.kind, root.to))
            return;
        const moved = e.at !== root.at;
        root.last = Object.assign({}, e, {to: root.to, at: root.at, by: Models.local.by, place: root.place});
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
            if (target === "" || !root.open || Clipboard.pasteTarget !== target)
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
        aloud.stop();
        if (root.waiting) {
            asker.stop();
            root.patch({message: root.words.locked});
        }
        root.unseen = false;
    }
}
