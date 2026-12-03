pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import qs.lib
import qs.services
import "WhatsNewLogic.js" as Logic

// What's New (cahier des charges section 6.11; ADR-0033 d.8; docs/specs/updates.md U40): after an update, the signed notes of
// the version now running, once, in a window on the main display (WhatsNewWindow.qml, built only then). The notes are the
// ones grassfield-update-check verified while the release was offered (software-update.json, SoftwareUpdate.file); they are
// kept in whats-new.json (Mode.stateDir, 0600, WhatsNewLogic) until the release runs. Absent or invalid notes: no window. It
// waits for the session to be unlocked, for no security sheet to hold the keyboard, and to settle; Continue (the button, Return, Esc, a click outside) presents them for
// good. A dev session reads its own state folder and SystemInfo's VERSION, as the rest of the shell does.
Scope {
    id: root

    // The UI language (Translator.language): the notes' French when it is French and the release has it.
    property string language: ""
    // The session lock owns the screen and the keyboard: nothing shows meanwhile.
    property bool locked: false
    // A polkit or secret sheet may hold the keyboard (SessionState.securityKeyboard, SessionState.authorizing): the window's
    // layer is Exclusive and the surface mapped last with Exclusive takes the keyboard, so the rest of a password would reach
    // the window, where Return is Continue (shell/capture/CaptureToolbar.qml keeps the same rule). Nothing shows meanwhile.
    property bool securitySheet: false
    // Either holds the window back; once both have gone, the session settles again.
    readonly property bool held: root.locked || root.securitySheet

    // The version this session runs (VERSION, as people read it); a test seam too.
    property string running: SystemInfo.grassfieldVersion
    readonly property string statePath: Mode.stateDir + "/whats-new.json"
    property var record: Logic.empty()
    property bool loaded: false
    // What would show now ({version, date, items}), or null.
    readonly property var view: root.loaded ? Logic.due(root.record, root.running, root.language, SoftwareUpdateLogic.displayVersion) : null
    // The session has settled since the shell started (or since the lock or a sheet went): the window does not pop up under a
    // login or a password being typed.
    property bool settled: false
    // The window is up; `built` keeps it until it has faded out.
    readonly property bool shown: root.view !== null && root.settled && !root.held
    property bool built: false
    // The main display's screen (MainDisplay), else the first one.
    readonly property var screen: Screens.list.find(s => s.name === MainDisplay.screenName) ?? (Screens.list.length > 0 ? Screens.list[0] : null)

    onShownChanged: {
        if (root.shown) {
            root.built = true;
            console.info("whats-new: presenting " + root.view.version + " (" + root.view.items.length + " new things)");
        }
    }

    onHeldChanged: {
        if (root.held) {
            root.settled = false;
            settle.stop();
        } else {
            settle.restart();
        }
    }

    // Continue: the version is presented; the window fades out and goes.
    function continued(): void {
        if (!root.shown)
            return;
        root.save(Logic.presented(root.record, root.running));
        console.info("whats-new: " + root.running + " presented");
    }

    // The window has faded out and given the keyboard back.
    function closedDown(): void {
        if (!root.shown)
            root.built = false;
    }

    function capture(): void {
        if (!root.loaded)
            return;
        const next = Logic.capture(root.record, SoftwareUpdateLogic.lastSuccess(SoftwareUpdate.file), SoftwareUpdateLogic.displayVersion);
        if (next !== root.record)
            root.save(next);
    }

    function save(next: var): void {
        root.record = next;
        if (stateFile.path !== "")
            stateFile.setText(Logic.serialize(next));
    }

    // Logic, not a design value: the desktop has a moment to come up before a window asks for attention.
    Timer {
        id: settle
        interval: 2000
        running: true
        onTriggered: root.settled = !root.held
    }

    Connections {
        target: SoftwareUpdate

        function onFileChanged(): void {
            root.capture();
        }
    }

    Process {
        id: prepare
        running: true
        command: ["sh", "-c", "umask 077; mkdir -p -m 700 \"$1\"; chmod 700 \"$1\"; [ -e \"$2\" ] || install -m 600 /dev/null \"$2\"; chmod 600 \"$2\"", "sh", Mode.stateDir, root.statePath]
        onRunningChanged: {
            if (!running)
                stateFile.path = root.statePath;
        }
    }

    FileView {
        id: stateFile
        printErrors: false
        atomicWrites: true
        onLoaded: {
            if (root.loaded)
                return;
            root.record = Logic.parse(stateFile.text());
            root.loaded = true;
            root.capture();
        }
        onLoadFailed: {
            if (root.loaded)
                return;
            root.loaded = true;
            root.capture();
        }
    }

    // The window while it is built (null otherwise; a test seam too).
    readonly property var window: windowLoader.item

    LazyLoader {
        id: windowLoader
        active: root.built && root.screen !== null

        WhatsNewWindow {
            controller: root
            screen: root.screen
            onGoneChanged: {
                if (gone)
                    root.closedDown();
            }
        }
    }
}
