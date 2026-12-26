.pragma library

// Keyboard, Mouse and Trackpad: whether the session does what the page shows (audit of 2026-12-25, A11-60). The person's own
// ~/.config/hypr/input.lua is read after Settings' files and wins (config/hypr/grassfield/omarchy.lua): someone who came from
// Omarchy with a setting there moved a switch here and nothing changed, without a word. The page compares its values with the ones
// Hyprland holds and says it; `wins` in Settings' file then puts them back on top. Pure functions, unit-tested
// (tests/unit/tst_inputoverride.qml).

const OPTIONS = ["input:kb_layout", "input:kb_variant", "input:repeat_rate", "input:repeat_delay", "input:sensitivity", "input:natural_scroll", "input:left_handed",
    "input:touchpad:natural_scroll", "input:touchpad:tap_to_click", "input:touchpad:clickfinger_behavior"];
// The one question (src/systemguard.cpp allows these very words).
const QUERY = ["hyprctl", "-j", "--batch", OPTIONS.map(o => "getoption " + o).join(";")];

// The answer, one JSON object per option ({"option": "input:repeat_rate", "int": 40, "set": true}) -> {option: value}; anything else
// is left out.
function parse(text) {
    const out = {};
    for (const line of String(text || "").split("\n")) {
        if (line.trim().charAt(0) !== "{")
            continue;
        let o = null;
        try {
            o = JSON.parse(line);
        } catch (e) {
            continue;
        }
        if (OPTIONS.indexOf(o.option) < 0)
            continue;
        for (const kind of ["int", "float", "bool", "str"]) {
            if (o[kind] !== undefined)
                out[o.option] = o[kind];
        }
    }
    return out;
}

// What the Keyboard page shows: `sources` with a Latin layout first (Keyboard.latinFirst, as input.lua puts it).
function keyboard(rate, delay, sources) {
    return {
        "input:repeat_rate": rate,
        "input:repeat_delay": delay,
        "input:kb_layout": sources.map(s => s.layout).join(","),
        "input:kb_variant": sources.map(s => s.variant || "").join(",")
    };
}

function mouse(settings) {
    return {"input:sensitivity": settings.sensitivity, "input:natural_scroll": settings.mouse_natural_scroll, "input:left_handed": settings.left_handed};
}

function trackpad(settings) {
    return {
        "input:sensitivity": settings.sensitivity,
        "input:touchpad:natural_scroll": settings.natural_scroll,
        "input:touchpad:tap_to_click": settings.tap_to_click,
        "input:touchpad:clickfinger_behavior": settings.secondary_click === "two_finger"
    };
}

function same(option, a, b) {
    if (typeof a === "number" && typeof b === "number")
        return Math.abs(a - b) < 0.005;
    // "us," and "us" are one keyboard: Hyprland keeps the text it was given.
    if (option === "input:kb_variant")
        return String(a).replace(/,+$/, "") === String(b).replace(/,+$/, "");
    return a === b;
}

// The options the session holds with another value than the page shows, in the page's order; [] without an answer.
function differing(shown, live) {
    return Object.keys(shown).filter(o => live[o] !== undefined && !same(o, shown[o], live[o]));
}
