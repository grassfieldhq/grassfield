pragma Singleton
pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import QtQuick
import Quickshell
import Quickshell.Io
import "Kept.js" as Logic

// What the person told José to keep (ADR-0127 D-5; docs/specs/jose.md section 12): sentences in their own words, in $stateDir/jose-kept.json (0600, written by this process: what it says is on no
// command line). Nothing comes here by itself: no conversation, no model, no app adds a line. Settings > José shows all of it and takes any of it away.
Singleton {
    id: root

    property var items: []
    property bool loaded: false
    readonly property string path: Mode.stateDir + "/jose-kept.json"
    readonly property string aside: root.path + ".bak"
    readonly property bool full: root.items.length >= Logic.MAX_ITEMS

    function secret(text: string): bool {
        return Logic.secret(text);
    }
    function holding(text: string): var {
        return Logic.holding(root.items, text);
    }
    function along(question: string): var {
        return Logic.along(root.items, question);
    }

    // The new item, null when it could not be kept.
    function add(text: string): var {
        const next = root.loaded ? Logic.added(root.items, text, Date.now()) : null;
        if (next === null)
            return null;
        root.keep(next);
        return next[0];
    }
    function remove(ids: var): void {
        const next = root.items.filter(i => !ids.includes(i.id));
        if (next.length !== root.items.length) {
            root.forgotAt = Date.now();
            root.keep(next);
        }
        // Nothing is kept any more: nor is a file that could not be read, set aside by `restored`.
        if (root.loaded && next.length === 0)
            Quickshell.execDetached(["rm", "-f", "--", root.aside]);
    }
    // When something was taken away last: what was answered with it goes with no later question (Jose.js `carried`).
    property double forgotAt: 0
    // What was taken away comes back (Undo), at its place.
    function restore(items: var): void {
        const back = items.filter(i => !root.items.some(k => k.id === i.id || Logic.fold(k.text) === Logic.fold(i.text)));
        root.keep(root.items.concat(back).sort((a, b) => b.at - a.at || b.id - a.id).slice(0, Logic.MAX_ITEMS));
    }

    function keep(next: var): void {
        if (!root.loaded)
            return;
        root.items = next;
        file.write(Logic.serialize(next));
    }

    // The file is the person's alone before its first write: an atomic write keeps the mode of the file it replaces.
    Process {
        running: true
        command: ["sh", "-c", "umask 077; mkdir -p -m 700 \"$1\"; [ -e \"$2\" ] || install -m 600 /dev/null \"$2\"; chmod 600 \"$2\"", "sh", Mode.stateDir, root.path]
        onRunningChanged: {
            if (!running)
                file.path = root.path;
        }
    }

    function restored(text: string): void {
        if (root.loaded)
            return;
        const read = Logic.parse(text);
        if (!read.ok) {
            console.warn("jose: " + root.path + " is not what she kept; set aside as jose-kept.json.bak");
            Quickshell.execDetached(["cp", "-p", root.path, root.aside]);
        }
        root.items = read.items;
        root.loaded = true;
    }

    StateFile {
        id: file
        onLoaded: root.restored(file.text())
        onLoadFailed: root.restored("")
    }
}
