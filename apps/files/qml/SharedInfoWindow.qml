pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "TagColors.js" as TagColors

// The card of several items (R-6.13.8; audit of 25 December 2026, E1.6): how many they are, what they weigh together, their first
// and last dates, and the tags and permissions they share. A value they do not share says so; a change is made to all of them.
// One item has its own card (InfoWindow).
Window {
    id: root
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(root, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    required property var app
    // FolderModel.sharedInfo().
    required property var info

    readonly property string heading: qsTr("%n items", "", root.info.count)
    // Total size: the files are added up from the listing, the folders measured (KIO::directorySize).
    property string size: ""
    // FilesApp.readShared(): permissions and tags, null until the disk has answered.
    property var shared: null
    property int request: -1

    title: qsTr("%1 Card").arg(root.heading)
    width: Tokens.filesInfoWindowWidth
    height: Tokens.filesInfoWindowHeight
    minimumWidth: Tokens.filesInfoWindowWidth
    minimumHeight: Tokens.filesInfoWindowHeight / 2
    color: Appearance.windowFill
    visible: true

    onClosing: Qt.callLater(root.destroy)

    function measure(): void {
        if (root.info.bytes < 0)
            return;
        if (root.info.measure.length === 0) {
            root.size = root.app.formatSize(root.info.bytes);
            return;
        }
        root.size = qsTr("Calculating…");
        root.app.directorySizes(root.info.measure, (bytes, files, folders) => {
            // A folder that can't be read: what is known is said, and that it is not all.
            if (bytes < 0) {
                root.size = root.info.files > 0 ? qsTr("%1 without the folders").arg(root.app.formatSize(root.info.bytes)) : qsTr("Unknown");
                return;
            }
            const size = root.app.formatSize(root.info.bytes + bytes);
            const n = root.info.count + files + folders;
            root.size = qsTr("%1 for %n items", "", n).arg(size);
        });
    }

    function readShared(): void {
        root.request = root.app.readShared(root.info.urls);
    }

    Component.onCompleted: {
        root.measure();
        root.readShared();
    }

    Connections {
        target: root.app
        function onSharedRead(request: int, result: var): void {
            if (request === root.request)
                root.shared = result;
        }
        // Tags or permissions changed, here or in another window: read again, once for many items.
        function onTagRevisionChanged(): void {
            Qt.callLater(root.readShared);
        }
        function onPermissionsChanged(url: url): void {
            Qt.callLater(root.readShared);
        }
    }

    Shortcut {
        sequences: [StandardKey.Close, "Escape"]
        // Only while this window is the key window (InfoWindow).
        enabled: root.app.focusWindow === root
        onActivated: root.close()
    }

    readonly property string mixed: qsTr("Mixed", "several items: a value they do not share")
    readonly property bool tagsShown: root.shared !== null && root.info.applications !== true
    readonly property bool permissionsShown: root.shared !== null && root.shared.local === true
    readonly property string tagNames: {
        if (!root.shared || !root.shared.tags)
            return "";
        const all = root.shared.tags.join(", ");
        const some = root.shared.someTags.join(", ");
        const part = some === "" ? "" : qsTr("on some: %1", "tags that only some of the items have").arg(some);
        return all === "" ? part : part === "" ? all : qsTr("%1; %2", "the tags of all the items; those of some").arg(all).arg(part);
    }

    readonly property var rows: [
        {label: qsTr("Kind:"), value: root.info.kind},
        {label: qsTr("Size:"), value: root.size},
        {label: qsTr("Where:"), value: root.info.applications === true ? "" : root.info.where !== "" ? DisplayName.text(root.info.where) : qsTr("Several folders")},
        {label: qsTr("Created:"), value: root.info.created},
        {label: qsTr("Modified:"), value: root.info.modified}
    ]

    // The labels' column, as InfoWindow's.
    FontMetrics {
        id: labelMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographySmallWeight
    }
    readonly property real labelColumn: {
        let widest = tagLine.labelImplicitWidth;
        const size = labelMetrics.font.pixelSize; // follows the text size
        for (const row of root.rows) {
            if (row.value !== "")
                widest = Math.max(widest, labelMetrics.advanceWidth(row.label));
        }
        return size > 0 ? Math.ceil(Math.min(Tokens.filesInfoLabelMaxWidth, widest)) : 0;
    }

    readonly property var accessChoices: [
        {id: "3", text: qsTr("Read & Write")}, {id: "1", text: qsTr("Read only")}, {id: "2", text: qsTr("Write only")}, {id: "0", text: qsTr("No Access")}
    ]

    // ADR-0015: the window draws its own chrome (InfoWindow).
    property string gfChromeRole: "info"

    UnifiedToolbar {
        id: chrome
        width: parent.width
        window: root
        style: "titlebar"
        title: root.title
        doubleClickAction: root.app.titlebarDoubleClick
        canMinimize: root.app.canMinimize
    }

    Flickable {
        anchors.fill: parent
        anchors.topMargin: chrome.height
        acceptedButtons: Qt.NoButton
        contentHeight: content.implicitHeight + 2 * Tokens.spacingLg
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: content
            x: Tokens.spacingLg
            y: Tokens.spacingLg
            width: parent.width - 2 * Tokens.spacingLg
            spacing: Tokens.spacingSm

            Row {
                spacing: Tokens.spacingMd
                width: parent.width

                // The preview pane's picture of several items.
                FileIcon {
                    size: Tokens.filesInfoIconSize
                    iconName: "folder-documents"
                }

                Column {
                    width: parent.width - Tokens.filesInfoIconSize - Tokens.spacingMd
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.spacingXs

                    Text {
                        textFormat: Text.PlainText
                        width: parent.width
                        text: root.heading
                        wrapMode: Text.WordWrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyTitleLineHeight
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyTitleSize
                        font.weight: Tokens.typographyTitleWeight
                        Accessible.role: Accessible.Heading
                        Accessible.name: text
                    }

                    Text {
                        objectName: "contentsText"
                        textFormat: Text.PlainText
                        width: parent.width
                        visible: text !== ""
                        text: root.info.contents !== "" ? root.info.contents : root.info.kind
                        wrapMode: Text.WordWrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyCaptionLineHeight
                        color: Appearance.windowSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: root.hairline
                color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
            }

            CardTags {
                id: tagLine
                visible: root.tagsShown
                width: content.width
                labelWidth: root.labelColumn
                reason: root.shared ? root.shared.tagsReason : ""
                names: root.tagNames
                model: TagColors.swatches(Tokens, root.app.colorTagNames, root.shared && root.shared.tagStates ? root.shared.tagStates : [])
                onChosen: index => root.app.toggleColorTag(root.info.urls, index)
            }

            Repeater {
                model: root.rows

                delegate: CardRow {
                    required property var modelData
                    width: content.width
                    label: modelData.label
                    value: modelData.value
                    labelWidth: root.labelColumn
                }
            }

            CardRow {
                visible: root.permissionsShown
                width: content.width
                header: qsTr("Sharing & Permissions")
            }

            Column {
                visible: root.permissionsShown
                width: content.width
                spacing: Tokens.spacingXs
                Accessible.role: Accessible.Table
                Accessible.name: qsTr("Sharing & Permissions")

                Repeater {
                    model: root.permissionsShown ? [
                        {who: 0, person: root.shared.owner === "" ? qsTr("Several owners") : root.shared.ownedByMe ? qsTr("%1 (Me)").arg(root.shared.owner) : root.shared.owner},
                        {who: 1, person: root.shared.group === "" ? qsTr("Several groups") : root.shared.group},
                        {who: 2, person: qsTr("everyone")}
                    ] : []

                    delegate: CardAccessRow {
                        id: accessRow
                        required property var modelData
                        width: parent.width
                        name: accessRow.modelData.person
                        groups: accessRow.modelData.who === 1 && root.shared.editable ? root.shared.groups : []
                        group: root.shared.group
                        mixedText: qsTr("Several groups")
                        editable: root.shared.editable
                        access: root.shared.access[accessRow.modelData.who]
                        choices: (accessRow.access < 0 ? [{id: "-1", text: root.mixed}] : []).concat(root.accessChoices)
                        onGroupPicked: group => root.app.setSharedGroup(root.info.urls, group)
                        onAccessPicked: access => root.app.setSharedAccess(root.info.urls, accessRow.modelData.who, access)
                    }
                }

                // The padlock: closed with the reason when one of the items can't be changed here.
                CardLock {
                    visible: !root.shared || !root.shared.editable
                    width: content.width
                    reason: root.shared && root.shared.reason ? root.shared.reason : ""
                }
            }
        }
    }
}
