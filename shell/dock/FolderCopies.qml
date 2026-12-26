pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import "Stacks.js" as Stacks

// The copies into the Dock's folders (files dropped on a folder tile; docs/specs/dock.md requirement 27, S1-03): one helper a drop
// (copy-into.py), which never replaces nor skips a file and says how far it is. The folder's tile shows it on its progress line; an
// item that could not be copied is said (Failures), never silent. In a scope of its own, so that a restart of the shell does not cut
// a copy in the middle.
QtObject {
    id: root

    // Folder path -> how far its copies are, 0..1 (absent: none under way). Reassigned on every change.
    property var progress: ({})

    // Copies `paths` into `folder`; returns how many it took.
    function copy(folder: string, paths: var): int {
        const sources = Stacks.copySources(folder, paths);
        if (sources.length === 0)
            return 0;
        const argv = ["python3", "-I", Quickshell.shellPath("dock/copy-into.py"), folder].concat(sources);
        job.createObject(root, {folder: folder, command: Apps.helperScoped(argv, "Copy into " + folder), running: true});
        root.refresh();
        return sources.length;
    }

    property var jobs: []
    function refresh(): void {
        const sums = {};
        for (const j of root.jobs) {
            const s = sums[j.folder] ?? (sums[j.folder] = {sum: 0, n: 0});
            s.sum += j.at;
            s.n++;
        }
        const next = {};
        for (const f of Object.keys(sums))
            next[f] = sums[f].sum / sums[f].n;
        root.progress = next;
    }

    readonly property Component job: Component {
        Process {
            id: run

            required property string folder
            property real at: 0
            property bool answered: false

            stdout: SplitParser {
                onRead: line => {
                    const said = Stacks.copyLine(line);
                    if (!said)
                        return;
                    if (said.progress !== undefined) {
                        run.at = said.progress;
                        root.refresh();
                        return;
                    }
                    run.answered = true;
                    if (said.failed.length > 0)
                        Failures.report("dockCopy", said.failed.length === 1 ? said.failed[0] : "", said.failed.length + " item(s) into " + run.folder + ": " + said.why);
                }
            }
            Component.onCompleted: root.jobs = root.jobs.concat([run])
            onRunningChanged: {
                if (running)
                    return;
                // Its last line may still be on the way.
                Qt.callLater(run.end);
            }
            function end(): void {
                if (!run.answered)
                    Failures.report("dockCopy", "", "the copy into " + run.folder + " ended without an answer");
                root.jobs = root.jobs.filter(j => j !== run);
                root.refresh();
                run.destroy();
            }
        }
    }
}
