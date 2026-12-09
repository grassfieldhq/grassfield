import QtQuick

// The tile of an app without an icon (TintedIcon `fallback: "app"`; the UI audit of 2026-12-09, priority 12: a blank slot reads
// as broken): a rounded square at the system plate's inset and radius (iconMode.sysPlateInset, iconMode.sysPlateRadius) in
// Sauge (color.brand.sage), with the first letter of `label` in the brand ink (color.brand.ink, 5.4:1 on Sauge whatever the
// appearance and the backdrop: tests/unit/tst_iconfallback.qml) at iconMode.fallbackInitialScale of the tile, Inter 600; no
// letter under iconMode.minSize, where it would be too small to read. The host sizes it (TintedIcon's Loader fills the icon).
Item {
    id: root

    property string label: ""
    property int size: Tokens.dockIconSize
    readonly property string initial: root.label.trim().charAt(0).toLocaleUpperCase()

    Rectangle {
        id: tile
        objectName: "fallbackTile"
        readonly property real inset: Math.round(root.width * Tokens.iconModeSysPlateInset)
        readonly property int initialSize: Math.max(1, Math.round(tile.width * Tokens.iconModeFallbackInitialScale))
        x: tile.inset
        y: tile.inset
        width: root.width - 2 * tile.inset
        height: tile.width
        radius: tile.width * Tokens.iconModeSysPlateRadius
        color: Tokens.colorBrand.sage

        Text {
            anchors.centerIn: parent
            visible: root.size >= Tokens.iconModeMinSize && root.initial !== ""
            textFormat: Text.PlainText
            text: root.initial
            color: Tokens.colorBrand.ink
            font.family: Appearance.fontFamilyFor(tile.initialSize)
            font.pixelSize: tile.initialSize
            font.weight: Tokens.typographyTitleWeight
        }
    }
}
