pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui

// What stands in place of a view when an item's content cannot show (R-6.13.5, ADR-0083): its icon, its name, its kind and size, why
// there is no preview, and for a folder how many items it holds, what they weigh and the first of them. `openText` names the button that
// opens the item, through Files (ItemOpener); the card draws it where the window has none of its own (`showButton`: the Viewer).
Item {
    id: root

    required property var backend
    required property int fileIndex
    // PreviewApp.inspect without `ok`.
    property var info: ({})
    property bool showButton: false

    readonly property bool isFolder: root.info.kind === "folder"
    readonly property alias openText: opener.openText
    readonly property alias failed: opener.failed

    ItemOpener {
        id: opener
        backend: root.backend
        fileIndex: root.fileIndex
        info: root.info
    }

    // Whether Files started.
    function open(): bool {
        return opener.open();
    }

    // What is being made of it (the pages of an office document, the list of an archive, a copy of an item of another place), "" for nothing: the card
    // says so with a line, then gives it its place.
    property string preparing: ""
    // How far that is, 0 to 1; below 0: not known.
    property real progress: -1

    // The folder's size: summed up on the backend's worker while the card shows it.
    property int weighing: 0
    property string folderWeight: ""
    onInfoChanged: root.weigh()
    Component.onCompleted: root.weigh()
    Component.onDestruction: {
        if (root.weighing !== 0)
            root.backend.cancelWeigh();
    }

    function weigh(): void {
        root.folderWeight = "";
        if (root.weighing !== 0)
            root.backend.cancelWeigh();
        root.weighing = root.isFolder && root.info.items !== undefined && root.info.away !== true ? root.backend.requestWeight(root.fileIndex) : 0;
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onWeighed(request: int, text: string, complete: bool): void {
            if (request === 0 || request !== root.weighing)
                return;
            root.weighing = 0;
            root.folderWeight = complete ? text : qsTr("more than %1", "a folder's size, when it took too long to sum up").arg(text);
        }
    }

    readonly property string count: root.info.items === undefined ? "" : root.info.items === 1 ? qsTr("1 item") : qsTr("%n items", "", root.info.items)
    // "Folder", or the type's own words.
    readonly property string kindText: DisplayName.text(root.info.type ?? "")
    readonly property string sizeText: !root.isFolder ? (root.info.weight ?? "")
        : root.count === "" || root.info.away === true ? root.count : qsTr("%1 · %2", "how many items a folder holds, then their size").arg(root.count).arg(root.weighing !== 0 ? qsTr("Calculating…") : root.folderWeight)
    readonly property string note: root.failed ? qsTr("Files could not be started.") : root.preparing !== "" ? root.preparing : (root.info.error ?? "")

    Accessible.role: Accessible.StaticText
    Accessible.name: [DisplayName.text(root.info.name ?? ""), root.kindText, root.sizeText, changed.visible ? changed.text : "", root.note].filter(t => t !== "").join(", ")

    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    component Line: Text {
        width: column.width
        visible: text !== ""
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyBodyLineHeight
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        Accessible.ignored: true
    }

    Column {
        id: column
        width: Math.min(parent.width - 2 * Tokens.spacingLg, Tokens.stateMessageMaxWidth)
        x: PixelGrid.snap((parent.width - width) / 2, root.pixelRatio)
        y: PixelGrid.snap(Math.max(0, (parent.height - height) / 2), root.pixelRatio)
        spacing: Tokens.spacingXs

        ItemPicture {
            anchors.horizontalCenter: parent.horizontalCenter
            objectName: "cardIcon"
            size: Tokens.previewCardIconSize
            source: root.info.icon ?? ""
            folder: root.isFolder
            token: root.info.token ?? -1
            backend: root.backend
        }

        ElidedText {
            objectName: "cardName"
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideMiddle
            textFormat: Text.PlainText
            text: DisplayName.text(root.info.name ?? "")
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyTitleWeight
            Accessible.ignored: true
        }

        Line {
            objectName: "cardKind"
            text: root.isFolder || root.sizeText === "" ? root.kindText : qsTr("%1 · %2", "a file's kind, then its size").arg(root.kindText).arg(root.sizeText)
        }

        Line {
            objectName: "cardFolderSize"
            text: root.isFolder ? root.sizeText : ""
        }

        Line {
            id: changed
            objectName: "cardChanged"
            visible: !root.isFolder && (root.info.changed ?? "") !== ""
            text: qsTr("Modified: %1").arg(root.info.changed ?? "")
        }

        Line {
            objectName: "cardNote"
            topPadding: Tokens.spacingSm
            text: root.note
        }

        Item {
            width: parent.width
            height: Tokens.spacingSm + line.height
            visible: root.preparing !== "" && !root.failed

            HorizonProgress {
                id: line
                objectName: "cardProgress"
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    bottom: parent.bottom
                }
                width: Tokens.previewCardIconSize
                value: Math.max(0, root.progress)
                indeterminate: root.progress < 0
                accessibleName: root.preparing
            }
        }

        // The folder's first items, in Files' order.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: Tokens.spacingMd
            visible: (root.info.first ?? []).length > 0

            Repeater {
                model: root.info.first ?? []

                Column {
                    id: tile
                    required property var modelData
                    width: Tokens.previewCardItemWidth
                    spacing: Tokens.spacingXs

                    ItemPicture {
                        anchors.horizontalCenter: parent.horizontalCenter
                        size: Tokens.previewCardItemSize
                        source: tile.modelData.icon
                        folder: tile.modelData.kind === "folder"
                        picture: tile.modelData.kind === "image"
                        token: tile.modelData.token
                        backend: root.backend
                    }

                    ElidedText {
                        x: Tokens.spacingXs
                        width: parent.width - 2 * Tokens.spacingXs
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle
                        textFormat: Text.PlainText
                        text: DisplayName.text(tile.modelData.name)
                        color: Appearance.windowSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                        Accessible.role: Accessible.StaticText
                        Accessible.name: text
                    }
                }
            }
        }

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.showButton && root.openText !== ""
            width: button.width
            height: button.height + Tokens.spacingSm

            Button {
                id: button
                objectName: "cardOpenButton"
                anchors.bottom: parent.bottom
                text: root.openText
                onClicked: root.open()
            }
        }
    }
}
