import "../../lib/layouts"
import QtQml
import Grassfield.Ui
import "../../platform/WindowTiling.js" as WindowTiling
import "../../lib/WirelessOutput.js" as WirelessOutput

// Application menu models (T0, docs/specs/menubar.md). Pure: builds menu item arrays from a
// plain context object, so it is unit-tested without a compositor (tests/unit/tst_appmenumodel.qml).
//
// ctx: {displayOnly?: bool (app named from the Stages event, no key window: window commands disabled), hasApp, appName, entry: {id, actions: [{id, name}]} | null, singleMain: bool,
//       windows: [{ref, title, focused, minimized}], focusedWindow: ref | null,
//       fullscreen: bool, maximized: bool, filled: bool (Zoom is Fill, ADR-0036 D78), windowSpaceId: int,
//       othersCount: int, hiddenCount: int, spaces: [{id, label?}] (label: the desktop's name, services/Desktops.qml), newSpaceId: int,
//       canTile?: bool (plugin "window-tiling"),
//       canArrange?: bool (plugin "tiling-arrange"), outputs?: [{name, model, builtIn}] (the other outputs, plugin "tile-hover"),
//       canLayouts?: bool (plugin "tiling-layouts"), outputClass?: string (WindowTiling.outputClass, the popover's Layouts section),
//       fromTitlebar?: bool (the menu of a titlebar: its window alone, Close at the end), fixedSize?: bool (the window is of fixed size, the plugin's "fixed": Zoom, Enter Full Screen and tiling greyed),
//       fit?: {zones, places} (ADR-0036 D69, WindowTiling.fitOf / parseHover: the places, arrangements and Layouts zones the
//       window does not fit are greyed, never hidden; absent: everything fits, the plugin still refuses),
//       layouts?: {own: [{id, name, zones}] (the person's, zones in twelfths), offered: [{id, name, zones}] (theirs, then the
//       output class's), active: id, desktop: int, screenName, canEdit: bool} (services/Layouts.qml, docs/specs/tiling.md TL36-TL38)}
// Items: {id, text, shortcut?, glyph?, enabled?, checked?, separator?, header?, alternate?, submenu?, ...payload}; AppMenus.run()
// performs them. The tiling popover's model (tilingPopover) shares the tiling rows (docs/specs/tiling.md TL23, TL25).
QtObject {
    id: root

    // The person's own keys for the shortcuts below ({tileLeft: "Super+J"}, "" for none; AppMenus, SessionConfig); empty with Grassfield's.
    property var own: ({})

    // The action of each shortcut in config/hypr/grassfield/bindings.lua and the keys it binds.
    readonly property var actions: ({
        hide: ["Hide app", "SUPER + H"],
        quit: ["Quit the application", "SUPER + Q"],
        close: ["Close window", "SUPER + W"],
        minimize: ["Minimize window", "SUPER + M"],
        zoom: ["Zoom (fill the screen)", "SUPER + ALT + F"],
        fullscreen: ["Full screen", "SUPER + CTRL + F"],
        tileLeft: ["Tile the window to the left half", "SUPER + CTRL + LEFT"],
        tileRight: ["Tile the window to the right half", "SUPER + CTRL + RIGHT"],
        tileTop: ["Tile the window to the top half", "SUPER + CTRL + UP"],
        tileBottom: ["Tile the window to the bottom half", "SUPER + CTRL + DOWN"],
        tileTopLeft: ["Tile the window to the top-left quarter", "SUPER + CTRL + code:30"],
        tileTopRight: ["Tile the window to the top-right quarter", "SUPER + CTRL + code:31"],
        tileBottomLeft: ["Tile the window to the bottom-left quarter", "SUPER + CTRL + code:44"],
        tileBottomRight: ["Tile the window to the bottom-right quarter", "SUPER + CTRL + code:45"],
        tileFill: ["Fill the screen with the window", "SUPER + CTRL + RETURN"],
        tileCenter: ["Center the window", "SUPER + CTRL + C"],
        tilePrevious: ["Return the window to its previous size", "SUPER + CTRL + R"],
        arrangeLeftRight: ["Arrange the windows left and right", "SUPER + CTRL + SHIFT + LEFT"],
        arrangeRightLeft: ["Arrange the windows right and left", "SUPER + CTRL + SHIFT + RIGHT"],
        arrangeTopBottom: ["Arrange the windows top and bottom", "SUPER + CTRL + SHIFT + UP"],
        arrangeBottomTop: ["Arrange the windows bottom and top", "SUPER + CTRL + SHIFT + DOWN"],
        arrangeLeftQuarters: ["Arrange the windows left and in quarters", "SUPER + CTRL + ALT + SHIFT + LEFT"],
        arrangeRightQuarters: ["Arrange the windows right and in quarters", "SUPER + CTRL + ALT + SHIFT + RIGHT"],
        arrangeTopQuarters: ["Arrange the windows top and in quarters", "SUPER + CTRL + ALT + SHIFT + UP"],
        arrangeBottomQuarters: ["Arrange the windows bottom and in quarters", "SUPER + CTRL + ALT + SHIFT + DOWN"],
        arrangeActive: ["Arrange the windows in the active layout", "SUPER + CTRL + code:32"],
        nextLayout: ["Use the next layout on this desktop", "SUPER + CTRL + code:33"]
    })

    // Keyboard shortcuts shown next to items. Hardcoded in one place; mirrors the bindings in
    // config/hypr/grassfield/bindings.lua (SUPER plays Command, ADR-0002). Update both together (tst_appmenumodel.qml compares them).
    readonly property var shortcuts: Object.assign({
        hide: qsTr("Super+H"),
        quit: qsTr("Super+Q"),
        close: qsTr("Super+W"),
        minimize: qsTr("Super+M"),
        zoom: qsTr("Super+Alt+F"),
        fullscreen: qsTr("Super+Ctrl+F"),
        tileLeft: qsTr("Super+Ctrl+Left"),
        tileRight: qsTr("Super+Ctrl+Right"),
        tileTop: qsTr("Super+Ctrl+Up"),
        tileBottom: qsTr("Super+Ctrl+Down"),
        tileTopLeft: qsTr("Super+Ctrl+U"),
        tileTopRight: qsTr("Super+Ctrl+I"),
        tileBottomLeft: qsTr("Super+Ctrl+J"),
        tileBottomRight: qsTr("Super+Ctrl+K"),
        tileFill: qsTr("Super+Ctrl+Return"),
        tileCenter: qsTr("Super+Ctrl+C"),
        tilePrevious: qsTr("Super+Ctrl+R"),
        arrangeLeftRight: qsTr("Super+Ctrl+Shift+Left"),
        arrangeRightLeft: qsTr("Super+Ctrl+Shift+Right"),
        arrangeTopBottom: qsTr("Super+Ctrl+Shift+Up"),
        arrangeBottomTop: qsTr("Super+Ctrl+Shift+Down"),
        arrangeLeftQuarters: qsTr("Super+Ctrl+Alt+Shift+Left"),
        arrangeRightQuarters: qsTr("Super+Ctrl+Alt+Shift+Right"),
        arrangeTopQuarters: qsTr("Super+Ctrl+Alt+Shift+Up"),
        arrangeBottomQuarters: qsTr("Super+Ctrl+Alt+Shift+Down"),
        arrangeActive: qsTr("Super+Ctrl+O"),
        nextLayout: qsTr("Super+Ctrl+P")
    }, root.own)

    // ---- Window tiling rows (docs/specs/tiling.md TL23, TL25): glyphs from the tiling.* tokens ----

    // The built-in layouts: their zones, the ones of each output class and their names (lib/LayoutCatalogue).
    readonly property LayoutCatalogue catalogue: LayoutCatalogue {}
    readonly property var layoutZones: root.catalogue.zones
    readonly property var classLayouts: root.catalogue.classes
    readonly property var layoutNames: root.catalogue.names

    // A place's glyph: its zone alone (the halves and quarters are zones of the catalogue; Fill the whole screen).
    function placeGlyph(place: string): var {
        const quarters = Tokens.tilingLayoutQuarters;
        const zone = {
            "left": Tokens.tilingLayoutLeftRight[0],
            "right": Tokens.tilingLayoutLeftRight[1],
            "top": Tokens.tilingLayoutTopBottom[0],
            "bottom": Tokens.tilingLayoutTopBottom[1],
            "top-left": quarters[0],
            "top-right": quarters[1],
            "bottom-left": quarters[2],
            "bottom-right": quarters[3],
            "fill": [0, 0, 12, 12],
            "center": Tokens.tilingGlyphCenter[0]
        }[place];
        return zone ? {zones: [zone], own: 0} : null;
    }

    // An arrangement's glyph: the window's own zone (the first) in full, the others light; Quarters, four equal windows, in full
    // (each of the four is placed).
    function layoutGlyph(layout: string): var {
        const zones = root.layoutZones[layout];
        return zones ? {zones: zones, own: layout === "quarters" ? -1 : 0} : null;
    }

    readonly property var placeNames: ({
            "left": qsTr("Left"),
            "right": qsTranslate("AppMenuModel", "Right"),
            "top": qsTr("Top"),
            "bottom": qsTr("Bottom"),
            "top-left": qsTr("Top Left"),
            "top-right": qsTr("Top Right"),
            "bottom-left": qsTr("Bottom Left"),
            "bottom-right": qsTr("Bottom Right"),
            "fill": qsTr("Fill"),
            "center": qsTr("Centre"),
            "previous": qsTr("Return to Previous Size")
        })

    readonly property var placeShortcuts: ({
            "left": root.shortcuts.tileLeft,
            "right": root.shortcuts.tileRight,
            "top": root.shortcuts.tileTop,
            "bottom": root.shortcuts.tileBottom,
            "top-left": root.shortcuts.tileTopLeft,
            "top-right": root.shortcuts.tileTopRight,
            "bottom-left": root.shortcuts.tileBottomLeft,
            "bottom-right": root.shortcuts.tileBottomRight,
            "fill": root.shortcuts.tileFill,
            "center": root.shortcuts.tileCenter,
            "previous": root.shortcuts.tilePrevious
        })

    readonly property var layoutShortcuts: ({
            "left-right": root.shortcuts.arrangeLeftRight,
            "right-left": root.shortcuts.arrangeRightLeft,
            "top-bottom": root.shortcuts.arrangeTopBottom,
            "bottom-top": root.shortcuts.arrangeBottomTop,
            "left-quarters": root.shortcuts.arrangeLeftQuarters,
            "right-quarters": root.shortcuts.arrangeRightQuarters,
            "top-quarters": root.shortcuts.arrangeTopQuarters,
            "bottom-quarters": root.shortcuts.arrangeBottomQuarters
        })

    function tileItem(place: string, enabled: bool): var {
        const glyph = root.placeGlyph(place);
        const item = {id: "tile", place: place, text: root.placeNames[place], shortcut: root.placeShortcuts[place] || "", enabled: enabled};
        if (glyph)
            item.glyph = glyph;
        return item;
    }

    function arrangeItem(layout: string, enabled: bool): var {
        return {id: "arrange", layout: layout, text: root.layoutNames[layout], shortcut: root.layoutShortcuts[layout] || "", glyph: root.layoutGlyph(layout), enabled: enabled};
    }

    // An output as Settings > Displays names it (M23): the built-in panel, else its model, else its connector.
    function outputLabel(output: var): string {
        if (output.builtIn)
            return qsTr("Built-in Display");
        if (WirelessOutput.is(output.name))
            return qsTr("Wireless Display");
        return output.model !== "" ? output.model : output.name;
    }

    function moveToOutputItems(outputs: var, enabled: bool): var {
        return (outputs || []).map(o => ({id: "moveToOutput", output: o.name, text: qsTr("Move to %1").arg(root.outputLabel(o)), iconName: "display", enabled: enabled}));
    }

    // The Layouts section (TL27, TL36, owner decisions T1a, T1f): the person's own layouts (`own`, [{id, name, zones}]), then the
    // built-in ones of an output class, each a miniature screen whose zones the window can take; greyed when it cannot be tiled
    // now. `fit` {zones, places} (ADR-0036 D69): the zones the window does not fit are listed in `disabledZones` (indices, greyed in
    // the glyph and refused), and a layout none of whose zones fits is greyed whole. [{id, text, zones, disabledZones, enabled}];
    // no built-in one for an unknown class.
    function layoutsSection(outputClass: string, enabled: bool, fit: var, own: var): var {
        const builtIns = (root.classLayouts[outputClass] || []).filter(id => root.layoutZones[id] !== undefined).map(id => ({id: id, name: root.layoutNames[id], zones: root.layoutZones[id]}));
        return (own || []).concat(builtIns).map(layout => {
            const disabledZones = layout.zones.map((z, i) => WindowTiling.zoneFits(fit, z) ? -1 : i).filter(i => i >= 0);
            return {id: layout.id, text: layout.name, zones: layout.zones, disabledZones: disabledZones, enabled: enabled && disabledZones.length < layout.zones.length};
        });
    }

    // The active layout of the window's desktop (TL38) and the way to the editor (TL37), for the layout menu and the Window menu:
    // Active Layout › the layouts, the active one checked, then Arrange Windows (into it), Next Layout and Use on All Desktops of
    // This Display; Edit Layouts…. None without `layouts` in ctx.
    function layoutRows(layouts: var, enabled: bool, canArrange: bool): var {
        if (!layouts || layouts.offered.length === 0)
            return [];
        // The active layout says itself.
        const active = {zones: (layouts.offered.find(l => l.id === layouts.active) ?? layouts.offered[0]).zones, own: -1};
        const submenu = layouts.offered.map(l => ({
                    id: "activeLayout",
                    layout: l.id,
                    text: l.name,
                    glyph: {zones: l.zones, own: -1},
                    checked: l.id === layouts.active,
                    enabled: layouts.desktop > 0
                })).concat([
            {separator: true},
            {id: "arrangeActive", text: qsTr("Arrange Windows"), shortcut: root.shortcuts.arrangeActive, iconName: "arrange", enabled: enabled && canArrange},
            {id: "nextLayout", text: qsTr("Next Layout"), shortcut: root.shortcuts.nextLayout, iconName: "convert", enabled: layouts.desktop > 0},
            {id: "layoutForDisplay", layout: layouts.active, text: qsTr("Use on All Desktops of This Display"), iconName: "display", enabled: true}
        ]);
        return [{id: "activeLayoutMenu", text: qsTr("Active Layout"), glyph: active, enabled: true, submenu: submenu}]
            .concat(layouts.canEdit ? [{id: "editLayouts", layout: layouts.active, text: qsTr("Edit Layouts…"), iconName: "pen", enabled: true}] : []);
    }

    // The joined group of the window (tiling.md TL44): what its tab does, for the keyboard. `joined` null: none.
    function joinedRows(joined: var, enabled: bool): var {
        if (!joined)
            return [];
        const now = WindowTiling.joinedForm(joined), count = joined.members.length;
        const names = {columns: qsTr("Columns"), main: qsTr("Main Window and Column"), grid: qsTr("Grid")};
        const form = id => ({id: "joinedForm", form: id, text: names[id], glyph: {zones: WindowTiling.formZones(id, count), own: -1}, checked: id === now, enabled: enabled});
        return [{id: "joinedMenu", text: qsTr("Joined Windows"), glyph: {zones: WindowTiling.formZones(now || "columns", count), own: -1}, enabled: enabled, submenu: [
                    ...WindowTiling.joinForms(count).map(form),
                    {separator: true},
                    {id: "joinedSave", text: qsTr("Save Mise en Place…"), enabled: enabled}
                ]}];
    }

    // ADR-0036 D69: a place the window fits (Fill and Center always), and an arrangement whose first zone (the window's own) it
    // fits; `fit` {zones, places} from the plugin (WindowTiling.fitOf, parseHover), null when not known.
    function placeFits(fit: var, place: string): bool {
        return WindowTiling.placeFits(fit, place);
    }

    function arrangeFits(fit: var, layout: string): bool {
        const zones = root.layoutZones[layout];
        return !zones || WindowTiling.zoneFits(fit, zones[0]);
    }

    // The popover's rows in full screen (Exit Full Screen) or on a Split View Desktop: Exit Full Screen, or with the plugin's
    // tiling-split-rows (step 6d, ADR-0036 D71) the Split View rows: Move Window to Desktop (Exit Full Screen's effect,
    // D44), Make Window Full Screen, and Replace Tiled Window while the other half holds a window (`splitPair`).
    function exitRows(ctx: var): var {
        if (ctx.inSplit !== true)
            return [Object.assign({id: "fullscreen", text: qsTr("Exit Full Screen"), enabled: true}, root.floatingSymbol)];
        if (ctx.canSplitRows !== true)
            return [Object.assign({id: "exitSplit", text: qsTr("Exit Full Screen"), enabled: true}, root.floatingSymbol)];
        return [
            Object.assign({id: "exitSplit", text: qsTr("Move Window to Desktop"), enabled: true}, root.desktopSymbol),
            Object.assign({id: "splitFullscreen", text: qsTr("Make Window Full Screen"), enabled: true}, root.fullScreenSymbol),
            {id: "splitReplace", text: qsTr("Replace Tiled Window"), glyph: {zones: Tokens.tilingLayoutLeftRight, own: 1}, enabled: ctx.splitPair === true}
        ];
    }

    // The layout menu of the capsule's zoom button (TL23; cahier des charges R-4.1.4: halves, quarters, full screen, floating, send
    // to a desktop): ctx {alt, tileable, canArrange, canLayouts, canSplit, splitBlocked, splittable, outputClass, fullscreen, inSplit,
    // outputs, fit, spaces, windowSpaceId, newSpaceId, tools} (`splittable` false: the window does not fit half of its output, TL8; `fit`
    // the places, arrangements and Layouts zones it does not fit, greyed: ADR-0036 D69).
    // {sections: [{title, items}], layouts, rows}: the glyph sections Move & Resize and Fill & Arrange (with
    // Alt: the quarters, Center, Right & Left and Right & Quarters), the Layouts section of the window's output class (with the
    // plugin's tiling-layouts, layoutsSection), then Active Layout › and Edit Layouts… (layoutRows), Full Screen (fullScreenRow) and
    // one Move to <display> row per other output;
    // in full screen or on a Split View Desktop only the ways out (exitRows). The glyphs of a window that cannot be tiled now
    // are greyed. ctx also takes canSplitRows and splitPair (step 6d, D71).
    function tilingPopover(ctx: var): var {
        if (ctx.fullscreen || ctx.inSplit)
            return {sections: [], layouts: [], rows: root.exitRows(ctx)};
        const can = ctx.tileable === true;
        const arrange = can && ctx.canArrange === true;
        const places = ctx.alt ? ["top-left", "top-right", "bottom-left", "bottom-right"] : ["left", "right", "top", "bottom"];
        const fit = ctx.fit || null;
        const arranged = layout => root.arrangeItem(layout, arrange && root.arrangeFits(fit, layout));
        return {
            sections: [
                {title: qsTr("Move & Resize"), items: places.map(p => root.tileItem(p, can && root.placeFits(fit, p)))},
                {title: qsTr("Fill & Arrange"), items: [
                        root.tileItem(ctx.alt ? "center" : "fill", can),
                        arranged(ctx.alt ? "right-left" : "left-right"),
                        arranged(ctx.alt ? "right-quarters" : "left-quarters"),
                        arranged("quarters")
                    ]}
            ],
            layouts: ctx.canLayouts === true ? root.layoutsSection(ctx.outputClass, can, fit, ctx.layouts ? ctx.layouts.own : []) : [],
            rows: root.layoutRows(ctx.canLayouts === true ? ctx.layouts : null, can, ctx.canArrange === true)
                .concat([root.fullScreenRow(ctx.canSplit === true, can && ctx.splitBlocked !== true && ctx.splittable !== false), root.floatingRow(can)])
                .concat(root.windowToolRows(ctx.tools, true)).concat(root.sendToDesktopRows(ctx)).concat(root.moveToOutputItems(ctx.outputs, can))
        };
    }

    // The rows' symbols (docs/design-system.md section 10: a symbol says the action, A3-15: three rows wore one empty rectangle): two
    // arrows into the corners for full screen, a window off the edges for floating, a desktop for a desktop.
    readonly property var fullScreenSymbol: ({iconName: "zoom-glyph"})
    readonly property var floatingSymbol: ({glyph: {zones: Tokens.tilingGlyphFloating, own: 0}})
    readonly property var desktopSymbol: ({iconName: "desktop"})

    // Floating (R-4.1.4): the window leaves its tile and takes back the size it had before (Return to Previous Size).
    function floatingRow(enabled: bool): var {
        return Object.assign({id: "tile", place: "previous", text: qsTr("Floating"), enabled: enabled}, root.floatingSymbol);
    }

    // The window tools (cahier des charges R-6.14.9; services/WindowTools.menuOf): Keep on Top, checked while the window is kept above
    // the others, with the plugin's keep-on-top only; Live Miniature › of the whole window or a part of it, the one that shows checked,
    // and Close Miniature once there is one. None without `tools` in ctx.
    function windowToolRows(tools: var, enabled: bool): var {
        if (!tools)
            return [];
        const miniature = [
            {id: "miniatureWhole", text: qsTr("Whole Window"), iconName: "capture-window", checked: tools.miniature === "whole", enabled: enabled},
            {id: "miniaturePart", text: qsTr("Part of Window…"), iconName: "capture-selection", checked: tools.miniature === "part", enabled: enabled}
        ].concat(tools.miniature !== "" ? [{separator: true}, {id: "miniatureClose", text: qsTr("Close Miniature"), iconName: "close-glyph", enabled: true}] : []);
        return (tools.canKeep === true ? [{id: "keepOnTop", text: qsTr("Keep on Top"), iconName: "pin", checked: tools.kept === true, enabled: enabled}] : [])
            .concat([{id: "miniatureMenu", text: qsTr("Live Miniature"), iconName: "eye", enabled: enabled, submenu: miniature}]);
    }

    // A desktop as the menus name it: its label (its own name or "Desktop N", cahier des charges § 6.4), else "Desktop N" by its
    // place in the list.
    function desktopText(desktop: var, index: int): string {
        return desktop && typeof desktop.label === "string" && desktop.label !== "" ? desktop.label : qsTr("Desktop %1").arg(index + 1);
    }

    // Send to Desktop › the desktops by name, New Desktop (R-4.1.4; cahier des charges § 6.4): the desktops of the window's
    // display in the Overview's order, each by its name (desktopText); the window's own one checked and greyed. None without the
    // desktops in ctx.
    function sendToDesktopRows(ctx: var): var {
        if (!Array.isArray(ctx.spaces) || ctx.spaces.length === 0)
            return [];
        const items = ctx.spaces.map((s, i) => ({
                    id: "moveTo",
                    space: s.id,
                    text: root.desktopText(s, i),
                    iconName: "desktop",
                    checked: s.id === ctx.windowSpaceId,
                    enabled: s.id !== ctx.windowSpaceId
                }));
        items.push({id: "moveToNew", space: ctx.newSpaceId, text: qsTr("New Desktop"), iconName: "plus", enabled: true});
        return [Object.assign({id: "sendToDesktop", text: qsTr("Send to Desktop"), enabled: true, submenu: items}, root.desktopSymbol)];
    }

    // Left or Right of Screen (docs/specs/tiling.md TL33): the window's own half in full, the other light.
    function splitItem(side: string, enabled: bool): var {
        return {id: "split", side: side, text: side === "left" ? qsTr("Left of Screen") : qsTr("Right of Screen"), glyph: {zones: Tokens.tilingLayoutLeftRight, own: side === "left" ? 0 : 1}, enabled: enabled};
    }

    // The popover's Full Screen row: with the plugin's tiling-split the submenu Full Screen › Entire Screen, Left of Screen,
    // Right of Screen (TL33, the step ADR-0036 D17 waited for; the halves greyed for a window that cannot be tiled now and
    // while Stages shows its strip, D47), else the row that enters full screen.
    function fullScreenRow(canSplit: bool, splittable: bool): var {
        const row = Object.assign({id: "fullscreen", text: qsTr("Full Screen"), enabled: true}, root.fullScreenSymbol);
        if (!canSplit)
            return row;
        return Object.assign(row, {id: "fullScreenMenu", submenu: [
                    {id: "fullscreen", text: qsTr("Entire Screen"), glyph: root.placeGlyph("fill"), enabled: true},
                    root.splitItem("left", splittable),
                    root.splitItem("right", splittable)
                ]});
    }

    // Longest window title shown in the Window menu.
    readonly property int titleMax: 40

    function elide(title: string, max: int): string {
        const t = String(title).replace(/\s+/g, " ").trim();
        return t.length > max ? t.slice(0, max - 1) + "…" : t;
    }

    // The words of a desktop entry's action (AppMenus: Apps.actionName).
    property var actionText: name => name

    function appMenu(ctx: var): var {
        const n = ctx.appName;
        // The desktop's own menu (audit of 2026-12-24: the app's five rows, all greyed): what its context menu offers, in its words.
        if (!ctx.hasApp)
            return [
                {id: "desktopNewFolder", text: qsTr("New Folder"), enabled: ctx.desktopItems !== false},
                {separator: true},
                {id: "desktopWallpaper", text: qsTr("Change Wallpaper…")},
                {id: "desktopWidgets", text: qsTr("Edit Widgets…")},
                {separator: true},
                {id: "showAll", text: qsTr("Show All"), enabled: ctx.hiddenCount > 0}
            ];
        return [
            {id: "about", text: qsTr("About %1").arg(n)},
            {separator: true},
            {id: "hide", text: qsTr("Hide %1").arg(n), shortcut: root.shortcuts.hide},
            {id: "hideOthers", text: qsTr("Hide Others"), enabled: ctx.othersCount > 0},
            {id: "showAll", text: qsTr("Show All"), enabled: ctx.hiddenCount > 0},
            {separator: true},
            {id: "quit", text: qsTr("Quit %1").arg(n), shortcut: root.shortcuts.quit, enabled: ctx.windows.length > 0}
        ];
    }

    // Real items only: [] when the app offers nothing (the File menu is then not shown).
    function fileMenu(ctx: var): var {
        const entry = ctx.entry;
        if (!ctx.hasApp || !entry)
            return [];
        const actions = entry.actions ? entry.actions : [];
        const items = [];
        // New Window only when the entry declares a `new-window` action (R11). Launching the entry
        // again is not known to open a window (SingleMainWindow=true, single-instance apps), so
        // without that action the item is not shown.
        if (actions.some(a => a.id === "new-window"))
            items.push({id: "newWindow", text: qsTr("New Window")});
        const others = [];
        for (let i = 0; i < actions.length; i++) {
            if (actions[i].id !== "new-window")
                others.push({id: "entryAction", index: i, text: root.actionText(actions[i].name)});
        }
        if (others.length > 0 && items.length > 0)
            items.push({separator: true});
        return items.concat(others);
    }

    function hasFileMenu(ctx: var): bool {
        return fileMenu(ctx).length > 0;
    }

    function windowMenu(ctx: var): var {
        const fw = ctx.focusedWindow;
        const focusedMinimized = fw ? ctx.windows.some(w => w.ref === fw && w.minimized) : false;
        // displayOnly: the app is named from the Stages event while no window is key (window commands are greyed then).
        const canAct = fw !== null && fw !== undefined && !focusedMinimized && ctx.displayOnly !== true;
        // Desktops by name, or numbered by position as in the Overview, never by the compositor's workspace id (§ 6.4).
        const spaces = ctx.spaces.map((s, i) => ({
            id: "moveTo",
            space: s.id,
            text: root.desktopText(s, i),
            checked: s.id === ctx.windowSpaceId,
            enabled: s.id !== ctx.windowSpaceId
        }));
        spaces.push({separator: true});
        spaces.push({id: "moveToNew", space: ctx.newSpaceId, text: qsTr("New Desktop")});

        // Window tiling (TL25): Center, Move & Resize and Move to <display>, placed by the compositor plugin
        // (window-tiling). The plugin places floating windows only: not in full screen, not zoomed (unzoom first; the items are greyed
        // for a zoomed window). Move & Resize has the headed sections Halves, Quarters and Arrange (with Alt the "&
        // Quarters" alternates in place, M28; with the plugin's tiling-arrange only), then Return to Previous Size. A window of a
        // Split View Desktop (TL33) is placed by its Desktop: no tiling command, no Zoom.
        // A window of fixed size (ADR-0040 step 1b): its zoom light is disabled, and so are Zoom, Enter Full Screen and the
        // tiling items (greyed: the window cannot be resized); Unzoom and Exit Full Screen still bring it back.
        const fixed = ctx.fixedSize === true;
        const canTile = canAct && ctx.canTile === true && !ctx.fullscreen && !ctx.maximized && ctx.inSplit !== true && !fixed;
        // ADR-0036 D69: the places and arrangements the window does not fit are greyed with their keys (the plugin refuses
        // them from the keys too), never hidden.
        const fit = ctx.fit || null;
        const place = p => root.tileItem(p, canTile && root.placeFits(fit, p));
        const arranged = layout => root.arrangeItem(layout, canTile && root.arrangeFits(fit, layout));
        const arrange = (layout, quarters) => Object.assign(arranged(layout), {alternate: arranged(quarters)});
        const arrangeRows = ctx.canArrange === true ? [
            {separator: true},
            {header: true, text: qsTr("Arrange")},
            arrange("left-right", "left-quarters"),
            arrange("right-left", "right-quarters"),
            arrange("top-bottom", "top-quarters"),
            arrange("bottom-top", "bottom-quarters"),
            arranged("quarters")
        ] : [];
        const tiling = ctx.canTile === true ? [
            root.tileItem("center", canTile),
            {separator: true},
            {id: "moveResize", text: qsTr("Move & Resize"), enabled: canTile, submenu: [
                    {header: true, text: qsTr("Halves")},
                    place("left"),
                    place("right"),
                    place("top"),
                    place("bottom"),
                    {separator: true},
                    {header: true, text: qsTr("Quarters")},
                    place("top-left"),
                    place("top-right"),
                    place("bottom-left"),
                    place("bottom-right")
                ].concat(arrangeRows, [
                    {separator: true},
                    root.tileItem("previous", canTile)
                ])}
        ].concat(root.layoutRows(ctx.canLayouts === true ? ctx.layouts : null, canTile, ctx.canArrange === true), root.joinedRows(ctx.joined, canTile), root.moveToOutputItems(ctx.outputs, canTile), [{separator: true}]) : [];

        // Full Screen (TL33): on a Split View Desktop Exit Full Screen sends the window back (Compositor.unsplit); else Enter or Exit
        // Full Screen, then with the plugin's tiling-split Full Screen Tile › Left of Screen, Right of Screen (M29), greyed with
        // the tiling items, while Stages shows its strip (D47) and for a window that does not fit half of its output (`splittable`
        // false, D57).
        const canSplit = canTile && ctx.splitBlocked !== true && ctx.splittable !== false;
        // On a Split View Desktop, with the plugin's tiling-split-rows, Make Window Full Screen and Replace Tiled Window follow
        // (D71; Replace only while the other half holds a window).
        const splitRows = ctx.canSplitRows === true ? [
            {id: "splitFullscreen", text: qsTr("Make Window Full Screen"), enabled: canAct},
            {id: "splitReplace", text: qsTr("Replace Tiled Window"), enabled: canAct && ctx.splitPair === true}
        ] : [];
        const fullScreen = ctx.inSplit === true ? [{id: "exitSplit", text: qsTr("Exit Full Screen"), enabled: canAct}].concat(splitRows) : [
            {id: "fullscreen", text: ctx.fullscreen ? qsTr("Exit Full Screen") : qsTr("Enter Full Screen"), shortcut: root.shortcuts.fullscreen, enabled: canAct && (ctx.fullscreen || !fixed)}
        ].concat(ctx.canSplit === true ? [{id: "fullScreenTile", text: qsTr("Full Screen Tile"), enabled: canSplit, submenu: [root.splitItem("left", canSplit), root.splitItem("right", canSplit)]}] : []);

        const items = [
            // A window in full screen or on a Split View Desktop is not minimized (D56, D61).
            {id: "minimize", text: qsTr("Minimize"), shortcut: root.shortcuts.minimize, enabled: canAct && ctx.inSplit !== true && ctx.fullscreen !== true},
            // Zoom is Fill (ADR-0036 D78): one row for it, in the words of what it does (two rows, "Zoom" and "Fill", did the same with two
            // shortcuts, A4-06; both keys still work). A filled window, or one in Hyprland's maximized mode, goes back.
            {id: "zoom", text: ctx.maximized || ctx.filled === true ? root.placeNames.previous : qsTr("Fill the Screen"), glyph: ctx.canTile === true ? root.placeGlyph("fill") : null, shortcut: root.shortcuts.zoom, enabled: canAct && ctx.inSplit !== true && (ctx.maximized || ctx.filled === true || !fixed)}
        ].concat(tiling, fullScreen, [{separator: true}], root.windowToolRows(ctx.tools, canAct), [

            {id: "moveMenu", text: qsTr("Move to Desktop"), enabled: canAct, submenu: spaces},
            {separator: true},
            {id: "bringAll", text: qsTr("Bring All to Front"), enabled: ctx.windows.length > 0}
        ]);
        // The Grassfield computers on which this window can go on (docs/specs/connect.md CN-14): only an app that says what it shows.
        const others = canAct ? ctx.continueTo || [] : [];
        if (others.length > 0)
            items.push({separator: true});
        others.forEach(d => items.push({id: "continueOn", device: d.id, text: qsTr("Continue on “%1”").arg(elide(d.name, root.titleMax))}));
        // From the window's own titlebar: the window alone, and what one looks for there, Close.
        if (ctx.fromTitlebar === true)
            return items.concat([{separator: true}, {id: "closeWindow", text: qsTr("Close Window"), shortcut: root.shortcuts.close, enabled: fw !== null}]);
        if (ctx.windows.length > 0) {
            items.push({separator: true});
            for (let i = 0; i < ctx.windows.length; i++) {
                const w = ctx.windows[i];
                const title = elide(w.title !== "" ? w.title : ctx.appName, root.titleMax);
                items.push({id: "window", ref: w.ref, text: w.minimized ? qsTr("%1 (minimized)").arg(title) : title, checked: w.focused});
            }
        }
        return items;
    }
}
