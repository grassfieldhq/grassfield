import QtQuick
import Grassfield.Ui

// A toggle of Quick Settings (docs/design-system.md section 12.12): a tile holding one RadioRow. 2x1: the disk, the name and the
// state; 1x1: the disk alone, the name and the state in a tooltip (and in the accessible name). The tile takes the accent while
// the toggle is on (Tile.on). A toggle with no hardware or service behind it is not shown, and the tiles after it close up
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

    on: toggleRow.on && toggleRow.available
    hovered: toggleRow.labelHovered
    visible: toggleRow.available
    // Above the tiles after it while its tooltip shows.
    z: toggleRow.pointerOver ? 1 : 0

    RadioRow {
        id: toggleRow
        width: parent.width
        height: parent.height
        compact: root.cols === 1
        inset: (Tokens.quicksettingsCell - Tokens.panelCcIconButton) / 2
        onToggled: root.toggled()
        onExpandToggled: root.expandToggled()
    }

    // A 1x1 tile shows no words of its own: its name and state show under the pointer.
    Tooltip {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height + Tokens.spacingXs
        text: toggleRow.accessibleName
        shown: root.cols === 1 && toggleRow.pointerOver
    }
}
