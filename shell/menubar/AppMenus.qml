pragma ComponentBehavior: Bound
pragma Singleton
import qs.platform
import qs.notifications
import qs.platform.shortcuts
import "model"
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io

// Live context and actions of the application menus (app, File, Window). Models come from
// AppMenuModel (pure); every item runs a real action through the platform layer.
Singleton {
    id: root

    readonly property AppMenuModel model: AppMenuModel {
        id: menuModel
        actionText: name => Apps.actionName(name)
        own: {
            const out = {};
            for (const name in menuModel.actions) {
                const keys = SessionConfig.menuShortcut(menuModel.actions[name][0], menuModel.actions[name][1], null);
                if (keys !== null)
                    out[name] = keys;
            }
            return out;
        }

    }

    // The Window menu opens: whether its window fits half of its output (Full Screen Tile, ADR-0036 D57), and whether it is
    // of fixed size (ADR-0040 step 1b), is read again from the plugin; the menu follows when the reply comes.
    Connections {
        target: Popups

        function onKindChanged(): void {
            if (Popups.kind === "appwindow")
                TilingLink.refresh();
        }
    }

    // The other button on a window's titlebar: its Window menu at the pointer, Close last (docs/specs/menubar.md, 5). The plugin brought the
    // window to the front already; the menu acts on that window whatever else happens.
    Connections {
        target: Compositor

        function onTitlebarMenu(menu: var): void {
            const window = Compositor.toplevelByAddress(menu.address);
            const at = window ? Compositor.pointOn(menu.x, menu.y) : null;
            if (at)
                Popups.open("appwindow", at.screen, at.x, at.y, "left", {appId: Compositor.appIdOf(window), address: menu.address});
        }

        function onWindowClosed(address: string): void {
            if (Popups.kind === "appwindow" && Popups.data.address === address)
                Popups.close();
        }
    }

    // Desktop entry id -> SingleMainWindow=true. Quickshell does not expose that key, so one
    // small shell loop reads it from the entry file (absent key = false).
    property var singleMain: ({})
    property string pending: ""

    function probe(entryId: string): void {
        if (entryId === "" || root.singleMain[entryId] !== undefined)
            return;
        if (prober.running) {
            root.pending = entryId;
            return;
        }
        prober.entryId = entryId;
        prober.running = true;
    }

    Process {
        id: prober

        property string entryId: ""

        // The id is passed as an argument, never interpolated into the script.
        command: ["sh", "-c", "for d in \"${XDG_DATA_HOME:-$HOME/.local/share}\" $(echo \"${XDG_DATA_DIRS:-/usr/local/share:/usr/share}\" | tr : ' '); do f=\"$d/applications/$1.desktop\"; if [ -f \"$f\" ]; then if grep -qix 'SingleMainWindow=true' \"$f\"; then echo true; else echo false; fi; exit; fi; done; echo false", "sh", entryId]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = Object.assign({}, root.singleMain);
                next[prober.entryId] = text.trim() === "true";
                root.singleMain = next;
                const wait = root.pending;
                root.pending = "";
                if (wait !== "")
                    root.probe(wait);
            }
        }
    }

    // The display a window is on: its desktops are the ones it can go to, wherever the pointer is.
    function screenOf(toplevel: var): string {
        const name = toplevel ? Compositor.windowScreenName(Compositor.hyprlandToplevel(toplevel)) : "";
        return name !== "" ? name : Compositor.activeScreenName;
    }

    // Whether the app has a File menu of ours: its desktop entry alone says so. Not through context(), which lists its windows: the menu bar
    // built that again at every change of a title (a page that loads, a command that runs).
    function hasFileMenu(appId: string): bool {
        void Apps.revision;
        return appId !== "" && model.hasFileMenu({hasApp: true, entry: Apps.lookup(appId)});
    }

    // Context for AppMenuModel; re-evaluates with the topology and desktop entries.
    // `address`: the window the menu is of (a titlebar's), "" for the one the app has in front.
    function context(appId: string, address = ""): var {
        void Apps.revision;
        const hasApp = appId !== "";
        const entry = hasApp ? Apps.lookup(appId) : null;
        const wins = hasApp ? Compositor.toplevelsFor(appId) : [];
        const visible = wins.filter(t => !Compositor.isMinimized(t));
        // A popup holds the keyboard focus, so the active toplevel can be empty: fall back to the most recent.
        const asked = address !== "" ? wins.find(t => Compositor.toplevelByAddress(address) === t) ?? null : null;
        const focusedHere = asked !== null ? asked : wins.indexOf(Compositor.focusedToplevel) >= 0 ? Compositor.focusedToplevel : Compositor.mostRecent(visible);
        const rev = Compositor.topologyRevision;
        // The app is named from the Stages state only (no window has the keyboard, no popup is open): display only.
        const displayOnly = hasApp && !Compositor.focusedToplevel && !Popups.active && Compositor.stagesFrontAppId === appId;
        return {
            displayOnly: displayOnly,
            fromTitlebar: asked !== null,
            hasApp: hasApp,
            desktopItems: Settings.desktopShowIcons,
            appName: hasApp ? Apps.nameFor(appId) : "",
            entry: entry,
            singleMain: entry ? root.singleMain[entry.id] === true : false,
            windows: wins.map(t => ({ref: t, title: t.title, focused: t === focusedHere, minimized: Compositor.isMinimized(t)})),
            focusedWindow: focusedHere,
            fullscreen: focusedHere ? focusedHere.fullscreen : false,
            inSplit: focusedHere ? Compositor.inSplit(focusedHere) : false,
            canSplitRows: Compositor.canSplitRows,
            splitPair: focusedHere ? Compositor.splitPair(focusedHere) : false,
            maximized: focusedHere ? Compositor.isZoomed(focusedHere, rev) : false,
            filled: focusedHere ? Compositor.isFilled(focusedHere) : false,
            windowSpaceId: focusedHere ? Compositor.spaceOf(focusedHere) : 0,
            othersCount: hasApp ? Compositor.othersCount(appId, rev) : 0,
            hiddenCount: Compositor.hiddenWindows(rev).length,
            // Move to Desktop lists the desktops by name (cahier des charges § 6.4), not the Split View desktops (they hold a pair).
            spaces: Compositor.desktopsOn(root.screenOf(focusedHere), rev).filter(s => !s.split).map(s => ({id: s.id, label: Desktops.labelOf(s)})),
            newSpaceId: Compositor.nextSpaceId(),
            canTile: Compositor.canTile,
            canArrange: Compositor.canArrange,
            canLayouts: Compositor.canLayouts,
            layouts: Layouts.menuOf(Compositor.focusedScreenName, focusedHere ? Compositor.spaceOf(focusedHere) : 0),
            joined: focusedHere ? Compositor.joinedGroup(focusedHere) : null,
            canSplit: Compositor.canSplit,
            splitBlocked: Compositor.splitBlocked,
            splittable: focusedHere ? Compositor.fitsHalf(focusedHere) : true,
            fixedSize: focusedHere ? Compositor.fixedSize(focusedHere) : false,
            fit: focusedHere ? Compositor.fitOf(focusedHere) : null,
            outputs: focusedHere ? Compositor.otherOutputs(focusedHere) : [],
            tools: WindowTools.menuOf(focusedHere),
            continueTo: focusedHere ? SessionResume.targetsFor(focusedHere) : []
        };
    }

    // Performs a menu item chosen from the app, File or Window menu.
    function run(item: var, appId: string, ctx: var): void {
        const entry = ctx.entry;
        switch (item.id) {
        case "about":
            Popups.openCentered("appabout", {appId: appId});
            return;
        case "desktopNewFolder":
            Popups.close();
            DesktopState.newFolderRequested();
            return;
        case "desktopWallpaper":
            Popups.close();
            SettingsApp.openSection("wallpaper", Compositor.activeScreenName);
            return;
        case "desktopWidgets":
            Popups.close();
            Notifications.openWidgetGallery(Compositor.activeScreenName);
            return;
        case "hide":
            Compositor.hideApp(appId);
            break;
        case "hideOthers":
            Compositor.hideOthers(appId);
            break;
        case "showAll":
            Compositor.showAll();
            break;
        case "quit":
            if (Power.quitApp(Compositor.toplevelsFor(appId), Popups.screenName))
                return; // the question took this menu's place
            break;
        case "newWindow":
            if (entry) {
                const acts = entry.actions ? entry.actions : [];
                const act = acts.find(a => a.id === "new-window");
                if (act)
                    Apps.launch(act);
            }
            break;
        case "entryAction":
            if (entry && entry.actions[item.index])
                Apps.launch(entry.actions[item.index]);
            break;
        case "closeWindow":
            Compositor.close(ctx.focusedWindow);
            break;
        case "minimize":
            Compositor.minimize(ctx.focusedWindow);
            break;
        case "zoom":
            Compositor.toggleZoom(ctx.focusedWindow);
            break;
        case "fullscreen":
            Compositor.toggleFullscreen(ctx.focusedWindow);
            break;
        case "split":
            Compositor.split(ctx.focusedWindow, item.side);
            break;
        case "exitSplit":
            Compositor.unsplit(ctx.focusedWindow);
            break;
        case "splitFullscreen":
            Compositor.unsplit(ctx.focusedWindow, "fullscreen");
            break;
        case "splitReplace":
            Compositor.unsplit(ctx.focusedWindow, "replace");
            break;
        case "tile":
            Compositor.tile(ctx.focusedWindow, item.place);
            break;
        case "arrange":
            Compositor.arrange(ctx.focusedWindow, item.layout);
            break;
        case "joinedForm":
            Compositor.groupForm(Compositor.addressOf(ctx.focusedWindow), item.form);
            break;
        case "joinedSave": // the question takes this menu's place
            Popups.openCentered("windowsetsave", {only: ctx.joined.members.map(m => m.address)}, Popups.screenName);
            return;
        case "moveToOutput":
            Compositor.moveToOutput(ctx.focusedWindow, item.output);
            break;
        case "moveTo":
        case "moveToNew":
            Compositor.moveToplevelToSpace(ctx.focusedWindow, item.space);
            break;
        case "continueOn":
            SessionResume.continueOn(item.device, ctx.focusedWindow);
            break;
        case "bringAll":
            FocusReturn.skip();
            Popups.close();
            Compositor.bringAllAfterLayer(appId, "grassfield-overlay");
            return;
        case "window":
            // Once the menu's layer is gone, as the Dock's menu: while it holds the keyboard Hyprland raises the window and refuses it
            // the focus, and what one types went to the window from before (S1-06).
            FocusReturn.skip();
            Popups.close();
            Compositor.activateAfterLayer(item.ref, "grassfield-overlay");
            return;
        default:
            if (!Layouts.runMenu(item, ctx.layouts, ctx.focusedWindow))
                WindowTools.runMenu(item, ctx.focusedWindow);
            break;

        }
        Popups.close();
    }
}
