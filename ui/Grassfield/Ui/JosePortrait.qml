import QtQuick

// José's face (ADR-0126, docs/design-system.md section 12.30; owner decision Q-191): the portrait of the system's AI, on the tile of the app icons. The two files are
// written by branding/jose/build.py: on sage in the light appearance, on the green of the brand in the dark one. It is a picture of an identity and says no state: a word and
// the horizon line do. Under jose.portraitMinSize its features close up: a smaller place takes the symbol `jose` (Icon).
Item {
    id: root

    property real size: Tokens.josePortraitSize
    // A picture beside her name says nothing more than the name: hidden from assistive technology unless a host names it.
    property string accessibleName: ""
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property int devicePixels: PixelGrid.devicePixels(Math.max(Tokens.josePortraitMinSize, root.size), root.pixelRatio)
    // The picture is there (tests).
    readonly property bool ready: picture.status === Image.Ready

    implicitWidth: root.devicePixels / root.pixelRatio
    implicitHeight: root.devicePixels / root.pixelRatio
    width: implicitWidth
    height: implicitHeight
    Accessible.role: Accessible.Graphic
    Accessible.name: root.accessibleName
    Accessible.ignored: root.accessibleName === ""

    Image {
        id: picture
        anchors.fill: parent
        source: Appearance.dark ? Qt.resolvedUrl("jose/portrait-dark.svg") : Qt.resolvedUrl("jose/portrait.svg")
        // An SVG's sourceSize counts device pixels: decoded at the size it is drawn.
        sourceSize: Qt.size(root.devicePixels, root.devicePixels)
        smooth: true
    }
}
