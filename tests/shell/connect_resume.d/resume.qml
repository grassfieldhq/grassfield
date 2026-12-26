pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import qs.overlay
import qs.services

// The shell's side of tests/shell/connect_resume.sh: every 100 ms it writes what the shell sees and shows ("SEEN {json}"), and does
// what run.py asks of it through the file named by CONNECT_FAKE ("do": one JSON array a line).
ShellRoot {
    id: root

    property int done: 0
    property string seen: ""
    // The stage of the staged shell (run.py puts it in qs.services).
    readonly property var stage: ResumeStage

    Window {
        id: win

        visible: true
        width: 1366
        height: 768

        Loader {
            id: panel
            anchors.centerIn: parent
            active: Popups.kind === "resume"
            sourceComponent: ResumePanel {}
            onLoaded: (item as Item).forceActiveFocus()
        }

        TestCase {
            id: input

            name: "input"
            when: false
        }
    }

    function each(item: var, out: var): var {
        for (const c of item ? item.children : []) {
            if (!c.visible)
                continue;
            out.push(c);
            root.each(c, out);
        }
        return out;
    }
    // [name, second line, can be ticked, ticked] of each row; [name] of a heading.
    function rows(): var {
        return root.each(panel.item, []).filter(i => i.note !== undefined && i.heading !== undefined).map(i => i.heading ? [i.name] : [i.name, i.note, i.opens, i.ticked]);
    }
    // The sheet's buttons, [text, x]: side by side.
    function buttons(): var {
        return root.each(panel.item, []).filter(i => i.sheet === true && i.text !== undefined).map(i => [i.text, i.x]);
    }
    function reason(): string {
        const text = root.each(panel.item, []).find(i => i.objectName === "reason");
        return text ? text.text : "";
    }
    function find(title: string): var {
        return root.stage.toplevels.values.find(t => t.title === title) || null;
    }

    function act(what: var): void {
        switch (what[0]) {
        case "start":
            SessionResume.start(what[1]);
            break;
        case "key":
            input.keyClick(what[1]);
            break;
        case "click": {
            const row = root.each(panel.item, []).find(i => i.note !== undefined && i.name === what[1]);
            input.mouseClick(row, row.width / 2, row.height / 2);
            break;
        }
        case "window":
            root.stage.open(what[1], what[2], what[3] || 0);
            break;
        case "name":
            Desktops.rename({id: what[1], number: what[1], split: false, appIds: []}, what[2]);
            break;
        case "continue":
            SessionResume.continueOn(what[1], root.find(what[2]));
            break;
        case "lock":
            SessionState.locked = what[1];
            break;
        case "shot":
            win.contentItem.grabToImage(result => result.saveToFile(what[1]));
            break;
        case "quit":
            Qt.quit();
        }
    }

    Process {
        id: reader
        command: ["cat", Quickshell.env("CONNECT_FAKE") + "/do"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l !== "");
                while (root.done < lines.length)
                    root.act(JSON.parse(lines[root.done++]));
            }
        }
    }

    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            reader.running = true;
            const now = JSON.stringify({
                devices: Connect.devices.length,
                open: Popups.kind,
                phase: SessionResume.phase,
                chosen: SessionResume.chosen,
                rows: root.rows(),
                reason: root.reason(),
                buttons: root.buttons(),
                started: root.stage.started,
                moved: root.stage.moved,
                names: Settings.desktopNames,
                targets: root.stage.toplevels.values.map(t => [t.title, SessionResume.targetsFor(t).map(d => d.name)])
            });
            if (now === root.seen)
                return;
            root.seen = now;
            console.log("SEEN " + now);
        }
    }
}
