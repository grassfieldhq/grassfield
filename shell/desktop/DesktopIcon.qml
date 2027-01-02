pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import QtQuick.Effects
import Grassfield.Ui
import "IconsLogic.js" as Logic

// One desktop icon: image (theme icon or capped thumbnail), a label wrapped to two lines, the
// selection highlight and the inline rename field. Pointer handling lives here; the grid, the
// selection and the file operations live in DesktopIcons.
Item {
    id: root

    required property string name
    required property bool isDir
    required property string filePath
    // What tells one content of the file from another (its time of change and size): a replaced picture is drawn again.
    property string stamp: ""
    // The label of an item that is no file: a drive's, the "N more" tile's; "" for a file or a folder (its name).
    property string volumeLabel: ""
    // A symbol on a plate in the place of an icon (the "N more" tile), "" for none.
    property string symbol: ""
    // A group of files of one kind (Group by Kind): the theme's icon of the kind on the same plate, how many files it holds, that in
    // words for the line under its name, and whether it is open. "" for anything else.
    property string kindIcon: ""
    property int count: 0
    property string note: ""
    property bool open: false
    // False: the item stays in its slot (the "N more" tile, a group).
    property bool movable: true
    // The icon's edge (Icon Size ▸).
    property int iconSize: Tokens.desktopIconSize
    // The folder's own colour setting ("" = the global folder colour) and symbol (Customize Folder in Files).
    property string folderColor: ""
    property string folderGlyph: ""
    property bool selected: false
    // A folder that would take the drag over it (IconsView.dropFolder): it wears the one drop ring (DropRing).
    property bool dropTarget: false
    // The desktop is the key surface (IconsView.isKey): a selection's plate is the accent's only then, the unemphasized grey
    // otherwise (Files' cell.focused; UI audit 2026-11-05 U25).
    property bool key: true
    property bool renaming: false
    // Reason of the last refused rename ("" when none), shown by the field.
    property string renameError: ""
    // Paths carried by a drag started on this icon (the whole selection).
    property var dragPaths: []
    // Names carried with the internal-rearrange marker format (the selection).
    property var dragNames: []

    // The label follows the wallpaper's tone under it, as the menu bar does (ADR-0039 step 25; dark labels without a
    // halo on a bright wallpaper): black text where the wallpaper under the label is at least menubar.toneLightBelow (the
    // menu bar's dark foreground holds 4.5:1 from there, gate A2's role "desktop label, dark foreground"), else white text
    // with the soft dark halo. The range is the luminance grid's cells under the label (Backdrop, reported with the
    // wallpaper whatever the windows); an unknown wallpaper (a video, no statistics) keeps the white label.
    readonly property string screenName: Screen.name
    property rect labelRect: Qt.rect(0, 0, 0, 0)
    readonly property var labelRange: {
        const whole = Backdrop.wallpapers[root.screenName] ?? null;
        if (!whole)
            return null;
        const grid = Backdrop.grids[root.screenName] ?? null;
        return (grid ? GlassTint.gridRange(grid, root.labelRect, 0) : null) ?? whole;
    }
    // The wallpaper under the label is bright (dark ink there), whatever the selection.
    readonly property bool brightUnder: Logic.darkLabelOver(root.labelRange, Tokens.menubarToneLightBelow)
    // The neutral greys follow the same tone: the dark appearance's (white ink) on a dark wallpaper, the light one's on a bright one.
    readonly property var groundColors: brightUnder ? Appearance.lightColors : Appearance.darkColors
    // A selection is one plate behind the icon and its label (docs/design-system.md section 12.18; UI audit 2026-12-09, 5.3):
    // the accent at desktopIcon.selectionPlateOpacity on the key desktop, the neutral grey of an unemphasized selection when the
    // desktop does not hold the keyboard. The label keeps its ink and its halo over the wallpaper whatever the selection.
    readonly property bool emphasized: root.selected && root.key
    readonly property bool darkLabel: !root.renaming && root.brightUnder

    function measureLabel(): void {
        if (!root.visible || labelBox.width <= 0)
            return;
        const p = labelBox.mapToItem(null, 0, 0);
        root.labelRect = Qt.rect(p.x, p.y, labelBox.width, labelBox.height);
    }

    onXChanged: Qt.callLater(root.measureLabel)
    onYChanged: Qt.callLater(root.measureLabel)
    onVisibleChanged: Qt.callLater(root.measureLabel)
    Component.onCompleted: Qt.callLater(root.measureLabel)

    // Pointer events for the grid.
    signal pressedIcon(int modifiers, bool right)
    // Left click released without a drag.
    signal tappedIcon(int modifiers)
    signal activated
    signal menuRequested(real x, real y)
    signal renameAccepted(string text)
    signal renameCancelled
    // The text of the rename field changed.
    signal renameEdited(string text)
    // The rename field lost the active focus (the keyboard went elsewhere): the grid commits it.
    signal renameFocusLost
    signal dragFinished

    readonly property bool volume: volumeLabel !== ""
    readonly property bool launcher: !isDir && Logic.isLauncher(name)
    readonly property bool thumbnail: !isDir && Logic.isImage(name)
    // The file's type in the shared MIME database, as the Dock's stacks and Files read it: one file has one icon everywhere (P-1; audit
    // of 2026-12-25). The first icon the theme has for it, then the one of its family (IconsLogic.iconName).
    readonly property string typeIcon: {
        const named = root.isDir ? "" : Apps.typeIcon(root.filePath);
        return named !== "" ? named : Logic.iconName(root.name, root.isDir);
    }
    // How a launcher is drawn, {label, icon}, from its text (DesktopFiles.launcherLook): under its own name and icon only when it is an
    // installed app's or was allowed; null while its file is not read, or cannot be: a file like the others.
    property var launcherLook: null
    readonly property var look: root.launcher && info.text !== "" && root.launcherLook ? root.launcherLook(info.text) : null
    readonly property string iconTheme: root.volume ? "drive-removable-media" : root.look !== null && root.look.icon !== "" ? root.look.icon : root.typeIcon
    readonly property string label: root.volume ? root.volumeLabel : root.look !== null ? root.look.label : name
    readonly property alias dragActive: drag.active

    // A rename field is wider than its slot: over the neighbours.
    z: root.renaming ? 1 : 0
    width: Tokens.desktopIconCellWidth
    height: Tokens.desktopIconCellHeight
    Accessible.role: Accessible.ListItem
    Accessible.name: root.note === "" ? DisplayName.text(root.label) : qsTr("%1, %2").arg(DisplayName.text(root.label)).arg(root.note)
    Accessible.selected: root.selected
    // Accessible.expandable and Accessible.expanded are Qt 6.12; bind them only where the attached object has them (Qt 6.11).
    Binding {
        target: root.Accessible
        property: "expandable"
        value: root.kindIcon !== ""
        when: "expandable" in root.Accessible
    }
    Binding {
        target: root.Accessible
        property: "expanded"
        value: root.open
        when: "expanded" in root.Accessible
    }
    Accessible.onPressAction: root.activated()

    // The text of a launcher file: nothing is executed.
    QtObject {
        id: info
        property string text: ""
        // The launcher file was read (or could not be): its name and icon are final.
        property bool read: false
    }
    // What the person allowed was read too (DesktopFiles.launchersRead).
    property bool launchersRead: true

    // Shown whole, never in pieces: invisible until the image is in and a launcher's file was read, so no label stands without
    // its icon and no launcher changes its name once drawn. Latched; Tokens.desktopIconLoadTimeout bounds the wait.
    readonly property var iconItem: iconLoader.item as Item
    readonly property bool imageDone: thumbnail ? (thumb.status === Image.Ready || thumb.status === Image.Error) : (iconItem !== null && (iconItem.status === Image.Ready || iconItem.status === Image.Error))
    readonly property bool whole: imageDone && (!launcher || (info.read && root.launchersRead))
    property bool shown: false
    onWholeChanged: {
        if (whole)
            shown = true;
    }
    opacity: shown ? 1 : 0

    Timer {
        interval: Tokens.desktopIconLoadTimeout
        running: !root.shown
        onTriggered: root.shown = true
    }

    FileView {
        id: launcherFile
        path: root.launcher ? root.filePath : ""
        printErrors: false
        onLoaded: {
            info.text = launcherFile.text();
            info.read = true;
        }
        onLoadFailed: info.read = true
    }

    // A picture's file as it changes: written in place (a copy that is still running, an editor's save), the folder says nothing of it.
    // A moment after the last write the picture is made again.
    property int written: 0
    FileView {
        path: root.thumbnail ? root.filePath : ""
        preload: false
        watchChanges: true
        printErrors: false
        onFileChanged: settled.restart()
    }

    Timer {
        id: settled
        interval: Tokens.desktopIconLoadTimeout
        onTriggered: root.written++
    }

    // The icon's area, a spacing around the icon: the selection plate starts at its top, the drop ring hugs it.
    Item {
        id: tint
        anchors.horizontalCenter: parent.horizontalCenter
        y: Tokens.spacingXs
        width: root.iconSize + 2 * Tokens.spacingXs
        height: root.iconSize + 2 * Tokens.spacingXs
    }

    // The selection plate: one shape behind the icon and its label (section 12.18), as wide as the wider of the two.
    Rectangle {
        id: plate
        objectName: "selectionPlate"
        anchors.horizontalCenter: parent.horizontalCenter
        y: tint.y
        width: Math.max(tint.width, labelBox.width)
        height: labelBox.y + labelBox.height - tint.y
        radius: Tokens.desktopIconSelectionRadius
        visible: root.selected
        color: root.emphasized ? Appearance.withAlpha(Appearance.colors.accent, Tokens.desktopIconSelectionPlateOpacity)
            : Appearance.withAlpha(root.groundColors.hover, root.brightUnder ? Tokens.windowUnemphasizedSelectionOpacityLight : Tokens.windowUnemphasizedSelectionOpacityDark)
    }

    // The drop ring around the icon's backdrop area while a drag would land in this folder (design-system 12.19).
    Item {
        x: tint.x
        y: tint.y
        width: tint.width
        height: tint.height

        DropRing {
            active: root.dropTarget
            shapeRadius: Tokens.radiusControl
        }
    }

    Item {
        id: iconBox
        anchors.horizontalCenter: parent.horizontalCenter
        y: tint.y + Tokens.spacingXs
        width: root.iconSize
        height: root.iconSize

        // A folder follows the folder colour and shows its symbol (FolderIcon); anything else is a plain icon.
        Loader {
            id: iconLoader
            anchors.fill: parent
            visible: !(root.thumbnail && thumb.status === Image.Ready)
            sourceComponent: root.kindIcon !== "" ? groupIcon : root.symbol !== "" ? symbolIcon : root.isDir && !root.volume ? folderIcon : plainIcon
        }

        // A symbol on a plate of the neutral fill, over any wallpaper: no file, a way to the others.
        Component {
            id: symbolIcon

            Rectangle {
                readonly property int status: Image.Ready
                radius: Tokens.radiusControl
                color: Appearance.withAlpha(root.groundColors.fieldFill, Tokens.desktopIconMoreFillOpacity)

                Icon {
                    anchors.centerIn: parent
                    size: Math.round(parent.width / 2)
                    name: root.symbol
                    followsText: false
                    color: root.groundColors.fieldText
                }
            }
        }

        // A group: the kind's own icon on that plate, and an arrow that says whether its files are shown.
        Component {
            id: groupIcon

            Rectangle {
                readonly property int status: kind.status
                radius: Tokens.radiusControl
                color: Appearance.withAlpha(root.groundColors.fieldFill, Tokens.desktopIconMoreFillOpacity)

                TintedIcon {
                    id: kind
                    anchors.centerIn: parent
                    size: Math.round(parent.width * 5 / 8)
                    source: ThemeIcons.appIcon(root.kindIcon, "text-x-generic")
                    asynchronous: true
                    overWallpaper: true
                }

                Icon {
                    objectName: "groupArrow"
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: Tokens.spacingXs / 2
                    size: Tokens.menuIconSize
                    name: root.open ? "chevron-down" : "chevron-right"
                    followsText: false
                    color: root.groundColors.fieldText
                }
            }
        }

        Component {
            id: plainIcon

            TintedIcon {
                size: root.iconSize
                source: ThemeIcons.appIcon(root.iconTheme, "text-x-generic")
                asynchronous: true
                // The desktop is drawn over the wallpaper, not over a window material: its icons and labels follow the
                // dark palette whatever the window appearance (like the labels).
                darkAppearance: true
                overWallpaper: true
            }
        }

        Component {
            id: folderIcon

            FolderIcon {
                size: root.iconSize
                source: ThemeIcons.appIcon(root.iconTheme, "text-x-generic")
                asynchronous: true
                folderColor: root.folderColor
                folderGlyph: root.folderGlyph
                darkAppearance: true
                overWallpaper: true
            }
        }

        Image {
            id: thumb
            anchors.fill: parent
            visible: status === Image.Ready
            readonly property string content: root.thumbnail ? ThemeIcons.pictureContent(root.filePath, root.stamp + "+" + root.written) : ""
            source: root.thumbnail ? ThemeIcons.fileSource(root.filePath) : ""
            sourceSize.width: Math.max(Tokens.desktopIconThumbnailMax, 2 * root.iconSize)
            sourceSize.height: Math.max(Tokens.desktopIconThumbnailMax, 2 * root.iconSize)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: false
            smooth: true
        }
    }

    // Label.
    Rectangle {
        id: labelBox
        anchors.horizontalCenter: parent.horizontalCenter
        // Right under its icon, with more room under the name than over it: a name belongs to the icon above it at a glance (audit of
        // 2026-12-25: it was nearer to the next one).
        y: iconBox.y + iconBox.height
        // As wide as the widest line drawn (a wrapped name's pill does not span its unwrapped width). The rename field is as wide as
        // the label inside its own padding, past the slot by that much on each side: a name breaks where it broke.
        width: root.renaming ? labelText.width + field.leftPadding + field.rightPadding : Math.min(root.width - Tokens.spacingXs, labelText.contentWidth + 2 * Tokens.spacingXs)
        height: field.visible ? field.height : labelText.implicitHeight + Tokens.spacingXs
        // Bare over the selection plate; while renaming, the shared field (below) draws the box.
        radius: Tokens.desktopIconSelectionRadius
        color: "transparent"
        onWidthChanged: Qt.callLater(root.measureLabel)
        onHeightChanged: Qt.callLater(root.measureLabel)
        // The halo of a white label (gate A2: white text must stay legible on a white wallpaper): the glyphs' one pixel outline
        // (labelText's Outline style) and ONE soft shadow pass of it (audit A-12). It was three nested shadow layers, each switched
        // by the selection, so a rubber band crossing the icons created and destroyed three offscreen layers per icon. The layer
        // now lives as long as the label is white, selected or not (the selection plate is a tint under it, never an opaque fill).
        Item {
            id: labelFx
            objectName: "labelHalo"
            anchors.fill: parent
            visible: !root.renaming
            layer.enabled: !root.darkLabel
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Appearance.darkColors.shadow
                shadowOpacity: Tokens.desktopIconLabelShadowOpacity
                shadowBlur: Tokens.desktopIconLabelShadowBlur
                shadowVerticalOffset: Tokens.desktopIconLabelShadowOffsetY
            }

            FontMetrics {
                id: labelMetrics
                font: labelText.font
            }

            Text {
                id: labelText
                visible: !root.renaming
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: Tokens.spacingXs / 2
                width: root.width - 2 * Tokens.spacingXs - Tokens.spacingXs
                horizontalAlignment: Text.AlignHCenter
                // Two lines at most, wrapped at words, a long name cut in the middle of the second line so its extension stays
                // (IconsLogic.labelLines). Qt's own elide cuts wrapped text only at its end.
                wrapMode: Text.NoWrap
                maximumLineCount: Tokens.desktopIconLabelMaxLines
                // A group: its name over how many files it holds; a name of two lines (small icons) has the number after it.
                text: root.note !== "" ? Logic.groupLabel(root.label, root.note, root.count, t => labelMetrics.advanceWidth(t) <= labelText.width, t => labelMetrics.elidedText(t, Qt.ElideMiddle, labelText.width))
                    : Logic.labelLines(DisplayName.text(root.label), t => labelMetrics.advanceWidth(t) <= labelText.width, t => labelMetrics.elidedText(t, Qt.ElideMiddle, labelText.width))
                textFormat: Text.PlainText
                // White text with a soft dark drop shadow whatever the appearance (a desktop label sits on the wallpaper, not
                // on material); a selected label keeps that ink over the selection plate's tint (gate A2: the halo carries it).
                color: root.darkLabel ? Appearance.lightColors.barText : Appearance.darkColors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.desktopIconLabelSize
                font.weight: Tokens.typographyMenuWeight
                // The core of the shadow is a one pixel outline at labelShadowOpacity, softened by the blurred copy below.
                style: root.darkLabel ? Text.Normal : Text.Outline
                styleColor: Appearance.withAlpha(Appearance.darkColors.shadow, Tokens.desktopIconLabelShadowOpacity)
            }
        }

        // The rename field: the shared field (TextField: one fill, the focus ring outside it; UI audit of 2026-12-12, K5: it was a
        // field of its own with the accent as its edge), at least control.fieldHeight tall and growing with a long name that
        // wraps; the name keeps the size and weight of the label it replaces. A refused name is said under it in words. Its ground is
        // whole: the dark appearance's shared fill is a veil made for a window, and here the wallpaper is what lies under it (A2, VQ-105).
        TextField {
            id: field
            objectName: "desktopRenameField"
            fieldColor: Appearance.colors.windowBackground
            visible: root.renaming
            // Disabled outside a rename: a hidden field can never hold focus or commit.
            enabled: root.renaming
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: parent.width
            implicitHeight: Math.max(Tokens.controlFieldHeight, contentHeight + topPadding + bottomPadding)
            horizontalAlignment: TextInput.AlignHCenter
            wrapMode: TextInput.WrapAtWordBoundaryOrAnywhere
            font.pixelSize: Tokens.desktopIconLabelSize
            font.weight: Tokens.typographyMenuWeight
            accessibleName: qsTr("Rename %1").arg(DisplayName.text(root.label))
            onAccepted: if (root.renaming && visible)
                root.renameAccepted(text)
            onTextChanged: if (root.renaming)
                root.renameEdited(text)
            // Return commits here and is consumed, so it cannot reach the grid's own Return handling.
            Keys.onReturnPressed: event => {
                event.accepted = true;
                if (root.renaming && visible)
                    root.renameAccepted(text);
            }
            Keys.onEnterPressed: event => {
                event.accepted = true;
                if (root.renaming && visible)
                    root.renameAccepted(text);
            }
            Keys.onEscapePressed: if (root.renaming)
                root.renameCancelled()
        }
    }

    // Inline reason under the field when a rename was refused (validation or the file system).
    Text {
        visible: root.renaming && root.renameError !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: labelBox.bottom
        anchors.topMargin: Tokens.spacingXs / 2
        width: root.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCalloutLineHeight
        textFormat: Text.PlainText
        color: Appearance.darkColors.danger
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.desktopIconLabelSize
        style: Text.Outline
        styleColor: Appearance.withAlpha(Appearance.darkColors.shadow, Tokens.desktopIconLabelShadowOpacity)
        text: {
            switch (root.renameError) {
            case "empty":
                return qsTr("Name is empty");
            case "slash":
            case "dots":
            case "control":
                return qsTr("Invalid name");
            case "long":
                return qsTr("Name too long");
            case "exists":
                return qsTr("Already exists");
            default:
                return qsTr("Rename failed");
            }
        }
    }

    // Starts editing: the base name (without extension) is selected, as in a file manager.
    function beginRename(): void {
        if (!root.renaming)
            return;
        field.text = root.name;
        field.forceActiveFocus();
        const ext = Logic.splitExt(root.name).ext;
        field.select(0, ext !== "" && !root.isDir ? root.name.length - ext.length : root.name.length);
    }

    onRenamingChanged: {
        if (renaming)
            Qt.callLater(beginRename);
        else
            field.focus = false;
    }

    // Focus leaving the field: the grid commits the rename (renameFocusLost), so what was typed is kept.
    Connections {
        target: field

        function onActiveFocusChanged(): void {
            if (root.renaming && !field.activeFocus)
                root.renameFocusLost();
        }
    }

    // ---- pointer ---------------------------------------------------------------------------------

    // A press selects at once (a drag of an unselected icon moves it alone); a double tap opens.
    TapHandler {
        longPressThreshold: 0
        acceptedButtons: Qt.LeftButton
        enabled: !root.renaming
        onPressedChanged: if (pressed)
            root.pressedIcon(point.modifiers, false)
        // The person's own time between two clicks (Settings > Mouse; the shell does not ask the portal for it), or one click only.
        property real lastTap: 0
        // Release without drag: narrows a multi-selection to this icon.
        onTapped: {
            root.tappedIcon(point.modifiers);
            const plain = (point.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)) === 0;
            const now = Date.now();
            const second = plain && lastTap > 0 && now - lastTap <= Settings.doubleClickMs;
            lastTap = second || !plain ? 0 : now;
            if (Settings.openWithOneClick ? plain && !second : second)
                root.activated();
        }
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        onPressedChanged: if (pressed) {
            const p = root.mapToItem(null, point.position.x, point.position.y);
            root.pressedIcon(Qt.NoModifier, true);
            root.menuRequested(p.x, p.y);
        }
    }

    // A real drag-and-drop (wl_data_device): works inside the desktop (rearrange), onto the Dock
    // Trash tile, and into other applications. The marker format tells the desktop it is its own.
    DragHandler {
        id: drag
        target: null
        enabled: !root.renaming && root.movable
        acceptedButtons: Qt.LeftButton
        dragThreshold: Tokens.desktopIconDragThreshold
        onActiveChanged: {
            if (active) {
                const p = centroid.pressPosition;
                root.dragHotspot = Qt.point(p.x, p.y);
                root.grabToImage(result => {
                    if (drag.active) {
                        root.dragImage = result.url;
                        proxy.Drag.hotSpot = root.dragHotspot;
                        // Made once, when the drag starts: as a binding every icon encoded the whole selection again at
                        // each selection change (every pointer move of a rubber band).
                        // The desktop and the Dock read what it carries from the shell's memory (IconsView.cargoOf); the format only
                        // tells them whose drag it is.
                        DesktopState.cargo = {names: root.dragNames.slice(), paths: root.dragPaths.slice(), anchor: root.name, hx: root.dragHotspot.x, hy: root.dragHotspot.y};
                        const data = {"application/x-grassfield-desktop-icons": "1"};
                        if (root.dragPaths.length > 0)
                            data["text/uri-list"] = Logic.uriList(root.dragPaths);
                        if (root.dragPaths.length > 0)
                            data[Logic.FILES_LIST] = data["text/uri-list"]; // read first by Files and the Dock (Logic.draggedPaths)
                        proxy.Drag.mimeData = data;
                        proxy.Drag.active = true;
                    }
                });
            } else {
                proxy.Drag.active = false;
                root.dragFinished();
            }
        }
    }

    property point dragHotspot: Qt.point(0, 0)
    property url dragImage: ""

    // The Drag attached object needs an Item; it carries the mime data.
    Item {
        id: proxy
        width: root.width
        height: root.height
        visible: false
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
        Drag.proposedAction: Qt.MoveAction
        Drag.imageSource: root.dragImage
    }
}
