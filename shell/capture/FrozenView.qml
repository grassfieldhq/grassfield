pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Grassfield.Ui
import "CaptureModel.js" as Model
import "CaptureFrozen.js" as Frozen
import "CaptureThumbs.js" as Thumbs

// One display of the frozen screen (CaptureFrozen owns the windows, the lock and the answer; spec docs/specs/capture-suite.md
// § 3.1): its picture, the choice made on it and the loupe. A drag takes an area, a click the window under the pointer, else the
// display; `windowsOnly` takes a window alone. The arrows move the point by one device pixel (ten with Shift), Space starts an
// area and ends it, Return takes what the point is on.
Item {
    id: root

    // The frame to show ({output, path, rect, scale}, CaptureFile.frames), or null.
    property var frame: null
    property bool windowsOnly: false
    // The windows of the display as they were when the picture appeared (Capture.windowsOn), the first drawn under the others.
    property var windows: []
    // This display is the one looked at last: the loupe shows here.
    property bool active: false

    // The display's logical size (the frame's own: the picture covers it exactly) and the picture's in device pixels.
    readonly property var bounds: root.frame ? {w: root.frame.rect.w, h: root.frame.rect.h} : {w: 0, h: 0}
    readonly property var pixels: ({w: still.implicitWidth, h: still.implicitHeight})
    readonly property bool ready: root.frame !== null && still.status === Image.Ready
    // The point looked at (the pointer's, or moved by the arrows), whether there is one yet, the corner an area started at (null:
    // none), and the area under way.
    property point at: Qt.point(0, 0)
    property bool pointed: false
    property var corner: null
    readonly property var area: root.corner !== null ? Model.drawn(root.corner.x, root.corner.y, root.at.x, root.at.y, root.bounds, 1) : null
    readonly property var hovered: {
        const hit = root.ready && root.pointed && root.corner === null ? Model.windowAt(root.windows, root.at.x, root.at.y) : null;
        return hit ? Model.clip(hit, root.bounds) : null;
    }

    // The pointer came to this display, or an arrow moved the point on it.
    signal looked
    // The choice, {x, y, w, h} in the display's own logical coordinates.
    signal taken(var area)
    // The picture could not be read.
    signal failed

    onFrameChanged: {
        root.corner = null;
        root.pointed = false;
    }

    function point(x: real, y: real): void {
        root.at = Qt.point(Math.max(0, Math.min(root.bounds.w, x)), Math.max(0, Math.min(root.bounds.h, y)));
        root.pointed = true;
        root.looked();
    }

    function take(): void {
        if (!root.ready)
            return;
        if (root.area !== null)
            root.taken(root.area);
        else if (root.hovered !== null)
            root.taken(root.hovered);
        else if (!root.windowsOnly)
            root.taken({x: 0, y: 0, w: root.bounds.w, h: root.bounds.h});
    }

    function press(key: int, shift: bool): void {
        if (!root.ready)
            return;
        const by = Frozen.arrow(key, shift);
        if (by !== null) {
            const from = root.pointed ? root.at : Qt.point(root.bounds.w / 2, root.bounds.h / 2);
            const to = Frozen.nudged(from.x, from.y, by.dx, by.dy, root.bounds, root.pixels);
            root.point(to.x, to.y);
        } else if (key === Qt.Key_Space && root.corner === null && !root.windowsOnly && root.pointed) {
            root.corner = {x: root.at.x, y: root.at.y};
        } else if (key === Qt.Key_Space || key === Qt.Key_Return || key === Qt.Key_Enter) {
            root.take();
        }
    }

    // The picture: the helper's own frame (binary PPM, 0600 in its 0700 folder), never kept in the pixmap cache. Drawn pixel for
    // pixel when the window has the picture's size in device pixels, smoothed otherwise.
    Image {
        id: still

        readonly property real ratio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

        width: root.bounds.w
        height: root.bounds.h
        source: root.frame ? Thumbs.fileUrl(root.frame.path) : ""
        visible: root.ready
        asynchronous: true
        cache: false
        autoTransform: false
        smooth: PixelGrid.devicePixels(width, still.ratio) !== implicitWidth || PixelGrid.devicePixels(height, still.ratio) !== implicitHeight
        onStatusChanged: {
            if (still.status === Image.Error)
                root.failed();
        }
    }

    Item {
        anchors.fill: still
        visible: root.ready

        // The crosshair's light veil; darker round an area being drawn, as round the capture toolbar's frame.
        Rectangle {
            anchors.fill: parent
            visible: root.area === null
            color: Model.qtColor(Tokens.captureVeil)
        }

        Repeater {
            // Above, below, left of and right of the area.
            model: root.area === null ? 0 : 4

            delegate: Rectangle {
                required property int index
                readonly property bool band: index < 2
                readonly property var r: root.area ?? ({x: 0, y: 0, w: 0, h: 0})

                x: index === 3 ? r.x + r.w : 0
                y: index === 0 ? 0 : index === 1 ? r.y + r.h : r.y
                width: band ? root.bounds.w : index === 2 ? r.x : root.bounds.w - x
                height: index === 0 ? r.y : index === 1 ? root.bounds.h - y : r.h
                color: Model.qtColor(Tokens.captureFrameVeil)
            }
        }

        Rectangle {
            visible: root.area !== null
            x: root.area?.x ?? 0
            y: root.area?.y ?? 0
            width: root.area?.w ?? 0
            height: root.area?.h ?? 0
            color: "transparent"
            border.width: Tokens.captureBorderWidth
            border.color: Model.qtColor(Tokens.captureBorder)
        }

        // The window a click takes, tinted as in the toolbar's window mode, in the window's own outline.
        Shape {
            visible: root.hovered !== null
            x: root.hovered?.x ?? 0
            y: root.hovered?.y ?? 0
            width: root.hovered?.w ?? 0
            height: root.hovered?.h ?? 0
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: Appearance.withAlpha(Appearance.colors.accent, Tokens.captureWindowHighlightOpacity)
                strokeColor: "transparent"

                PathPolyline {
                    path: root.hovered ? Model.windowOutline(root.hovered.w, root.hovered.h, Tokens.captureWindowHighlightRadius, Tokens.captureWindowHighlightPower, 12).map(q => Qt.point(q.x, q.y)) : []
                }
            }
        }
    }

    MouseArea {
        id: pointer

        property point pressedAt: Qt.point(0, 0)

        anchors.fill: parent
        enabled: root.frame !== null
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        cursorShape: root.windowsOnly ? Qt.ArrowCursor : Qt.CrossCursor
        onEntered: root.point(pointer.mouseX, pointer.mouseY)
        onPressed: mouse => {
            root.point(mouse.x, mouse.y);
            if (mouse.button === Qt.LeftButton)
                pointer.pressedAt = Qt.point(mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
            // A press that has moved is an area; a hand's tremble is still a click.
            if ((mouse.buttons & Qt.LeftButton) && root.ready && !root.windowsOnly && root.corner === null
                    && (Math.abs(mouse.x - pointer.pressedAt.x) >= 2 || Math.abs(mouse.y - pointer.pressedAt.y) >= 2))
                root.corner = {x: pointer.pressedAt.x, y: pointer.pressedAt.y};
            root.point(mouse.x, mouse.y);
        }
        onReleased: mouse => {
            if (mouse.button !== Qt.LeftButton)
                return;
            root.point(mouse.x, mouse.y);
            root.take();
        }
        onCanceled: root.corner = null
    }

    Loader {
        active: root.ready && root.pointed && root.active

        sourceComponent: FrozenLoupe {
            picture: still
            bounds: root.bounds
            pixels: root.pixels
            at: root.at
            // The size of the picture to come while an area is drawn, else the device pixel under the point.
            text: root.area !== null ? Frozen.sizeText(Frozen.cropSize(root.area, root.frame.scale, root.pixels)) : pixel.x + ", " + pixel.y
        }
    }
}
