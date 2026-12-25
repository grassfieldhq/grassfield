pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui

// What an archive holds (R-6.13.5, ADR-0089): how much of it there is, then its items in their folders, as Files orders them. A list to look at:
// Files opens the archive as a folder, or expands it.
FocusScope {
    id: root

    focus: true // the list scrolls with the keys (Content's loader)

    // PreviewApp.inspect, with `contents` (ArchiveContents::done).
    property var info: ({})
    property int fileIndex: 0
    property var backend: null
    readonly property var contents: root.info.contents ?? ({})

    readonly property bool canZoom: false
    readonly property bool canRotate: false
    readonly property bool canSearch: false
    readonly property string zoomLabel: ""
    readonly property int pageCount: 1
    property int currentPage: 0
    readonly property bool scrolled: list.contentY > list.originY

    function zoomIn(): void {
    }
    function zoomOut(): void {
    }
    function fit(): void {
    }
    function actualSize(): void {
    }
    function rotate(direction: int): void {
    }
    function goToPage(page: int): void {
    }

    readonly property string filesText: root.contents.files === 1 ? qsTr("1 file") : qsTr("%n files", "", root.contents.files ?? 0)
    readonly property string foldersText: (root.contents.folders ?? 0) === 0 ? "" : root.contents.folders === 1 ? qsTr("1 folder") : qsTr("%n folders", "", root.contents.folders)
    readonly property string summary: [root.filesText, root.foldersText, qsTr("%1 when expanded", "the size of what an archive holds").arg(root.contents.weight ?? "")].filter(t => t !== "").join(" · ")
    // What isn't in the list, and why.
    readonly property string rest: root.contents.left === "broken" ? qsTr("The rest of this archive can’t be read: it may be damaged.")
        : root.contents.left === "more" ? qsTr("This archive holds more: only its beginning was read.")
        : (root.contents.more ?? 0) === 0 ? "" : root.contents.more === 1 ? qsTr("And 1 more item") : qsTr("And %n more items", "", root.contents.more)

    Accessible.role: Accessible.List
    Accessible.name: qsTr("Contents of %1: %2").arg(DisplayName.text(root.info.name ?? "")).arg(root.summary)

    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    component Note: Text {
        width: list.width - 2 * Tokens.spacingLg
        x: Tokens.spacingLg
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyBodyLineHeight
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        Accessible.role: Accessible.StaticText
        Accessible.name: text
    }

    ListView {
        id: list
        objectName: "archiveItems"
        anchors.fill: parent
        focus: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.contents.rows ?? []
        reuseItems: true

        ScrollBar.vertical: ScrollBar {}

        Keys.onPressed: event => {
            const page = event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp;
            if (!page && event.key !== Qt.Key_Down && event.key !== Qt.Key_Up)
                return;
            const down = event.key === Qt.Key_PageDown || event.key === Qt.Key_Down;
            const step = page ? list.height - Tokens.previewSidebarItemHeight : 3 * Tokens.previewSidebarItemHeight;
            list.contentY = Math.max(list.originY, Math.min(Math.max(list.originY, list.originY + list.contentHeight - list.height), list.contentY + (down ? step : -step)));
            event.accepted = true;
        }

        header: Item {
            width: list.width
            height: summaryText.height + 2 * Tokens.spacingMd

            Note {
                id: summaryText
                objectName: "archiveSummary"
                y: Tokens.spacingMd
                text: root.summary
            }
        }

        delegate: Item {
            id: row
            required property int index
            required property var modelData
            readonly property string name: DisplayName.text(row.modelData.name)
            width: list.width
            height: Tokens.previewSidebarItemHeight
            Accessible.role: Accessible.ListItem
            Accessible.name: row.modelData.folder ? qsTr("%1, folder").arg(row.name) : qsTr("%1, %2", "a file's name, then its size").arg(row.name).arg(row.modelData.size) // raw-name-ok: row.name is DisplayName.text's

            ItemPicture {
                id: picture
                // Deep folders stop going right: their names keep half of the width.
                x: PixelGrid.snap(Tokens.spacingLg + Math.min(row.modelData.depth * Tokens.spacingLg, row.width / 2 - 2 * Tokens.spacingLg), root.pixelRatio)
                anchors.verticalCenter: parent.verticalCenter
                backend: root.backend
                size: Tokens.filesListIconSize
                source: row.modelData.icon
                folder: row.modelData.folder
            }

            ElidedText {
                anchors {
                    left: picture.right
                    leftMargin: Tokens.spacingSm
                    right: size.left
                    rightMargin: Tokens.spacingMd
                    verticalCenter: parent.verticalCenter
                }
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
                text: row.name
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                Accessible.ignored: true
            }

            Text {
                id: size
                anchors {
                    right: parent.right
                    rightMargin: Tokens.spacingLg
                    verticalCenter: parent.verticalCenter
                }
                textFormat: Text.PlainText
                text: row.modelData.size
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.features: ({"tnum": 1})
                Accessible.ignored: true
            }
        }

        footer: Item {
            width: list.width
            height: restText.text === "" ? Tokens.spacingMd : restText.height + 2 * Tokens.spacingMd

            Note {
                id: restText
                objectName: "archiveRest"
                y: Tokens.spacingMd
                text: root.rest
            }
        }
    }
}
