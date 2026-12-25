pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.overlay
import qs.services

// TestDesk is the harness's own singleton, staged into the services (services/TestDesk.qml); qmllint reads the shipped module.
// qmllint disable unqualified

// Mise en place as the shell runs it (docs/specs/window-tools.md § 3), on the harness's own displays, windows and apps. Steps:
//   a  what is on the desktops: the windows a set can hold, and nothing but their apps and places kept
//   b  the sheet that saves: the windows of the shown desktops checked; a set with a name of its own
//   c  opened with every window there: each back to its place, two zones of a layout in one group, a tile kept for a hidden desktop
//   d  opened with an app to start: its dialog is no window of the set, its window goes to its place; an app that brings nothing and
//      one that is gone are named
//   e  a display that is not there, a desktop that is not there; the lock ends an opening
//   f  the sheet that lists them: open, rename, remove
//   g  a tile that waits for its desktop, given up when the person takes the window elsewhere
// Prints "window-sets-service: PASS" or FAIL and the first failure.
ShellRoot {
    id: root

    property string failure: ""
    property int step: 0
    property string left: ""

    function check(cond: bool, what: string): void {
        console.info("window-sets-service: " + (cond ? "ok " : "BAD ") + what);
        if (!cond && root.failure === "")
            root.failure = what;
    }

    function finish(): void {
        console.info("window-sets-service: " + (root.failure === "" ? "PASS" : "FAIL " + root.failure));
        Qt.quit();
    }

    function wait(ms: int): void {
        root.step++;
        tick.interval = ms;
        tick.restart();
    }

    // The calls since the last look.
    function calls(): string {
        const out = TestDesk.calls.join("; ");
        TestDesk.calls = [];
        console.info("window-sets-service: calls " + out);
        return out;
    }

    function find(item: Item, test: var, out: var): var {
        for (const c of item.children) {
            if (test(c))
                out.push(c);
            root.find(c, test, out);
        }
        return out;
    }

    Connections {
        target: WindowSets

        function onLeftAside(name: string, apps: string): void {
            root.left = name + ": " + apps;
        }
    }

    FloatingWindow {
        id: stage
        implicitWidth: 900
        implicitHeight: 700
        visible: true

        Loader {
            id: sheet
            active: false
            sourceComponent: Popups.kind === "windowsets" ? listing : saving
        }
        Component {
            id: saving
            WindowSetSavePanel {}
        }
        Component {
            id: listing
            WindowSetsPanel {}
        }
    }

    Timer {
        id: tick
        interval: 600
        running: true
        onTriggered: {
            switch (root.step) {
            case 0: {
                if (!Settings.loaded || Popups.kind !== "") {
                    tick.restart();
                    return;
                }
                SessionState.lockConfirmed = false;
                TestDesk.add("a3", "mail", 2, {x: 200, y: 200, w: 800, h: 600});
                TestDesk.add("a1", "files", 1, {x: 0, y: Tokens.menubarHeight, w: 960, h: 1080 - Tokens.menubarHeight});
                TestDesk.add("a2", "web", 1, {x: 960, y: Tokens.menubarHeight, w: 960, h: 1080 - Tokens.menubarHeight});
                TestDesk.add("a4", "web", 3, {x: 2000, y: 100, w: 800, h: 600});
                TestDesk.add("b1", "unknown", 1, {x: 0, y: 0, w: 10, h: 10});
                TestDesk.add("b2", "web", 1, {x: 0, y: 0, w: 10, h: 10}, {parent: TestDesk.at("a2").handle});
                TestDesk.add("b3", "mail", 1, {x: 0, y: 0, w: 10, h: 10}).minimized = true;
                TestDesk.tiles = {a1: {layout: "user-1", zone: 0}, a2: {layout: "user-1", zone: 1}, a3: {place: "right"}};
                const now = WindowSets.windowsNow();
                root.check(now.map(w => w.key).join() === "a3,a1,a2,a4", "a: the windows a set can hold, the back one first: " + now.map(w => w.key).join());
                root.check(JSON.stringify(now[2].place) === '{"app":"web","display":"' + now[2].place.display + '","desktop":1,"frame":[500,0,500,1000],"layout":"user-1","zone":1}', "a: a place: " + JSON.stringify(now[2].place));
                root.check(JSON.stringify(now.map(w => w.place)).indexOf("Private") < 0, "a: no title");
                root.check(now[0].place.desktop === 2 && now[3].place.desktop === 1 && now[3].place.display !== now[0].place.display, "a: each display numbers its desktops");
                Popups.openCentered("windowsetsave", {}, "OFF-1");
                sheet.active = true;
                root.wait(200);
                return;
            }
            case 1: {
                const panel = sheet.item as WindowSetSavePanel;
                root.check(panel.kept.map(w => w.key).join() === "a1,a2,a4", "b: the shown desktops' windows are checked: " + panel.kept.map(w => w.key).join());
                root.check(root.find(panel, c => c.objectName === "windowRow", []).length === 4, "b: a row for each window");
                panel.toggle(panel.windows.find(w => w.key === "a3"));
                const field = root.find(panel, c => c.objectName === "windowSetName", [])[0];
                root.check(field.text === "Mise en Place 1", "b: a name to start from: " + field.text);
                field.text = " ";
                panel.commit();
                root.check(WindowSets.sets.length === 0, "b: no name, no set");
                field.text = "Morning";
                panel.commit();
                sheet.active = false;
                root.check(WindowSets.sets.length === 1 && WindowSets.sets[0].name === "Morning" && WindowSets.sets[0].windows.map(w => w.app).join() === "mail,files,web,web", "b: saved: " + JSON.stringify(WindowSets.sets));
                root.check(JSON.stringify(Settings.windowSets).indexOf("Private") < 0, "b: no title in the settings");
                // Everything moved about, one window in the Dock, one in full screen.
                TestDesk.tiles = {};
                TestDesk.at("a1").desktop = 3;
                TestDesk.at("a2").box = {x: 300, y: 300, w: 400, h: 400};
                TestDesk.at("a4").handle.fullscreen = true;
                TestDesk.close("b3");
                TestDesk.at("a3").minimized = true;
                TestDesk.focusSpace(2);
                root.calls();
                root.check(WindowSets.open("set-1"), "c: it opens");
                root.wait(1500);
                return;
            }
            case 2: {
                const calls = root.calls();
                root.check(calls.indexOf("launch") < 0, "c: nothing to start");
                root.check(calls.indexOf("show 1") === 0, "c: the desktop of the front window of a display shows first");
                root.check(calls.indexOf("move a1 1") >= 0 && calls.indexOf("zone a1 user-1 0;") >= 0 && calls.indexOf("zone a2 user-1 1 with a1") > calls.indexOf("zone a1"), "c: two zones, one group");
                root.check(calls.indexOf("unfull a4") >= 0 && /frame a4 2000,\d+,800,\d+/.test(calls), "c: out of full screen, then its frame");
                root.check(calls.indexOf("restore a3") >= 0 && calls.indexOf("move a3 2") > calls.indexOf("restore a3") && calls.indexOf("frame a3") >= 0 && calls.indexOf("tile a3") < 0 && calls.indexOf("activate a3") < 0, "c: on a hidden desktop, the frame only");
                root.check(root.left === "", "c: nothing left aside");
                TestDesk.focusSpace(2);
                root.wait(600);
                return;
            }
            case 3:
                root.check(root.calls().indexOf("tile a3 right") > 0 && WindowSets.run === null, "c: its tile once the desktop shows");
                // The web's windows are closed, the mail app is gone, and one more app that never shows a window.
                Settings.setWindowSets(WindowSets.sets.concat([{id: "set-2", name: "Two", windows: [
                    {app: "web", display: WindowSets.sets[0].windows[0].display, desktop: 1, frame: [100, 100, 500, 500], place: "left"},
                    {app: "gone", display: "x", desktop: 1, frame: [0, 0, 500, 500]},
                    {app: "slow", display: "x", desktop: 1, frame: [0, 0, 500, 500]}
                ]}]));
                TestDesk.close("a2");
                TestDesk.close("a4");
                TestDesk.close("b2");
                WindowSets.open("set-2");
                root.wait(300);
                return;
            case 4: {
                const calls = root.calls();
                root.check(calls.indexOf("launch web") >= 0 && calls.indexOf("launch slow") >= 0 && calls.indexOf("launch gone") < 0, "d: the missing apps start");
                TestDesk.add("c0", "web", 2, {x: 0, y: 0, w: 100, h: 100}, {parent: TestDesk.at("a1").handle});
                TestDesk.add("c1", "web", 2, {x: 0, y: 0, w: 100, h: 100});
                root.wait(1200);
                return;
            }
            case 5: {
                const calls = root.calls();
                root.check(calls.indexOf("move c1 1") >= 0 && calls.indexOf("tile c1 left") >= 0 && calls.indexOf("c0") < 0 && calls.indexOf("activate") < 0, "d: the window that came is at its place, without the keyboard");
                root.check(root.left === "Two: gone and Slow" || root.left === "Two: gone, Slow" , "d: the others are named: " + root.left);
                root.check(WindowSets.run === null, "d: it is over");
                // A desktop beyond those there are, on the other display; a display that is gone.
                Settings.setWindowSets([{id: "set-3", name: "Three", windows: [
                    {app: "files", display: "gone|9", desktop: 1, frame: [0, 0, 500, 500]},
                    {app: "web", display: WindowSets.sets[0].windows[3].display, desktop: 4, frame: [0, 0, 500, 500]}
                ]}]);
                WindowSets.open("set-3");
                root.wait(1200);
                return;
            }
            case 6: {
                const calls = root.calls();
                root.check(calls.indexOf("output c1 OFF-2") >= 0 && calls.indexOf("move c1 4") > calls.indexOf("output c1") && calls.indexOf("show 4") > calls.indexOf("move c1 4"), "e: a new desktop on its display, shown");
                root.check(TestDesk.desktops[4] === "OFF-2" && calls.indexOf("frame c1 1920,") >= 0, "e: at its place there");
                root.check(calls.indexOf("frame a1 0,") >= 0, "e: a display that is gone gives its places to the main one");
                TestDesk.close("c1");
                TestDesk.close("c0");
                WindowSets.open("set-3");
                SessionState.locked = true;
                root.check(WindowSets.run === null, "e: the lock ends it");
                SessionState.lockConfirmed = true;
                root.check(!WindowSets.open("set-3"), "e: none opens over the lock");
                SessionState.lockConfirmed = false;
                SessionState.locked = false;
                root.calls();
                Settings.setWindowSets([{id: "set-1", name: "One", windows: [{app: "files", display: "x", desktop: 1, frame: [0, 0, 500, 500]}]}, {id: "set-2", name: "Two", windows: [{app: "web", display: "x", desktop: 1, frame: [0, 0, 500, 500]}]}]);
                Popups.openCentered("windowsets", {}, "OFF-1");
                sheet.active = true;
                root.wait(200);
                return;
            }
            case 7: {
                const panel = sheet.item as WindowSetsPanel;
                root.check(root.find(panel, c => c.objectName === "windowSetRow", []).length === 2, "f: a row for each set");
                panel.rename();
                root.check(Popups.kind === "windowsetsave" && Popups.data.id === "set-1", "f: Rename opens its sheet");
                root.wait(200);
                return;
            }
            case 8: {
                const panel = sheet.item as WindowSetSavePanel;
                root.check(panel.renames && panel.windows.length === 0, "f: no window to choose for a name");
                root.find(panel, c => c.objectName === "windowSetName", [])[0].text = "Uno";
                panel.commit();
                root.check(WindowSets.sets.map(s => s.name).join() === "Uno,Two" && Popups.kind === "", "f: renamed");
                Popups.openCentered("windowsets", {}, "OFF-1");
                root.wait(200);
                return;
            }
            case 9: {
                (sheet.item as WindowSetsPanel).remove();
                root.check(Popups.kind === "confirm" && Popups.data.action === "removewindowset" && WindowSets.sets.length === 2, "f: Remove asks first");
                Power.run(Popups.data.action, Popups.data.args);
                root.check(WindowSets.sets.map(s => s.id).join() === "set-2" && Popups.kind === "windowsets", "f: removed, back to the list");
                root.wait(200);
                return;
            }
            case 10:
                (sheet.item as WindowSetsPanel).openCurrent();
                root.check(Popups.kind === "" && WindowSets.run !== null && WindowSets.run.name === "Two", "f: Open closes the sheet and opens the set");
                TestDesk.focusSpace(1);
                Settings.setWindowSets([{id: "set-4", name: "Held", windows: [{app: "mail", display: "x", desktop: 2, frame: [0, 0, 500, 500], place: "left"}, {app: "files", display: "x", desktop: 1, frame: [0, 0, 500, 500]}]}]);
                WindowSets.open("set-4");
                root.wait(1200);
                return;
            case 11:
                root.check(WindowSets.run !== null && WindowSets.run.steps[0].state === "held", "g: a tile waits for its desktop");
                TestDesk.at("a3").desktop = 3;
                root.calls();
                TestDesk.focusSpace(2);
                root.wait(600);
                return;
            case 12:
                root.check(root.calls().indexOf("tile a3") < 0 && WindowSets.run === null, "g: not for a window taken elsewhere meanwhile");
                root.finish();
                return;
            }
        }
    }
}
