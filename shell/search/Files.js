.pragma library
.import "Ranking.js" as Ranking

// Pure helpers for the Documents/Files and Recent providers: parsing of find-files.py's answer and of recently-used.xbel. All input is untrusted text.

function baseName(path) {
    const i = path.lastIndexOf("/");
    return i >= 0 ? path.slice(i + 1) : path;
}

function dirName(path) {
    const i = path.lastIndexOf("/");
    return i > 0 ? path.slice(0, i) : "/";
}

function fileUrlToPath(url) {
    if (!url.startsWith("file://"))
        return "";
    try {
        const p = decodeURIComponent(url.slice(7));
        return p.startsWith("/") && p.indexOf("\0") < 0 ? p : "";
    } catch (e) {
        return "";
    }
}

// Lexical canonical form: collapses "//", "." and ".." (".." never climbs above "/"). Symlinks are
// not resolved (no filesystem access here).
function canonical(path) {
    const out = [];
    for (const seg of path.split("/")) {
        if (seg === "" || seg === ".")
            continue;
        if (seg === "..")
            out.pop();
        else
            out.push(seg);
    }
    return "/" + out.join("/");
}

// Canonical path when it lies strictly under home and has no hidden segment, else "".
function homePath(path, home) {
    if (!home || !path.startsWith("/"))
        return "";
    const c = canonical(path);
    const h = canonical(home);
    if (!c.startsWith(h + "/") || hasHiddenSegment(c, h))
        return "";
    return c;
}

// Shows "~/x" for paths under home.
function tildePath(path, home) {
    if (home && (path === home || path.startsWith(home + "/")))
        return "~" + path.slice(home.length);
    return path;
}

function hasHiddenSegment(path, home) {
    const rel = home && path.startsWith(home + "/") ? path.slice(home.length + 1) : path;
    return rel.split("/").some(seg => seg.startsWith("."));
}

// find-files.py's answer: one line per result, "d" (a folder) or "f", the time of its last change, the path. Its paths are checked
// again here (under home, nothing hidden): [{path, dir, stamp}].
function parseFound(text, home) {
    const out = [];
    for (const line of String(text).split("\n")) {
        const m = /^([df])\t(-?\d+)\t(\/.*)$/.exec(line);
        const path = m ? homePath(m[3], home) : "";
        if (path !== "")
            out.push({path: path, dir: m[1] === "d", stamp: m[2]});
    }
    return out;
}

// Whether a file's name holds every word of the folded query, in any order (as find-files.py reads names).
function nameMatches(path, q) {
    const name = Ranking.norm(baseName(path));
    return q.split(/\s+/).every(w => name.indexOf(w) >= 0);
}

// The pictures shown by their own look (the kinds the desktop shows so, IconsLogic.isImage).
function isPicture(path) {
    return /\.(png|jpe?g|gif|webp|bmp|svg|avif)$/i.test(path);
}

// The user's XDG folders that file results favour (Ranking.xdgBonus), from user-dirs.dirs (xdg-user-dirs-update writes it in
// the user's language: "Téléchargements", "Bilder"...): Desktop, Documents, Download, Music, Pictures and Videos, as canonical
// absolute paths. `$HOME` is expanded; a folder set to the home itself (xdg-user-dirs' way of turning one off), a relative or
// hidden one, and any other line are ignored. No file, no folders: names are never guessed in English.
const XDG_USER_DIR_KEYS = ["DESKTOP", "DOCUMENTS", "DOWNLOAD", "MUSIC", "PICTURES", "VIDEOS"];

function parseUserDirs(text, home) {
    const out = [];
    if (typeof text !== "string" || !home)
        return out;
    const h = canonical(home);
    for (const line of text.split("\n")) {
        const m = /^\s*XDG_([A-Z]+)_DIR\s*=\s*"((?:[^"\\]|\\.)*)"\s*$/.exec(line);
        if (!m || XDG_USER_DIR_KEYS.indexOf(m[1]) < 0)
            continue;
        let value = m[2].replace(/\\(.)/g, "$1");
        if (value === "$HOME" || value.startsWith("$HOME/"))
            value = h + value.slice(5);
        if (!value.startsWith("/") || value.indexOf("\0") >= 0)
            continue;
        const c = canonical(value);
        if (c === h || hasHiddenSegment(c, h) || out.indexOf(c) >= 0)
            continue;
        out.push(c);
    }
    return out;
}

function unescapeXml(s) {
    return s.replace(/&(lt|gt|quot|apos|amp);/g, (m, n) => ({lt: "<", gt: ">", quot: "\"", apos: "'", amp: "&"})[n]);
}

// The applications that registered a bookmark (`<bookmark:application name="Text Editor" exec="&apos;gedit %U&apos;" .../>`):
// [{name, cmd}] with cmd the program of the exec line without its directory ("gedit").
function xbelApps(body) {
    const out = [];
    const re = /<bookmark:application\s+([^>]*?)\/?>/g;
    let m;
    while ((m = re.exec(body)) !== null) {
        const name = /\sname="([^"]*)"/.exec(" " + m[1]);
        const exec = /\sexec="([^"]*)"/.exec(" " + m[1]);
        let cmd = "";
        if (exec) {
            const first = /^\s*(?:'([^']*)'|"([^"]*)"|(\S+))/.exec(unescapeXml(exec[1]));
            const line = first ? (first[1] !== undefined ? first[1] : (first[2] !== undefined ? first[2] : first[3])) : "";
            cmd = line.trim().split(/\s+/)[0].replace(/^.*\//, "");
        }
        out.push({name: name ? unescapeXml(name[1]) : "", cmd: cmd});
    }
    return out;
}

// The recent documents kept from recently-used.xbel: the newest ones (Search matches its query against these on every
// keystroke; the file itself is not capped by the apps that write it).
const MAX_RECENT = 400;

// recently-used.xbel -> [{path, mime, modified (ms), apps: [{name, cmd}]}], newest first, at most `max` (MAX_RECENT).
// With home set, entries outside it (or hidden) are dropped; non-file:// URIs always are.
function parseXbel(text, home, max) {
    const out = [];
    const re = /<bookmark\s([^>]*)>([\s\S]*?)<\/bookmark>/g;
    let m;
    while ((m = re.exec(text)) !== null) {
        const href = /\shref="([^"]*)"/.exec(" " + m[1]);
        const mod = /\smodified="([^"]*)"/.exec(" " + m[1]);
        const mime = /<mime:mime-type\s+type="([^"]*)"/.exec(m[2]);
        if (!href)
            continue;
        let path = fileUrlToPath(unescapeXml(href[1]));
        if (home !== undefined)
            path = homePath(path, home);
        if (path === "")
            continue;
        const t = mod ? Date.parse(mod[1]) : 0;
        out.push({path: path, mime: mime ? mime[1] : "", modified: isNaN(t) ? 0 : t, apps: xbelApps(m[2])});
    }
    out.sort((a, b) => b.modified - a.modified);
    const limit = max === undefined ? MAX_RECENT : max;
    return out.length > limit ? out.slice(0, limit) : out;
}
