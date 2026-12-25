pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// An item's picture on a card: a small one of an image, a folder in its own colour and symbol, the icon theme's drawing of any other
// type (as Files draws them: FileIcon.qml), in the chosen icon appearance.
Item {
    id: root

    required property var backend
    required property int size
    // image://typeicon/…
    property string source: ""
    property bool folder: false
    // An image: decoded at this size by the bounded thumbnail decoder (PreviewImageProvider), the type's icon until it is there. Any
    // other file: the thumbnail Files made of it, the icon when there is none (the decoder then answers one empty pixel).
    property bool picture: false
    property int token: -1

    width: root.size
    height: root.size
    Accessible.role: Accessible.Graphic
    Accessible.ignored: true

    Loader {
        anchors.fill: parent
        active: root.source !== ""
        visible: !thumbnail.visible
        sourceComponent: root.folder ? folderIcon : typeIcon
    }

    Component {
        id: typeIcon

        TintedIcon {
            objectName: "typeIcon"
            size: root.size
            solidMaterial: true
            asynchronous: false
            source: root.source
        }
    }

    Component {
        id: folderIcon

        FolderIcon {
            readonly property var look: root.token < 0 ? {} : root.backend.folderStyle(root.token)
            objectName: "folderIcon"
            size: root.size
            solidMaterial: true
            asynchronous: false
            source: root.source
            folderColor: look.color ?? ""
            folderGlyph: look.glyph ?? ""
        }
    }

    Image {
        id: thumbnail
        objectName: "thumbnail"
        anchors.fill: parent
        source: root.picture && root.token >= 0 ? "image://preview/thumb/" + root.token : ""
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        mipmap: true
        visible: status === Image.Ready && implicitWidth > 1
    }
}
