.pragma library

// Dictation in Search's field (docs/specs/command-palette.md section 3.2, ADR-0094 D-10). The dictation tool types what it heard like
// a keyboard, and can be set to press Return after it (Voxtype's `auto_submit`, or a line's end in `append_text`): in Search that would run
// the first row before anyone has read it. So Return does nothing while the tool writes, and for a moment after.

// What Voxtype's state file says while it works on the sentence and types it.
const WRITING = ["transcribing", "streaming"];

function isWriting(text) {
    return WRITING.indexOf(String(text).trim()) >= 0;
}

// The state after reading `text` at `now`: {writing, endedAt}. An empty read (the file is being written) changes nothing.
function next(state, text, now) {
    if (String(text).trim() === "")
        return state;
    const writing = isWriting(text);
    return {writing: writing, endedAt: state.writing && !writing ? now : state.endedAt};
}

// Whether a Return pressed at `now` is not to be taken: the tool writes, or stopped less than `restMs` ago (its last key can arrive after
// its file).
function holdsReturn(state, now, restMs) {
    return state.writing || state.endedAt > 0 && now >= state.endedAt && now - state.endedAt < restMs;
}
