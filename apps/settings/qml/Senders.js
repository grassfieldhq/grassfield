.pragma library
.import "DefaultBrowser.js" as DefaultBrowser

// Settings > Notifications and Calm: the senders the shell has seen (notification-apps.json: the names notifications give, not apps'
// ids), told apart from tools and matched with an app's picture. Pure functions; the pages read the files through the backend.

// Names that are a command, not an app: what a script's notification is signed with when the script names none. Allowing one
// during Calm, or turning its previews off, would speak for every script at once.
const TOOLS = ["notify-send", "gdbus", "dbus-send", "busctl", "hyprctl"];

function isApp(name) {
    return TOOLS.indexOf(String(name).trim().toLowerCase()) < 0;
}

// The name a sender goes by on screen. Omarchy signs what the system itself says "omarchy-action", which names no app: it is said as
// what it is (docs/design-system.md section 13: no internal name on screen; audit 2, A2b-32). The choices stay kept under the sender's own
// name, which is the one the shell compares.
function shownName(name) {
    return /^omarchy(-|$)/i.test(String(name).trim()) ? "Omarchy" : String(name);
}

// One row per name on screen: [{title, names}], `names` the senders it stands for, in the order given.
function rows(names) {
    const out = [];
    for (const n of names) {
        const title = shownName(n);
        const there = out.find(r => r.title === title);
        if (there === undefined)
            out.push({title: title, names: [n]});
        else
            there.names.push(n);
    }
    return out;
}

// The names of notification-apps.json's text ([] for anything else), tools left out.
function names(text) {
    try {
        const parsed = JSON.parse(text);
        return parsed && Array.isArray(parsed.apps) ? parsed.apps.filter(n => typeof n === "string" && isApp(n)) : [];
    } catch (e) {
        return [];
    }
}

// {lower-case name: icon} of [{dir, file, text}] (Backend.readDesktopEntries): every name an entry goes by (Name in any language, its
// id, its program), the first entry of a name winning, as the applications folders do. An entry nobody sees gives none.
function pictures(entries) {
    const out = Object.create(null);
    const put = (name, icon) => {
        const k = String(name).trim().toLowerCase();
        if (k !== "" && out[k] === undefined)
            out[k] = icon;
    };
    const later = [];
    for (const e of entries) {
        const p = DefaultBrowser.parseEntry(e.text, "en");
        if (p.icon === "" || p.hidden || p.noDisplay || p.type !== "Application")
            continue;
        let group = false;
        for (const raw of String(e.text).split("\n")) {
            const line = raw.trim();
            if (line.startsWith("["))
                group = line === "[Desktop Entry]";
            const m = group ? /^Name(\[[^\]]*\])?\s*=\s*(.*)$/.exec(line) : null;
            if (m)
                put(m[2], p.icon);
        }
        later.push([String(e.file).replace(/\.desktop$/, ""), p.icon], [p.exec.split(/\s+/)[0].replace(/^.*\//, ""), p.icon]);
    }
    // Ids and programs only where no app has that name.
    for (const l of later)
        put(l[0], l[1]);
    return out;
}

// A sender's icon name: its app's, else a guess from its name ("Thunderbird" -> thunderbird), else "" (the apps symbol: a sender is
// untrusted, and only a plain icon name is looked up).
function iconFor(name, known) {
    const id = shownName(name).trim().toLowerCase();
    const icon = known && known[id] !== undefined ? known[id] : id.replace(/\s+/g, "-");
    return /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/.test(icon) ? icon : "";
}
