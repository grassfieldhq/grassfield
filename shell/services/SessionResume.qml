pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import qs.lib
import qs.platform
import "../platform/QuickLook.js" as QuickLook
import "ResumeLogic.js" as Logic

// Between two Grassfield computers (docs/specs/connect.md CN-14, CN-15; ADR-0093 D8, lot C4), the shell's part: it tells what is open here,
// lists what is open there (shell/overlay/ResumePanel.qml), and opens what was chosen, each thing on its desktop. The service
// (grassfield-connect) speaks to the other computer, checks what it says and brings the documents. A program does not move from one
// computer to the other: what was open there opens here, and only on a click.
Singleton {
    id: root

    // ---- what the panel shows ----

    // The computer whose session is listed, "" for none.
    property string device: ""
    readonly property string deviceName: {
        const d = Connect.find(root.device);
        return d ? d.name : root.lastName;
    }
    property string lastName: ""
    // "asking", "listed", or why there is no list: "closed", "busy", "silent", "unknown", "failed"; "" before all.
    property string phase: ""
    property string session: ""
    property var rows: []
    property var chosen: []

    // Asks the computer `id` what is open there, in the panel.
    function start(id: string): void {
        const d = Connect.find(id);
        if (!d)
            return;
        root.device = id;
        root.lastName = d.name;
        root.phase = "asking";
        root.session = "";
        root.rows = [];
        root.chosen = [];
        Popups.openCentered("resume", {});
        Connect.askSession(id, error => {
            if (root.device === id && root.phase === "asking" && error !== "")
                root.phase = error;
        });
    }

    function nextRow(from: int, step: int): int {
        return Logic.nextRow(root.rows, from, step);
    }

    function toggle(index: int): void {
        root.chosen = Logic.toggled(root.chosen, index);
    }

    // Opens what is chosen here.
    function resume(): void {
        if (root.phase !== "listed" || root.chosen.length === 0)
            return;
        const screen = Compositor.focusedScreenName;
        const here = Compositor.desktopsOn(screen, Compositor.topologyRevision).filter(d => !d.split).map(d => ({
                    id: d.id,
                    name: Desktops.named(d) ? Desktops.labelOf(d) : "",
                    active: d.active
                }));
        root.places = Logic.places(root.rows, root.chosen, here);
        root.placed = root.session;
        root.placedRows = root.rows;
        root.expected = [];
        root.old = root.windowList();
        Connect.take(root.device, root.session, root.chosen);
        root.phase = "";
        Popups.close();
    }

    // ---- what is open here ----

    // The address of what the app `app` plays ("" for none), when only one player of it says one.
    function playing(app: string): string {
        if (!Mode.ownBus)
            return "";
        const urls = Media.players.filter(p => p.desktopEntry !== "" && p.desktopEntry === app).map(p => String((p.metadata || {})["xesam:url"] || "")).filter(u => Logic.carries(u));
        return urls.length === 1 ? urls[0] : "";
    }

    function idOf(toplevel: var): string {
        const entry = Apps.lookup(toplevel.appId);
        return entry ? entry.id : toplevel.appId;
    }

    function describe(toplevel: var): var {
        const app = root.idOf(toplevel);
        return {
            app: app,
            name: Apps.nameFor(toplevel.appId),
            title: toplevel.title,
            pid: Compositor.pidOf(toplevel),
            url: root.playing(app)
        };
    }

    // The computers on which this window can go on, [{id, name}].
    function targetsFor(toplevel: var): var {
        if (!toplevel || !Connect.devices.some(d => d.reachable && d.can.indexOf("session") >= 0))
            return [];
        const app = root.idOf(toplevel);
        return Logic.canContinue(app, root.playing(app)) ? Connect.devices.filter(d => Connect.can(d.id, "session")).map(d => ({id: d.id, name: d.name})) : [];
    }

    function continueOn(id: string, toplevel: var): void {
        if (toplevel)
            Connect.continueOn(id, root.describe(toplevel));
    }

    function windowList(): var {
        return Compositor.toplevels ? Array.from(Compositor.toplevels.values) : [];
    }

    Connections {
        target: Connect

        function onWindowsAsked(id: string): void {
            const desktops = [];
            for (const screen of Screens.names)
                Compositor.desktopsOn(screen, Compositor.topologyRevision).forEach(d => desktops.push({id: d.id, name: Desktops.named(d) ? Desktops.labelOf(d) : ""}));
            const windows = root.windowList().filter(t => t.appId !== "" && !QuickLook.isQuickLook(t.appId)).map(t => Object.assign({desktop: Compositor.spaceOf(t)}, root.describe(t)));
            Connect.tellWindows(id, Logic.told(desktops, windows));
        }

        function onSessionTold(msg: var): void {
            if (msg.device !== root.device || root.phase !== "asking")
                return;
            root.session = msg.id;
            root.rows = Logic.rows(msg.desktops, app => app !== "" && Apps.lookup(app) !== null);
            root.chosen = Logic.firstChoice(root.rows);
            root.phase = "listed";
        }

        function onOpenAsked(opening: var): void {
            // A document can come when the session is locked: it opens after.
            if (SessionState.locked)
                root.held = root.held.concat([opening]);
            else
                root.open(opening);
        }
    }

    // ---- opening, each thing on its desktop ----

    property var held: []
    // Of the session being opened: where the items of each desktop go (ResumeLogic.places), and the windows that were there before.
    property string placed: ""
    property var placedRows: []
    property var places: ({})
    property var old: []
    // [{app, desktop, until}]: the windows that are to come.
    property var expected: []
    readonly property int patienceMs: 30000

    readonly property bool locked: SessionState.locked
    onLockedChanged: {
        if (locked)
            return;
        const waiting = root.held;
        root.held = [];
        waiting.forEach(o => root.open(o));
    }

    function open(opening: var): void {
        const row = opening.id !== "" && opening.id === root.placed ? root.placedRows.find(r => r.index === opening.item) : undefined;
        if (row && opening.app !== "") {
            // A document can come long after the others. What opened while nothing was waited for is somebody else's.
            if (root.expected.length === 0)
                root.old = root.windowList();
            root.expected = root.expected.concat([{
                        app: opening.app,
                        desktop: row.desktop,
                        until: Date.now() + root.patienceMs
                    }]);
            giveUp.restart();
        }
        const entry = opening.app !== "" ? Apps.lookup(opening.app) : null;
        if (opening.kind === "app") {
            if (entry)
                Apps.launch(entry);
        } else if (opening.kind === "url")
            Apps.openDetached(["xdg-open", opening.url]);
        else if (opening.kind === "folder")
            Apps.openDetached(["xdg-open", opening.path]); // Files, in a Grassfield session (Apps.folderAware)
        else if (entry && entry.id === "org.grassfield.Preview")
            Apps.runCommands(entry, [["grassfield-preview"].concat(opening.page > 1 ? ["--page", String(opening.page)] : [], ["--", opening.path])]);
        else if (opening.safe)
            Apps.openDetached(["xdg-open", opening.path]);
        else
            Apps.openDetached(["grassfield-files", "--", opening.path]); // shown, not run
    }

    // A window that has just opened goes to the desktop it was on there. The app decides when: it is looked for until then, and one that
    // opens nothing new (a page in a browser that is open already) leaves everything where it is.
    readonly property var present: root.expected.length > 0 ? root.windowList() : []
    onPresentChanged: Qt.callLater(root.settle)
    Connections {
        target: Compositor
        enabled: root.expected.length > 0

        function onTopologyRevisionChanged(): void {
            Qt.callLater(root.settle);
        }

        function onDesktopAdded(id: int): void {
            const made = Object.values(root.places).find(p => p.made === id && p.name !== "");
            // After Desktops, which forgets the name an old desktop of this number had.
            if (made)
                Qt.callLater(() => Desktops.rename({id: id, number: 0, split: false, appIds: []}, made.name));
        }
    }

    function settle(): void {
        for (const t of root.windowList()) {
            if (root.old.indexOf(t) >= 0 || t.appId === "" || !Compositor.hyprlandToplevel(t))
                continue;
            const at = Logic.expectedAt(root.expected, root.idOf(t), Date.now());
            if (at < 0)
                continue;
            const place = root.places[root.expected[at].desktop];
            root.old = root.old.concat([t]);
            root.expected = root.expected.filter((_, i) => i !== at);
            if (!place)
                continue;
            if (place.id === 0) {
                const id = Compositor.nextSpaceId();
                root.places = Object.assign({}, root.places, {[Object.keys(root.places).find(k => root.places[k] === place)]: {id: id, name: place.name, made: id}});
                Compositor.moveToplevelToSpace(t, id);
            } else if (Compositor.spaceOf(t) !== place.id) {
                Compositor.moveToplevelToSpace(t, place.id);
            }
        }
    }

    Timer {
        id: giveUp
        interval: root.patienceMs
        onTriggered: {
            root.expected = [];
            root.old = [];
        }
    }
}
