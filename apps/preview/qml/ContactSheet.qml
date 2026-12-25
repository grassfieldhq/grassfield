pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The contact sheet of a Glance (ADR-0084): every item its arrows go through, as a picture and a name. The arrows, Home, End and the
// page keys move, Return or a click shows the item. The current cell has the one row plate (SidebarRow), as the Viewer's pages do.
FocusScope {
    id: root

    required property var backend
    // The item Glance shows.
    required property int current
    // The cell the keyboard is on.
    readonly property alias index: grid.currentIndex
    readonly property var items: root.backend.files

    signal chosen(int index)

    function look(): void {
        grid.currentIndex = root.current;
        grid.positionViewAtIndex(root.current, GridView.Contain);
        grid.forceActiveFocus();
    }

    function move(delta: int): void {
        grid.currentIndex = Math.max(0, Math.min(grid.count - 1, grid.currentIndex + delta));
    }

    GridView {
        id: grid
        objectName: "contactSheet"

        readonly property int columns: Math.max(1, Math.floor(width / Tokens.previewSheetCellWidth))
        readonly property int pageRows: Math.max(1, Math.floor(height / cellHeight))

        anchors.fill: parent
        focus: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cellWidth: Math.floor(width / columns)
        cellHeight: Tokens.previewSheetCellHeight
        highlightFollowsCurrentItem: false
        model: root.items.length
        currentIndex: root.current
        Accessible.role: Accessible.List
        Accessible.name: qsTr("Contact sheet")
        onCurrentIndexChanged: grid.positionViewAtIndex(grid.currentIndex, GridView.Contain)

        ScrollBar.vertical: ScrollBar {}

        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Left:
                root.move(-1);
                break;
            case Qt.Key_Right:
                root.move(1);
                break;
            case Qt.Key_Up:
                if (grid.currentIndex >= grid.columns)
                    root.move(-grid.columns);
                break;
            case Qt.Key_Down:
                // From a row above a shorter last one: its last item.
                if (Math.floor(grid.currentIndex / grid.columns) < Math.floor((grid.count - 1) / grid.columns))
                    root.move(grid.columns);
                break;
            case Qt.Key_PageUp:
                root.move(-grid.columns * grid.pageRows);
                break;
            case Qt.Key_PageDown:
                root.move(grid.columns * grid.pageRows);
                break;
            case Qt.Key_Home:
                root.move(-grid.count);
                break;
            case Qt.Key_End:
                root.move(grid.count);
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
                root.chosen(grid.currentIndex);
                break;
            default:
                return;
            }
            event.accepted = true;
        }

        delegate: Item {
            id: cell

            required property int index
            readonly property var file: root.items[cell.index] ?? {}
            readonly property bool selected: GridView.isCurrentItem

            width: grid.cellWidth
            height: grid.cellHeight
            Accessible.role: Accessible.ListItem
            Accessible.name: label.text
            Accessible.selected: cell.selected
            Accessible.onPressAction: root.chosen(cell.index)

            SidebarRow {
                id: plate
                objectName: "sheetPlate"
                anchors.fill: parent
                anchors.margins: Tokens.spacingXs
                radius: Tokens.previewPlateRadius
                selected: cell.selected
                hovered: mouse.containsMouse
            }

            ItemPicture {
                id: picture
                anchors {
                    top: plate.top
                    topMargin: Tokens.spacingSm
                    horizontalCenter: plate.horizontalCenter
                }
                size: Tokens.previewSheetPictureSize
                source: cell.file.icon ?? ""
                folder: cell.file.kind === "folder"
                picture: cell.file.kind !== "folder"
                token: cell.file.token ?? -1
                backend: root.backend
            }

            ElidedText {
                id: label
                anchors {
                    top: picture.bottom
                    bottom: plate.bottom
                    left: plate.left
                    right: plate.right
                    leftMargin: Tokens.spacingSm
                    rightMargin: Tokens.spacingSm
                }
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
                text: DisplayName.text(cell.file.name ?? "")
                color: plate.textColor
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                Accessible.ignored: true
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.chosen(cell.index)
            }
        }
    }
}
