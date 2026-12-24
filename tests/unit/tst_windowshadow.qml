import QtQuick
import QtTest
import Grassfield.Ui

// The window shadow the compositor draws (cahier des charges R-4.5.2 and R-4.1.8; docs/design-system.md section 7): the
// decoration.shadow block of config/hypr/grassfield/looknfeel.lua is the window.shadow* tokens. The config is hand-written
// Lua, read from its source here. Hyprland 0.56.2 holds one range and one offset for every window, so they are the active
// window's; the active and the inactive colour carry the two opacities, and the inactive shadow is the reduced one.
TestCase {
    name: "WindowShadow"

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    // The shadow block of the decoration, comments left out.
    function shadowBlock() {
        const m = /\n    shadow = \{\n([\s\S]*?)\n    \},/.exec(source("config/hypr/grassfield/looknfeel.lua"));
        verify(m !== null, "looknfeel.lua sets decoration.shadow");
        return m[1].replace(/--.*$/gm, "");
    }

    function number(block, key) {
        const m = new RegExp("^\\s*" + key + " = (-?[0-9.]+),", "m").exec(block);
        verify(m !== null, "shadow." + key);
        return Number(m[1]);
    }

    function colour(block, key) { // "rgba(rrggbbaa)": the colour and its alpha, 0 to 255
        const m = new RegExp("^\\s*" + key + " = \"rgba\\(([0-9a-f]{6})([0-9a-f]{2})\\)\",", "m").exec(block);
        verify(m !== null, "shadow." + key + " is rgba(rrggbbaa)");
        return {"rgb": "#" + m[1], "alpha": parseInt(m[2], 16)};
    }

    function test_theShadowIsTheActiveWindowsOfSection7() {
        const b = shadowBlock();
        verify(/^\s*enabled = true,/m.test(b), "the shadow is drawn");
        const offset = /^\s*offset = \{ *(-?[0-9.]+), *(-?[0-9.]+) *\},/m.exec(b);
        verify(offset !== null, "shadow.offset");
        compare(Number(offset[1]), 0, "no sideways offset");
        compare(Number(offset[2]), Tokens.windowShadowActiveOffsetY, "offset y = window.shadowActiveOffsetY");
        compare(number(b, "scale"), 1, "the shadow box is the window's");
        verify(/^\s*sharp = false,/m.test(b), "a soft falloff");
    }

    // Hyprland draws alpha x (1 - d / range)^power outside the window, range / (power + 1) of shadow in all: at the plugin's power
    // (compositor/src/core/WindowShadow.hpp kPower), the range that holds as much as the section's blur (a Gaussian of sigma =
    // blur / 2 at the same opacity, blur / (2 sqrt(2 pi))).
    function test_theFalloffHoldsAsMuchShadowAsTheBlur() {
        const power = Number(/kPower = ([0-9.]+);/.exec(source("compositor/src/core/WindowShadow.hpp"))[1]);
        compare(number(shadowBlock(), "render_power"), power, "the plugin draws with decoration.shadow.render_power");
        compare(number(shadowBlock(), "range"), Math.round((power + 1) * Tokens.windowShadowActiveBlur / (2 * Math.sqrt(2 * Math.PI))));
    }

    function test_theColoursCarryTheTwoOpacities() {
        const b = shadowBlock();
        const active = colour(b, "color");
        const inactive = colour(b, "color_inactive");
        compare(active.rgb, Tokens.colorLight.shadow.toLowerCase(), "the shadow colour");
        compare(inactive.rgb, Tokens.colorLight.shadow.toLowerCase(), "the shadow colour");
        compare(active.alpha, Math.round(Tokens.windowShadowActiveOpacity * 255), "window.shadowActiveOpacity");
        compare(inactive.alpha, Math.round(Tokens.windowShadowInactiveOpacity * 255), "window.shadowInactiveOpacity");
        verify(inactive.alpha < active.alpha, "an inactive window's shadow is reduced (R-4.1.8)");
    }
}
