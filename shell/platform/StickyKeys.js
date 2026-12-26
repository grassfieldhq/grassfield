.pragma library

// The modifier keys Sticky Keys holds (ADR-0097), from the compositor plugin's gfc/1 "keys-held" event. Pure functions, tested in
// tests/unit/tst_stickykeys.qml.

var KEYS = ["ctrl", "alt", "shift", "super", "altgr"];
var SYMBOLS = {ctrl: "⌃", alt: "⌥", shift: "⇧", super: "⌘", altgr: "⌥"};

// {latched: ["shift"], locked: ["ctrl"]} (known keys, each once), or null when `data` is not that event.
function parse(data) {
    let msg = null;
    try {
        msg = JSON.parse(data);
    } catch (e) {
        return null;
    }
    if (!msg || typeof msg !== "object" || msg.v !== "gfc/1" || msg.type !== "keys-held" || !Array.isArray(msg.latched) || !Array.isArray(msg.locked))
        return null;
    const locked = KEYS.filter(k => msg.locked.indexOf(k) >= 0);
    return {latched: KEYS.filter(k => msg.latched.indexOf(k) >= 0 && locked.indexOf(k) < 0), locked: locked};
}

// What the bar draws, in the keyboard's order: [{key, text, locked}]. `names` gives each key's name in the person's language; an Apple
// keyboard's keys go by their symbols, as in the menus (style "mac").
function items(held, names, style) {
    return KEYS.filter(k => held.latched.indexOf(k) >= 0 || held.locked.indexOf(k) >= 0)
        .map(k => ({key: k, text: style === "mac" ? SYMBOLS[k] : names[k], locked: held.locked.indexOf(k) >= 0}));
}
