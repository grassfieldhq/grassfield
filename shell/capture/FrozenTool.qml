pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "CaptureModel.js" as Model
import "CaptureFrozen.js" as Frozen
import "FrozenPixels.js" as Pixels

// One display of the frozen screen under a tool (ADR-0079 section 3.2, R-6.14.7; spec docs/specs/capture-suite.md § 3.1):
// Pick Colour takes the colour of the device pixel under the point; Ruler measures the room round the point, up to the edges found
// in the picture, or the distance between two points (a drag, or Space twice), each brought to the edge near it. The loupe shows
// the point and says the value, over the tools' bar when both are at the same place. Nothing here reads the live screen: a window hidden from screen sharing is black in the picture.
Item {
    id: root

    // The display's frame ({output, path, rect, scale}) and its file's bytes (an ArrayBuffer), or null.
    property var frame: null
    property var bytes: null
    // "color" or "ruler"; the form the colour is copied in (capture.colorFormat).
    property string tool: "color"
    property string format: "hex"
    // This display is the one looked at last: the loupe shows here (not while the pointer is on the bar).
    property bool active: false
    // The room kept free under the bar (the Dock's band).
    property real barBottom: 0
    // The colour was copied: the loupe says so, and nothing more is taken.
    property bool copied: false

    readonly property var bounds: still.bounds
    readonly property var pixels: still.pixels
    readonly property var picture: root.bytes !== null ? Pixels.read(root.bytes) : null
    readonly property bool ready: still.ready && root.picture !== null && root.picture.w === root.pixels.w && root.picture.h === root.pixels.h

    // The point looked at (logical), whether there is one yet, and the device pixel it is on.
    property point at: Qt.point(0, 0)
    property bool pointed: false
    readonly property var pixel: Frozen.pixelAt(root.at.x, root.at.y, root.bounds, root.pixels)
    readonly property var rgb: root.ready && root.pointed && root.tool === "color" ? Pixels.colourAt(root.picture, root.pixel.x, root.pixel.y) : null
    readonly property string value: Pixels.colourText(root.rgb, root.format)

    // The ruler's two points, in device pixels: the first (null: none yet), and the distance kept once both are given.
    property var corner: null
    property var kept: null
    readonly property var room: root.ready && root.pointed && root.tool === "ruler" && root.corner === null && root.kept === null ? Pixels.roomAt(root.picture, root.pixel.x, root.pixel.y) : null
    readonly property var span: root.corner !== null ? Pixels.between(root.corner, root.snappedAt()) : root.kept
    readonly property var measure: root.span ?? root.room
    // Device pixels in a logical one, for drawing.
    readonly property real unitX: root.pixels.w > 0 ? root.bounds.w / root.pixels.w : 1
    readonly property real unitY: root.pixels.h > 0 ? root.bounds.h / root.pixels.h : 1

    signal looked
    // The colour chosen, as text.
    signal picked(string text)
    // The bar's: Close, another tool, another form of the colour.
    signal closed
    signal toolChosen(string tool)
    signal formatChosen(string format)
    // The picture and its pixels are read; or they could not be.
    signal loaded
    signal failed

    onReadyChanged: {
        if (root.ready)
            root.loaded();
    }
    onBytesChanged: {
        // Read here, not in `picture`: that binding may not have followed yet (reading is its header alone).
        if (root.bytes !== null && Pixels.read(root.bytes) === null)
            root.failed();
    }
    onToolChanged: root.forget()
    onFrameChanged: {
        root.forget();
        root.pointed = false;
    }

    function forget(): void {
        root.corner = null;
        root.kept = null;
    }

    function snappedAt(): var {
        const scale = root.frame ? root.frame.scale : 1;
        return Pixels.snapped(root.picture, root.at.x / root.unitX, root.at.y / root.unitY, Math.round(Tokens.captureRulerSnap * scale));
    }

    function point(x: real, y: real): void {
        root.at = Qt.point(Math.max(0, Math.min(root.bounds.w, x)), Math.max(0, Math.min(root.bounds.h, y)));
        root.pointed = true;
        root.looked();
    }

    // The ruler's points: the first starts a distance, the second keeps it.
    function mark(): void {
        if (!root.ready || !root.pointed)
            return;
        if (root.corner === null) {
            root.kept = null;
            root.corner = root.snappedAt();
        } else {
            root.kept = root.span;
            root.corner = null;
        }
    }

    function press(key: int, shift: bool): void {
        if (!root.ready || root.copied)
            return;
        const by = Frozen.arrow(key, shift);
        if (by !== null) {
            const from = root.pointed ? root.at : Qt.point(root.bounds.w / 2, root.bounds.h / 2);
            const to = Frozen.nudged(from.x, from.y, by.dx, by.dy, root.bounds, root.pixels);
            root.point(to.x, to.y);
        } else if (key === Qt.Key_Space || key === Qt.Key_Return || key === Qt.Key_Enter) {
            if (root.tool === "ruler")
                root.mark();
            else if (root.value !== "")
                root.picked(root.value);
        }
    }

    // A length as the language writes it, with one decimal at most.
    function lengthText(v: real): string {
        const whole = Math.abs(v - Math.round(v)) < 0.05;
        return Qt.locale().toString(whole ? Math.round(v) : v, "f", whole ? 0 : 1);
    }

    FrozenPicture {
        id: still

        frame: root.frame
        onFailed: root.failed()
    }

    // A line of the ruler: near-white inside a dark rim, so it is seen on any picture.
    component Mark: Rectangle {
        readonly property real rim: Tokens.captureBorderWidth

        color: Model.qtColor(Tokens.captureFrameVeil)

        Rectangle {
            anchors.fill: parent
            anchors.margins: parent.rim
            color: Model.qtColor(Tokens.captureBorder)
        }
    }

    // The room round the point: a line each way through its pixel, closed at both ends by the edges it found.
    Item {
        id: cross

        readonly property var r: root.room ?? ({x: 0, y: 0, w: 0, h: 0})
        readonly property real fromX: r.x * root.unitX
        readonly property real fromY: r.y * root.unitY
        readonly property real wide: r.w * root.unitX
        readonly property real tall: r.h * root.unitY
        readonly property real middleX: (root.pixel.x + 0.5) * root.unitX
        readonly property real middleY: (root.pixel.y + 0.5) * root.unitY
        readonly property real stroke: Tokens.captureRulerStroke
        readonly property real tick: Tokens.captureRulerTick

        visible: root.room !== null

        Mark {
            x: cross.fromX
            y: cross.middleY - cross.stroke / 2
            width: cross.wide
            height: cross.stroke
        }
        Mark {
            x: cross.fromX
            y: cross.middleY - cross.tick / 2
            width: cross.stroke
            height: cross.tick
        }
        Mark {
            x: cross.fromX + cross.wide - cross.stroke
            y: cross.middleY - cross.tick / 2
            width: cross.stroke
            height: cross.tick
        }
        Mark {
            x: cross.middleX - cross.stroke / 2
            y: cross.fromY
            width: cross.stroke
            height: cross.tall
        }
        Mark {
            x: cross.middleX - cross.tick / 2
            y: cross.fromY
            width: cross.tick
            height: cross.stroke
        }
        Mark {
            x: cross.middleX - cross.tick / 2
            y: cross.fromY + cross.tall - cross.stroke
            width: cross.tick
            height: cross.stroke
        }
    }

    // The distance between two points: the outline of what lies between them, outside its edges.
    Rectangle {
        visible: root.span !== null
        x: (root.span?.x ?? 0) * root.unitX - 2 * Tokens.captureBorderWidth
        y: (root.span?.y ?? 0) * root.unitY - 2 * Tokens.captureBorderWidth
        width: (root.span?.w ?? 0) * root.unitX + 4 * Tokens.captureBorderWidth
        height: (root.span?.h ?? 0) * root.unitY + 4 * Tokens.captureBorderWidth
        color: "transparent"
        border.width: Tokens.captureBorderWidth
        border.color: Model.qtColor(Tokens.captureFrameVeil)

        Rectangle {
            anchors.fill: parent
            anchors.margins: Tokens.captureBorderWidth
            color: "transparent"
            border.width: Tokens.captureBorderWidth
            border.color: Model.qtColor(Tokens.captureBorder)
        }
    }

    MouseArea {
        id: pointer

        property point pressedAt: Qt.point(0, 0)

        anchors.fill: parent
        enabled: root.frame !== null && !root.copied
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        cursorShape: Qt.CrossCursor
        onEntered: root.point(pointer.mouseX, pointer.mouseY)
        onPressed: mouse => {
            root.point(mouse.x, mouse.y);
            if (mouse.button === Qt.LeftButton)
                pointer.pressedAt = Qt.point(mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
            // A press that has moved measures from where it began; a hand's tremble is still a click.
            if ((mouse.buttons & Qt.LeftButton) && root.ready && root.tool === "ruler" && root.corner === null
                    && (Math.abs(mouse.x - pointer.pressedAt.x) >= 2 || Math.abs(mouse.y - pointer.pressedAt.y) >= 2)) {
                root.point(pointer.pressedAt.x, pointer.pressedAt.y);
                root.mark();
            }
            root.point(mouse.x, mouse.y);
        }
        onReleased: mouse => {
            if (mouse.button !== Qt.LeftButton)
                return;
            root.point(mouse.x, mouse.y);
            if (root.tool === "color") {
                if (root.value !== "")
                    root.picked(root.value);
            } else if (root.corner !== null) {
                root.mark();
            } else {
                root.kept = null; // a click lets go of the distance kept
            }
        }
        onCanceled: root.forget()
    }

    FrozenToolBar {
        id: bar

        x: Math.round((root.width - width) / 2)
        y: root.height - root.barBottom - Tokens.captureToolbarBottomGap - height
        tool: root.tool
        format: root.format
        onClosed: root.closed()
        onToolChosen: name => root.toolChosen(name)
        onFormatChosen: name => root.formatChosen(name)
    }

    Loader {
        active: root.ready && root.pointed && root.active && !bar.hovered

        sourceComponent: FrozenLoupe {
            picture: still
            bounds: root.bounds
            pixels: root.pixels
            at: root.at
            text: {
                if (root.tool === "color")
                    return root.value;
                return root.measure ? qsTr("%1 × %2 px").arg(root.measure.w).arg(root.measure.h) : "";
            }
            detail: {
                if (root.copied)
                    return qsTranslate("FrozenTool", "Copied");
                // The logical size, where it is not the same.
                if (root.tool === "color" || !root.measure || (root.unitX === 1 && root.unitY === 1))
                    return "";
                return qsTr("%1 × %2 logical").arg(root.lengthText(root.measure.w * root.unitX)).arg(root.lengthText(root.measure.h * root.unitY));
            }

            // The colour itself, beside its value.
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.rgb !== null
                width: Tokens.captureColorChipSize
                height: width
                radius: width / 2
                color: root.rgb !== null ? Qt.rgba(root.rgb[0] / 255, root.rgb[1] / 255, root.rgb[2] / 255, 1) : "transparent"
                border.width: PixelGrid.hairline(still.ratio)
                border.color: Model.qtColor(Tokens.captureLoupeGrid)
            }
        }
    }
}
