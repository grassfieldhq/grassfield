.pragma library

// General > Fonts (audit 2, A11-41): the parsers and the commands of the page. No I/O here.

var MONO_LIST = ["omarchy-font-list"];
var MONO_CURRENT = ["omarchy-font-current"];

function clean(text, max) {
    return String(text).replace(/[\x00-\x1f\x7f]/g, " ").trim().substring(0, max);
}

// fc-scan's lines ("file<TAB>family<TAB>style", one a face) as files: [{path, file, name}], by name. A file of several faces is one
// entry, named by its family alone when they share it; "Bold" and "Bold Italic" files keep their style in the name.
function parseFiles(text) {
    const byPath = new Map();
    for (const line of String(text).split("\n")) {
        const f = line.split("\t");
        if (f.length !== 3 || !f[0].startsWith("/") || f[1].trim() === "")
            continue;
        const known = byPath.get(f[0]);
        const family = clean(f[1], 80), style = clean(f[2], 40);
        if (known === undefined)
            byPath.set(f[0], {family: family, style: style});
        else if (known.style !== style)
            known.style = "";
    }
    const out = [];
    byPath.forEach((v, path) => out.push({path: path, file: path.split("/").pop(), family: v.family,
        name: v.style !== "" && v.style !== "Regular" ? v.family + " " + v.style : v.family}));
    return out.sort((a, b) => a.name.localeCompare(b.name));
}

// Omarchy's list of the fonts of one width (a family a line), the one in use among them.
function parseFamilies(text) {
    const out = [];
    for (const line of String(text).split("\n")) {
        const name = clean(line, 100);
        if (name !== "" && out.indexOf(name) < 0)
            out.push(name);
    }
    return out;
}

// Omarchy's command: the terminals' own files, and fontconfig's "monospace" for everything else. Null for a name it would not take
// (systemguard.cpp holds the same rule).
function setMono(family) {
    return typeof family === "string" && /^[^\s\x00-\x1f\x7f"'\\\/<>$`;|!#%*?~=:,@\[\]{}^-][^\x00-\x1f\x7f"\\\/<>$`;|!#%*?~=:,@\[\]{}^]{0,99}$/.test(family) ? ["omarchy-font-set", family] : null;
}
