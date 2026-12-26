.pragma library

// Files' Share menu (ADR-0045 OC-13, ADR-0093, docs/specs/files.md FP-20): which selection can be sent, to a device paired with
// this computer (Grassfield Connect) or with LocalSend, and the argument vector of the latter, pure for the tests
// (tests/unit/tst_filesshare.qml). The sends themselves are FilesApp's (C++): sendToDevice asks Connect, and sendWithLocalSend
// runs nothing but this vector and checks it again: the same program and options, then paths that are absolute and exist on
// this computer.
//
// The invocation is Omarchy's own (bin/omarchy-menu-share of Omarchy v4.0.6, the Omarchy menu's Share > File and Folder):
// `systemd-run --user --quiet --collect localsend --headless send <paths...>`: LocalSend in a transient unit of the user's
// service manager (detached from Files, collected when it ends), opened on its send page with the items. Each path is one
// argument; no shell ever reads them. LocalSend's command line takes no `--` (Omarchy passes the paths directly, so does
// Files): a path that could be read as an option is impossible here, every path being absolute (it starts with "/").

const LOCALSEND_ARGV = ["systemd-run", "--user", "--quiet", "--collect", "localsend", "--headless", "send"];

// The local path of a file URL ("file:///home/u/a%20b.txt" -> "/home/u/a b.txt"); "" for anything else: another scheme
// (trash:/, smb:/, sftp:/, the Applications location grassfield-apps:/, a search's own URL), a file URL naming a host
// (file://server/share), a query or a fragment, a malformed escape, a NUL. Files' URLs are QUrl's (PrettyDecoded: "%",
// "#" and "?" of a name are escaped), so decoding the path gives the name back.
function localPath(url) {
    const s = String(url);
    if (!s.startsWith("file:///"))
        return "";
    const encoded = s.substring("file://".length);
    if (encoded.indexOf("?") >= 0 || encoded.indexOf("#") >= 0)
        return "";
    let path = "";
    try {
        path = decodeURIComponent(encoded);
    } catch (e) {
        return "";
    }
    if (path.indexOf("\u0000") >= 0 || !path.startsWith("/"))
        return "";
    // A folder's URL may end with "/" (the root aside): LocalSend gets the folder's own path.
    return path.length > 1 ? path.replace(/\/+$/, "") : path;
}

// The selection can be sent: at least one item, every one a local file or folder (localPath), outside the Trash and the
// Applications location (their items are not files of a folder: trash:/ and grassfield-apps:/ URLs, refused by localPath
// too; `where` says it for a model whose URLs could still look local). A network place (smb:, sftp:, ...) is refused.
function canSend(urls, where) {
    const list = urls || [];
    if (list.length === 0)
        return false;
    if (where && (where.isTrash === true || where.isApplications === true))
        return false;
    for (let i = 0; i < list.length; i++) {
        if (localPath(list[i]) === "")
            return false;
    }
    return true;
}

// The local paths of `urls`, each once, in their order (a selection never holds one twice); null when one of them is not a local
// item (canSend).
function localPaths(urls) {
    if (!canSend(urls, null))
        return null;
    const paths = [];
    for (let i = 0; i < urls.length; i++) {
        const p = localPath(urls[i]);
        if (paths.indexOf(p) < 0)
            paths.push(p);
    }
    return paths;
}

// The argument vector that sends `urls` with LocalSend, or null when one of them is not a local item.
function sendArgv(urls) {
    const paths = localPaths(urls);
    return paths === null ? null : LOCALSEND_ARGV.concat(paths);
}

const DEVICE = "device:";

// The Share menu (the toolbar's Share button, and the item menu's Share…): the paired devices in reach first (`devices`,
// FilesApp.connectDevices: one click sends), then LocalSend, for any other. LocalSend is shown only when it is installed
// (`installed`, FilesApp.localSendAvailable at the time the menu is built). Everything is enabled only for a selection canSend
// takes, and never in a development session (`dev`): it would reach the owner's own devices, and `systemd-run --user` would
// start LocalSend in the user's service manager, on the owner's real desktop (security review of OC-13, LOW 2). The items
// stay shown, dimmed, so the nested session still shows the menu as it is; FilesApp refuses the sends too. Empty when there
// is nothing to share with. `texts`: {device: "Send to “%1”", localSend: "Send with LocalSend…"}.
function menuItems(devices, installed, sendable, texts, dev) {
    const enabled = sendable === true && dev !== true;
    const items = (devices || []).map(d => ({id: DEVICE + d.id, text: texts.device, name: d.name, enabled: enabled}));
    if (installed)
        items.push({id: "localsend", text: texts.localSend, enabled: enabled});
    return items;
}

// The device of a Share menu's item, "" for any other item.
function deviceOf(id) {
    return String(id).startsWith(DEVICE) ? String(id).substring(DEVICE.length) : "";
}

// Whether a send may run: a selection canSend takes, outside a development session.
function maySend(urls, where, dev) {
    return dev !== true && canSend(urls, where);
}
