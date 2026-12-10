import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/platform/Minimized.js" as Minimized

// The sprout (cahier des charges R-7.2, R-7.3, R-7.7; docs/design-system.md section 8; lot 6 of ADR-0068): a window opening
// grows, rises past its size by 2 to 3 % and settles in motion.sproutDuration, on curves that are tokens. Hyprland draws it
// (config/hypr/grassfield/looknfeel.lua: windowsIn, the gfSprout curve); the shell sends its Reduce Motion form, a fade of at
// most motion.reducedMax (shell/platform/Minimized.js motionLeaves). The look on a compositor is the nested pass (not here).
// Run with QML_XHR_ALLOW_FILE_READ=1 (the config is read from the tree).
TestCase {
    name: "Sprout"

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

    function test_aWindowOpensWithTheSproutInItsDuration() {
        const lua = read("config/hypr/grassfield/looknfeel.lua");
        const open = luaLeaf(lua, "windowsIn");
        compare(open.bezier, "gfSprout");
        // Hyprland's speed is in tenths of a second.
        compare(Math.round(open.speed * 100), Tokens.motionSproutDuration);
        compare(open.style, "popin " + Math.round(Tokens.motionSproutFrom * 100) + "%", "it grows from motion.sproutFrom of its size");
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
