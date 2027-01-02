pragma ComponentBehavior: Bound
import QtQuick

// A tiling glyph (docs/specs/tiling.md TL23, TL25): a miniature screen, an outline with the zones of a place or an arrangement
// inside it. `zones` are [x, y, w, h] in twelfths of the screen, as in the tiling.layout* tokens; the zone `own` (the window
// that asks) is drawn in full, the others light (parity row M19); own -1 draws every zone in full, a number past the last
// zone none. Sizes follow the tiling.glyph* tokens at the popover size and scale with `width` (a menu row draws it at the
// icon size). `interactive` (a layout of the popover's Layouts section, TL27): each zone takes the pointer, zoneHovered
// (-1 when it leaves) and zoneClicked report it, and each is a button named by `zoneNames`; `numbered` shows each zone's
// number (the number keys, TL26). `disabledZones` (indices) are unavailable: drawn at the disabled opacity, taking no
// pointer and no press (a zone the window does not fit, ADR-0036 D69: greyed, never hidden).
Item {
    id: root

    property var zones: []
    property int own: 0
    property color color: Appearance.colors.text
    property bool interactive: false
    property bool numbered: false
    property var zoneNames: []
    property var disabledZones: []

    signal zoneHovered(int index)
    signal zoneClicked(int index)

    readonly property real ratio: width / Tokens.tilingGlyphWidth
    // The outline, the inset and the gap scale down with a smaller glyph, never up: a larger one (the Layouts section) keeps
    // the popover's line weight. The Layout Strip's miniatures, large enough to aim at, set a gap and a corner of their own.
    readonly property real lineRatio: Math.min(1, root.ratio)
    readonly property real stroke: Math.max(1, Tokens.tilingGlyphStroke * root.lineRatio)
    readonly property real inset: Tokens.tilingGlyphInset * root.lineRatio
    property real gap: Tokens.tilingGlyphGap * root.lineRatio
    property real corner: Tokens.tilingGlyphRadius * root.ratio
    // The area inside the outline the zones share.
    readonly property real innerX: root.stroke + root.inset
    readonly property real innerW: root.width - 2 * root.innerX
    readonly property real innerH: root.height - 2 * root.innerX
    // Device pixels per logical pixel: each zone starts and ends on a device pixel, and the gap is one at least. At 20 px wide the gap is
    // 0.77 px: two columns were one block (VQ-050).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real drawnGap: PixelGrid.stroke(root.gap, root.pixelRatio)

    // The edge of a zone at `twelfths` of a side `inner` long: the outline's side keeps the inset, a side shared with another zone half the
    // gap. `starts`: the zone begins there.
    function edge(twelfths: real, inner: real, starts: bool): real {
        if (twelfths <= 0 || twelfths >= 12)
            return PixelGrid.snap(root.innerX + inner * Math.max(0, Math.min(1, twelfths / 12)), root.pixelRatio);
        return PixelGrid.snap(root.innerX + inner * twelfths / 12 - root.drawnGap / 2, root.pixelRatio) + (starts ? root.drawnGap : 0);
    }

    implicitWidth: Tokens.tilingGlyphWidth
    implicitHeight: Math.round(root.width * Tokens.tilingGlyphHeight / Tokens.tilingGlyphWidth)
    width: implicitWidth
    height: implicitHeight
    Accessible.role: Accessible.Graphic
    Accessible.ignored: true

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: root.stroke
        border.color: root.color
        radius: root.corner
    }

    Repeater {
        model: root.zones

        Rectangle {
            id: zone

            required property var modelData
            required property int index

            readonly property real x0: root.edge(zone.modelData[0], root.innerW, true)
            readonly property real x1: root.edge(zone.modelData[0] + zone.modelData[2], root.innerW, false)
            readonly property real y0: root.edge(zone.modelData[1], root.innerH, true)
            readonly property real y1: root.edge(zone.modelData[1] + zone.modelData[3], root.innerH, false)
            readonly property bool available: (root.disabledZones || []).indexOf(zone.index) < 0

            x: zone.x0
            y: zone.y0
            width: Math.max(0, zone.x1 - zone.x0)
            height: Math.max(0, zone.y1 - zone.y0)
            radius: Math.max(0, root.corner - root.innerX)
            // A disabled zone: fainter than a light one, never in full (withAlpha sets the alpha).
            color: !zone.available ? Appearance.withAlpha(root.color, Tokens.tilingGlyphOtherOpacity * Tokens.materialDisabledOpacity)
                : root.own < 0 || zone.index === root.own ? root.color : Appearance.withAlpha(root.color, Tokens.tilingGlyphOtherOpacity)
            Accessible.role: Accessible.Button
            Accessible.name: zone.index < root.zoneNames.length ? String(root.zoneNames[zone.index]) : ""
            Accessible.ignored: !root.interactive
            Accessible.onPressAction: if (root.interactive && zone.available)
                root.zoneClicked(zone.index)

            Text {
                visible: root.numbered
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: String(zone.index + 1)
                color: root.color
                font.family: Appearance.fontFamily
                font.pixelSize: Math.max(1, Math.min(zone.height, zone.width) * Tokens.tilingGlyphNumberScale)
                font.weight: Tokens.typographyTitleWeight
            }

            MouseArea {
                anchors.fill: parent
                enabled: root.interactive && zone.available
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                onEntered: root.zoneHovered(zone.index)
                onExited: root.zoneHovered(-1)
                onClicked: root.zoneClicked(zone.index)
            }
        }
    }
}
