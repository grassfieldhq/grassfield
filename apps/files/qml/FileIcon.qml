pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "IconSource.js" as IconSource

// A file's picture: its KIO thumbnail when one exists, else the theme icon for its type, plus the
// symbolic-link emblem.
Item {
    id: root
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    property string iconName: ""
    property string thumbnail: ""
    property string emblem: ""
    property int size: Tokens.filesIconSize
    // A folder: its own colour setting ("" = the global folder colour) and symbol (FolderIcon).
    property bool isDir: false
    property string folderColor: ""
    property string folderGlyph: ""
    // The file shown, where the size can change (the icon view): its picture stays until the one of the new size is there. A cell
    // reused for another file starts from that file's own icon.
    property string file: ""
    onFileChanged: if (thumb.status === Image.Ready)
        thumb.pictureOf = root.file
    // Drawn over the accent fill of a selected, focused row (the plate and ink are then the opposite of the fill).
    property bool overAccent: false

    implicitWidth: size
    implicitHeight: size
    Accessible.role: Accessible.Graphic
    Accessible.ignored: true

    // The type icon follows the icon appearance mode (ADR-0014); thumbnails are content and are never tinted.
    // A folder icon follows the folder colour and shows its symbol; any other file the plain icon.
    Loader {
        anchors.fill: parent
        visible: !thumb.shown
        sourceComponent: root.isDir ? folderIcon : fileIcon
    }

    Component {
        id: fileIcon

        TintedIcon {
            size: root.size
            oversample: Tokens.filesThumbnailOversample
            overAccent: root.overAccent
            solidMaterial: true
            source: root.iconName !== "" ? IconSource.url(root.iconName) : ""
        }
    }

    Component {
        id: folderIcon

        FolderIcon {
            size: root.size
            oversample: Tokens.filesThumbnailOversample
            source: root.iconName !== "" ? IconSource.url(root.iconName) : ""
            folderColor: root.folderColor
            folderGlyph: root.folderGlyph
            overAccent: root.overAccent
            solidMaterial: true
        }
    }

    Image {
        id: thumb
        // The file whose picture was drawn last.
        property string pictureOf: ""
        readonly property bool shown: thumb.status === Image.Ready || (thumb.status === Image.Loading && root.file !== "" && thumb.pictureOf === root.file)
        // The picture's own size, read once it is there: while another one loads the item keeps its size.
        property size natural: Qt.size(0, 0)
        function read(): void {
            if (thumb.status !== Image.Ready)
                return;
            thumb.pictureOf = root.file;
            thumb.natural = Qt.size(thumb.implicitWidth, thumb.implicitHeight);
        }
        onStatusChanged: thumb.read()
        onImplicitWidthChanged: thumb.read()
        onImplicitHeightChanged: thumb.read()

        anchors.centerIn: parent
        // Never larger than it is: a small picture stays small in its box.
        width: Math.min(root.size, thumb.natural.width)
        height: Math.min(root.size, thumb.natural.height)
        source: root.thumbnail
        sourceSize: Qt.size(root.size * Tokens.filesThumbnailOversample, root.size * Tokens.filesThumbnailOversample)
        fillMode: Image.PreserveAspectFit
        retainWhileLoading: root.file !== ""
        asynchronous: true
        smooth: true
        mipmap: true
        visible: thumb.shown

        // Thin frame so light thumbnails stay distinct from the window background (made once a thumbnail shows).
        Loader {
            active: thumb.shown
            anchors.centerIn: parent
            sourceComponent: Rectangle {
                width: thumb.paintedWidth + 2 * root.hairline
                height: thumb.paintedHeight + 2 * root.hairline
                color: "transparent"
                border.width: root.hairline
                border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
            }
        }
    }

    // Only on a link (most rows have no emblem: nothing is made for them).
    Loader {
        active: root.emblem !== ""
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        sourceComponent: ThemeIcon {
            name: root.emblem
            size: Math.max(Tokens.filesListIconSize / 2, Math.min(Tokens.filesEmblemSize, root.size / 2))
            tint: false
        }
    }
}
