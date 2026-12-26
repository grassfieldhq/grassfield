.pragma library

// Software Update (ADR-0033 d; docs/specs/updates.md U2, U4, U7, U18-U22): the decisions of the shell's SoftwareUpdate.qml and
// of Settings' Software Update pane, pure (unit-tested by tests/unit/tst_softwareupdate.qml). The shell runs
// grassfield-update-check, a one-shot child, and keeps its last answer in software-update.json (version 1, ADR-0020) with the
// versions already announced; Settings reads that file.

const STATES = ["not-set-up", "repair", "blocking", "up-to-date", "available", "failed", "update-running", "busy"];
// A check that worked: `not-set-up` too, which lists the system's updates without Grassfield's (ADR-0033 "Step 2 as built").
const SUCCESS = ["up-to-date", "available", "not-set-up"];
// The answers that carry releases: what the badge, the menu and the notices count (owner decision O3: Grassfield's and Omarchy's).
const LISTING = ["available", "not-set-up"];
// The checker caps its line at 256 KiB; anything longer is not one of its answers.
const MAX_TEXT = 300 * 1024;
const MAX_ANNOUNCED = 32;
// software-update.json holds one answer and the last success kept beside it: anything much longer is not the shell's file.
const MAX_FILE = 1024 * 1024;
const CHANNELS = ["stable", "beta", "custom", "repair", "off"];

function isObject(v) {
    return v !== null && typeof v === "object" && !Array.isArray(v);
}

function iso(ms) {
    return new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z");
}

// Milliseconds since the epoch of an ISO time, 0 when there is none.
function timeOf(value) {
    const t = Date.parse(String(value || ""));
    return isNaN(t) ? 0 : t;
}

// The checker's answer (one JSON object, version 1, a known state), or null when the text is not one.
function parse(text) {
    if (typeof text !== "string" || text.length === 0 || text.length > MAX_TEXT)
        return null;
    let o;
    try {
        o = JSON.parse(text);
    } catch (e) {
        return null;
    }
    return isObject(o) && o.version === 1 && STATES.indexOf(o.state) >= 0 ? o : null;
}

// The answer recorded for a run that gave none: it could not start, it was stopped, or what it printed was not an answer.
function noAnswer(now, message) {
    return {version: 1, state: "failed", error: "unavailable", message: message, checkedAt: iso(now)};
}

// software-update.json read back: its object with `announced` (strings, the newest last), or an empty file.
function normalize(file) {
    const f = isObject(file) && file.version === 1 ? file : {version: 1, state: ""};
    const announced = Array.isArray(f.announced) ? f.announced.filter(s => typeof s === "string").slice(-MAX_ANNOUNCED) : [];
    return Object.assign({}, f, {announced: announced});
}

// The last successful answer a file holds: its own when the last check succeeded, else the one it kept (ADR-0033 d.6).
function lastSuccess(file) {
    if (!isObject(file))
        return null;
    if (SUCCESS.indexOf(file.state) >= 0)
        return file;
    return isObject(file.previous) && SUCCESS.indexOf(file.previous.state) >= 0 ? file.previous : null;
}

function successPart(a) {
    const out = {};
    for (const k of ["state", "channel", "checkedAt", "lastSuccessAt", "grassfield", "omarchy", "others", "otherPackages", "otherPackagesTruncated", "downloadSize", "rollout"]) {
        if (a[k] !== undefined)
            out[k] = a[k];
    }
    return out;
}

// The file after an answer: the answer, the announced versions and the pending logout kept, and, when the answer is a
// failure (failed, blocking, update-running), the last successful answer as `previous`, so what was found stays shown with
// its time. not-set-up (a success without Grassfield's repository) and repair keep nothing. A busy answer (another run of
// the checker holds its lock) changes nothing: null.
function combine(file, answer) {
    if (!isObject(answer) || answer.state === "busy")
        return null;
    const f = normalize(file);
    const out = Object.assign({}, answer, {announced: f.announced});
    delete out.previous;
    delete out.logoutPending;
    delete out.toolkitLogout;
    if (["failed", "blocking", "update-running"].indexOf(answer.state) >= 0) {
        const last = lastSuccess(f);
        if (last)
            out.previous = successPart(last);
    }
    // An answer given before the checker ran (busy, update-running) or by no checker (noAnswer) carries no toolkit: the
    // file's list stays, so the pane's sentence does not fall back meanwhile (the integrator's review of 9043ac4, nit 7).
    if (out.toolkit === undefined && f.toolkit !== undefined)
        out.toolkit = f.toolkit;
    if (f.toolkitAsked !== undefined)
        out.toolkitAsked = f.toolkitAsked;
    if (f.logoutPending === true)
        out.logoutPending = true;
    if (f.toolkitLogout === true)
        out.toolkitLogout = true;
    if (f.holdRefusedAt !== undefined)
        out.holdRefusedAt = f.holdRefusedAt;
    return out;
}

// ADR-0041 step 2a, owner decision of 2026-11-08 (R7-INS-03): a Grassfield rebuild is expected within 7 days of an Omarchy move the hold
// refuses. The clock (`holdRefusedAt`, ms, in the shell's own state file, never in /etc) starts at the FIRST refused update of the
// current toolkit move and is never moved by a later refusal; it is cleared when an update goes through (the hold is satisfied again, or
// the user allowed system updates and the next run installed them). Within the 7 days the sentence says a compatible update is expected
// soon; from the 7th day on it puts "Allow system updates Grassfield hasn't tested…" forward.
const HOLD_WAIT_MS = 7 * 24 * 60 * 60 * 1000;
function validStamp(t) {
    return typeof t === "number" && isFinite(t) && t > 0;
}
function withHoldRefused(file, nowMs) {
    const out = normalize(file);
    if (!validStamp(out.holdRefusedAt))
        out.holdRefusedAt = Math.floor(nowMs);
    return out;
}
function holdWaitStarted(file) {
    return validStamp(normalize(file).holdRefusedAt);
}
function withoutHoldRefused(file) {
    const out = normalize(file);
    delete out.holdRefusedAt;
    return out;
}
// The 7 days are over: exactly 7 days after the first refusal counts as over; no stamp, or one in the future, is not.
function holdWaitOver(file, nowMs) {
    const t = normalize(file).holdRefusedAt;
    return validStamp(t) && nowMs - t >= HOLD_WAIT_MS;
}

// The number of releases available (owner decision O3: Grassfield's and Omarchy's, 0 to 2), from the last success; with
// Grassfield updates off (not-set-up), Omarchy's still counts.
function releases(file) {
    const s = lastSuccess(file);
    if (!s || LISTING.indexOf(s.state) < 0)
        return 0;
    return (isObject(s.grassfield) && s.grassfield.available ? 1 : 0) + (isObject(s.omarchy) && s.omarchy.available ? 1 : 0);
}

// ADR-0041 step 2b (U31): the toolkit as the checker lists it ([{name, installed, installedAt, built, moved}]); [] when the
// answer (or the file) carries no list (an older checker, a `busy` or `update-running` answer before the file kept one).
function toolkitPackages(answer) {
    const t = isObject(answer) && isObject(answer.toolkit) && Array.isArray(answer.toolkit.packages) ? answer.toolkit.packages : [];
    return t.filter(p => isObject(p) && typeof p.name === "string" && p.name !== "" && typeof p.installed === "string");
}

// The installed versions a log out was already asked for on an install time the checker could not read ({name: installed},
// the file's `toolkitAsked`): asked once, then not again for the same installed version (a pacman database outside its
// default path has no readable entry; without this every session would ask again).
function toolkitAsked(file) {
    const a = isObject(file) && isObject(file.toolkitAsked) ? file.toolkitAsked : {};
    const out = {};
    for (const k of Object.keys(a)) {
        if (typeof a[k] === "string")
            out[k] = a[k];
    }
    return out;
}

// The packages replaced under the running session: installed at or after `sessionStartMs`, or at a time the checker could
// not read and not asked for yet (`asked`, the safe side: a log out asked for nothing is a nuisance, a session kept on a
// library that was replaced is a crash waiting). Whatever the build's record says: a pkgrel rebuild replaces the file too.
// A package installed before the session started is what the session already runs on: no log out for it.
function toolkitReplaced(answer, sessionStartMs, asked) {
    const a = asked || {};
    return toolkitPackages(answer).filter(p => {
        // Dated later than the clock says: another clock wrote it, before the session as far as anyone can tell (A12-07).
        if (p.ahead === true)
            return false;
        const at = timeOf(p.installedAt);
        return at > 0 ? at >= sessionStartMs : a[p.name] !== p.installed;
    });
}

function toolkitLogout(answer, sessionStartMs, asked) {
    return toolkitReplaced(answer, sessionStartMs, asked).length > 0;
}

// The file says a log out for the toolkit was found due in THIS session (its flag, and the announcement marked with this
// session's start): a shell restarted in the same session keeps it due, even when the packages' install times could not be
// read and were recorded as asked for (the integrator's review of f8b0916, round 3). Another session's flag is stale.
function toolkitDueFromFile(file, sessionStartMs) {
    const f = normalize(file);
    return f.toolkitLogout === true && f.announced.indexOf("toolkit " + sessionStartMs) >= 0;
}

// The file with the packages of `replaced` whose install time could not be read recorded as asked for.
function withToolkitAsked(file, replaced) {
    const out = normalize(file);
    const a = toolkitAsked(out);
    for (const p of replaced || []) {
        if (!(timeOf(p.installedAt) > 0))
            a[p.name] = p.installed;
    }
    out.toolkitAsked = a;
    return out;
}

// The packages that moved away from the record this Grassfield was built with (U27's rule): for the log line, never for a
// sentence (the integrator's decision on #77: an update notice never names libraries).
function toolkitMoved(answer) {
    return toolkitPackages(answer).filter(p => p.moved === true);
}

// The session's start, in ms: Hyprland's own, from HYPRLAND_INSTANCE_SIGNATURE ("<hash>_<unix seconds>_<n>"), the same
// across a restart of the shell (a shell restarted after an upgrade would otherwise date the upgrade before its own start
// and ask for nothing, while the compositor keeps running on the replaced libraries); never later than `fallbackMs` (the
// shell's start: a later signature would hide installs), and `fallbackMs` without a signature or with one of another shape.
function sessionStart(signature, fallbackMs) {
    const m = /^[0-9a-fA-F]+_([0-9]{1,11})_[0-9]+$/.exec(String(signature || ""));
    const t = m ? Number(m[1]) * 1000 : 0;
    return t > 0 ? Math.min(t, fallbackMs) : fallbackMs;
}

// The session's start to compare the answer's install times with: the checker's own reading for this very session
// (`toolkit.session`: how long ago the compositor started, on the clock the answer was made with), so a clock corrected after
// the login cannot turn yesterday's packages into this session's, nor hide today's (A12-07); `sessionStartMs` without one.
function sessionSince(answer, signature, sessionStartMs) {
    const s = isObject(answer) && isObject(answer.toolkit) && isObject(answer.toolkit.session) ? answer.toolkit.session : null;
    const at = s !== null && typeof s.id === "string" && s.id !== "" && s.id === signature ? timeOf(s.startedAt) : 0;
    return at > 0 ? at : sessionStartMs;
}

// --- Staged rollout (ADR-0050; docs/specs/updates.md U34-U38) -------------------------------------------------------------
// A package version in the grammar the checker accepts for a release (pkgver-pkgrel).
const RELEASE_VERSION = /^[0-9][0-9A-Za-z.+_]*-[1-9][0-9]*(\.[0-9]+)?$/;

// What the checker's `rollout` says, for the pane: {staged: {version, security} | null, withdrawn: "" | version, security}.
// `staged`: a release still being released gradually, not yet in the database this computer syncs; `withdrawn`: the
// installed release was withdrawn; `security`: the Grassfield release the database offers is a security release. Anything
// malformed reads as nothing to say.
function rolloutOf(answer) {
    const r = isObject(answer) && isObject(answer.rollout) && answer.rollout.descriptor === "ok" ? answer.rollout : null;
    const none = {staged: null, withdrawn: "", security: false};
    if (r === null)
        return none;
    const staged = isObject(r.staged) && typeof r.staged.version === "string" && RELEASE_VERSION.test(r.staged.version)
        ? {version: r.staged.version, security: r.staged.security === true} : null;
    const withdrawn = typeof r.withdrawn === "string" && RELEASE_VERSION.test(r.withdrawn) ? r.withdrawn : "";
    return {staged: staged, withdrawn: withdrawn, security: r.security === true};
}

// Luma's download conditions where Grassfield checks on its own (ADR-0050 6, U7): an automatic check waits while the
// computer runs on its battery at `minimumPercent` or less. A computer without a battery, or on mains, checks; so does one
// whose power is unknown (no UPower: a desktop must still check). A check the person asks for is never held back.
function lowBattery(onBattery, batteryPresent, percent, minimumPercent) {
    return onBattery === true && batteryPresent === true && Number(percent) <= minimumPercent;
}

// What an answer brings that was never announced: each Grassfield or Omarchy version found for the first time (U20), a
// `blocking` episode (U22), and a toolkit replaced under the running session (U31: once per session, whatever the versions,
// the id carries the session's start and the `announced` list survives a restart of the shell). [{id, kind, version, installed}].
// `sinceMs`: sessionSince's time, for the comparison; the id keeps the session's own start, which never moves. A computer whose
// date is behind this version of Grassfield (`clock`, A12-07) is told once per session too.
function news(file, answer, sessionStartMs, sinceMs) {
    const announced = normalize(file).announced;
    const out = [];
    if (isObject(answer) && LISTING.indexOf(answer.state) >= 0) {
        for (const kind of ["grassfield", "omarchy"]) {
            const r = answer[kind];
            // A Grassfield security release (ADR-0050) is announced as one: "security <version>".
            const named = kind === "grassfield" && rolloutOf(answer).security ? "security" : kind;
            if (isObject(r) && r.available)
                out.push({kind: named, version: String(r.available), installed: String(r.installed || "")});
        }
    }
    if (isObject(answer) && answer.state === "blocking" && answer.episode)
        out.push({kind: "blocking", version: String(answer.episode), installed: ""});
    if (isObject(answer) && answer.state === "failed" && answer.error === "clock")
        out.push({kind: "clock", version: String(sessionStartMs), installed: ""});
    if (toolkitLogout(answer, sinceMs === undefined ? sessionStartMs : sinceMs, toolkitAsked(file)))
        out.push({kind: "toolkit", version: String(sessionStartMs), installed: ""});
    // A Grassfield release is announced once, as a security release or not, whatever a later descriptor says.
    const twin = n => n.kind === "security" ? "grassfield " + n.version : n.kind === "grassfield" ? "security " + n.version : "";
    return out.map(n => Object.assign(n, {id: n.kind + " " + n.version}))
        .filter(n => announced.indexOf(n.id) < 0 && (twin(n) === "" || announced.indexOf(twin(n)) < 0));
}

function withAnnounced(file, items) {
    const f = normalize(file);
    return Object.assign({}, f, {announced: f.announced.concat((items || []).map(n => n.id)).slice(-MAX_ANNOUNCED)});
}

// The file with this session's toolkit announcement (U31) marked as made: the end of an Update Now run that asks for a
// restart or a log out says what finishes the update, and a restart covers the log out (ADR-0033 s3.7), so the toolkit's
// "Log out to finish updating" is not posted after it (one update, one notice: the integrator's review of b6fdedf). The
// pane's log out row stays the checker's (`toolkitLogout`).
function withToolkitCovered(file, sessionStartMs) {
    const id = "toolkit " + String(sessionStartMs);
    return normalize(file).announced.indexOf(id) >= 0 ? normalize(file) : withAnnounced(file, [{id: id}]);
}

// Two flags: `pending`, GF-083's own log out (Grassfield itself was updated in this session); `toolkit`, a toolkit package
// replaced under the session (U31). The pane words its row by them: "Log out to finish updating Grassfield" for the first,
// "Log out to finish updating" for the second alone.
function withLogoutPending(file, pending, toolkit) {
    const out = normalize(file);
    if (pending)
        out.logoutPending = true;
    else
        delete out.logoutPending;
    if (toolkit)
        out.toolkitLogout = true;
    else
        delete out.toolkitLogout;
    return out;
}

// A package version as people read a release: "1.0.1-1" -> "1.0.1", "1.1.0beta1-3" -> "1.1.0-beta1", "2:4.0.6-1" -> "4.0.6"
// (epoch and pkgrel dropped, the hyphen of a beta or release candidate back).
function displayVersion(v) {
    const s = String(v || "").replace(/^\d+:/, "").replace(/-[^-]*$/, "");
    return s.replace(/(\d)(beta|rc)(\d+)$/, "$1-$2$3");
}

// The pkgrel when an update changes only it (a rebuild for a new Hyprland, owner decision O7), else "".
function rebuildOf(installed, available) {
    const a = String(available || ""), i = String(installed || "");
    const base = a.replace(/-[^-]*$/, "");
    return base !== "" && base !== a && base === i.replace(/-[^-]*$/, "") && a !== i ? a.substring(base.length + 1) : "";
}

// A size the checker gave (whole bytes, below 2^53), or -1.
function sizeOf(v) {
    return Number.isSafeInteger(v) && v >= 0 ? v : -1;
}

// Q-40: a size as people read it, in decimal units, for the pane's own words: {unit: "kB" | "MB" | "GB", value, decimals}
// (one decimal below 10 of a unit, none above; at least 1 kB), or null for an unknown size.
function sizeParts(bytes) {
    if (sizeOf(bytes) < 0)
        return null;
    const pick = (unit, scale) => {
        const v = bytes / scale;
        return { unit: unit, value: unit === "kB" ? Math.max(1, Math.round(v)) : v, decimals: unit !== "kB" && v < 10 ? 1 : 0 };
    };
    if (bytes < 1e6)
        return pick("kB", 1e3);
    if (bytes < 1e9)
        return pick("MB", 1e6);
    return pick("GB", 1e9);
}

// The name of a release in a sentence ("1.0.1", or "1.0.1-4" for a rebuild of the installed version).
function releaseName(available, installed) {
    const rebuild = rebuildOf(installed, available);
    return displayVersion(available) + (rebuild !== "" ? "-" + rebuild : "");
}

// The checker's argument vector (U1, U4): --offline when the shell's connectivity says offline (a failure is then not
// counted towards `blocking`), --after-update-lock for the waiter.
function checkerArgs(program, offline, waiter) {
    return [program].concat(offline ? ["--offline"] : []).concat(waiter ? ["--after-update-lock"] : []);
}

// When the next automatic check is due (U7): firstMs after the shell started, but not before intervalMs after the last
// check (a restarted shell does not check again at once); a retry the checker asked for (retryAt, the second
// [grassfield]-only sync of U3) comes first.
// `now`: a last check dated later than it was dated by a clock that was wrong, and holds nothing back (A12-07).
function nextAutomatic(startedAt, lastCheckedAt, retryAt, firstMs, intervalMs, now) {
    let next = startedAt + firstMs;
    if (lastCheckedAt > 0 && !(now !== undefined && lastCheckedAt > now))
        next = Math.max(next, lastCheckedAt + intervalMs);
    if (retryAt > 0)
        next = Math.min(next, retryAt);
    return next;
}

// nmcli's GENERAL.METERED answer: "yes" or "yes (guessed)" is metered; anything else, an empty or unreadable answer
// included, is not.
function metered(text) {
    return /^yes/m.test(String(text || ""));
}

// software-update.json's text as Settings reads it: its object (normalize), or an empty file when the text is missing, too
// long or not JSON.
function fromText(text) {
    if (typeof text !== "string" || text.length === 0 || text.length > MAX_FILE)
        return normalize(null);
    try {
        return normalize(JSON.parse(text));
    } catch (e) {
        return normalize(null);
    }
}

// What `grassfield-channel-set` printed (its first line): stable, beta, custom, repair or off; "" for anything else.
function channelOf(text) {
    const c = String(text || "").split("\n")[0].trim();
    return CHANNELS.indexOf(c) >= 0 ? c : "";
}

// What `grassfield-channel-set hold-state` printed (ADR-0041 step 2a): "held" (grassfield-hold is installed: system updates
// Grassfield hasn't tested are refused), "allowed" (its twin is, and Qt and Quickshell are still the versions this Grassfield was
// built for: it can be held again), "allowed-moved" (the twin is, and they moved: holding again waits for the next Grassfield
// update), "none" (neither is installed: an older install, nothing to show); "" for anything else, which shows nothing.
const HOLD_STATES = ["held", "allowed", "allowed-moved", "none"];
function holdOf(text) {
    const c = String(text || "").split("\n")[0].trim();
    return HOLD_STATES.indexOf(c) >= 0 ? c : "";
}

// The build can set Grassfield updates up (grassfield-channel-set's require_build, docs/specs/updates.md Refusals): its
// repository.conf names a signing key and a base that is file:// or a host outside .invalid.
function buildReady(repositoryConf) {
    const value = key => {
        for (const line of String(repositoryConf || "").split("\n")) {
            if (line.indexOf(key + "=") === 0)
                return line.substring(key.length + 1).trim();
        }
        return "";
    };
    const base = value("GRASSFIELD_REPO_BASE");
    if (value("GRASSFIELD_SIGNING_FINGERPRINT") === "" || base === "")
        return false;
    if (base.indexOf("file://") === 0)
        return true;
    const m = /^https:\/\/([^/:]+)/.exec(base);
    return m !== null && m[1] !== "invalid" && !/\.invalid$/.test(m[1]);
}

// The channel rule (ADR-0033 O15b, owner decision of 2026-11-04: a prerelease build enrolls in the beta
// updates, and "you can turn off beta updates once the release is installed"). `versionText` is /usr/share/grassfield/VERSION.
// Only an installed plain X.Y.Z can follow stable; a -betaN or -rcN version, and a missing, empty or malformed one, can only
// follow beta (beta carries every release, stable carries nothing until a plain version is published, and a stable set up on
// an empty channel would block every update after two failed checks, a2). grassfield-channel-set and its root helper apply
// the same rule.
function stableAllowed(versionText) {
    return /^\d+\.\d+\.\d+$/.test(String(versionText || "").trim());
}

// The channel Set Up… chooses: stable on a plain version, beta otherwise.
function defaultChannel(versionText) {
    return stableAllowed(versionText) ? "stable" : "beta";
}

// The release notes in the session's language (U6): [{version, date, text}], newest first as the checker lists them; French
// when the UI is French and the release has it, English otherwise.
function notesFor(grassfield, uiLanguage) {
    const notes = isObject(grassfield) && Array.isArray(grassfield.notes) ? grassfield.notes : [];
    const french = String(uiLanguage || "").indexOf("fr") === 0;
    const out = [];
    for (const r of notes) {
        if (!isObject(r) || !isObject(r.notes))
            continue;
        const text = french && typeof r.notes.fr === "string" && r.notes.fr !== "" ? r.notes.fr : r.notes.en;
        if (typeof text === "string" && text !== "")
            out.push({version: String(r.version || ""), date: String(r.date || ""), text: text});
    }
    return out;
}

// What Settings' pane shows (U2, U21, U22): `kind` is the file's state, or "checking" while a check runs, or "never" before a
// first answer; the releases come from the last success (kept through a failure, an update and `blocking`);
// `repair` is true in the repair state and on a custom channel (U13).
function view(file, checking) {
    const f = normalize(file);
    const s = lastSuccess(f);
    const known = STATES.indexOf(f.state) >= 0 && f.state !== "busy";
    const channel = s && s.channel ? s.channel : (f.channel || "");
    const l = listed(f);
    const others = l && typeof l.others === "number" && l.others > 0 ? l.others : 0;
    const listing = l !== null;
    return {
        kind: checking ? "checking" : known ? f.state : "never",
        error: f.state === "failed" ? String(f.error || "unavailable") : "",
        message: typeof f.message === "string" ? f.message : "",
        checkedAt: timeOf(f.checkedAt),
        lastSuccessAt: s ? timeOf(s.checkedAt) : 0,
        channel: channel,
        repair: f.state === "repair" || channel === "custom",
        grassfield: listing && isObject(l.grassfield) && l.grassfield.available ? l.grassfield : null,
        omarchy: listing && isObject(l.omarchy) && l.omarchy.available ? l.omarchy : null,
        installed: {
            grassfield: s && isObject(s.grassfield) ? String(s.grassfield.installed || "") : "",
            omarchy: s && isObject(s.omarchy) ? String(s.omarchy.installed || "") : ""
        },
        // `blocking` that read the system without Grassfield's repository: what the list holds can be installed without it (U47).
        withoutGrassfield: listing && l.state === "blocking",
        others: listing ? others : 0,
        otherPackages: listing && Array.isArray(l.otherPackages) ? l.otherPackages : [],
        otherPackagesTruncated: listing && l.otherPackagesTruncated === true,
        // Q-40: the bytes the update would download (the checker's `downloadSize`), and the two releases' own, -1 when unknown.
        downloadSize: listing ? sizeOf(l.downloadSize) : -1,
        grassfieldSize: listing && isObject(l.grassfield) && l.grassfield.available ? sizeOf(l.grassfield.size) : -1,
        omarchySize: listing && isObject(l.omarchy) && l.omarchy.available ? sizeOf(l.omarchy.size) : -1,
        // ADR-0050: what the staged rollout's descriptor explains (rolloutOf), from the last success with Grassfield set up.
        rollout: s && (s.state === "up-to-date" || s.state === "available") ? rolloutOf(s) : rolloutOf(null)
    };
}

// The answer whose updates the pane lists (U21, U47): the last success, whatever its state (an `up-to-date` one can hold other
// packages: no release of Grassfield or Omarchy, so no badge, but fixes that Update Now installs), or a `blocking` answer that
// read the system without [grassfield]. null for none.
function listed(file) {
    const f = normalize(file);
    return f.state === "blocking" && f.systemListed === true ? f : lastSuccess(f);
}

// The end of a run is old news once a check that worked, later than it, found nothing left to install: whatever the run could
// not do was done another way (Omarchy's terminal, another update). Never the end of a run that installed (its restart or log
// out stays due) nor startup files that could not be prepared (`bootimage`: no check looks at them).
function runSettled(run, file) {
    if (run === null || run.phase !== "done" || !(run.finishedAt > 0) || ["up-to-date", "done", "bootimage"].indexOf(run.result) >= 0)
        return false;
    const s = lastSuccess(normalize(file));
    return s !== null && timeOf(s.checkedAt) > run.finishedAt && !(isObject(s.grassfield) && s.grassfield.available)
        && !(isObject(s.omarchy) && s.omarchy.available) && !(s.others > 0);
}

// The file holds a new answer: its checkedAt is not the one it had before (a pending logout written alone is no answer).
function answered(before, after) {
    const a = normalize(after).checkedAt;
    return typeof a === "string" && a !== "" && a !== normalize(before).checkedAt;
}

// --- Update Now without a terminal (ADR-0033 "Step 3", owner decision SU-M1; docs/specs/updates.md U24-U30) ---------------
// grassfield-update-run's state ($XDG_RUNTIME_DIR/grassfield/software-update-run.json) and grassfield-update-helper's files
// (/run/grassfield-update/<op>.progress, .exit, .started), read by Settings.
const RUN_PHASES = ["authorizing", "installing", "configuring", "done"];
const RUN_RESULTS = ["up-to-date", "done", "failed-partial", "busy", "space", "power", "incompatible", "terminal", "stalelock",
    "failed", "cancelled", "denied", "noagent", "noauth", "stalled", "bootimage"];
// What made a `stalled` run stop (the helper's watchdogs, U41).
const RUN_STEPS = ["download", "prepare"];
const HELPER_PHASES = ["checking", "snapshot", "keyring", "downloading", "installing", "finishing", "migrating"];
// Owner decision Q-40 (docs/specs/updates.md U44-U46): the runner's `reason` (the kind of a failure the helper named), `need`
// (what made the run Omarchy's terminal's) and `userStep` (Omarchy's step for the user while configuring), each one token of
// these lists; anything else reads as "" (Settings then says the general sentence). The pane words each kind itself.
const RUN_REASONS = ["servers", "grassfield", "dependencies", "plan", "download", "signature", "keyring", "space", "config", "stopped", "pacman"];
const RUN_NEEDS = ["keyring", "conflict", "migration", "password", "unreviewed", "scan", "pending"];
const RUN_USER_STEPS = ["migrate", "hook", "tools"];
const MAX_RUN_TEXT = 4096;

// The runner's state, or null when the text is not one.
function parseRun(text) {
    if (typeof text !== "string" || text === "" || text.length > MAX_RUN_TEXT)
        return null;
    let v;
    try {
        v = JSON.parse(text);
    } catch (e) {
        return null;
    }
    if (!isObject(v) || v.version !== 1 || !/^[0-9a-f]{32}$/.test(String(v.op)) || RUN_PHASES.indexOf(v.phase) < 0)
        return null;
    const result = typeof v.result === "string" ? v.result : "";
    if (v.phase === "done" ? RUN_RESULTS.indexOf(result) < 0 : result !== "")
        return null;
    return {
        op: v.op,
        pid: Number.isInteger(v.pid) && v.pid > 0 ? v.pid : 0,
        startTime: /^[0-9]{1,20}$/.test(String(v.startTime)) ? String(v.startTime) : "",
        phase: v.phase,
        // When the phase began (0 from a runner before U41: the run's start counts).
        phaseAt: typeof v.phaseAt === "number" && v.phaseAt > 0 ? v.phaseAt : 0,
        result: result,
        step: result === "stalled" && RUN_STEPS.indexOf(v.step) >= 0 ? v.step : "",
        restart: v.restart === "restart" || v.restart === "logout" ? v.restart : "",
        snapshot: v.snapshot === "made" || v.snapshot === "none" || v.snapshot === "failed" ? v.snapshot : "",
        // The checked sync databases became the system's before the run stopped: "nothing was changed" is then not said.
        synced: v.synced === true,
        deferred: Array.isArray(v.deferred) ? v.deferred.filter(d => d === "migrations" || d === "aur") : [],
        reason: RUN_REASONS.indexOf(v.reason) >= 0 ? v.reason : "",
        need: RUN_NEEDS.indexOf(v.need) >= 0 ? v.need : "",
        userStep: v.phase === "configuring" && RUN_USER_STEPS.indexOf(v.userStep) >= 0 ? v.userStep : "",
        startedAt: typeof v.startedAt === "number" ? v.startedAt : 0,
        finishedAt: typeof v.finishedAt === "number" ? v.finishedAt : 0
    };
}

// Field 22 of /proc/<pid>/stat (the start time); "" when unreadable. The command name before it is in parentheses and may
// hold spaces and parentheses.
function startTimeOf(statText) {
    const s = String(statText || "");
    const close = s.lastIndexOf(") ");
    if (close < 0)
        return "";
    const fields = s.slice(close + 2).trim().split(/\s+/);
    return fields.length > 19 && /^[0-9]+$/.test(fields[19]) ? fields[19] : "";
}

// The helper's progress line: {phase, done, total}, or null.
function parseProgress(text) {
    const parts = String(text || "").trim().split(/\s+/);
    if (HELPER_PHASES.indexOf(parts[0]) < 0)
        return null;
    const done = parts.length === 3 && /^[0-9]{1,6}$/.test(parts[1]) ? Number(parts[1]) : 0;
    const total = parts.length === 3 && /^[0-9]{1,6}$/.test(parts[2]) ? Number(parts[2]) : 0;
    return { phase: parts[0], done: Math.min(done, total), total: total };
}

// The overall percentage of a run (ADR-0033 s3.5): 0-5 checking and the snapshot, 5-45 downloading, 45-95 installing,
// 95-100 finishing, Omarchy's migrations (Q-40) and Omarchy's steps for the user; -1 when nothing is counted (an
// indeterminate bar).
function percentOf(phase, done, total) {
    const part = total > 0 ? done / total : -1;
    switch (phase) {
    case "downloading":
        return part < 0 ? -1 : Math.round(5 + 40 * part);
    case "installing":
        return part < 0 ? -1 : Math.round(45 + 50 * part);
    case "finishing":
        return 95;
    case "migrating":
        return 96;
    case "configuring":
        return 97;
    }
    return -1;
}

// What the pane shows of a run: {state, op, phase, done, total, percent, result, step, changing, restart, snapshot, synced,
// deferred, reason, need, userStep, cancellable}. `state`: "none", "running" (authorizing, the helper's phases, configuring),
// "stalled" (it still goes on, past a bound: `step` says where, `changing` whether the system changes meanwhile) or "done".
// `run`: parseRun's; `alive`: the runner's process is still the one the state names; `progress`: parseProgress of the helper's
// file for run.op; `helperAlive`: the helper of run.op still runs (its .started process); `watch` (optional, U41): {now,
// marker (the helper's <op>.stalled, "" when none), authorizeMs, startMs, configureMs}, runStall's. A runner that ended
// without its last state shows the helper while it runs; once neither runs, the run is "done" with the result "lost" (it
// ended without saying how), except a run known only from the helper's `last` (a log out took the runner's folder), which
// shows nothing. `cancellable` (Q-40): the helper is preparing (its `checking`) and not stuck, the only phase where the
// person's Cancel is honoured: the password was given and nothing has changed yet.
function runView(run, alive, progress, helperAlive, watch) {
    const none = { state: "none", op: "", phase: "", done: 0, total: 0, percent: -1, result: "", step: "", changing: false, restart: "", snapshot: "",
        synced: false, deferred: [], reason: "", need: "", userStep: "", cancellable: false };
    if (run === null)
        return none;
    if (run.phase === "done")
        return { state: "done", op: run.op, phase: "done", done: 0, total: 0, percent: -1, result: run.result, step: run.step || "", changing: false,
            restart: run.restart, snapshot: run.snapshot, synced: run.synced === true, deferred: run.deferred, reason: run.reason || "", need: run.need || "",
            userStep: "", cancellable: false };
    if (!alive && !helperAlive)
        return run.pid > 0 ? Object.assign({}, none, { state: "done", op: run.op, phase: "done", result: "lost" }) : none;
    let phase = run.phase === "configuring" ? "configuring" : progress !== null ? progress.phase : "authorizing";
    if ((run.phase === "authorizing" && !alive || run.phase === "installing") && progress === null)
        phase = "checking";
    const done = phase === "downloading" || phase === "installing" ? progress.done : 0;
    const total = phase === "downloading" || phase === "installing" ? progress.total : 0;
    const step = watch ? runStall(run, alive, progress, helperAlive, watch) : "";
    return { state: step !== "" ? "stalled" : "running", op: run.op, phase: phase, done: done, total: total, percent: percentOf(phase, done, total), result: "",
        step: step, changing: step === "transaction", restart: "", snapshot: "", synced: false, deferred: [], reason: "", need: "",
        userStep: phase === "configuring" ? (run.userStep || "") : "",
        cancellable: phase === "checking" && progress !== null && helperAlive === true && step === "" };
}

// Q-40: the end of a program's log for Show Details: at most `max` characters, from the start of a line, control characters
// other than tabs and line ends dropped (the text is shown as plain text, never run or parsed). "" for nothing.
function logTail(text, max) {
    let t = String(text || "").replace(/\r\n?/g, "\n").replace(/[\x00-\x08\x0b-\x1f\x7f]/g, "");
    const limit = Math.max(0, Math.floor(Number(max) || 0));
    if (t.length > limit) {
        const start = t.length - limit;
        let cut = t.slice(start);
        // A cut inside a line drops that line's start: the text begins at the next line.
        if (start > 0 && t.charAt(start - 1) !== "\n") {
            const nl = cut.indexOf("\n");
            if (nl >= 0 && nl < cut.length - 1)
                cut = cut.slice(nl + 1);
        }
        t = cut;
    }
    return t.replace(/\s+$/, "");
}

// Where a run that still goes on is stuck (U41), "" when it is not. The helper's marker: its transaction has been silent past
// its bound (it is never stopped there: "transaction"). The runner's own phases, each past the bound of what the runner
// itself waits for there: "authorization" (no answer to the password request and no helper, past the runner's bound and a
// margin), "start" (polkit said yes but no helper started: its root unit may still start, so nothing is said to be unchanged),
// "configure" (Omarchy's steps for the user past the sum of their
// time limits). While the helper runs, its own watchdogs decide (a slow download is never called stuck here).
function runStall(run, alive, progress, helperAlive, watch) {
    if (run === null || run.phase === "done")
        return "";
    if (helperAlive && watch.marker === "transaction")
        return "transaction";
    if (!alive || helperAlive || progress !== null && run.phase !== "configuring")
        return "";
    const since = watch.now - (run.phaseAt > 0 ? run.phaseAt : run.startedAt);
    if (run.phase === "authorizing" && since > watch.authorizeMs)
        return "authorization";
    if (run.phase === "installing" && since > watch.startMs)
        return "start";
    if (run.phase === "configuring" && since > watch.configureMs)
        return "configure";
    return "";
}

// The notice the end of an Update Now run deserves when the shell saw it going on (docs/specs/updates.md U33, ADR-0033
// "Step 4"): "restart", "logout", "migrations", "aur", "installed", "bootimage", "incompatible", "terminal", "stopped", "failed",
// or "" for none (nothing installed and nothing to do: up to date; cancelled or refused in the dialog the person saw).
function runNotice(run) {
    if (run === null || run.phase !== "done")
        return "";
    switch (run.result) {
    case "done":
        if (run.restart === "restart" || run.restart === "logout")
            return run.restart;
        if (run.deferred.indexOf("migrations") >= 0)
            return "migrations";
        return run.deferred.indexOf("aur") >= 0 ? "aur" : "installed";
    case "bootimage":
    case "incompatible":
        return run.result;
    case "terminal":
    case "stalelock":
        return "terminal";
    case "failed-partial":
        return "stopped";
    case "failed":
    case "space":
    case "power":
    case "busy":
    // U41: the password request nobody answered or no agent could show, and a step that stopped making progress.
    case "noauth":
    case "noagent":
    case "stalled":
        return "failed";
    }
    return "";
}

// The run the helper's `last` names, when no runner's state is left (a log out ended the runner and its runtime folder, a new
// session opened Settings): {op, phase: "authorizing"} for runView with the runner not alive, or null for a text that is not
// an operation id. `exitText` (optional): the helper's own end of that operation; startup files it could not prepare are said
// until the computer restarts, whoever logs out meanwhile (U48).
function helperRun(lastText, exitText) {
    const op = String(lastText || "").trim();
    if (!/^[0-9a-f]{32}$/.test(op))
        return null;
    const broken = startupFilesFailed(exitText);
    return { op: op, pid: 0, startTime: "", phase: broken ? "done" : "authorizing", phaseAt: 0, result: broken ? "bootimage" : "", step: "", restart: "", snapshot: "", synced: false, deferred: [],
        reason: "", need: "", userStep: "", startedAt: 0, finishedAt: 0 };
}

// The helper's exit file (/run/grassfield-update/<op>.exit: the code, then its tokens) says the update could not prepare the
// computer's startup files (U29, U48): restarting now may leave a computer that does not start.
function startupFilesFailed(exitText) {
    return String(exitText || "").split("\n").indexOf("bootimage failed") >= 0;
}
