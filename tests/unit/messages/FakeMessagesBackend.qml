import QtQuick

// The properties and calls of apps/messages/src/messagesapp.h, recorded.
QtObject {
    id: root

    property bool dark: false
    property bool reduceMotion: false
    property bool increaseContrast: false
    property real textScale: 1
    property string density: "comfort"
    property string controlsSide: "left"
    property string titlebarDoubleClick: "zoom"
    property bool canMinimize: true
    property string accentColor: "multicolor"
    property string accentHighlight: "automatic"
    property string shortcutStyle: "pc"

    property string state: "ready"
    property var phones: [{id: "p1", name: "Pixel 9", reachable: true}]
    property string phone: "p1"
    property string phoneName: "Pixel 9"
    property bool bluetooth: false
    property bool answers: true
    property string query: ""
    property string thread: ""
    property string title: ""
    property bool more: false
    property bool composing: false
    property string fetching: ""
    property var people: [{name: "Ana", number: "+33 6 12"}, {name: "Anatole", number: "+33 7 34"}]
    property var known: ({})
    property var calls: []

    signal failed(string message)

    property RowsModel threads: RowsModel {}
    property RowsModel messages: RowsModel {}

    function called(what: string): void {
        root.calls = root.calls.concat([what]);
    }
    function openThread(id: string): void {
        root.called("open " + id);
        root.composing = false;
        root.thread = id;
        root.title = root.threads.at(root.threads.indexOf(id)).title ?? "";
    }
    function compose(): void {
        root.called("compose");
        root.thread = "";
        root.messages.clear();
        root.composing = true;
    }
    // The conversation of the new message that was sent: the backend goes there by itself.
    function found(id: string): void {
        root.thread = id;
        root.composing = false;
    }
    // Another phone (the backend's own, a second launch with --phone): its conversations are others.
    function turnTo(id: string): void {
        root.thread = "";
        root.composing = false;
        root.phone = id;
    }
    function older(): void {
        root.called("older");
    }
    function answer(text: string): void {
        root.called("answer " + text);
    }
    function writeTo(to: string, text: string): bool {
        root.called("write " + to + " " + text);
        return root.numberOf(to) !== "";
    }
    function threadWith(number: string): string {
        return root.known[number] ?? "";
    }
    function numberOf(typed: string): string {
        return /[0-9]{2}/.test(typed) ? typed : "";
    }
    function suggestions(query: string): var {
        return query === "" ? [] : root.people.filter(p => p.name.toLowerCase().includes(query.toLowerCase()));
    }
    function again(pending: int): void {
        root.called("again " + pending);
    }
    function discard(pending: int): void {
        root.called("discard " + pending);
    }
    function openPart(part: string, file: string): void {
        root.called("part " + part + " " + file);
    }
    function allow(): void {
        root.called("allow");
    }
    function openConnectSettings(): void {
        root.called("settings");
    }
    function copy(text: string): void {
        root.called("copy " + text);
    }
}
