.pragma library

// Grassfield Memos' window rules (ADR-0051, docs/specs/memos.md), pure: the colours, the collapsed and expanded heights, the
// close rule, the titlebar's title and the front memo. Tokens are passed in (a library has no QML singletons).

// The six papers drawn from the palette (owner decision Q-33), in Color menu order (Ctrl+1 to Ctrl+6); the first is the
// default. The same list as the store's (apps/memos/src/memostore.cpp colorNames).
var colors = ["gold", "sage", "lichen", "lake", "earth", "light"];

// The names a memo saved before Q-33 may carry, and the paper each one now is (the store migrates them on load too).
var legacyColors = {yellow: "gold", green: "sage", purple: "lichen", blue: "lake", pink: "earth", grey: "light"};

function validColor(name) {
    if (colors.indexOf(name) >= 0)
        return name;
    return legacyColors[name] !== undefined ? legacyColors[name] : colors[0];
}

function tokenName(name, part) {
    const c = validColor(name);
    return "memos" + c.charAt(0).toUpperCase() + c.slice(1) + part;
}

// The paper and strip colours of a memo colour, from the Tokens singleton.
function paper(tokens, name) {
    return tokens[tokenName(name, "Paper")];
}

function strip(tokens, name) {
    return tokens[tokenName(name, "Strip")];
}

// The colour of a Color menu key (1 to 6), "" for any other.
function colorForKey(key) {
    return key >= 1 && key <= colors.length ? colors[key - 1] : "";
}

// The window's height: the strip alone while collapsed, else the stored height (never under the minimum).
function windowHeight(collapsed, expandedHeight, stripHeight, minHeight) {
    return collapsed ? stripHeight : Math.max(expandedHeight, minHeight);
}

// The memo's tag with the size the compositor's rule gives its window (config/hypr/grassfield/placement.lua memo_resize):
// "memo:<id>[@x,y]!<w>x<h>"; a size already on the tag is replaced.
function sizedTag(tag, width, height) {
    return String(tag ?? "").replace(/(![0-9]+x[0-9]+)?~?$/, "") + "!" + Math.round(width) + "x" + Math.round(height);
}

// The memo's tag with "~" at its end while its paper lets through what is behind it, and without it otherwise: the compositor
// blurs what is behind a translucent memo only (config/hypr/grassfield/windows.lua gf-memos-blur; VQ-062).
function clearTag(tag, clear) {
    return String(tag ?? "").replace(/~$/, "") + (clear ? "~" : "");
}

// Whether a height the window reports is the memo's own (kept and stored): not while collapsed, not the strip's height a
// collapse is moving through.
function keepsHeight(collapsed, height, stripHeight) {
    return !collapsed && height > stripHeight;
}

// Whether a memo holds something to keep: an empty one goes when it is closed, and is deleted without a question.
function hasText(plainText) {
    return String(plainText ?? "").trim() !== "";
}

// A text of the live document (TextEdit.getText) as an ordinary text: its paragraphs and its line breaks end with a new line,
// not with U+2029 and U+2028, which no text file and few editors know.
function plainLines(text) {
    return String(text ?? "").replace(/[\u2028\u2029]/g, "\n");
}

// The first non-empty line of a memo's plain text, trimmed (the collapsed strip and the title show it). `plain` is the live
// document's text (TextEdit.getText: paragraphs end with U+2029, line breaks are U+2028), read without its markup, so no
// HTML is written and parsed again for it (M3 of the 2026-11 audit).
function firstLine(plain) {
    const lines = String(plain ?? "").split(/[\n\r\u2028\u2029]/);
    for (let i = 0; i < lines.length; i++) {
        const t = lines[i].replace(/\ufffc/g, "").trim();
        if (t !== "")
            return t;
    }
    return "";
}

// The window's title (Dock, Window menu, Overview): the memo's first line, or "Memo" (`fallback`) when it has none.
function title(firstLine, fallback) {
    const t = String(firstLine ?? "").trim();
    return t !== "" ? t : fallback;
}

// The memo a new memo opens near: the last active one if it is still open, else the newest.
function frontMemo(windows, lastActive) {
    if (lastActive && windows.indexOf(lastActive) >= 0)
        return lastActive;
    return windows.length > 0 ? windows[windows.length - 1] : null;
}

// A key the in-window shortcuts give the Color menu: "Ctrl+1" to "Ctrl+6".
function colorShortcut(index) {
    return "Ctrl+" + (index + 1);
}
