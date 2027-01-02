.pragma library

// What a drag and drop says of the files it carries (docs/specs/dock.md "Files held over the Dock"; the Dock, the desktop, the menu bar and
// José read every drag by it, through DragReader.qml). Pure: tests/unit/tst_draggedfiles.qml.

const LIST = "text/uri-list";
// The same list under a name of our own, in the drags of Files, of the desktop, of the Dock's stacks and of a capture (FilesApp::dragData).
const FILES_LIST = "application/x-grassfield-uri-list";
// The documents portal's: a key, with which the portal names the files to this program.
const PORTAL_KEY = "application/vnd.portal.filetransfer";

// Absolute local paths from a text/uri-list body; comments, other schemes, relative and
// non-decodable entries are dropped (a file: URI with a remote host too).
function parseUriList(text) {
    const out = [];
    for (const line of String(text).split(/\r?\n/)) {
        const l = line.trim();
        if (l === "" || l.startsWith("#") || !/^file:\/\//i.test(l))
            continue;
        let rest = l.substring(7);
        if (!rest.startsWith("/")) {
            const slash = rest.indexOf("/");
            const host = slash < 0 ? rest : rest.substring(0, slash);
            if (host !== "localhost")
                continue;
            rest = slash < 0 ? "" : rest.substring(slash);
        }
        let path;
        try {
            path = decodeURIComponent(rest);
        } catch (e) {
            continue;
        }
        if (path.startsWith("/") && path.indexOf("\0") < 0)
            out.push(path);
    }
    return out;
}

// What a drag of `list` (a text/uri-list body) offers: the list for every app, and under our own name for Grassfield's.
function offer(list) {
    return {[LIST]: list, [FILES_LIST]: list};
}

// What a drag or a drop carries, as far as it can be told at once: {paths, key, elsewhere}. `paths`: the files of this computer it names.
// `key`: the documents portal knows them, and this is what to ask it with (PortalFiles); "" otherwise. `elsewhere`: it names things, and none
// is a file of this computer (a web address, a picture of a page).
// Our own format comes first. For text/uri-list Qt asks the portal by itself whenever the drag has a key, waits 10 ms, and gives the key in
// place of the list when the portal is slower (Qt 6.12, QWaylandMimeData::retrieveData_sys): the file was let go without a word (A4-48). So a
// drag with a key is never read by that name.
function read(event) {
    const formats = Array.from(event.formats ?? []);
    if (formats.indexOf(FILES_LIST) < 0 && formats.indexOf(PORTAL_KEY) >= 0) {
        const key = String(event.getDataAsString(PORTAL_KEY)).split("\0")[0].trim();
        return {paths: [], key: validKey(key) ? key : "", elsewhere: false};
    }
    const text = String(event.getDataAsString(formats.indexOf(FILES_LIST) >= 0 ? FILES_LIST : LIST));
    const paths = parseUriList(text);
    return {paths: paths, key: "", elsewhere: paths.length === 0 && text.split(/\r?\n/).some(l => /^[a-z][a-z0-9+.-]*:/i.test(l.trim()))};
}

// A key is another program's text that goes into an argument of busctl: the portal's own are 22 letters, digits, "-" and "_".
function validKey(key) {
    return /^[A-Za-z0-9_-]{1,128}$/.test(key);
}

// The command that asks the portal for the files of `key` (org.freedesktop.portal.FileTransfer), and the paths in its answer: absolute
// ones only, [] for anything else. "--": a key may start with a dash.
function portalCommand(key) {
    return ["timeout", "-k", "1", "4", "busctl", "--user", "--timeout=3", "--json=short", "--", "call", "org.freedesktop.portal.Documents",
        "/org/freedesktop/portal/documents", "org.freedesktop.portal.FileTransfer", "RetrieveFiles", "sa{sv}", key, "0"];
}
function portalPaths(text) {
    let said = null;
    try {
        said = JSON.parse(String(text));
    } catch (e) {
        return [];
    }
    const list = said && said.type === "as" && Array.isArray(said.data) && Array.isArray(said.data[0]) ? said.data[0] : [];
    return list.filter(p => typeof p === "string" && p.startsWith("/") && p.indexOf("\0") < 0);
}

// A drag rests where it is until it goes further than `slack` px from where it came to rest: a hand that holds a file still trembles.
function movedOn(from, x, y, slack) {
    return !from || Math.hypot(x - from.x, y - from.y) > slack;
}
