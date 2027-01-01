import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/preview/qml"

// The Preview window with a mock backend: browsing state, title and subtitle, no wrap at the ends; the window neutrals,
// Increase Contrast, Text size and the text highlight colour, as in every app (ADR-0039 step 3).
TestCase {
    id: testCase
    name: "PreviewViewer"
    when: viewer.visible

    QtObject {
        id: backendItem
        property var files: [
            {name: "a.png", path: "/x/a.png", url: "file:///x/a.png", kind: "image"},
            {name: "b.png", path: "/x/b.png", url: "file:///x/b.png", kind: "image"},
            {name: "c.png", path: "/x/c.png", url: "file:///x/c.png", kind: "image"}
        ]
        property var errors: []
        property bool glance: false
        property bool browsing: true
        property int startIndex: 1
        property bool dark: true
        property bool reduceMotion: true
        property bool increaseContrast: false
        property real textScale: 1
        property string accentColor: "multicolor"
        // A highlight colour of its own, so the text selection cannot pass for the accent.
        property string accentHighlight: "pink"
        property string shortcutStyle: "pc"
        property string titlebarDoubleClick: "zoom"
        property bool canMinimize: true
        function inspect(i) {
            return {ok: true, kind: "image", name: files[i].name, url: files[i].url, width: 1200, height: 800, frames: 1, animated: false, size: "1 MB", type: "PNG image", modified: "today", folder: "/x"};
        }
    }

    Viewer {
        id: viewer
        backend: backendItem
        globalMenu: false
    }

    // One image (a screenshot opened from Files): no sidebar toggle, so the title is the toolbar's first item after the lights.
    QtObject {
        id: soloBackend
        property var files: [{name: "Screenshot 2026-11-02 at 17.45.34.png", path: "/x/s.png", url: "file:///x/s.png", kind: "image"}]
        property var errors: []
        property bool glance: false
        property bool browsing: false
        property int startIndex: 0
        property bool dark: false
        property bool reduceMotion: true
        property bool increaseContrast: false
        property real textScale: 1
        property string accentColor: "multicolor"
        property string accentHighlight: "pink"
        property string shortcutStyle: "pc"
        property string titlebarDoubleClick: "zoom"
        property bool canMinimize: true
        function inspect(i) {
            return {ok: true, kind: "image", name: files[i].name, url: files[i].url, width: 3840, height: 2160, frames: 1, animated: false, size: "5 MB", type: "PNG image", modified: "today", folder: "/x"};
        }
    }

    Viewer {
        id: soloViewer
        backend: soloBackend
        globalMenu: false
    }

    // A document the Viewer has no view for (R-6.13.5, ADR-0083): its card carries the button, since the title bar has none.
    QtObject {
        id: cardBackend
        property var files: [{name: "budget.xls", path: "/x/budget.xls", url: "file:///x/budget.xls", kind: "unsupported"}]
        property var errors: []
        property bool glance: false
        property bool browsing: false
        property int startIndex: 0
        property bool dark: false
        property bool reduceMotion: true
        property bool increaseContrast: false
        property real textScale: 1
        property string accentColor: "multicolor"
        property string accentHighlight: "pink"
        property string shortcutStyle: "pc"
        property string titlebarDoubleClick: "zoom"
        property bool canMinimize: true
        property var asked: []
        function inspect(i) {
            return {ok: false, kind: "unsupported", name: files[i].name, token: i, icon: "", type: "Excel spreadsheet", weight: "24 KB", changed: "Today", action: "open", mimeType: "application/vnd.ms-excel", error: "There is no preview for this kind of file."};
        }
        function applicationFor(type) {
            return "Calc";
        }
        function folderStyle(token) {
            return {color: "", glyph: ""};
        }
        function openItem(i, action) {
            asked.push(action + " " + i);
            return true;
        }
    }

    Viewer {
        id: cardViewer
        backend: cardBackend
        globalMenu: false
    }

    // A video opened in the Preview window (from Files or a double-click): it plays as soon as it is loaded, as in Quick Look.
    QtObject {
        id: videoBackend
        property var files: [{name: "clip.mp4", path: "/x/clip.mp4", url: "file:///x/clip.mp4", kind: "video"}]
        property var errors: []
        property bool glance: false
        property bool browsing: false
        property int startIndex: 0
        property bool dark: false
        property bool reduceMotion: true
        property bool increaseContrast: false
        property real textScale: 1
        property string accentColor: "multicolor"
        property string accentHighlight: "pink"
        property string shortcutStyle: "pc"
        property string titlebarDoubleClick: "zoom"
        property bool canMinimize: true
        function inspect(i) {
            return {ok: true, kind: "video", name: files[i].name, url: files[i].url, size: "1 MB", type: "MPEG-4 video", modified: "today", folder: "/x"};
        }
    }

    Viewer {
        id: videoViewer
        backend: videoBackend
        globalMenu: false
    }

    // File > Print… (owner decision Q-32, docs/specs/preview.md P14): the File menu's item on Super+P (Qt's Meta+P), live for a
    // file the backend can print, the print asked for the file shown; a print that cannot reach the sheet says so in an alert.
    QtObject {
        id: printBackend
        property var files: [{name: "a.png", path: "/x/a.png", url: "file:///x/a.png", kind: "image"},
            {name: "song.mp3", path: "/x/song.mp3", url: "file:///x/song.mp3", kind: "audio"}]
        property var errors: []
        property bool glance: false
        property bool browsing: true
        property int startIndex: 0
        property bool dark: false
        property bool reduceMotion: true
        property bool increaseContrast: false
        property real textScale: 1
        property string accentColor: "multicolor"
        property string accentHighlight: "pink"
        property string shortcutStyle: "pc"
        property string titlebarDoubleClick: "zoom"
        property bool canMinimize: true
        property var printed: []
        signal printFailed(string name)
        function inspect(i) {
            return {ok: true, kind: files[i].kind, name: files[i].name, url: files[i].url, width: 1200, height: 800, frames: 1, animated: false, size: "1 MB", type: "PNG image", modified: "today", folder: "/x"};
        }
        function canPrint(i) {
            return files[i].kind === "image";
        }
        function printFile(i) {
            printBackend.printed = printBackend.printed.concat([i]);
            return true;
        }
    }

    Viewer {
        id: printViewer
        backend: printBackend
        globalMenu: false
    }

    Component {
        id: viewerMenu
        GlobalMenu {
            win: printViewer
        }
    }

    function test_aDocumentWithoutAPreviewHasItsButton() {
        cardViewer.show();
        verify(waitForPolish(cardViewer));
        const loader = findChild(cardViewer.contentItem, "contentCard");
        verify(loader.item !== null);
        const button = findChild(loader.item, "cardOpenButton");
        verify(button.visible);
        compare(button.text, "Open with Calc");
        verify(button.activeFocusOnTab, "reached with Tab");
        mouseClick(button);
        compare(cardBackend.asked, ["open 0"]);
        cardViewer.close();
    }

    function test_printFromTheFileMenu() {
        tryVerify(() => printViewer.canPrint, 2000, "a picture can be printed");
        const bar = createTemporaryObject(viewerMenu, testCase);
        verify(bar !== null);
        const file = bar.menus[0];
        let item = null;
        for (let i = 0; i < file.items.length; i++) {
            if (file.items[i].text === "Print…")
                item = file.items[i];
        }
        verify(item !== null, "File > Print…");
        compare(item.shortcut.toString(), "Meta+P", "Super+P");
        verify(item.enabled);
        item.triggered();
        compare(printBackend.printed, [0], "the file shown");
        // Super+P as the Grassfield session sends it, Ctrl+P (ADR-0098), and as Qt's Meta+P. The shortcut itself, not a key: this
        // test holds several viewers in one window's tree, all active together, and Qt gives the key to the first of them.
        let keys = null;
        for (let i = 0; i < printViewer.data.length; i++) {
            const o = printViewer.data[i];
            if (o && o.sequences !== undefined && o.sequences.length === 2 && o.sequences[1] === "Meta+P")
                keys = o;
        }
        verify(keys !== null, "the window's Print shortcut");
        compare(keys.sequences[0], "Ctrl+P");
        verify(keys.enabled);
        keys.activated();
        compare(printBackend.printed, [0, 0]);
        printBackend.printed = [0];
        printBackend.printFailed("a.png");
        const alert = findAlert(printViewer.contentItem);
        verify(alert !== null && alert.shown, "the alert");
        compare(alert.title, "Can’t print");
        verify(alert.message.indexOf("a.png") >= 0);
        alert.accepted();
        printViewer.current = 1;
        tryVerify(() => !printViewer.canPrint, 2000, "a sound cannot be printed");
        verify(!item.enabled);
        printViewer.printDocument();
        compare(printBackend.printed, [0], "nothing asked");
    }

    function findAlert(item) {
        if (item.confirmText !== undefined && item.showCancel !== undefined && item.title === "Can’t print")
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const found = findAlert(item.children[i]);
            if (found)
                return found;
        }
        return null;
    }

    function test_aVideoOpenedInPreviewAutoplays() {
        tryVerify(() => videoViewer.view !== null && videoViewer.view !== undefined);
        verify(videoViewer.view.autoplay, "autoplay reaches the media view");
        // The play/pause control is still there and still the view's own.
        verify(typeof videoViewer.view.togglePlay === "function");
    }

    // A PDF in a window of its own: the page tools.
    QtObject {
        id: pdfBackend
        property var files: [{name: "two-pages.pdf", path: "/x/two-pages.pdf", url: Qt.resolvedUrl("../fixtures/print/two-pages.pdf"), kind: "pdf"}]
        property var errors: []
        property bool glance: false
        property bool browsing: true
        property int startIndex: 0
        property bool dark: false
        property bool reduceMotion: true
        property bool increaseContrast: false
        property real textScale: 1
        property string accentColor: "multicolor"
        property string accentHighlight: "pink"
        property string shortcutStyle: "pc"
        property string titlebarDoubleClick: "zoom"
        property bool canMinimize: true
        function inspect(i) {
            return {ok: true, kind: "pdf", name: files[i].name, url: files[i].url, size: "1 KB", type: "PDF document", modified: "today", folder: "/x"};
        }
    }

    Viewer {
        id: pdfViewer
        backend: pdfBackend
        globalMenu: false
    }

    function test_startsAtOpenedFile() {
        compare(viewer.current, 1);
        compare(viewer.title, "b.png");
        compare(viewer.subtitle, "2 of 3");
        verify(!viewer.sidebarOpen, "the folder of one image starts without the sidebar");
    }

    function test_goStopsAtEnds() {
        viewer.go(1);
        compare(viewer.current, 2);
        viewer.go(1);
        compare(viewer.current, 2);
        compare(viewer.canGoNext, false);
        viewer.go(-5);
        compare(viewer.current, 0);
        compare(viewer.canGoPrevious, false);
        viewer.go(1);
    }

    // The first Text under `item` whose text is `text`.
    function textOf(item, text) {
        const stack = [item];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.text === text && it.font !== undefined)
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    function test_windowDrawsTheWindowNeutrals() {
        verify(Appearance.windowSurface, "Preview is an app window (ADR-0024), not a shell material");
        verify(Qt.colorEqual(viewer.color, Appearance.colors.windowBackground), "window " + viewer.color);
        const subtitle = textOf(viewer.contentItem, viewer.subtitle);
        verify(subtitle !== null);
        verify(Qt.colorEqual(subtitle.color, Appearance.colors.windowTextSecondary), "subtitle " + subtitle.color);
    }

    function test_followsIncreaseContrastAndTextSize() {
        const title = textOf(viewer.contentItem, viewer.title);
        verify(title !== null);
        const subtitle = textOf(viewer.contentItem, viewer.subtitle);
        compare(title.font.pixelSize, Tokens.windowTitleSize, "the one window title style (docs/design-system.md section 12.9)");
        compare(subtitle.font.pixelSize, Tokens.typographyCalloutSize, "a Callout subtitle");
        const row = Tokens.previewSidebarItemHeight;
        backendItem.textScale = 1.3;
        compare(Tokens.previewSidebarItemHeight, Math.round(row * 1.3), "a PDF's file-name row grows with the text");
        compare(Appearance.textScale, 1.3);
        compare(title.font.pixelSize, Math.round(15 * 1.3), "the title follows Text size");
        backendItem.increaseContrast = true;
        verify(Appearance.increaseContrast);
        verify(Qt.colorEqual(subtitle.color, Appearance.colors.text), "secondary text in the text colour under Increase Contrast");
        backendItem.increaseContrast = false;
        backendItem.textScale = 1;
        compare(title.font.pixelSize, Tokens.windowTitleSize);
    }

    function test_textSelectionUsesTheHighlightColour() {
        verify(!Qt.colorEqual(Appearance.highlight, Appearance.colors.accent), "the pink highlight is not the accent");
        const stack = [viewer.contentItem];
        let inputs = 0;
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.selectionColor !== undefined) {
                inputs++;
                verify(Qt.colorEqual(it.selectionColor, Appearance.highlight), "selection " + it.selectionColor);
                verify(Qt.colorEqual(it.selectedTextColor, Appearance.highlightText));
            }
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        verify(inputs > 0, "the search field at least");
    }

    // The title starts after the traffic lights (the toolbar's contentStart, the inset every app's leading items use), with and
    // without the sidebar toggle in front of it; with no toggle it once started at the toolbar's left edge, under the lights.
    function test_theTitleStartsAfterTheLights() {
        verify(!soloViewer.hasSidebar, "the solo window has no sidebar toggle");
        for (const v of [viewer, soloViewer]) {
            const toolbar = findIn(v.contentItem, it => it.contentStart !== undefined && it.controls !== undefined);
            verify(toolbar !== null, "the unified toolbar");
            const title = textOf(v.contentItem, v.title);
            verify(title !== null, "the title text of " + v.title);
            verify(toolbar.contentStart > 0, "the lights reserve room");
            const x = title.mapToItem(toolbar, 0, 0).x;
            verify(x >= toolbar.contentStart, v.title + ": title x " + x + " is under the lights (contentStart " + toolbar.contentStart + ")");
            verify(x + title.width <= v.width, "title stays in the window");
        }
    }

    function test_toolbarRightIsLaidOut() {
        const tools = findChild(viewer.contentItem, "toolsRow");
        verify(tools !== null);
        verify(tools.width > 0, "tools width " + tools.width);
        verify(tools.x + tools.width <= viewer.width);
        // The gaps of every window's toolbar (UnifiedToolbar; audit of January 2027, VQ-012: 12 here alone).
        compare(tools.spacing, Tokens.windowItemsGap);
        compare(viewer.width - tools.x - tools.width, Tokens.windowItemsInset);
        wait(300);
        const img = grabImage(viewer.contentItem);
        // A capture for the visual review where the dev tree has its .dev/ (a fresh checkout has none, and the capture is not
        // what this test checks).
        try {
            img.save(Qt.resolvedUrl("../../.dev/b2-viewer.png").toString().replace("file://", ""));
        } catch (e) {
            console.log("b2-viewer.png not saved: " + e);
        }
    }

    function findIn(item, test) {
        const stack = [item];
        while (stack.length > 0) {
            const it = stack.shift();
            if (test(it))
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    // The window's structure as every app's: the sidebar edge to edge in Mist (cahier des charges § 6.3, docs/design-system.md
    // section 12.9; ADR-0068 lot 4), from the window's left, top and bottom edges to the view, with no corner of its own (the
    // window's corners clip it); the view runs straight on from its right edge.
    function test_theSidebarRunsEdgeToEdge() {
        viewer.sidebarOpen = true;
        wait(50);
        const fill = findIn(viewer.contentItem, it => String(it).indexOf("SidebarPanel") === 0 && it.visible
                            && Qt.colorEqual(it.color, Appearance.colors.sidebarFill) && it.width === Tokens.previewSidebarWidth);
        verify(fill !== null, "the sidebar, the whole of the sidebar's slot");
        const at = fill.mapToItem(viewer.contentItem, 0, 0);
        compare(at.x, 0, "from the window's left edge");
        compare(at.y, 0, "from the window's top edge");
        compare(at.y + fill.height, viewer.contentItem.height, "to the window's bottom edge");
        compare(fill.radius, 0, "no corner of its own");
        const mist = findIn(fill, it => it.objectName === "sidebarMist");
        verify(mist !== null && mist.mistClass === "sidebar", "the Mist of the sidebar class");
        verify(findIn(fill, it => it.objectName === "sidebarEdge" && it.visible) !== null, "the matt edge on the view's side");
        viewer.sidebarOpen = false;
    }

    // The lights sit in the corner of a shown sidebar's panel and the toolbar starts to its right; hidden, the lights move into the
    // toolbar (as Files).
    function test_lightsFollowTheSidebar() {
        const bars = [];
        const stack = [viewer.contentItem];
        while (stack.length > 0) {
            const it = stack.pop();
            if (it.contentStart !== undefined && it.controls !== undefined)
                bars.push(it);
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        compare(bars.length, 2, "the capsule's toolbar over the sidebar and the one over the view");
        const sideBar = bars.find(b => b.objectName === "sidebarToolbar");
        const mainBar = bars.find(b => b !== sideBar);
        viewer.sidebarOpen = true;
        wait(50);
        verify(sideBar.visible && sideBar.holdsControls, "the capsule is over the sidebar");
        verify(!mainBar.holdsControls, "none in the toolbar over the view");
        compare(sideBar.width, Tokens.previewSidebarWidth);
        compare(mainBar.x, Tokens.previewSidebarWidth, "the toolbar starts at the sidebar's right edge");
        compare(mainBar.x + mainBar.width, viewer.contentItem.width, "and runs to the window's right edge");
        viewer.sidebarOpen = false;
        wait(50);
        verify(!sideBar.visible, "no sidebar toolbar once the sidebar is hidden");
        verify(mainBar.holdsControls, "the capsule moved into the toolbar");
        compare(mainBar.x, 0);
        compare(mainBar.width, viewer.contentItem.width);
    }

    // The page plate (gs-092-232 at 1.0585 px/pt): a 164-pt plate in the 196-pt panel (16 pt from its edges), the page
    // 152 wide with 6 pt around it, the number in an 18-pt strip.
    function test_thePagePlateTokens() {
        const panel = Tokens.previewSidebarWidth - Tokens.windowSidebarPanelInset;
        const plate = panel - 4 * Tokens.spacingSm;
        compare(plate, 164);
        compare(Tokens.previewThumbnailWidth, plate - 2 * Tokens.previewPlatePad, "the page fills the plate less its padding");
        compare(Tokens.previewPlateCaption, 19);
        compare(Tokens.previewPlateRadius, Tokens.radiusHighlight, "the row role: a selected page");
    }

    // The toolbar's items never overlap at the minimum width, with the sidebar open or not, for both tool sets (a folder of images
    // and a PDF): a window too narrow for the sidebar plus the toolbar collapses the sidebar by itself, and shows it again when
    // it widens, if the user had it open.
    function test_narrowWindowCollapsesTheSidebar() {
        for (const v of [viewer, pdfViewer]) {
            v.sidebarOpen = true;
            v.width = v.minimumWidth;
            wait(300);
            verify(v.hasSidebar, v.title + ": has a sidebar");
            verify(v.sidebarOpen, v.title + ": the user's choice stays");
            verify(!v.showSidebar, v.title + ": collapsed at the minimum width (need " + v.toolbarNeed + ")");
            const toolbar = findIn(v.contentItem, it => it.contentStart !== undefined && it.controls !== undefined && it.objectName === "");
            const tools = findChild(v.contentItem, "toolsRow");
            const toggle = findIn(toolbar, it => it.accessibleName === "Thumbnails");
            verify(toggle !== null);
            const toggleRight = toggle.mapToItem(toolbar, toggle.width, 0).x;
            verify(tools.x >= toggleRight, v.title + ": the tools (x " + tools.x + ") clear the toggle (right " + toggleRight + ")");
            verify(tools.x + tools.width <= toolbar.width, v.title + ": the tools stay in the toolbar");
            // The toggle is off below the threshold (a client cannot resize its own window on Wayland) and on above it.
            verify(!toggle.enabled, v.title + ": the toggle is disabled in a window too narrow for the sidebar");
            verify(toggle.tooltip.indexOf("wider") >= 0, v.title + ": its tooltip says why: " + toggle.tooltip);
            const was = v.width;
            v.toggleSidebar();
            compare(v.sidebarOpen, true, v.title + ": the toggle changes nothing when it is off");
            compare(v.width, was, v.title + ": and never resizes the window");
            v.width = 900;
            wait(300);
            verify(v.showSidebar, v.title + ": the sidebar comes back when the window widens");
            const sideBar = findIn(v.contentItem, it => it.objectName === "sidebarToolbar");
            const toolbar2 = findIn(v.contentItem, it => it.contentStart !== undefined && it.controls !== undefined && it.objectName === "");
            const toggle2 = findIn(toolbar2, it => it.accessibleName === "Thumbnails");
            const tools2 = findChild(v.contentItem, "toolsRow");
            verify(tools2.x >= toggle2.mapToItem(toolbar2, toggle2.width, 0).x, v.title + ": clear with the sidebar shown");
            verify(toggle2.enabled, v.title + ": the toggle is enabled in a window wide enough");
            verify(toolbar2.x >= sideBar.width, v.title + ": the toolbar starts after the sidebar");
            v.sidebarOpen = false;
        }
    }

    // UI audit 2026-11-05: opening the search keeps the thumbnails where the field's least width fits (U34: the shared
    // SearchField, the count kept); the tools still clear the toggle.
    function test_searchKeepsTheThumbnails() {
        const v = pdfViewer;
        v.sidebarOpen = true;
        v.width = Math.ceil(Tokens.previewSidebarWidth + v.toolbarNeed + Tokens.previewSearchMinWidth - Tokens.toolbarCapsule);
        wait(300);
        verify(v.showSidebar, "the sidebar fits");
        v.openSearch();
        wait(100);
        verify(v.searchOpen);
        verify(v.showSidebar, "still shown with the search open");
        const field = findIn(v.contentItem, it => it.cleared !== undefined && it.toolbar === true);
        verify(field !== null && field.visible, "the shared search field");
        verify(field.width >= Tokens.previewSearchMinWidth && field.width <= Tokens.previewSearchWidth, "its width " + field.width);
        const tools = findChild(v.contentItem, "toolsRow");
        const toolbar = findIn(v.contentItem, it => it.contentStart !== undefined && it.controls !== undefined && it.objectName === "");
        const toggle = findIn(toolbar, it => it.accessibleName === "Thumbnails");
        verify(tools.x >= toggle.mapToItem(toolbar, toggle.width, 0).x, "the tools clear the toggle");
        verify(tools.x + tools.width <= toolbar.width, "and stay in the toolbar");
        v.closeSearch();
        v.sidebarOpen = false;
    }

    // Preview never writes its own window's width (on Wayland the compositor keeps the size, so the layout would be wrong).
    function test_neverWritesItsOwnWidth() {
        for (const file of ["../../apps/preview/qml/Viewer.qml", "../../apps/preview/qml/Content.qml", "../../apps/preview/qml/Thumbnails.qml"]) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(file), false);
            xhr.send();
            const lines = xhr.responseText.split("\n").filter(l => !/^\s*\/\//.test(l));
            for (const l of lines)
                verify(!/\b(viewerWin|Window\.window)\.(width|height)\s*=[^=]/.test(l), file + ": " + l);
        }
    }

    // The selection of a page or a file plate: the selection colour with its text (white on the deeper fill, ADR-0024), as the Settings
    // sidebar pill and the Files icon selection; never the accent with the accent's dark ink.
    // Since the UI audit of 2026-12-12, K1, both plates are the one sidebar row (SidebarRow): the selection colour and its text
    // while the window is key, the inactive selection while it is not.
    function test_thePlateUsesTheSelectionPair() {
        for (const file of ["../../apps/preview/qml/Thumbnails.qml", "../../apps/preview/qml/Viewer.qml"]) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(file), false);
            xhr.send();
            const text = xhr.responseText;
            verify(/SidebarRow \{\s*id: plate/.test(text), file + ": the one sidebar row's plate");
            verify(text.indexOf("Appearance.colors.accentText") < 0, file + ": no accent text");
        }
        const row = Qt.resolvedUrl("../../ui/Grassfield/Ui/SidebarRow.qml");
        const x = new XMLHttpRequest();
        x.open("GET", row, false);
        x.send();
        verify(x.responseText.indexOf("Appearance.colors.selection : Appearance.colors.inactiveSelection") > 0, "the selection colour, the inactive selection when not key");
        verify(x.responseText.indexOf("Appearance.colors.selectionText") > 0, "the selection text");
        for (const dark of [false, true]) {
            const c = dark ? Appearance.accentedDark : Appearance.accentedLight;
            function lum(hex) {
                const ch = [1, 3, 5].map(i => {
                    const v = parseInt(hex.substr(i, 2), 16) / 255;
                    return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
                });
                return 0.2126 * ch[0] + 0.7152 * ch[1] + 0.0722 * ch[2];
            }
            const l1 = lum(c.selection), l2 = lum(c.selectionText);
            const ratio = (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
            verify(ratio >= 4.5, (dark ? "dark" : "light") + " selection pair " + c.selection + " / " + c.selectionText + ": " + ratio);
        }
    }

    // The sidebar's ground is the sidebar class of the Mist over the window's paper (docs/design-system.md sections 2.2, 4.3 and
    // 12.1: sidebarFill, "a step of Mist"): the Mist tint at mist.classSidebar* over windowBackground lands within two levels of
    // sidebarFill on every channel, in both appearances. The rows keep the inset of before from the window's edges
    // (window.sidebarPanelInset); the floating panel's corner, rim and shadow went with it in lot 4 of ADR-0068.
    function test_theSidebarIsAStepOfMist() {
        compare(Tokens.windowSidebarPanelInset, 8);
        verify(Tokens.windowSidebarPanelRadius === undefined && Tokens.windowSidebarPanelShadowBlur === undefined
               && Tokens.windowSidebarPanelRimWidth === undefined, "the floating panel's tokens are retired");
        const light = Tokens.colorLight, dark = Tokens.colorDark;
        // The panel is a step of Mist under the window paper in both appearances (palette v2: cahier R-5.5.2,
        // docs/design-system.md § 2.2; before, 6 levels of a warm grey).
        compare(light.windowBackground, "#FBFCFA");
        compare(light.sidebarFill, "#EEF3ED");
        compare(dark.windowBackground, "#1F2722");
        compare(dark.sidebarFill, "#1A221E");
        const channels = hex => [1, 3, 5].map(i => parseInt(hex.substring(i, i + 2), 16));
        for (const [palette, tint, alpha] of [[light, Tokens.mistTintLight, Tokens.mistClassSidebarLight], [dark, Tokens.mistTintDark, Tokens.mistClassSidebarDark]]) {
            const t = channels(tint), w = channels(palette.windowBackground), f = channels(palette.sidebarFill);
            for (let i = 0; i < 3; i++)
                verify(Math.abs(t[i] * alpha + w[i] * (1 - alpha) - f[i]) <= 2, palette.sidebarFill + " channel " + i);
        }
        function luminance(hex) {
            const c = [1, 3, 5].map(i => parseInt(hex.substring(i, i + 2), 16) / 255).map(v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4));
            return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
        }
        verify(luminance(light.sidebarFill) < luminance(light.windowBackground), "light panel: under the window");
        verify(luminance(dark.sidebarFill) < luminance(dark.windowBackground), "dark panel: under the window");
    }

    function test_theToolbarGroupsAreTheSharedCapsules() {
        const groups = [];
        const stack = [viewer.contentItem];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.fillOpacity !== undefined && it.hairline !== undefined && it.visible && it.height === Tokens.toolbarCapsule)
                groups.push(it);
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        verify(groups.length >= 3, "the toolbar's groups: " + groups.length);
        for (const g of groups) {
            const button = findIn(g, it => it !== g && it.buttonSize !== undefined && it.visible);
            if (button) {
                compare(button.buttonSize, Tokens.toolbarGroupButton, "a group button is as tall as its group");
                compare(button.width, Tokens.toolbarGroupButtonWidth);
                compare(button.plateInset, Tokens.toolbarButtonInset, "its plate nested in the group");
            }
        }
    }

    function test_theToolbarRuleShowsOnceScrolled() {
        const rule = findIn(viewer.contentItem, it => it.objectName === "toolbarRule");
        verify(rule !== null);
        compare(rule.height, Tokens.appsBorderWidth);
        verify(viewer.view !== null && viewer.view.scrolled !== undefined, "the view says whether it has scrolled");
        tryVerify(() => rule.visible === (viewer.view.scrolled === true), 1000, "the rule follows the view");
    }
}
