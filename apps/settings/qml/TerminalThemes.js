.pragma library

// Settings > Appearance > Terminal and Developer Apps (ADR-0045 OC-11): the theme pop-ups list Omarchy's themes as
// `omarchy-theme-list` names them (its own themes and the user's, sorted, "Tokyo Night"), the light ones and the dark ones apart, as
// `grassfield-terminal-theme list` tells them. Unit-tested in tests/unit/tst_settingsappearance.qml.

// That output ("light<tab>NAME" or "dark<tab>NAME" for each theme, "current<tab>NAME") -> {light: [names], dark: [names], current},
// the names the settings accept (`valid`: a name -> bool, the rule of terminal.lightTheme), each once, in the order listed.
function parse(output, valid) {
    const out = {light: [], dark: [], current: ""};
    for (const line of String(output === undefined || output === null ? "" : output).split("\n")) {
        const tab = line.indexOf("\t");
        const kind = tab > 0 ? line.slice(0, tab) : "";
        const name = tab > 0 ? line.slice(tab + 1).trim() : "";
        if (name === "" || !valid(name))
            continue;
        if (kind === "current")
            out.current = name;
        else if ((kind === "light" || kind === "dark") && out[kind].indexOf(name) < 0)
            out[kind].push(name);
    }
    return out;
}

// The pop-up's model ({id, text}): the listed themes, after the stored one when it is not among them (a theme removed since
// it was chosen: the pop-up still names the setting, so a value it cannot list still shows).
function choices(names, stored) {
    const list = Array.isArray(names) ? names.slice() : [];
    if (typeof stored === "string" && stored !== "" && list.indexOf(stored) < 0)
        list.unshift(stored);
    return list.map(n => ({id: n, text: n}));
}
