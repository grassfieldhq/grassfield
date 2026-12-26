import QtQuick
import QtTest
import "../../shell/menubar/StatusLogic.js" as Logic

// Pure decisions of the menu bar's status area: which tray items get a slot, what a press does (StatusNotifierItem
// semantics), the accessible name, when Now Playing shows, and which items crowding hides.
TestCase {
    name: "StatusLogic"

    function item(over) {
        return Object.assign({id: "app", title: "App", tooltipTitle: "", icon: "image://icon/app", status: 1, hasMenu: true, onlyMenu: false}, over || {});
    }

    // L-12: one Window menu, and no window in it twice.
    function test_joinedWindowMenu() {
        const w = t => ({text: t, ref: {}});
        const own = [{text: "Minimize"}, {separator: true}, {text: "Bring All to Front"}, {separator: true}, w("A"), w("B")];
        const texts = rows => rows.map(r => r.separator ? "-" : r.text).join(" ");
        compare(texts(Logic.joinedWindowMenu([], own)), "Minimize - Bring All to Front - A B");
        compare(texts(Logic.joinedWindowMenu([{text: "New"}, {text: "A"}], own)), "New A - Minimize - Bring All to Front - A B", "one is missing: ours stay");
        compare(texts(Logic.joinedWindowMenu([{text: "New"}, {text: "B"}, {text: "A"}], own)), "New B A - Minimize - Bring All to Front");
        compare(texts(Logic.joinedWindowMenu([{text: "New"}], [{text: "Minimize"}])), "New - Minimize");
    }

    function test_traySlots() {
        verify(Logic.trayShown(item()));
        verify(Logic.trayShown(item({status: 2})), "NeedsAttention is shown");
        verify(!Logic.trayShown(item({status: 0})), "Passive is hidden");
        verify(!Logic.trayShown(item({icon: ""})), "no icon: a phantom slot");
        verify(!Logic.trayShown(null));
        verify(!Logic.trayShown(undefined));
        verify(!Logic.trayShown("chrome_status_icon_1"), "an id string is not an item");
    }

    function test_attention() {
        verify(Logic.needsAttention(item({status: 2})));
        verify(!Logic.needsAttention(item()));
        verify(!Logic.needsAttention(null));
    }

    function test_clickSemantics() {
        // Not ItemIsMenu: the primary click is Activate, the menu is the context menu.
        compare(Logic.clickAction(item(), "left"), "activate");
        compare(Logic.clickAction(item(), "right"), "menu");
        compare(Logic.clickAction(item(), "middle"), "secondary");
        // ItemIsMenu: the primary click opens the menu.
        compare(Logic.clickAction(item({onlyMenu: true}), "left"), "menu");
        // ItemIsMenu without a menu: nothing to open, Activate.
        compare(Logic.clickAction(item({onlyMenu: true, hasMenu: false}), "left"), "activate");
        // No menu at all: the context click does nothing.
        compare(Logic.clickAction(item({hasMenu: false}), "right"), "none");
        compare(Logic.clickAction(null, "left"), "none");
    }

    function test_hoverTracks() {
        verify(Logic.hoverTracks("system"), "the Grassfield menu tracks the pointer");
        verify(Logic.hoverTracks("network") && Logic.hoverTracks("volume") && Logic.hoverTracks("battery"), "status menus track");
        verify(Logic.hoverTracks("tray") && Logic.hoverTracks("input") && Logic.hoverTracks("screenshare"), "tray, input and screen share menus track");
        verify(!Logic.hoverTracks("controlcenter"), "Quick Settings stays open");
        verify(!Logic.hoverTracks("nowplaying"), "Now Playing stays open");
        verify(!Logic.hoverTracks("ongoing"), "the In Progress popover stays open");
        verify(!Logic.hoverTracks("") && !Logic.hoverTracks(undefined), "no popup, no tracking");
    }

    function test_opensMenu() {
        verify(Logic.opensMenu(item()));
        verify(!Logic.opensMenu(item({hasMenu: false})));
        verify(!Logic.opensMenu(null));
    }

    function test_accessibleName() {
        compare(Logic.accessibleName(item({title: " Steam "})), "Steam");
        compare(Logic.accessibleName(item({title: "", tooltipTitle: "Tip"})), "Tip");
        compare(Logic.accessibleName(item({title: "  ", tooltipTitle: "", id: "chrome_status_icon_1"})), "chrome_status_icon_1");
        compare(Logic.accessibleName(null), "");
    }

    function test_nowPlaying() {
        verify(Logic.nowPlayingShown(true, true, true, ""), "playing");
        verify(Logic.nowPlayingShown(true, true, false, "Song"), "paused with a track");
        verify(!Logic.nowPlayingShown(true, true, false, ""), "a player with no track");
        verify(!Logic.nowPlayingShown(true, false, true, "Song"), "no player");
        verify(!Logic.nowPlayingShown(false, true, true, "Song"), "turned off in Settings");
    }

    function keys(hidden) {
        return Object.keys(hidden).sort().join(",");
    }

    function bar(widths) {
        return widths.map((w, i) => ({key: "k" + i, width: w, optional: i < 3}));
    }

    function test_crowdingNothingHiddenWhenItFits() {
        compare(keys(Logic.hiddenItems(100, bar([20, 20, 20, 20, 20]), 0)), "");
        compare(keys(Logic.hiddenItems(120, bar([20, 20, 20, 20, 20]), 4)), "");
    }

    function test_crowdingHidesFromTheLeft() {
        // 100 needed, 80 available: the leftmost optional goes first.
        compare(keys(Logic.hiddenItems(80, bar([20, 20, 20, 20, 20]), 0)), "k0");
        compare(keys(Logic.hiddenItems(60, bar([20, 20, 20, 20, 20]), 0)), "k0,k1");
        compare(keys(Logic.hiddenItems(40, bar([20, 20, 20, 20, 20]), 0)), "k0,k1,k2");
    }

    function test_crowdingNeverHidesMandatory() {
        // Only the two mandatory items remain, they stay even when they do not fit.
        compare(keys(Logic.hiddenItems(10, bar([20, 20, 20, 20, 20]), 0)), "k0,k1,k2");
    }

    function test_crowdingStopsAsSoonAsItFits() {
        // Widths differ: dropping the first (30) is enough for 100 -> 70.
        compare(keys(Logic.hiddenItems(75, bar([30, 10, 10, 25, 25]), 0)), "k0");
    }

    function test_crowdingCountsTheGap() {
        // 5 items of 20 plus a gap of 2 each = 110: 105 available hides one.
        compare(keys(Logic.hiddenItems(105, bar([20, 20, 20, 20, 20]), 2)), "k0");
    }

    function test_crowdingEmpty() {
        compare(keys(Logic.hiddenItems(0, [], 0)), "");
    }

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    // The Screen Capture item (menubar.showScreenCapture, owner 2026-11-07), wired as no pure function carries it: an optional
    // status item (crowding hides it first among the optional ones it precedes), shown only when the setting is on, named for
    // assistive technology, and opening the capture toolbar on its own bar's display through shell.qml.
    function test_screenCaptureItemWiring() {
        const bar = source("shell/menubar/MenuBar.qml");
        verify(bar.indexOf('if (Settings.menubarShowScreenCapture)\n                    list.push({key: "capture", width: statusIconWidth, optional: true});') >= 0, "an optional status item");
        verify(bar.indexOf("visible: Settings.menubarShowScreenCapture && !win.hiddenStatus.capture") >= 0, "the setting and crowding");
        verify(bar.indexOf('accessibleName: qsTr("Screen Capture")') >= 0, "its accessible name");
        verify(bar.indexOf('onActivated: root.captureRequested(win.screen ? win.screen.name : "")') >= 0, "its bar's display");
        verify(bar.indexOf("active: root.captureActive") >= 0, "lit while the toolbar is open");
        const shell = source("shell/shell.qml");
        // The toolbar sits in a LazyLoader (ADR-0056 D-6): root.captureSurface is its item, null until it is loaded.
        verify(shell.indexOf("captureActive: root.captureSurface ? root.captureSurface.open : false") >= 0, "lit while the toolbar is open, off while unloaded");
        verify(shell.indexOf("onCaptureRequested: screen => {\n            if (root.captureSurface)\n                root.captureSurface.openOn(screen);\n        }") >= 0,
            "opens on its bar's display, once the toolbar is loaded");
        const capture = source("shell/capture/Capture.qml");
        // It only opens (review of e134ded6): the open toolbar covers its display and takes every click there, so the bar never gets
        // a second one; Esc or the toolbar's Close button dismisses it. No hide() in openOn.
        const body = capture.substring(capture.indexOf("function openOn("), capture.indexOf("\n    }\n", capture.indexOf("function openOn(")));
        verify(body.length > 0 && body.indexOf("hide()") < 0, "openOn never closes");
        verify(body.indexOf("if (open)\n            return;") >= 0, "an open toolbar is left as it is");
        verify(capture.indexOf("screenName = ScreenChoice.pick(requestedScreen, Compositor.activeScreenName, Screens.names);") >= 0,
            "the named display, else the active one");
        verify(capture.indexOf("requestedScreen = screen;\n        show();\n        requestedScreen = \"\";") >= 0, "through show(), the one opener");
        verify(capture.indexOf('if (SessionState.refuses("capture"))') >= 0, "never over the lock screen");
    }

    // A11-45: as soon as an item is hidden the overflow item that holds it takes its own room.
    function test_theOverflowTakesItsRoom() {
        const items = [{key: "a", width: 30, optional: true}, {key: "b", width: 30, optional: true}, {key: "c", width: 30, optional: true}, {key: "sys", width: 50, optional: false}];
        compare(Logic.hiddenItems(140, items, 0, 30), {}, "all fit: no overflow item, no room for it");
        compare(Logic.hiddenItems(130, items, 0, 30), {a: true, b: true}, "one too many: two go, the overflow item comes");
        compare(Logic.hiddenItems(130, items, 0), {a: true});
        compare(Logic.hiddenItems(10, items, 0, 30), {a: true, b: true, c: true}, "the system's own stay");
    }

    // L-12: the app's own Window menu, whatever its language; the last one of that name; none for an app without.
    function test_windowMenuAt() {
        compare(Logic.windowMenuAt(["File", "Edit", "Tools", "Window", "Help"], "Window"), 3);
        compare(Logic.windowMenuAt(["Fichier", "Fenêtre", "Aide"], "Window"), 1);
        compare(Logic.windowMenuAt(["Datei", " Fenster "], "Fenêtre"), 1);
        compare(Logic.windowMenuAt(["File", "Edit", "Help"], "Window"), -1);
        compare(Logic.windowMenuAt([], "Window"), -1);
        compare(Logic.windowMenuAt(undefined, ""), -1);
    }

    // S1-07: a touchpad's small amounts add up to a notch, a wheel's notch is one, and turning back starts from nothing.
    function test_wheelNotches() {
        const gesture = deltas => {
            const out = [];
            let rest = 0;
            for (const d of deltas) {
                const n = Logic.wheelNotches(rest, d);
                rest = n.rest;
                if (n.delta !== 0)
                    out.push(n.delta);
            }
            return out;
        };
        compare(gesture([120]), [120]);
        compare(gesture([-120, -120]), [-120, -120]);
        compare(gesture(Array(20).fill(12)), [120, 120], "twenty small events are two steps, not twenty");
        compare(gesture([15, 15, 15]), []);
        compare(gesture([100, -30, -90]), [-120]);
        compare(gesture([300]), [240]);
        compare(gesture([0, 0]), []);
    }

    // A symbolic theme icon follows the bar's text colour; an app's pixels and coloured icons stay as they are.
    function test_symbolicIcon() {
        verify(Logic.symbolicIcon("image://icon/pods-buds-symbolic"));
        verify(Logic.symbolicIcon("image://icon/pods-buds-symbolic?path=/opt/pods/icons"));
        verify(!Logic.symbolicIcon("image://icon/discord"));
        verify(!Logic.symbolicIcon("image://icon/symbolic-tool"));
        verify(!Logic.symbolicIcon("image://qspixmap/voxtype/1"), "an app's pixels");
        verify(!Logic.symbolicIcon(""));
        verify(!Logic.symbolicIcon(undefined));
    }
}
