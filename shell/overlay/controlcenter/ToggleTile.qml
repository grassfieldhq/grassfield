import QtQuick
import Grassfield.Ui

// A toggle of Quick Settings (docs/design-system.md section 12.12): a tile holding one RadioRow, two cells wide: the disk, the name
// and the state, always in words (audit of 2026-12-24: four toggles were a glyph alone). The tile takes the accent while the toggle
// is on (Tile.on). A toggle with no hardware or service behind it is not shown, and the tiles after it close up
// (the host lays them out in a Flow).
Tile {
    id: root

    property alias iconName: toggleRow.iconName
    property alias title: toggleRow.title
    property alias subtitle: toggleRow.subtitle
    property alias toggleOn: toggleRow.on
    property alias available: toggleRow.available
    property alias expandable: toggleRow.expandable
    property alias expanded: toggleRow.expanded
    property alias switches: toggleRow.switches
    // The row, for the host's focus handling.
    readonly property alias row: toggleRow

    signal toggled
    signal expandToggled

    cols: 2
    on: toggleRow.on && toggleRow.available
    hovered: toggleRow.labelHovered
    visible: toggleRow.available

    RadioRow {
        id: toggleRow
        width: parent.width
        height: parent.height
        inset: (Tokens.quicksettingsCell - Tokens.panelCcIconButton) / 2
        onToggled: root.toggled()
        onExpandToggled: root.expandToggled()
    }
}
