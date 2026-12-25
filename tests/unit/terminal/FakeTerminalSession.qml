import QtQuick

// What the Terminal's QML reads of a session (apps/terminal/src/session.h), with no program behind it: what it is told to do is noted
// in `log`.
QtObject {
    id: root

    property string title: "bash"
    property string directory: ""
    property string command: ""
    property bool marked: true
    property int progressState: 0
    property int progress: -1
    property bool running: true
    property bool startFailed: false
    property string endText: ""
    property bool lingers: false
    property int bells: 0
    property bool seen: false
    property int textSteps: 0
    property int matchCount: 0
    property int matchIndex: 0
    property bool searching: false
    property bool hasSelection: false

    // The program that would be lost with the pane, "" for a shell at its prompt.
    property string program: ""
    property string text: ""
    property var log: []

    signal finished(int exitCode)
    signal clipboardReadAsked

    function note(what: string): void {
        root.log = root.log.concat(what);
    }
    function currentDirectory(): string {
        return root.directory;
    }
    function busyProgram(): string {
        return root.program;
    }
    function find(words: string): void {
        root.note("find " + words);
        root.matchCount = words === "" ? 0 : 3;
        root.matchIndex = 0;
    }
    function findNext(older: bool): void {
        root.matchIndex = (root.matchIndex + (older ? 1 : root.matchCount - 1)) % root.matchCount;
    }
    function selectAll(): void {
        root.note("select-all");
    }
    function selectOutput(): void {
        root.note("select-output");
    }
    function clear(): void {
        root.note("clear");
    }
    function restart(): void {
        root.note("restart");
    }
    function answerClipboardRead(text: string): void {
        root.note("clipboard " + text);
    }
}
