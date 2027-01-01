pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Passage.js" as Passage

// Grassfield Preview: floating toolbar (sidebar, title and "n of N", previous/next, zoom, rotate, info, search), thumbnail
// sidebar (the files of the folder when several are open, page thumbnails for PDF) and the view of the current file.
// Files are read, never changed, but for a turn that loses nothing (as in Files) and the Trash; a crop, another size or another
// format is always a copy.
Window {
    id: viewerWin
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(viewerWin, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    // Set by the launcher (src/main.cpp).
    required property var backend
    // The registrar is there (kept up to date by src/main.cpp): the window exports its menus to the global menu bar.
    required property bool globalMenu

    // Drawn as key (ADR-0039 step 17): active, or held while a shell menu or the Control Center is open (Appearance.looksKey).
    readonly property bool keyLook: Appearance.looksKey(viewerWin, viewerWin.active)
    property int current: viewerWin.backend.startIndex
    // Several files named on the command line show their list at once; the folder of a single image starts without it.
    property bool sidebarOpen: !viewerWin.backend.browsing
    property bool searchOpen: false
    property bool infoOpen: false
    property bool slideshow: false
    property bool slideshowPaused: false
    // ADR-0015: the window draws its own chrome (the unified toolbar below); the apps' tagger (apps/windowchrome.h) names
    // its role for the compositor, whose plugin then draws no titlebar on it.
    property string gfChromeRole: "viewer"
    // What this window shows, read when Connect asks (apps/shownwindows.h): the document and its page.
    readonly property url gfShows: content.info.url ?? ""
    readonly property int gfShowsPage: viewerWin.isPdf ? (viewerWin.view?.currentPage ?? 0) + 1 : 0
    readonly property int fileCount: viewerWin.backend.files.length
    readonly property bool canGoPrevious: viewerWin.current > 0
    readonly property bool canGoNext: viewerWin.current < viewerWin.fileCount - 1
    readonly property var view: content.view
    readonly property bool isPdf: content.info.kind === "pdf" && content.info.ok === true
    readonly property bool hasSidebar: viewerWin.fileCount > 1 || viewerWin.isPdf
    // What the toolbar needs beside the sidebar: its inset, the toggle, the tools and their margins. A window narrower than the
    // sidebar plus this collapses the sidebar by itself and shows it again when it widens, if it was open; the
    // toolbar's items never overlap.
    // The open search counts with its least width (preview.searchMinWidth), not its full one: opening it keeps the thumbnails
    // wherever that fits, and the field takes what room is left up to its own width (UI audit 2026-11-05, LOW).
    readonly property real toolsClosedWidth: {
        let w = 0;
        let n = 0;
        for (const c of tools.children) {
            if (!c.visible)
                continue;
            w += c === searchBox ? Tokens.toolbarGroupButtonWidth : c.width;
            n++;
        }
        return w + Math.max(0, n - 1) * tools.spacing;
    }
    readonly property real searchExtra: searchBox.visible && viewerWin.searchOpen ? Tokens.previewSearchMinWidth - Tokens.toolbarGroupButtonWidth : 0
    readonly property real toolbarRest: (sidebarGroup.visible ? sidebarGroup.width + Tokens.windowItemsGap : 0) + viewerWin.toolsClosedWidth + viewerWin.searchExtra + Tokens.windowItemsGap
    // The capsule on the right (cahier des charges R-4.1.5) takes its room at the right end (toolbar.contentEnd).
    readonly property real toolbarNeed: toolbar.contentEnd + viewerWin.toolbarRest
    // The narrowest window: the toolbar with the lights in it (the sidebar hidden), so its items never overlap.
    readonly property real toolbarMin: Math.max(toolbar.controls.contentStart, Tokens.windowItemsInset) + viewerWin.toolbarRest + toolbar.contentEnd - Tokens.windowItemsInset
    readonly property bool roomForSidebar: viewerWin.width >= Tokens.previewSidebarWidth + viewerWin.toolbarNeed
    readonly property bool showSidebar: viewerWin.sidebarOpen && viewerWin.hasSidebar && viewerWin.roomForSidebar
    // The sidebar toggle (button and shortcut) is off while the window is too narrow for the sidebar: a client cannot resize its
    // own window on Wayland, so Preview never writes its width; widening the window brings the sidebar back if it is wanted.
    readonly property bool canToggleSidebar: viewerWin.hasSidebar && viewerWin.roomForSidebar
    // A text file's first lines for its sidebar plate: read on the backend's worker (snippetFor, never on this thread while
    // the list scrolls); a backend without it (the tests' doubles) answers at once. `revision` only makes a binding read
    // it again when a snippet comes in.
    function snippetOf(index: int, revision: var): string {
        if (typeof viewerWin.backend.snippetFor === "function")
            return viewerWin.backend.snippetFor(index);
        return viewerWin.backend.textSnippet ? viewerWin.backend.textSnippet(index) : "";
    }

    function toggleSidebar(): void {
        if (viewerWin.canToggleSidebar)
            viewerWin.sidebarOpen = !viewerWin.sidebarOpen;
    }
    // File > Print… (owner decision Q-32, docs/specs/preview.md P14): a picture, a PDF or a text shown (not a sound, a video or a
    // file it cannot show); the backend makes it a PDF and the session's Print portal opens Grassfield's print sheet on it.
    readonly property bool canPrint: content.info.ok === true && viewerWin.fileCount > 0 && !viewerWin.slideshow && viewerWin.view?.canPrint !== false
                                     && (typeof viewerWin.backend.canPrint !== "function" || viewerWin.backend.canPrint(viewerWin.current))
    function useAsWallpaper(): void {
        if (viewerWin.onImage)
            viewerWin.backend.useAsWallpaper(viewerWin.current);
    }
    function printDocument(): void {
        if (viewerWin.canPrint)
            viewerWin.backend.printFile(viewerWin.current);
    }

    // What is done with the file shown (File and Tools; audit of 2026-12-26, A5-46 and A11-48): the backend does it.
    readonly property bool canAct: viewerWin.fileCount > 0 && !viewerWin.slideshow && viewerWin.backend.listing !== true && typeof viewerWin.backend.trashFile === "function"
    readonly property bool canEdit: viewerWin.canAct && viewerWin.onImage && viewerWin.view?.canEdit === true
    // What José is asked about: the text that is selected in the view, else the file when she can read it.
    readonly property bool textSelected: viewerWin.view?.canCopy === true && typeof viewerWin.view.selectedText === "function" && viewerWin.view.selectedText() !== ""
    readonly property bool canAskJose: viewerWin.canAct && (viewerWin.textSelected || viewerWin.backend.joseReads?.(viewerWin.current) === true)

    function askJose(): void {
        if (viewerWin.canAskJose)
            viewerWin.backend.askJose(viewerWin.current, viewerWin.textSelected ? viewerWin.view.selectedText() : "");
    }

    readonly property bool canSend: viewerWin.canAct && viewerWin.backend.localSendAvailable()

    // The Trash, then the next file (the one before, after the last one), as one sorts photos; with none left the window closes.
    function trashCurrent(): void {
        if (!viewerWin.canAct)
            return;
        const at = viewerWin.current;
        if (!viewerWin.backend.trashFile(at))
            return;
        if (viewerWin.fileCount === 0) {
            viewerWin.close();
            return;
        }
        viewerWin.current = Math.min(at, viewerWin.fileCount - 1);
        viewerWin.say(qsTr("In the Trash"));
    }

    function crop(): void {
        if (viewerWin.canEdit)
            viewerWin.view.startCrop();
    }
    // The whole picture, or the part the crop keeps.
    function saveCopy(): void {
        if (!viewerWin.canEdit)
            return;
        const part = viewerWin.view.cropping ? viewerWin.view.cropPart : null;
        copySheet.focusBack = viewerWin.view.cropItem ?? content; // given up, the crop has its keys again
        copySheet.ask(content.info.name, part ? part.w : viewerWin.view.dispW, part ? part.h : viewerWin.view.dispH, part !== null, viewerWin.backend.imageFormats());
    }

    // The thumbnails asked again, by path: a picture that was turned.
    property var thumbRevisions: ({})
    Connections {
        target: viewerWin.backend
        ignoreUnknownSignals: true

        function onRotated(path: string, error: string): void {
            if (error === "")
                viewerWin.thumbRevisions = Object.assign({}, viewerWin.thumbRevisions, {[path]: (viewerWin.thumbRevisions[path] ?? 0) + 1});
        }
        function onCopied(): void {
            viewerWin.say(qsTr("Copied"));
        }
        // The copy is beside the picture, in the folder and in the list: it is the one shown now.
        function onSaved(name: string, index: int): void {
            viewerWin.current = index;
            viewerWin.say(qsTr("Saved as “%1”").arg(DisplayName.text(name)));
        }
        function onActionFailed(what: string, name: string): void {
            const file = DisplayName.text(name);
            failAlert.title = what === "trash" ? qsTr("“%1” couldn’t be moved to the Trash.").arg(file) : what === "rotate" ? qsTr("“%1” couldn’t be turned.").arg(file)
                : what === "save" ? qsTr("The copy of “%1” couldn’t be saved.").arg(file) : what === "copy" ? qsTr("“%1” couldn’t be copied.").arg(file) : qsTr("“%1” couldn’t be opened.").arg(file);
            failAlert.message = what === "save" ? qsTr("The picture itself is unchanged. The disk may be full, or this folder can’t be written to.") : qsTr("The file is unchanged.");
            failAlert.focusBack = content;
            failAlert.open();
        }
    }
    Connections {
        target: viewerWin.view
        ignoreUnknownSignals: true

        function onCropChosen(): void {
            viewerWin.saveCopy();
        }
        function onSaveCopyRequested(): void {
            viewerWin.saveCopy();
        }
    }

    // A short word over the view: what was just done.
    property string said: ""
    function say(text: string): void {
        viewerWin.said = text;
        sayTimer.restart();
    }
    Timer {
        id: sayTimer
        interval: 2 * Tokens.searchClipCopiedMs
        onTriggered: viewerWin.said = ""
    }

    // A slideshow or a film keeps the displays on while it runs (audit of 2026-12-26, S2-09): not while it is paused, and not while the
    // window is off screen (the backend watches it).
    readonly property bool awake: (viewerWin.slideshow && !viewerWin.slideshowPaused) || (content.info.kind === "video" && viewerWin.view?.playing === true)
    onAwakeChanged: if (typeof viewerWin.backend.keepAwake === "function")
        viewerWin.backend.keepAwake(viewerWin, viewerWin.awake)

    readonly property int pages: viewerWin.view ? viewerWin.view.pageCount : 1
    readonly property bool onImage: content.info.kind === "image" && content.info.ok === true
    // Second line of the title: the position among the files, then the page of a document.
    readonly property string subtitle: {
        const parts = [];
        if (viewerWin.fileCount > 1)
            parts.push(qsTr("%1 of %2").arg(viewerWin.current + 1).arg(viewerWin.fileCount));
        if (viewerWin.pages > 1)
            parts.push(qsTr("Page %1 of %2").arg((viewerWin.view?.currentPage ?? 0) + 1).arg(viewerWin.pages));
        return parts.join("  ·  ");
    }

    title: content.info.name ? DisplayName.text(content.info.name) : qsTr("Viewer")
    width: Tokens.previewWindowWidth
    height: Tokens.previewWindowHeight
    minimumWidth: Math.max(Tokens.previewWindowMinWidth, Math.ceil(viewerWin.toolbarMin))
    minimumHeight: Tokens.previewWindowMinHeight
    visible: true
    color: Appearance.windowFill

    Theme {
        backend: viewerWin.backend
    }

    // Previous or next file of the list (no wrap, like a file manager); a slideshow keeps its own timer.
    function go(delta: int): void {
        const next = Math.max(0, Math.min(viewerWin.fileCount - 1, viewerWin.current + delta));
        if (next !== viewerWin.current)
            viewerWin.current = next;
    }

    function openSearch(): void {
        viewerWin.searchOpen = true;
        searchInput.forceActiveFocus();
        searchInput.selectAll();
    }

    // The passage it opens on: its words are searched, on the page it is on when the document has pages.
    property var passage: Passage.tries(viewerWin.backend.passage ?? "")
    Timer {
        id: toPassage
        // The field shows how they begin.
        function seek(words: string): void {
            searchInput.text = words;
            searchInput.cursorPosition = 0;
        }
        interval: 250
        repeat: true
        running: viewerWin.passage.length > 0 && viewerWin.view?.canSearch === true
        onTriggered: {
            const words = viewerWin.passage[0], page = viewerWin.backend.startPage ?? 0;
            if (!viewerWin.searchOpen) {
                viewerWin.searchOpen = true;
                toPassage.seek(words);
            } else if (searchInput.text !== words) {
                // The person searches for something else by now.
                viewerWin.passage = [];
            } else if (viewerWin.view.matches > 0 && (page === 0 || viewerWin.view.showMatchOn === undefined || viewerWin.view.showMatchOn(page - 1))) {
                viewerWin.passage = [];
            } else if (viewerWin.view.searching !== true) {
                viewerWin.passage = viewerWin.view.matches > 0 ? [] : viewerWin.passage.slice(1);
                if (viewerWin.passage.length > 0)
                    toPassage.seek(viewerWin.passage[0]);
                else if (viewerWin.view.matches === 0)
                    viewerWin.closeSearch();
            }
        }
    }

    function closeSearch(): void {
        viewerWin.searchOpen = false;
        searchInput.text = "";
        content.forceActiveFocus();
        if (viewerWin.view)
            viewerWin.view.forceActiveFocus();
    }

    function toggleSlideshow(): void {
        if (viewerWin.slideshow) {
            viewerWin.endSlideshow();
            return;
        }
        if (viewerWin.fileCount < 2)
            return;
        viewerWin.slideshowPaused = false;
        viewerWin.slideshow = true;
        viewerWin.visibility = Window.FullScreen;
    }

    function endSlideshow(): void {
        viewerWin.slideshow = false;
        viewerWin.visibility = Window.Windowed;
    }

    onCurrentChanged: {
        if (viewerWin.searchOpen)
            viewerWin.closeSearch();
    }

    // Global menu (T1). Its shortcuts repeat some of the ones below: every Shortcut whose key is also a menu shortcut
    // acts on activatedAmbiguously too (Qt hands such a key to one of the two per press, see GlobalMenu.qml).
    Loader {
        active: viewerWin.globalMenu
        sourceComponent: GlobalMenu {
            win: viewerWin
        }
    }

    // A slideshow shows each file for a while, then stops after the last one.
    Timer {
        interval: Tokens.previewSlideshowInterval
        repeat: true
        running: viewerWin.slideshow && !viewerWin.slideshowPaused
        onTriggered: {
            if (viewerWin.canGoNext)
                viewerWin.go(1);
            else
                viewerWin.endSlideshow();
        }
    }

    // Keys: plain keys are ignored while the search field has the focus.
    Shortcut {
        sequence: "Ctrl+W"
        onActivated: viewerWin.close()
        onActivatedAmbiguously: viewerWin.close()
    }
    Shortcut {
        sequence: "Ctrl+Q"
        onActivated: Qt.quit()
    }
    // Print… on Super+P (Q-32): the Grassfield session sends Super+P as Ctrl+P (ADR-0098); elsewhere Super reaches the app as
    // Qt's Meta.
    Shortcut {
        sequences: ["Ctrl+P", "Meta+P"]
        enabled: viewerWin.canPrint
        onActivated: viewerWin.printDocument()
        onActivatedAmbiguously: viewerWin.printDocument()
    }

    // A print that could not reach the print sheet (the backend's printFailed; the reason is in the journal).
    Connections {
        target: viewerWin.backend
        ignoreUnknownSignals: true
        function onPrintFailed(name: string): void {
            printAlert.message = qsTr("“%1” couldn’t be sent to the print sheet. Try again in a moment.").arg(DisplayName.text(name));
            printAlert.focusBack = content;
            printAlert.open();
        }
    }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: viewerWin.view?.canSearch ?? false
        onActivated: viewerWin.openSearch()
        onActivatedAmbiguously: viewerWin.openSearch()
    }
    Shortcut {
        sequence: "Ctrl+G"
        enabled: (viewerWin.view?.canSearch ?? false) && viewerWin.searchOpen
        onActivated: viewerWin.view.nextMatch()
        onActivatedAmbiguously: viewerWin.view.nextMatch()
    }
    Shortcut {
        sequence: "Ctrl+Shift+G"
        enabled: (viewerWin.view?.canSearch ?? false) && viewerWin.searchOpen
        onActivated: viewerWin.view.previousMatch()
        onActivatedAmbiguously: viewerWin.view.previousMatch()
    }
    Shortcut {
        sequences: ["Ctrl+Alt+2", "Ctrl+Shift+S"]
        enabled: viewerWin.canToggleSidebar
        onActivated: viewerWin.toggleSidebar()
        onActivatedAmbiguously: viewerWin.toggleSidebar()
    }
    Shortcut {
        sequence: "Ctrl+I"
        onActivated: viewerWin.infoOpen = !viewerWin.infoOpen
        onActivatedAmbiguously: viewerWin.infoOpen = !viewerWin.infoOpen
    }
    Shortcut {
        sequence: "Ctrl+Shift+F"
        enabled: viewerWin.fileCount > 1
        onActivated: viewerWin.toggleSlideshow()
        onActivatedAmbiguously: viewerWin.toggleSlideshow()
    }
    Shortcut {
        sequence: "Ctrl+R"
        enabled: viewerWin.view?.canRotate ?? false
        onActivated: viewerWin.view.rotate(1)
        onActivatedAmbiguously: viewerWin.view.rotate(1)
    }
    Shortcut {
        sequence: "Ctrl+L"
        enabled: viewerWin.view?.canRotate ?? false
        onActivated: viewerWin.view.rotate(-1)
        onActivatedAmbiguously: viewerWin.view.rotate(-1)
    }
    Shortcut {
        sequences: ["+", "=", "Ctrl++", "Ctrl+="]
        enabled: (viewerWin.view?.canZoom ?? false) && !searchInput.activeFocus
        onActivated: viewerWin.view.zoomIn()
        onActivatedAmbiguously: viewerWin.view.zoomIn()
    }
    Shortcut {
        sequences: ["-", "Ctrl+-"]
        enabled: (viewerWin.view?.canZoom ?? false) && !searchInput.activeFocus
        onActivated: viewerWin.view.zoomOut()
        onActivatedAmbiguously: viewerWin.view.zoomOut()
    }
    Shortcut {
        sequences: ["0", "Ctrl+0"]
        enabled: (viewerWin.view?.canZoom ?? false) && !searchInput.activeFocus
        onActivated: viewerWin.view.actualSize()
        onActivatedAmbiguously: viewerWin.view.actualSize()
    }
    Shortcut {
        sequence: "Ctrl+9"
        enabled: viewerWin.view?.canZoom ?? false
        onActivated: viewerWin.view.fit()
        onActivatedAmbiguously: viewerWin.view.fit()
    }
    Shortcut {
        sequence: "Left"
        enabled: viewerWin.fileCount > 1 && !searchInput.activeFocus && viewerWin.view?.cropping !== true
        onActivated: viewerWin.go(-1)
        onActivatedAmbiguously: viewerWin.go(-1)
    }
    Shortcut {
        sequence: "Right"
        enabled: viewerWin.fileCount > 1 && !searchInput.activeFocus && viewerWin.view?.cropping !== true
        onActivated: viewerWin.go(1)
        onActivatedAmbiguously: viewerWin.go(1)
    }
    // Page Up and Down turn the pages of a multi-page image; on any other image they go to the previous and next file.
    Shortcut {
        sequence: "PgUp"
        enabled: viewerWin.onImage && !searchInput.activeFocus && (viewerWin.pages > 1 || viewerWin.fileCount > 1)
        onActivated: viewerWin.pages > 1 ? viewerWin.view.goToPage(viewerWin.view.currentPage - 1) : viewerWin.go(-1)
    }
    Shortcut {
        sequence: "PgDown"
        enabled: viewerWin.onImage && !searchInput.activeFocus && (viewerWin.pages > 1 || viewerWin.fileCount > 1)
        onActivated: viewerWin.pages > 1 ? viewerWin.view.goToPage(viewerWin.view.currentPage + 1) : viewerWin.go(1)
    }
    Shortcut {
        sequence: "Space"
        enabled: (content.info.kind === "audio" || content.info.kind === "video" || viewerWin.slideshow) && !searchInput.activeFocus
        onActivated: viewerWin.slideshow ? viewerWin.slideshowPaused = !viewerWin.slideshowPaused : viewerWin.view.togglePlay()
    }
    Shortcut {
        sequences: ["Delete", "Ctrl+Backspace"]
        enabled: viewerWin.canAct && !searchInput.activeFocus && !copySheet.shown && viewerWin.view?.cropping !== true
        onActivated: viewerWin.trashCurrent()
        onActivatedAmbiguously: viewerWin.trashCurrent()
    }
    Shortcut {
        sequence: "Ctrl+K"
        enabled: viewerWin.canEdit && !copySheet.shown
        onActivated: viewerWin.crop()
        onActivatedAmbiguously: viewerWin.crop()
    }
    Shortcut {
        sequence: "Ctrl+Shift+E"
        enabled: viewerWin.canEdit && !copySheet.shown
        onActivated: viewerWin.saveCopy()
        onActivatedAmbiguously: viewerWin.saveCopy()
    }
    // The picture's menu with the keyboard (audit of 2026-12-26, A8-29; a text has its own).
    Shortcut {
        sequences: ["Menu", "Shift+F10"]
        enabled: typeof viewerWin.view?.openContextMenu === "function" && viewerWin.view.cropping !== true
        onActivated: viewerWin.view.openContextMenu()
    }
    Shortcut {
        sequence: "Esc"
        enabled: (viewerWin.searchOpen || viewerWin.infoOpen || viewerWin.slideshow) && viewerWin.view?.cropping !== true
        onActivated: {
            if (viewerWin.slideshow)
                viewerWin.endSlideshow();
            else if (viewerWin.infoOpen)
                viewerWin.infoOpen = false;
            else
                viewerWin.closeSearch();
        }
    }

    // ---- toolbar ---------------------------------------------------------------------------------

    // The unified toolbar of grassfield-ui (ADR-0015): the lights, then the sidebar toggle, the two-line title block and the
    // tools; its layer for a layout of its own holds them.
    // The lights of a shown sidebar sit in the corner of its panel (as Files and Settings): this toolbar over the
    // sidebar holds them alone, the one over the view starts to its right.
    UnifiedToolbar {
        id: sidebarToolbar
        objectName: "sidebarToolbar"
        width: sidebar.width
        height: Tokens.previewToolbarHeight
        visible: sidebar.visible
        z: 2
        edges: "left"
        window: viewerWin
        showTitle: false
        doubleClickAction: viewerWin.backend.titlebarDoubleClick
        canMinimize: viewerWin.backend.canMinimize
    }

    UnifiedToolbar {
        id: toolbar
        x: sidebar.width
        width: parent.width - x
        height: viewerWin.slideshow ? 0 : Tokens.previewToolbarHeight
        visible: !viewerWin.slideshow
        z: 2
        window: viewerWin
        // The capsule is here when it sits on the right, or when the sidebar is hidden (View > Hide Sidebar), as Files.
        edges: sidebar.visible ? "right" : "both"
        showTitle: false
        doubleClickAction: viewerWin.backend.titlebarDoubleClick
        canMinimize: viewerWin.backend.canMinimize

        ToolbarGroup {
            id: sidebarGroup
            x: toolbar.contentStart
            anchors.verticalCenter: parent.verticalCenter
            visible: viewerWin.hasSidebar

            ToolButton {
                capsule: true
                accessibleName: qsTr("Thumbnails")
                enabled: viewerWin.canToggleSidebar
                tooltip: viewerWin.canToggleSidebar ? qsTr("Thumbnails") : qsTr("Make the window wider to show the sidebar")
                checkable: true
                checked: viewerWin.showSidebar
                // The sidebar itself shows the state: a checked pill inside the single-button group would be a second capsule.
                checkedColor: "transparent"
                onClicked: viewerWin.toggleSidebar()

                Glyph {
                    anchors.centerIn: parent
                    kind: "sidebar"
                }
            }
        }

        // Title and subtitle ("3 of 12", "Page 2 of 8"): the toolbar's title place, in the one title style of every app
        // (design-system §12.9: the window title size at the title weight, a Callout subtitle).
        Column {
            id: titleBlock
            anchors {
                left: sidebarGroup.visible ? sidebarGroup.right : parent.left
                // Without the sidebar toggle the title is the first item after the lights: it starts at the toolbar's
                // contentStart, as every app's leading items do, not at the window's edge under them.
                leftMargin: sidebarGroup.visible ? Tokens.windowItemsGap : toolbar.contentStart
                right: tools.left
                rightMargin: Tokens.windowItemsGap
                verticalCenter: parent.verticalCenter
            }
            visible: width > 0

            ElidedText {
                width: parent.width
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
                text: viewerWin.title
                // Dimmed while the window is not key (ADR-0039 step 17).
                color: viewerWin.keyLook ? Appearance.colors.text : Appearance.withAlpha(Appearance.colors.text, Appearance.inactiveTextOpacity)
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.windowTitleSize
                font.weight: Tokens.typographyTitleWeight
                Accessible.role: Accessible.Heading
                Accessible.name: text
            }
            ElidedText {
                width: parent.width
                visible: text !== ""
                textFormat: Text.PlainText
                text: viewerWin.subtitle
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCalloutSize
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }

        Row {
            id: tools
            objectName: "toolsRow"
            anchors {
                right: parent.right
                rightMargin: Tokens.windowItemsInset
                verticalCenter: parent.verticalCenter
            }
            spacing: Tokens.windowItemsGap

            ToolbarGroup {
                visible: viewerWin.fileCount > 1

                ToolButton {
                    capsule: true
                    accessibleName: qsTr("Previous")
                    enabled: viewerWin.canGoPrevious
                    onClicked: viewerWin.go(-1)

                    Glyph {
                        anchors.centerIn: parent
                        kind: "chevronLeft"
                    }
                }
                ToolButton {
                    capsule: true
                    accessibleName: qsTr("Next")
                    enabled: viewerWin.canGoNext
                    onClicked: viewerWin.go(1)

                    Glyph {
                        anchors.centerIn: parent
                        kind: "chevronRight"
                    }
                }
                ToolButton {
                    capsule: true
                    accessibleName: qsTr("Slideshow")
                    onClicked: viewerWin.toggleSlideshow()

                    Glyph {
                        anchors.centerIn: parent
                        kind: "play"
                    }
                }
            }

            ToolbarGroup {
                visible: viewerWin.view?.canZoom ?? false

                ToolButton {
                    capsule: true
                    accessibleName: qsTr("Zoom Out")
                    onClicked: viewerWin.view.zoomOut()

                    Glyph {
                        anchors.centerIn: parent
                        kind: "zoomOut"
                    }
                }
                ToolButton {
                    capsule: true
                    accessibleName: qsTr("Zoom to Fit")
                    onClicked: viewerWin.view.fit()

                    Glyph {
                        anchors.centerIn: parent
                        kind: "fit"
                    }
                }
                ToolButton {
                    capsule: true
                    accessibleName: qsTr("Zoom In")
                    onClicked: viewerWin.view.zoomIn()

                    Glyph {
                        anchors.centerIn: parent
                        kind: "zoomIn"
                    }
                }
            }

            ToolbarGroup {
                visible: viewerWin.view?.canRotate ?? false

                ToolButton {
                    capsule: true
                    accessibleName: qsTr("Rotate Left")
                    onClicked: viewerWin.view.rotate(-1)

                    Glyph {
                        anchors.centerIn: parent
                        kind: "rotateLeft"
                    }
                }
                ToolButton {
                    capsule: true
                    accessibleName: qsTr("Rotate Right")
                    onClicked: viewerWin.view.rotate(1)

                    Glyph {
                        anchors.centerIn: parent
                        kind: "rotateRight"
                    }
                }
                ToolButton {
                    objectName: "cropButton"
                    visible: viewerWin.onImage
                    capsule: true
                    checkable: true
                    checked: viewerWin.view?.cropping === true
                    enabled: viewerWin.canEdit
                    accessibleName: qsTr("Crop")
                    onClicked: viewerWin.view.cropping ? viewerWin.view.endCrop() : viewerWin.crop()

                    Glyph {
                        anchors.centerIn: parent
                        kind: "crop"
                    }
                }
            }

            // A Markdown document: its rendered text or its source (View > Show Markdown Source).
            ToolbarGroup {
                visible: viewerWin.view?.canShowSource ?? false

                ToolButton {
                    objectName: "markdownSourceButton"
                    capsule: true
                    accessibleName: qsTr("Show Markdown Source")
                    tooltip: checked ? qsTr("Show Formatted Text") : qsTr("Show Markdown Source")
                    checkable: true
                    checked: viewerWin.view?.showSource ?? false
                    onClicked: viewerWin.view.showSource = !viewerWin.view.showSource

                    Glyph {
                        anchors.centerIn: parent
                        kind: "source"
                    }
                }
            }

            ToolbarGroup {
                ToolButton {
                    id: infoButton
                    capsule: true
                    accessibleName: qsTr("Info")
                    checkable: true
                    checked: viewerWin.infoOpen
                    onClicked: viewerWin.infoOpen = !viewerWin.infoOpen

                    Glyph {
                        anchors.centerIn: parent
                        kind: "info"
                    }
                }
            }

            // Search (PDF, text): a circle that opens into a field.
            Item {
                id: searchBox
                visible: viewerWin.view?.canSearch ?? false
                // Open: its own width where the toolbar has it, else the room the other items leave (the title yields), never
                // under preview.searchMinWidth (the window's minimum counts that much).
                readonly property real spare: toolbar.width - (sidebarGroup.visible ? sidebarGroup.x + sidebarGroup.width + Tokens.windowItemsGap : toolbar.contentStart)
                    - viewerWin.toolsClosedWidth - Tokens.windowItemsGap - (toolbar.contentEnd - Tokens.windowItemsInset)
                width: viewerWin.searchOpen ? Math.floor(Math.max(Tokens.previewSearchMinWidth, Math.min(Tokens.previewSearchWidth, Tokens.toolbarGroupButtonWidth + searchBox.spare))) : Tokens.toolbarGroupButtonWidth
                height: Tokens.toolbarCapsule

                // Closed: a single-button group, as the groups beside it (docs/design-system.md section 12.9).
                ToolbarGroup {
                    anchors.centerIn: parent
                    visible: !viewerWin.searchOpen

                    ToolButton {
                        capsule: true
                        accessibleName: qsTr("Search in document")
                        onClicked: viewerWin.openSearch()

                        Glyph {
                            anchors.centerIn: parent
                            kind: "search"
                        }
                    }
                }

                // Open: the shared toolbar search field (UI audit 2026-11-05 U34: its clear button, focus ring and window
                // states), the matches' count before the clear button.
                SearchField {
                    id: searchInput
                    visible: viewerWin.searchOpen
                    toolbar: true
                    width: parent.width
                    anchors.verticalCenter: parent.verticalCenter
                    rightPadding: Tokens.spacingSm + (searchInput.text !== "" ? Tokens.menuIconSize + Tokens.spacingSm + matches.implicitWidth + Tokens.spacingSm : 0)
                    Accessible.name: qsTr("Search in document")
                    Keys.onPressed: event => {
                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && viewerWin.view) {
                            if (event.modifiers & Qt.ShiftModifier)
                                viewerWin.view.previousMatch();
                            else
                                viewerWin.view.nextMatch();
                            event.accepted = true;
                        }
                    }

                    Text {
                        id: matches
                        anchors {
                            right: parent.right
                            rightMargin: Tokens.menuIconSize + Tokens.spacingSm
                            verticalCenter: parent.verticalCenter
                        }
                        visible: searchInput.text !== ""
                        textFormat: Text.PlainText
                        // Where the view knows which match it shows (a text), its place among them; else how many there are (a PDF).
                        text: !viewerWin.view || viewerWin.view.matches === undefined ? ""
                            : viewerWin.view.matches === 0 ? qsTr("No results")
                            : viewerWin.view.matchIndex !== undefined && viewerWin.view.matchIndex >= 0 ? qsTr("%1 of %2").arg(viewerWin.view.matchIndex + 1).arg(viewerWin.view.matches)
                            : viewerWin.view.matches === 1 ? qsTr("1 result") : qsTr("%n results", "", viewerWin.view.matches)
                        color: Appearance.windowSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                    }
                }
            }
        }
    }

    // ---- info -------------------------------------------------------------------------------------

    Item {
        id: info
        z: 3
        visible: viewerWin.infoOpen && !viewerWin.slideshow
        x: viewerWin.width - width - Tokens.spacingMd
        // A tail's height under the toolbar: the tail rises to the Info button.
        y: toolbar.height + Tokens.popoverTailHeight
        width: Tokens.previewInfoWidth
        height: infoRows.height + 2 * Tokens.spacingMd
        Accessible.role: Accessible.Pane
        Accessible.name: qsTr("Info")

        // The tail's tip: the Info button's centre, in the popover's coordinates (read again when the window or the toolbar
        // changes size).
        readonly property real tipX: {
            void viewerWin.width;
            void toolbar.width;
            void info.x;
            return infoButton.mapToItem(info, infoButton.width / 2, 0).x;
        }

        // The one popover (Grassfield.Ui's Popover, docs/design-system.md section 12.10; UI audit of 2026-12-12, K6): the panel
        // Mist at the menu's elevation, the floating corner (radius.popover) and its tail on the top edge pointing at the Info
        // button that opened it.
        Popover {
            objectName: "infoPopover"
            anchors.fill: parent
            paper: true
            tailEdge: "top"
            tailAt: info.tipX
        }

        Column {
            id: infoRows
            x: Tokens.spacingMd
            y: Tokens.spacingMd
            width: parent.width - 2 * Tokens.spacingMd

            Repeater {
                model: {
                    const i = content.info;
                    const rows = [[qsTr("Name"), DisplayName.text(i.name)], [qsTr("Kind"), i.type ?? ""]];
                    if (i.width !== undefined && i.height !== undefined)
                        rows.push([qsTr("Dimensions"), qsTr("%1 × %2 pixels").arg(i.width).arg(i.height)]);
                    rows.push([qsTr("Size"), i.size ?? ""], [qsTr("Modified"), i.modified ?? ""], [qsTr("Where"), i.folder ?? ""]);
                    return rows;
                }

                Item {
                    id: infoRow

                    required property var modelData

                    width: infoRows.width
                    height: Tokens.previewInfoRowHeight
                    Accessible.role: Accessible.StaticText
                    Accessible.name: qsTr("%1: %2").arg(infoRow.modelData[0]).arg(infoRow.modelData[1])

                    ElidedText {
                        id: infoLabel
                        width: Tokens.previewInfoWidth / 3
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: infoRow.modelData[0]
                        color: Appearance.colors.textSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                    }
                    ElidedText {
                        anchors {
                            left: infoLabel.right
                            leftMargin: Tokens.spacingSm
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }
                        elide: Text.ElideMiddle
                        textFormat: Text.PlainText
                        text: DisplayName.text(infoRow.modelData[1])
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                    }
                }
            }
        }
    }

    // The toolbar's edge: a hairline once the view's content has scrolled under the toolbar (ADR-0039 D3, as Files and
    // Settings; until ADR-0024's scroll-edge glass).
    Rectangle {
        id: toolbarRule
        objectName: "toolbarRule"
        anchors.top: toolbar.bottom
        x: toolbar.x
        width: toolbar.width
        height: viewerWin.hairline
        z: 2
        visible: !viewerWin.slideshow && viewerWin.view !== null && viewerWin.view.scrolled === true
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    // ---- sidebar -----------------------------------------------------------------------------------

    Item {
        id: sidebar
        anchors {
            top: parent.top
            bottom: parent.bottom
            left: parent.left
        }
        width: viewerWin.showSidebar && !viewerWin.slideshow ? Tokens.previewSidebarWidth : 0
        visible: width > 0
        // Above the view.
        z: 1

        // The sidebar, edge to edge in Mist as Settings' and Files' (cahier des charges § 6.3, docs/design-system.md section 12.9),
        // the view straight beside it, the capsule (sidebarToolbar) drawn over its corner.
        SidebarPanel {
            id: panel
            // Where the lists start: under the capsule's row, as Files' sidebar rows.
            readonly property real contentTop: Math.max(sidebarToolbar.height, Tokens.windowSidebarPanelInset) + Tokens.spacingSm
            anchors.fill: parent

            // Files: thumbnails of the images, names of the other kinds. Beside the page thumbnails of a PDF they are
            // a short list of names.
            ListView {
                id: fileList
                // Stops at its ends, as every scrolling view of Grassfield (UI audit of 2026-12-12, M10: no bounce here alone).
                boundsBehavior: Flickable.StopAtBounds

                readonly property bool compact: viewerWin.isPdf

                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: Tokens.spacingSm
                    // Where the rows stood beside the floating panel of before: the window's inset, then the list's own.
                    leftMargin: Tokens.windowSidebarPanelInset + Tokens.sidebarInset
                    topMargin: panel.contentTop
                    // The picture plates leave the right gap to the scroll bar: the list runs to the panel's edge.
                    rightMargin: fileList.compact ? Tokens.spacingSm : 0
                }
                height: viewerWin.fileCount > 1 ? (fileList.compact ? Math.min(contentHeight, panel.height / 3) : panel.height - panel.contentTop - Tokens.spacingSm) : 0
                visible: viewerWin.fileCount > 1
                clip: true
                spacing: Tokens.spacingXs
                model: viewerWin.backend.files
                currentIndex: viewerWin.current
                highlightMoveDuration: 0
                Accessible.role: Accessible.List
                Accessible.name: qsTr("Files")

                onCurrentIndexChanged: fileList.positionViewAtIndex(fileList.currentIndex, ListView.Contain)
                Component.onCompleted: fileList.positionViewAtIndex(fileList.currentIndex, ListView.Center)

                // The overlay scroll bar every list of the apps shows (ADR-0039 step 16).
                ScrollBar.vertical: ScrollBar {}

                delegate: Item {
                    id: row

                    required property int index
                    required property var modelData
                    readonly property bool selected: row.index === viewerWin.current
                    // The picture's height over its width (3:4 until a picture is decoded, and for the other kinds): the plate
                    // hugs the picture with the same padding on all sides. A tall picture is fitted into a square.
                    readonly property real aspect: pic.visible && pic.implicitWidth > 0 && pic.implicitHeight > 0 ? pic.implicitHeight / pic.implicitWidth : 3 / 4
                    readonly property real cellHeight: Math.round(Math.min(Tokens.previewThumbnailWidth * row.aspect, Tokens.previewThumbnailWidth))
                    readonly property real cellWidth: Math.round(row.cellHeight / row.aspect)
                    // The name's strip under the picture, inside the plate.
                    readonly property real captionHeight: Math.max(Tokens.previewPlateCaption, labelText.implicitHeight + Tokens.spacingSm)
                    // The plate: the page thumbnails' (a fixed width, 8 in from the list's left edge, the right gap holding the scroll bar).
                    readonly property real plateSlot: Tokens.previewThumbnailWidth + 2 * Tokens.previewPlatePad
                    // The plate hugs the picture: the same padding on all sides, centred in the slot (a portrait one is narrower).
                    readonly property real plateWidth: row.cellWidth + 2 * Tokens.previewPlatePad
                    readonly property real plateX: Tokens.spacingSm + (row.plateSlot - row.plateWidth) / 2

                    width: fileList.width
                    height: fileList.compact ? Tokens.previewSidebarItemHeight : Tokens.previewPlatePad + row.cellHeight + row.captionHeight
                    Accessible.role: Accessible.ListItem
                    Accessible.name: DisplayName.text(row.modelData.name)
                    Accessible.selected: row.selected

                    // Selection (as the page thumbnails): the picture and its name on the one sidebar row's plate (SidebarRow,
                    // docs/design-system.md section 12.9; UI audit of 2026-12-12, K1), the accent for the current file while the
                    // window is key, the inactive selection while it is not (compact: the row filled the same way, as a list);
                    // the hover ink under the hovered one. The list never takes the keyboard, so no focus ring.
                    SidebarRow {
                        id: plate
                        objectName: "filePlate"
                        anchors {
                            fill: parent
                            leftMargin: fileList.compact ? 0 : row.plateX
                            rightMargin: fileList.compact ? 0 : Math.max(0, row.width - row.plateX - row.plateWidth)
                        }
                        selected: row.selected
                        hovered: rowMouse.containsMouse
                        keyLook: viewerWin.keyLook
                    }

                    Item {
                        id: thumb
                        visible: !fileList.compact
                        x: row.plateX + Tokens.previewPlatePad
                        y: Tokens.previewPlatePad
                        width: row.cellWidth
                        height: row.cellHeight

                        Image {
                            id: pic
                            anchors.fill: parent
                            visible: row.modelData.kind === "image"
                            // Decoded at its size by the provider (image://preview/thumb), twice for a sharp edge.
                            // (by the file's token: an index names another file once the folder is listed, and the cache is on).
                            source: row.modelData.kind === "image" && !fileList.compact && row.modelData.token !== undefined ? "image://preview/thumb/" + row.modelData.token + (viewerWin.thumbRevisions[row.modelData.path] ? "?" + viewerWin.thumbRevisions[row.modelData.path] : "") : ""
                            // A fixed box (the size follows the picture's own shape).
                            sourceSize: Qt.size(Tokens.previewThumbnailWidth * 2, Tokens.previewThumbnailWidth * 2)
                            asynchronous: true
                            cache: true
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                        }
                        // Text file: its first lines on a sheet of paper, as the page it stands for.
                        Rectangle {
                            anchors.fill: parent
                            visible: row.modelData.kind === "text" && snippet.text !== ""
                            color: Tokens.previewPaper
                            clip: true

                            ElidedText {
                                id: snippet
                                anchors {
                                    fill: parent
                                    margins: Tokens.spacingXs
                                }
                                textFormat: Text.PlainText
                                // Read on the backend's worker (snippetFor): "" until it is in; snippetRevision re-reads it then.
                                text: row.modelData.kind === "text" && !fileList.compact ? viewerWin.snippetOf(row.index, viewerWin.backend.snippetRevision) : ""
                                color: Tokens.previewPaperInk
                                font.family: Tokens.typographyMonoFamily
                                font.pixelSize: Tokens.previewThumbnailTextSize
                                wrapMode: Text.NoWrap
                            }
                        }
                        // Other kinds without a picture: a plain tile.
                        Rectangle {
                            anchors.fill: parent
                            visible: (row.modelData.kind !== "image" || pic.status === Image.Error) && !(row.modelData.kind === "text" && snippet.text !== "")
                            radius: Tokens.radiusControl
                            color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)

                            // What it is, where there is no picture of it (audit of 2026-12-26, A5-50: an empty square).
                            Icon {
                                anchors.centerIn: parent
                                name: ({
                                        image: "camera",
                                        video: "film",
                                        audio: "music-note"
                                    })[row.modelData.kind] ?? "document"
                                size: Tokens.controlToolIconSize
                                color: Appearance.windowSecondary
                            }
                        }
                    }

                    ElidedText {
                        id: labelText
                        anchors {
                            left: parent.left
                            right: parent.right
                            leftMargin: fileList.compact ? Tokens.spacingSm * 2 : row.plateX + Tokens.spacingXs
                            rightMargin: fileList.compact ? Tokens.spacingSm : Math.max(Tokens.spacingXs, row.width - row.plateX - row.plateWidth + Tokens.spacingXs)
                            top: fileList.compact ? undefined : thumb.bottom
                            verticalCenter: fileList.compact ? parent.verticalCenter : undefined
                        }
                        height: fileList.compact ? implicitHeight : row.captionHeight
                        horizontalAlignment: fileList.compact ? Text.AlignLeft : Text.AlignHCenter
                        elide: Text.ElideMiddle
                        textFormat: Text.PlainText
                        maximumLineCount: 1
                        // A file name may contain line breaks: keep one line, shown as the return symbol.
                        text: DisplayName.text(row.modelData.name)
                        verticalAlignment: Text.AlignVCenter
                        color: plate.textColor
                        font.family: Appearance.fontFamily
                        font.pixelSize: fileList.compact ? Tokens.typographyBodySize : Tokens.typographyCaptionSize
                    }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: viewerWin.current = row.index
                    }
                }
            }

            Loader {
                id: thumbs
                anchors {
                    top: fileList.bottom
                    topMargin: viewerWin.fileCount > 1 ? Tokens.spacingSm : 0
                    bottom: parent.bottom
                    left: parent.left
                    right: parent.right
                    margins: Tokens.spacingSm
                    leftMargin: Tokens.windowSidebarPanelInset + Tokens.sidebarInset
                    rightMargin: 0
                }
                active: viewerWin.isPdf && viewerWin.view !== null
                source: "Thumbnails.qml"
            }

            Binding {
                target: thumbs.item
                property: "document"
                value: viewerWin.view?.document
                when: thumbs.item !== null && viewerWin.view !== null
            }
            Binding {
                target: thumbs.item
                property: "pdfView"
                value: viewerWin.view
                when: thumbs.item !== null && viewerWin.view !== null
            }
        }
    }

    Content {
        id: content
        anchors {
            top: toolbar.bottom
            bottom: parent.bottom
            left: sidebar.right
            right: parent.right
        }
        backend: viewerWin.backend
        fileIndex: viewerWin.current
        searchText: searchInput.text
        // A video or a sound opened in Preview plays at once, as in Quick Look; Play/Pause stays on the bar.
        autoplay: true
        editable: true
        takesWallpaper: true
        cardButton: true
        focus: true
    }

    // The crop's two answers, over the picture (Return and Escape do the same).
    Row {
        objectName: "cropBar"
        z: 2
        visible: viewerWin.view?.cropping === true
        anchors {
            horizontalCenter: content.horizontalCenter
            bottom: content.bottom
            bottomMargin: Tokens.spacingLg + content.noteHeight
        }
        spacing: Tokens.spacingSm

        Button {
            push: true
            text: qsTr("Cancel")
            onClicked: viewerWin.view.endCrop()
        }
        Button {
            objectName: "cropKeep"
            push: true
            primary: true
            text: qsTr("Save This Part…")
            onClicked: viewerWin.saveCopy()
        }
    }

    // José beside what is selected (ADR-0127 D-7, docs/specs/jose.md section 13): a text in pieces, a PDF and the text of a picture have no text editor, so the view says what is selected.
    JoseSelection {
        objectName: "previewJose"
        anchors.fill: content
        z: 3
        enabled: !viewerWin.slideshow
        text: viewerWin.textSelected ? viewerWin.view.selectedText() : ""
        onAsked: (what, text, x, y, top, writes) => viewerWin.backend.askJoseBeside(what, text, x, y, top, writes)
    }

    SaidCapsule {
        objectName: "said"
        z: 3
        text: viewerWin.said
        maximumWidth: content.width - 2 * Tokens.spacingLg
        anchors {
            horizontalCenter: content.horizontalCenter
            bottom: content.bottom
            bottomMargin: Tokens.spacingLg + content.noteHeight
        }
    }

    SaveCopySheet {
        id: copySheet
        onChosen: options => {
            const view = viewerWin.view;
            const part = view.cropping ? view.cropPart : null;
            viewerWin.backend.saveCopy(viewerWin.current, Object.assign({turns: view.ownTurns}, part ? {x: part.x, y: part.y, w: part.w, h: part.h} : {}, options));
            if (view.cropping)
                view.endCrop();
        }
    }

    // What could not be done: an alert with OK alone.
    Sheet {
        id: failAlert
        objectName: "failAlert"
        showCancel: false
        confirmText: qsTr("OK")
    }

    // Print… that could not start: an alert with OK alone.
    Sheet {
        id: printAlert
        title: qsTr("Can’t print")
        showCancel: false
        confirmText: qsTr("OK")
    }
}
