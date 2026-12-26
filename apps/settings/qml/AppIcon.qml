import QtQuick
import Grassfield.Ui

// A desktop entry's icon (image://icon: the icon theme, or an absolute path), else the apps symbol, monochrome in the window's
// secondary ink on no tile (Settings' rows carry no coloured tiles; UI audit of 2026-12-09, 5.10).
Item {
    id: root

    property string icon: ""
    // The symbol's colour (a selected row's own text colour: the secondary ink cannot be seen on the accent).
    property color symbolColor: Appearance.windowSecondary

    implicitWidth: Tokens.settingsRowPictureSize
    implicitHeight: Tokens.settingsRowPictureSize

    Image {
        id: picture
        anchors.fill: parent
        source: root.icon !== "" ? "image://icon/" + root.icon : ""
        sourceSize: Qt.size(2 * root.width, 2 * root.height)
        fillMode: Image.PreserveAspectFit
        smooth: true
        asynchronous: true
        // The provider answers 1 x 1 for an icon it does not know.
        visible: status === Image.Ready && implicitWidth > 1
    }

    Icon {
        followsText: false
        objectName: "appIconFallback"
        anchors.centerIn: parent
        visible: !picture.visible
        name: "apps"
        size: Math.min(root.width, Tokens.settingsRowSymbolSize)
        color: root.symbolColor
    }
}
