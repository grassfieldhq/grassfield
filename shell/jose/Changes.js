.pragma library

// What a correction changes in a text, word by word (ADR-0127 D-7, docs/specs/jose.md section 13): each change shows the new words, and each can be put back. Pure functions, unit-tested
// (tests/unit/tst_josechanges.qml).

// The longest texts compared, in words (or in letters), once what begins and ends them alike is set aside.
const MOST = 1000;
// The share of the words that must still be there for a comparison to say anything, or of the letters, for a short text with a mistake in every word: under both, the text was written again,
// and is shown as it is. And the share of its letters that a word keeps when it is the same one, spelled otherwise.
const KEPT = 0.3;
const SPELLED = 0.65;
const ALIKE = 0.4;
// A longer word is compared whole.
const LONG = 60;
// A longer text shows its changes alone, with this many words on each side.
const SHOWN = 160;
const AROUND = 4;

// The words of a text, each with the space before it. A line break is a word of its own, and the space at the very end is an empty one.
function _words(text) {
    // (the space at the end is found from the end: a pattern that looks for it reads a long run of spaces again from each of them)
    let end = text.length;
    while (end > 0 && text[end - 1] !== "\n" && text[end - 1].trim() === "")
        end--;
    const out = [], said = text.slice(0, end), re = /([^\S\n]*)(\n|\S+)/g;
    for (let m = re.exec(said); m !== null; m = re.exec(said))
        out.push({lead: m[1], word: m[2]});
    return end === text.length ? out : out.concat([{lead: text.slice(end), word: ""}]);
}

function _joined(words) {
    return words.map(w => w.lead + w.word).join("");
}

// The pairs that stay, in order, of two lists of words or of letters: their longest common run. null when they are too long.
function _common(a, b) {
    let from = 0, ea = a.length, eb = b.length;
    const same = (i, j) => a[i] === b[j];
    while (from < ea && from < eb && same(from, from))
        from++;
    while (ea > from && eb > from && same(ea - 1, eb - 1)) {
        ea--;
        eb--;
    }
    const n = ea - from, m = eb - from, pairs = [];
    for (let i = 0; i < from; i++)
        pairs.push([i, i]);
    if (n > MOST || m > MOST)
        return null;
    const wide = m + 1, table = new Uint16Array((n + 1) * wide);
    for (let i = n - 1; i >= 0; i--)
        for (let j = m - 1; j >= 0; j--)
            table[i * wide + j] = same(from + i, from + j) ? table[(i + 1) * wide + j + 1] + 1 : Math.max(table[(i + 1) * wide + j], table[i * wide + j + 1]);
    for (let i = 0, j = 0; i < n && j < m;) {
        if (same(from + i, from + j))
            pairs.push([from + i++, from + j++]);
        else if (table[(i + 1) * wide + j] >= table[i * wide + j + 1])
            i++;
        else
            j++;
    }
    for (let i = ea; i < a.length; i++)
        pairs.push([i, eb + i - ea]);
    return pairs;
}

// The share of the letters that two texts have in common, in order.
function _alike(a, b) {
    const letters = t => Array.from(t.toLowerCase()).filter(c => c.trim() !== "");
    const x = letters(a), y = letters(b), pairs = _common(x, y);
    return pairs === null ? 0 : pairs.length / Math.max(1, x.length, y.length);
}

// `after` with the space that stood around `before`: a selection often takes the space after its last word, and a model gives none back.
function within(before, after) {
    return before.trim() === "" ? after : /^\s*/.exec(before)[0] + after.trim() + before.slice(("." + before).trim().length - 1);
}

// {parts, whole}: what stays ({words}) and what changes ({before, after}, two lists of words, neither empty). `whole`: too much is new for it to be told word by word, and there are no parts.
function between(before, after) {
    const a = _words(before), b = _words(within(before, after));
    const pairs = _common(a.map(w => w.word), b.map(w => w.word));
    const size = l => l.filter(w => w.word.trim() !== "").length;
    if (pairs === null || size(pairs.map(p => a[p[0]])) < KEPT * Math.max(size(a), size(b)) && _alike(before, after) < SPELLED)
        return {parts: [], whole: true};
    const parts = [];
    const stay = word => {
        const last = parts[parts.length - 1];
        if (last !== undefined && last.words)
            last.words.push(word);
        else
            parts.push({words: [word]});
    };
    let i = 0, j = 0;
    for (const [x, y] of pairs.concat([[a.length, b.length]])) {
        if (x > i || y > j)
            parts.push.apply(parts, _apart(a.slice(i, x), b.slice(j, y)));
        if (x < a.length)
            stay(b[y]);
        i = x + 1;
        j = y + 1;
    }
    return {parts: _leaning(parts), whole: false};
}

// Words that stand one for one, each spelled otherwise, are as many changes.
function _apart(before, after) {
    return before.length === after.length && before.every((w, i) => Math.max(w.word.length, after[i].word.length) <= LONG && _alike(w.word, after[i].word) >= ALIKE) ? before.map((w, i) => ({before: [w], after: [after[i]]})) : [{before: before, after: after}];
}

// A word that was only added, or only taken away, leans on the word beside it: there is always something to read and to press.
function _leaning(parts) {
    const out = [];
    for (let k = 0; k < parts.length; k++) {
        const p = parts[k];
        if (p.words || p.before.length > 0 && p.after.length > 0) {
            if (!p.words || p.words.length > 0)
                out.push(p);
            continue;
        }
        const last = out[out.length - 1], next = parts[k + 1];
        if (last !== undefined && last.words && last.words[last.words.length - 1].word.trim() !== "") {
            const word = last.words[last.words.length - 1];
            out[out.length - 1] = {words: last.words.slice(0, -1)};
            if (out[out.length - 1].words.length === 0)
                out.pop();
            out.push({before: [word].concat(p.before), after: [word].concat(p.after)});
        } else if (next !== undefined && next.words.length > 0) {
            parts[k + 1] = {words: next.words.slice(1)};
            // (the space before the word is the one of the side it opens)
            out.push({before: p.before.concat([next.words[0]]), after: p.after.concat([next.words[0]])});
        } else {
            out.push(p);
        }
    }
    return out;
}

// How many changes there are.
function count(parts) {
    return parts.filter(p => !p.words).length;
}

// The text, with the changes whose numbers are in `back` put back as they were.
function text(parts, back) {
    let n = 0;
    return parts.map(p => _joined(p.words ? p.words : back.indexOf(n++) >= 0 ? p.before : p.after)).join("");
}

// What is drawn, in order: {word}, {change (its number), before, after}, {line: true} for the end of a line, {gap: true} where words of a long text are left out.
function shown(parts) {
    const all = [];
    let n = 0;
    for (const p of parts) {
        if (p.words) {
            for (const w of p.words.filter(x => x.word !== ""))
                all.push(w.word === "\n" ? {line: true} : {word: w.word});
        } else {
            const say = l => l.map(w => w.word === "\n" ? " " : w.lead + w.word).join("").trim();
            all.push({change: n++, before: say(p.before), after: say(p.after)});
        }
    }
    if (all.length <= SHOWN)
        return all;
    const near = all.map((x, i) => all.slice(Math.max(0, i - AROUND), i + AROUND + 1).some(y => y.change !== undefined));
    const out = [];
    all.forEach((x, i) => {
        if (near[i])
            out.push(x);
        else if (i === 0 || near[i - 1])
            out.push({gap: true});
    });
    return out;
}
