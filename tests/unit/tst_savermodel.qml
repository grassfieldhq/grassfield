import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/saver/SaverModel.js" as SaverModel

// The screen saver's pure logic (ADR-0032, shell/saver/SaverModel.js): when it is armed, which saver, the clock's format,
// where the clocks stand, how far the drift has gone and what the wallpaper saver draws; and, read from the sources, the
// saver's wiring of the UI audit of 2026-12-09, 10.3 (banners held, nothing moving while the displays are off, the stepped
// drift, both clocks moving, the lock's tokens, the window's name).
TestCase {
    id: testCase
    name: "SaverModel"

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        return xhr.responseText;
    }

    function test_armed() {
        verify(SaverModel.armed(600, false, false, false));
        verify(!SaverModel.armed(0, false, false, false), "a delay of 0 is never");
        verify(!SaverModel.armed(600, true, false, false), "never while locked");
        verify(!SaverModel.armed(600, false, true, false), "an application's inhibitor keeps it off");
        verify(!SaverModel.armed(600, false, false, true), "not while re-arming for a new delay");
        verify(!SaverModel.armed(SaverModel.MAX_SECONDS + 60, false, false, false), "beyond the settings' range");
        verify(SaverModel.armed(SaverModel.MAX_SECONDS, false, false, false));
    }

    function test_kindOf() {
        compare(SaverModel.kindOf("clock"), "clock");
        compare(SaverModel.kindOf("slideshow"), "slideshow");
        compare(SaverModel.kindOf("wallpaperClock"), "wallpaperClock");
        // ADR-0040 step 9: the moving Grassfield artwork.
        compare(SaverModel.kindOf("moving"), "moving");
        compare(SaverModel.kindOf("aerial"), "artwork", "an unknown kind shows the artwork");
        compare(SaverModel.kindOf(undefined), "artwork");
    }

    function test_folderOf() {
        compare(SaverModel.folderOf("", "/home/u/Pictures"), "/home/u/Pictures");
        compare(SaverModel.folderOf("/home/u/Photos", "/home/u/Pictures"), "/home/u/Photos");
        compare(SaverModel.folderOf(undefined, "/home/u/Pictures"), "/home/u/Pictures");
    }

    function test_clockFormat() {
        compare(SaverModel.clockFormat("h:mm AP"), "h:mm");
        compare(SaverModel.clockFormat("HH:mm"), "H:mm");
        compare(SaverModel.clockFormat(""), "H:mm");
        compare(SaverModel.clockFormat("h:mm AP", "24"), "H:mm", "Settings > Date & Time wins over the region");
        compare(SaverModel.clockFormat("HH:mm", "12"), "h:mm");
    }

    // The clock alone stays inside the screen with its margin, and moves every minute.
    function test_clockPlace() {
        const seen = {};
        for (let minute = 29000000; minute < 29000120; minute++) {
            const p = SaverModel.clockPlace(minute, 1920, 1080, 400, 150, 48);
            verify(p.x >= 48 && p.x <= 1920 - 400 - 48, "x inside at minute " + minute);
            verify(p.y >= 48 && p.y <= 1080 - 150 - 48, "y inside at minute " + minute);
            seen[p.x + "," + p.y] = true;
        }
        verify(Object.keys(seen).length > 100, "two hours give more than 100 places");
        const a = SaverModel.clockPlace(29000000, 1920, 1080, 400, 150, 48);
        const b = SaverModel.clockPlace(29000001, 1920, 1080, 400, 150, 48);
        verify(a.x !== b.x || a.y !== b.y, "the next minute moves it");
        compare(SaverModel.clockPlace(29000000, 1920, 1080, 400, 150, 48), a, "the same minute, the same place");
        // A box larger than the screen stays at the margin.
        compare(SaverModel.clockPlace(5, 300, 200, 400, 300, 48), {x: 48, y: 48});
    }

    function test_backdrop() {
        compare(SaverModel.backdrop({file: "/c/prepared/a.jpg"}, {source: "folder"}), {kind: "picture", file: "/c/prepared/a.jpg", color: ""});
        compare(SaverModel.backdrop({file: ""}, {source: "color", color: "#336699"}), {kind: "color", file: "", color: "#336699"});
        compare(SaverModel.backdrop(undefined, {source: "builtin"}), {kind: "art", file: "", color: ""});
        compare(SaverModel.backdrop(undefined, undefined), {kind: "art", file: "", color: ""});
    }

    // Start Screen Saver (Saver.start): shown at once; the first input ends it; the next idle saver still shows.
    function test_startedByHandThenDismissedLeavesTheNextIdleSaverFree() {
        let s = SaverModel.afterStart();
        verify(SaverModel.isShown(s, false), "shown without the idle delay");
        s = SaverModel.afterDismiss(s, false);
        verify(!SaverModel.isShown(s, false), "a key ends it");
        verify(!s.dismissed, "the monitor was not idle: nothing stays dismissed");
        verify(SaverModel.isShown(s, true), "the next idle period shows the saver");
    }

    function test_dismissingAnIdleSaverStaysDismissedUntilActivity() {
        let s = SaverModel.afterDismiss({byHand: false, dismissed: false}, true);
        verify(!SaverModel.isShown(s, true), "ended at once, before the monitor sees the activity");
        s = SaverModel.afterActivity();
        verify(!SaverModel.isShown(s, false));
        verify(SaverModel.isShown(s, true), "the next idle period shows it");
        // Started by hand while the monitor also says idle: the same.
        s = SaverModel.afterDismiss(SaverModel.afterStart(), true);
        verify(!SaverModel.isShown(s, true));
        compare(SaverModel.afterDismiss(s, true), s, "nothing shown: nothing to dismiss");
    }

    function test_pointerMoveEndsAHandStartedSaver() {
        verify(!SaverModel.pointerEnds(null, 10, 20), "the first position is where the pointer already was");
        verify(!SaverModel.pointerEnds({x: 10, y: 20}, 10, 20), "the same place again");
        verify(SaverModel.pointerEnds({x: 10, y: 20}, 11, 20));
        verify(SaverModel.pointerEnds({x: 10, y: 20}, 10, 19));
    }

    function test_driftPhase() {
        const period = 40000;
        compare(SaverModel.driftPhase(0, period), 0, "the pan starts at rest");
        fuzzyCompare(SaverModel.driftPhase(period / 2, period), 1, 1e-9, "fully out halfway");
        fuzzyCompare(SaverModel.driftPhase(period / 4, period), 0.5, 1e-9);
        fuzzyCompare(SaverModel.driftPhase(period, period), 0, 1e-9, "back at the end");
        fuzzyCompare(SaverModel.driftPhase(period + period / 4, period), SaverModel.driftPhase(period / 4, period), 1e-9, "periodic");
        fuzzyCompare(SaverModel.driftPhase(-period / 4, period), SaverModel.driftPhase(3 * period / 4, period), 1e-9);
        compare(SaverModel.driftPhase(1000, 0), 0, "no period, no pan");
        // One step of saver.driftFrameMs at the fastest point moves an edge of a 1920 px display by under a pixel.
        let fastest = 0;
        for (let t = 0; t < period; t += Tokens.saverDriftFrameMs)
            fastest = Math.max(fastest, Math.abs(SaverModel.driftPhase(t + Tokens.saverDriftFrameMs, period) - SaverModel.driftPhase(t, period)));
        verify((Tokens.saverDriftScale - 1) * fastest * 1920 / 2 < 1, "under 1 px a step");
    }

    function test_driftStep() {
        compare(SaverModel.driftStep(0, 100, 40000), 100);
        compare(SaverModel.driftStep(39950, 100, 40000), 50, "wraps into the period");
        compare(SaverModel.driftStep(100, 100, 0), 0);
    }

    // The saver's tokens are the lock's (refs), and the drift steps on the moving artwork's period.
    function test_tokensAreTheLocks() {
        compare(Tokens.saverClockSize, Tokens.lockClockSize);
        compare(Tokens.saverDateSize, Tokens.lockDateSize);
        compare(Tokens.saverDateWeight, Tokens.lockDateWeight);
        compare(Tokens.saverWallpaperDimOpacity, Tokens.lockDimOpacity);
        compare(Tokens.saverDriftFrameMs, 100);
    }

    // The lines of Saver.qml that decide what shows while a lock starts, run beside the UI's own chain: the state the security process
    // publishes (LockClient), SessionState bound to it one property at a time as shell.qml does, in either order. The saver never
    // hides between "unlocked" and "locked" (the desktop showed there: the audit of 2026-12-24, A1-13).
    function test_theSaverStaysUntilTheLockHolds_data() {
        return [{tag: "locked first", first: "locked"}, {tag: "lockStarting first", first: "lockStarting"}];
    }

    function test_theSaverStaysUntilTheLockHolds(data) {
        const saver = source("shell/saver/Saver.qml");
        const line = re => {
            const m = re.exec(saver);
            verify(m !== null, String(re));
            return m[0].replace(/SessionState\./g, "session.").replace(/LockClient\./g, "client.");
        };
        const second = data.first === "locked" ? "lockStarting" : "locked";
        const text = "import QtQuick\nimport \"" + Qt.resolvedUrl("../../shell/lib/LockState.js") + "\" as LockState\nItem {\nid: root\n"
            + "property bool dismissed: false\nproperty bool startedByHand: false\nproperty var seen: []\nproperty var slideFiles: ({})\nproperty alias client: client\n"
            + "QtObject { id: monitor; property bool enabled: !session.locked; property bool isIdle: true }\n"
            + "QtObject { id: client; property bool known: true; property bool stale: false; property string state: 'unlocked'\n"
            + "readonly property bool locked: LockState.uiLocked(known, stale, state, false)\nreadonly property bool lockStarting: LockState.uiLockStarting(known, stale, state) }\n"
            + "QtObject { id: session; property bool locked: false; property bool lockStarting: false }\n"
            + "Binding { target: session; property: '" + data.first + "'; value: client." + data.first + " }\n"
            + "Binding { target: session; property: '" + second + "'; value: client." + second + " }\n"
            + line(/^ *property bool wasShown: false$/m) + "\n" + line(/^ *readonly property bool shown: .*$/m) + "\n"
            + "onShownChanged: { root.seen.push(shown); " + line(/root\.wasShown = shown;/) + " }\n"
            + "Component.onCompleted: root.wasShown = root.shown\n}";
        const rig = Qt.createQmlObject(text, testCase, "SaverUntilTheLockHolds");
        verify(rig.shown, "idle: the saver shows");
        rig.seen = [];
        rig.client.state = "locking";
        verify(rig.shown);
        compare(rig.seen, [], "it never hid while the lock was asked for");
        rig.client.state = "locked";
        verify(!rig.shown, "the lock holds");
        rig.client.state = "unlocked";
        rig.destroy();
    }

    function test_viewWiring() {
        const view = source("shell/saver/SaverView.qml");
        verify(view.indexOf("readonly property bool drifting: active && !paused && !Settings.reduceMotion") >= 0, "no drift and no moving artwork while the displays are off");
        verify(view.indexOf("enabled: root.active && !root.paused") >= 0, "the clock is held while the displays are off");
        verify(view.indexOf("SequentialAnimation on phase") < 0 && view.indexOf("Easing.InOutSine") < 0, "the drift is not redrawn every frame");
        verify(/Timer \{\s*interval: Tokens\.saverDriftFrameMs/.test(view), "the drift steps on a Timer");
        verify(/id: wallpaperTime\s+readonly property var place: root\.clockPlace\(width, height\)/.test(view), "the wallpaper's clock moves");
        verify(/id: lone\s+readonly property var place: root\.clockPlace\(width, height\)/.test(view), "the clock alone moves on the same schedule");
        verify(view.indexOf("macOS") < 0, "no macOS justification left in SaverView.qml");
        const saver = source("shell/saver/Saver.qml");
        verify(saver.indexOf("Accessible.name: qsTr(\"Screen Saver\")") >= 0, "the saver's window is named");
        verify(saver.indexOf("macOS") < 0 && source("shell/saver/SaverModel.js").indexOf("macOS") < 0, "no macOS justification left");
    }

    // The saver's surfaces hold the keyboard (Exclusive) while it shows. They give it back first and unmap a moment later, as every
    // such surface does (KeyboardRelease): unmapped in the same turn, they left the compositor with no keyboard focus at all (the
    // stability audit of 2026-12-30, ST-V02). The saver itself is gone at once, and the held surface takes no click.
    function test_theSurfaceGivesTheKeyboardBackBeforeItUnmaps() {
        const saver = source("shell/saver/Saver.qml");
        verify(saver.indexOf("WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None") >= 0, "the keyboard follows `shown`");
        verify(/^ *visible: release\.mapped$/m.test(saver), "the surface is mapped by its KeyboardRelease");
        verify(!/PanelWindow \{[^]*?^ {12}visible: root\.shown$/m.test(saver), "never unmapped in the turn it gives the keyboard back");
        verify(/KeyboardRelease \{\s*id: release\s*shown: root\.shown\s/.test(saver), "the hold follows `shown`");
        verify(/mask: root\.shown \? null : passThrough/.test(saver) && /Region \{\s*id: passThrough\s*\}/.test(saver), "the held surface lets clicks through");
        verify(/SaverView \{\s*id: view\s*anchors\.fill: parent\s*(\/\/[^\n]*\s*)*visible: root\.shown\s/.test(saver), "the saver is gone at once on input");
    }

    // Banners wait while the saver shows: no sender or preview on an unattended screen; nothing is dropped.
    function test_bannersWaitWhileTheSaverShows() {
        const shell = source("shell/shell.qml");
        verify(/Binding \{\s*target: Notifications\s*property: "bannersHeld"\s*value: saver\.shown\s*\}/.test(shell), "shell.qml binds the hold to the saver");
        const banners = source("shell/notifications/Banners.qml");
        verify(banners.indexOf("&& !Notifications.bannersHeld") >= 0, "the banner window is not shown while held");
        const n = source("shell/notifications/Notifications.qml");
        verify(/onBannersHeldChanged: \{\s*if \(bannersHeld\)\s*endReply\(false\);\s*syncBannerTimers\(\);\s*\}/.test(n), "the timers follow the hold, and an answer being typed gives the keyboard back");
        verify(n.indexOf("const n = root.bannersHeld ? 0 : Math.min(bannerStore.count, Tokens.notificationBannerMaxVisible);") >= 0, "no banner times out while held");
    }
}
