import QtQuick
import Grassfield.Ui

// The edge that sets a width (docs/specs/files.md, "Widths"; R-6.13.9, R-6.13.10): the sidebar's, the preview pane's, a column's. A
// drag moves it, a double-click gives the width its usual value. It is a stop of Tab: Left and Right move it by files.paneEdgeStep,
// Return gives the usual width, Escape goes back to the files. The host draws the pane's own line; this one is only shown when it
// has the keyboard. The grip stays on one side of the edge, so it covers no scroll bar.
Item {
    id: root

    // What the width is of, for a screen reader.
    required property string name
    // The width shown, and its bounds.
    property real value: 0
    property real from: 0
    property real to: 0
    // The pane is at the right of its edge: it grows to the left.
    property bool mirrored: false
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property bool sizing: mouse.pressed

    // Another width, while the edge moves; then the one to keep; the usual one is asked for; the keyboard goes back to the files.
    signal moved(width: real)
    signal chosen(width: real)
    signal reset
    signal dismissed

    function fitted(width: real): real {
        return Math.round(Math.max(root.from, Math.min(Math.max(root.from, root.to), width)));
    }

    function step(delta: real): void {
        root.chosen(root.fitted(root.value + (root.mirrored ? -delta : delta)));
    }

    width: Tokens.filesPaneEdgeGrip
    activeFocusOnTab: visible
    Accessible.role: Accessible.Slider
    Accessible.name: root.name
    Accessible.focusable: true
    // What a screen reader tells of a slider.
    property real minimumValue: root.from
    property real maximumValue: Math.max(root.from, root.to)
    property real stepSize: Tokens.filesPaneEdgeStep
    Accessible.onIncreaseAction: root.chosen(root.fitted(root.value + Tokens.filesPaneEdgeStep))
    Accessible.onDecreaseAction: root.chosen(root.fitted(root.value - Tokens.filesPaneEdgeStep))

    Keys.onLeftPressed: root.step(-Tokens.filesPaneEdgeStep)
    Keys.onRightPressed: root.step(Tokens.filesPaneEdgeStep)
    Keys.onReturnPressed: root.reset()
    Keys.onEnterPressed: root.reset()
    Keys.onEscapePressed: root.dismissed()

    Item {
        id: line
        x: root.mirrored ? 0 : -width
        y: ring.outset
        width: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
        height: parent.height - 2 * ring.outset

        FocusRing {
            id: ring
            visible: root.activeFocus
            shapeRadius: 0
        }
    }

    MouseArea {
        id: mouse
        property real pressX: 0
        property real startWidth: 0
        property bool moving: false

        anchors.fill: parent
        cursorShape: Qt.SplitHCursor
        preventStealing: true
        Accessible.ignored: true

        function widthAt(x: real): real {
            // Read in the window: the edge itself moves under the pointer.
            const delta = mouse.mapToItem(null, x, 0).x - mouse.pressX;
            return root.fitted(mouse.startWidth + (root.mirrored ? -delta : delta));
        }

        onPressed: event => {
            mouse.pressX = mouse.mapToItem(null, event.x, 0).x;
            mouse.startWidth = root.value;
            mouse.moving = false;
        }
        onPositionChanged: event => {
            const width = mouse.widthAt(event.x);
            if (!mouse.moving && width === Math.round(mouse.startWidth))
                return;
            mouse.moving = true;
            root.moved(width);
        }
        onReleased: event => {
            if (mouse.moving)
                root.chosen(mouse.widthAt(event.x));
            mouse.moving = false;
        }
        onCanceled: {
            if (mouse.moving)
                root.chosen(root.fitted(root.value));
            mouse.moving = false;
        }
        onDoubleClicked: root.reset()
    }
}
