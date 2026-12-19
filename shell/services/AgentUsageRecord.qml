import QtQuick
import Quickshell.Io

// One agent-usage record file watched for AgentUsage.qml (docs/specs/menubar.md, "Agent Usage").
Item {
    id: root

    visible: false
    property string agentId: ""
    property string path: ""
    property string parsedKey: ""
    property string updatedAt: ""

    signal parsed(string agentId, string text)
    signal touched(string agentId, string updatedAt)

    function parse(content: string): void {
        const raw = String(content || "");
        // Every updater run stamps a new updatedAt: compare the rest so unchanged records do not rebuild the display.
        const key = raw.replace(/"updatedAt"\s*:\s*"[^"]*"/, "");
        const m = raw.match(/"updatedAt"\s*:\s*"([^"]*)"/);
        const stamp = m ? m[1] : "";
        if (key === root.parsedKey) {
            if (stamp !== root.updatedAt) {
                root.updatedAt = stamp;
                root.touched(root.agentId, stamp);
            }
            return;
        }
        root.parsedKey = key;
        root.updatedAt = stamp;
        root.parsed(root.agentId, raw);
    }

    function clear(): void {
        if (root.parsedKey === "")
            return;
        root.parsedKey = "";
        root.updatedAt = "";
        root.parsed(root.agentId, "");
    }

    function reload(): void {
        file.reload();
    }

    FileView {
        id: file
        path: root.path
        watchChanges: true
        printErrors: false
        onFileChanged: file.reload()
        onLoaded: root.parse(text())
        onLoadFailed: root.clear()
    }
}
