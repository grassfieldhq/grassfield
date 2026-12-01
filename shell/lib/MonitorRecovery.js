.pragma library

// Bringing one display back without reading the whole configuration again (audit 2.1 to 2.3: a display black although
// Hyprland lists it, after a DPMS wake, a resume or a hot-plug). Pure functions, unit-tested (tests/unit/tst_monitorrecovery.qml);
// used by the security process's display check (shell/security/idle/DisplayCheck.qml: it owns the displays' power) and by the
// shell's recovery of a display without a mode (shell/platform/Displays.qml).
//
// A configuration reload does not do it: Hyprland 0.56.2 skips a monitor whose active rule matches its rule
// (MonitorRuleManager.cpp ensureMonitorStatus, COMPARISON_FULL_MATCH), and one that failed to get a mode is recorded as
// configured (Monitor.cpp applyMonitorRule), so the reload re-applies nothing there and flashes the whole session. Two ways
// instead, chosen by the compositor itself when the request runs (the same Lua function either way, so the shell never acts
// on a stale idea of the plugin):
//  - with the Grassfield compositor plugin (feature "monitor-reapply"): hl.plugin.grassfield.monitors_reapply(<name>) clears
//    that monitor's active rule, forces its DPMS on and has Hyprland apply its rule in full, what Hyprland does for every
//    monitor when the session comes back from a TTY (Compositor.cpp, the session's changeActive);
//  - without it: a DPMS cycle of that monitor alone, `disable` now and `enable` after DPMS_CYCLE_MS (two requests). A plain
//    `enable` changes nothing on a monitor Hyprland already has on (Monitor.cpp setDPMS returns when the state is the one
//    asked), so the state goes off first; the wait is longer than Hyprland's DPMS fade (fadeDpms, Grassfield's global speed 3:
//    0.3 s), after which the output is really disabled, so the `enable` is a full modeset.
// Hyprland's dpms dispatcher applies to EVERY monitor when its `monitor` selector names none (ConfigActions.cpp Actions::dpms,
// LuaBindingsDispatchers.cpp dsp_dpms: an unknown name gives no monitor), so each request first looks the name up in the
// compositor (hl.get_monitor, compared by exact name) and does nothing when it is not there; the lookup and the request run in
// the same Lua call on the compositor's thread, so the monitor cannot go in between.
// `guarded`: the requests of a process that does not own the displays' power (the shell): the first one acts only on a monitor
// that Hyprland has on, and the `enable` only while every other monitor is on, so they never light a display the security
// process switched off (the lock screen's display-off, the inactivity display-off).

// The wait between the `disable` and the `enable` of a DPMS cycle.
var DPMS_CYCLE_MS = 1500;
// After the `enable`, the wait before the monitors are asked for again (the modeset, or the plugin's re-apply at Hyprland's next
// monitor update, has had time to land).
var LOOK_AGAIN_MS = 1000;

// A connector name as Hyprland prints them (DP-1, HDMI-A-1, eDP-1, DP-1-1, HEADLESS-2): letters, digits, '-', '_', '.', at most 32.
// Nothing else reaches a request (it is written into a Lua string).
function validName(name) {
    return typeof name === "string" && /^[A-Za-z0-9._-]{1,32}$/.test(name);
}

function lookup(name, guarded, wantOn) {
    let s = "local n = \"" + name + "\"; local m = hl.get_monitor(n); if not m or m.name ~= n";
    if (guarded && wantOn)
        s += " or not m.dpms_status";
    else if (!wantOn)
        s += " or m.dpms_status";
    return s + " then return end; ";
}

// The first request (a Lua function for Hyprland.dispatch): the plugin's re-apply, or the `disable` of a DPMS cycle. "" for a
// name that is not one.
function reapplyRequest(name, guarded) {
    if (!validName(name))
        return "";
    return "function() " + lookup(name, guarded === true, true)
        + "local p = hl.plugin and hl.plugin.grassfield; if p and p.monitors_reapply then p.monitors_reapply(n) "
        + "else hl.dispatch(hl.dsp.dpms({ action = \"disable\", monitor = n })) end end";
}

// The second request, DPMS_CYCLE_MS later: the `enable` that ends a DPMS cycle. Sent whichever way the first went (with the
// plugin the monitor is on already and it does nothing), so a cycle can never end with the monitor left off. "" for a name
// that is not one.
function enableRequest(name, guarded) {
    if (!validName(name))
        return "";
    let s = "function() " + lookup(name, guarded === true, false);
    if (guarded === true)
        s += "for _, o in ipairs(hl.get_monitors()) do if o.name ~= n and not o.dpms_status then return end end; ";
    return s + "hl.dispatch(hl.dsp.dpms({ action = \"enable\", monitor = n })) end";
}

// ---- Did the displays come back? (Hyprland's own `monitors` answer, Quickshell's lastIpcObject values) ----
// What can be read there: the DPMS state Hyprland holds and the mode it set. A monitor whose DPMS commit failed (no CRTC, a
// rejected commit) is listed on, at its size, and black: only the compositor can tell that one, by the frames its output
// presented. The Grassfield compositor plugin does (feature "monitor-presented", docs/specs/compositor.md "Monitor presented"):
// PRESENTED_REQUEST on Hyprland's request socket answers, per monitor, whether its output presented a frame since its last
// DPMS change, mode change or re-apply (presentedOf). Without the plugin, or with a plugin without that feature, Hyprland answers
// "unknown request" and the list alone is judged; see shell/security/idle/DisplayCheck.qml.

// What a check sends on Hyprland's request socket (`hyprctl -j grassfield-presented`).
var PRESENTED_REQUEST = "j/grassfield-presented";

// The answer to PRESENTED_REQUEST: {name: true | false} for the monitors the plugin named, or null when it is no such reply
// (no plugin, a plugin without the feature: "unknown request"; a broken or foreign answer). A name that is not one, or a value
// that is not a boolean, is left out: a monitor not named is judged by Hyprland's list alone.
function presentedOf(reply) {
    let doc = null;
    try {
        doc = JSON.parse(String(reply));
    } catch (e) {
        return null;
    }
    if (!doc || typeof doc !== "object" || doc.v !== "gfc/1" || doc.type !== "presented")
        return null;
    const named = doc.monitors;
    if (!named || typeof named !== "object" || Array.isArray(named))
        return null;
    const out = {};
    for (const name of Object.keys(named)) {
        if (validName(name) && typeof named[name] === "boolean")
            out[name] = named[name];
    }
    return out;
}

// The monitors of an answer that are enabled and did not come back: [{name, why}], why "off" (Hyprland holds it off),
// "no mode" (on without a mode: 0x0) or "no frame" (on, at its size, but `presented`, presentedOf's answer of the same check,
// says its output presented nothing since it was turned on: black). An answer without a name, without a DPMS state or without
// numeric sizes (in flight) says nothing, and a disabled monitor is not wanted on. `presented` null or absent, or a monitor it
// does not name: Hyprland's list alone.
function failing(monitors, presented) {
    const list = Array.isArray(monitors) ? monitors : [];
    const frames = presented && typeof presented === "object" && !Array.isArray(presented) ? presented : null;
    const out = [];
    for (const o of list) {
        if (!o || typeof o !== "object" || !validName(o.name) || o.disabled === true)
            continue;
        if (o.dpmsStatus === false)
            out.push({name: o.name, why: "off"});
        else if (o.dpmsStatus === true && typeof o.width === "number" && typeof o.height === "number" && (o.width <= 0 || o.height <= 0))
            out.push({name: o.name, why: "no mode"});
        else if (o.dpmsStatus === true && frames !== null && Object.prototype.hasOwnProperty.call(frames, o.name) && frames[o.name] === false)
            out.push({name: o.name, why: "no frame"});
    }
    return out;
}

// "DP-1 (off), DP-2 (no mode)" for the journal.
function describe(list) {
    return (Array.isArray(list) ? list : []).map(f => f.name + " (" + f.why + ")").join(", ");
}
