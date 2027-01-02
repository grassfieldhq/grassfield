import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/dock/Attention.js" as Attention

// Pure state of the Dock's attention requests (cahier des charges R-4.2.8: the veil pulses, the icon never jumps).
TestCase {
    name: "DockAttention"

    readonly property var groups: [{key: "foot", addresses: ["a1", "a2"]}, {key: "chromium", addresses: ["b1"]}]

    function dockSource() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/dock/Dock.qml"), false);
        xhr.send();
        return xhr.responseText;
    }

    // R-4.2.8 and the stability audit 2026-11-30, 4.4: three pulses of the veil, then the still plate; never an endless animation,
    // never a jump of the icon.
    function test_theOpenerOfTheFocusedPanel() {
        const none = {};
        verify(Attention.request(none, "0xaa", ["bb", "aa"]) === none, "its panel has the keyboard");
        verify(Attention.request(none, "0xcc", ["bb", "aa"]) !== none);
        verify(Attention.request(none, "0xaa", []) !== none, "nothing focused");
    }

    function test_pulsesAreBounded() {
        compare(Tokens.dockAttentionPulses, 3);
        compare(Tokens.dockAttentionPeriod, 1500);
        const src = dockSource();
        verify(src.indexOf("loops: Tokens.dockAttentionPulses - 1") >= 0, "the veil pulses Tokens.dockAttentionPulses times");
        // The last one rises and stays (VQ-088): the plate used to go out, then to be there again in one frame.
        const pulse = src.slice(src.indexOf("loops: Tokens.dockAttentionPulses - 1"));
        compare(pulse.slice(0, pulse.indexOf("appIcon")).match(/to: [01]$/gm).join(" "), "to: 1 to: 0 to: 1");
        verify(src.indexOf("onFinished: tile.attentionPulsed = true") >= 0, "the plate stays when the pulses are done");
        verify(src.indexOf("readonly property bool attentionPulses: attentive && !Appearance.reduceMotion && !attentionPulsed") >= 0,
               "with Reduce Motion the plate shows at once");
        const attention = src.slice(src.indexOf("running: tile.attentionPulses"));
        verify(attention.slice(0, 200).indexOf("Animation.Infinite") < 0, "the pulse is not endless");
        verify(src.indexOf("Attention.HOPS") < 0 && src.indexOf("attentionHop") < 0, "no hop");
        verify(src.indexOf("Easing.OutBounce") < 0 && src.indexOf("bounceHeightScale") < 0, "no launch bounce (R-4.2.2)");
    }

    function test_requestMarksTheWindowAndItsTile() {
        const s = Attention.request({}, "a2", "b1");
        verify(s.a2 === true);
        compare(Attention.tileKeys(s, groups).join(","), "foot");
    }

    function test_focusedWindowNeverBounces() {
        const s = Attention.request({}, "a1", "a1");
        compare(Object.keys(s).length, 0);
        compare(Attention.tileKeys(s, groups).length, 0);
    }

    function test_invalidAddressIsIgnored() {
        compare(Object.keys(Attention.request({}, "", "b1")).length, 0);
        compare(Object.keys(Attention.request({}, undefined, "b1")).length, 0);
    }

    function test_requestDoesNotMutate() {
        const before = {};
        Attention.request(before, "a1", "");
        compare(Object.keys(before).length, 0);
    }

    function test_activatingTheAppStopsItsBounce() {
        let s = Attention.request({}, "a2", "b1");
        s = Attention.request(s, "b1", "a1");
        compare(Attention.tileKeys(s, groups).join(","), "foot,chromium");
        // Any window of the app being focused is the app being activated, not only the urgent one.
        s = Attention.settle(s, groups, "a1", ["a1", "a2", "b1"]);
        compare(Attention.tileKeys(s, groups).join(","), "chromium");
        verify(s.a2 === undefined);
    }

    function test_focusingAnotherAppKeepsTheBounce() {
        let s = Attention.request({}, "a2", "");
        s = Attention.settle(s, groups, "b1", ["a1", "a2", "b1"]);
        compare(Attention.tileKeys(s, groups).join(","), "foot");
    }

    function test_closedWindowsLeave() {
        let s = Attention.request({}, "a2", "");
        s = Attention.settle(s, groups, "", ["a1", "b1"]);
        compare(Attention.tileKeys(s, groups).length, 0);
        compare(Object.keys(s).length, 0);
    }

    function test_noFocusKeepsEverything() {
        let s = Attention.request({}, "a2", "");
        s = Attention.settle(s, groups, "", ["a1", "a2", "b1"]);
        compare(Attention.tileKeys(s, groups).join(","), "foot");
    }

    // ADR-0018: an app sets or clears urgent itself (LauncherEntry): the same state, for every window of its tile.
    function test_appUrgentBouncesItsTile() {
        const s = Attention.requestApp({}, groups, "FOOT", "b1");
        compare(Attention.tileKeys(s, groups).join(","), "foot");
        verify(s.a1 === true && s.a2 === true);
        compare(Attention.tileKeys(Attention.requestApp({}, groups, "nobody", ""), groups).length, 0);
    }

    function test_appUrgentSkipsTheFocusedWindow() {
        const s = Attention.requestApp({}, groups, "foot", "a1");
        verify(s.a1 === undefined);
        verify(s.a2 === true);
        compare(Object.keys(Attention.requestApp({}, groups, "chromium", "b1")).length, 0);
    }

    function test_appUrgentFalseClearsOnlyThatApp() {
        let s = Attention.requestApp({}, groups, "foot", "");
        s = Attention.requestApp(s, groups, "chromium", "");
        const cleared = Attention.clearApp(s, groups, "foot");
        compare(Attention.tileKeys(cleared, groups).join(","), "chromium");
        verify(cleared !== s);
        verify(s.a1 === true, "the argument is not changed");
        verify(Attention.clearApp(cleared, groups, "foot") === cleared, "nothing to clear: the same state");
    }

    function test_appUrgentIsSatisfiedByActivation() {
        let s = Attention.requestApp({}, groups, "foot", "b1");
        s = Attention.settle(s, groups, "a2", ["a1", "a2", "b1"]);
        compare(Attention.tileKeys(s, groups).length, 0);
    }

    function test_addressesAreComparedNormalised() {
        compare(Attention.normalize("0xABC123"), "abc123");
        compare(Attention.normalize("abc123"), "abc123");
        compare(Attention.normalize("not hex"), "");
        const s = Attention.request({}, "0xA1", "");
        verify(s.a1 === true);
    }
}
