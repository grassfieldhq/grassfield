import QtQuick
import QtQuick.Window
import Grassfield.Ui

// One tile of Quick Settings (cahier des charges § 6.7; docs/design-system.md section 12.12): the near plane of the panel's two
// reliefs (cahier § 5.2, "Deux reliefs"), laid on the one Mist surface the host draws (QuickSettings.qml). A tile is no surface
// of its own: it has no blur, grain or shadow. cols x rows are spans of the 4-column grid (cells of quicksettings.cell,
// quicksettings.gap apart); rows 0: the height follows `contentHeight` (the levels tile).
// At rest a tile takes the text colour at quicksettings.tileFillOpacity* inside and quicksettings.tileOutlineOpacity round it;
// `on` (a toggle that is on) gives it the accent's tint and outline instead (quicksettings.tileOnTintOpacity,
// tileOnOutlineOpacity): the language of the window capsule (12.3), one language for Grassfield's controls. Increase Contrast
// doubles the outline. The state is never in the colour alone: the toggle's disk and its state line say it too (R-8.4).
Item {
    id: root

    property int cols: 1
    property int rows: 1
    property real radius: Tokens.quicksettingsRadiusTile
    property real contentHeight: 0
    property bool on: false
    // False: the tile draws no plate (it stands alone on a Mist of its own: the Now Playing popover).
    property bool plateShown: true
    // The pointer is over a part of the tile that acts (its name and state): the shared hover over the plate, in motion.fast.
    property bool hovered: false

    readonly property real spanWidth: cols * Tokens.quicksettingsCell + (cols - 1) * Tokens.quicksettingsGap
    readonly property real spanHeight: rows * Tokens.quicksettingsCell + (rows - 1) * Tokens.quicksettingsGap

    default property alias body: slot.data

    width: spanWidth
    height: rows > 0 ? spanHeight : contentHeight

    Rectangle {
        id: plate

        readonly property color tone: root.on ? Appearance.colors.accent : Appearance.colors.text
        readonly property real fillOpacity: root.on ? Tokens.quicksettingsTileOnTintOpacity
            : (Appearance.dark ? Tokens.quicksettingsTileFillOpacityDark : Tokens.quicksettingsTileFillOpacityLight)
        readonly property real outlineOpacity: (root.on ? Tokens.quicksettingsTileOnOutlineOpacity : Tokens.quicksettingsTileOutlineOpacity)
            * (Appearance.increaseContrast ? 2 : 1)

        objectName: "tilePlate"
        visible: root.plateShown
        anchors.fill: parent
        radius: Math.min(root.radius, root.height / 2)
        antialiasing: true
        color: Appearance.withAlpha(plate.tone, plate.fillOpacity)
        // One device pixel at every scale.
        border.width: 1 / Math.max(1, Screen.devicePixelRatio)
        border.color: Appearance.withAlpha(plate.tone, Math.min(1, plate.outlineOpacity))

        Behavior on color {
            ColorAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
    }

    Rectangle {
        objectName: "tileHover"
        visible: root.plateShown
        anchors.fill: parent
        radius: plate.radius
        antialiasing: true
        color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
        opacity: root.hovered ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
    }

    Item {
        id: slot
        anchors.fill: parent
    }
}
