import QtQuick

// What the Terminal's QML reads of its backend (apps/terminal/src/terminalapp.h): settings held in memory, and sessions without a program.
QtObject {
    id: root

    property var appearance: ({
            dark: false,
            reduceMotion: true,
            increaseContrast: false,
            reduceTransparency: false,
            textScale: 1,
            density: "standard",
            controlsSide: "left",
            accentColor: "multicolor",
            accentHighlight: "automatic",
            shortcutStyle: "words",
            titlebarDoubleClick: "zoom",
            canMinimize: true
        })
    readonly property QtObject settings: QtObject {
        id: file

        property string problem: ""
        property string path: "/home/ana/.config/grassfield/terminal.json"
        property bool writable: true
        property var values: ({
                "text.family": "",
                "text.size": 0,
                "text.lineHeight": 0,
                "text.ligatures": true,
                "colors.light": "",
                "colors.dark": "",
                "cursor.shape": "block",
                "cursor.blinks": false,
                "history.lines": 10000,
                "history.bringBackText": false,
                "commands.notify": true,
                "bell.sound": false,
                "clipboard.readAsks": false,
                "close.asks": true,
                "dropDown.height": 50,
                "dropDown.hides": false,
                "shader.file": "",
                "keys": ({})
            })

        function set(name: string, value: var): bool {
            if (file.writable)
                file.values = Object.assign({}, file.values, {[name]: value});
            return file.writable;
        }
        function startAgain(): string {
            if (!file.writable)
                return "";
            file.problem = "";
            return file.path + ".corrupt-1";
        }
        function range(name: string): var {
            return {minimum: name === "text.size" ? 8 : name === "text.lineHeight" ? 1 : name === "dropDown.height" ? 20 : 0,
                maximum: name === "text.size" ? 40 : name === "text.lineHeight" ? 2 : name === "dropDown.height" ? 100 : 1000000};
        }
    }
    readonly property QtObject keys: QtObject {
        property var bindings: ({})
        property bool recording: false

        signal recorded(string keys)

        function shown(keys: string): string {
            return keys;
        }
    }
    readonly property QtObject shader: QtObject {
        property url url: ""
        property bool moves: false
        property string problem: ""
    }
    property var focusWindow: null
    property int processId: 4242
    property bool single: false
    property string fixedTitle: ""

    // Every session made, and what was asked of the backend.
    property var sessions: []
    property var log: []
    property var kept: []
    property string clipboard: "ls"
    // Whether text is one that has to be asked about.
    property bool pasteAsks: false
    property string opens: "opened"
    property bool ending: false
    property Component sessionComponent: Component {
        FakeTerminalSession {}
    }

    signal paneAsked(var session)
    signal failed(string message)

    function note(what: string): void {
        root.log = root.log.concat(what);
    }
    function newSession(directory: string, launched: bool, text: string): var {
        const session = root.sessionComponent.createObject(root, {directory: directory || "/home/ana", text: text});
        root.sessions = root.sessions.concat(session);
        return session;
    }
    function endSession(session: var): void {
        root.note("end " + root.sessions.indexOf(session));
    }
    function shownPath(directory: string): string {
        return directory.replace("/home/ana", "~");
    }
    function localPath(url: url): string {
        return String(url).replace("file://", "");
    }
    function isDark(file: string, otherwise: bool): bool {
        return file.endsWith("Dusk") || (file === "" && otherwise);
    }
    function setColors(own: var, file: string): var {
        return own;
    }
    function themes(): var {
        return [{name: "Dawn", file: "/themes/Dawn"}, {name: "Dusk", file: "/themes/Dusk"}];
    }
    function isTheme(file: string): bool {
        return file.startsWith("/themes/");
    }
    function fixedFamilies(): var {
        return ["Alpha Mono", "Beta Mono"];
    }
    function followLink(address: string): string {
        root.note("open " + address);
        return root.opens;
    }
    function linkText(address: string): string {
        return address;
    }
    function copyText(text: string): void {
        root.note("copy " + text);
    }
    function copy(session: var, styled: bool): void {
        root.note(styled ? "copy with colours" : "copy the selection");
    }
    function askJose(session: var): void {
        root.note("ask José");
    }
    function canPaste(): bool {
        return root.clipboard !== "";
    }
    function clipboardText(session: var): string {
        return root.clipboard;
    }
    function quoted(urls: var, session: var): string {
        return urls.map(u => "'" + root.localPath(u) + "'").join(" ");
    }
    function dropFiles(urls: var, session: var, pane: var): void {
        pane.dropRead(root.quoted(urls, session));
    }
    function paste(session: var, text: string, sure: bool): string {
        if (root.pasteAsks && !sure)
            return "asks";
        root.note("paste " + text);
        return "sent";
    }
    function printText(session: var): bool {
        root.note("print");
        return true;
    }
    function savedWindows(): var {
        return root.kept;
    }
    function saveWindows(list: var): void {
        root.kept = list;
    }
    function heldText(session: var): string {
        return session.text;
    }
    function sessionEnding(): bool {
        return root.ending;
    }
}
