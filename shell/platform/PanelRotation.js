.pragma library

// The picture turned with the computer (Settings > Displays; ADR-0095, docs/specs/settings.md "The picture turns with the computer"):
// what the sensor says and the requests to Hyprland. Pure functions, unit-tested; PanelRotation.qml runs the reader and sends the requests.

// iio-sensor-proxy's words for how the computer is held, and Hyprland's transform (quarter turns) that keeps the picture upright.
const TURNS = {"normal": 0, "left-up": 1, "bottom-up": 2, "right-up": 3};

// One line of `monitor-sensor --accel`: {present, orientation} for what it changes, null for a line that says nothing of it.
//   "=== Has accelerometer (orientation: normal, tilt: vertical)", "=== No accelerometer", "    Accelerometer orientation changed: left-up",
//   "--- iio-sensor-proxy vanished, waiting for it to appear"
function readLine(line) {
    const has = /^=== Has accelerometer \(orientation: ([a-z-]+)/.exec(line);
    if (has)
        return {present: true, orientation: TURNS[has[1]] !== undefined ? has[1] : ""};
    if (/^=== No accelerometer/.test(line) || /^--- iio-sensor-proxy vanished/.test(line))
        return {present: false, orientation: ""};
    const changed = /^\s*Accelerometer orientation changed: ([a-z-]+)\s*$/.exec(line);
    return changed && TURNS[changed[1]] !== undefined ? {present: true, orientation: changed[1]} : null;
}

// The built-in panel when it is the only display on: with another one connected the computer stands on a desk, and turning the panel
// would lay it over its neighbour. `monitors`: Hyprland's own `monitors` answer. Null otherwise.
function panel(monitors) {
    const on = (monitors || []).filter(m => m && m.name && m.disabled !== true);
    return on.length === 1 && /^(eDP|LVDS|DSI)-/.test(on[0].name) ? on[0] : null;
}

// Lua function for Hyprland's eval (Quickshell wraps it as `return hl.dispatch(<request>)`): the panel's own mode, place and scale with
// another turn, and the touch screen and the pen turned with it (Hyprland does not turn them by itself). "" for anything unexpected.
function request(monitor, turn) {
    if (!monitor || [0, 1, 2, 3].indexOf(turn) < 0 || !/^[A-Za-z]+-[A-Za-z0-9-]{1,16}$/.test(monitor.name))
        return "";
    const n = v => Number(v);
    if (![monitor.width, monitor.height, monitor.refreshRate, monitor.x, monitor.y, monitor.scale].every(v => isFinite(n(v))) || !(n(monitor.width) > 0) || !(n(monitor.scale) > 0))
        return "";
    const rule = "{ output = \"" + monitor.name + "\", mode = \"" + Math.round(n(monitor.width)) + "x" + Math.round(n(monitor.height)) + "@" + n(monitor.refreshRate).toFixed(2)
        + "\", position = \"" + Math.round(n(monitor.x)) + "x" + Math.round(n(monitor.y)) + "\", scale = " + n(monitor.scale).toFixed(6) + ", transform = " + turn + " }";
    // The panel's colour profile (Settings > Displays) goes on with it: a new rule without one would drop it.
    const keys = ["\"" + monitor.name + "\""];
    if (/^[\x20-\x7e]{1,160}$/.test(String(monitor.description ?? "")) && !/["\\]/.test(monitor.description))
        keys.push("\"desc:" + monitor.description + "\"");
    return "function() local rule = " + rule + " local d = package.loaded[\"grassfield.displays\"] for _, k in ipairs({ " + keys.join(", ")
        + " }) do if d and d.icc and d.icc[k] then rule.icc = d.icc[k] end end pcall(hl.monitor, rule) pcall(hl.config, { input = { touchdevice = { transform = " + turn + " }, tablet = { transform = " + turn + " } } }) end";
}
