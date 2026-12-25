pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "../capture/CaptureModel.js" as CaptureModel
import "../services/MiniaturesLogic.js" as Logic

// Choosing the part of a window a live miniature shows (docs/specs/window-tools.md WT16), over the display that holds the window: the
// rest is veiled, as round the capture toolbar's frame. A drag inside the window chooses at once; the arrows move the frame, Shift
// and the arrows resize it, Return chooses, Esc or a click outside the window leaves.
Item {
    id: root

    // The window's box in this display's coordinates, {x, y, w, h}.
    property var bounds: ({x: 0, y: 0, w: 0, h: 0})
    property var frame: Logic.firstFrame(root.bounds, Tokens.miniaturePartMin)

    signal chosen(var part)
    signal cancelled

    function begin(bounds: var): void {
        root.bounds = bounds;
        root.frame = Logic.firstFrame(bounds, Tokens.miniaturePartMin);
    }

    function choose(): void {
        root.chosen(Logic.partOf(root.frame, root.bounds));
    }

    focus: true
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Part of Window")
    Accessible.description: hint.text

    Keys.onPressed: event => {
        const arrow = {[Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down"}[event.key];
        event.accepted = true;
        if (arrow)
            root.frame = Logic.keyed(root.frame, arrow, (event.modifiers & Qt.ShiftModifier) !== 0, Tokens.miniaturePartStep, root.bounds, Tokens.miniaturePartMin);
        else if (event.key === Qt.Key_Escape)
            root.cancelled();
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            root.choose();
        else
            event.accepted = false;
    }

    // Above, below, left of and right of the frame.
    Repeater {
        model: 4

        Rectangle {
            required property int index
            readonly property bool band: index < 2
            readonly property var r: root.frame

            x: index === 3 ? r.x + r.w : 0
            y: index === 0 ? 0 : index === 1 ? r.y + r.h : r.y
            width: band ? root.width : index === 2 ? r.x : root.width - x
            height: index === 0 ? r.y : index === 1 ? root.height - y : r.h
            color: CaptureModel.qtColor(Tokens.captureFrameVeil)
        }
    }

    Rectangle {
        x: root.frame.x
        y: root.frame.y
        width: root.frame.w
        height: root.frame.h
        color: "transparent"
        border.width: Tokens.captureBorderWidth
        border.color: CaptureModel.qtColor(Tokens.captureBorder)
    }

    MouseArea {
        id: pointer

        property bool drawing: false
        property point from: Qt.point(0, 0)

        function inWindow(x: real, y: real): bool {
            const b = root.bounds;
            return x >= b.x && x < b.x + b.w && y >= b.y && y < b.y + b.h;
        }

        anchors.fill: parent
        cursorShape: Qt.CrossCursor
        onPressed: mouse => {
            pointer.from = Qt.point(mouse.x, mouse.y);
            if (!pointer.inWindow(mouse.x, mouse.y))
                root.cancelled();
        }
        onPositionChanged: mouse => {
            if (!pointer.drawing && Math.hypot(mouse.x - pointer.from.x, mouse.y - pointer.from.y) < Tokens.captureFrameMinSize)
                return;
            pointer.drawing = pointer.inWindow(pointer.from.x, pointer.from.y);
            if (pointer.drawing)
                root.frame = Logic.frameBetween(pointer.from.x, pointer.from.y, mouse.x, mouse.y, root.bounds, Tokens.miniaturePartMin);
        }
        // A click alone chooses nothing.
        onReleased: {
            if (pointer.drawing)
                root.choose();
            pointer.drawing = false;
        }
        onCanceled: pointer.drawing = false
    }

    // What to do, in the middle of the window's lower edge, inside the display.
    Item {
        id: plate

        readonly property real wish: root.bounds.y + root.bounds.h - height - Tokens.spacingLg
        // Never over the frame while there is room under or over it.
        readonly property bool over: root.frame.y + root.frame.h > wish && root.frame.x < x + width && root.frame.x + root.frame.w > x

        width: Math.min(root.width - 2 * Tokens.spacingLg, hint.implicitWidth + 2 * Tokens.spacingMd)
        height: hint.height + 2 * Tokens.spacingSm
        x: Math.max(Tokens.spacingLg, Math.min(root.width - width - Tokens.spacingLg, root.bounds.x + (root.bounds.w - width) / 2))
        y: Math.max(Tokens.menubarHeight + Tokens.spacingSm, over ? root.bounds.y + Tokens.spacingLg : wish)

        Material {
            mistClass: "menu"
            anchors.fill: parent
            radius: Tokens.radiusMenu
            backdropRect: Qt.rect(0, 0, root.width, root.height)
        }

        Text {
            id: hint
            anchors.centerIn: parent
            width: Math.min(implicitWidth, root.width - 2 * Tokens.spacingLg - 2 * Tokens.spacingMd)
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            text: qsTr("Drag over the part to show, or move the frame with the arrow keys and press Return.")
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.letterSpacing: Appearance.tracking(Tokens.typographyBodySize)
        }
    }
    readonly property alias hintPlate: plate
}
