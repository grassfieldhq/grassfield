import QtQuick
import QtQuick.Window

// The sidebar of an app window, edge to edge in Highland Mist (cahier des charges § 6.3: "les barres latérales bord à bord en
// Brume"; docs/design-system.md sections 4.3, 12.1 and 12.9). The host fills its sidebar slot with it, from the window's left,
// top and bottom edges to the content (`anchors.fill: slot`); the window's own rounded corners clip it, so it has no radius,
// no rim of its own and no shadow. Its ground is `sidebarFill`, the sidebar class's density of the Mist tint over the window's
// paper: an app window is opaque (no blur region is asked for an app window), so the sidebar is the Mist of the sidebar class
// without blur, its tint, grain and matt edge kept (the Reduced profile of the cahier des charges § 5.2). The grain shows at
// the Mist levels (not under Reduce Transparency or Increase Contrast); the matt edge runs down its content side, doubled by
// Increase Contrast, which also draws the control outline of every shared control there.
Rectangle {
    id: root

    // The window's own ratio (what its surface is drawn at), the screen's where there is no window yet: on a fractional-scale
    // surface the two can differ.
    readonly property real pixelRatio: Math.max(1, root.Window.window ? root.Window.window.devicePixelRatio : Screen.devicePixelRatio)
    // The side the content lies on: the matt edge runs down it ("right" for a sidebar on the window's left).
    property string contentSide: "right"

    color: Appearance.colors.sidebarFill

    // The Mist of the sidebar class over the sidebar's own ground: its tint is the same colour, so it adds only the grain fixed to
    // the screen (no dew rim: the window's top edge carries the horizon line of the key window, R-4.1.8).
    Material {
        id: mist
        objectName: "sidebarMist"
        anchors.fill: parent
        mistClass: "sidebar"
        tintColor: root.color
        radius: 0
        shadowEnabled: false
        highlightEnabled: false
        borderEnabled: false
    }

    // The matt edge on the content side, one device pixel (Increase Contrast: the control outline of every shared control).
    Rectangle {
        objectName: "sidebarEdge"
        x: root.contentSide === "right" ? root.width - width : 0
        width: Appearance.increaseContrast ? Tokens.controlBorderWidth : mist.hairline
        height: root.height
        color: Appearance.increaseContrast ? Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)
            : Appearance.withAlpha(mist.mistEdgeColor, mist.mistEdgeOpacity)
    }
}
