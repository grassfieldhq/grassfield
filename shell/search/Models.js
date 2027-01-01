.pragma library

// Which destination a text may go to (ADR-0123 D-2). The one table of the shell: Models.qml reads it for Search, for José and for the apps. Pure, and tested
// (tests/unit/tst_models.qml).

// What a text can be. `service`: Claude or Codex may get it, once the person turned them on. `shown`: only after it was shown whole, with Send (Q-183). `direct`: only
// when Ollama itself listens: a program of the person's that holds its port may pass the text on to another computer (Q-184).
const KINDS = {
    // Typed or dictated, and what was said before it in the same conversation.
    typed: {service: true, shown: false, direct: false},
    // Selected, copied, or read in a file the person named.
    given: {service: true, shown: true, direct: false},
    // A picture, the measures of the diagnosis, the text of the day as its view shows it (ADR-0116).
    picture: {service: false, shown: false, direct: false},
    measures: {service: false, shown: false, direct: false},
    day: {service: false, shown: false, direct: false},
    // The labels of an application's menus: they can name documents, and the person saw only the sentence they go with.
    menus: {service: false, shown: false, direct: true},
    // Messages, notifications, memos.
    own: {service: false, shown: false, direct: true}
};

function _kind(kind) {
    return Object.prototype.hasOwnProperty.call(KINDS, kind) ? KINDS[kind] : null;
}

// Whether a text of `kind` may go to `to`, a service's name or "" for the model of this computer, whose port is held by `by` (LocalModel.by). A kind nobody named goes nowhere.
function allows(kind, to, by) {
    const k = _kind(kind);
    if (k === null)
        return false;
    return to !== "" ? k.service : !k.direct || by === "";
}

// Who answers a text of `kind`: `chosen`, the service the person chose in Settings > José ("" for this computer), when it may get it, else this computer. Never a service
// nobody chose, and never another one than the chosen one because that one is not ready.
function goes(kind, chosen) {
    return chosen !== "" && _kind(kind)?.service === true ? chosen : "";
}

// Whether it is first shown whole, with Send. `whole`: the place that says where it goes shows all of it already.
function shownFirst(kind, to, by, whole) {
    const k = _kind(kind);
    if (k === null)
        return true;
    return to !== "" && k.shown || (to !== "" || by !== "") && !whole;
}

// Whether what is missing after an answer that ended with `why` (LocalModel.js, AskService.js) is said, and put right, in Settings > José.
function settled(why) {
    return ["absent", "model", "shim", "signed-out", "old", "unbounded", "elsewhere", "account"].indexOf(why) >= 0;
}

// Two texts go to the same place when they have the same name here: a program that holds Ollama's port is another place than Ollama.
function destination(to, by) {
    return to !== "" ? to : by === "" ? "local" : "local through " + by;
}
