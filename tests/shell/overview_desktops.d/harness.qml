pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.overview
import qs.platform
import qs.services

// TestWins is the harness's own singleton, staged into the overview module (overview/TestWins.qml); qmllint reads the shipped module.
// qmllint disable unqualified

// The real Overview (shell/overview, staged by tests/shell/overview_desktops.sh with a PanelWindow stand-in, the active
// workspace's windows and the output's desktops given by the harness), offscreen, in thumbnail mode:
//   - R-7.7: the windows glide one after another (the third in reading order starts after the first), the row comes down;
//   - § 6.4: the row names the desktops ("Desktop N" by position, a Split View desktop after its apps), the current one wears the
//     horizon line; a name given in place is kept, follows its desktop (its id) when the desktops before it go, gives way to the
//     default when emptied or set to the default label, is dropped when the platform reports its desktop removed; Esc keeps the
//     old name; a Split View desktop is not renamable;
//   - R-8.3: Up enters the row on the current desktop's miniature, Down goes to its name, Return there opens the field, Down
//     again leaves the row;
//   - design-system section 8, New desktop: the desktop made with + grows into place and its name field opens.
// Prints "overview-desktops: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int step: 0
    property var win: null
    property bool done: false
    property real staggerGap: 0
    property real growMin: 1
    property real at: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    function w(addr: string, x: real, y: real): var {
        return {address: addr, x: x, y: y + 30, w: 640, h: 400, title: "Window " + addr, appId: "test." + addr, toplevel: null, workspaceId: 1, floating: true, fullscreen: false, tags: []};
    }

    function desk(id: int, number: int, active: bool, split: bool): var {
        return {id: id, name: String(id), active: active, split: split, number: number, windowCount: 0, appIds: split ? ["notes", "mail"] : [], windows: [], screenW: 1920, screenH: 1080};
    }

    Overview {
        id: ov
    }

    function find(item: Item, test: var, out: var): var {
        for (const c of item.children) {
            if (test(c))
                out.push(c);
            root.find(c, test, out);
        }
        return out;
    }
    function thumbs(): var {
        const out = {};
        for (const t of root.find(root.win.contentItem, c => c.key !== undefined && c.tx !== undefined && c.realX !== undefined, []))
            out[t.key] = t;
        return out;
    }
    // The row's tiles by desktop id ("plus" for the add button).
    function tiles(): var {
        const out = {};
        for (const t of root.find(root.win.contentItem, c => c.desk !== undefined && c.tileLabel !== undefined, []))
            out[t.isPlus ? "plus" : String(t.desk.id)] = t;
        return out;
    }
    function named(item: Item, name: string): var {
        const all = root.find(item, c => c.objectName === name, []);
        return all.length > 0 ? all[0] : null;
    }
    function labelOf(id: int): string {
        const t = root.tiles()[String(id)];
        const text = t ? root.named(t, "desktopName") : null;
        return text ? text.text : "<none>";
    }

    function finish(): void {
        if (root.done)
            return;
        root.done = true;
        Settings.setDesktopNames({});
        console.log(root.failures.length === 0 ? "overview-desktops: PASS" : "overview-desktops: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    Timer {
        interval: 60000
        running: true
        onTriggered: {
            root.check("finished in time (step " + root.step + ")", false);
            root.finish();
        }
    }

    // While the overview opens: how far the first window in reading order is ahead of the third (R-7.7, the stagger).
    FrameAnimation {
        id: sampler
        onTriggered: {
            if (!root.win || root.win.progress >= 1)
                return;
            const t = root.thumbs();
            if (t.A && t.C)
                root.staggerGap = Math.max(root.staggerGap, t.A.zoom - t.C.zoom);
            const grown = root.tiles()["4"];
            if (grown)
                root.growMin = Math.min(root.growMin, grown.grow);
        }
    }

    FrameAnimation {
        id: growSampler
        onTriggered: {
            const grown = root.win ? root.tiles()["4"] : null;
            if (grown)
                root.growMin = Math.min(root.growMin, grown.grow);
        }
    }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            const c = ov;
            if (root.step === 0) {
                Settings.setDesktopNames({});
                TestWins.spaces = [root.desk(1, 1, true, false), root.desk(2, 2, false, false), root.desk(3, 3, false, false), root.desk(7, 0, false, true)];
                TestWins.list = [root.w("A", 100, 100), root.w("B", 900, 100), root.w("C", 500, 500)];
                sampler.running = true;
                ov.show();
                root.step = 1;
                return;
            }
            if (root.step === 1) {
                root.win = ov.windowOf("A");
                if (!root.win || root.win.progress < 1)
                    return;
                root.check("the windows glide one after another (gap " + root.staggerGap.toFixed(2) + ")", root.staggerGap > 0.1);
                root.check("the row is down", root.win.rowProgress === 1);
                root.check("Desktop N by position", root.labelOf(1) === "Desktop 1" && root.labelOf(2) === "Desktop 2" && root.labelOf(3) === "Desktop 3");
                root.check("a Split View desktop after its apps (" + root.labelOf(7) + ")", root.labelOf(7).indexOf(" and ") > 0);
                const t = root.tiles();
                root.check("the current desktop wears the horizon line", root.named(t["1"], "desktopHorizon").visible && !root.named(t["2"], "desktopHorizon").visible);
                root.check("no ring on the current desktop until the keyboard is there", !root.named(t["1"], "desktopRing").visible);
                // Cahier section 6.4: every window with its app's name; the marked one with its title.
                c.selected = "A";
                const names = root.find(root.win.contentItem, l => l.objectName === "windowName", []);
                const shown = names.filter(l => l.visible).map(l => l.key + ":" + l.title).sort().join(" ");
                root.check("every window wears its app's name (" + shown + ")", names.length === 3 && names.every(l => l.visible && l.appName !== "" && l.title === (l.key === "A" ? "Window A" : l.appName)));
                root.check("a name is no wider than its window", names.every(l => l.key === "A" || l.width <= root.win.placedMap[l.key].w));
                root.check("no name over another", names.every((l, i) => names.every((o, j) => i === j || l.x + l.width <= o.x || o.x + o.width <= l.x || l.y + l.height <= o.y || o.y + o.height <= l.y)));
                // R-8.3: Up from the windows enters the row on the current desktop; Down goes to its name.
                c.arrow("up");
                root.check("Up enters the row", c.spaceFocus === 0 && c.spaceRow === "thumb" && root.named(t["1"], "desktopRing").visible);
                c.arrow("right");
                c.arrow("right");
                c.arrow("down");
                root.check("Down goes to the name (" + c.spaceRow + ")", c.spaceFocus === 2 && c.spaceRow === "name" && root.named(t["3"], "desktopNameRing").visible);
                c.activateSelection();
                root.step = 2;
                root.at = Date.now();
                return;
            }
            if (root.step === 2) {
                if (Date.now() - root.at < 150)
                    return;
                const t = root.tiles();
                const field = root.named(t["3"], "desktopNameField");
                root.check("Return on the name opens the field", root.win.renamingId === 3 && field && field.visible);
                root.check("the field holds the name, selected", field && field.text === "Desktop 3" && field.selectedText === "Desktop 3");
                root.check("the controller keeps the overview open", c.open && c.stage === "open");
                field.text = "  Mail  ";
                root.win.commitRename(field.text);
                root.check("the name is kept", root.labelOf(3) === "Mail" && Settings.desktopNames["3"] === "Mail");
                root.check("the field closed", root.win.renamingId === 0 && !field.visible);
                // Desktop 1 goes and desktop 5 comes: the named desktop moves from third to second place and is still Mail; the
                // others are named by their new positions.
                TestWins.spaces = [root.desk(2, 1, true, false), root.desk(3, 2, false, false), root.desk(5, 3, false, false)];
                root.step = 3;
                root.at = Date.now();
                return;
            }
            if (root.step === 3) {
                if (Date.now() - root.at < 300)
                    return;
                root.check("the name follows its desktop (" + root.labelOf(3) + ")", root.labelOf(3) === "Mail");
                root.check("the others by position", root.labelOf(2) === "Desktop 1" && root.labelOf(5) === "Desktop 3");
                // Esc keeps the old name; nothing gives the default back; the default label is not a name.
                root.win.startRenameId(3);
                root.win.cancelRename();
                root.check("Esc keeps the name", root.labelOf(3) === "Mail" && root.win.renamingId === 0);
                root.win.startRenameId(5);
                root.win.commitRename("Desktop 3");
                root.check("the default label is no name", Settings.desktopNames["5"] === undefined && root.labelOf(5) === "Desktop 3");
                root.win.startRenameId(3);
                root.win.commitRename("   ");
                root.check("empty: the default back (" + root.labelOf(3) + ")", root.labelOf(3) === "Desktop 2" && Settings.desktopNames["3"] === undefined);
                root.win.startRenameId(3);
                root.win.commitRename("Projets");
                // A named desktop is one Hyprland is asked to keep, empty or not (audit of 2026-12-24, U6).
                root.check("Hyprland keeps the named desktop", Compositor.keptDesktops.indexOf(3) >= 0 && Compositor.nextSpaceId() > 3);
                // Removed by the person, empty and not in front: its name goes. Not the one in front, nor one with windows.
                const mail = root.win.desktopById(3);
                Desktops.remove(Object.assign({}, mail, {active: true, windows: []}));
                Desktops.remove(Object.assign({}, mail, {active: false, windows: [{}]}));
                root.check("a desktop in use is not removed", Settings.desktopNames["3"] === "Projets");
                Desktops.remove(Object.assign({}, mail, {active: false, windows: []}));
                root.check("a removed desktop's name goes", Settings.desktopNames["3"] === undefined && root.labelOf(3) === "Desktop 2" && Compositor.keptDesktops.indexOf(3) < 0);
                root.win.startRenameId(5);
                root.win.commitRename("Notes");
                root.check("the name stays", Settings.desktopNames["5"] === "Notes");
                // A Split View desktop is not renamable.
                TestWins.spaces = TestWins.spaces.concat([root.desk(9, 0, false, true)]);
                root.step = 4;
                root.at = Date.now();
                return;
            }
            if (root.step === 4) {
                if (Date.now() - root.at < 200)
                    return;
                root.win.startRenameId(9);
                root.check("a Split View desktop keeps its apps' name", root.win.renamingId === 0);
                // Down twice from a miniature leaves the row.
                c.spaceFocus = 0;
                c.spaceScreen = root.win.screenName;
                c.spaceRow = "thumb";
                c.arrow("down");
                c.arrow("down");
                root.check("Down twice leaves the row", c.spaceFocus === -1);
                // "+": the new desktop grows into place and its name field opens (the harness gives the new desktop).
                root.win.grownId = 4;
                root.win.pendingRenameId = 4;
                root.growMin = 1;
                growSampler.running = true;
                TestWins.spaces = TestWins.spaces.concat([root.desk(4, 4, false, false)]);
                root.step = 5;
                root.at = Date.now();
                return;
            }
            if (root.step === 5) {
                if (Date.now() - root.at < 600)
                    return;
                growSampler.running = false;
                const t = root.tiles();
                root.check("the new desktop grew (from " + root.growMin.toFixed(2) + ")", root.growMin < 0.9 && t["4"] && t["4"].grow === 1);
                root.check("its name field opened", root.win.renamingId === 4);
                // The overview closes with the field open: the name it holds is kept.
                const field = root.named(t["4"], "desktopNameField");
                if (field)
                    field.text = "Musique";
                root.win.renameText = "Musique";
                ov.requestClose();
                root.step = 6;
                root.at = Date.now();
                return;
            }
            if (root.step === 6) {
                if (ov.open && Date.now() - root.at < 5000)
                    return;
                root.check("closing keeps the open field's name", Settings.desktopNames["4"] === "Musique");
                root.finish();
            }
        }
    }
}
