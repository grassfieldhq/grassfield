.pragma library

// What SessionResume.qml decides (docs/specs/connect.md CN-14, CN-15; ADR-0093 lot C4): what is told of the session here, what is listed
// of another computer's, and on which desktop each thing opens. Pure functions, unit-tested by tests/unit/tst_resume.qml.

// The apps of Grassfield whose windows say what they show (apps/shownwindows.h).
const speakers = ["org.grassfield.Files", "org.grassfield.Preview"];

// Whether a window can be continued elsewhere: its app says what it shows, or plays something that has an address.
function canContinue(app, url) {
    return speakers.indexOf(app) >= 0 || carries(url);
}

// An address that another computer can open: a page, or a file (which is copied).
function carries(url) {
    return typeof url === "string" && /^(https?|file):\/\//.test(url);
}

// What is told of the session: the desktops in order, each with its windows; one whose desktop is not known (minimized, hidden) goes
// with the first. `desktops` [{id, name}] ("" when the person gave it none), `windows` [{desktop, app, name, title, pid, url}].
// An address goes with one window only: a player does not say which of its app's windows plays.
function told(desktops, windows) {
    const out = desktops.map(d => ({id: d.id, name: d.name, windows: []}));
    if (out.length === 0)
        return [];
    const said = {};
    for (const w of windows) {
        const url = carries(w.url) && !said[w.url] ? w.url : "";
        if (url !== "")
            said[url] = true;
        const at = out.find(d => d.id === w.desktop) || out[0];
        at.windows.push({app: w.app, name: w.name, title: w.title, pid: w.pid, url: url});
    }
    return out.filter(d => d.windows.length > 0).map(d => ({name: d.name, windows: d.windows}));
}

// The rows of the list: a heading for each desktop, then its items with their number in the whole session. `installed(app)`: whether
// this computer has the app. `why`: "" (it opens as it is), "copy", "absent" (a folder that is not here), "missing" (the app is not
// installed); the last two cannot be chosen.
function rows(desktops, installed) {
    const out = [];
    let index = 0;
    desktops.forEach((desktop, d) => {
        out.push({heading: true, desktop: d, name: desktop.name, index: -1});
        for (const item of desktop.items) {
            const why = item.kind === "app" && !installed(item.app) ? "missing" : item.standing === "here" ? "" : item.standing;
            out.push(Object.assign({}, item, {heading: false, desktop: d, index: index++, why: why, opens: why === "" || why === "copy"}));
        }
    });
    return out;
}

// Everything that opens is chosen at first.
function firstChoice(rows) {
    return rows.filter(r => !r.heading && r.opens).map(r => r.index);
}

function toggled(chosen, index) {
    return chosen.indexOf(index) >= 0 ? chosen.filter(i => i !== index) : chosen.concat([index]).sort((a, b) => a - b);
}

// The row to go to from `from`, headings and rows that do not open included in the way but never stopped on. `from` when there is none.
function nextRow(rows, from, step) {
    for (let i = from + step; i >= 0 && i < rows.length; i += step) {
        if (!rows[i].heading && rows[i].opens)
            return i;
    }
    return from;
}

// Where the chosen items of each desktop go: {desktop number there: {id (0: one to make), name}}. A desktop with a name goes to the one
// of that name here, or to a new one; without a name, the first goes on the desktop shown now and the others on new ones.
// `here` [{id, name, active}].
function places(rows, chosen, here) {
    const out = {};
    let shownUsed = false;
    const names = rows.filter(r => r.heading);
    for (const row of rows) {
        if (row.heading || chosen.indexOf(row.index) < 0 || out[row.desktop] !== undefined)
            continue;
        const name = names.find(n => n.desktop === row.desktop).name;
        const same = name !== "" ? here.find(d => d.name === name) : undefined;
        const shown = here.find(d => d.active);
        if (same)
            out[row.desktop] = {id: same.id, name: ""};
        else if (name === "" && !shownUsed && shown) {
            out[row.desktop] = {id: shown.id, name: ""};
            shownUsed = true;
        } else
            out[row.desktop] = {id: 0, name: name};
    }
    return out;
}

// The place in `expected` ([{app, desktop, until}]) of a window that has just opened, -1 when nobody waits for it.
function expectedAt(expected, app, now) {
    return expected.findIndex(e => e.app === app && e.until > now);
}
