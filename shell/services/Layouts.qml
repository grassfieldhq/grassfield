pragma Singleton
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.lib
import qs.platform
import "../lib/layouts"
import "../lib/WindowLayouts.js" as WindowLayouts
import "../lib/WindowSets.js" as WindowSets

// The window layouts as the surfaces offer them (docs/specs/tiling.md TL36-TL38; ADR-0079 sections 2.1 to 2.3): the person's own
// (Settings.windowLayouts) before the built-in ones of the output's class (LayoutCatalogue), and the active layout of each
// desktop, the one Shift shows during a move and Super+Ctrl+O arranges the windows in. The desktop's own choice wins, else its
// display's (by the display's identity, ADR-0044), else the first built-in layout of the output's class; a desktop's choice goes
// with the desktop, as its name does (ADR-0070).
Singleton {
    id: root

    readonly property LayoutCatalogue catalogue: LayoutCatalogue {}

    // Whether the compositor plugin takes the person's layouts (tiling-custom-layouts): without it only the built-in ones are offered and
    // the editor does not open.
    readonly property bool canEdit: Compositor.canCustomLayouts
    // The person's layouts, zones in twelfths as every glyph takes them: [{id, name, zones}].
    readonly property var own: root.canEdit ? Settings.windowLayouts.map(l => ({id: l.id, name: l.name, zones: WindowLayouts.twelfths(l.zones)})) : []

    // The active layouts: {displays: {identity: id}, desktops: {workspace id: id}}. A layout that no longer exists reads as no choice.
    // `chosen` is what is kept, the person's own layouts included while the plugin that takes them is not there (activeOn passes over
    // those); every write starts from it.
    readonly property var chosen: root.activeAmong(id => Settings.windowLayouts.some(l => l.id === id))
    readonly property var active: root.activeAmong(id => root.own.some(l => l.id === id))

    function activeAmong(mine: var): var {
        return WindowLayouts.activeFromStored(Settings.activeLayoutsDisplays, Settings.activeLayoutsDesktops, id => typeof id === "string" && (root.builtIn(id) !== null || mine(id)));
    }

    // The active layout was changed from the keys: shell.qml says it on the OSD's card.
    signal announced(string screenName, string name)
    // The Layout Editor was asked for, on `screenName`, showing layout `id` ("" for the first one): shell.qml opens it.
    signal editorRequested(string screenName, string id)

    function builtIn(id: string): var {
        return Object.prototype.hasOwnProperty.call(root.catalogue.zones, id) ? {id: id, name: root.catalogue.names[id], zones: root.catalogue.zones[id]} : null;
    }

    // The layout `id` ({id, name, zones in twelfths}), null for none of that id.
    function layoutOf(id: string): var {
        return root.own.find(l => l.id === id) ?? root.builtIn(id);
    }

    function nameOf(id: string): string {
        const layout = root.layoutOf(id);
        return layout ? layout.name : "";
    }

    // The layouts of an output, the person's first: [{id, name, zones}].
    function layoutsOn(screenName: string): var {
        return root.own.concat((root.catalogue.classes[Compositor.outputClassOf(screenName)] || []).map(id => root.builtIn(id)));
    }

    // The identity of the display an output is (MainDisplay's, ADR-0044), "" while Hyprland has not described it.
    function identityOf(screenName: string): string {
        return MainDisplay.described ? DisplayRole.keyOf(MainDisplay.displays, screenName) : "";
    }

    // The active layout of desktop `workspaceId` on the output `screenName` ("" when the output is not there).
    function activeOn(screenName: string, workspaceId: int): string {
        const builtIns = root.catalogue.classes[Compositor.outputClassOf(screenName)] || [];
        return WindowLayouts.activeFor(root.active, workspaceId, root.identityOf(screenName), builtIns.length > 0 ? builtIns[0] : "");
    }

    // The desktop the output shows (0: none). Reactive on Compositor.topologyRevision.
    function desktopOf(screenName: string): int {
        const desktop = Compositor.shownDesktopOn(screenName, Compositor.topologyRevision);
        return desktop ? desktop.id : 0;
    }

    // Layout `id` becomes the desktop's own.
    function choose(workspaceId: int, id: string): void {
        if (workspaceId <= 0 || !root.layoutOf(id))
            return;
        const desktops = Object.assign({}, root.chosen.desktops);
        desktops[String(workspaceId)] = id;
        root.storeDesktops(desktops);
    }

    // Layout `id` becomes the display's: every desktop it has now follows it (their own choices go).
    function chooseForDisplay(screenName: string, id: string): void {
        const identity = root.identityOf(screenName);
        if (identity === "" || !root.layoutOf(id))
            return;
        const desktops = Object.assign({}, root.chosen.desktops);
        for (const d of Compositor.desktopsOn(screenName, Compositor.topologyRevision))
            delete desktops[String(d.id)];
        const displays = Object.assign({}, root.chosen.displays);
        displays[identity] = id;
        if (JSON.stringify(displays) !== JSON.stringify(root.chosen.displays))
            Settings.setActiveLayoutsDisplays(displays);
        root.storeDesktops(desktops);
    }

    // The next layout (`back`: the one before) becomes the active one of the desktop the output shows; "" when there is none, or no
    // plugin to arrange windows in it.
    function cycle(screenName: string, back: bool): string {
        if (!Compositor.canLayouts)
            return "";
        const desktop = root.desktopOf(screenName);
        const id = desktop > 0 ? WindowLayouts.cycled(root.layoutsOn(screenName).map(l => l.id), root.activeOn(screenName, desktop), back) : "";
        if (id !== "") {
            root.choose(desktop, id);
            root.announced(screenName, root.nameOf(id));
        }
        return id;
    }

    // What the layout menu and the Window menu show for desktop `workspaceId` of the output (AppMenuModel, ctx.layouts).
    function menuOf(screenName: string, workspaceId: int): var {
        return {
            own: root.own,
            offered: root.layoutsOn(screenName),
            active: root.activeOn(screenName, workspaceId),
            desktop: workspaceId,
            screenName: screenName,
            canEdit: root.canEdit
        };
    }

    // Performs a row of those menus ({id, layout}) for the window `toplevel`; false for a row that is not one of them.
    function runMenu(item: var, menu: var, toplevel: var): bool {
        switch (item.id) {
        case "activeLayout":
            root.choose(menu.desktop, item.layout);
            return true;
        case "layoutForDisplay":
            root.chooseForDisplay(menu.screenName, item.layout);
            return true;
        case "nextLayout":
            root.cycle(menu.screenName, false);
            return true;
        case "arrangeActive":
            Compositor.arrange(toplevel, menu.active);
            return true;
        case "editLayouts":
            // After the menu has closed: the editor takes the keyboard.
            Qt.callLater(root.edit, menu.screenName, item.layout);
            return true;
        }
        return false;
    }

    // The window `toplevel` into the first zone of the active layout of its desktop, the next windows in the others.
    function arrangeActive(toplevel: var): bool {
        const screenName = Compositor.activeScreenName;
        const id = root.activeOn(screenName, root.desktopOf(screenName));
        return id !== "" && Compositor.arrange(toplevel, id);
    }

    // The active layout of the desktop each display shows, as the plugin takes it for a move with Shift (TL39).
    readonly property string activeSet: JSON.stringify({
        outputs: Screens.names.map(name => ({name: name, layout: root.activeOn(name, root.desktopOf(name))})).filter(o => o.layout !== "")
    })
    onActiveSetChanged: Compositor.sendActiveLayouts(root.activeSet)

    function edit(screenName: string, id: string): void {
        if (root.canEdit)
            root.editorRequested(screenName !== "" ? screenName : Compositor.activeScreenName, id);
    }

    function storeDesktops(desktops: var): void {
        if (JSON.stringify(desktops) !== JSON.stringify(root.chosen.desktops))
            Settings.setActiveLayoutsDesktops(desktops);
    }

    function forget(workspaceId: int): void {
        const desktops = Object.assign({}, root.chosen.desktops);
        delete desktops[String(workspaceId)];
        root.storeDesktops(desktops);
    }

    // The Layout Editor's Save: `layouts` are the person's now. What named one that is gone (an active layout, a window of Mise en
    // place) forgets it: a later layout may get its id.
    function save(layouts: var): void {
        const gone = Settings.windowLayouts.map(l => l.id).filter(id => !layouts.some(l => l.id === id));
        Settings.setWindowLayouts(layouts);
        if (gone.length === 0)
            return;
        const read = known => WindowLayouts.activeFromStored(Settings.activeLayoutsDisplays, Settings.activeLayoutsDesktops, id => typeof id === "string" && known(id));
        const before = read(() => true);
        const kept = read(id => gone.indexOf(id) < 0);
        if (JSON.stringify(kept.displays) !== JSON.stringify(before.displays))
            Settings.setActiveLayoutsDisplays(kept.displays);
        if (JSON.stringify(kept.desktops) !== JSON.stringify(before.desktops))
            Settings.setActiveLayoutsDesktops(kept.desktops);
        const next = WindowSets.withoutLayouts(Settings.windowSets, gone);
        if (next !== Settings.windowSets)
            Settings.setWindowSets(next);
    }

    Connections {
        target: Compositor

        // The plugin was given its settings again (its start, a reload): the layouts of the person are there, the active ones follow.
        function onTilingSendCountChanged(): void {
            Compositor.sendActiveLayouts(root.activeSet);
        }

        function onDesktopRemoved(id: int): void {
            root.forget(id);
        }

        function onDesktopAdded(id: int): void {
            root.forget(id);
        }
    }
}
