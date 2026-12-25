pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Grassfield.I18n
import Grassfield.Ui
import qs.lib
import "InputSource.js" as Logic

// Keyboard layout (input source) changes from the compositor, for the input source HUD of shell/osd (it shows the
// input source name when it changes). Event-driven (`activelayout`), never polls. Only a CHANGE of a layout the keyboard
// already had is announced (Logic.step): a session with one layout never shows anything. The name is shown in the shell's
// language: Hyprland names a layout by its English xkb description, layout-names.py reads xkeyboard-config's own translation
// of it (a helper process, once per name and language; the English name when there is none).
QtObject {
    id: root

    // The layout name now, as the compositor names it ("" until the first event).
    property string layoutName: ""
    property var memory: ({last: {}})

    // The layout changed to `name` (the HUD shows it), in the shell's language.
    signal layoutChanged(string name)

    // "<language>|<English name>" -> the translated name (a name the helper could not translate maps to itself).
    property var translated: ({})
    // The name the HUD is waiting for, when the helper is busy with an earlier one.
    property string wanted: ""
    property string asking: ""
    property string askingLanguage: ""
    // The longest the helper may take (a catalog on a stalled disk): then it is stopped and the English name is shown.
    property int helperTimeoutMs: 3000

    // Test hook: the same path as the compositor's event.
    function feed(data: string): void {
        const event = Logic.parse(data);
        if (!event)
            return;
        // A virtual keyboard (own keymap) is not an input source either: its events change nothing, as in the device list.
        if (Logic.untyped(event.keyboard))
            return;
        const next = Logic.step(memory, event);
        memory = next.state;
        // A keyboard without layout names (a virtual one with its own keymap) is not an input source: nothing changes.
        if (!Logic.named(event.layout))
            return;
        layoutName = event.layout;
        if (sources.length > 0)
            activeIndex = Logic.activeIndex(sources, names, event.layout, activeIndex);
        else
            refresh();
        if (next.show)
            announce(event.layout);
    }

    // Emits layoutChanged with the name in the shell's language: at once for English and for a name already looked up,
    // else once the helper has answered (the English name if it fails).
    function announce(english: string): void {
        const language = Translator.language;
        if (!Logic.needsLookup(language)) {
            layoutChanged(english);
            return;
        }
        const key = language + "|" + english;
        if (translated[key] !== undefined) {
            layoutChanged(translated[key]);
            return;
        }
        wanted = english;
        if (asking === "")
            ask();
    }

    // One helper at a time. A question asked while the previous helper has answered but not yet exited starts when it does.
    property bool startOnExit: false
    property string exitedFor: ""

    function ask(): void {
        asking = wanted;
        askingLanguage = Translator.language;
        lookup.command = ["python3", "-I", Quickshell.shellPath("platform/layout-names.py"), askingLanguage, asking];
        if (lookup.running)
            startOnExit = true;
        else
            lookup.running = true;
        helperTimeout.restart();
    }

    function answered(text: string): void {
        if (asking === "")
            return;
        helperTimeout.stop();
        const name = Logic.lookupResult(text, asking);
        const next = Object.assign({}, translated);
        next[askingLanguage + "|" + asking] = name;
        translated = next;
        const done = asking;
        asking = "";
        // The HUD shows the latest change only: a name asked for since replaces this one.
        if (wanted === done) {
            wanted = "";
            layoutChanged(name);
        } else if (wanted !== "") {
            announce(wanted);
        }
    }

    // ---- The input sources (the Input menu of the menu bar) ----------------------------------------------------------------
    // The sources Hyprland holds, [{layout, variant}], and the position of the one in use (-1 until the first event names it).
    // Read from the request socket (`j/devices`) at start, when the configuration is read again and when a layout event
    // arrives while the list is empty (a keyboard plugged in later); never polled. Without a compositor (no request socket)
    // the list stays empty and the Input menu is not shown.
    property var sources: []
    property var names: ({})
    property int activeIndex: -1
    readonly property bool available: Logic.menuShown(entries.length, true)
    readonly property string shortLabel: engine !== "" ? InputMethods.label(engine, engineLabel)
        : activeIndex >= 0 && activeIndex < sources.length ? Logic.label(sources[activeIndex], sources) : ""

    // ---- Input methods (ADR-0083) --------------------------------------------------------------------------------------------
    // Japanese, Chinese or Korean: fcitx5's own list (its profile, watched), which Omarchy installs and runs. They follow the layouts in
    // the menu and under the same keys. Which one is on: Omarchy's reader of fcitx5, a process started only while the profile has a
    // method (fcitx5 sends no signal for it, so the reader asks twice a second). Never in a dev session: fcitx5 is the owner's.
    readonly property string profilePath: Mode.dev ? "" : (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/fcitx5/profile"
    readonly property string readerPath: (Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy") + "/default/input-methods/indicator.py"
    property var profile: null
    property bool profileRead: false
    readonly property var engines: InputMethods.engines(profile)
    // The method that is on, "" while the keyboard types as its layout does; and fcitx5's label for it ("あ").
    property string engine: ""
    property string engineLabel: ""
    // The rows of the Input menu (Logic.entries) and the one in use.
    readonly property var entries: Logic.entries(sources, engines)
    readonly property int activeEntry: Logic.activeEntry(sources, engines, activeIndex, engine)

    function entryName(entry: var): string {
        return entry.kind === "method" ? qsTranslate("InputMethods", InputMethods.name(entry.id)) : nameOf(sources[entry.at]);
    }

    function readProfile(next: var): void {
        const had = engines.length > 0;
        profile = next;
        if (engine !== "" && engines.indexOf(engine) < 0)
            engine = "";
        // The keys are bound for a method when the configuration is read (bindings.lua): read again when the first one comes or the last goes.
        if (profileRead && had !== (engines.length > 0))
            SessionConfig.reload("input methods", Tokens.materialBlurAnswerMs);
        profileRead = true;
    }

    // Test hook too: a line of the reader.
    function readMethod(line: string): void {
        const state = Logic.parseMethodState(line);
        // Before any window has the focus fcitx5 names none: what was chosen stays.
        if (state === null || state.current === "")
            return;
        const next = engines.indexOf(state.current) >= 0 ? state.current : "";
        engineLabel = next !== "" ? state.label : "";
        // Each window has its own (fcitx5's rule): the bar follows, and nothing is announced for a window that comes to the front.
        engine = next;
    }

    // Turns a method on, or the plain keyboard back ("").
    function setEngine(id: string): void {
        const target = id !== "" ? id : InputMethods.direct(profile);
        if (target === "" || (id === "" && engines.length === 0))
            return;
        engineLabel = "";
        engine = id;
        Quickshell.execDetached(["fcitx5-remote", "-s", target]);
    }

    // The row at `index` of the menu.
    function selectEntry(index: int): void {
        const entry = entries[index];
        if (!entry)
            return;
        if (entry.kind === "method") {
            setEngine(entry.id);
            layoutChanged(entryName(entry));
            return;
        }
        const wasEngine = engine !== "";
        setEngine("");
        // Hyprland announces a layout that changes; coming back to the one that was there, it says nothing.
        if (wasEngine && entry.at === activeIndex)
            layoutChanged(entryName(entry));
        select(entry.at);
    }

    // From a menu that is closing.
    property int waitingEntry: -1

    function selectEntryLater(index: int): void {
        waitingEntry = index;
        entrySettle.restart();
    }

    property Timer entrySettle: Timer {
        interval: Tokens.focusReturnMenuActionSettleMs
        onTriggered: root.selectEntry(root.waitingEntry)
    }

    property FileView profileFile: FileView {
        path: root.profilePath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.readProfile(InputMethods.parseProfile(text()))
        onLoadFailed: root.readProfile(null)
    }

    property Process reader: Process {
        command: ["/usr/bin/python3", "-I", root.readerPath]
        running: root.engines.length > 0
        // It ends when its input closes.
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.readMethod(line)
        }
        // Quickshell's qmltypes name QProcess::ExitStatus without exporting it (metadata quirk).
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            // qmllint enable signal-handler-parameters
            if (root.engines.length > 0)
                root.readerAgain.restart();
        }
    }

    property Timer readerAgain: Timer {
        interval: 5000
        onTriggered: if (root.engines.length > 0)
            root.reader.running = true
    }

    // xkb's description of each source in the shell's language, {"fr": "Français", "us": "Anglais (États-Unis)"}; empty for English
    // and until layout-names.py has answered. DISPLAY ONLY: activeIndex matches Hyprland's English names (`names`).
    property var menuNames: ({})
    property bool menuStale: false

    function nameOf(source: var): string {
        return menuNames[Logic.sourceKey(source)] ?? Logic.sourceName(source, names);
    }

    // Asks layout-names.py for every source name in one run (a second helper next to the HUD's: the HUD asks one name at a time).
    function translateMenu(): void {
        const language = Translator.language;
        if (!Logic.needsLookup(language) || sources.length === 0 || Object.keys(names).length === 0) {
            menuNames = {};
            return;
        }
        if (menuLookup.running) {
            menuStale = true;
            return;
        }
        menuLookup.language = language;
        menuLookup.asked = sources;
        menuLookup.command = ["python3", "-I", Quickshell.shellPath("platform/layout-names.py"), language].concat(sources.map(s => Logic.sourceName(s, names)));
        menuLookup.running = true;
    }

    onSourcesChanged: translateMenu()
    onNamesChanged: translateMenu()

    property Connections languageWatch: Connections {
        target: Translator

        function onLanguageChanged(): void {
            root.translateMenu();
        }
    }

    property Process menuLookup: Process {
        property string language: ""
        property var asked: []

        stdout: StdioCollector {
            onStreamFinished: {
                if (root.menuLookup.language === Translator.language)
                    root.menuNames = Logic.parseTranslations(text, root.menuLookup.asked, root.names);
            }
        }
        // Quickshell's qmltypes name QProcess::ExitStatus without exporting it (metadata quirk).
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            // qmllint enable signal-handler-parameters
            if (root.menuStale) {
                root.menuStale = false;
                root.translateMenu();
            }
        }
    }

    // Makes the source at `index` the one in use on every keyboard (Hyprland: `switchxkblayout all`, a request, not a dispatcher).
    function select(index: int): void {
        const request = Logic.switchSource(sources, index);
        if (request === null)
            return;
        activeIndex = index;
        send(request, null);
    }

    // The previous or next source, around the layouts and the input methods (Ctrl+Space and Ctrl+Alt+Space with a method in use:
    // bindings.lua, shell/osd's "input" target; with layouts alone the keys ask Hyprland themselves).
    function stepSource(by: int): void {
        selectEntry(Logic.stepIndex(activeEntry < 0 ? 0 : activeEntry, entries.length, by));
    }

    function refresh(): void {
        send("j/devices", text => {
            const list = Logic.parseDevices(text);
            sources = list;
            if (list.length === 0)
                activeIndex = -1;
            else {
                // The name the keyboard reports now: the last event's name is stale after a reload (no event follows it).
                const active = Logic.parseActive(text);
                activeIndex = Logic.activeIndex(list, names, active !== "" ? active : layoutName, activeIndex);
            }
        });
    }

    // One connection per request (as SessionConfig's): the request, then the reply until Hyprland closes the connection;
    // `done(text)` gets it (null: nothing to read).
    function send(request: string, done: var): void {
        const path = Hyprland.requestSocketPath || "";
        if (path === "") {
            console.info("grassfield-shell: input sources: no Hyprland request socket (" + request + ")");
            return;
        }
        requestSocket.createObject(root, {"path": path, "request": request, "done": done});
    }

    property Component requestSocket: Component {
        Socket {
            id: sock

            property string request: ""
            property var done: null
            property string reply: ""
            property bool judged: false

            function finish(): void {
                if (sock.judged)
                    return;
                sock.judged = true;
                sock.answerTimeout.stop();
                sock.connected = false;
                if (sock.done)
                    sock.done(sock.reply);
                Qt.callLater(() => sock.destroy());
            }

            parser: SplitParser {
                splitMarker: ""
                onRead: data => sock.reply += data
            }
            onConnectedChanged: {
                if (connected) {
                    write(sock.request);
                    flush();
                    sock.answerTimeout.start();
                } else {
                    sock.finish();
                }
            }

            readonly property Timer answerTimeout: Timer {
                interval: root.helperTimeoutMs
                onTriggered: sock.finish()
            }

            // Judged after Quickshell's error handler has returned (closing from inside the signal crashes Quickshell 0.3.2).
            Component.onCompleted: {
                sock.error.connect(() => Qt.callLater(sock.finish));
                sock.connected = true;
            }
        }
    }

    property FileView namesFile: FileView {
        path: "/usr/share/X11/xkb/rules/base.lst"
        printErrors: false
        onLoaded: root.names = Logic.parseNames(text())
    }

    property Timer startRefresh: Timer {
        interval: 1
        running: true
        onTriggered: root.refresh()
    }

    property Process lookup: Process {
        stdout: StdioCollector {
            onStreamFinished: root.answered(text)
        }
        // A helper that cannot start (or dies) answers nothing: the English name, a moment after the exit (the output, when
        // there is any, arrives first).
        // Quickshell's qmltypes name QProcess::ExitStatus without exporting it (metadata quirk).
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            // qmllint enable signal-handler-parameters
            if (root.startOnExit) {
                root.startOnExit = false;
                root.lookup.running = true;
            } else {
                // The question this helper was running for, if nobody has answered it yet.
                root.exitedFor = root.asking;
                root.giveUp.restart();
            }
        }
    }

    property Timer helperTimeout: Timer {
        interval: root.helperTimeoutMs
        onTriggered: {
            if (root.asking === "")
                return;
            // Stopped: the next question starts when it has exited; this one is answered in English now.
            root.startOnExit = false;
            root.lookup.signal(15);
            root.answered("");
        }
    }

    property Timer giveUp: Timer {
        interval: 250
        onTriggered: {
            if (root.asking !== "" && root.asking === root.exitedFor)
                root.answered("");
        }
    }

    property Connections events: Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "activelayout")
                root.feed(event.data);
            // The configuration was read again (Settings changed the sources): the list and the position are asked again.
            else if (event.name === "configreloaded") {
                root.activeIndex = -1;
                root.refresh();
            }
        }
    }
}
