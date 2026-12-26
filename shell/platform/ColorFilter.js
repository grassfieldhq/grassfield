.pragma library

// Colour filters (Settings > Accessibility > Display > Colour Filters; docs/specs/settings.md "Colour filters", ADR-0084). The
// compositor draws them: Hyprland's `decoration:screen_shader` passes each finished picture through one fragment shader. This file is
// the arithmetic of that shader and the request that puts it in place; ColorFilter.qml writes the file and sends the request.
// Everything is one 3 x 3 matrix on linear light. Its sources:
//   - what a person with one kind of cone missing sees of a colour (SEEN): Machado, Oliveira and Fernandes, "A Physiologically-based
//     Model for Simulation of Color Vision Deficiency", IEEE Transactions on Visualization and Computer Graphics 15(6), 2009,
//     https://doi.org/10.1109/TVCG.2009.113, the matrices of severity 1.0;
//   - where the part they do not see goes (SHIFT, daltonization): Fidaner, Lin and Ozguven, "Analysis of Color Blindness", Stanford
//     University, 2005: what is lost of a colour moves to the channels the person sees;
//   - greyscale (LUMINANCE): the relative luminance of ITU-R BT.709, the one a contrast ratio is computed from;
//   - the sRGB curve: IEC 61966-2-1.
// Every row of every matrix adds up to 1, so white, black and greys never change: text, menus and this page stay readable under any
// filter at any strength.

const KINDS = ["greyscale", "red-green", "green-red", "blue-yellow"];
const MIN_STRENGTH = 0.1;
const STEP = 0.1;

const IDENTITY = [[1, 0, 0], [0, 1, 0], [0, 0, 1]];
const LUMINANCE = [0.2126, 0.7152, 0.0722];
const SEEN = {
    "red-green": [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]],
    "green-red": [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]],
    "blue-yellow": [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]]
};
const SHIFT = {
    "red-green": [[0, 0, 0], [0.7, 1, 0], [0.7, 0, 1]],
    "green-red": [[0, 0, 0], [0.7, 1, 0], [0.7, 0, 1]],
    "blue-yellow": [[1, 0, 0.7], [0, 1, 0.7], [0, 0, 0]]
};

function known(kind) {
    return KINDS.indexOf(kind) >= 0;
}

// A strength in tenths, 0.1 to 1 (1 for anything that is not a number).
function clampStrength(strength) {
    const n = Number(strength);
    if (typeof strength === "boolean" || strength === null || !isFinite(n))
        return 1;
    return Math.max(MIN_STRENGTH, Math.min(1, Math.round(n / STEP) / Math.round(1 / STEP)));
}

function product(a, b) {
    return a.map(row => [0, 1, 2].map(j => row[0] * b[0][j] + row[1] * b[1][j] + row[2] * b[2][j]));
}

// The filter as a matrix of linear light (rows: red, green and blue out), null for a kind that is not one.
function matrix(kind, strength) {
    if (!known(kind))
        return null;
    const s = clampStrength(strength);
    let change;
    if (kind === "greyscale") {
        change = IDENTITY.map(row => row.map((v, j) => LUMINANCE[j] - v));
    } else {
        const lost = IDENTITY.map((row, i) => row.map((v, j) => v - SEEN[kind][i][j]));
        change = product(SHIFT[kind], lost);
    }
    return IDENTITY.map((row, i) => row.map((v, j) => v + s * change[i][j]));
}

function toLinear(v) {
    return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
}

function toSrgb(v) {
    const c = Math.max(0, Math.min(1, v));
    return c <= 0.0031308 ? c * 12.92 : 1.055 * Math.pow(c, 1 / 2.4) - 0.055;
}

// What the shader makes of one colour ([r, g, b], 0 to 1): the same arithmetic, for the tests.
function filtered(rgb, kind, strength) {
    const m = matrix(kind, strength);
    const l = rgb.map(toLinear);
    return m === null ? rgb.slice() : m.map(row => toSrgb(row[0] * l[0] + row[1] * l[1] + row[2] * l[2]));
}

// The shader's file name: one per kind and strength, so a file never changes under a compositor that reads it.
function fileName(kind, strength) {
    return "color-filter-" + kind + "-" + Math.round(clampStrength(strength) * 100) + ".frag";
}

// The fragment shader (OpenGL ES 3.0, the dialect of Hyprland's own: `tex`, `v_texcoord`). It uses none of the uniforms Hyprland
// changes between two frames (time, pointer): an idle screen is not drawn again. "" for a kind that is not one.
function shader(kind, strength) {
    const m = matrix(kind, strength);
    if (m === null)
        return "";
    // GLSL writes a matrix column by column.
    const cells = [0, 1, 2].map(j => m.map(row => row[j].toFixed(6)).join(", ")).join(",\n    ");
    return "#version 300 es\nprecision highp float;\n\nin vec2 v_texcoord;\nuniform sampler2D tex;\nlayout(location = 0) out vec4 fragColor;\n\n"
        + "const mat3 FILTER = mat3(\n    " + cells + ");\n\n"
        + "vec3 toLinear(vec3 c) {\n    return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, vec3(lessThanEqual(c, vec3(0.04045))));\n}\n\n"
        + "vec3 toSrgb(vec3 c) {\n    return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, vec3(lessThanEqual(c, vec3(0.0031308))));\n}\n\n"
        + "void main() {\n    vec4 pixel = texture(tex, v_texcoord);\n    fragColor = vec4(toSrgb(clamp(FILTER * toLinear(pixel.rgb), 0.0, 1.0)), pixel.a);\n}\n";
}

// Lua function for Hyprland's eval (Quickshell wraps it as `return hl.dispatch(<request>)`), under pcall as every one of them. A
// full-screen game may be shown without the compositor drawing it (render:direct_scanout), and so without the filter: that waits while
// a filter is on. What was there before (the person's own shader, the scanout of the config) is kept in a global of the config's own
// Lua state, which a config reload starts again with the config's values. "" for a path that is not a plain absolute one.
function onRequest(path) {
    if (typeof path !== "string" || !/^\/[A-Za-z0-9_.\/-]+$/.test(path))
        return "";
    return "function() pcall(function() if grassfield_before_filter == nil then grassfield_before_filter = { shader = hl.get_config(\"decoration.screen_shader\"), "
        + "scanout = hl.get_config(\"render.direct_scanout\") } end hl.config({ decoration = { screen_shader = \"" + path + "\" }, render = { direct_scanout = 0 } }) end) end";
}

// The way back: what was there before, and nothing at all when no filter was put in place.
function offRequest() {
    return "function() pcall(function() local b = grassfield_before_filter if b == nil then return end grassfield_before_filter = nil "
        + "hl.config({ decoration = { screen_shader = b.shader or \"\" }, render = { direct_scanout = b.scanout or 0 } }) end) end";
}
