pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Glance: a quick look at the given files in a floating window sized to the content (a normal
// toplevel with app_id org.grassfield.Preview.Glance, floated and centered by a Hyprland window
// rule). Space or Esc closes it, Left/Right move between files, "Open with Viewer" starts the
// full viewer. An item whose content cannot show has its card (R-6.13.5), and the same button then opens it
// through Files. F fills the screen, G shows every item on a contact sheet. Opened by Files, it follows the selection there and
// the selection follows it (ADR-0084; the backend does that). Read only, like the viewer.
Window {
    id: win

    // Set by the launcher (src/main.cpp).
    required property var backend

    property int current: win.backend.startIndex
    readonly property int fileCount: win.backend.files.length
    // "n of N" is shown for files named on the command line (a selection); the folder of one file only has arrows.
    readonly property bool showCount: win.fileCount > 1 && !win.backend.browsing
    readonly property var view: content.view
    // The window is sized for the content of the first file, like a quick look panel: an image at its native size,
    // scaled down to fit Tokens.previewGlanceScreenFraction of its screen; PDF, text, video and audio at their token
    // sizes (capped the same way). The header comes on top of the content. Later files of a multi-file Glance are
    // fitted into that window.
    // The kind and a picture's size only (PreviewApp.inspectFirst): the content itself is inspected on the worker.
    readonly property var firstInfo: win.backend.inspectFirst()
    // The same for the item the window has the size of now.
    property var fitted: win.firstInfo
    // The screen the size was computed for, and whether the window may still be refitted (see fitToScreen).
    property string sizedFor: ""
    property bool placing: true

    // Window size for the first file on a screen of sw x sh pixels.
    function sizeFor(sw: real, sh: real, info: var): size {
        const maxW = sw * Tokens.previewGlanceScreenFraction;
        const maxH = sh * Tokens.previewGlanceScreenFraction;
        let c = Qt.size(Tokens.previewGlanceMediaWidth, info.kind === "folder" ? Tokens.previewGlanceFolderHeight : Tokens.previewGlanceCardHeight);
        if (info.ok === true) {
            switch (info.kind) {
            case "image": {
                const w = Math.max(1, info.width ?? 1);
                const h = Math.max(1, info.height ?? 1);
                const scale = Math.min(1, maxW / w, maxH / h);
                c = Qt.size(w * scale, h * scale);
                break;
            }
            case "audio":
                c = Qt.size(Tokens.previewGlanceMediaWidth, Tokens.previewGlanceMediaHeight);
                break;
            case "pdf":
            case "office":
                c = Qt.size(Tokens.previewGlancePdfWidth, Tokens.previewGlancePdfHeight);
                break;
            case "archive":
                c = Qt.size(Tokens.previewGlanceMediaWidth, Tokens.previewGlanceTextHeight);
                break;
            case "text":
                c = Qt.size(Tokens.previewGlanceTextWidth, Tokens.previewGlanceTextHeight);
                break;
            case "video":
                c = Qt.size(Tokens.previewGlanceVideoWidth, Tokens.previewGlanceVideoHeight);
                break;
            }
        }
        // The content sits inside an inset on its three free sides, under the header.
        return Qt.size(Math.round(Math.max(Tokens.previewGlanceMinWidth, Math.min(maxW, c.width) + 2 * Tokens.previewGlanceContentInset)),
                       Math.round(Math.max(Tokens.previewGlanceMinHeight, Math.min(maxH, c.height) + Tokens.previewGlanceHeaderHeight + Tokens.previewGlanceContentInset)));
    }

    // A Wayland client cannot know the output the compositor will map it on: Qt starts with its primary screen and
    // reports the real one once the surface has entered it. The window is sized for the first screen and again, once,
    // for the screen it is really shown on (only while it is being placed: moving it to another output later keeps its
    // size). A floating toplevel does not get its own later buffer size from Hyprland, so the new size is requested as
    // a fixed size (minimum = maximum, which the compositor applies to floating windows, keeping the window centred)
    // and released after Tokens.motionNormal.
    function fitToScreen(): void {
        const s = win.screen;
        if (!win.placing || win.fullScreen || !s || s.width <= 0 || s.height <= 0 || s.name === win.sizedFor)
            return;
        win.placing = false;
        win.sizedFor = s.name;
        const target = win.sizeFor(s.width, s.height, win.fitted);
        win.request(target.width, target.height);
    }

    function request(w: int, h: int): void {
        if (w === win.width && h === win.height)
            return;
        if (win.unlimitedWidth === 0) {
            win.unlimitedWidth = win.maximumWidth;
            win.unlimitedHeight = win.maximumHeight;
        }
        win.maximumWidth = w;
        win.maximumHeight = h;
        win.minimumWidth = w;
        win.minimumHeight = h;
        win.width = w;
        win.height = h;
        releaseTimer.restart();
    }

    // Qt's own maximum size (no limit), read before the first size asked for fixes it.
    property int unlimitedWidth: 0
    property int unlimitedHeight: 0

    // Lets the user resize the window again once the compositor has applied the size (up to the screen size). Without a
    // screen (the output went away meanwhile) the maximum goes back to Qt's unlimited default rather than the current
    // size, which would leave the window unable to grow.
    Timer {
        id: releaseTimer
        interval: Tokens.motionNormal
        onTriggered: {
            const s = win.screen;
            const known = s !== null && s.width > 0 && s.height > 0;
            win.minimumWidth = Tokens.previewGlanceMinWidth;
            win.minimumHeight = Tokens.previewGlanceMinHeight;
            win.maximumWidth = known ? Math.max(win.width, s.width) : win.unlimitedWidth;
            win.maximumHeight = known ? Math.max(win.height, s.height) : win.unlimitedHeight;
        }
    }

    title: content.info.name ? DisplayName.text(content.info.name) : qsTr("Glance")
    // Initial size: Qt's first screen (the primary output); fitToScreen corrects it after the mapping.
    width: win.sizeFor(Screen.width, Screen.height, win.firstInfo).width
    height: win.sizeFor(Screen.width, Screen.height, win.firstInfo).height
    minimumWidth: Tokens.previewGlanceMinWidth
    minimumHeight: Tokens.previewGlanceMinHeight
    visible: true
    color: Appearance.windowFill

    onScreenChanged: win.fitToScreen()
    Component.onCompleted: {
        win.sizedFor = win.screen ? win.screen.name : "";
        placingTimer.start();
    }

    // The compositor reports the output within this time after mapping; later screen changes are moves by the user.
    Timer {
        id: placingTimer
        interval: Tokens.previewGlancePlacementMs
        onTriggered: win.placing = false
    }

    Theme {
        backend: win.backend
    }

    // The item shown, said to the backend (its own arrows only: it knows what it asked for).
    onCurrentChanged: {
        if (typeof win.backend.look === "function")
            win.backend.look(win.current);
    }

    Connections {
        target: win.backend
        ignoreUnknownSignals: true

        function onFilesChanged(): void {
            win.current = win.backend.startIndex;
            if (win.fileCount < 2)
                win.sheetShown = false;
        }

        // Made for the card of an item of another place: it takes the size of the first content that shows.
        function onFirstArrived(): void {
            const s = win.screen;
            win.fitted = win.backend.inspectFirst();
            if (win.fullScreen || win.sheetShown || !s || s.width <= 0)
                return;
            const target = win.sizeFor(s.width, s.height, win.fitted);
            win.request(target.width, target.height);
        }

        function onAsked(index: int): void {
            win.current = index;
            win.sheetShown = false;
        }
    }

    // The contact sheet over the content: the content is not drawn meanwhile, and what plays pauses.
    property bool sheetShown: false

    function toggleSheet(): void {
        if (win.fileCount < 2)
            return;
        if (!win.sheetShown && content.view?.playing === true)
            content.view.togglePlay();
        win.sheetShown = !win.sheetShown;
        if (!win.sheetShown) {
            content.view?.forceActiveFocus();
            return;
        }
        // A window sized for one small picture grows to hold the sheet; it stays so.
        const s = win.screen;
        if (!win.fullScreen && s && s.width > 0)
            win.request(Math.max(win.width, Math.min(Tokens.previewSheetWidth, s.width * Tokens.previewGlanceScreenFraction)),
                        Math.max(win.height, Math.min(Tokens.previewSheetHeight, s.height * Tokens.previewGlanceScreenFraction)));
        (sheet.item as ContactSheet).look();
    }

    readonly property bool fullScreen: win.visibility === Window.FullScreen
    // In full screen the header and the pointer leave once the pointer has been still for a while; a move brings them back.
    property bool idle: false
    readonly property bool headerShown: !win.fullScreen || !win.idle || win.sheetShown || headerHover.hovered

    onFullScreenChanged: win.wake()

    function toggleFullScreen(): void {
        win.visibility = win.fullScreen ? Window.Windowed : Window.FullScreen;
    }

    function wake(): void {
        win.idle = false;
        if (win.fullScreen)
            idleTimer.restart();
        else
            idleTimer.stop();
    }

    Timer {
        id: idleTimer
        interval: Tokens.previewFullScreenIdleMs
        onTriggered: win.idle = true
    }

    // One step back: the sheet, full screen, the Glance.
    function back(): void {
        if (win.sheetShown)
            win.toggleSheet();
        else if (win.fullScreen)
            win.toggleFullScreen();
        else
            Qt.quit();
    }

    // Previous or next file; no wrap at the ends (the arrow keys of a file manager).
    function go(delta: int): void {
        win.current = Math.max(0, Math.min(win.fileCount - 1, win.current + delta));
    }

    Shortcut {
        sequence: "Space"
        autoRepeat: false
        onActivated: Qt.quit()
    }
    Shortcut {
        sequence: "Esc"
        onActivated: win.back()
    }
    Shortcut {
        sequence: "Ctrl+W"
        onActivated: Qt.quit()
    }
    Shortcut {
        sequences: ["F", "F11"]
        onActivated: win.toggleFullScreen()
    }
    Shortcut {
        sequences: ["G", "Ctrl+Return"]
        enabled: win.fileCount > 1
        onActivated: win.toggleSheet()
    }
    Shortcut {
        sequence: "Ctrl+O"
        onActivated: win.openCurrent()
    }
    Shortcut {
        // Up and Down too where they scroll nothing: a list in Files is walked with them.
        sequences: win.upDownFree ? ["Left", "Up"] : ["Left"]
        enabled: win.fileCount > 1 && !win.sheetShown
        onActivated: win.go(-1)
    }
    Shortcut {
        sequences: win.upDownFree ? ["Right", "Down"] : ["Right"]
        enabled: win.fileCount > 1 && !win.sheetShown
        onActivated: win.go(1)
    }
    Shortcut {
        sequences: ["+", "="]
        enabled: win.view?.canZoom ?? false
        onActivated: win.view.zoomIn()
    }
    Shortcut {
        sequence: "-"
        enabled: win.view?.canZoom ?? false
        onActivated: win.view.zoomOut()
    }
    Shortcut {
        sequence: "0"
        enabled: win.view?.canZoom ?? false
        onActivated: win.view.fit()
    }

    // Nothing here answers to Up and Down: a card, a sound, a film, a picture that fits.
    readonly property bool upDownFree: !["text", "pdf", "archive"].includes(content.info.kind) && win.view?.fitMode !== false

    // The header's button (Ctrl+O): the Viewer for a content that shows, Files for the rest and for the documents of an office application.
    function openCurrent(): void {
        if (content.info.ok === true && !content.elsewhere)
            win.backend.openInPreview(win.current);
        else if (content.info.ok === true) {
            if (!content.opener.open())
                return;
        } else if (!content.card?.open())
            return; // nothing to open, or Files did not start: the card says so
        Qt.quit();
    }

    // The header is the panel's title bar: its empty space moves the window (owner report on 1.0.0-rc9: the Glance could not
    // be moved, since the window rule gf-glance draws no compositor titlebar on it and nothing here started a move), as
    // a panel moves by its title bar. The shared toolbar of the apps gives the drag (the compositor's
    // interactive move) behind every control; the Glance has no lights, so a double-click does nothing (a panel, not a
    // document window: no zoom, no minimize).
    UnifiedToolbar {
        id: header
        objectName: "glanceHeader"
        z: 1
        y: win.headerShown ? 0 : -height
        width: parent.width
        height: Tokens.previewGlanceHeaderHeight
        opacity: win.headerShown ? 1 : 0
        visible: opacity > 0
        window: win
        style: "titlebar"
        showControls: false
        showTitle: false
        doubleClickAction: "none"
        accessibleName: qsTr("Glance")

        // It slides away with a fade; under Reduce Motion it fades only (the move is over before the fade shows it).
        Behavior on y {
            enabled: win.fullScreen
            NumberAnimation {
                duration: Appearance.reduceMotion ? 0 : Appearance.duration(Tokens.motionNormal)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
        Behavior on opacity {
            enabled: win.fullScreen
            NumberAnimation {
                duration: Appearance.duration(Tokens.motionNormal)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }

        HoverHandler {
            id: headerHover
        }

        // Over the content in full screen: the window's own paper.
        Rectangle {
            anchors.fill: parent
            z: -1
            visible: win.fullScreen
            color: Appearance.windowFill
        }

        // Close: the compact icon button with the one close symbol (CloseGlyph), round, at the left (controls at the top left,
        // CLAUDE.md §2); the Space and Esc keys do the same. Not a Tab stop: the keys already close the Glance (UI audit of
        // 2026-12-12, K3 and K14: a 13 px disc of its own with its own hover strength).
        ToolButton {
            id: closeButton
            x: Tokens.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            compact: true
            capsule: true
            focusPolicy: Qt.NoFocus
            iconName: "close-glyph"
            tint: Appearance.windowSecondary
            accessibleName: qsTr("Close")
            onClicked: Qt.quit()
        }

        ElidedText {
            anchors {
                left: closeButton.right
                leftMargin: Tokens.spacingMd
                right: nav.left
                rightMargin: Tokens.spacingMd
                verticalCenter: parent.verticalCenter
            }
            elide: Text.ElideMiddle
            textFormat: Text.PlainText
            text: DisplayName.text(content.info.name)
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyTitleWeight
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }

        // Previous and next file, with "n of N" for the files of a selection.
        Row {
            id: nav
            anchors {
                right: looks.left
                rightMargin: Tokens.spacingSm
                verticalCenter: parent.verticalCenter
            }
            spacing: Tokens.spacingXs
            visible: win.fileCount > 1

            ToolButton {
                capsule: true
                accessibleName: qsTr("Previous")
                enabled: win.current > 0
                activeFocusOnTab: false
                onClicked: win.go(-1)

                Glyph {
                    anchors.centerIn: parent
                    kind: "chevronLeft"
                }
            }
            Text {
                id: counter
                anchors.verticalCenter: parent.verticalCenter
                visible: win.showCount
                textFormat: Text.PlainText
                text: qsTr("%1 of %2").arg(win.current + 1).arg(win.fileCount)
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
            ToolButton {
                capsule: true
                accessibleName: qsTr("Next")
                enabled: win.current < win.fileCount - 1
                activeFocusOnTab: false
                onClicked: win.go(1)

                Glyph {
                    anchors.centerIn: parent
                    kind: "chevronRight"
                }
            }
        }

        // The contact sheet and full screen: two states of the Glance, each a toggle.
        Row {
            id: looks
            anchors {
                right: openButton.visible ? openButton.left : parent.right
                rightMargin: Tokens.spacingMd
                verticalCenter: parent.verticalCenter
            }
            spacing: Tokens.spacingXs

            ToolButton {
                objectName: "glanceSheetButton"
                capsule: true
                visible: win.fileCount > 1
                checkable: true
                checked: win.sheetShown
                accessibleName: qsTr("Contact Sheet")
                activeFocusOnTab: false
                focusPolicy: Qt.NoFocus
                onClicked: win.toggleSheet()

                Glyph {
                    anchors.centerIn: parent
                    kind: "sheet"
                }
            }
            ToolButton {
                objectName: "glanceFullScreenButton"
                capsule: true
                accessibleName: win.fullScreen ? qsTr("Leave Full Screen") : qsTr("Full Screen")
                activeFocusOnTab: false
                focusPolicy: Qt.NoFocus
                onClicked: win.toggleFullScreen()

                Glyph {
                    anchors.centerIn: parent
                    kind: win.fullScreen ? "leaveFullScreen" : "fullScreen"
                }
            }
        }

        Button {
            id: openButton
            focusPolicy: Qt.TabFocus // a click leaves the keyboard with the content
            objectName: "glanceOpenButton"
            anchors {
                right: parent.right
                rightMargin: Tokens.spacingMd
                verticalCenter: parent.verticalCenter
            }
            height: Tokens.previewGlanceOpenButtonHeight
            capsule: true
            visible: text !== ""
            // While an item is read, the button of its kind: no other name for a moment.
            text: content.elsewhere ? (content.card?.openText ?? content.opener.openText)
                : content.info.ok === true || (content.info.pending === true && !["folder", "office", "archive", "unsupported"].includes(content.info.kind)) ? qsTr("Open with Viewer") : (content.card?.openText ?? "")
            // Space closes the Glance, never presses this button.
            activeFocusOnTab: false
            onClicked: win.openCurrent()
        }
    }

    // Any move of the pointer, over the content too; it hides with the header.
    HoverHandler {
        id: pointer
        // Qt looks again at what is under a still pointer whenever something moves there (the header itself): only a move counts.
        property point last
        cursorShape: win.fullScreen && !win.headerShown ? Qt.BlankCursor : undefined
        onPointChanged: {
            const at = pointer.point.position;
            if (at.x === pointer.last.x && at.y === pointer.last.y)
                return;
            pointer.last = Qt.point(at.x, at.y);
            win.wake();
        }
    }

    // What the header leaves; in full screen the whole screen, the header over it when it is there.
    Item {
        id: room
        readonly property real inset: win.fullScreen ? 0 : Tokens.previewGlanceContentInset
        anchors {
            fill: parent
            topMargin: win.fullScreen ? 0 : header.height
            leftMargin: inset
            rightMargin: inset
            bottomMargin: inset
        }
    }

    Loader {
        id: sheet
        objectName: "sheetLoader"
        anchors.fill: room
        anchors.topMargin: win.fullScreen ? header.height : 0
        active: win.sheetShown
        sourceComponent: ContactSheet {
            backend: win.backend
            current: win.current
            onChosen: index => {
                win.current = index;
                win.toggleSheet();
            }
        }
    }

    Content {
        id: content
        anchors.fill: room
        visible: !win.sheetShown
        backend: win.backend
        fileIndex: win.current
        autoplay: true
    }
}
