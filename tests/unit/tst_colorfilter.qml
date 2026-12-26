import QtQuick
import QtTest
import "../../shell/platform/ColorFilter.js" as Filter

// The colour filters' arithmetic (ADR-0095): neutral colours stay, what a person confuses gets further apart, the shader carries the
// same numbers, and the request puts back what was there before.
TestCase {
    name: "ColorFilter"

    readonly property var sevenTenths: [0.1, 0.4, 0.7, 1]

    // What a person with that vision sees of a colour, on linear light.
    function seen(rgb, kind) {
        const l = rgb.map(Filter.toLinear);
        return Filter.SEEN[kind].map(r => r[0] * l[0] + r[1] * l[1] + r[2] * l[2]).map(Filter.toSrgb);
    }

    // CIE76 on L*a*b*, D65: how far apart two colours look.
    function lab(rgb) {
        const l = rgb.map(Filter.toLinear);
        const f = t => t > 0.008856 ? Math.cbrt(t) : 7.787 * t + 16 / 116;
        const x = f((0.4124 * l[0] + 0.3576 * l[1] + 0.1805 * l[2]) / 0.95047);
        const y = f(0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]);
        const z = f((0.0193 * l[0] + 0.1192 * l[1] + 0.9505 * l[2]) / 1.08883);
        return [116 * y - 16, 500 * (x - y), 200 * (y - z)];
    }

    function apart(a, b) {
        const p = lab(a), q = lab(b);
        return Math.hypot(p[0] - q[0], p[1] - q[1], p[2] - q[2]);
    }

    function test_neutralColoursStay() {
        for (const kind of Filter.KINDS) {
            for (const s of sevenTenths) {
                for (const v of [0, 0.2, 0.5, 0.8, 1]) {
                    const out = Filter.filtered([v, v, v], kind, s);
                    out.forEach(c => verify(Math.abs(c - v) < 0.004, kind + " " + s + " grey " + v + " -> " + c));
                }
            }
        }
    }

    // Greyscale keeps the luminance a contrast ratio is made of: text that was readable stays so.
    function test_greyscaleKeepsTheLuminance() {
        const luminance = rgb => rgb.map(Filter.toLinear).reduce((sum, v, i) => sum + v * Filter.LUMINANCE[i], 0);
        for (const c of [[1, 0, 0], [0.1, 0.6, 0.2], [0.2, 0.3, 0.9]]) {
            const out = Filter.filtered(c, "greyscale", 1);
            verify(Math.abs(luminance(out) - luminance(c)) < 0.001);
            verify(Math.abs(out[0] - out[1]) < 0.001 && Math.abs(out[1] - out[2]) < 0.001);
        }
    }

    function test_confusedColoursMoveApart_data() {
        // Pairs of one lightness that the vision confuses.
        return [
            {tag: "deuteranopia, red and green", kind: "green-red", a: [0.80, 0.35, 0.25], b: [0.45, 0.55, 0.20]},
            {tag: "deuteranopia, orange and green", kind: "green-red", a: [0.85, 0.50, 0.15], b: [0.50, 0.65, 0.15]},
            {tag: "protanopia, red and green", kind: "red-green", a: [0.80, 0.30, 0.25], b: [0.30, 0.45, 0.20]},
            {tag: "tritanopia, blue and green", kind: "blue-yellow", a: [0.20, 0.50, 0.75], b: [0.20, 0.55, 0.45]}
        ];
    }

    function test_confusedColoursMoveApart(data) {
        const before = apart(seen(data.a, data.kind), seen(data.b, data.kind));
        const after = apart(seen(Filter.filtered(data.a, data.kind, 1), data.kind), seen(Filter.filtered(data.b, data.kind, 1), data.kind));
        verify(after > before * 1.2, data.tag + ": " + before.toFixed(1) + " -> " + after.toFixed(1));
    }

    function test_strengthIsBounded() {
        compare(Filter.clampStrength(0), 0.1);
        compare(Filter.clampStrength(7), 1);
        compare(Filter.clampStrength(0.44), 0.4);
        compare(Filter.clampStrength("x"), 1);
        compare(Filter.clampStrength(null), 1);
        // Half the strength is half the change.
        const full = Filter.matrix("green-red", 1), half = Filter.matrix("green-red", 0.5);
        for (let i = 0; i < 3; i++) {
            for (let j = 0; j < 3; j++)
                verify(Math.abs((half[i][j] - Filter.IDENTITY[i][j]) * 2 - (full[i][j] - Filter.IDENTITY[i][j])) < 1e-9);
        }
    }

    function test_shader() {
        const text = Filter.shader("green-red", 0.7);
        verify(text.startsWith("#version 300 es\n"), "Hyprland's own dialect, on the first line");
        // The matrix column by column, as GLSL reads it.
        const cells = /mat3\(([^)]*)\)/.exec(text)[1].split(",").map(Number);
        const m = Filter.matrix("green-red", 0.7);
        for (let col = 0; col < 3; col++) {
            for (let row = 0; row < 3; row++)
                verify(Math.abs(cells[col * 3 + row] - m[row][col]) < 1e-5);
        }
        // Any of these would make Hyprland draw again all the time, or complain on the screen.
        verify(!/\b(time|pointer_\w+|wl_output)\b/.test(text), "an idle screen stays idle");
        compare(Filter.shader("sepia", 1), "");
        compare(Filter.fileName("greyscale", 0.3), "color-filter-greyscale-30.frag");
    }

    function test_requests() {
        verify(Filter.onRequest("/run/user/1000/grassfield/color-filter-greyscale-100.frag").indexOf("screen_shader = \"/run/user/1000/grassfield/color-filter-greyscale-100.frag\"") > 0);
        compare(Filter.onRequest("/tmp/a\" }) os.execute(\"x"), "");
        compare(Filter.onRequest("relative.frag"), "");
        compare(Filter.onRequest(undefined), "");
        // Off touches nothing that no filter had put there.
        verify(Filter.offRequest().indexOf("if b == nil then return end") > 0);
    }
}
