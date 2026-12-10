import QtQuick
import Grassfield.Ui

// The soft vertical gradient of a Settings row tile (a pane's rows, header cards and hero; the sidebar has none since the UI
// audit of 2026-12-09, 5.10), a lighter top over a deeper bottom in the color.tile family: no text sits on a tile and the white
// glyph holds 3:1 on both ends (gate A2). Use as `gradient: TileGradient { name: "blue" }`; an unknown name draws graphite.
Gradient {
    id: root

    // blue, green, red, pink, purple, orange or graphite.
    property string name: "graphite"
    readonly property var tiles: Tokens.colorTile
    readonly property bool known: root.tiles[root.name] !== undefined

    GradientStop {
        position: 0.0
        color: root.known ? root.tiles[root.name + "Top"] : root.tiles.graphiteTop
    }
    GradientStop {
        position: 1.0
        color: root.known ? root.tiles[root.name] : root.tiles.graphite
    }
}
