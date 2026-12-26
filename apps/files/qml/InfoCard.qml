pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "TagColors.js" as TagColors

// The card of one item (CardWindow): its name, kind, size (folders are measured with KIO::directorySize), location, dates, and Sharing &
// Permissions: the owner, the group and everyone with their privilege pop-ups, editable for the user's own items (ADR-0028 option
// 1), the reason shown beside the padlock otherwise.
Item {
    id: root
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    required property var app
    // FolderModel.info() map.
    required property var info

    property string folderSize: ""

    // Tags, read again whenever Files writes tags (FilesApp.tagRevision).
    readonly property string tagsReason: {
        void root.app.tagRevision;
        void root.permissions;
        return root.app.tagsUnavailable([root.info.url]);
    }
    readonly property var tagStates: {
        void root.app.tagRevision;
        void root.permissions;
        // Also for a read-only item: its tags show (disabled swatches), only changing them is refused.
        return root.app.colorTagStates([root.info.url]);
    }
    // Every tag of the item by name, those of other applications too (the swatches show the colour ones). Read live:
    // `info` is the snapshot taken when the window opened.
    readonly property string tagNames: {
        void root.app.tagRevision;
        void root.permissions;
        return root.app.tagNamesOf(root.info.url).join(", ");
    }

    readonly property string comment: {
        void root.app.tagRevision;
        void root.permissions;
        return root.isApplication ? "" : root.app.commentOf(root.info.url);
    }
    readonly property string commentReason: {
        void root.app.tagRevision;
        void root.permissions;
        return root.isApplication ? "" : root.app.commentUnavailable(root.info.url);
    }

    // What the item says of itself (FilesApp.factsOf): empty until it is read, away from the interface.
    readonly property var facts: {
        void root.app.factsRevision;
        return root.isApplication || root.info.isDir ? [] : root.app.factsOf(root.info.url, root.info.stamp ?? "");
    }

    // The folder's own look, read again whenever Files writes one (FilesApp.folderStyleRevision).
    readonly property var folderStyle: {
        void root.app.folderStyleRevision;
        return root.info.isDir ? root.app.folderStyleOf(root.info.url) : {color: "", glyph: ""};
    }
    readonly property string customizeReason: {
        void root.permissions;
        return root.info.isDir ? root.app.folderStyleUnavailable([root.info.url]) : "x";
    }

    // Where the page starts, under the window's titlebar, and how far it is scrolled.
    property real topMargin: 0
    property alias scrolled: page.contentY
    readonly property string title: qsTr("%1 Card").arg(DisplayName.text(root.info.name))
    // A question is put to the person.
    readonly property bool asking: extensionSheet.shown || changeAllSheet.shown || applySheet.shown || ownershipSheet.shown

    // Before the card closes or turns to another item: keeps the comment being typed. False when it could not be written.
    function commit(): bool {
        return commentLine.commit();
    }

    // The folder's size being measured (FilesApp.directorySize).
    property int measuring: 0
    Component.onDestruction: {
        root.app.stopMeasuring(root.measuring);
        // What comes of it is then said by the window (FilesApp.operationFailed).
        if (root.taking)
            root.taking.heard = false;
    }

    Component.onCompleted: {
        root.lookForOthers();
        if (root.info.isDir && String(root.info.url).startsWith("grassfield-apps:")) {
            // The Applications location is no folder on disk: its size is the number of applications (the grid's list).
            const n = root.app.applicationsCount();
            root.folderSize = n === 1 ? qsTr("1 item") : qsTr("%n items", "", n);
        } else if (root.info.isDir) {
            root.folderSize = qsTr("Calculating…");
            root.measuring = root.app.directorySize(root.info.url, (bytes, files, folders) => {
                // The card may be gone by then.
                if (!root)
                    return;
                const n = files + folders;
                const size = root.app.formatSize(bytes);
                root.folderSize = bytes < 0 ? qsTr("Unknown") : n === 1 ? qsTr("%1 for 1 item").arg(size) : qsTr("%1 for %n items", "", n).arg(size);
            });
        }
    }

    // Opened by the browser window that owns this one.
    property var browser: null

    function customize(): void {
        if (root.browser)
            root.browser.customizeFolders([root.info.url], root.info.name, root.info.iconName);
    }

    // An application of the Applications location: what its desktop entry says, read-only.
    readonly property bool isApplication: root.info.isApplication === true

    readonly property var applicationRows: [
        {label: qsTr("Kind:"), value: root.info.kind},
        {label: qsTr("Category:"), value: root.info.genericName},
        {label: qsTr("Comment:"), value: root.info.comment},
        {label: qsTr("Where:"), value: DisplayName.text(root.info.where)},
        {label: qsTr("Desktop entry:"), value: root.info.desktopEntry},
        {label: qsTr("Command:"), value: root.info.command},
        {label: qsTr("Categories:"), value: root.info.categories},
        {header: qsTr("Sharing & Permissions")},
        {label: qsTr("You can:"), value: qsTr("Read only")}
    ]

    // The labels' column (UI audit 2026-12-09 § 10.2, R-8.5): as wide as the widest label shown (the rows' and Tags), never past
    // files.infoLabelMaxWidth; a longer label ends in an ellipsis and its row's accessible name keeps it whole.
    FontMetrics {
        id: labelMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographySmallWeight
    }
    readonly property real labelColumn: {
        let widest = root.isApplication ? 0 : Math.max(nameLine.labelImplicitWidth, tagLine.labelImplicitWidth, commentLine.labelImplicitWidth);
        const size = labelMetrics.font.pixelSize; // follows the text size
        for (const row of root.rows) {
            if (row && row.header === undefined && row.value !== undefined && row.value !== "")
                widest = Math.max(widest, labelMetrics.advanceWidth(row.label));
        }
        return size > 0 ? Math.ceil(Math.min(Tokens.filesInfoLabelMaxWidth, widest)) : 0;
    }

    readonly property var rows: root.isApplication ? root.applicationRows : [
        {label: qsTr("Kind:"), value: root.info.kind},
        {label: qsTr("Size:"), value: root.info.isDir ? root.folderSize : qsTr("%1 (%2 bytes)").arg(root.info.sizeText).arg(root.info.bytes)},
        ...root.facts.map(fact => ({label: qsTr("%1:").arg(fact.label), value: DisplayName.text(fact.value)})),
        {label: qsTr("Where:"), value: DisplayName.text(root.info.where)},
        {label: qsTr("Created:"), value: root.info.created},
        {label: qsTr("Modified:"), value: root.info.modified},
        {label: qsTr("Opened:"), value: root.info.accessed},
        {label: qsTr("Git:"), value: root.info.git},
        {label: qsTr("Link to:"), value: root.info.linkDest},
        {header: qsTr("Sharing & Permissions")},
        {label: qsTr("You can:"), value: root.permissions.writable ?? root.info.writable ? qsTr("Read & Write") : root.permissions.readable ?? root.info.readable ? qsTr("Read only") : qsTr("No Access")}
    ]

    // Open with (FP-65): the applications of the item's type, the default first chosen; Change All… makes the chosen one
    // the default for every document of the type (mimeapps.list). Files only, not folders or applications.
    // Shown for every document, also one whose type no application lists: Other… then picks any application.
    readonly property bool openWithShown: !root.isApplication && !root.info.isDir && root.mimeType !== ""
    readonly property string mimeType: root.isApplication || root.info.isDir ? "" : root.app.mimeTypeOf(root.info.url)
    // The type's applications, then the ones chosen with Other… (owner report 2026-11-22: an application whose desktop file
    // does not list the type, a web app, an AppImage's entry, can be the default too).
    property var otherApps: []
    readonly property var openWithApps: (root.mimeType !== "" ? root.app.applicationsFor([root.info.url]) : []).concat(root.otherApps)
    readonly property string otherId: "grassfield:other"

    function pickOpenWith(id: string): void {
        if (id !== root.otherId) {
            root.chosenApp = id;
            return;
        }
        root.app.chooseDefaultApplication(root.info.url, (storageId, name) => {
            if (!root.openWithApps.some(a => a.id === storageId))
                root.otherApps = root.otherApps.concat([{id: storageId, name: name, isDefault: false}]);
            root.chosenApp = storageId;
        });
    }
    property string defaultApp: root.mimeType !== "" ? root.app.defaultApplication(root.mimeType) : ""
    property string chosenApp: root.defaultApp

    // The item's owner, group and privileges, read again after each change (what the system reports).
    property var permissions: root.isApplication ? ({valid: false}) : root.app.permissionsOf(root.info.url)
    readonly property bool permissionsShown: !root.isApplication && root.permissions.valid === true
    property var accessChoices: [
        {id: "3", text: qsTr("Read & Write")}, {id: "1", text: qsTr("Read only")}, {id: "2", text: qsTr("Write only")}, {id: "0", text: qsTr("No Access")}
    ]

    Connections {
        target: root.app
        function onPermissionsChanged(url: url): void {
            if (!root.app.sameUrl(url, root.info.url))
                return;
            root.permissions = root.app.permissionsOf(root.info.url);
            root.lookForOthers();
        }
        function onOthersFound(url: url, found: bool): void {
            if (root.app.sameUrl(url, root.info.url))
                root.othersInside = found;
        }
    }

    // Taking ownership (ADR-0092): of an item of someone else's, or of what someone else has in a folder of the person's.
    property bool othersInside: false
    readonly property bool takeable: root.permissionsShown && (root.permissions.takeable === true || root.permissions.ownedByMe && root.othersInside)
    // The change that the system asks about, or makes (OwnershipChange), and what there was to say of the last one.
    property var taking: null
    property string takingTrouble: ""

    function lookForOthers(): void {
        if (root.permissionsShown && root.permissions.isDir && root.permissions.ownedByMe)
            root.app.lookForOthers(root.info.url);
        else
            root.othersInside = false;
    }

    Connections {
        target: root.taking
        function onEnded(trouble: string): void {
            root.taking = null;
            root.takingTrouble = trouble;
        }
    }

    PageFlick {
        id: page
        anchors.fill: parent
        anchors.topMargin: root.topMargin
        contentHeight: content.implicitHeight + 2 * Tokens.spacingLg

        Column {
            id: content
            x: Tokens.spacingLg
            y: Tokens.spacingLg
            width: parent.width - 2 * Tokens.spacingLg
            spacing: Tokens.spacingSm

            Row {
                spacing: Tokens.spacingMd
                width: parent.width

                FileIcon {
                    size: Tokens.filesInfoIconSize
                    iconName: root.info.iconName
                    isDir: root.info.isDir
                    folderColor: root.folderStyle.color
                    folderGlyph: root.folderStyle.glyph
                    thumbnail: root.info.thumbnail || ""
                }

                Column {
                    width: parent.width - Tokens.filesInfoIconSize - Tokens.spacingMd
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.spacingXs

                    Text {
                        textFormat: Text.PlainText
                        width: parent.width
                        text: DisplayName.text(root.info.name)
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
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
                        textFormat: Text.PlainText
                        width: parent.width
                        text: root.isApplication ? root.info.kind : root.info.isDir ? root.folderSize : root.info.sizeText
                        color: Appearance.windowSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                    }
                }
            }

            // Folders: the colour and symbol of this folder (the same window as the context menu's). Under the name, on the
            // full width of the panel: the button sizes to its text, whatever the language (the French label is long).
            Button {
                visible: root.info.isDir
                height: visible ? implicitHeight : 0
                text: qsTr("Customize Folder…")
                enabled: root.customizeReason === ""
                onClicked: root.customize()
            }

            Rectangle {
                width: parent.width
                height: root.hairline
                color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
            }

            CardName {
                id: nameLine
                // The folder a window shows is not renamed from inside; an application, a place (Trash, a volume) is not a file.
                visible: !root.isApplication && root.info.shownFolder !== true
                width: content.width
                app: root.app
                labelWidth: root.labelColumn
                name: root.info.name // raw-name-ok: the name itself, to be edited; the title shows it through DisplayName
                url: root.info.url
                isDir: root.info.isDir
                reason: nameLine.visible ? root.app.renameUnavailable(root.info.url) : ""
                ask: (change, answer) => extensionSheet.ask(change, answer, nameLine)
            }

            CardTags {
                id: tagLine
                visible: !root.isApplication
                width: content.width
                labelWidth: root.labelColumn
                reason: root.tagsReason
                names: root.tagNames
                model: TagColors.swatches(Tokens, root.app.colorTagNames, root.tagStates)
                onChosen: index => root.app.toggleColorTag([root.info.url], index)
            }

            CardComment {
                id: commentLine
                // An item elsewhere (a server, the Trash) can't have one: the tags' line above already says why.
                visible: !root.isApplication && String(root.info.url).startsWith("file:")
                width: content.width
                labelWidth: root.labelColumn
                comment: root.comment
                reason: root.commentReason
                keep: text => root.app.setComment(root.info.url, text)
            }

            Repeater {
                model: root.rows

                delegate: CardRow {
                    required property var modelData
                    width: content.width
                    header: modelData.header ?? ""
                    label: modelData.label ?? ""
                    value: modelData.value ?? ""
                    labelWidth: root.labelColumn
                }
            }

            Column {
                visible: root.openWithShown
                width: content.width
                spacing: Tokens.spacingXs

                // The section's caption: Grassfield.Ui's one section header (docs/design-system.md section 12.21), sentence
                // case without a colon. Its own gap stands above the pop-up.
                SectionHeader {
                    objectName: "openWithHeader"
                    width: content.width
                    text: qsTr("Open with")
                }

                ComboBox {
                    width: content.width
                    accessibleName: qsTr("Open with")
                    model: root.openWithApps.map(a => ({id: a.id, text: a.id === root.defaultApp ? qsTr("%1 (default)").arg(a.name) : a.name}))
                                            .concat([{id: root.otherId, text: qsTr("Other…")}])
                    value: root.chosenApp
                    onPicked: id => root.pickOpenWith(id)
                }

                Text {
                    textFormat: Text.PlainText
                    width: content.width
                    wrapMode: Text.Wrap
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyCaptionLineHeight
                    text: qsTr("Use this application to open all documents like this one.")
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                }

                Button {
                    text: qsTr("Change All…")
                    enabled: root.chosenApp !== "" && root.chosenApp !== root.defaultApp
                    onClicked: changeAllSheet.open()
                }
            }

            // Sharing & Permissions (Finder): Name and Privilege, one row each for the owner, the group and everyone.
            Column {
                visible: root.permissionsShown
                // The table keeps the window's one content margin; the Privilege pop-up hugs its
                // widest choice and the Name column takes the rest.
                width: content.width
                spacing: Tokens.spacingXs
                Accessible.role: Accessible.Table
                Accessible.name: qsTr("Sharing & Permissions")

                Repeater {
                    // Each row carries what it shows: when the disk answers that the item is gone, the rows go with their last values
                    // instead of reading an answer that has none.
                    model: root.permissionsShown ? [
                        {who: 0, person: root.permissions.ownedByMe ? qsTr("%1 (Me)").arg(root.permissions.owner) : root.permissions.owner, groups: []},
                        {who: 1, person: root.permissions.group, groups: root.permissions.editable ? root.permissions.groups : []},
                        {who: 2, person: qsTr("everyone"), groups: []}
                    ].map(row => Object.assign(row, {group: root.permissions.group, editable: root.permissions.editable, access: root.permissions.access[row.who]})) : []

                    delegate: CardAccessRow {
                        id: permissionRow
                        required property var modelData
                        width: parent.width
                        name: permissionRow.modelData.person
                        groups: permissionRow.modelData.groups
                        group: permissionRow.modelData.group
                        editable: permissionRow.modelData.editable
                        choices: root.accessChoices
                        access: permissionRow.modelData.access
                        onGroupPicked: group => root.app.setGroup(root.info.url, group)
                        onAccessPicked: access => root.app.setAccess(root.info.url, permissionRow.modelData.who, access)
                    }
                }

                // The padlock: closed with the reason when the item can't be changed here.
                CardLock {
                    visible: !root.permissions.editable
                    width: content.width
                    reason: root.permissions.reason || ""
                }

                Text {
                    textFormat: Text.PlainText
                    text: root.permissions.modeText || ""
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    Accessible.name: qsTr("Mode %1").arg(text)
                }

                Text {
                    objectName: "othersInside"
                    visible: root.takeable && root.permissions.ownedByMe === true
                    textFormat: Text.PlainText
                    width: content.width
                    wrapMode: Text.Wrap
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyCaptionLineHeight
                    text: qsTr("Some of what is in it belongs to someone else.")
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                }

                Button {
                    id: takeButton
                    objectName: "takeOwnership"
                    visible: root.takeable && !root.taking
                    text: qsTr("Take Ownership…")
                    onClicked: root.takingTrouble = ownershipSheet.ask(root.info.url, takeButton) ? "" : qsTr("Files is already taking another item. Try again when it is done.")
                }

                Row {
                    objectName: "takingOwnership"
                    visible: root.taking !== null
                    spacing: Tokens.spacingSm

                    Spinner {
                        anchors.verticalCenter: parent.verticalCenter
                        running: root.taking !== null
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: qsTr("Waiting for the system…")
                        color: Appearance.windowSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                    }
                }

                Row {
                    visible: root.takingTrouble !== ""
                    width: content.width
                    spacing: Tokens.spacingSm

                    Icon {
                        name: "exclamationmark-triangle"
                        size: Tokens.menuIconSize
                        color: Appearance.colors.text
                    }
                    Text {
                        objectName: "takingTrouble"
                        textFormat: Text.PlainText
                        width: content.width - Tokens.menuIconSize - Tokens.spacingSm
                        wrapMode: Text.Wrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyCaptionLineHeight
                        text: root.takingTrouble
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                        Accessible.role: Accessible.AlertMessage
                        Accessible.name: text
                    }
                }

                Button {
                    visible: root.permissionsShown && root.permissions.editable === true && root.permissions.isDir === true
                    text: qsTr("Apply to enclosed items…")
                    onClicked: applySheet.open()
                }
            }
        }
    }

    ExtensionSheet {
        id: extensionSheet
    }

    OwnershipSheet {
        id: ownershipSheet
        app: root.app
        onBegun: change => {
            change.heard = true;
            root.taking = change;
        }
    }

    Sheet {
        id: changeAllSheet
        readonly property string appName: {
            for (let i = 0; i < root.openWithApps.length; i++) {
                if (root.openWithApps[i].id === root.chosenApp)
                    return root.openWithApps[i].name;
            }
            return "";
        }
        title: qsTr("Change all similar documents to open with “%1”?").arg(changeAllSheet.appName)
        // The kind's name as the Kind row shows it ("Word 2007 document"); the MIME type only when there is none.
        message: qsTr("This change applies to all documents of this kind (%1).").arg(root.info.kind !== "" ? root.info.kind : root.mimeType)
        confirmText: qsTr("Continue")
        confirmHandler: () => {
            if (!root.app.setDefaultApplication(root.mimeType, root.chosenApp))
                return qsTr("The default application couldn’t be changed.");
            root.defaultApp = root.app.defaultApplication(root.mimeType);
            return "";
        }
    }

    Sheet {
        id: applySheet
        title: qsTr("Apply these permissions to the items in “%1”?").arg(DisplayName.text(root.info.name))
        message: qsTr("The privileges of the owner, the group and everyone are given to everything in the folder. Folders, and files some class can already run, can be opened or run by those who can read them. Items that belong to someone else stay as they are.")
        confirmText: qsTr("OK")
        confirmHandler: () => {
            root.app.applyToEnclosed(root.info.url);
            return "";
        }
    }
}
