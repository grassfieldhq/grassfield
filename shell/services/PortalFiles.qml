pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/drag/DraggedFiles.js" as Dragged

// The files another app's drag names through the documents portal (lib/drag/DragReader.qml), asked for without holding the shell: Qt's own reading holds
// the thread for 10 ms, then gives the portal's key in place of the files. One short program a question (busctl), ended after 4 s at the latest.
Singleton {
    id: root

    property int asked: 0

    // `done(paths)` once, later: [] when the portal does not answer, or knows nothing of this key.
    function ask(key: string, done: var): void {
        if (root.asked >= 8) {
            Qt.callLater(() => done([]));
            return;
        }
        root.asked++;
        question.createObject(root, {command: Dragged.portalCommand(key), done: done, running: true});
    }

    readonly property Component question: Component {
        Process {
            id: run

            required property var done
            property var paths: []

            stdout: StdioCollector {
                onStreamFinished: run.paths = Dragged.portalPaths(text)
            }
            onRunningChanged: {
                // Its output may still be on the way.
                if (!running)
                    Qt.callLater(run.end);
            }
            function end(): void {
                root.asked--;
                if (run.paths.length === 0)
                    console.warn("grassfield-shell: the documents portal named no file for a drag");
                run.done(run.paths);
                run.destroy();
            }
        }
    }
}
