import QtQuick

// The one selection ring (docs/design-system.md section 12.13: the horizon-line selection ring; UI audit of 2026-12-09, T4):
// the chosen item of a keyboard-driven surface (the Overview's desktops, windows and minimized strip, the Switcher's app,
// Search's selected row) is told by a shape, not a tint (R-8.4). Tokens.selectionRingWidth of the horizon line's colour
// (colors.accentLine) where it holds control.focusRingMinContrast on the surface under it, else the text colour, as every ring
// falls back (docs/design-system.md section 11; Accent.focusRing).
// Put it inside the item and show it with `visible`. Outside (the default), it stands Tokens.selectionRingGap off the item's
// shape and grows outwards, so the item keeps its size and its picture is never covered; `inside` draws it on the item's own
// edge, within it (a row of a list, so it never covers its neighbours). `shapeRadius` is the item's corner: the ring stays
// concentric. The keyboard focus ring (FocusRing) and the drop ring (DropRing) are the two other rings; none is redrawn by hand
// (tests/ci/rings.py).
Rectangle {
    id: root

    // The item's corner radius; the ring's corner is concentric with it.
    property real shapeRadius: 0
    // Drawn on the item's edge, within it, instead of outside it.
    property bool inside: false
    // The surface the ring is drawn over, for the fallback: the material's tint by default (the shell's panels), the window's
    // paper in an app.
    property color surface: Appearance.colors.materialTint
    // The ring's colour: the horizon line's where it holds on the surface, else the text colour.
    property color ringColor: Accent.focusRing(Appearance.colors.accentLine, root.surface, Appearance.colors.text, Tokens.controlFocusRingMinContrast)

    // A second line of the same width round the first one, for a ring that lies on a picture no single colour shows on (the Overview's windows
    // on the wallpaper; docs/design-system.md section 12.13); none by default.
    property color edgeColor: "transparent"

    // How far the ring's outer edge is from the item's: the gap, then the ring; nothing inside.
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073): the ring and its gap are whole device pixels.
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real ringWidth: PixelGrid.stroke(Tokens.selectionRingWidth, root.pixelRatio)
    readonly property real outset: root.inside ? 0 : root.ringWidth + PixelGrid.stroke(Tokens.selectionRingGap, root.pixelRatio)

    objectName: "selectionRing"
    anchors.fill: parent
    anchors.margins: -root.outset
    radius: root.shapeRadius > 0 ? root.shapeRadius + root.outset : 0
    color: "transparent"
    border.width: root.ringWidth
    border.color: root.ringColor
    // Not a target of the pointer: the item under it keeps every click.
    enabled: false
    Accessible.ignored: true

    Rectangle {
        objectName: "selectionRingEdge"
        anchors.fill: parent
        anchors.margins: -root.ringWidth
        visible: root.edgeColor.a > 0
        radius: root.radius > 0 ? root.radius + root.ringWidth : 0
        color: "transparent"
        border.width: root.ringWidth
        border.color: root.edgeColor
    }
}
