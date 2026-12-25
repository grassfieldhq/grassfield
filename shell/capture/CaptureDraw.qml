pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Drawing
import Grassfield.Ui
import qs.lib
import qs.platform
import qs.services
import "CaptureDraw.js" as Draw
import "CaptureFrozen.js" as Frozen

// Draw on Screen (ADR-0079 section 5, R-6.14.10; spec docs/specs/capture-suite.md § 3.5): a pen, an arrow, a rectangle and a
// highlighter over the live screen, or over the screen frozen under them. The drawing is the capture editor's own (Grassfield.Drawing:
// its tools, its undo, its scene), one for all the displays. Esc erases it and leaves; nothing of it is written anywhere: it is in
// a picture or a recording only because it is on the screen when that is taken.
//
// Capture.qml builds this on its first use (by its file, so that the shell reads the drawing module only then) and calls begin().
//
// As the frozen screen's (CaptureFrozen), every display's surface is Exclusive while it is open, so the pointer reaches each of them,
// and it is given up for the lock and for a security sheet that may hold the keyboard: no part of a password reaches it. The
// capture toolbar and a frozen screenshot open over it (ExclusiveSurfaces, `under`): the drawing is what they capture.
Scope {
    id: root

    property bool open: false
    property string tool: "pen"
    property string swatch: "red"

    // The screen frozen under the drawing: the helper's frames (CaptureFile.frames), none while it is live. While `freezing` the
    // pictures are asked for: `begun` once the helper took the request, `token` once they are there and until it is let go.
    property var frames: []
    property bool freezing: false
    property bool begun: false
    property string token: ""
    property var loaded: ({})
    readonly property bool frozen: root.frames.length > 0

    // The bar is never in a picture of the screen; the drawing is, but in the ones it is frozen with (it stays over them, and undo
    // would leave its copy behind). The helper takes its picture once both are off the screen (CaptureState.drawingReady).
    readonly property bool barShown: root.open && CaptureState.phase !== "shooting"
    readonly property bool sceneShown: root.open && !(root.freezing && CaptureState.phase === "shooting")

    // The drawing's origin in the compositor's coordinates, as it was when it began: a display that comes or goes moves no line.
    property var origin: ({x: 0, y: 0})

    // The pictures are wanted: Capture asks the helper for them.
    signal freezeWanted

    onOpenChanged: {
        if (open)
            FocusReturn.opened("draw");
        else
            FocusReturn.closed("draw", true);
    }
    onBarShownChanged: {
        if (barShown) {
            settle.stop();
            CaptureState.drawingReady = false;
        } else {
            settle.restart();
        }
    }

    Timer {
        id: settle
        interval: Tokens.captureThumbnailSettleMs
        onTriggered: CaptureState.drawingReady = true
    }

    Connections {
        target: SessionState

        function onLockedChanged(): void {
            if (SessionState.locked)
                root.close();
        }

        function onSecurityKeyboardChanged(): void {
            if (SessionState.securityKeyboard)
                root.close();
        }
    }

    Connections {
        target: CaptureState

        function onStateChanged(): void {
            root.follow();
        }
    }

    ScreenDrawing {
        id: drawing
        tool: root.tool
        color: Tokens.colorSwatch[root.swatch]
        strokeWidth: Tokens.screenshotStrokeWidth
        highlighterFactor: Tokens.screenshotHighlighterFactor
        highlighterOpacity: Tokens.screenshotHighlighterOpacity
    }

    // The one place that opens it.
    function begin(): void {
        if (SessionState.refuses("screen drawing"))
            return;
        if (SessionState.securityKeyboard || open)
            return;
        if (Popups.active)
            Popups.close();
        origin = Draw.origin(Screens.list);
        open = true;
    }

    function close(): void {
        open = false;
        thaw();
        drawing.clear();
    }

    function toggleFreeze(): void {
        if (freezing || frozen) {
            thaw();
        } else if (open && CaptureState.phase === "idle") {
            freezing = true;
            patience.restart();
            freezeWanted();
        }
    }

    // The live screen again; the helper is let go if it still holds the pictures.
    function thaw(): void {
        patience.stop();
        frames = [];
        loaded = {};
        begun = false;
        freezing = false;
        letGo();
    }

    function letGo(): void {
        const held = token;
        token = "";
        if (held !== "")
            CaptureState.choose(held, "");
    }

    function follow(): void {
        if (!freezing || token !== "")
            return;
        const state = CaptureState.state;
        const step = Draw.freezeStep(state, begun);
        if (state.phase !== "idle")
            begun = true;
        if (step === "show") {
            token = state.token;
            frames = state.frames;
        } else if (step === "stop") {
            thaw();
        }
    }

    // A display shows its picture: the helper is let go once all do, so its frames leave the disk (a display that went away counts
    // for none).
    function noteLoaded(name: string): void {
        loaded = Object.assign({}, loaded, {[name]: true});
        if (freezing && Frozen.allLoaded(frames, loaded, Screens.names)) {
            patience.stop();
            freezing = false;
            letGo();
        }
    }

    Timer {
        id: patience
        interval: Tokens.captureFreezeWaitMs
        onTriggered: root.thaw()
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
            // This display's place in the drawing.
            readonly property real atX: (win.modelData ? win.modelData.x : 0) - root.origin.x
            readonly property real atY: (win.modelData ? win.modelData.y : 0) - root.origin.y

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
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            WlrLayershell.namespace: "grassfield-capture-draw"
            // qmllint disable missing-type
            mask: root.open ? null : passThrough
            // qmllint enable missing-type

            Region {
                id: passThrough
            }

            KeyboardRelease {
                id: release
                shown: root.open
                onShownChanged: {
                    if (release.shown)
                        keys.forceActiveFocus();
                }
            }

            Item {
                id: keys

                anchors.fill: parent
                focus: true
                Accessible.role: Accessible.Pane
                Accessible.name: qsTr("Draw on Screen")
                Accessible.description: qsTr("Drag to draw. Esc erases the drawing and closes.")
                // Tab goes to the bar, whose buttons leave the other keys to this.
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
                        return;
                    event.accepted = true;
                    const command = (event.modifiers & Qt.ControlModifier) !== 0;
                    if (event.key === Qt.Key_Escape)
                        root.close();
                    else if (command && event.key === Qt.Key_Z)
                        drawing.undo();
                    else if (!command)
                        root.tool = Draw.toolFor(event.key) || root.tool;
                }

                FrozenPicture {
                    frame: Frozen.frameOf(root.frames, win.name)
                    onReadyChanged: {
                        if (ready)
                            root.noteLoaded(win.name);
                    }
                    onFailed: root.thaw()
                }

                // The whole drawing, moved so that this display's part of it is on this display.
                ShapeScene {
                    x: -win.atX
                    y: -win.atY
                    width: win.atX + win.width
                    height: win.atY + win.height
                    visible: root.sceneShown
                    model: drawing.layers
                    viewScale: 1
                    // For the editor's Pixelate and Blur, which are not here.
                    regionRevision: 0
                    regionPlaceholder: Appearance.colors.text
                }

                MouseArea {
                    objectName: "sheet"
                    anchors.fill: parent
                    enabled: root.open
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.CrossCursor
                    onPressed: mouse => drawing.press(mouse.x + win.atX, mouse.y + win.atY)
                    onPositionChanged: mouse => drawing.move(mouse.x + win.atX, mouse.y + win.atY, (mouse.modifiers & Qt.ShiftModifier) !== 0)
                    onReleased: mouse => drawing.release(mouse.x + win.atX, mouse.y + win.atY, (mouse.modifiers & Qt.ShiftModifier) !== 0)
                    onCanceled: drawing.cancel()
                }

                // On every display, so that the pointer and Tab find it wherever they are.
                DrawBar {
                    objectName: "bar"
                    x: Math.round((parent.width - width) / 2)
                    y: parent.height - Settings.dockFootprintFor(win.name, false).bottom - Tokens.captureToolbarBottomGap - height
                    visible: root.barShown
                    tool: root.tool
                    swatch: root.swatch
                    canUndo: drawing.canUndo
                    frozen: root.frozen || root.freezing
                    canFreeze: CaptureState.phase === "idle"
                    onClosed: root.close()
                    onToolChosen: name => root.tool = name
                    onSwatchChosen: name => root.swatch = name
                    onUndone: drawing.undo()
                    onFreezeToggled: root.toggleFreeze()
                }
            }
        }
    }
}
