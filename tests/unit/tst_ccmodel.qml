import QtQuick
import QtTest
import "../../shell/overlay/controlcenter/Model.js" as Model

TestCase {
    // One rule between two groups of a menu, whatever is hidden between them (audit of January 2027, VQ-006).
    function test_oneRuleBetweenTwoGroups() {
        const words = rows => Model.oneRule(rows.map(r => r === "-" ? {separator: true} : {id: r})).map(r => r.separator ? "-" : r.id).join("");
        compare(words(["a", "-", "-", "b"]), "a-b", "the state line between two rules is hidden");
        compare(words(["-", "a", "-", "b", "-", "-"]), "a-b", "none first or last");
        compare(words(["a", "-", "b"]), "a-b");
        compare(words([]), "");
    }

    name: "ControlCenterModel"

    function net(name, strength, extra) {
        return Object.assign({name: name, strength: strength, secured: true, enterprise: false, connected: false, known: false}, extra || {});
    }

    function test_networksSortedByStrengthConnectedFirst() {
        const out = Model.sortNetworks([net("b", 0.3), net("a", 0.9), net("c", 0.5, {connected: true}), net("d", 0.9)]);
        compare(out.map(n => n.name).join(","), "c,a,d,b");
    }

    function test_networksDedupeAndHidden() {
        const out = Model.sortNetworks([net("x", 0.2), net("x", 0.8), net("", 0.9)]);
        compare(out.length, 1);
        compare(out[0].strength, 0.8);
    }

    function test_connectedDuplicateWins() {
        const out = Model.sortNetworks([net("x", 0.9), net("x", 0.2, {connected: true})]);
        verify(out[0].connected);
    }

    function test_networkActions() {
        compare(Model.networkAction(net("a", 1, {connected: true})), "details", "a click never cuts a connection (U11)");
        compare(Model.networkAction(net("a", 1, {known: true})), "connect");
        compare(Model.networkAction(net("a", 1, {secured: false})), "connect");
        compare(Model.networkAction(net("a", 1)), "password");
        compare(Model.networkAction(net("a", 1, {enterprise: true})), "signin", "Settings has the form");
        compare(Model.networkAction(net("a", 1, {enterprise: true, known: true})), "connect");
        compare([0, 0.33, 0.34, 0.66, 0.67, 1].map(Model.signalKey), ["weak", "weak", "fair", "fair", "strong", "strong"]);
    }

    // The sign-in notification: the network's name is an argument, never an option or markup.
    function test_signInNotice() {
        const argv = Model.signInNotice("“-x\n<b>” needs you to sign in", "a & <b>", "Open");
        compare(argv.slice(0, 5), ["notify-send", "--app-name=Grassfield", "--icon=network-wireless", "--action=default=Open", "--"]);
        compare(argv.length, 7);
        verify(argv[5].indexOf("\n") < 0);
        compare(argv[6], "a &amp; &lt;b&gt;");
    }

    function test_deviceListPairedOnly() {
        const out = Model.sortDevices([
            {name: "Zed", paired: true, connected: false},
            {name: "Unpaired", paired: false, connected: false},
            {name: "Mouse", paired: true, connected: true},
            {name: "Alpha", paired: true, connected: false}
        ]);
        compare(out.map(d => d.name).join(","), "Mouse,Alpha,Zed");
    }

    // M6 (UI audit of 2026-12-12): a list does not re-sort under the pointer. While held, the rows on screen keep their order and
    // take their fresh values, a row gone leaves, a new one comes last; with nothing shown the fresh order is the order.
    function test_holdOrderKeepsTheRowsOnScreen() {
        const shown = Model.sortNetworks([net("a", 0.9), net("b", 0.6), net("c", 0.3)]);
        // c grew strongest and d appeared: sorted, c would jump to the top under the pointer.
        const fresh = Model.sortNetworks([net("a", 0.5), net("b", 0.6), net("c", 0.95), net("d", 0.8)]);
        compare(fresh.map(n => n.name).join(","), "c,d,b,a");
        const held = Model.holdOrder(shown, fresh);
        compare(held.map(n => n.name).join(","), "a,b,c,d", "the order on screen, the new row last");
        compare(held[2].strength, 0.95, "a held row takes its fresh values");
        compare(held[0], fresh[3], "the fresh row objects, not the old ones");
    }

    function test_holdOrderDropsGoneRows() {
        const shown = [net("a", 0.9), net("b", 0.6), net("c", 0.3)];
        const held = Model.holdOrder(shown, [net("c", 0.3), net("a", 0.9)]);
        compare(held.map(n => n.name).join(","), "a,c");
    }

    function test_holdOrderWithNothingShownIsTheFreshOrder() {
        const fresh = [net("x", 0.9), net("y", 0.1)];
        compare(Model.holdOrder([], fresh), fresh);
        compare(Model.holdOrder(null, fresh), fresh);
        compare(Model.holdOrder([net("a", 1)], []).length, 0, "everything gone");
    }

    function test_holdOrderTakesAnyName() {
        // A network's name is anyone's string: one called "constructor" or "__proto__" is a row like the others.
        const shown = [net("constructor", 0.9), net("__proto__", 0.5)];
        const held = Model.holdOrder(shown, [net("__proto__", 0.8), net("constructor", 0.4), net("toString", 0.3)]);
        compare(held.map(n => n.name).join(","), "constructor,__proto__,toString");
    }

    function test_holdOrderByKey() {
        // Two Bluetooth devices may share a name: the key is the device.
        const d1 = {id: 1}, d2 = {id: 2};
        const shown = [{name: "Buds", dev: d2}, {name: "Buds", dev: d1}];
        const fresh = [{name: "Buds", dev: d1, connected: true}, {name: "Buds", dev: d2}];
        const held = Model.holdOrder(shown, fresh, r => r.dev.id);
        compare(held.map(r => r.dev.id).join(","), "2,1");
        verify(held[1].connected);
    }

    function test_batteryPercent() {
        compare(Model.batteryPercent(-1), -1);
        compare(Model.batteryPercent(0.456), 46);
    }

    function test_audioRows() {
        const a = {n: "Speakers"}, b = {n: "HDMI"};
        const out = Model.audioRows([a, b], b, n => n.n);
        compare(out[0].label, "HDMI");
        verify(out[0].isDefault);
        verify(!out[1].isDefault);
    }

    function test_stepIndex() {
        compare(Model.stepIndex(-1, 3, 1), 0);
        compare(Model.stepIndex(-1, 3, -1), 2);
        compare(Model.stepIndex(2, 3, 1), 2);
        compare(Model.stepIndex(0, 3, -1), 0);
        compare(Model.stepIndex(0, 0, 1), -1);
    }

    function test_failReasonKey() {
        compare(Model.failReasonKey(1), "noSecrets");
        compare(Model.failReasonKey(2), "disconnected");
        compare(Model.failReasonKey(3), "failed");
        compare(Model.failReasonKey(4), "timeout");
        compare(Model.failReasonKey(5), "lost");
        compare(Model.failReasonKey(0), "unknown");
        compare(Model.failReasonKey(99), "unknown");
    }

    // Grid with a player: Wi-Fi | DND, Bluetooth | Now Playing (2x2 with one transport button), Airplane |, then a slider module.
    readonly property var grid: [
        {x: 0, y: 0, w: 139, h: 63},      // 0 wifi
        {x: 152, y: 0, w: 139, h: 63},    // 1 calm
        {x: 0, y: 76, w: 139, h: 63},     // 2 bluetooth
        {x: 200, y: 120, w: 40, h: 30},   // 3 transport button (inside the 2x2 at x 152, y 76)
        {x: 0, y: 152, w: 139, h: 63},    // 4 airplane
        {x: 10, y: 228, w: 20, h: 20},    // 5 mute
        {x: 40, y: 228, w: 200, h: 20},   // 6 slider
        {x: 250, y: 228, w: 20, h: 20}    // 7 chevron
    ]

    function test_navTargetVertical() {
        compare(Model.navTarget(grid, 0, 0, 1), 2);
        compare(Model.navTarget(grid, 2, 0, 1), 4);
        compare(Model.navTarget(grid, 1, 0, 1), 3);
        compare(Model.navTarget(grid, 4, 0, 1), 5);
        compare(Model.navTarget(grid, 6, 0, -1), 4);
        compare(Model.navTarget(grid, 0, 0, -1), -1);
        compare(Model.navTarget(grid, 7, 0, 1), -1);
    }

    function test_navTargetHorizontal() {
        compare(Model.navTarget(grid, 0, 1, 0), 1);
        compare(Model.navTarget(grid, 1, -1, 0), 0);
        compare(Model.navTarget(grid, 5, 1, 0), 6);
        compare(Model.navTarget(grid, 6, 1, 0), 7);
        compare(Model.navTarget(grid, 4, 1, 0), -1);
        compare(Model.navTarget(grid, 0, -1, 0), -1);
        compare(Model.navTarget(grid, 99, 1, 0), -1);
    }

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    // Stay Awake, the last toggle, closes the grid: what is left of the row, never one cell (its state is in words).
    function test_closingCols() {
        compare(Model.closingCols(12), 4, "every toggle: a row of its own");
        compare(Model.closingCols(11), 4, "one cell left: a row of its own");
        compare(Model.closingCols(10), 2);
        compare(Model.closingCols(9), 3);
        compare(Model.closingCols(4), 4);
    }

    // Wireless Display never makes the panel a row higher on a small display.
    function test_aTileThatCanBeLeftOut() {
        for (let cells = 0; cells <= 26; cells += 2) {
            verify(Model.spareTile(cells, true), "a display with room");
            const rows = n => Math.ceil((n + Model.closingCols(n)) / 4);
            compare(Model.spareTile(cells, false), rows(cells + 2) === rows(cells), cells + " cells");
        }
    }

    // M6 (UI audit of 2026-12-12): the panel's height glides when a detail opens or closes, a list's height glides when it gains
    // or loses rows (one owner per change, motion.normal on the standard curve; at once under Reduce Motion), and the lists hold
    // their order while the pointer or the keyboard is on them.
    function test_heightsGlide() {
        const cc = source("shell/overlay/QuickSettings.qml");
        verify(/Behavior on height \{\s*enabled: root\.swapping && !Appearance\.reduceMotion/.test(cc), "the panel glides on a swap only");
        verify(cc.indexOf("Appearance.duration(Tokens.motionNormal)") >= 0, "on motion.normal");
        verify(/WifiList \{\s*glide: !root\.swapping\s/.test(cc) && /BluetoothList \{\s*glide: !root\.swapping\s*\}/.test(cc), "the lists glide between swaps");
        for (const f of ["shell/overlay/controlcenter/WifiList.qml", "shell/overlay/controlcenter/BluetoothList.qml"]) {
            const src = source(f);
            verify(/Behavior on height \{\s*enabled: root\.glide && !Appearance\.reduceMotion/.test(src), f + ": its height glides");
            verify(src.indexOf("Model.holdOrder(") >= 0 && /HoverHandler \{\s*id: listHover/.test(src), f + ": held under the pointer");
        }
    }

    // The note under the tiles said "undefined": a call that leaves out a `string` gives that word (visual audit 2027-01, VQ-038).
    function test_theDevGuardsNoteIsGivenItsText() {
        const cc = source("shell/overlay/QuickSettings.qml");
        verify(/function showDevNote\(text: string\)/.test(cc) && (cc.match(/showDevNote\("/g) || []).length > 0, "the note and its calls");
        compare((cc.match(/showDevNote\(\)/g) || []).length, 0, "no call without its text");
    }

    // Quick Settings opens without building what it does not show (audit note): each detail section (Wi-Fi, Bluetooth, Sound,
    // Appearance) is a Loader active only while it is the opened one, and the whole panel is made once in the background
    // after start (its types compiled before the first click), then let go.
    function test_sectionsBuiltWhenOpened() {
        const cc = source("shell/overlay/QuickSettings.qml");
        for (const pair of [["wifi", "WifiList"], ["bluetooth", "BluetoothList"], ["sound", "SoundList"], ["appearance", "AppearanceSection"]]) {
            const re = new RegExp("Loader \\{\\s*width: parent.width\\s*active: root.expanded === \"" + pair[0] + "\"\\s*visible: active\\s*sourceComponent: " + pair[1] + " \\{[^{}]*\\}");
            verify(re.test(cc), pair[1] + " is made only while open");
        }
        const overlay = source("shell/overlay/Overlay.qml");
        const pre = overlay.substring(overlay.indexOf("id: prewarm\n"));
        verify(pre.indexOf("asynchronous: true") >= 0 && pre.indexOf("sourceComponent: quickSettings") >= 0, "made in the background");
        verify(pre.indexOf("onLoaded: Qt.callLater(() => prewarm.active = false)") >= 0, "and let go");
        verify(/id: prewarmDelay[\s\S]{0,200}win\.modelData === Screens\.list\[0\]/.test(overlay), "once, on the first output");
    }
}
