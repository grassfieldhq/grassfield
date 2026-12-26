.pragma library

// A local Ollama for Search (ADR-0067 D-4, docs/specs/command-palette.md A1 and A2): its detection, and one question put to one of
// its models. Pure: no QML type, no service; the QML side (LocalModel.qml) hands in an XMLHttpRequest factory, a process that
// streams lines, a timer, the clock and the text of /proc/net/tcp, /proc/net/tcp6 and /etc/passwd. Nothing here can be pointed
// elsewhere: the two base URLs are constants and `create` has no URL option.
//
// The detection only asks, over XMLHttpRequest. The question goes through curl instead (slice A2's measurement, 2026-12-26):
// QML's XMLHttpRequest follows a redirect and sends the text again to the address it names, and has no way to refuse. curl follows
// none unless told to, is told to use no proxy, and reads the text on its standard input.
//
// Fail closed everywhere: no listener, a listener of another uid, no answer, an answer that is not what Ollama sends, or a
// model that cannot be shown to run on this machine -> nothing is offered.

const PORT = 11434;
// The only bases ever requested (127.0.0.1 first, then [::1]).
const BASES = ["http://127.0.0.1:11434", "http://[::1]:11434"];
const CACHE_MS = 60000;
const TIMEOUT_MS = 2000;
const MAX_BODY = 4 * 1024 * 1024;
const MAX_MODELS = 200;
const MIN_LOCAL_SIZE = 1024 * 1024;   // a cloud model's stub in /api/tags is a few hundred bytes (UNCONFIRMED threshold, spec A1)
const SERVICE_ACCOUNT = "ollama";
const MAX_SYSTEM_UID = 999;
const CONNECT_S = 5;
// The longest silence of a model that is answering. Before its first word Ollama reads the model from the disk, which takes
// minutes for a big one, and says nothing meanwhile.
const STALL_MS = 180000;
// What curl exits with when nothing listens.
const CURL_REFUSED = 7;

// ---- /proc/net/tcp and tcp6 -------------------------------------------------------------------------------------------------

// Address kinds that can receive a connection to the loopback address: exact loopback, the wildcard, or the IPv4-mapped forms.
function _kind(hex) {
    const h = hex.toUpperCase();
    if (h.length === 8) {
        if (h === "0100007F")
            return "loopback4";
        if (h === "00000000")
            return "any4";
        return "";
    }
    if (h.length === 32) {
        if (h === "00000000000000000000000001000000")
            return "loopback6";
        if (h === "00000000000000000000000000000000")
            return "any6";
        if (h === "0000000000000000FFFF00000100007F")
            return "loopback4";
        if (h === "0000000000000000FFFF000000000000")
            return "any4";
        return "";
    }
    return "";
}

// Rows of a /proc/net/tcp{,6} text: [{kind, port, state, uid}] for every LISTEN (state 0A) entry on PORT whose address can be
// reached through the loopback. Malformed lines are skipped.
function parseProcNet(text) {
    const out = [];
    if (typeof text !== "string")
        return out;
    const lines = text.split("\n");
    for (let i = 1; i < lines.length; i++) {
        const f = lines[i].trim().split(/\s+/);
        if (f.length < 8)
            continue;
        const m = /^([0-9A-Fa-f]{8}|[0-9A-Fa-f]{32}):([0-9A-Fa-f]{4})$/.exec(f[1]);
        if (!m || parseInt(m[2], 16) !== PORT || f[3].toUpperCase() !== "0A")
            continue;
        const kind = _kind(m[1]);
        const uid = /^[0-9]+$/.test(f[7]) ? parseInt(f[7], 10) : -1;
        if (kind !== "" && uid >= 0)
            out.push({kind: kind, port: PORT, state: "LISTEN", uid: uid});
    }
    return out;
}

// The uid of the system account "ollama" in an /etc/passwd text, or -1 (absent, or not a system uid: 1..999).
function serviceUid(passwd) {
    if (typeof passwd !== "string")
        return -1;
    for (const line of passwd.split("\n")) {
        const f = line.split(":");
        if (f.length >= 3 && f[0] === SERVICE_ACCOUNT && /^[0-9]+$/.test(f[2])) {
            const uid = parseInt(f[2], 10);
            return uid >= 1 && uid <= MAX_SYSTEM_UID ? uid : -1;
        }
    }
    return -1;
}

// What readIdentity reads, one text after another, each but the last closed by a line that holds only IDENTITY_MARK: the user's uid, /proc/net/tcp,
// /proc/net/tcp6 (empty without IPv6) and /etc/passwd. null when it is not that.
const IDENTITY_MARK = "--grassfield--";

function parseIdentity(text) {
    const parts = String(text).split(IDENTITY_MARK + "\n");
    if (parts.length !== 4 || !/^[0-9]+\n$/.test(parts[0]) || parts[1] === "")
        return null;
    return {uid: parseInt(parts[0], 10), tcp: parts[1], tcp6: parts[2], passwd: parts[3]};
}

// {ok, reason} for the listener(s) on 127.0.0.1:11434 / [::1]:11434 (and the wildcard sockets that also answer there): at
// least one must exist and every one must belong to the user (myUid) or to the packaged service account.
function checkListener(tcp, tcp6, myUid, passwd) {
    const rows = parseProcNet(tcp).concat(parseProcNet(tcp6));
    if (rows.length === 0)
        return {ok: false, reason: "no-listener"};
    const svc = serviceUid(passwd);
    for (const r of rows) {
        if (r.uid !== myUid && (svc < 0 || r.uid !== svc))
            return {ok: false, reason: "bad-uid", uid: r.uid};
    }
    return {ok: true, reason: ""};
}

// ---- answers ----------------------------------------------------------------------------------------------------------------

function _json(text) {
    if (typeof text !== "string" || text.length === 0 || text.length > MAX_BODY)
        return null;
    try {
        const v = JSON.parse(text);
        return v !== null && typeof v === "object" && !Array.isArray(v) ? v : null;
    } catch (e) {
        return null;
    }
}

// The version string of a /api/version answer, or "" when it is not one.
function parseVersion(text) {
    const o = _json(text);
    return o && typeof o.version === "string" && /^[0-9A-Za-z.+_-]{1,40}$/.test(o.version) ? o.version : "";
}

function _goodName(n) {
    return typeof n === "string" && n.length >= 1 && n.length <= 128 && /^[A-Za-z0-9][A-Za-z0-9._:\/@+-]*$/.test(n);
}

function _present(v) {
    return v !== undefined && v !== null && v !== "";
}

// A /api/tags entry that runs on this machine. Dropped: a remote_host or remote_model field (Ollama's documented marker of a
// model served by another host, docs.ollama.com/api/tags), a ":cloud" or "-cloud" tag (the documented names of Ollama's cloud
// models, docs.ollama.com/cloud/models), and anything without a real local size (fail closed). A model that says what it can do
// (`capabilities`, seen in 0.40.25) and does not write text, such as one that only indexes, is dropped too.
function isLocalModel(m) {
    if (!m || typeof m !== "object" || !_goodName(m.name))
        return false;
    if (_present(m.remote_host) || _present(m.remote_model) || "remote_host" in m || "remote_model" in m)
        return false;
    if (m.model !== undefined && !_goodName(m.model))
        return false;
    if (Array.isArray(m.capabilities) && m.capabilities.indexOf("completion") < 0)
        return false;
    if (/(^|[:\-])cloud$/i.test(m.name) || (m.model !== undefined && /(^|[:\-])cloud$/i.test(m.model)))
        return false;
    return typeof m.size === "number" && isFinite(m.size) && m.size >= MIN_LOCAL_SIZE;
}

// The names of the local models of a /api/tags answer ([] when it is not one), sorted, at most MAX_MODELS.
function parseTags(text) {
    const o = _json(text);
    if (!o || !Array.isArray(o.models))
        return [];
    const names = [];
    for (const m of o.models) {
        if (isLocalModel(m) && names.indexOf(m.name) < 0)
            names.push(m.name);
        if (names.length >= MAX_MODELS)
            break;
    }
    return names.sort();
}

// What each of those models takes, by name: the bytes Ollama gives for it. It loads them all to answer, so it needs at least that.
function parseSizes(text) {
    const sizes = {};
    const o = _json(text);
    if (o && Array.isArray(o.models)) {
        for (const m of o.models) {
            if (isLocalModel(m))
                sizes[m.name] = m.size;
        }
    }
    return sizes;
}

// Those that say they read pictures (`capabilities`; an older Ollama says nothing, and none is then offered).
function parseReaders(text) {
    const o = _json(text);
    return o && Array.isArray(o.models) ? o.models.filter(m => isLocalModel(m) && Array.isArray(m.capabilities) && m.capabilities.indexOf("vision") >= 0).map(m => m.name).sort() : [];
}

// The model to use: the setting when it is still installed, else the first one ("" without any).
function chooseModel(models, wanted) {
    if (!Array.isArray(models) || models.length === 0)
        return "";
    return typeof wanted === "string" && models.indexOf(wanted) >= 0 ? wanted : models[0];
}

// ---- one question (POST /api/generate, answered as one JSON object a line) ---------------------------------------------------

// The argument vector that posts to `base`, null for any address but the two constants. The text is never in it: a process's
// arguments can be read by others. -q comes first (no ~/.curlrc, which could name a proxy or a redirect).
function askCommand(base) {
    if (BASES.indexOf(base) < 0)
        return null;
    return ["curl", "-q", "--silent", "--no-buffer", "--noproxy", "*", "--proto", "=http", "--max-redirs", "0", "--globoff",
        "--connect-timeout", String(CONNECT_S), "--header", "Content-Type: application/json", "--header", "Expect:",
        "--data-binary", "@-", base + "/api/generate"];
}

// The whole of what is sent: the model's name and the text, nothing added to it. A text longer than the model can read is an error, and
// an answer longer than its room stops there: Ollama would cut the start of the text without a word (`truncate`, `shift`). `quick`: a model that reasons first is told not to (one
// that never does takes the option too). `room`: how many tokens the text and its answer need, when that is more than a question's. `picture`: one, in base64.
function askBody(model, text, quick, room, picture) {
    return JSON.stringify(Object.assign({model: model, prompt: text, stream: true, truncate: false, shift: false}, quick === true ? {think: false} : {},
        room > 0 ? {options: {num_ctx: room}} : {}, picture ? {images: [picture]} : {}));
}

// One line of the answer: {text, done, full, error, bad}. `full`: it ended because the model had no room left. `error` is Ollama's own sentence, `bad` a line that is not Ollama's. A model's
// reasoning (`thinking`) is not its answer and is left out.
function askLine(line) {
    const out = {text: "", done: false, full: false, error: "", bad: false};
    if (typeof line !== "string" || line.trim() === "")
        return out;
    const o = _json(line);
    if (!o || (typeof o.response !== "string" && typeof o.error !== "string"))
        out.bad = true;
    else if (typeof o.error === "string")
        out.error = o.error === "" ? "error" : o.error;
    else
        Object.assign(out, {text: o.response, done: o.done === true, full: o.done === true && o.done_reason === "length"});
    return out;
}

// Why a question failed, from Ollama's own sentence: "memory", "room" (longer than the model can read), "model" (removed since it was
// found) or "failed".
function askFailure(error) {
    const e = String(error).toLowerCase();
    if (/\bmemory\b/.test(e))
        return "memory";
    if (/\bcontext\b/.test(e))
        return "room";
    return /\bnot found\b/.test(e) ? "model" : "failed";
}

// ---- the detector -----------------------------------------------------------------------------------------------------------

const ABSENT = {state: "absent", reason: "", version: "", models: [], sizes: {}, readers: [], base: ""};

// deps:
//   newRequest()          -> an XMLHttpRequest-like (open, send, abort, onreadystatechange, readyState, status, responseText)
//   startTimer(ms, fn)    -> a function that cancels the timer
//   now()                 -> milliseconds
//   readIdentity(cb)      -> cb({tcp, tcp6, passwd, uid}) : the texts of /proc/net/tcp, /proc/net/tcp6, /etc/passwd and the
//                            user's uid (null on a read error -> absent)
//   startStream(argv, input, line, exit) -> runs argv with `input` on its standard input; line(text) for each line it writes,
//                            exit(code) once; returns a function that stops it
//   log(msg)              -> optional journal line (never the text asked nor the answer)
// Any other key is ignored: there is no URL, host, port or proxy option.
function create(deps) {
    const d = deps || {};
    let cache = null;
    let cachedAt = 0;
    let waiting = null;
    // The last Ollama found, kept past the cache's 60 s: a question is put to one of its models, after its own listener check.
    let known = null;

    function log(msg) {
        if (typeof d.log === "function")
            d.log("search: local model: " + msg);
    }

    function result(state, reason, version, models, base, sizes, readers) {
        return {state: state, reason: reason, version: version || "", models: models || [], sizes: sizes || {}, readers: readers || [], base: base || ""};
    }

    // One GET of a constant URL: cb(status, text) with status 0 on a timeout or a network error. A real QML XHR follows a
    // redirect (a 302 from 127.0.0.1 to another host answers 200 with the target's body), so an answer whose responseURL is
    // not exactly the URL asked is refused (status 0, as a network error).
    function get(url, cb) {
        let done = false;
        let cancel = function () {};
        const xhr = d.newRequest();
        const finish = (status, text) => {
            if (done)
                return;
            done = true;
            cancel();
            cb(status, text);
        };
        cancel = d.startTimer(TIMEOUT_MS, () => {
            try {
                xhr.abort();
            } catch (e) {}
            finish(0, "");
        });
        xhr.onreadystatechange = () => {
            if (xhr.readyState === 4)
                {
                if (xhr.responseURL !== url)
                    finish(0, "");
                else
                    finish(xhr.status, xhr.status === 200 ? xhr.responseText : "");
            }
        };
        try {
            xhr.open("GET", url);
            xhr.send();
        } catch (e) {
            finish(0, "");
        }
    }

    function tryBase(i, cb) {
        if (i >= BASES.length) {
            cb(result("absent", "no-answer"));
            return;
        }
        const base = BASES[i];
        get(base + "/api/version", (st, text) => {
            const version = st === 200 ? parseVersion(text) : "";
            if (version === "") {
                tryBase(i + 1, cb);
                return;
            }
            get(base + "/api/tags", (st2, text2) => {
                if (st2 !== 200 || _json(text2) === null) {
                    tryBase(i + 1, cb);
                    return;
                }
                cb(result("present", "", version, parseTags(text2), base, parseSizes(text2), parseReaders(text2)));
            });
        });
    }

    function run(cb) {
        d.readIdentity(id => {
            if (!id) {
                cb(result("absent", "no-proc"));
                return;
            }
            const c = checkListener(id.tcp, id.tcp6, id.uid, id.passwd);
            if (!c.ok) {
                if (c.reason === "bad-uid")
                    log("port " + PORT + " is held by uid " + c.uid + ", not offered");
                cb(result("absent", c.reason));
                return;
            }
            tryBase(0, cb);
        });
    }

    // detect(cb, force): cb(result) once; the result is cached for 60 s, an absent one too. Calls made while one is running
    // share its answer.
    // The clock is not monotonic: a backward jump (now < cachedAt) expires the cache.
    function fresh() {
        const age = d.now() - cachedAt;
        return cache !== null && age >= 0 && age < CACHE_MS;
    }

    function detect(cb, force) {
        if (!force && fresh()) {
            cb(cache);
            return;
        }
        if (waiting !== null) {
            waiting.push(cb);
            return;
        }
        waiting = [cb];
        run(r => {
            cache = r;
            cachedAt = d.now();
            known = r.state === "present" ? r : null;
            const list = waiting;
            waiting = null;
            for (const f of list)
                f(r);
        });
    }

    // ask({model, text, quick, room, picture, body}, {piece(text), end(why)}) -> {stop()}: puts `text` to `model`; `body`: the whole of what is sent, for a
    // request of another form (Say.js `body`). `piece` gets the answer as it comes; `end`
    // is called once: "done", "stopped", "absent" (no Ollama any more, or the port is another user's), "model", "memory",
    // "silent" (STALL_MS without a word), "cut" (it ended before its end) or "failed". Nothing is called after it.
    // The listener is checked again right before the text leaves: the detection may be a minute old.
    function ask(request, on) {
        let over = false;
        let stopStream = function () {};
        let cancelStall = function () {};
        const end = why => {
            if (over)
                return;
            over = true;
            cancelStall();
            stopStream();
            on.end(why);
        };
        const handle = {stop: () => end("stopped")};
        const beat = () => {
            cancelStall();
            cancelStall = d.startTimer(STALL_MS, () => end("silent"));
        };
        const from = known;
        const text = request ? request.text : "";
        if (from === null || from.models.indexOf(request.model) < 0 || typeof text !== "string" || text === "") {
            end("absent");
            return handle;
        }
        beat();
        d.readIdentity(id => {
            if (over)
                return;
            const c = id ? checkListener(id.tcp, id.tcp6, id.uid, id.passwd) : {ok: false, reason: "no-proc"};
            if (!c.ok) {
                if (c.reason === "bad-uid")
                    log("port " + PORT + " is held by uid " + c.uid + ", nothing sent");
                cache = null;
                known = null;
                end("absent");
                return;
            }
            stopStream = d.startStream(askCommand(from.base), typeof request.body === "string" ? request.body : askBody(request.model, text, request.quick, request.room, request.picture), line => {
                if (over)
                    return;
                beat();
                const l = askLine(line);
                if (l.bad || l.error !== "") {
                    end(l.bad ? "failed" : askFailure(l.error));
                    return;
                }
                if (l.text !== "")
                    on.piece(l.text);
                if (l.done)
                    end(l.full ? "long" : "done");
            }, code => end(code === CURL_REFUSED ? "absent" : "cut"));
            // Ended while it started: the stop above had nothing to stop yet.
            if (over)
                stopStream();
        });
        return handle;
    }

    return {
        detect: detect,
        ask: ask,
        cached: () => (fresh() ? cache : ABSENT),
        invalidate: () => {
            cache = null;
        }
    };
}
