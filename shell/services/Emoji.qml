pragma Singleton
pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.platform.shortcuts
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import "ClipboardLogic.js" as ClipLogic
import "EmojiLogic.js" as Logic

// Emoji & Characters (owner decision Q-25; ADR-0045 OC-3; docs/specs/clipboard.md "Emoji & Characters", ES-1 to ES-9):
// Ctrl+Super+Space (bindings.lua, IPC `emoji toggle`) and the input menu's Emoji & Characters… open Grassfield's character
// popover of the Overlay (popup kind "emoji", shell/overlay/EmojiPanel.qml) at the pointer, on the output under it. This service holds what the panel shows (Omarchy's own
// list, read at run time and never copied; Recently Used, kept private on the disk) and does what a choice asks: the panel
// closes, the clipboard helper lends the glyph to the clipboard for one paste (apps/clipboard-helper/src/insertion.h: it knows when the
// window has read it, and gives back what was copied before), FocusReturn gives the keyboard back to the window that was active when
// the panel opened, and once that window is active again it gets the paste's keys, as a paste from the clipboard history does
// (ADR-0034 section 4). Without the helper, emoji-insert.sh copies the glyph with wl-copy for the same keys, or types it with wtype
// (never Shift+Insert, which pastes the primary selection in foot and Chromium). A glyph no window took is said (Failures).
// The decisions are EmojiLogic.js's, unit-tested (tests/unit/tst_emoji.qml).
Singleton {
    id: root

    // "idle" (not read yet), "loading", "ready", "missing" (no usable list: the panel says "Emoji list not available").
    property string state: "idle"
    // Omarchy's entries as read, and the words of the session's language for them ({} until they are read, or for a language without any).
    property var entries: []
    property var wordsOf: ({})
    readonly property string language: Qt.locale().name.slice(0, 2)
    // What the panel shows: the entries with their words, then Characters.js's, and the categories [{id, start, end}] of the two
    // (EmojiLogic.withWords, categories, withCharacters).
    property var list: []
    property var groups: []
    // Each glyph's name in the session's language, else its first English keyword (EmojiLogic.keywordMap), for the cells' accessible names.
    property var keywords: ({})
    // The skin tone of the hands and people (0 none, 1 to 5; ES-11), kept with Recently Used, and the glyphs that have one.
    property int tone: 0
    property var withTones: new Set()
    // Recently Used, newest first (at most EmojiLogic.RECENTS_MAX), each without its tone.
    property var recents: []
    property bool recentsRead: false
    property bool recentsDirty: false
    // The panel is the Overlay's popup now.
    readonly property bool open: Popups.kind === "emoji"
    // The panel is asked for and the pointer's place is awaited (ES-1).
    property bool placing: false
    // The list is wanted (the first opening reads it; nothing is read before).
    property bool wanted: false

    readonly property string omarchyDir: Logic.omarchyPath(Quickshell.env("OMARCHY_PATH"))
    readonly property string dataPath: root.omarchyDir + "/shell/plugins/emojis/emojis.json"
    readonly property string recentsPath: Mode.stateDir + "/emoji-recents.json"

    // The window the panel opened over (lower-case hex, "" for none: the desktop or nothing) and whether Hyprland closed it since:
    // a new window can take its address, so a closed one never gets the glyph.
    property string target: ""
    property bool targetClosed: false
    // The glyph waiting for its window, {emoji, target, closed, lender}; the deadline passed; the last insertion's outcome (dev status).
    property var pendingInsert: null
    property bool insertExpired: false
    // The helper's process that lends the last glyph, until it gave the clipboard back (each one then serves the former copy by itself).
    property LenderProcess lending: null
    property string lastInsert: ""

    // The sections' titles (the tabs of ADR-0045 OC-3, the CLDR groups in everyday words): shown over the grid and in the
    // category bar's tooltips, and searched.
    readonly property var titles: ({
            recents: qsTr("Recently Used"),
            smileys: qsTr("Smileys & People"),
            animals: qsTr("Animals & Nature"),
            food: qsTr("Food & Drink"),
            activity: qsTranslate("Emoji", "Activity"),
            travel: qsTr("Travel & Places"),
            objects: qsTr("Objects"),
            symbols: qsTr("Symbols"),
            flags: qsTr("Flags"),
            letters: qsTr("Letters"),
            punctuation: qsTr("Punctuation"),
            currencies: qsTr("Currencies"),
            math: qsTr("Arrows & Mathematics"),
            all: qsTr("All")
        })

    // ---- Opening and closing (ES-1) ----

    function toggle(): void {
        if (root.open || root.placing) {
            root.placing = false;
            cursorLate.stop();
            if (root.open)
                Popups.close();
            return;
        }
        // Nothing opens over the lock screen (GF-116).
        if (SessionState.refuses("emoji"))
            return;
        root.load();
        root.placing = true;
        cursorLate.restart();
        if (!cursorQuery.running)
            cursorQuery.running = true;
    }

    // The pointer's place came (`p` {x, y} in layout coordinates, null when unknown): the panel opens under it on its output,
    // else centred on the active display. The window it opens over is remembered now, as FocusReturn remembers it.
    function place(p: var): void {
        if (!root.placing)
            return;
        root.placing = false;
        cursorLate.stop();
        if (SessionState.locked)
            return;
        root.cancelInsert("the panel opened again");
        root.target = root.currentTarget();
        // The windows' processes, for the insertion (Compositor.pidOf).
        Compositor.refreshToplevels();
        root.targetClosed = false;
        const screens = Screens.list.map(s => ({name: s.name, x: s.x, y: s.y, width: s.width, height: s.height}));
        const at = p ? Logic.pointerOn(screens, p.x, p.y) : null;
        if (at)
            Popups.open("emoji", at.name, at.x, at.y, "below", {flipY: at.y});
        else
            Popups.openCentered("emoji", {}, "");
    }

    // The window a choice goes to: the one FocusReturn will give the keyboard back to when another full-attention surface holds
    // it already (a menu the panel replaces), else the active window; never the desktop.
    function currentTarget(): string {
        if (FocusReturn.anyOpen())
            return FocusReturn.previous ? Logic.addressHex(FocusReturn.previous.address) : "";
        if (DesktopState.holdsKeyboard)
            return "";
        const active = Compositor.activeWindow();
        return active ? Logic.addressHex(active.address) : "";
    }

    Process {
        id: cursorQuery
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root.place(Logic.cursorPosition(text))
        }
    }

    // No answer from Hyprland in time: the panel opens all the same, centred.
    Timer {
        id: cursorLate
        interval: 500
        onTriggered: root.place(null)
    }

    // ---- Omarchy's list (ES-3, ES-4) ----

    function load(): void {
        root.wanted = true;
        if (root.state === "ready" || root.state === "loading")
            return;
        const again = root.state === "missing";
        root.state = "loading";
        if (again)
            dataFile.reload();
    }

    function takeData(text: string): void {
        const parsed = Logic.parse(text);
        root.entries = parsed;
        root.rebuild();
        root.state = parsed.length > 0 ? "ready" : "missing";
        if (parsed.length === 0)
            console.info("grassfield: Emoji & Characters: no emoji list at", root.dataPath);
        else if (root.groups[0].id === "all")
            console.info("grassfield: Emoji & Characters: the list's groups are not where they were, one group shown (" + parsed.length + " emoji)");
    }

    function rebuild(): void {
        const all = root.entries.length > 0 ? Logic.withCharacters(Logic.withWords(root.entries, root.wordsOf), Logic.categories(root.entries), root.language) : {list: [], cats: []};
        root.groups = all.cats;
        root.keywords = Logic.keywordMap(all.list);
        root.list = all.list;
    }

    // The words of the session's language beside the English ones (ES-5); the languages the shell speaks and Omarchy's list does not.
    FileView {
        id: wordsFile
        path: root.wanted && root.language === "fr" ? Quickshell.shellPath("services/emoji-words-fr.json") : ""
        printErrors: false
        onLoaded: {
            root.wordsOf = Logic.parseWords(wordsFile.text());
            root.rebuild();
        }
    }

    FileView {
        id: tonesFile
        path: root.wanted ? Quickshell.shellPath("services/emoji-tones.json") : ""
        printErrors: false
        onLoaded: root.withTones = Logic.parseTones(tonesFile.text())
    }

    // A glyph as it is drawn and inserted: in the person's skin tone when it has any.
    function shown(glyph: string): string {
        return Logic.toned(glyph, root.tone, root.withTones);
    }

    function setTone(tone: int): void {
        root.tone = Logic.cleanTone(tone);
        root.saveRecents();
    }

    FileView {
        id: dataFile
        path: root.wanted ? root.dataPath : ""
        printErrors: false
        onLoaded: root.takeData(dataFile.text())
        onLoadFailed: root.takeData("")
    }

    // ---- Recently Used (ES-8) ----

    function takeRecents(text: string): void {
        if (root.recentsRead)
            return;
        root.recentsRead = true;
        root.tone = Logic.parseTone(text);
        // A choice made before the file was read goes first (it is newer).
        let merged = Logic.parseRecents(text);
        const chosen = root.recents;
        for (let i = chosen.length - 1; i >= 0; i--)
            merged = Logic.addRecent(merged, chosen[i]);
        root.recents = merged;
        if (chosen.length > 0)
            root.saveRecents();
    }

    function saveRecents(): void {
        if (!root.recentsRead)
            return;
        if (recentsWriter.running) {
            root.recentsDirty = true;
            return;
        }
        recentsWriter.command = ["sh", Quickshell.shellPath("services/write-private.sh"), Mode.stateDir, root.recentsPath, Logic.serializeRecents(root.recents, root.tone)];
        recentsWriter.running = true;
    }

    FileView {
        id: recentsFile
        path: root.recentsPath
        printErrors: false
        onLoaded: root.takeRecents(recentsFile.text())
        onLoadFailed: root.takeRecents("")
    }

    // 0600 in a 0700 directory, atomically (the state files' convention, write-private.sh); a second change while it writes is
    // written after it.
    Process {
        id: recentsWriter
        onRunningChanged: {
            if (!running && root.recentsDirty) {
                root.recentsDirty = false;
                root.saveRecents();
            }
        }
    }

    // ---- A choice (ES-7) ----

    // `glyph` chosen in the panel (a click, Return): it goes first in Recently Used, the panel closes, and the glyph is inserted
    // once the window the panel opened over is active again.
    function choose(glyph: string): void {
        if (!root.open || !Logic.isGlyph(glyph))
            return;
        root.recents = Logic.addRecent(root.recents, glyph);
        root.saveRecents();
        const emoji = root.shown(glyph);
        const target = root.targetClosed ? "" : root.target;
        Popups.close();
        if (target === "") {
            root.lastInsert = "no window";
            Failures.report("emoji", emoji, "no window was active when the panel opened");
            return;
        }
        root.insertExpired = false;
        root.pendingInsert = {
            emoji: emoji,
            target: target,
            closed: false,
            lender: root.lend(emoji)
        };
        insertDeadline.interval = root.pendingInsert.lender !== null ? Logic.LEND_WAIT_MS : Logic.INSERT_WAIT_MS;
        insertDeadline.restart();
        insertWatch.restart();
    }

    // The helper takes the clipboard with the glyph while the keyboard goes back to the window; null when there is no display to give it (a
    // dev session without GRASSFIELD_CLIPBOARD_DISPLAY).
    function lend(emoji: string): LenderProcess {
        // The glyph before this one gives the former copy back first: the new process waits for it.
        if (root.lending !== null)
            root.lending.write("CANCEL\n");
        root.lending = null;
        if (Clipboard.display === "")
            return null;
        const process = lenderComponent.createObject(root, {
            emoji: emoji,
            command: Apps.helperScoped([Clipboard.tool, "--insert", emoji, "--display", Clipboard.display], "Grassfield Emoji & Characters")
        }) as LenderProcess;
        root.lending = process;
        process.running = true;
        return process;
    }

    component LenderProcess: Process {
        property string emoji: ""
        // The clipboard holds the glyph.
        property bool ready: false
    }

    Component {
        id: lenderComponent

        LenderProcess {
            id: lender
            stdinEnabled: true
            stdout: SplitParser {
                onRead: line => root.lenderSaid(lender, line)
            }
            onRunningChanged: {
                if (!lender.running)
                    root.lenderEnded(lender);
            }
        }
    }

    function lenderSaid(lender: LenderProcess, line: string): void {
        if (line === "READY") {
            lender.ready = true;
            if (root.pendingInsert !== null && root.pendingInsert.lender === lender) {
                // The window's time starts now.
                insertDeadline.interval = Logic.INSERT_WAIT_MS;
                insertDeadline.restart();
                root.insertTick();
            }
            return;
        }
        if (!line.startsWith("DONE"))
            return;
        if (root.lending === lender)
            root.lending = null;
        if (line === "DONE read") {
            root.lastInsert = "inserted";
            console.info("grassfield: emoji inserted");
        } else if (line === "DONE unread") {
            root.lastInsert = "not read";
            Failures.report("emoji", lender.emoji, "the window did not read the clipboard");
        }
    }

    // It ended: another copy took the clipboard, there was nothing to give back, or it could not work (no helper installed, an unsupported
    // compositor). Then the glyph goes the other way.
    function lenderEnded(lender: LenderProcess): void {
        const p = root.pendingInsert;
        if (root.lending === lender)
            root.lending = null;
        if (p !== null && p.lender === lender) {
            root.pendingInsert = Object.assign({}, p, {
                lender: null
            });
            insertDeadline.interval = Logic.INSERT_WAIT_MS;
            insertDeadline.restart();
        }
        lender.destroy();
    }

    function cancelInsert(why: string): void {
        insertWatch.stop();
        insertDeadline.stop();
        const p = root.pendingInsert;
        root.pendingInsert = null;
        if (p === null)
            return;
        if (p.lender !== null)
            p.lender.write("CANCEL\n");
        if (why === "")
            return;
        root.lastInsert = why;
        if (why === Logic.LATE)
            Failures.report("emoji", p.emoji, why);
        else
            console.info("grassfield: emoji not inserted:", why);
    }

    function insertTick(): void {
        const p = root.pendingInsert;
        if (p === null) {
            insertWatch.stop();
            return;
        }
        const active = Compositor.activeWindow();
        const step = Logic.insertStep({
            locked: SessionState.locked,
            rememberedAddress: p.target,
            activeAddress: active ? active.address : "",
            closedSinceOpen: p.closed,
            otherSurfaceOpen: FocusReturn.anyOpen(),
            ready: p.lender === null || p.lender.ready,
            expired: root.insertExpired
        });
        if (step === "wait")
            return;
        if (step !== "send") {
            root.cancelInsert(step);
            return;
        }
        root.pendingInsert = null;
        insertWatch.stop();
        insertDeadline.stop();
        if (p.lender !== null) {
            // The window's process: a read by any other (an input method keeps every copy) is not the paste. Said before the keys go: the
            // window may read before a line written after them.
            p.lender.write("SENT " + (active ? Compositor.pidOf(Compositor.focusedToplevel) : 0) + "\n");
            if (!Compositor.dispatchRequest(ClipLogic.pasteRequest(p.target))) {
                p.lender.write("CANCEL\n");
                root.lastInsert = "not sent";
                Failures.report("emoji", p.emoji, "the paste could not be sent");
            }
            return;
        }
        if (inserter.running) {
            root.lastInsert = "busy";
            Failures.report("emoji", p.emoji, "the previous insertion is still running");
            return;
        }
        const command = Logic.insertCommand(p.emoji, Quickshell.shellPath("services/emoji-insert.sh"));
        if (command.length === 0)
            return;
        inserter.emoji = p.emoji;
        inserter.target = p.target;
        inserter.command = command;
        inserter.running = true;
    }

    // Checks every INSERT_POLL_MS whether the window is active again (FocusReturn's request lands after the overlay let go).
    Timer {
        id: insertWatch
        interval: Logic.INSERT_POLL_MS
        repeat: true
        onTriggered: root.insertTick()
    }

    // The window did not come back, or the helper did not take the clipboard, in time: one last check drops the glyph.
    Timer {
        id: insertDeadline
        interval: Logic.INSERT_WAIT_MS
        onTriggered: {
            root.insertExpired = true;
            root.insertTick();
        }
    }

    // Without the clipboard helper: emoji-insert.sh, which copies the glyph with wl-copy, else types it with wtype, else does nothing (it
    // prints which; the glyph is an argument, never script text). Once copied, the window gets the same paste's keys as above, by its
    // address (ClipboardLogic.pasteRequest checks that it is still the active one).
    Process {
        id: inserter
        property string emoji: ""
        // The window the glyph goes to.
        property string target: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const how = text.trim();
                if (how === "copied" && !Compositor.dispatchRequest(ClipLogic.pasteRequest(inserter.target))) {
                    root.lastInsert = "not sent";
                    Failures.report("emoji", inserter.emoji, "the paste could not be sent");
                    return;
                }
                root.lastInsert = how !== "" ? how : "sent";
                if (how === "missing")
                    Failures.report("emoji", inserter.emoji, "neither the clipboard helper, wl-copy nor wtype is installed");
                else
                    console.info("grassfield: emoji inserted through", how !== "" ? how : "an unknown command");
            }
        }
    }

    Connections {
        target: Compositor

        function onWindowClosed(address: string): void {
            if (address === root.target)
                root.targetClosed = true;
            const p = root.pendingInsert;
            if (p !== null && address === p.target)
                root.pendingInsert = Object.assign({}, p, {
                    closed: true
                });
        }
    }

    // The session locks: a panel being placed does not open, a glyph waiting for its window is dropped (Popups closes the panel).
    Connections {
        target: SessionState

        function onLockedChanged(): void {
            if (!SessionState.locked)
                return;
            root.placing = false;
            cursorLate.stop();
            root.cancelInsert("locked");
        }
    }

    // qs ipc call emoji <toggle|status>. toggle is Ctrl+Super+Space (bindings.lua); status is a test hook, refused outside a dev
    // session (it would tell another process what the user inserted).
    IpcHandler {
        target: "emoji"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function toggle(): void {
            root.toggle();
        }

        function status(): string {
            if (!Mode.dev)
                return Mode.refused;
            return JSON.stringify({
                state: root.state,
                open: root.open,
                entries: root.list.length,
                groups: root.groups.map(g => g.id + ":" + (g.end - g.start)),
                recents: root.recents.length,
                target: root.target !== "",
                pending: root.pendingInsert !== null,
                last: root.lastInsert
            });
        }
    }
}
