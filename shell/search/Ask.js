.pragma library
.import "Details.js" as Details

// Ask (« Demander », ADR-0094 D-1 and D-3, docs/specs/command-palette.md A2): which text a query asks, and how an answer is read.
// Pure functions, unit-tested (tests/unit/tst_searchask.qml); Search.qml holds the question and its answer, LocalModel.js talks to
// Ollama.

// One character is not a question.
const MIN_LENGTH = 2;

// The text a query asks, exactly as the row shows it and as it is sent: the query without the spaces around it nor the characters
// that do not show (a text must not be read one way and sent another), "" for too short.
function question(query) {
    const text = Details.cleanText(String(query)).trim();
    return text.length >= MIN_LENGTH ? text : "";
}

// The answer as it is shown. A model writes Markdown whatever it is asked, and the view draws plain text only (PV-8), so the marks
// that would stand in the way are taken off: headings, bold, bullets (a bullet for all three signs) and the fences of a code block,
// whose lines stay as they are. A reasoning written into the answer itself (<think>…</think> first) is left out; while it goes on,
// there is nothing to show yet. `going`: the answer is still being written, so a mark its last line has only begun is not shown either.
function shown(answer, going) {
    let text = String(answer).replace(/^\s+/, "");
    if (text.startsWith("<think>")) {
        const end = text.indexOf("</think>");
        if (end < 0)
            return "";
        text = text.slice(end + "</think>".length);
    } else if ("<think>".startsWith(text)) {
        return ""; // its first letters
    }
    let code = false;
    const out = [];
    for (const line of text.replace(/^\s+|\s+$/g, "").split("\n")) {
        if (/^\s*(```|~~~)/.test(line)) {
            code = !code;
            continue;
        }
        out.push(code ? line : line.replace(/^\s{0,3}#{1,6}\s+/, "").replace(/^(\s*)[*+-]\s+/, "$1• ").replace(/\*\*(\S(?:.*?\S)?)\*\*/g, "$1"));
    }
    if (going === true && !code && out.length > 0) {
        const last = out.length - 1;
        out[last] = out[last].replace(/^\s*([*+-]|#{1,6}|`{1,2}|~{1,2})\s*$/, "").replace(/\*{1,2}$/, "").replace(/\*\*(?=\S[^*]*$)/, "");
    }
    return out.join("\n");
}
