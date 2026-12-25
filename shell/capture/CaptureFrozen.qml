pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Grassfield.Ui
import qs.lib
import qs.platform
import qs.services
import "CaptureModel.js" as Model
import "CaptureFrozen.js" as Frozen

// The frozen screen (ADR-0066 D-1 and D-2, slices A5 and A6; spec docs/specs/capture-suite.md § 3.1): while the helper holds the
// frames it grabbed (CaptureState, phase "frozen"), every display shows its own picture, as it was when the key was pressed, and
// the person chooses on it: a drag takes an area, a click the window under the pointer, else the display; in the window mode only
// a window can be taken. The loupe follows the pointer. The answer goes to the helper (`choose`), which crops the frame it holds;
// Esc cancels. The keyboard works too: the arrows move the point by one device pixel (ten with Shift), Space starts an area and
// ends it, Return takes what the point is on.
//
// The same surface carries the frozen screen's tools (ADR-0079 section 3.2: Pick Color and Ruler; the helper's `freeze`, kind
// "tool"): FrozenTool on each display, with their bar. The helper is let go as soon as every display has its picture, so its frames
// leave the disk and a tool stays as long as it is used; another capture ends it before its picture is taken.
//
// Every display's surface is Exclusive while the pictures show, so the pointer reaches each of them (the compositor gives it to
// Exclusive layers alone while there is one) and a key pressed on any of them is the same key. Nothing opens or stays under the
// lock (`locked`; the helper is stopped as well, CaptureState.enforceLock), nor while a security sheet may hold the keyboard
// (SessionState.securityKeyboard): the frozen screen is given up then, so no part of a password reaches it.
Scope {
    id: root

    // The controller (Capture.qml): the windows of a display, and the tool the frozen screen was asked for.
    required property var controller
    // True while the session lock (or its transition) owns the screen (Capture.qml binds it).
    property bool locked: false

    // The frozen screen shown ({kind, mode, token, frames}, CaptureFrozen.follow), or null; the last token answered.
    property var session: null
    property string answered: ""
    readonly property bool open: root.session !== null
    readonly property bool tooling: root.session !== null && root.session.kind === "tool"
    // The tool in use ("color", "ruler"), the displays whose pictures are read, whether the helper was let go, and the colour copied.
    property string tool: ""
    property var loaded: ({})
    property bool released: false
    property bool copied: false
    // The display the pointer (or a key) was on last: its loupe is the one shown.
    property string active: ""

    onOpenChanged: {
        if (open) {
            settle.stop();
            CaptureState.frozenReady = false;
            FocusReturn.opened("frozen");
        } else {
            settle.restart();
            FocusReturn.closed("frozen", true);
        }
    }

    // Its surfaces left the screen: a picture of the screen may be taken (CaptureState.acknowledge).
    Timer {
        id: settle
        interval: Tokens.captureThumbnailSettleMs
        onTriggered: CaptureState.frozenReady = true
    }

    onLockedChanged: {
        if (locked)
            close();
    }

    Connections {
        target: CaptureState

        function onStateChanged(): void {
            root.follow();
        }
    }

    Connections {
        target: SessionState

        function onSecurityKeyboardChanged(): void {
            if (SessionState.securityKeyboard)
                root.answer("");
        }
    }

    // The one place that shows a frozen screen: refused while locked first, then while a security sheet may hold the keyboard. A
    // frozen state that cannot be shown (its frames do not read, a tool nobody asked for) is cancelled, so that the helper does
    // not wait for nothing. A tool that has its pictures outlives the helper's state.
    function follow(): void {
        if (CaptureState.phase === "frozen" && SessionState.refuses("frozen capture")) {
            close();
            return;
        }
        const state = CaptureState.state;
        if (Frozen.drawingsOwn(state, controller.tool)) {
            close(); // the pictures at these paths are Draw on Screen's now (CaptureDraw.follow)
            return;
        }
        const next = Frozen.follow(state, answered, controller.tool);
        if (next !== null && !SessionState.securityKeyboard) {
            if (session === null || session.token !== next.token) {
                close(); // another picture at the same path: the one shown is let go first
                active = Compositor.activeScreenName;
                Compositor.refreshToplevels();
                tool = next.tool;
                session = next;
            }
            return;
        }
        if (state.phase === "frozen" && state.token !== "" && state.token !== answered)
            give(state.token, "");
        // A tool stays once the helper is let go, until the next capture: it is of the screen, never of the tool.
        if (!released || state.phase === "shooting")
            close();
    }

    function close(): void {
        session = null;
        loaded = {};
        released = false;
        copied = false;
        farewell.stop();
    }

    function give(token: string, geometry: string): void {
        answered = token;
        CaptureState.choose(token, geometry);
    }

    // The choice ("X,Y WxH", or "" to cancel): the pictures go at once, the helper finishes the capture.
    function answer(geometry: string): void {
        if (session === null)
            return;
        const token = session.token;
        const waiting = !released;
        close();
        if (waiting)
            give(token, geometry);
    }

    // A tool's display has its picture: the helper is let go once all have (a frame whose display went away counts for none).
    function noteLoaded(name: string): void {
        if (!tooling || released)
            return;
        loaded = Object.assign({}, loaded, {[name]: true});
        if (Frozen.allLoaded(session.frames, loaded, Screens.names)) {
            released = true;
            give(session.token, "");
        }
    }

    // Pick Color: the colour goes to the clipboard, the loupe says so for a moment, and the tool closes. wl-copy stays to serve
    // the text: in a scope of its own, as Search's own copy (it outlives a restart of the shell).
    function copyColor(text: string): void {
        if (session === null || copied)
            return;
        Quickshell.execDetached(Apps.helperScoped(["wl-copy", "--", text], "Grassfield Pick Color copy"));
        copied = true;
        farewell.restart();
    }

    Timer {
        id: farewell
        interval: Tokens.captureCopiedMs
        onTriggered: root.answer("")
    }

    Variants {
        model: Screens.list

        // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: win

            required property ShellScreen modelData

            readonly property string name: win.modelData ? win.modelData.name : ""
            readonly property var frame: root.open ? Frozen.frameOf(root.session.frames, win.name) : null
            readonly property bool shown: win.frame !== null

            // The frame's bytes, for a tool: the colours and the edges are read in them, not on the screen.
            property var bytes: null

            onShownChanged: {
                win.bytes = null;
                if (win.shown)
                    keys.forceActiveFocus();
            }

            FileView {
                id: file
                path: win.shown && root.tooling ? win.frame.path : ""
                printErrors: false
                onLoaded: {
                    if (file.path !== "")
                        win.bytes = file.data();
                }
                onLoadFailed: {
                    if (file.path !== "")
                        root.answer("");
                }
            }

            screen: win.modelData
            // Mapped a moment longer than it holds the keyboard (KeyboardRelease), empty and letting clicks through.
            visible: release.mapped
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            WlrLayershell.namespace: "grassfield-capture-frozen"
            // qmllint disable missing-type
            mask: win.shown ? null : passThrough
            // qmllint enable missing-type

            Region {
                id: passThrough
            }

            KeyboardRelease {
                id: release
                shown: win.shown
            }

            Item {
                id: keys

                anchors.fill: parent
                focus: true
                Accessible.role: Accessible.Pane
                Accessible.name: qsTr("Frozen Screen")
                Accessible.description: {
                    if (root.tooling)
                        return root.tool === "ruler" ? qsTr("Point at something to measure it, or drag from one point to another") : qsTr("Click to copy the color under the pointer");
                    return root.open && root.session.mode === "window" ? qsTr("Click a window to capture it") : qsTr("Drag to capture an area, or click a window");
                }
                // The compositor gives the keyboard to one display, not always the one the pointer is on: a key acts on the display
                // looked at last. Tab goes to a tool's bar, whose buttons leave the other keys to this.
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
                        return;
                    event.accepted = true;
                    if (event.key === Qt.Key_Escape)
                        root.answer("");
                    else
                        root.key(event.key, (event.modifiers & Qt.ShiftModifier) !== 0);
                }

                Loader {
                    anchors.fill: parent
                    active: win.shown
                    sourceComponent: root.tooling ? toolView : choiceView
                }
            }

            Component {
                id: choiceView

                FrozenView {
                    id: view

                    frame: win.frame
                    windowsOnly: root.open && root.session.mode === "window"
                    active: root.active === win.name
                    onLooked: root.active = win.name
                    onTaken: area => root.answer(Model.geometryText(area, win.frame.rect))
                    onFailed: root.answer("")
                    // As they are when the picture appears: a window that opens or moves later is not in it.
                    Component.onCompleted: view.windows = root.controller.windowsOn(win.name)

                    Connections {
                        target: root

                        function onKey(key: int, shift: bool): void {
                            if (root.active === win.name)
                                view.press(key, shift);
                        }
                    }
                }
            }

            Component {
                id: toolView

                // Its bar shows on every display, so that the pointer and Tab find it wherever they are.
                FrozenTool {
                    id: instrument

                    frame: win.frame
                    bytes: win.bytes
                    tool: root.tool
                    format: Settings.captureColorFormat
                    copied: root.copied
                    active: root.active === win.name
                    barBottom: Settings.dockFootprintFor(win.name, false).bottom
                    onLooked: root.active = win.name
                    onLoaded: root.noteLoaded(win.name)
                    onFailed: root.answer("")
                    onPicked: text => root.copyColor(text)
                    onClosed: root.answer("")
                    onToolChosen: name => root.tool = name
                    onFormatChosen: name => Settings.setCaptureOption("colorFormat", name)

                    Connections {
                        target: root

                        function onKey(key: int, shift: bool): void {
                            if (root.active === win.name)
                                instrument.press(key, shift);
                        }
                    }
                }
            }
        }
    }

    // A key pressed on any display, for the one looked at last.
    signal key(int key, bool shift)
}
