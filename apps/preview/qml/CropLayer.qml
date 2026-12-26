pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Crop.js" as Crop

// Crop (docs/specs/preview.md P15): the part of the picture that is kept, over the picture itself (ImageView gives it the picture's
// place, size and scale). The rest is dimmed; a drag outside starts another rectangle, inside moves it, on a side or a corner pulls
// it. The arrows move it by a pixel (10 with Control), with Shift they pull its right or bottom side; Return goes on to the copy,
// Escape gives it up. Nothing is written here. The look is Capture's crop (the same tokens).
FocusScope {
    id: root

    // The picture as it is shown, in its own pixels, and this item's points per pixel.
    required property real pictureWidth
    required property real pictureHeight
    required property real viewScale
    property var part: Crop.start(root.pictureWidth, root.pictureHeight)
    readonly property rect box: Qt.rect(root.part.x * root.viewScale, root.part.y * root.viewScale, root.part.w * root.viewScale, root.part.h * root.viewScale)

    signal chosen
    signal canceled

    function restart(): void {
        root.part = Crop.start(root.pictureWidth, root.pictureHeight);
        root.forceActiveFocus();
    }

    Accessible.role: Accessible.Graphic
    Accessible.name: qsTr("Part to keep, %1 by %2 pixels").arg(root.part.w).arg(root.part.h)
    Accessible.description: qsTr("The arrow keys move it, with Shift they change its size. Return keeps it, Escape gives it up.")
    Accessible.focusable: true

    Keys.onPressed: event => {
        const step = event.modifiers & Qt.ControlModifier ? 10 : 1;
        const by = {[Qt.Key_Left]: [-step, 0], [Qt.Key_Right]: [step, 0], [Qt.Key_Up]: [0, -step], [Qt.Key_Down]: [0, step]}[event.key];
        if (by !== undefined)
            root.part = Crop.keyed(root.part, by[0], by[1], (event.modifiers & Qt.ShiftModifier) !== 0, root.pictureWidth, root.pictureHeight);
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            root.chosen();
        else if (event.key === Qt.Key_Escape)
            root.canceled();
        else
            return;
        event.accepted = true;
    }

    readonly property color scrim: Appearance.withAlpha(Appearance.colors.shadow, Tokens.screenshotCropScrimOpacity)

    Rectangle {
        color: root.scrim
        width: parent.width
        height: root.box.y
    }
    Rectangle {
        color: root.scrim
        y: root.box.y + root.box.height
        width: parent.width
        height: Math.max(0, parent.height - y)
    }
    Rectangle {
        color: root.scrim
        y: root.box.y
        width: root.box.x
        height: root.box.height
    }
    Rectangle {
        color: root.scrim
        x: root.box.x + root.box.width
        y: root.box.y
        width: Math.max(0, parent.width - x)
        height: root.box.height
    }

    Rectangle {
        x: root.box.x
        y: root.box.y
        width: root.box.width
        height: root.box.height
        color: "transparent"
        border.width: Tokens.screenshotCropBorderWidth
        border.color: Appearance.colors.accent
    }

    Repeater {
        model: [[0, 0], [0.5, 0], [1, 0], [1, 0.5], [1, 1], [0.5, 1], [0, 1], [0, 0.5]]

        Rectangle {
            required property var modelData
            width: Tokens.screenshotHandleSize
            height: Tokens.screenshotHandleSize
            x: root.box.x + root.box.width * modelData[0] - width / 2
            y: root.box.y + root.box.height * modelData[1] - height / 2
            radius: Tokens.radiusControl
            color: Appearance.colors.windowBackground
            border.width: Tokens.controlBorderWidth
            border.color: Appearance.colors.accent
        }
    }

    // Its size, above it (inside when it touches the top).
    Rectangle {
        x: Math.min(Math.max(root.box.x, 0), Math.max(0, root.width - width))
        y: root.box.y >= height + Tokens.spacingXs ? root.box.y - height - Tokens.spacingXs : root.box.y + Tokens.spacingSm
        width: sizeText.implicitWidth + 2 * Tokens.spacingSm
        height: sizeText.implicitHeight + Tokens.spacingXs
        radius: Tokens.radiusControl
        color: Appearance.colors.windowBackground

        Text {
            id: sizeText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: qsTr("%1 × %2").arg(root.part.w).arg(root.part.h)
            font.features: {"tnum": 1}
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }
    }

    MouseArea {
        id: area
        property string held: ""
        property point from: Qt.point(0, 0)
        property var before: null
        readonly property real reach: Tokens.densityMinHit / 2 / Math.max(root.viewScale, 0.001)
        property string over: "in"

        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: area.over === "" ? Qt.CrossCursor : area.over === "in" ? Qt.SizeAllCursor
            : area.over === "tl" || area.over === "br" ? Qt.SizeFDiagCursor : area.over === "tr" || area.over === "bl" ? Qt.SizeBDiagCursor
            : area.over === "l" || area.over === "r" ? Qt.SizeHorCursor : Qt.SizeVerCursor
        onPressed: mouse => {
            root.forceActiveFocus();
            area.from = Qt.point(mouse.x / root.viewScale, mouse.y / root.viewScale);
            area.held = Crop.partAt(root.part, area.from.x, area.from.y, area.reach);
            area.before = root.part;
        }
        onPositionChanged: mouse => {
            const x = mouse.x / root.viewScale, y = mouse.y / root.viewScale;
            if (!area.pressed) {
                area.over = Crop.partAt(root.part, x, y, area.reach);
                return;
            }
            root.part = area.held === "" ? Crop.between(area.from.x, area.from.y, x, y, root.pictureWidth, root.pictureHeight)
                : Crop.pulled(area.before, area.held, x - area.from.x, y - area.from.y, root.pictureWidth, root.pictureHeight);
        }
        onDoubleClicked: root.chosen()
    }
}
