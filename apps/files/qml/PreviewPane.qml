pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui

// The preview pane at the right of a view (View > Show Preview, Shift+Cmd+P; docs/specs/files.md
// "Preview pane"): the selected item's preview (large in the icon and list views, a small one beside the name in the
// gallery, whose own preview is the view), its name, kind and size, an Information section (Show More adds the rest),
// its tags, and the quick actions of the selection at the bottom (Rotate Left for pictures; More… adds Rotate Right).
// With nothing selected it shows the folder; with several items, how many.
Item {
    id: root
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    required property var tab
    // The listing whose selection is shown (the tab's active folder).
    required property var model
    // The large preview at the top (icon and list views); the gallery shows a small one beside the name.
    property bool large: true
    // The pane's own fill (the column view's preview column sits on the window's white instead).
    property bool filled: true
    // How far the fill reaches up behind the toolbar (the pane runs to the top of the window, the toolbar's
    // items over it); 0 with the tab bar or a banner shown.
    property real topExtension: 0
    property bool showMore: false
    // Bumped by every change of the listing (dates, names, tags, thumbnails) so the pane reads the item again.
    property int revision: 0
    readonly property int selectedCount: root.model ? root.model.selectedCount : 0
    readonly property int row: {
        void root.revision;
        const m = root.model;
        if (!m || m.selectedCount !== 1)
            return -1;
        if (m.currentRow >= 0 && m.isSelected(m.currentRow))
            return m.currentRow;
        const rows = m.selectedRows();
        return rows.length > 0 ? rows[0] : -1;
    }
    readonly property var info: {
        void root.revision;
        const m = root.model;
        if (!m || root.selectedCount > 1)
            return null;
        // Nothing is said of an item the listing does not know yet (a server's folder that loads: "undefined – undefined").
        const item = m.info(root.row);
        return item && item.kind !== undefined ? item : null;
    }
    // A picture's size in pixels (FolderModel.dimensionsAt): read off the GUI thread, "" until it arrives (the row's
    // dataChanged then bumps the revision).
    readonly property string dimensions: {
        void root.revision;
        const m = root.model;
        return m && m.dimensionsAt && root.info && root.row >= 0 ? m.dimensionsAt(root.row) : "";
    }
    // What the item says of itself (FilesApp.factsOf): empty until it is read, away from the interface.
    readonly property var facts: {
        void root.tab.app.factsRevision;
        return root.info && !root.info.isDir ? root.tab.app.factsOf(root.info.url, root.info.stamp ?? "").filter(fact => fact.key !== "dimensions" || root.dimensions === "") : [];
    }
    // The selection's quick actions (BrowserTab.quickActions): the first of them in the strip, the others under More….
    readonly property var actionList: {
        void root.revision;
        return root.tab.quickActions(root.model);
    }
    readonly property bool hasActions: root.actionList.length > 0
    // What the Tags field tags: the selection, else the shown folder.
    readonly property var tagUrls: {
        void root.revision;
        const m = root.model;
        if (!m)
            return [];
        if (root.selectedCount > 0)
            return m.selectedUrls();
        return root.info && root.info.url ? [root.info.url] : [];
    }
    // Not in an Open or Save panel: it changes no file.
    readonly property bool taggable: !root.tab.chooser && root.tagUrls.length > 0 && root.tab.app.tagsUnavailable(root.tagUrls) === ""

    // The exact size: zero and one spelt out (qsTr's %Ln count is an int, too small for a file's size). `text`: the
    // number written for the locale.
    function byteCount(size: real, text: string): string {
        if (size === 0)
            return qsTr("Zero bytes");
        return size === 1 ? qsTr("1 byte") : qsTr("%1 bytes").arg(text);
    }

    width: root.tab.paneWidth
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Preview")

    Connections {
        target: root.model
        ignoreUnknownSignals: true
        // Only a change of the shown item or of a selected one is read again (thumbnails of the rest arrive all the time).
        function onDataChanged(topLeft: var, bottomRight: var): void {
            const shown = root.row >= topLeft.row && root.row <= bottomRight.row;
            // One item or none: it is the one shown.
            for (let r = topLeft.row; !shown && root.selectedCount > 1 && r <= bottomRight.row; r++) {
                if (root.model.isSelected(r)) {
                    root.revision++;
                    return;
                }
            }
            if (shown)
                root.revision++;
        }
        // The folder itself, when nothing is selected, says its project.
        function onGitChanged(): void {
            root.revision++;
        }
        function onSelectionChanged(): void {
            root.revision++;
        }
        function onCurrentRowChanged(): void {
            root.revision++;
        }
    }

    // The large thumbnail of the shown item is asked for while it is shown (the gallery's own pipeline). Not in the
    // gallery, whose own pages ask for it (a cancel here would drop their request). Asked when the pane is made too: the
    // column view makes its preview column only once a file is selected, so the first row (0, the int's default) never
    // changed and a picture showed its type icon (website captures of 2026-10-30; tst_filescolumns); and again when the
    // listing changes (the column view's active column). The request is cancelled in the listing it was made in.
    property url requested
    // A listing that is destroyed reads as null here (the column view's columns come and go).
    property var requestedIn: null
    function askPreview(): void {
        if (root.requestedIn && String(root.requested) !== "")
            root.requestedIn.cancelPreview(root.requested, true);
        root.requested = "";
        root.requestedIn = null;
        const m = root.model;
        if (!m || !root.large || root.row < 0)
            return;
        root.requested = m.urlAt(root.row);
        root.requestedIn = m;
        m.requestPreview(root.row, true);
    }
    onRowChanged: root.askPreview()
    onModelChanged: root.askPreview()
    Component.onCompleted: root.askPreview()
    Component.onDestruction: {
        if (root.requestedIn && String(root.requested) !== "")
            root.requestedIn.cancelPreview(root.requested, true);
    }

    Rectangle {
        y: -root.topExtension
        width: parent.width
        height: parent.height + root.topExtension
        visible: root.filled
        color: Appearance.colors.sidebarFill
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.bottomMargin: root.hasActions ? actions.height : 0
        acceptedButtons: Qt.NoButton
        contentHeight: details.implicitHeight + Tokens.filesPreviewTop + Tokens.spacingLg
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        FocusInView {
            view: flick
        }

        Column {
            id: details
            x: Tokens.filesPreviewInset
            y: Tokens.filesPreviewTop
            width: parent.width - 2 * Tokens.filesPreviewInset
            visible: root.info !== null || root.selectedCount > 1

            // Large preview (icon and list views): the gallery-size thumbnail, never enlarged past its pixels, else
            // the icon-size one, else the type icon.
            Item {
                id: bigBox
                visible: root.large
                width: parent.width
                height: root.large ? Math.min(width, Math.max(0, root.height * Tokens.filesPreviewLargeShare)) + Tokens.filesPreviewSectionGap : 0

                Item {
                    width: parent.width
                    height: parent.height - Tokens.filesPreviewSectionGap

                    Image {
                        id: bigImage
                        anchors.centerIn: parent
                        width: Math.min(parent.width, implicitWidth)
                        height: Math.min(parent.height, implicitHeight)
                        source: root.info && root.info.largeThumbnail ? root.info.largeThumbnail : root.info && root.info.thumbnail ? root.info.thumbnail : ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                        // From one thumbnail to the next the previous one stays until the new one is decoded: the generic icon no
                        // longer flashes in between (UI audit of 2026-12-12, M9). A file without a thumbnail shows its icon at once.
                        retainWhileLoading: true
                        property bool everReady: false
                        visible: String(source) !== "" && (status === Image.Ready || (status === Image.Loading && everReady))
                        onStatusChanged: {
                            if (status === Image.Ready)
                                everReady = true;
                        }
                    }

                    FileIcon {
                        anchors.centerIn: parent
                        visible: !bigImage.visible
                        size: Math.min(parent.width, parent.height, Tokens.filesGalleryIconSize)
                        iconName: root.selectedCount > 1 ? "folder-documents" : root.info && root.info.iconName ? root.info.iconName : ""
                        isDir: root.info !== null && root.info.isDir === true
                        folderColor: root.info && root.info.folderColor ? root.info.folderColor : ""
                        folderGlyph: root.info && root.info.folderGlyph ? root.info.folderGlyph : ""
                    }
                }
            }

            // Name block: a small preview beside it in the gallery.
            Item {
                width: parent.width
                height: Math.max(nameColumn.implicitHeight, root.large ? 0 : smallBox.height)

                // The small preview, centred on the name block (a two-line name in the capture): the picture fitted in
                // 42, rounded, on a soft shadow; the type icon until a thumbnail exists. The box is as high as
                // what it shows, so a one-line name is not pushed down by an empty square.
                Item {
                    id: smallBox
                    visible: !root.large
                    y: (parent.height - height) / 2
                    width: root.large ? 0 : Tokens.filesPreviewThumbBox
                    height: smallFrame.visible ? smallFrame.height : Tokens.filesPreviewThumb

                    Item {
                        id: smallFrame
                        anchors.centerIn: parent
                        // The factor that fits the picture in the box (never enlarged); not `scale`, which is the item's own.
                        readonly property real fit: smallImage.implicitWidth > 0 && smallImage.implicitHeight > 0 ? Math.min(1, Tokens.filesPreviewThumb / Math.max(smallImage.implicitWidth, smallImage.implicitHeight)) : 0
                        width: smallImage.implicitWidth * smallFrame.fit
                        height: smallImage.implicitHeight * smallFrame.fit
                        visible: smallImage.status === Image.Ready && smallFrame.fit > 0

                        RectangularShadow {
                            anchors.fill: parent
                            radius: Tokens.filesPreviewThumbRadius
                            blur: Tokens.filesPreviewThumbShadowBlur
                            offset: Qt.vector2d(0, Tokens.filesPreviewThumbShadowY)
                            color: Appearance.withAlpha(Appearance.colors.shadow, Tokens.filesPreviewThumbShadowOpacity)
                        }

                        Rectangle {
                            id: smallMask
                            anchors.fill: parent
                            radius: Tokens.filesPreviewThumbRadius
                            visible: false
                            layer.enabled: smallFrame.visible
                        }

                        Image {
                            id: smallImage
                            anchors.fill: parent
                            source: root.info && root.info.thumbnail ? root.info.thumbnail : ""
                            sourceSize.width: Tokens.filesPreviewThumb * Tokens.filesThumbnailOversample
                            sourceSize.height: Tokens.filesPreviewThumb * Tokens.filesThumbnailOversample
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            smooth: true
                            layer.enabled: smallFrame.visible
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: smallMask
                            }
                        }
                    }

                    FileIcon {
                        anchors.centerIn: parent
                        visible: !smallFrame.visible
                        size: Tokens.filesPreviewThumb
                        iconName: root.selectedCount > 1 ? "folder-documents" : root.info && root.info.iconName ? root.info.iconName : ""
                        isDir: root.info !== null && root.info.isDir === true
                        folderColor: root.info && root.info.folderColor ? root.info.folderColor : ""
                        folderGlyph: root.info && root.info.folderGlyph ? root.info.folderGlyph : ""
                    }
                }

                Column {
                    id: nameColumn
                    x: root.large ? 0 : Tokens.filesPreviewThumbBox + Tokens.filesPreviewThumbGap
                    width: parent.width - x
                    spacing: Tokens.filesPreviewNameGap

                    ElidedText {
                        textFormat: Text.PlainText
                        width: parent.width
                        text: root.selectedCount > 1 ? qsTr("%n items", "", root.selectedCount) : root.info ? DisplayName.text(root.info.name) : ""
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        maximumLineCount: Tokens.filesPreviewNameLines
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.filesPreviewNameLineHeight * Appearance.textScale // with the name under Text size (ADR-0039 step 23)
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
                        visible: text !== ""
                        // Several items: what they weigh (R-6.13.8), the status bar being hidden by default.
                        text: !root.info ? (root.selectedCount > 1 && root.model.selectedSizeText ? root.model.selectedSizeText : "") : root.info.isDir || root.info.size < 0 ? root.info.kind : qsTr("%1 – %2").arg(root.info.kind).arg(root.info.sizeText)
                        wrapMode: Text.Wrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyBodyLineHeight
                        color: Appearance.windowSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                    }
                }
            }

            Item {
                width: 1
                height: Tokens.filesPreviewSectionGap
            }

            // Information, with Show More / Show Less.
            Item {
                width: parent.width
                height: Tokens.filesPreviewRowHeight
                visible: root.info !== null

                // Grassfield.Ui's one section header (docs/design-system.md section 12.21), its title line centred in the row
                // (its height ends with its gap to a group, spacing.sm).
                SectionHeader {
                    objectName: "previewInfoHeader"
                    width: parent.width - more.width - Tokens.spacingSm
                    y: (parent.height - (height - Tokens.spacingSm)) / 2
                    text: qsTr("Information")
                }

                // Show More / Show Less: the shared icon button with a caption, in the accent ink (UI audit of 2026-12-12, K3).
                ToolButton {
                    id: more
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.showMore ? qsTr("Show Less") : qsTr("Show More")
                    tint: Appearance.colors.accentInk
                    // In the content, not in the toolbar: it stays readable while another window is in front, as the rest of the pane.
                    dimsWithWindow: false
                    onClicked: root.showMore = !root.showMore
                }
            }

            Repeater {
                model: !root.info ? [] : [
                    {label: qsTr("Deleted"), value: root.info.deleted, more: false},
                    {label: qsTr("Was in"), value: root.info.deleted !== undefined ? DisplayName.text(root.info.where) : "", more: false},
                    {label: qsTr("Created"), value: root.info.created, more: false},
                    {label: qsTr("Modified"), value: root.info.modified, more: false},
                    {label: qsTr("Dimensions"), value: root.dimensions, more: false},
                    ...root.facts.map(fact => ({label: fact.label, value: DisplayName.text(fact.value), more: fact.more})),
                    {label: qsTr("Git"), value: root.info.git ?? "", more: false},
                    {label: qsTr("Comment"), value: DisplayName.text(root.info.comment ?? ""), more: false},
                    {label: qsTr("Last opened"), value: root.info.accessed, more: true},
                    {label: qsTr("Size"), value: root.info.isDir ? "" : root.byteCount(root.info.size, root.info.bytes), more: true},
                    {label: qsTr("Where"), value: root.info.deleted !== undefined ? "" : DisplayName.text(root.info.where), more: true}
                ].filter(line => line.value !== undefined && line.value !== "" && (root.showMore || !line.more))

                delegate: Item {
                    id: line

                    required property var modelData
                    required property int index

                    width: details.width
                    height: Tokens.filesPreviewRowHeight
                    Accessible.role: Accessible.StaticText
                    Accessible.name: line.modelData.label + " " + line.modelData.value

                    // A hairline above every row but the first.
                    Rectangle {
                        visible: line.index > 0
                        width: parent.width
                        height: root.hairline
                        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                    }

                    ElidedText {
                        id: lineLabel
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.filesInfoLabelWidth
                        text: line.modelData.label
                        color: Appearance.windowSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                    }

                    ElidedText {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        x: lineLabel.width + Tokens.spacingSm
                        width: parent.width - x
                        horizontalAlignment: Text.AlignRight
                        text: line.modelData.value
                        elide: Text.ElideMiddle
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                    }
                }
            }

            Item {
                width: 1
                height: Tokens.filesPreviewTagsGap
                visible: tagsBlock.visible
            }

            // Tags: the item's tags and a field that adds one ("Add Tags…"). Return adds what was typed (a
            // colour's name is that colour tag), Backspace in the empty field removes the last tag of a single item.
            Column {
                id: tagsBlock
                width: parent.width
                visible: root.taggable

                readonly property var keys: root.selectedCount <= 1 && root.info && root.info.tagKeys ? root.info.tagKeys : []
                readonly property var names: root.selectedCount <= 1 && root.info && root.info.tags ? root.info.tags : []

                Item {
                    width: parent.width
                    height: Tokens.filesPreviewRowHeight

                    // The same section header as Information's.
                    SectionHeader {
                        objectName: "previewTagsHeader"
                        width: parent.width
                        y: (parent.height - (height - Tokens.spacingSm)) / 2
                        text: qsTr("Tags")
                    }
                }

                Item {
                    width: 1
                    height: Tokens.filesPreviewTagsFieldGap
                }

                // The tags field: the shared field (TextField: one fill, one height, control.fieldHeight, its focus ring; UI audit
                // of 2026-12-12, K5), the item's tags (their dots and names) leading inside it before the caret.
                TextField {
                    id: tagInput
                    objectName: "previewTagInput"
                    width: parent.width
                    leftPadding: Tokens.spacingSm + (tagRow.width > 0 ? tagRow.width + Tokens.spacingXs : 0)
                    placeholderText: tagsBlock.names.length === 0 ? qsTr("Add Tags…") : ""
                    accessibleName: qsTr("Add Tags")

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (tagInput.text.trim() !== "")
                                root.tab.app.addTypedTag(root.tagUrls, tagInput.text);
                            tagInput.text = "";
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Backspace && tagInput.text === "" && tagsBlock.keys.length > 0) {
                            root.tab.app.removeTag(root.tagUrls, tagsBlock.keys[tagsBlock.keys.length - 1]);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Escape) {
                            tagInput.text = "";
                            root.tab.focusView();
                            event.accepted = true;
                        }
                    }

                    Row {
                        id: tagRow
                        x: Tokens.spacingSm
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.spacingXs
                        // From what they show, never from their own `visible`, which reads false while this row is hidden.
                        visible: tagDots.colors.length > 0 || tagNames.text !== ""

                        TagDots {
                            id: tagDots
                            anchors.verticalCenter: parent.verticalCenter
                            visible: colors.length > 0
                            colors: root.selectedCount <= 1 && root.info && root.info.tagColors ? root.info.tagColors : []
                        }

                        ElidedText {
                            id: tagNames
                            textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                            visible: text !== ""
                            width: Math.min(implicitWidth, tagInput.width / 2)
                            text: tagsBlock.names.join(", ")
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                        }
                    }
                }
            }
        }
    }

    // Quick actions of the selection: the first one, and More….
    Rectangle {
        id: actions
        visible: root.hasActions
        anchors.bottom: parent.bottom
        width: parent.width
        height: Tokens.filesPreviewActionsHeight
        // The pane's own ground down to the window's edge; what scrolls goes under it.
        color: Appearance.colors.sidebarFill

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Tokens.filesPreviewActionTop

            Repeater {
                id: strip
                model: root.actionList.slice(0, 1).concat([{id: "more", icon: "more-circle", text: qsTr("More…")}])

                delegate: Item {
                    id: action

                    required property var modelData

                    // They share the strip: a caption is not cut while there is room beside it.
                    width: (actions.width - 2 * Tokens.filesPreviewInset) / Math.min(Tokens.filesPreviewActionSlots, strip.count)
                    height: actionColumn.implicitHeight
                    // A Tab stop that Space or Return runs, with the shared ring on keyboard focus (ADR-0039 step 23).
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button  // button-ok: a quick action, a symbol over its caption in the pane's strip
                    Accessible.name: action.modelData.text
                    Accessible.focusable: true
                    Accessible.onPressAction: root.runAction(action.modelData.id, action)
                    Keys.onPressed: event => {
                        if (ActivationKeys.activation(event.key)) {
                            root.runAction(action.modelData.id, action);
                            event.accepted = true;
                        }
                    }

                    Column {
                        id: actionColumn
                        width: parent.width
                        spacing: Tokens.filesPreviewActionGap

                        Icon {
                            followsText: false
                            anchors.horizontalCenter: parent.horizontalCenter
                            name: action.modelData.icon
                            size: Tokens.filesPreviewActionIcon
                            color: actionMouse.pressed ? Appearance.colors.text : Appearance.windowSecondary
                        }

                        ElidedText {
                            textFormat: Text.PlainText
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: action.modelData.text
                            color: actionMouse.pressed ? Appearance.colors.text : Appearance.windowSecondary
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyCaptionSize
                        }
                    }

                    MouseArea {
                        id: actionMouse
                        anchors.fill: parent
                        onClicked: root.runAction(action.modelData.id, action)
                    }

                    FocusRing {
                        visible: actionFocus.active
                    }

                    KeyFocus {
                        id: actionFocus
                    }
                }
            }
        }
    }

    function runAction(id: string, anchor: Item): void {
        if (id !== "more") {
            root.tab.runAction(id, root.model);
            return;
        }
        const p = anchor.mapToItem(null, 0, -Tokens.spacingXs);
        root.tab.win.menuLayer.open(root.actionList.slice(1).map(action => ({id: action.id, text: action.text})), p.x, p.y,
                                    chosen => root.tab.runAction(chosen, root.model), root.tab.view, false);
    }
}
