import QtQuick
import QtTest
import Grassfield.Ui

// The one sidebar row (Grassfield.Ui's SidebarRow; docs/design-system.md section 12.9; cahier des charges R-4.1.8; UI audit of
// 2026-12-12, K1: five apps drew five selection rules, three row heights): the selected row takes the accent while the window
// is key and the inactive selection while it is not, with the focus or without it; the hover ink under the pointer, at once and
// fading out (Q-46); radius.highlight; sidebar.rowHeight; the keyboard's focus ring outside the row for the keyboard only; what
// is drawn on it takes the selection's text colour on the accent. Its adopters are read as source.
TestCase {
    id: tc
    name: "SidebarRow"
    width: 300
    height: 200
    visible: true
    when: windowShown

    SidebarRow {
        id: row
        x: 20
        y: 20
        width: 200
    }

    function init() {
        row.selected = false;
        row.hovered = false;
        row.keyboardFocus = false;
        row.keyLook = Qt.binding(() => Appearance.looksKey(row.Window.window, row.Window.active));
        Appearance.reduceMotion = true;
        Appearance.dark = false;
    }

    function cleanup() {
        Appearance.reduceMotion = false;
        Appearance.dark = false;
    }

    function ring() {
        for (let i = 0; i < row.children.length; i++) {
            if (row.children[i].shapeRadius !== undefined)
                return row.children[i];
        }
        return null;
    }

    function test_theForm() {
        compare(row.height, Tokens.sidebarRowHeight, "the one row height");
        compare(Tokens.sidebarRowHeight, 32);
        compare(row.radius, Tokens.radiusHighlight, "the row role's corner");
        compare(Tokens.settingsSidebarItemHeight, Tokens.sidebarRowHeight, "Settings' rows");
        compare(Tokens.filesSidebarItemHeight, Tokens.sidebarRowHeight, "Files' rows");
        compare(Tokens.storeSidebarRowHeight, Tokens.sidebarRowHeight, "the Store's rows (40 before)");
        verify(Tokens.sidebarRowHeight >= Tokens.densityMinHit, "a target of at least density.minHit (R-5.4.3)");
        tryVerify(() => row.color.a === 0, 1000, "nothing at rest (once a fade out has ended)");
    }

    function test_activeWindow() {
        row.keyLook = true;
        row.selected = true;
        verify(Qt.colorEqual(row.color, Appearance.colors.selection), "the accent while the window is key");
        verify(row.accented);
        verify(Qt.colorEqual(row.textColor, Appearance.colors.selectionText), "the selection's text on it");
        verify(Qt.colorEqual(row.symbolColor, Appearance.colors.selectionText));
        Appearance.dark = true;
        verify(Qt.colorEqual(row.color, Appearance.colors.selection), "and in the dark appearance");
    }

    function test_inactiveWindow() {
        row.keyLook = false;
        row.selected = true;
        verify(Qt.colorEqual(row.color, Appearance.colors.inactiveSelection), "the inactive selection while it is not");
        verify(!row.accented);
        verify(Qt.colorEqual(row.textColor, Appearance.colors.text), "the window's text on the light neutral");
        verify(Qt.colorEqual(row.symbolColor, Appearance.windowSecondary), "the symbol in the secondary ink");
        Appearance.heldKeyWindow = tc.Window.window;
        row.keyLook = Qt.binding(() => Appearance.looksKey(row.Window.window, false));
        verify(Qt.colorEqual(row.color, Appearance.colors.selection), "a window held key by a shell menu keeps the accent");
        Appearance.heldKeyWindow = null;
    }

    function test_hoverIsNotTheSelection() {
        row.keyLook = true;
        row.hovered = true;
        verify(Qt.colorEqual(row.color, Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)), "the hover ink");
        verify(!Qt.colorEqual(row.color, Appearance.colors.selection));
        row.selected = true;
        verify(Qt.colorEqual(row.color, Appearance.colors.selection), "the selection wins over the hover");
    }

    function test_keyboard() {
        const r = ring();
        verify(r !== null, "the focus ring");
        verify(!r.visible, "none for the pointer");
        row.selected = true;
        verify(!r.visible, "a selection alone has no ring");
        row.keyboardFocus = true;
        verify(r.visible, "the keyboard's ring");
        compare(r.shapeRadius, row.radius, "concentric with the row");
        compare(r.anchors.margins, -(Tokens.controlFocusOutline + Tokens.controlFocusGap), "outside the row");
    }

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    // One inset for every app's sidebar: the gutter, then sidebar.inset (audit of January 2027, VQ-013: the rows stood 18, 16 and 10 px
    // from the window's edge, so they moved from one app to the next).
    function test_oneInset_data() {
        return [
            {tag: "Settings", path: "apps/settings/qml/Main.qml", inset: "settingsSidebarInset"},
            {tag: "Files", path: "apps/files/qml/Sidebar.qml", inset: "filesSidebarInset"},
            {tag: "the Store", path: "apps/store/qml/Sidebar.qml", inset: "storeSidebarInset"},
            {tag: "the Viewer", path: "apps/preview/qml/Viewer.qml", inset: "sidebarInset"},
            {tag: "Passwords", path: "apps/passwords/qml/Main.qml", inset: "sidebarInset"},
            {tag: "Messages", path: "apps/messages/qml/Main.qml", inset: "sidebarInset"}
        ];
    }

    function test_oneInset(data) {
        compare(Tokens[data.inset], Tokens.sidebarInset);
        const text = source(data.path);
        verify(text.indexOf("Tokens.windowSidebarPanelInset + Tokens." + data.inset) >= 0, data.path + ": the gutter and the one inset");
        verify(text.indexOf("Tokens.windowSidebarPanelInset + Tokens.spacingSm") < 0, data.path + ": no inset of its own");
    }

    // The apps' sidebars and lists draw it: no selection rule of their own (the focus-only accent, a neutral of their own, the
    // unemphasized grey).
    function test_theSidebarsAndListsDrawIt_data() {
        return [
            {tag: "Settings' sidebar", path: "apps/settings/qml/Main.qml"},
            {tag: "Files' sidebar", path: "apps/files/qml/Sidebar.qml"},
            {tag: "the Store's sidebar", path: "apps/store/qml/Sidebar.qml"},
            {tag: "Preview's thumbnails", path: "apps/preview/qml/Thumbnails.qml"},
            {tag: "the Viewer's files", path: "apps/preview/qml/Viewer.qml"},
            {tag: "Activity's resources", path: "apps/activity/qml/PerformanceView.qml"},
            {tag: "Files' list", path: "apps/files/qml/FileList.qml"},
            {tag: "Activity's processes", path: "apps/activity/qml/ProcessList.qml"},
            {tag: "the input sources", path: "apps/settings/qml/InputSourcesSheet.qml"},
            {tag: "the layout picker", path: "apps/settings/qml/LayoutPickerSheet.qml"},
            {tag: "the printer picker", path: "apps/settings/qml/AddPrinterSheet.qml"},
            {tag: "the app picker", path: "apps/settings/qml/AppPickerSheet.qml"}
        ];
    }

    function test_theSidebarsAndListsDrawIt(data) {
        const text = source(data.path);
        verify(/\bSidebarRow \{/.test(text), data.path + ": the one row");
        verify(text.indexOf("unemphasizedSelection") < 0, data.path + ": no unemphasized grey");
        verify(text.indexOf("SidebarSelectionOpacity") < 0, data.path + ": no neutral of its own");
        verify(!/activeFocus \? Appearance\.colors\.selection/.test(text), data.path + ": the accent is not the focus's alone");
    }
}
