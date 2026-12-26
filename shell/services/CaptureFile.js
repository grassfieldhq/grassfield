.pragma library

// The capture helper's private state as the shell reads it (packaging/bin/grassfield-capture, ADR-0045 OC-1; spec
// docs/specs/system-dialogs.md "Screen recording" SC16): where the file is, what it says once checked, the seconds left of a
// countdown, the elapsed time of a recording, and where the countdown plate goes. Pure functions (tests/unit/tst_capturefile.qml).
//
// The file is the user's own (0600 in a 0700 folder, written by rename) and still data: every field is checked, a field that
// does not read is dropped, and a file that does not read at all is "idle".

// "starting": a recording's helper has begun (written at once, before anything slow), "selecting": its crosshair shows,
// "shooting": the helper is about to take pixels and waits (1 s at most) for the shell's acknowledgement, "frozen": it holds
// grabbed frames and waits for the choice (ADR-0066 D-1, D-2).
var PHASES = ["idle", "starting", "selecting", "countdown", "recording", "shooting", "frozen"];

// The helper's `seq` (a random 64-bit hex, 16 digits today) and the frozen state's `token` (128 bits, 32 digits): hex only, so
// that nothing but hex ever reaches the acknowledgement file or a helper argument. The `seq` limit keeps the file far under the
// 64 bytes the helper accepts.
var SEQ = /^[0-9A-Fa-f]{1,32}$/;
var TOKEN = /^[0-9A-Fa-f]{1,64}$/;

// Whether the shell must stop the helper now: the session is locked (or locking) and a capture is anything but idle. Asked on
// every change of either, so that a recording that becomes active after the lock (its helper was slow to start, or the shell
// restarted under the lock and reads the state late) is stopped too, not only one running when the lock came (security review
// of OC-1, MEDIUM).
function stopNeeded(locked, phase) {
    return locked === true && PHASES.indexOf(phase) > 0;
}

// Whether the desktop icons are hidden (Options > Hide Desktop Icons, capture.hideDesktopIcons): the option is on and the toolbar is
// open or has just started the helper (`armed`), or the helper's phase is anything but idle (a countdown, the picture, a recording).
function hidesIcons(enabled, armed, phase) {
    return enabled === true && (armed === true || PHASES.indexOf(phase) > 0);
}
// Whether a recording is under way as far as the notices go: its phase, or any phase but idle of a state whose kind is "recording"
// (its countdown, its crosshair): a banner posted before the picture starts must not be on the screen in it.
function recordingActive(phase, kind) {
    return phase === "recording" || (kind === "recording" && PHASES.indexOf(phase) > 0);
}

// Whether a recording asks for Calm (no banner but critical ones, no alert or notification sound; they stay in the Feed): a
// recording under way (recordingActive) with Options > Calm While Recording on (capture.recordCalm). A runtime fact only: nothing is
// saved, so a crash, a restart or a log out cannot leave anything on, and the person's own Calm (calm.on) is never changed.
function recordingCalm(phase, kind, enabled) {
    return enabled === true && recordingActive(phase, kind);
}

// Whether the notifications are silenced: the person's own Calm, as saved, or a recording that asks for Calm (recordingCalm).
function silenced(calmOn, phase, kind, enabled) {
    return calmOn === true || recordingCalm(phase, kind, enabled);
}

// Frames the desktop icons' surface presents after they are hidden before a picture may be taken (the first may have been under
// way already).
var ICON_FRAMES = 2;

// Whether the desktop icons are off the screen as far as the shell can tell, for the acknowledgement of a `shooting` state: the
// option is off, or the icons are hidden and `frames` frames were presented since, or the bounded wait is over (`waited`: a picture
// never hangs on a surface that presents nothing).
function iconsReady(enabled, hidden, frames, waited) {
    return enabled !== true || waited === true || (hidden === true && frames >= ICON_FRAMES);
}
var OUTPUT_NAME = /^[A-Za-z0-9._-]{1,64}$/;

// $XDG_RUNTIME_DIR/grassfield/capture-state.json, the helper's path; in a dev session with GRASSFIELD_STATE_HOME, a file of the
// dev state instead (a dev shell never reads the real session's, as KeyWindowFile.path). "" when neither is known.
function statePath(stateHome, runtimeDir) {
    if (stateHome)
        return String(stateHome) + "/capture-state.json";
    if (runtimeDir)
        return String(runtimeDir) + "/grassfield/capture-state.json";
    return "";
}

function finite(v) {
    return typeof v === "number" && isFinite(v);
}

// {x, y, w, h} in the compositor's logical coordinates, or null.
function rect(r) {
    if (r === null || typeof r !== "object" || Array.isArray(r))
        return null;
    if (!finite(r.x) || !finite(r.y) || !finite(r.w) || !finite(r.h) || r.w <= 0 || r.h <= 0)
        return null;
    return {x: r.x, y: r.y, w: r.w, h: r.h};
}

// What a frozen screen is for (the state's `kind`; ADR-0066 D-1).
var KINDS = ["shot", "recording", "tool"];
// The frames of a frozen state: at most one per display, each a file of the helper's frozen folder by its name alone. The path is
// made here from the state's own folder, never read from the state.
var FROZEN_FOLDER = "frozen";
var FRAME_NAME = /^[0-9]{1,2}\.ppm$/;
var FRAMES_MAX = 16;

// [{output, path, rect, scale}] of a frozen state, or [] when any frame does not read (a frozen screen is shown whole or not at
// all), when two frames name one display, or when the folder is not known.
function frames(list, folder) {
    if (!Array.isArray(list) || list.length < 1 || list.length > FRAMES_MAX || typeof folder !== "string" || folder === "")
        return [];
    const out = [];
    for (const f of list) {
        const r = f !== null && typeof f === "object" ? rect(f.rect) : null;
        if (r === null || typeof f.output !== "string" || !OUTPUT_NAME.test(f.output) || typeof f.name !== "string" || !FRAME_NAME.test(f.name)
                || !finite(f.scale) || f.scale < 0.1 || f.scale > 16 || out.some(o => o.output === f.output))
            return [];
        out.push({output: f.output, path: folder + "/" + FROZEN_FOLDER + "/" + f.name, rect: r, scale: f.scale});
    }
    return out;
}

// The state read from the file's text: {phase, kind, until, started, rect, output, seq, token, mode, frames}. `folder` is the state
// file's own folder (the frozen frames are in it). `until` and `started` are ms since the
// epoch (0 when absent); a countdown without its end and a recording without its start read as idle (nothing to show).
function parse(text, folder) {
    const idle = {phase: "idle", kind: "", until: 0, started: 0, rect: null, output: "", seq: "", token: "", mode: "", frames: []};
    let doc = null;
    try {
        doc = JSON.parse(String(text || ""));
    } catch (e) {
        return idle;
    }
    if (doc === null || typeof doc !== "object" || Array.isArray(doc) || doc.v !== 1 || PHASES.indexOf(doc.phase) < 0)
        return idle;
    const out = {
        phase: doc.phase,
        kind: KINDS.indexOf(doc.kind) >= 0 ? doc.kind : "",
        until: finite(doc.until) && doc.until > 0 ? doc.until : 0,
        started: finite(doc.started) && doc.started > 0 ? doc.started : 0,
        rect: rect(doc.rect),
        output: typeof doc.output === "string" && OUTPUT_NAME.test(doc.output) ? doc.output : "",
        // Only the phase that owns each field carries it. A `shooting` or `frozen` state whose field does not read keeps its
        // phase (the lock must still stop it) and an empty field (it is never acknowledged).
        seq: doc.phase === "shooting" && typeof doc.seq === "string" && SEQ.test(doc.seq) ? doc.seq : "",
        token: doc.phase === "frozen" && typeof doc.token === "string" && TOKEN.test(doc.token) ? doc.token : "",
        // A frozen screenshot: whether only a window can be chosen ("window"), and the pictures to show.
        mode: doc.phase === "frozen" ? (doc.mode === "window" ? "window" : "selection") : "",
        frames: doc.phase === "frozen" ? frames(doc.frames, folder) : []
    };
    if ((out.phase === "countdown" && out.until === 0) || (out.phase === "recording" && out.started === 0))
        return idle;
    return out;
}

// The answer to a frozen screen as the helper's arguments (`choose`, ADR-0066 D-1): the area chosen ("X,Y WxH", the compositor's
// logical coordinates), or a cancel when `geometry` is "". [] when the token or the geometry does not read: nothing is run.
var CHOICE_TOKEN = /^[0-9a-f]{32}$/;
var CHOICE_GEOMETRY = /^-?[0-9]{1,6},-?[0-9]{1,6} [1-9][0-9]{0,5}x[1-9][0-9]{0,5}$/;
function chooseArgs(token, geometry) {
    if (typeof token !== "string" || !CHOICE_TOKEN.test(token))
        return [];
    if (geometry === "")
        return ["choose", "--token", token, "--cancel"];
    return typeof geometry === "string" && CHOICE_GEOMETRY.test(geometry) ? ["choose", "--token", token, "--geometry", geometry] : [];
}

// Whether the shell must acknowledge the helper's `shooting` state now: it has a valid `seq`, the thumbnails are hidden (unmapped
// and one frame passed), and this `seq` was not acknowledged yet. Returns the `seq` to write, or "".
function ackNeeded(state, hidden, acked, iconsReady) {
    if (hidden !== true || iconsReady === false || !state || state.phase !== "shooting" || state.seq === "" || state.seq === acked)
        return "";
    return state.seq;
}

// Whole seconds left of a countdown ending at `until` (5, 4, ... 1), 0 once it is over.
function secondsLeft(now, until) {
    if (!finite(now) || !finite(until) || until <= now)
        return 0;
    return Math.ceil((until - now) / 1000);
}

function pad(n) {
    return n < 10 ? "0" + n : String(n);
}

// The elapsed time of a recording, as the menu bar shows it: m:ss, then h:mm:ss from an hour (never negative: a clock that
// went back shows 0:00).
function elapsed(ms) {
    const s = finite(ms) && ms > 0 ? Math.floor(ms / 1000) : 0;
    const h = Math.floor(s / 3600);
    const m = Math.floor(s % 3600 / 60);
    return (h > 0 ? h + ":" + pad(m) : String(m)) + ":" + pad(s % 60);
}

// The display the countdown plate shows on (`screens`: [{name, x, y, width, height}], logical): the state's display when it
// still exists, else the one holding the centre of the state's area, else "".
function plateScreen(state, screens) {
    const list = Array.isArray(screens) ? screens : [];
    if (state.output !== "" && list.some(s => s.name === state.output))
        return state.output;
    const r = state.rect;
    if (!r)
        return "";
    const cx = r.x + r.w / 2;
    const cy = r.y + r.h / 2;
    const hit = list.find(s => cx >= s.x && cx < s.x + s.width && cy >= s.y && cy < s.y + s.height);
    return hit ? hit.name : "";
}

// The helper's result file (ADR-0066 D-1, packaging/bin/grassfield-capture write_result): $XDG_RUNTIME_DIR/grassfield/
// capture-result.json, 0600, replaced by rename after a saved picture or recording. It is data like the state: every field is
// checked and a file that does not read is no result (null). The paths are only text here; CaptureThumbs.js decides whether one
// may be shown or acted on (never the folder the file names).
var RESULT_KINDS = ["shot", "recording", "text"];
var RESULT_ID = /^[0-9A-Fa-f]{1,32}$/;
// At most this many paths (one picture per display), each at most this long (PATH_MAX).
var RESULT_MAX_PATHS = 16;
var RESULT_MAX_PATH = 4096;

// The result file next to the state file (a dev session: in the dev state folder, as the state).
function resultPath(stateHome, runtimeDir) {
    const state = statePath(stateHome, runtimeDir);
    return state === "" ? "" : state.substring(0, state.lastIndexOf("/")) + "/capture-result.json";
}

// The pixel size of the picture: whole numbers, each 1 to 1,000,000, else null (the card then takes a default shape).
function pixelSize(p) {
    if (p === null || typeof p !== "object" || Array.isArray(p))
        return null;
    const ok = v => typeof v === "number" && isFinite(v) && Math.floor(v) === v && v >= 1 && v <= 1000000;
    return ok(p.w) && ok(p.h) ? {w: p.w, h: p.h} : null;
}

// {id, kind, paths, primary, output, rect, scale, pixels, time, text}, or null.
function parseResult(text) {
    let doc = null;
    try {
        doc = JSON.parse(String(text || ""));
    } catch (e) {
        return null;
    }
    if (doc === null || typeof doc !== "object" || Array.isArray(doc) || doc.v !== 1)
        return null;
    if (typeof doc.id !== "string" || !RESULT_ID.test(doc.id) || RESULT_KINDS.indexOf(doc.kind) < 0)
        return null;
    if (!Array.isArray(doc.paths) || doc.paths.length > RESULT_MAX_PATHS)
        return null;
    if (doc.kind === "text") {
        // Capture Text (slice C3): the recognised text was copied; there is no file, so no path (and "" is never taken for one).
        if (doc.paths.length !== 0 || (doc.primary !== "" && doc.primary !== undefined && doc.primary !== null))
            return null;
    } else {
        if (doc.paths.length < 1 || !doc.paths.every(p => typeof p === "string" && p.length > 0 && p.length <= RESULT_MAX_PATH))
            return null;
        // `primary` is the first path by contract; one that differs is a file the helper did not write.
        if (doc.primary !== doc.paths[0])
            return null;
    }
    return {
        id: doc.id,
        kind: doc.kind,
        paths: doc.paths.slice(),
        primary: doc.kind === "text" ? "" : doc.primary,
        output: typeof doc.output === "string" && OUTPUT_NAME.test(doc.output) ? doc.output : "",
        rect: rect(doc.rect),
        scale: finite(doc.scale) && doc.scale >= 0.1 && doc.scale <= 16 ? doc.scale : 1,
        pixels: pixelSize(doc.pixels),
        time: finite(doc.time) && doc.time > 0 ? doc.time : 0,
        text: typeof doc.text === "string" ? doc.text.substring(0, 512) : "",
        // A text result that came from a QR code (a flag only: the data is never in the file).
        qr: doc.kind === "text" && doc.qr === true
    };
}

// Whether a result was written close enough to `now` (ms) to be shown: a file left from before the shell started is not.
function resultFresh(result, now, windowMs) {
    return result !== null && result !== undefined && finite(now) && finite(windowMs) && result.time > 0 && Math.abs(now - result.time) <= windowMs;
}

// The plate's centre in that display's own coordinates: the centre of the area when it lies there, else the display's centre.
function plateCentre(state, screen) {
    const r = state.rect;
    if (r && screen) {
        const cx = r.x + r.w / 2 - screen.x;
        const cy = r.y + r.h / 2 - screen.y;
        if (cx >= 0 && cx < screen.width && cy >= 0 && cy < screen.height)
            return {x: cx, y: cy};
    }
    return {x: screen ? screen.width / 2 : 0, y: screen ? screen.height / 2 : 0};
}
