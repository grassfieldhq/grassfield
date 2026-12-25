pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.store

// The shell keeps a copy of the last settings file it could use (SettingsStore.keepLast; audit 2, A1-19), which Settings offers to go
// back to when the file is damaged. The real store, on a folder of its own: a good file is kept, as it is written, for the person only;
// a damaged file and an empty one never take its place; a later good file does. Offscreen (scripts/dev/test.sh:
// `qs -p tests/shell/settings_keep`). Prints "settings-keep: PASS" or what is wrong.
ShellRoot {
    id: root

    readonly property string base: (Quickshell.env("GRASSFIELD_TEST_TMP") || "/tmp") + "/gf-keep-" + Date.now() + "-" + Math.floor(Math.random() * 1e6)
    readonly property string first: '{"version": 1, "dock": {"size": 64}}\n'
    readonly property string second: '{"version": 1, "dock": {"size": 72}, "note": "é"}\n'
    property var store: null
    property int step: 0

    // What to write in the settings file, then what the kept copy must hold (each step has 1.5 s: ten times the store's own delay).
    readonly property var steps: [
        {write: root.first, kept: root.first},
        {write: '{"version": 1, "dock": {', kept: root.first},
        {write: '{"version": 2, "dock": {"size": 90}}', kept: root.first},
        {write: "", kept: root.first},
        {write: root.second, kept: root.second}
    ]

    function finish(problem: string): void {
        console.log(problem === "" ? "settings-keep: PASS" : "settings-keep: FAIL " + problem);
        cleanup.running = true;
    }

    function next(): void {
        writer.command = ["sh", "-c", 'mkdir -p "$1/config" && printf %s "$2" > "$1/config/t" && mv -f "$1/config/t" "$1/config/grassfield.json"', "sh", root.base, root.steps[root.step].write];
        writer.running = true;
    }

    Component {
        id: comp
        SettingsStore {
            configDir: root.base + "/config"
            keepDir: root.base + "/state"
            keepDelay: 150
            pollInterval: 200
        }
    }

    Process {
        id: writer
        onExited: {
            if (root.store === null)
                root.store = comp.createObject(root);
            settle.restart();
        }
    }

    Timer {
        id: settle
        interval: 1500
        onTriggered: reader.running = true
    }

    Process {
        id: reader
        command: ["sh", "-c", 'stat -c %a "$1/state/settings-last.json" && cat "$1/state/settings-last.json" && ls -A "$1/state" | wc -l', "sh", root.base]
        stdout: StdioCollector {
            onStreamFinished: {
                const wanted = "600\n" + root.steps[root.step].kept + "1\n";
                if (text !== wanted) {
                    root.finish("step " + root.step + ": kept " + JSON.stringify(text) + ", wanted " + JSON.stringify(wanted));
                } else if (++root.step === root.steps.length) {
                    root.finish("");
                } else {
                    root.next();
                }
            }
        }
    }

    Process {
        id: cleanup
        command: ["rm", "-rf", "--", root.base]
        onExited: Qt.quit()
    }

    Component.onCompleted: root.next()
}
