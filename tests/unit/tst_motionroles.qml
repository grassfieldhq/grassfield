import QtQuick
import QtTest
import Grassfield.Ui

// Motion roles (ADR-0039 Q6 and step 20; audit §3.16): panels and sheets enter in motion.panel with the slight overshoot of Q-23, one
// curve per role (move, enter, exit) that the compositor's windows and layers share (looknfeel.lua's gfStandard, gfDecelerate,
// gfAccelerate: read here and held equal to the tokens), and the free surfaces moved off Qt's ease types.
TestCase {
    name: "MotionRoles"

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    // The four control-point numbers of a hl.curve in looknfeel.lua.
    function luaCurve(lua, name) {
        const m = new RegExp('hl\\.curve\\("' + name + '",\\s*\\{[^}]*points\\s*=\\s*\\{\\s*\\{\\s*([-0-9.]+),\\s*([-0-9.]+)\\s*\\},\\s*\\{\\s*([-0-9.]+),\\s*([-0-9.]+)\\s*\\}').exec(lua);
        verify(m !== null, name + " in looknfeel.lua");
        return [Number(m[1]), Number(m[2]), Number(m[3]), Number(m[4])];
    }

    function test_thePanelMotion() {
        compare(Tokens.motionPanel, 650, "the panel duration (R-7.7)");
        compare(Tokens.motionCurvePanel.slice(0, 4), [0.3, 0.9, 0.3, 1.08], "a slight overshoot (Q-23, R-7.7)");
        // The overshoot stays slight: the cubic's highest point is under 2 % past its end.
        let peak = 0;
        const c = Tokens.motionCurvePanel;
        for (let i = 0; i <= 200; i++) {
            const t = i / 200, u = 1 - t;
            peak = Math.max(peak, 3 * u * u * t * c[1] + 3 * u * t * t * c[3] + t * t * t);
        }
        verify(peak > 1.01 && peak < 1.02, "overshoot " + peak);
        compare(Appearance.curvePanel, Tokens.motionCurvePanel);
    }

    function test_theCompositorSharesTheCurves_data() {
        return [
            {tag: "move", lua: "gfStandard", curve: Tokens.motionCurveStandard},
            {tag: "enter", lua: "gfDecelerate", curve: Tokens.motionCurveEnter},
            {tag: "exit", lua: "gfAccelerate", curve: Tokens.motionCurveExit}
        ];
    }

    function test_theCompositorSharesTheCurves(data) {
        const lua = source("config/hypr/grassfield/looknfeel.lua");
        compare(luaCurve(lua, data.lua), data.curve.slice(0, 4), data.tag + ": the shell's and the compositor's curve are one");
    }

    function test_theSurfacesTakeTheRoles_data() {
        return [
            {tag: "a panel comes in on the panel motion and leaves in motion.normal on the exit curve", path: "shell/platform/PanelMotion.qml", has: ["Tokens.motionPanel", "Tokens.motionCurvePanel", "Tokens.motionNormal", "Appearance.curveExit"]},
            {tag: "Le Fil slides in and out as a panel", path: "shell/notifications/Feed.qml", has: ["PanelMotion {", "enter: \"panel\""]},
            {tag: "Quick Settings slides in and out as a panel", path: "shell/overlay/QuickSettings.qml", has: ["PanelMotion {", "enter: \"panel\""]},
            {tag: "Search fades out as a centred panel", path: "shell/search/SearchPanel.qml", has: ["PanelMotion {", "fades: true"]},
            {tag: "the Apps panel leaves on the exit curve", path: "shell/apps/AppsWindow.qml", has: ["Tokens.motionNormal", "Tokens.motionCurveExit"]},
            {tag: "a banner slides in as a panel", path: "shell/notifications/Banner.qml", has: ["Tokens.motionPanel", "Appearance.curvePanel"]},
            {tag: "the switcher arrives", path: "shell/switcher/SwitcherWindow.qml", has: ["Appearance.curveEnter"]},
            {tag: "the Overview's tiles move", path: "shell/overview/OverviewWindow.qml", has: ["Appearance.curve"]},
            {tag: "Search resizes", path: "shell/search/SearchPanel.qml", has: ["Appearance.curve"]}
        ];
    }

    function test_theSurfacesTakeTheRoles(data) {
        const text = source(data.path);
        for (const needle of data.has)
            verify(text.indexOf(needle) >= 0, data.tag + ": " + needle);
        verify(!/Easing\.(OutQuad|OutCubic|InOutQuad|InQuad)\b/.test(text), data.tag + ": no Qt ease type left");
    }
}
