pragma ComponentBehavior: Bound
import qs.platform
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui
import "Menus.js" as Logic
import "../platform/MenuBridge.js" as Bridge

// The menus of the application Search opened over, as results (Menus.js; ADR-0067 D-6, ADR-0094 D-14; docs/specs/command-palette.md, lane M). They are the menus
// the menu bar shows (MenuBridge), read from what it holds. A label can name a document: it is on its row and nowhere else, not in what Search remembers of the
// choices, not in the journal, not in a request to a model but Say's, to the one of this computer (docs/specs/say.md section 5).
Scope {
    id: root

    // Search is open, and shows commands.
    required property bool on
    // The window Search opened over (its address), "" for none.
    required property string window
    // The menus changed: the rows are made again.
    signal changed

    readonly property bool here: on && window !== "" && MenuBridge.itemsWindow === window
    readonly property var commands: here ? Logic.commands(MenuBridge.items) : []
    readonly property var entry: here ? Apps.lookup(MenuBridge.windowAppId) : null
    // The application's name, "" when it is not known.
    readonly property string app: here && MenuBridge.windowAppId !== "" ? Apps.nameFor(MenuBridge.windowAppId) : ""
    readonly property string title: app !== "" ? root.words.group.arg(app) : root.words.menus
    readonly property var words: ({
            group: qsTr("In %1", "the results' group of an application's menu commands; %1 is its name"),
            menus: qsTr("Menus"), on: qsTr("On"), off: qsTranslate("Menus", "Off"),
            gone: qsTr("This command is no longer in the menus")
        })
    // The titles already asked since Search opened.
    property var asked: []

    onHereChanged: root.asked = []
    onCommandsChanged: root.changed()

    // The rows for what is typed. The first words also ask the application for the menus it fills when they open, as opening them does.
    function rows(query: string): var {
        if (!root.here || query.trim().length < 2)
            return [];
        for (const id of Logic.unfilled(MenuBridge.items, root.asked)) {
            root.asked.push(id);
            MenuBridge.aboutToShow(id);
        }
        return Logic.match(root.commands, query).map(c => root.row(c));
    }

    // Its place in full, its shortcut and its state in words.
    function row(c: var): var {
        const shortcut = MenuShortcut.label(Bridge.shortcutText(c.shortcut), Appearance.shortcutStyle);
        const state = c.on === null ? "" : c.on ? root.words.on : root.words.off;
        return {kind: "menu", score: c.score, key: "menu:" + Logic.key(c), title: c.label, subtitle: [c.path.join(" › "), shortcut, state].filter(t => t !== "").join(" · "),
            iconSource: "", appIcon: root.entry ? root.entry.icon : MenuBridge.windowAppId, appName: root.app, menu: Logic.key(c)};
    }

    // Chooses the command `wanted` (Menus.js `key`), once its window has the keyboard back (MenuBridge.activate): "" when it is done, else why not.
    function choose(wanted: string): string {
        const c = root.here && !SessionState.refuses("search") ? Logic.still(MenuBridge.items, wanted) : null;
        if (c === null)
            return root.words.gone;
        MenuBridge.activate(c.id, true);
        return "";
    }
}
