.pragma library

// What the plugin says of the pointer (docs/specs/capture-suite.md § 3.4; ADR-0066 slice D1, ADR-0079 section 5). Pure:
// PointerReports.qml listens and asks.

// Layout coordinates beyond this are no place (the plugin's own limit).
const FAR = 1e6;

function _event(text) {
    if (typeof text !== "string" || text.length > 1024)
        return null;
    let msg = null;
    try {
        msg = JSON.parse(text);
    } catch (e) {
        return null;
    }
    return msg && typeof msg === "object" && msg.v === "gfc/1" ? msg : null;
}

function _place(x, y) {
    const ok = v => typeof v === "number" && isFinite(v) && Math.abs(v) <= FAR;
    return ok(x) && ok(y) ? {x: x, y: y} : null;
}

// A `pointer-click` event of the plugin: {x, y} where a button was pressed, or null for anything else.
function click(text) {
    const msg = _event(text);
    if (!msg || msg.type !== "pointer-click")
        return null;
    return _place(msg.x, msg.y);
}

// A `pointer-shake` event: {x, y} where the pointer was when the shake was seen, or null.
function shake(text) {
    const msg = _event(text);
    if (!msg || msg.type !== "pointer-shake")
        return null;
    return _place(msg.x, msg.y);
}

// Hyprland's answer to "j/cursorpos": where the pointer is, {x, y}, or null.
function position(text) {
    let at = null;
    try {
        at = JSON.parse(String(text));
    } catch (e) {
        return null;
    }
    return at && typeof at === "object" ? _place(at.x, at.y) : null;
}
