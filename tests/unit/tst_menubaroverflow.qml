import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/menubar/StatusLogic.js" as Logic
import "../../shell/platform/MenuBridge.js" as Bridge

// The menu bar's overflow title (UI audit 2026-12-09 § 10.2; R-8.5, R-8.3): when an app's own menus do not fit, the trailing
// ones go into one « » » menu that holds them as submenus, and that title takes their place in the keyboard cycle. Measured
// with the bar's own font, on long titles (French, lengthened by half as the audit's pseudo-language) at 1366 px.
TestCase {
    name: "MenuBarOverflow"

    TextMetrics {
        id: metrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyMenuSize
        font.weight: Tokens.typographyMenuWeight
    }

    // A bar title's width: its text and the title padding on both sides (BarButton).
    function titleWidth(text) {
        metrics.text = text;
        return metrics.advanceWidth + 2 * Tokens.menubarItemPadding;
    }

    // The audit's pseudo-language: about half again as long, with accents.
    function lengthened(text) {
        return "⟦" + text + " " + "ẍ".repeat(Math.ceil(text.length / 2)) + "⟧";
    }

    // The room MenuBar.titlesRoom leaves at 1366 px for the app name and its menus: the insets, the Grassfield mark, the
    // Window title and the status items that never give way (network, sound, battery, Quick Settings and a short clock).
    function roomAt(width) {
        const status = 4 * (Tokens.menubarIconSize + 2 * Tokens.menubarStatusItemPadding);
        metrics.text = "00:00";
        const clock = metrics.advanceWidth + 2 * Tokens.menubarItemPadding;
        const mark = Tokens.menubarIconSize + 2 * Tokens.menubarItemPadding;
        return width - (Tokens.menubarInsetLeft - Tokens.menubarItemPadding) - (Tokens.menubarInsetRight - Tokens.menubarItemPadding)
            - mark - titleWidth(lengthened("Fenêtre")) - 4 * Tokens.menubarItemPadding - status - clock;
    }

    readonly property var kdeTitles: ["Fichier", "Édition", "Affichage", "Aller", "Outils", "Signets", "Configuration", "Aide"]

    function test_allTitlesFitWithRoom() {
        const widths = kdeTitles.map(t => titleWidth(t));
        const layout = Logic.menusShown(roomAt(1920) - titleWidth("Dolphin"), widths, titleWidth("»"));
        compare(layout.shown, kdeTitles.length);
        verify(!layout.overflow, "no overflow title when every menu fits");
    }

    function test_longTitlesAt1366GoIntoTheOverflow() {
        const titles = kdeTitles.map(t => lengthened(t));
        const widths = titles.map(t => titleWidth(t));
        const overflowWidth = titleWidth("»");
        const name = titleWidth(lengthened("Gestionnaire de fichiers"));
        const room = roomAt(1366);
        verify(room > name + overflowWidth, "the name and the overflow title fit at 1366 px");
        const layout = Logic.menusShown(room - name, widths, overflowWidth);
        verify(layout.overflow, "the trailing menus go into the overflow menu");
        verify(layout.shown > 0 && layout.shown < titles.length, "some titles show, the rest are held: " + layout.shown);
        let used = name + overflowWidth;
        for (let i = 0; i < layout.shown; i++)
            used += widths[i];
        verify(used <= room, "the shown titles and the overflow title end before the status items: " + used + " <= " + room);
        verify(used + widths[layout.shown] > room, "one more title would not fit");
        // Help, the app's last menu, is held by the overflow menu: never lost.
        const hidden = titles.slice(layout.shown).map((t, i) => ({dbusId: 100 + layout.shown + i, title: t, enabled: true}));
        compare(hidden[hidden.length - 1].title, lengthened("Aide"));
        const model = Bridge.overflowModel(hidden, id => [{id: "bridge", dbusId: id * 10, text: "À propos", enabled: true}]);
        compare(model.length, hidden.length);
        compare(model[model.length - 1].text, lengthened("Aide"));
        verify(model.every(row => row.enabled && row.submenu.length === 1), "each held title is a row with its menu as a submenu");
    }

    function test_nameKeepsRoomForTheOverflowTitle() {
        // No room past the overflow title: every menu is held, the title still shows (the name elides first, MenuBar.appTitleMax).
        const layout = Logic.menusShown(titleWidth("»"), [titleWidth("Fichier"), titleWidth("Aide")], titleWidth("»"));
        compare(layout.shown, 0);
        verify(layout.overflow);
        compare(Logic.menusShown(0, [], titleWidth("»")).overflow, false, "an app without menus has no overflow title");
    }

    function test_overflowModelRows() {
        const menus = [{dbusId: 7, title: "Outils", enabled: true}, {dbusId: 8, title: "Signets", enabled: true}, {dbusId: 9, title: "Aide", enabled: false}, {dbusId: 10, title: "", enabled: true}];
        const filled = {7: [{id: "bridge", dbusId: 70, text: "Terminal", enabled: true}], 8: []};
        const model = Bridge.overflowModel(menus, id => filled[id] || []);
        compare(model.length, 3, "a title without a label is left out");
        compare(model[0].text, "Outils");
        compare(model[0].dbusId, 7);
        compare(model[0].submenu[0].dbusId, 70);
        verify(!model[1].enabled && model[1].submenu === undefined, "a menu not filled yet is a disabled row until its items come");
        verify(!model[2].enabled && model[2].submenu === undefined, "a disabled title stays disabled");
        compare(Bridge.overflowModel(null, null).length, 0);
    }

    // Help is the last title of a bar: an app without a Window menu of its own gets Grassfield's before its Help (VQ-090).
    function test_windowComesBeforeHelp() {
        verify(Logic.helpIsLast(kdeTitles, "Aide"));
        verify(Logic.helpIsLast(["File", "Help "], "Aide"), "in the app's own language, whatever the session's");
        verify(!Logic.helpIsLast(["Aide", "Extensions"], "Aide"), "only when it ends the menus");
        verify(!Logic.helpIsLast([], "Aide") && !Logic.helpIsLast(undefined, "") && !Logic.helpIsLast([""], ""));
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/menubar/MenuBar.qml"), false);
        xhr.send();
        const bar = xhr.responseText;
        verify(bar.indexOf("model: win.helpApart ? win.bridgeMenus.slice(0, -1) : win.bridgeMenus") < bar.indexOf('objectName: "menubar-window"'));
        verify(bar.indexOf("model: win.helpApart ? win.bridgeMenus.slice(-1) : []") > bar.indexOf('objectName: "menubar-window"'), "Window, then Help");
        // The keyboard walks them in that order, and Help keeps its place among the app's menus (the last).
        const cycle = Logic.cycleTitles([{name: "menubar-app", visible: true}, {name: "menubar-bridge:Fichier", visible: true}, {name: "menubar-overflow", visible: false},
            {name: "menubar-window", visible: true}, {name: "menubar-bridge:Aide", visible: true}]);
        compare(cycle.map(t => t.kind), ["app", "bridge", "window", "bridge"]);
        compare(cycle[3].bridge, 1);
    }

    function test_overflowIsInTheKeyboardCycle() {
        const bar = [{name: "menubar-system", visible: true}, {name: "menubar-app", visible: true},
            {name: "menubar-bridge:Fichier", visible: true, enabled: true}, {name: "menubar-bridge:Édition", visible: true, enabled: false},
            {name: "menubar-bridge:Affichage", visible: true, enabled: true}, {name: "menubar-bridge:Aide", visible: false, enabled: true},
            {name: "menubar-overflow", visible: true, enabled: true}, {name: "menubar-file", visible: false}, {name: "menubar-window", visible: true},
            {name: "", visible: true}];
        const cycle = Logic.cycleTitles(bar);
        compare(cycle.map(t => t.kind), ["system", "app", "bridge", "bridge", "overflow", "window"]);
        compare(cycle[2].bridge, 0);
        compare(cycle[3].bridge, 2, "a disabled title is skipped but keeps its place among the app's menus");
        compare(cycle[4].at, 6);
        compare(cycle[4].bridge, -1);
        // A hidden title is never in the cycle by itself: the overflow title reaches it.
        verify(!cycle.some(t => t.at === 5));
        // An overflow menu with nothing enabled is skipped like a disabled title.
        bar[6].enabled = false;
        verify(!Logic.cycleTitles(bar).some(t => t.kind === "overflow"));
    }
}
