import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/dock/AutoHide.js" as AutoHide

// Dock feel, headless (offscreen, no compositor): drives the pure auto-hide logic (AutoHide.js) the way Dock.qml does, in fixed
// time steps, with the real tokens. tests/shell/dockfeel_mutants.sh runs this file against deliberately broken copies of the
// script: every assertion here must fail on at least one of them. There is no magnification to drive (R-4.2.1).
TestCase {
    name: "DockFeel"

    readonly property real frame: 16

    // ---- auto-hide ----

    readonly property var timing: ({
            hideGrace: Tokens.dockHideGrace,
            hideDuration: Tokens.dockHideDuration,
            revealDwell: Tokens.dockRevealDwell,
            revealDuration: Tokens.dockRevealDuration
        })
    readonly property var none: ({})
    readonly property var kinds: ["pointer", "drag", "popup", "hold", "keyboard", "forced", "attention"]

    function only(kind) {
        const o = {};
        o[kind] = true;
        return o;
    }

    function advance(m, inh, ms, enabled) {
        const times = Math.round(ms / frame);
        for (let i = 0; i < times; i++)
            m = AutoHide.step(m, inh, enabled === undefined ? true : enabled, timing, frame);
        return m;
    }

    function test_neverHidesWhileInhibited() {
        for (let k = 0; k < kinds.length; k++) {
            let m = AutoHide.create();
            for (let t = 0; t < 5000; t += frame) {
                m = AutoHide.step(m, only(kinds[k]), true, timing, frame);
                verify(m.state === "shown" && m.visible === 1, kinds[k] + " inhibitor: " + m.state + " at " + t + " ms");
            }
        }
    }

    function test_inhibitorStopsAHideInProgress() {
        for (let k = 0; k < kinds.length; k++) {
            let m = advance(AutoHide.create(), none, timing.hideGrace + timing.hideDuration / 2);
            verify(m.state === "hiding" && m.visible < 1 && m.visible > 0, "setup: " + m.state);
            const at = m.visible;
            for (let t = 0; t < 2000; t += frame) {
                const before = m.visible;
                m = AutoHide.step(m, only(kinds[k]), true, timing, frame);
                verify(m.visible >= before - 1e-9, kinds[k] + ": the shelf kept sliding away");
                verify(m.state !== "hidden", kinds[k] + ": hid while inhibited");
            }
            verify(m.state === "shown" && m.visible === 1, kinds[k] + ": " + m.state);
            verify(at < 1);
        }
    }

    function test_hidingIsDelayedThenSlides() {
        let m = AutoHide.create();
        m = advance(m, none, timing.hideGrace - 2 * frame);
        compare(m.state, "shown");
        m = advance(m, none, 3 * frame);
        compare(m.state, "hiding");
        m = advance(m, none, timing.hideDuration + 2 * frame);
        compare(m.state, "hidden");
        compare(m.visible, 0);
    }

    function test_graceRestartsWhenInhibitorLeaves() {
        let m = advance(AutoHide.create(), none, timing.hideGrace - 2 * frame);
        m = advance(m, only("pointer"), 3 * frame);
        m = advance(m, none, timing.hideGrace - 2 * frame);
        compare(m.state, "shown");
    }

    function test_hiddenRevealsOnlyAfterTheEdgeDwell() {
        let m = advance(AutoHide.create(), none, timing.hideGrace + timing.hideDuration + 5 * frame);
        compare(m.state, "hidden");
        // The pointer alone at the edge strip: nothing before the dwell, then the slide in.
        m = advance(m, only("pointer"), timing.revealDwell - 2 * frame);
        compare(m.state, "hidden");
        m = advance(m, none, 3 * frame);
        compare(m.state, "hidden");
        m = advance(m, only("pointer"), timing.revealDwell + 2 * frame);
        compare(m.state, "revealing");
        m = advance(m, only("pointer"), timing.revealDuration + 2 * frame);
        compare(m.state, "shown");
        compare(m.visible, 1);
    }

    function test_otherInhibitorsRevealAtOnce() {
        for (let k = 1; k < kinds.length; k++) {
            let m = advance(AutoHide.create(), none, timing.hideGrace + timing.hideDuration + 5 * frame);
            compare(m.state, "hidden");
            m = advance(m, only(kinds[k]), frame);
            compare(m.state, "revealing", kinds[k]);
            m = advance(m, only(kinds[k]), timing.revealDuration + 2 * frame);
            compare(m.state, "shown", kinds[k]);
        }
    }

    function test_pointerReturnReversesWithoutJump() {
        let m = advance(AutoHide.create(), none, timing.hideGrace + timing.hideDuration / 2);
        const before = m.visible;
        const after = AutoHide.step(m, only("pointer"), true, timing, frame);
        compare(after.state, "revealing");
        verify(Math.abs(after.visible - before) < 1e-9, "the position jumped on reversal");
        const next = AutoHide.step(after, only("pointer"), true, timing, frame);
        verify(next.visible - after.visible <= frame / timing.revealDuration + 1e-9);
    }

    function test_positionNeverJumps() {
        let m = AutoHide.create();
        const script = [[none, 1200], [only("pointer"), 700], [none, 1200], [only("popup"), 700], [none, 1200]];
        for (let s = 0; s < script.length; s++) {
            for (let t = 0; t < script[s][1]; t += frame) {
                const before = m.visible;
                m = AutoHide.step(m, script[s][0], true, timing, frame);
                verify(Math.abs(m.visible - before) <= frame / Math.min(timing.hideDuration, timing.revealDuration) + 1e-9);
            }
        }
    }

    function test_disabledIsAlwaysShown() {
        let m = advance(AutoHide.create(), none, timing.hideGrace + timing.hideDuration + 5 * frame);
        compare(m.state, "hidden");
        m = AutoHide.step(m, none, false, timing, frame);
        compare(m.state, "shown");
        compare(m.visible, 1);
        verify(!AutoHide.active(m, none, false));
    }

    // ADR-0036 D65: the menu bar leaves with a full-screen window's titlebar, without its grace.
    function test_leaveNowSkipsTheGrace() {
        const shown = AutoHide.create();
        const left = AutoHide.leaveNow(shown, none, true);
        compare(left.state, "hiding");
        compare(left.visible, 1);
        compare(left.timer, 0);
        verify(AutoHide.active(left, none, true));
        const graced = advance(shown, none, timing.hideGrace - 2 * frame);
        verify(graced.timer > 0);
        compare(AutoHide.leaveNow(graced, none, true).timer, 0, "the grace spent so far is dropped");
        // Coming into view: it turns back from where it is.
        let rising = advance(advance(shown, none, timing.hideGrace + timing.hideDuration + 5 * frame), only("forced"), 3 * frame);
        compare(rising.state, "revealing");
        const back = AutoHide.leaveNow(rising, none, true);
        compare(back.state, "hiding");
        compare(back.visible, rising.visible);
        const next = AutoHide.step(back, none, true, timing, frame);
        verify(next.visible < back.visible && back.visible - next.visible <= frame / timing.hideDuration + 1e-9, "slides away without a jump");
    }

    function test_leaveNowKeepsWhatElseHolds() {
        const shown = AutoHide.create();
        for (let k = 0; k < kinds.length; k++)
            verify(AutoHide.leaveNow(shown, only(kinds[k]), true) === shown, kinds[k] + " still holds it");
        verify(AutoHide.leaveNow(shown, none, false) === shown, "auto-hide off: shown");
        const hiding = advance(shown, none, timing.hideGrace + timing.hideDuration / 2);
        verify(AutoHide.leaveNow(hiding, none, true) === hiding, "already hiding");
        const hidden = advance(shown, none, timing.hideGrace + timing.hideDuration + 5 * frame);
        verify(AutoHide.leaveNow(hidden, none, true) === hidden, "already hidden");
    }

    function test_clockStopsOnlyWhenNothingCanChange() {
        const shown = AutoHide.create();
        verify(AutoHide.active(shown, none, true));
        verify(!AutoHide.active(shown, only("pointer"), true));
        const hidden = advance(shown, none, timing.hideGrace + timing.hideDuration + 5 * frame);
        verify(!AutoHide.active(hidden, none, true));
        verify(AutoHide.active(hidden, only("pointer"), true));
    }
}
