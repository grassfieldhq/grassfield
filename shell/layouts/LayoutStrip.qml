pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The Layout Strip's plate (docs/specs/tiling.md TL40; docs/design-system.md section 12.23): one row of layouts in miniature on
// Highland Mist, larger than the layout menu's, the person's own first. It takes no input: during a drag the pointer is the
// compositor's, which reads the zone under it from the boxes payload() gives and says which one it is (`layoutId`, `zone`). As
// many layouts as the room holds, the active one always among them.
Item {
    id: root

    // [{id, name, zones, disabledZones}], zones in twelfths.
    property var layouts: []
    property string activeId: ""
    // The room the strip may take across the display.
    property real room: 0
    // The zone under the pointer ("" and -1: none).
    property string layoutId: ""
    property int zone: -1

    readonly property int capacity: Math.max(1, Math.floor((root.room - Tokens.tilingStripGap) / (Tokens.tilingStripGlyphWidth + Tokens.tilingStripGap)))
    readonly property var shown: {
        const first = root.layouts.slice(0, root.capacity);
        const active = root.layouts.find(l => l.id === root.activeId);
        if (active && first.indexOf(active) < 0)
            first[first.length - 1] = active;
        return first;
    }

    // Where the miniatures' zones are, with the plate at (x, y) on `output` (layout coordinates): what the plugin takes.
    function payload(output: string, x: real, y: real): string {
        // Hundredths of a pixel: no more than the plugin needs, and never an exponent.
        const box = (bx, by, bw, bh) => [bx, by, bw, bh].map(v => Math.round(v * 100) / 100);
        const layouts = [];
        for (let i = 0; i < glyphs.count; ++i) {
            const glyph = glyphs.itemAt(i) as TileGlyph;
            if (glyph)
                layouts.push({layout: root.shown[i].id, box: box(x + row.x + glyph.x + glyph.innerX, y + row.y + glyph.y + glyph.innerX, glyph.innerW, glyph.innerH)});
        }
        return layouts.length === 0 ? "" : JSON.stringify({output: output, box: box(x, y, root.width, root.height), layouts: layouts});
    }

    implicitWidth: row.width + 2 * Tokens.tilingStripGap
    implicitHeight: row.height + 2 * Tokens.tilingStripGap
    width: implicitWidth
    height: implicitHeight
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Window layouts")

    Material {
        anchors.fill: parent
        mistClass: "panel"
        radius: Tokens.radiusPanel
    }

    Row {
        id: row
        x: Tokens.tilingStripGap
        y: Tokens.tilingStripGap
        spacing: Tokens.tilingStripGap

        Repeater {
            id: glyphs
            model: root.shown

            TileGlyph {
                required property var modelData

                width: Tokens.tilingStripGlyphWidth
                gap: Tokens.spacingXs
                // Concentric with the plate's corner.
                corner: Tokens.radiusPanel - Tokens.tilingStripGap
                zones: modelData.zones
                disabledZones: modelData.disabledZones
                // The zone under the pointer in full, the others light: a number past the last zone draws them all light.
                own: root.layoutId === modelData.id ? root.zone : modelData.zones.length
                Accessible.ignored: false
                Accessible.name: modelData.name
            }
        }
    }
}
