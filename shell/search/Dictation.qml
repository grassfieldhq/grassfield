import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "Dictation.js" as Logic

// Whether the dictation tool is typing into Search (Dictation.js). It reads the small state file Voxtype keeps for bars and the like
// ($XDG_RUNTIME_DIR/voxtype/state), only while `active`; without the file nothing changes. It starts, stops and changes nothing.
Scope {
    id: root

    property bool active: false
    property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") ?? ""

    property var state: ({writing: false, endedAt: 0})

    function holdsReturn(): bool {
        return Logic.holdsReturn(state, Date.now(), Tokens.searchDictationRestMs);
    }

    onActiveChanged: if (!active)
        state = {writing: false, endedAt: 0}

    FileView {
        id: file
        path: root.active && root.runtimeDir !== "" ? root.runtimeDir + "/voxtype/state" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: if (root.active)
            root.state = Logic.next(root.state, text(), Date.now())
        onLoadFailed: root.state = Logic.next(root.state, "stopped", Date.now())
    }
}
