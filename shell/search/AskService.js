.pragma library

// Ask, with a model of a service (ADR-0094 D-2 and D-3, docs/specs/ask-services.md): what grassfield-ask says, read. Pure functions, unit-tested
// (tests/unit/tst_searchaskservice.qml); AskService.qml runs the helper.

// The services. The shell knows them by their id alone: who they are, who receives a question and which program puts it are said in Settings, never beside an answer (Q-193).
const SERVICES = [{id: "claude"}, {id: "codex"}];

const STATES = ["found", "ready", "absent", "shim", "signed-out", "old", "elsewhere", "error"];
const ENDS = ["done", "stopped", "unbounded", "absent", "shim", "signed-out", "old", "elsewhere", "error", "account", "limit", "network", "timeout", "long", "failed"];
// The ends after which the row's state is no longer known: it is asked again.
const DOUBTS = ["absent", "shim", "signed-out", "old", "elsewhere", "error", "account"];

// How long an answer about the agent is used again: it is asked once more by the helper before each question.
const READY_MS = 60 * 60 * 1000;
const OTHER_MS = 60 * 1000;

// {state, account} of the line that --find or --status printed; anything else is "error".
function status(line) {
    let told = null;
    try {
        told = JSON.parse(line);
    } catch (e) {}
    const state = STATES.indexOf(told?.state) >= 0 ? told.state : "error";
    return {state: state, account: state === "ready" && typeof told.account === "string" ? told.account.replace(/\s+/g, " ").trim().slice(0, 240) : ""};
}

// Whether what was told at `at` still holds at `now`. A clock that went back does not make it last.
function fresh(state, at, now) {
    return now >= at && now - at < (state === "ready" ? READY_MS : OTHER_MS);
}

// An event of a question: {piece: words} or {end: why}; null for a line that is none.
function event(line) {
    let told = null;
    try {
        told = JSON.parse(line);
    } catch (e) {}
    if (typeof told?.t === "string")
        return {piece: told.t};
    if (typeof told?.end === "string")
        return {end: ENDS.indexOf(told.end) >= 0 ? told.end : "failed"};
    return null;
}
