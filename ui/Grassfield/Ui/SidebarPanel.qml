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
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    // The side the content lies on: the matt edge runs down it ("right" for a sidebar on the window's left).
    property string contentSide: "right"

    // The width the sidebar's labels ask for (R-8.4; usage audit of 2026-12-24, D11: the names were cut at a larger Text Size and in
    // French). The host names its rows (`labels`), what stands beside a label in a row, margins included (`labelRoom`), and its
    // own width (`baseWidth`), and takes `fittedWidth`: never under its own width, never over sidebar.maxWidth, whole device pixels.
    property var labels: []
    property real labelRoom: 0
    property real baseWidth: 0
    readonly property real fittedWidth: {
        void labelMetrics.font;
        let longest = 0;
        for (const label of root.labels)
            longest = Math.max(longest, labelMetrics.advanceWidth(label));
        const wanted = Math.min(Math.ceil(longest + root.labelRoom), Tokens.sidebarMaxWidth);
        return PixelGrid.snap(Math.max(root.baseWidth, wanted), root.pixelRatio);
    }

    FontMetrics {
        id: labelMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        font.weight: Tokens.typographyMenuWeight
    }

    color: Appearance.colors.sidebarFill

    // The Mist of the sidebar class over the sidebar's own ground: its tint is the same colour, so it adds only the grain fixed to
    // the screen (no dew rim: the window's top edge carries the toolbar).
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
        width: Appearance.increaseContrast ? PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio) : mist.hairline
        height: root.height
        color: Appearance.increaseContrast ? Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)
            : Appearance.withAlpha(mist.mistEdgeColor, mist.mistEdgeOpacity)
    }
}
