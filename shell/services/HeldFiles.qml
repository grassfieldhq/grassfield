pragma Singleton
import qs.platform
import qs.services
import QtQuick
import Quickshell

// The files dropped on the menu bar (ADR-0074 amendment 3, docs/specs/menubar.md): their places are kept in memory, for as long as the
// person carries them. Nothing is copied, moved or written, and the shell's end forgets them. They go to a phone (Grassfield Connect), are
// taken back by a drag, or are put down.
Singleton {
    id: root

    property var paths: []
    readonly property int most: 64
    // Their entry in the menu bar ("" when nothing is held).
    property string entry: ""
    // The device they can go to now: the first one there that takes files.
    readonly property var device: Connect.devices.find(d => d.reachable && Connect.can(d.id, "files")) ?? null
    // Why they did not leave, "" when nothing went wrong.
    property string trouble: ""
    property bool sending: false
    // The person drags them out of the menu bar (HeldFilesRow): the bar takes nothing meanwhile, and what they are dragged from stays.
    property bool dragging: false

    function withThese(paths: var): var {
        return root.paths.concat(paths.filter(p => root.paths.indexOf(p) < 0));
    }
    // Why these files cannot be held, "" when they can.
    function refusal(paths: var): string {
        if (paths.length === 0)
            return qsTr("Only Files on This Computer");
        return root.withThese(paths).length > root.most ? qsTr("%1 Files at Most").arg(root.most) : "";
    }
    // Adds these files; false when they cannot be.
    function hold(paths: var): bool {
        if (root.refusal(paths) !== "")
            return false;
        root.trouble = "";
        root.paths = root.withThese(paths);
        root.show();
        return true;
    }
    function release(): void {
        root.paths = [];
        root.trouble = "";
        root.show();
    }
    function send(): void {
        const to = root.device;
        if (to === null || root.sending)
            return;
        const sent = root.paths;
        root.sending = true;
        root.trouble = "";
        root.show();
        Connect.sendFiles(to.id, sent, error => {
            root.sending = false;
            if (error !== "") {
                root.trouble = error === "invalid" ? qsTr("One of them is not there any more.") : qsTr("“%1” did not take them.").arg(to.name);
                root.show();
            } else if (root.paths === sent) {
                root.release();
            }
        });
    }

    function show(): void {
        if (root.paths.length === 0) {
            if (root.entry !== "")
                MenuBridge.endOwn(root.entry);
            root.entry = "";
            return;
        }
        const words = {
            kind: "files",
            title: qsTr("%n items kept", "", root.paths.length),
            subtitle: root.sending ? qsTr("Sending…") : root.trouble,
            text: String(root.paths.length),
            actions: (root.device !== null && !root.sending ? [{id: "send", label: qsTr("Send to %1", "a phone or a computer").arg(root.device.name)}] : []).concat([{id: "release", label: qsTr("Put Down")}])
        };
        if (root.entry !== "")
            MenuBridge.changeOwn(root.entry, words);
        else
            root.entry = MenuBridge.showOwn(words, action => action === "send" ? root.send() : root.release());
    }
    onDeviceChanged: {
        if (root.entry !== "")
            root.show();
    }
}
