pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// A section of Settings > Wallpaper (docs/audits/settings-parity-2026-10-26.md § Wallpaper): on the
// window's background, no group: its title (the section header, SectionHeader) and, when the tiles run past one row, Show All (n) at the right (Show Fewer
// once shown), then its WallpaperGrid. `lead`: the title's baseline below the section's top. The section ends where the next
// title is wallpaperAddSectionGap away: on the tiles' bottom, or wallpaperSectionGap minus that under their names. Anything
// declared inside goes under the tiles (a note, the online opt-in).
Item {
    id: root

    property string title: ""
    property alias model: gridItem.model
    property alias expanded: gridItem.expanded
    property real lead: Tokens.settingsWallpaperAddSectionGap
    readonly property alias grid: gridItem
    default property alias extra: extras.data

    signal activated(int index)
    signal removeRequested(int index)
    signal revealRequested(int index)

    width: parent ? parent.width : implicitWidth
    implicitWidth: Tokens.settingsContentMaxWidth
    implicitHeight: extras.y + extras.height + (extras.height === 0 && gridItem.named ? Tokens.settingsWallpaperSectionGap - Tokens.settingsWallpaperAddSectionGap : 0)
    Accessible.role: Accessible.Grouping
    Accessible.name: root.title

    // The section's title: Grassfield.Ui's one section header (docs/design-system.md section 12.21, Inter 13/600), its first
    // baseline `lead` below the section's top, beside Show All.
    SectionHeader {
        id: header
        objectName: "wallpaperSectionHeader"
        y: root.lead - baselineOffset
        width: parent.width - (more.visible ? more.width + Tokens.spacingLg : 0)
        text: root.title
    }

    // Show All (n) / Show Fewer: the shared icon button with a caption in the secondary colour, its text centred on the title's
    // line (UI audit of 2026-12-12, K3).
    ToolButton {
        id: more
        visible: gridItem.overflows
        anchors.right: parent.right
        // Its caption's centre a third of the body size above the title's baseline (`lead`): on the same line.
        y: Math.round(root.lead - height / 2 - Tokens.typographyBodySize / 3)
        text: gridItem.expanded ? qsTr("Show Fewer") : qsTr("Show All (%1)").arg(gridItem.model.length)
        tint: Appearance.windowSecondary
        onClicked: gridItem.expanded = !gridItem.expanded
    }

    WallpaperGrid {
        id: gridItem
        // Under a title that wraps (French, Text Size) too.
        y: Math.max(root.lead + Tokens.settingsWallpaperTilesTop, header.y + header.height)
        width: parent.width
        accessibleName: root.title
        onActivated: index => root.activated(index)
        onRemoveRequested: index => root.removeRequested(index)
        onRevealRequested: index => root.revealRequested(index)
        onExpandRequested: gridItem.expanded = true
    }

    Column {
        id: extras
        y: gridItem.y + gridItem.height
        width: parent.width
    }
}
