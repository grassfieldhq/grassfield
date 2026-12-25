pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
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
// Every display's surface is Exclusive while the pictures show, so the pointer reaches each of them (the compositor gives it to
// Exclusive layers alone while there is one) and a key pressed on any of them is the same key. Nothing opens or stays under the
// lock (`locked`; the helper is stopped as well, CaptureState.enforceLock), nor while a security sheet may hold the keyboard
// (SessionState.securityKeyboard): the frozen screen is given up then, so no part of a password reaches it.
Scope {
    id: root

    // The controller (Capture.qml): the windows of a display.
    required property var controller
    // True while the session lock (or its transition) owns the screen (Capture.qml binds it).
    property bool locked: false

    // The frozen screen shown ({kind, mode, token, frames}, CaptureFrozen.follow), or null; the last token answered.
    property var session: null
    property string answered: ""
    readonly property bool open: root.session !== null
    // The display the pointer (or a key) was on last: its loupe is the one shown.
    property string active: ""

    onOpenChanged: {
        if (open)
            FocusReturn.opened("frozen");
        else
            FocusReturn.closed("frozen", true);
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
    // frozen state that cannot be shown (its frames do not read) is cancelled, so that the helper does not wait for nothing.
    function follow(): void {
        if (CaptureState.phase === "frozen" && SessionState.refuses("frozen capture")) {
            close();
            return;
        }
        const state = CaptureState.state;
        const next = Frozen.follow(state, answered);
        if (next !== null && !SessionState.securityKeyboard) {
            if (session === null || session.token !== next.token) {
                active = Compositor.activeScreenName;
                Compositor.refreshToplevels();
                session = next;
            }
            return;
        }
        if (state.phase === "frozen" && state.token !== "" && state.token !== answered)
            give(state.token, "");
        close();
    }

    function close(): void {
        session = null;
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
        close();
        give(token, geometry);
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

            onShownChanged: {
                if (win.shown) {
                    view.windows = root.controller.windowsOn(win.name);
                    keys.forceActiveFocus();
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

            FrozenView {
                id: view

                anchors.fill: parent
                frame: win.frame
                windowsOnly: root.open && root.session.mode === "window"
                active: root.active === win.name
                onLooked: root.active = win.name
                onTaken: area => root.answer(Model.geometryText(area, win.frame.rect))
                onFailed: root.answer("")
            }

            Item {
                id: keys

                focus: true
                Accessible.role: Accessible.Pane
                Accessible.name: qsTr("Frozen Screen")
                Accessible.description: view.windowsOnly ? qsTr("Click a window to capture it") : qsTr("Drag to capture an area, or click a window")
                // The compositor gives the keyboard to one display, not always the one the pointer is on: a key acts on the display
                // looked at last.
                Keys.onPressed: event => {
                    event.accepted = true;
                    if (event.key === Qt.Key_Escape)
                        root.answer("");
                    else
                        root.key(event.key, (event.modifiers & Qt.ShiftModifier) !== 0);
                }
            }

            Connections {
                target: root

                function onKey(key: int, shift: bool): void {
                    if (root.active === win.name)
                        view.press(key, shift);
                }
            }
        }
    }

    // A key pressed on any display, for the one looked at last.
    signal key(int key, bool shift)
}
