pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui
import "CaptureModel.js" as Model
import "CaptureFrozen.js" as Frozen

// The loupe of the frozen screen (ADR-0066 D-1, slice A6; spec docs/specs/capture-suite.md § 3.1): the device pixels round the
// pointer, eight times their size, with a grid between them and a frame round the one under the pointer, over a line that says
// what the pointer is on (`text`). It stands beside the pointer, on the other side near an edge, always whole on the display.
//
// Its plate is the Mist's opaque form (Reduce Transparency's): it lies in the same window as the frozen picture, where the
// compositor blurs nothing, and a veil over a sharp picture would not be Mist.
Item {
    id: root

    // The frozen picture (an Item drawn at the display's logical size), its size and the picture's in device pixels.
    required property Item picture
    required property var bounds
    required property var pixels
    // The point looked at, in the display's logical coordinates, and the device pixel it is on.
    required property point at
    readonly property var pixel: Frozen.pixelAt(root.at.x, root.at.y, root.bounds, root.pixels)
    // What the point is on, and a second line for more about it ("": none).
    property string text: ""
    property string detail: ""
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    // Beside the text: a tool's own mark (the colour's chip).
    default property alias extra: line.data

    readonly property int count: Frozen.loupeCount(Tokens.captureLoupeSize, root.pixelRatio)
    readonly property real side: Frozen.loupeSide(root.count, root.pixelRatio)
    readonly property real cell: root.side / root.count
    readonly property real hairline: PixelGrid.hairline(root.pixelRatio)
    readonly property real inset: PixelGrid.snap(Tokens.captureLoupeInset, root.pixelRatio)
    readonly property var source: Frozen.loupeSource(root.pixel, root.count, root.bounds, root.pixels)
    readonly property var place: Frozen.loupePlace(root.at.x, root.at.y, {w: root.width, h: root.height}, root.bounds, Tokens.captureReadoutOffset)

    width: Math.max(root.side, PixelGrid.snapUp(words.implicitWidth + 2 * Tokens.captureReadoutPaddingX, root.pixelRatio)) + 2 * root.inset
    height: root.side + 2 * root.inset + PixelGrid.snapUp(words.implicitHeight + 2 * Tokens.captureReadoutPaddingY, root.pixelRatio)
    x: PixelGrid.snap(root.place.x, root.pixelRatio)
    y: PixelGrid.snap(root.place.y, root.pixelRatio)
    Accessible.role: Accessible.StaticText
    Accessible.name: root.detail === "" ? root.text : root.text + ", " + root.detail

    Material {
        mistClass: "menu"
        anchors.fill: parent
        radius: Tokens.captureLoupeRadius
        transparency: 0
        // Opaque: nothing under it is judged, so the plate costs nothing as it moves.
        backdropRect: Qt.rect(0, 0, root.bounds.w, root.bounds.h)
    }

    Item {
        id: glass

        x: PixelGrid.snap((root.width - root.side) / 2, root.pixelRatio)
        y: root.inset
        width: root.side
        height: root.side
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: glassShape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        // Past the edge of the display there is no picture: the veil's black, not the plate's colour.
        Rectangle {
            anchors.fill: parent
            color: Appearance.colors.shadow
        }

        // The device pixels as they are: the picture sampled once per device pixel, drawn without smoothing.
        ShaderEffectSource {
            anchors.fill: parent
            sourceItem: root.picture
            sourceRect: Qt.rect(root.source.x, root.source.y, root.source.w, root.source.h)
            textureSize: Qt.size(root.count, root.count)
            smooth: false
        }

        Repeater {
            model: root.count - 1

            delegate: Rectangle {
                required property int index

                x: (index + 1) * root.cell
                width: root.hairline
                height: glass.height
                color: Model.qtColor(Tokens.captureLoupeGrid)
            }
        }

        Repeater {
            model: root.count - 1

            delegate: Rectangle {
                required property int index

                y: (index + 1) * root.cell
                width: glass.width
                height: root.hairline
                color: Model.qtColor(Tokens.captureLoupeGrid)
            }
        }

        // The pixel under the pointer: a dark frame round a light one, seen on any colour.
        Rectangle {
            readonly property real edge: PixelGrid.stroke(Tokens.captureBorderWidth, root.pixelRatio)

            x: (root.count - 1) / 2 * root.cell - edge
            y: x
            width: root.cell + root.hairline + 2 * edge
            height: width
            color: "transparent"
            border.width: edge
            border.color: Model.qtColor(Tokens.captureFrameVeil)

            Rectangle {
                anchors.fill: parent
                anchors.margins: parent.edge
                color: "transparent"
                border.width: parent.edge
                border.color: Model.qtColor(Tokens.captureBorder)
            }
        }
    }

    Rectangle {
        id: glassShape

        width: glass.width
        height: glass.height
        radius: Math.max(0, Tokens.captureLoupeRadius - root.inset)
        visible: false
        layer.enabled: true
    }

    component Words: Text {
        textFormat: Text.PlainText
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.captureReadoutTextSize
        // Tabular figures: the numbers change as the pointer moves and nothing beside them does.
        font.features: {"tnum": 1}
    }

    Column {
        id: words

        anchors.horizontalCenter: parent.horizontalCenter
        y: PixelGrid.snap(root.inset + root.side + (root.height - root.inset - root.side - height) / 2, root.pixelRatio)

        Row {
            id: line

            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Tokens.spacingXs

            Words {
                anchors.verticalCenter: parent.verticalCenter
                text: root.text
            }
        }

        Words {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.detail !== ""
            text: root.detail
        }
    }
}
