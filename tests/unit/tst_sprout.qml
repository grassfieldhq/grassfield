import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/platform/Minimized.js" as Minimized

// The sprout (cahier des charges R-7.2, R-7.3, R-7.7; docs/design-system.md section 8; lot 6 of ADR-0068): a window opening
// from its source grows, rises past its size by 2 to 3 % and settles in motion.sproutDuration, on curves that are tokens
// (config/hypr/grassfield/looknfeel.lua: the gfSprout curve). A window with no visible source fades in at its size (Q-54:
// windowsIn); the shell sends its Reduce Motion form, a fade of at most motion.reducedMax (shell/platform/Minimized.js
// motionLeaves). The look on a compositor is the nested pass (not here).
// Sprout from every source (owner decision Q-54): SproutPath's geometry and SproutScale, the transform the shell's menus,
// popovers and the Dock's folder panels grow with, from their title, anchor or tile; a fade with no visible source, a short fade
// and no scale under Reduce Motion.
// Run with QML_XHR_ALLOW_FILE_READ=1 (the config is read from the tree).
TestCase {
    id: tc
    name: "Sprout"
    width: 300
    height: 300
    visible: true
    when: windowShown

    Rectangle {
        id: menu
        x: 60
        y: 40
        width: 160
        height: 120
        color: "transparent"
        transform: SproutScale {
            id: sprout
            box: Qt.rect(0, 0, menu.width, menu.height)
            // The title above the menu's left part, in the menu's coordinates.
            source: ({x: 10, y: -24, w: 50, h: 24})
        }
        opacity: sprout.ink
    }

    function cleanup() {
        Appearance.reduceMotion = false;
        sprout.source = {x: 10, y: -24, w: 50, h: 24};
        sprout.settle();
    }

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    // The two control points of a hl.curve of looknfeel.lua.
    function luaCurve(lua, name) {
        const m = new RegExp('hl\\.curve\\("' + name + '",\\s*\\{[^}]*points\\s*=\\s*\\{\\s*\\{\\s*([-0-9.]+),\\s*([-0-9.]+)\\s*\\},\\s*\\{\\s*([-0-9.]+),\\s*([-0-9.]+)\\s*\\}').exec(lua);
        verify(m !== null, name + " in looknfeel.lua");
        return [Number(m[1]), Number(m[2]), Number(m[3]), Number(m[4])];
    }

    // {speed, bezier, style} of a hl.animation leaf of looknfeel.lua.
    function luaLeaf(lua, leaf) {
        const m = new RegExp('hl\\.animation\\(\\{ leaf = "' + leaf + '", enabled = true, speed = ([0-9.]+), bezier = "(\\w+)"(?:, style = "([^"]*)")? \\}\\)').exec(lua);
        verify(m !== null, leaf + " in looknfeel.lua");
        return {speed: Number(m[1]), bezier: m[2], style: m[3] || ""};
    }

    // The cubic bezier from (0, 0) to (1, 1) at the parameter t.
    function bezier(p, t) {
        const u = 1 - t;
        return {x: 3 * u * u * t * p[0] + 3 * u * t * t * p[2] + t * t * t, y: 3 * u * u * t * p[1] + 3 * u * t * t * p[3] + t * t * t};
    }

    // The curve sampled in time order: [{x (share of the duration), y (share of the travel)}].
    function samples(p) {
        const out = [];
        for (let i = 0; i <= 2000; i++)
            out.push(bezier(p, i / 2000));
        return out;
    }

    function leafOf(list, leaf) {
        const l = list.find(e => e.leaf === leaf);
        verify(l !== undefined, leaf);
        return l;
    }

    function test_theCompositorAndTheShellShareTheSproutCurve() {
        const curve = Tokens.motionCurveSprout;
        compare(curve.length, 6, "Easing.BezierSpline control points");
        compare(curve.slice(4), [1, 1], "the curve ends where it should");
        compare(luaCurve(read("config/hypr/grassfield/looknfeel.lua"), "gfSprout"), curve.slice(0, 4));
    }

    // Q-54: Hyprland's windowsIn has no source to grow from, so a window fades in at its size, with the fade's own timing:
    // no growth from its centre and no overshoot past its size.
    function test_aWindowWithNoVisibleSourceFadesIn() {
        const lua = read("config/hypr/grassfield/looknfeel.lua");
        const open = luaLeaf(lua, "windowsIn");
        compare(open.style, "popin 100%", "the window keeps its size");
        verify(open.bezier !== "gfSprout", "no overshoot");
        const fade = luaLeaf(lua, "fadeIn");
        compare([open.speed, open.bezier], [fade.speed, fade.bezier], "it moves with its fade");
        // Hyprland's speed is in tenths of a second.
        verify(Math.round(open.speed * 100) <= Tokens.motionSproutDuration, "no longer than the sprout it stands in for");
        // The shell restores the same leaf when Reduce Motion goes off.
        const normal = leafOf(Minimized.motionLeaves.normal, "windowsIn");
        compare([normal.speed, normal.bezier, normal.style], [open.speed, open.bezier, open.style]);
    }

    function test_itRisesPastItsSizeByTwoToThreePercentThenSettles() {
        const s = samples(Tokens.motionCurveSprout);
        const from = Tokens.motionSproutFrom;
        let top = 0;
        for (let i = 1; i < s.length; i++) {
            if (s[i].y > s[top].y)
                top = i;
        }
        const peak = from + (1 - from) * s[top].y;
        verify(peak >= 1.02 && peak <= 1.03 + 1e-3, "the window tops out at " + peak.toFixed(4) + " of its size (R-7.2: 2 to 3 %)");
        fuzzyCompare(peak, 1 + Tokens.motionSproutOvershoot, 2e-3, "motion.sproutOvershoot");
        verify(s[top].x > 0.4 && s[top].x < 0.75, "it rises first, then settles (top at " + s[top].x.toFixed(2) + " of the duration)");
        // Rising: x and y grow together up to the top; settling: from there y comes down to its end, never under it (one
        // overshoot, no bounce: docs/design-system.md section 8, "no bounce").
        for (let i = 1; i <= top; i++) {
            verify(s[i].x >= s[i - 1].x && s[i].y >= s[i - 1].y, "rises at " + i);
        }
        for (let i = top + 1; i < s.length; i++) {
            verify(s[i].x >= s[i - 1].x, "time runs forward at " + i);
            verify(s[i].y <= s[i - 1].y + 1e-12 && s[i].y >= 1 - 1e-12, "settles from above at " + i);
        }
        // It lands with no speed left: the last control point is level with the end.
        compare(Tokens.motionCurveSprout[3], 1);
    }

    function test_itNeverRunsPastTheLongestMotion() {
        // R-7.7: no motion is longer than 650 ms (motion.panel, the longest).
        verify(Tokens.motionSproutDuration <= Tokens.motionPanel);
    }

    function test_reduceMotionTurnsTheSproutIntoAShortFade() {
        const reduced = Minimized.motionLeaves.reduced;
        compare(leafOf(reduced, "windowsIn").style, "popin 100%", "the window keeps its size");
        compare(leafOf(reduced, "windowsOut").style, "popin 100%");
        for (const leaf of ["windowsIn", "windowsOut", "fadeIn", "fadeOut"])
            verify(Math.round(leafOf(reduced, leaf).speed * 100) <= Tokens.motionReducedMax, leaf + " within motion.reducedMax (R-7.3)");
        // Every leaf the reduced form changes is put back by the normal one, which is the config's.
        for (const l of reduced)
            leafOf(Minimized.motionLeaves.normal, l.leaf);
        verify(Minimized.motionCall(true).indexOf("gfSprout") < 0, "no overshoot under Reduce Motion");
    }

    // Q-54: the point it grows about is the source's centre brought inside its box; a menu under its title grows from its top
    // edge under the title's middle.
    function test_theOriginIsOnTheVisibleSource() {
        const box = {x: 0, y: 0, w: 160, h: 120};
        compare(SproutPath.origin({x: 10, y: -24, w: 50, h: 24}, box), {x: 35, y: 0}, "under the title's middle, on the top edge");
        compare(SproutPath.origin({x: 400, y: 50, w: 10, h: 10}, box), {x: 160, y: 55}, "a source to the right: the right edge");
        compare(SproutPath.origin({x: 70, y: 200, w: 20, h: 20}, box), {x: 80, y: 120}, "a Dock tile below: the bottom edge");
        compare(SproutPath.origin(null, box), {x: 80, y: 60}, "no source: the centre");
        verify(!SproutPath.hasSource({x: 0, y: 0, w: 0, h: 0}), "the empty rectangle is no source");
        verify(!SproutPath.hasSource({x: NaN, y: 0, w: 4, h: 4}));
        verify(!SproutPath.hasSource({x: 0, y: 0, w: -1, h: 4}));
        verify(SproutPath.hasSource({x: 5, y: 5, w: 0, h: 0}), "a point is a source");
    }

    function test_theFormFollowsTheSourceAndReduceMotion() {
        compare(SproutPath.form(false, {x: 1, y: 1, w: 2, h: 2}), "sprout");
        compare(SproutPath.form(false, null), "fade", "no visible source: a fade");
        compare(SproutPath.form(true, {x: 1, y: 1, w: 2, h: 2}), "reduced", "Reduce Motion: no scale");
        compare(SproutPath.startScale("sprout", Tokens), Tokens.motionSproutFrom);
        compare(SproutPath.startScale("fade", Tokens), 1);
        compare(SproutPath.startScale("reduced", Tokens), 1);
        verify(SproutPath.fadeDuration("reduced", Tokens) <= Tokens.motionReducedMax, "R-7.3");
        compare(SproutPath.fadeDuration("sprout", Tokens), Tokens.motionFast, "inked in motion.fast: menus stay instant");
    }

    // The drawn box at a scale about the origin: what the Overlay's blur region follows while a popup grows.
    function test_theDrawnRectGrowsFromTheOrigin() {
        const r = SproutPath.drawnRect({x: 100, y: 50, w: 200, h: 100}, {x: 50, y: 0}, 0.5);
        compare(r, {x: 125, y: 50, w: 100, h: 50});
        compare(SproutPath.drawnRect({x: 100, y: 50, w: 200, h: 100}, {x: 50, y: 0}, 1), {x: 100, y: 50, w: 200, h: 100});
    }

    // The scale samples the sprout's curve: from motion.sproutFrom, past 1 by motion.sproutOvershoot, settled at the end.
    function test_theScaleRisesPastItsSizeAndSettles() {
        fuzzyCompare(SproutPath.scaleAt(0, Tokens), Tokens.motionSproutFrom, 1e-6);
        fuzzyCompare(SproutPath.scaleAt(1, Tokens), 1, 1e-6);
        let peak = 0;
        for (let i = 0; i <= 200; i++)
            peak = Math.max(peak, SproutPath.scaleAt(i / 200, Tokens));
        fuzzyCompare(peak, 1 + Tokens.motionSproutOvershoot, 2e-3, "rises past its size by motion.sproutOvershoot");
    }

    function test_sproutScaleGrowsFromItsSourceAndInksIn() {
        sprout.play();
        compare(sprout.form, "sprout");
        compare(sprout.origin.x, 35);
        compare(sprout.origin.y, 0);
        fuzzyCompare(sprout.xScale, Tokens.motionSproutFrom, 0.02, "starts at motion.sproutFrom");
        verify(menu.opacity < 1, "inks in");
        tryVerify(() => sprout.xScale > 1, Tokens.motionSproutDuration, "rises past its size");
        tryVerify(() => !sprout.running, Tokens.motionSproutDuration * 2);
        compare(sprout.xScale, 1);
        compare(sprout.yScale, 1);
        compare(menu.opacity, 1);
    }

    function test_withoutASourceItOnlyFades() {
        sprout.source = null;
        sprout.play();
        compare(sprout.form, "fade");
        compare(sprout.xScale, 1, "no scale");
        verify(sprout.ink < 1);
        tryCompare(sprout, "ink", 1, Tokens.sproutFadeDuration * 4);
    }

    function test_reduceMotionIsAShortFadeWithoutScale() {
        Appearance.reduceMotion = true;
        sprout.play();
        compare(sprout.form, "reduced");
        compare(sprout.xScale, 1, "never scales under Reduce Motion");
        compare(sprout.inking.duration, Math.min(Tokens.sproutFadeDuration, Tokens.motionReducedMax));
        tryCompare(sprout, "ink", 1, Tokens.motionReducedMax * 3);
    }

    // The sprout is the gesture of a window opened from the Dock (R-7.2). What's New is a simple alert with nothing behind it
    // (UI audit 2026-12-09, 5.8): it enters as every alert (AlertFrame: from motion.alertFrom), never on the sprout's tokens;
    // its behaviour and its Reduce Motion fade: tests/unit/tst_whatsnew.qml.
    function test_whatsNewIsAnAlertNotASprout() {
        const qml = read("shell/whatsnew/WhatsNewPanel.qml").replace(/\/\/.*$/gm, "");
        verify(qml.indexOf("AlertFrame {") >= 0, "the alert's form");
        for (const needle of ["Tokens.motionCurveSprout", "Tokens.motionSproutDuration", "Tokens.motionSproutFrom"])
            verify(qml.indexOf(needle) < 0, "no sprout: " + needle);
    }
}
