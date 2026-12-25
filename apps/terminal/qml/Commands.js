.pragma library

// Everything the Terminal does by name (docs/specs/terminal.md, Keys): one list for its keys, its menus, the command palette and the
// settings. `keys`: the ones of a new installation, the first is the one shown. `repeats`: a held key does it again and again.
// `yields`: its keys go on to the program in the pane when there is nothing for it to do (one tab, one pane, no history). The
// names are translated where they are shown: qsTranslate("Commands", name).
const all = [
    {id: "new-window", name: QT_TRANSLATE_NOOP("Commands", "New Window"), keys: ["Ctrl+Shift+N"]},
    {id: "new-tab", name: QT_TRANSLATE_NOOP("Commands", "New Tab"), keys: ["Ctrl+Shift+T"]},
    {id: "split-right", name: QT_TRANSLATE_NOOP("Commands", "Split Right"), keys: ["Ctrl+Shift+O", "Meta+D"]},
    {id: "split-down", name: QT_TRANSLATE_NOOP("Commands", "Split Down"), keys: ["Ctrl+Shift+E", "Meta+Shift+D"]},
    {id: "close-pane", name: QT_TRANSLATE_NOOP("Commands", "Close Pane"), keys: ["Ctrl+Shift+W"]},
    {id: "quit", name: QT_TRANSLATE_NOOP("Commands", "Quit Terminal"), keys: ["Ctrl+Shift+Q"]},

    {id: "copy", name: QT_TRANSLATE_NOOP("Commands", "Copy"), keys: ["Ctrl+Shift+C", "Ctrl+Ins"]},
    {id: "copy-colors", name: QT_TRANSLATE_NOOP("Commands", "Copy with Colours"), keys: []},
    {id: "paste", name: QT_TRANSLATE_NOOP("Commands", "Paste"), keys: ["Ctrl+Shift+V", "Shift+Ins"]},
    {id: "select-all", name: QT_TRANSLATE_NOOP("Commands", "Select All"), keys: ["Ctrl+Shift+A"]},
    {id: "select-output", name: QT_TRANSLATE_NOOP("Commands", "Select Command Output"), keys: []},
    {id: "find", name: QT_TRANSLATE_NOOP("Commands", "Find…"), keys: ["Ctrl+Shift+F", "Meta+F"]},
    {id: "find-next", name: QT_TRANSLATE_NOOP("Commands", "Find Next"), keys: ["Ctrl+Shift+G", "Meta+G"], repeats: true},
    {id: "find-previous", name: QT_TRANSLATE_NOOP("Commands", "Find Previous"), keys: ["Ctrl+Shift+H", "Meta+Shift+G"], repeats: true},
    {id: "clear", name: QT_TRANSLATE_NOOP("Commands", "Clear"), keys: ["Ctrl+Shift+K", "Meta+K"]},

    {id: "previous-prompt", name: QT_TRANSLATE_NOOP("Commands", "Previous Prompt"), keys: ["Ctrl+Shift+Up"], repeats: true, yields: true},
    {id: "next-prompt", name: QT_TRANSLATE_NOOP("Commands", "Next Prompt"), keys: ["Ctrl+Shift+Down"], repeats: true, yields: true},
    {id: "scroll-page-up", name: QT_TRANSLATE_NOOP("Commands", "Scroll One Page Up"), keys: ["Shift+PgUp"], repeats: true, yields: true},
    {id: "scroll-page-down", name: QT_TRANSLATE_NOOP("Commands", "Scroll One Page Down"), keys: ["Shift+PgDown"], repeats: true, yields: true},
    {id: "scroll-top", name: QT_TRANSLATE_NOOP("Commands", "Scroll to the Top"), keys: ["Shift+Home"], yields: true},
    {id: "scroll-bottom", name: QT_TRANSLATE_NOOP("Commands", "Scroll to the Bottom"), keys: ["Shift+End"], yields: true},
    {id: "bigger", name: QT_TRANSLATE_NOOP("Commands", "Bigger"), keys: ["Ctrl+=", "Ctrl++", "Meta+=", "Meta++"], repeats: true},
    {id: "smaller", name: QT_TRANSLATE_NOOP("Commands", "Smaller"), keys: ["Ctrl+-", "Meta+-"], repeats: true},
    {id: "actual-size", name: QT_TRANSLATE_NOOP("Commands", "Actual Size"), keys: ["Ctrl+0", "Meta+0"]},
    {id: "command-palette", name: QT_TRANSLATE_NOOP("Commands", "Command Palette…"), keys: ["Ctrl+Shift+P", "Meta+Shift+P"]},

    {id: "pane-left", name: QT_TRANSLATE_NOOP("Commands", "Go to the Pane on the Left"), keys: ["Ctrl+Alt+Left"], yields: true},
    {id: "pane-right", name: QT_TRANSLATE_NOOP("Commands", "Go to the Pane on the Right"), keys: ["Ctrl+Alt+Right"], yields: true},
    {id: "pane-up", name: QT_TRANSLATE_NOOP("Commands", "Go to the Pane Above"), keys: ["Ctrl+Alt+Up"], yields: true},
    {id: "pane-down", name: QT_TRANSLATE_NOOP("Commands", "Go to the Pane Below"), keys: ["Ctrl+Alt+Down"], yields: true},
    {id: "zoom-pane", name: QT_TRANSLATE_NOOP("Commands", "Zoom Pane"), keys: ["Ctrl+Shift+Return"], yields: true},
    {id: "equalize-panes", name: QT_TRANSLATE_NOOP("Commands", "Make Panes Equal"), keys: [], yields: true},
    {id: "resize-left", name: QT_TRANSLATE_NOOP("Commands", "Move the Divider Left"), keys: ["Ctrl+Alt+Shift+Left"], repeats: true, yields: true},
    {id: "resize-right", name: QT_TRANSLATE_NOOP("Commands", "Move the Divider Right"), keys: ["Ctrl+Alt+Shift+Right"], repeats: true, yields: true},
    {id: "resize-up", name: QT_TRANSLATE_NOOP("Commands", "Move the Divider Up"), keys: ["Ctrl+Alt+Shift+Up"], repeats: true, yields: true},
    {id: "resize-down", name: QT_TRANSLATE_NOOP("Commands", "Move the Divider Down"), keys: ["Ctrl+Alt+Shift+Down"], repeats: true, yields: true},

    {id: "previous-tab", name: QT_TRANSLATE_NOOP("Commands", "Previous Tab"), keys: ["Ctrl+PgUp", "Ctrl+Shift+Tab"], repeats: true, yields: true},
    {id: "next-tab", name: QT_TRANSLATE_NOOP("Commands", "Next Tab"), keys: ["Ctrl+PgDown", "Ctrl+Tab"], repeats: true, yields: true},
    {id: "tab-1", name: QT_TRANSLATE_NOOP("Commands", "Go to Tab 1"), keys: ["Ctrl+1"], yields: true},
    {id: "tab-2", name: QT_TRANSLATE_NOOP("Commands", "Go to Tab 2"), keys: ["Ctrl+2"], yields: true},
    {id: "tab-3", name: QT_TRANSLATE_NOOP("Commands", "Go to Tab 3"), keys: ["Ctrl+3"], yields: true},
    {id: "tab-4", name: QT_TRANSLATE_NOOP("Commands", "Go to Tab 4"), keys: ["Ctrl+4"], yields: true},
    {id: "tab-5", name: QT_TRANSLATE_NOOP("Commands", "Go to Tab 5"), keys: ["Ctrl+5"], yields: true},
    {id: "tab-6", name: QT_TRANSLATE_NOOP("Commands", "Go to Tab 6"), keys: ["Ctrl+6"], yields: true},
    {id: "tab-7", name: QT_TRANSLATE_NOOP("Commands", "Go to Tab 7"), keys: ["Ctrl+7"], yields: true},
    {id: "tab-8", name: QT_TRANSLATE_NOOP("Commands", "Go to Tab 8"), keys: ["Ctrl+8"], yields: true},
    {id: "last-tab", name: QT_TRANSLATE_NOOP("Commands", "Go to the Last Tab"), keys: ["Ctrl+9"], yields: true},
    {id: "move-tab-left", name: QT_TRANSLATE_NOOP("Commands", "Move Tab Left"), keys: ["Ctrl+Shift+PgUp"], repeats: true, yields: true},
    {id: "move-tab-right", name: QT_TRANSLATE_NOOP("Commands", "Move Tab Right"), keys: ["Ctrl+Shift+PgDown"], repeats: true, yields: true},
    {id: "rename-tab", name: QT_TRANSLATE_NOOP("Commands", "Rename Tab…"), keys: []},

    {id: "print", name: QT_TRANSLATE_NOOP("Commands", "Print…"), keys: ["Meta+P"]},
    {id: "settings", name: QT_TRANSLATE_NOOP("Commands", "Settings…"), keys: ["Ctrl+,", "Meta+,"]}
];

function find(id) {
    return all.find(c => c.id === id);
}

// The keys of every action: the ones it came with, or what the person made of them (`changed`: {id: [keys]}).
function bindings(changed) {
    const out = {};
    for (const c of all)
        out[c.id] = changed && changed[c.id] !== undefined ? Array.from(changed[c.id]) : c.keys;
    return out;
}

// The other actions that have `keys` now.
function usedBy(bindings, keys, id) {
    return all.filter(c => c.id !== id && bindings[c.id].indexOf(keys) >= 0).map(c => c.id);
}

// `changed` with other keys for one action; keys that are the ones it came with are not a change.
function withKeys(changed, id, keys) {
    const out = Object.assign({}, changed);
    delete out[id];
    const own = find(id).keys;
    if (keys.length !== own.length || keys.some((k, i) => k !== own[i]))
        out[id] = keys;
    return out;
}

// `changed` with `keys` for one action and for no other: whoever had one of them loses it.
function given(changed, id, keys) {
    const now = bindings(changed);
    let out = withKeys(changed, id, keys);
    for (const c of all) {
        if (c.id !== id && now[c.id].some(k => keys.indexOf(k) >= 0))
            out = withKeys(out, c.id, now[c.id].filter(k => keys.indexOf(k) < 0));
    }
    return out;
}

// Copy, Paste and Select All where the keyboard is in a text field of the app; false for any other action.
function inField(field, action) {
    if (action === "copy")
        field.copy();
    else if (action === "paste")
        field.paste();
    else if (action === "select-all")
        field.selectAll();
    else
        return false;
    return true;
}

// Accents and case do not count when a person types a name.
function folded(text) {
    return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
}

// The rows of a list for what was typed: every word is somewhere in the name; names, then words, that start with it come first.
// `rows`: [{id, name}] as shown.
function matching(rows, typed) {
    const words = folded(typed).split(/\s+/).filter(w => w !== "");
    if (words.length === 0)
        return rows;
    const place = name => (" " + name.replace(/[’'()/-]/g, " ")).indexOf(" " + words[0]);
    return rows.map(row => ({row: row, name: folded(row.name)})).filter(r => words.every(w => r.name.indexOf(w) >= 0))
        .map((r, i) => ({row: r.row, at: i, rank: place(r.name) === 0 ? 0 : place(r.name) > 0 ? 1 : 2}))
        .sort((a, b) => a.rank - b.rank || a.at - b.at).map(r => r.row);
}
