.pragma library

// Settings > Windows > Compositor Extension: what `grassfield-compositor-rebuild --status` and `--session` answer (key=value lines),
// as the shell reads them (shell/platform/ExtensionStatus.js). Pure functions, unit-tested (tests/unit/tst_settingsextension.qml).

var TOOL = "/usr/lib/grassfield/grassfield-compositor-rebuild";
// The build tools, installed in Omarchy's terminal: one command, the same words as src/systemguard.cpp isLaunch.
var INSTALL_TOOLS = "omarchy-pkg-add cmake gcc make pkgconf hyprwayland-scanner lua wayland-protocols";

function values(text) {
    const out = {state: "", result: "", reason: "", version: "", tools: ""};
    for (const line of String(text === undefined || text === null ? "" : text).split("\n")) {
        const m = /^(state|result|reason|version|tools)=([A-Za-z0-9._-]{1,64})$/.exec(line.trim());
        if (m && out[m[1]] === "")
            out[m[1]] = m[2];
    }
    return out;
}

// The state of the group's first row:
//   "ready"      a build matches the installed Hyprland;
//   "stale"      the person's own build is of an older Grassfield;
//   "mismatch"   none is made for the installed Hyprland;
//   "missing"    the extension's package is not installed;
//   "unknown"    no answer.
function stateOf(v) {
    if (v.state === "match")
        return "ready";
    if (v.state === "mismatch")
        return v.reason === "stale-build" ? "stale" : "mismatch";
    return v.reason === "not-installed" ? "missing" : "unknown";
}

// "v0.57.2" -> "0.57.2", "" when it is not known.
function hyprland(v) {
    return v.version === "" || v.version === "unknown" ? "" : v.version.replace(/^v/, "");
}

// How a repair ended: "loaded" (in use now), "built" (from the next login on), "failed".
function outcomeOf(v) {
    return v.result === "loaded" || v.result === "built" ? v.result : "failed";
}
