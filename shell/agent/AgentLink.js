.pragma library

// The channel of Act (ADR-0094 D-6, docs/specs/act.md): what the shell accepts from grassfield-mcp, kept out of AgentLink.qml so that
// tests/unit/tst_agentlink.qml reads it without Quickshell. The program asks with `agent open <id> <socket>`; the shell connects to
// that socket, reads one line of who asks, then one request per line. Lines are JSON objects; a line that is not one of these forms
// closes the channel.

const PROTOCOL = 1;
const ID = /^[0-9a-f]{32}$/;
const SOCKET = /^[0-9a-f]{32}\.sock$/;
const TOOL = /^[a-z_]{1,40}$/;
// The longest line either side writes, in characters: a request is a name and a few short values.
const MAX_LINE = 8192;
const MAX_NAME = 64; // UTF-16 units
// The channels open at once: one for each agent at work (a person can have several, each in its terminal).
const MAX_CHANNELS = 8;

// A request the shell takes: a 128-bit hex id, and a socket the program made in this user's runtime directory
// ($XDG_RUNTIME_DIR/grassfield/agent/<128-bit hex>.sock). The shell connects to nothing else.
function validOpen(id, path, runtimeDir) {
    if (typeof id !== "string" || typeof path !== "string" || typeof runtimeDir !== "string")
        return false;
    if (!ID.test(id) || runtimeDir === "" || runtimeDir[0] !== "/")
        return false;
    const folder = runtimeDir.replace(/\/+$/, "") + "/grassfield/agent/";
    return path.startsWith(folder) && SOCKET.test(path.slice(folder.length));
}

function _object(line) {
    let o;
    try {
        o = JSON.parse(line);
    } catch (e) {
        return null;
    }
    return o !== null && typeof o === "object" && !Array.isArray(o) ? o : null;
}

function _only(o, fields) {
    return Object.keys(o).every(k => fields.indexOf(k) >= 0);
}

// The name a program gives itself, as it can be shown: one line of characters that draw something and do not reorder what is read. It
// proves nothing: any program can give any name.
function cleanName(name) {
    if (typeof name !== "string")
        return "";
    const text = name.replace(/[\u0000-\u001f\u007f-\u009f\u00ad\u061c\u200b-\u200f\u2028-\u202e\u2060-\u206f\ufeff\ufff9-\ufffb]/g, " ").replace(/\s+/g, " ").trim();
    const last = text.charCodeAt(MAX_NAME - 1);
    // Never half a character.
    return text.slice(0, last >= 0xd800 && last <= 0xdbff ? MAX_NAME - 1 : MAX_NAME).trim();
}

// The first line, `{"hello": <id>, "name": <who>}`: {name}, or null when it is not this channel's.
function hello(line, id) {
    const o = _object(line);
    return o !== null && o.hello === id && _only(o, ["hello", "name"]) ? {name: cleanName(o.name)} : null;
}

// A request, `{"n": <number>, "tool": <name>, "args": {…}}`: {n, tool, args}, or null.
function request(line) {
    const o = _object(line);
    if (o === null || !_only(o, ["n", "tool", "args"]) || !Number.isInteger(o.n) || o.n < 1 || typeof o.tool !== "string" || !TOOL.test(o.tool))
        return null;
    const args = o.args === undefined ? {} : o.args;
    return args !== null && typeof args === "object" && !Array.isArray(args) ? {n: o.n, tool: o.tool, args: args} : null;
}

// The program gives up a request the person has not answered yet, `{"cancel": <n>}`: n, or 0 for another line.
function cancelled(line) {
    const o = _object(line);
    return o !== null && _only(o, ["cancel"]) && Number.isInteger(o.cancel) && o.cancel > 0 ? o.cancel : 0;
}

function ready() {
    return JSON.stringify({ready: PROTOCOL});
}

// An answer: `result` an object, or `error` one of the words docs/specs/act.md lists.
function result(n, value) {
    return JSON.stringify({n: n, result: value});
}

function error(n, why) {
    return JSON.stringify({n: n, error: why});
}

// The lines in what was received so far: {lines, rest}, or null once a line is longer than one can be (the channel is then closed,
// so that a program that never ends its line fills nothing).
function split(buffer) {
    const parts = buffer.split("\n");
    const rest = parts.pop();
    return rest.length > MAX_LINE || parts.some(p => p.length > MAX_LINE) ? null : {lines: parts, rest: rest};
}
