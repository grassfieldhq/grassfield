pragma Singleton
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui

// The messages José prepares (ADR-0127 D-8; docs/specs/jose.md section 11): to whom, their words, and what became of them. In memory alone, with the conversation. The button Send of a card (Card.qml) is
// the one thing that calls send(): a message leaves for somebody else, so neither Return, nor a voice, nor a model, nor a list of steps does (tests/shell/jose_letter.sh looks for it).
Singleton {
    id: root

    // {<number>: {to: {name, number, device, phone}, text, phase, since}}. `phase`: "draft", "sending", "sent", "dropped", "unknown", "invalid" or "failed"; `since`: when it took it, and a press that was
    // on its way by then is not for it.
    property var all: ({})
    property int count: 0

    // It can still be changed, and sent.
    function open(id: int): bool {
        return ["draft", "unknown", "invalid", "failed"].includes(root.all[id]?.phase);
    }

    function write(to: var, text: string): int {
        root.count++;
        root.all = Object.assign({}, root.all, {[root.count]: {to: to, text: text, phase: "draft", since: Date.now()}});
        return root.count;
    }

    function change(id: int, what: var): void {
        if (root.all[id])
            root.all = Object.assign({}, root.all, {[id]: Object.assign({}, root.all[id], what)});
    }

    function send(id: int): void {
        const it = root.all[id];
        if (!root.open(id) || it.text.trim() === "" || Date.now() - it.since < Tokens.panelAlertArmMs || SessionState.refuses("jose message"))
            return;
        root.change(id, {phase: "sending"});
        Connect.write(it.to.device, it.to.number, it.text.trim(), error => root.change(id, {phase: error === "" ? "sent" : ["unknown", "invalid"].includes(error) ? error : "failed", since: Date.now()}));
    }

    // Not sent, and not kept.
    function drop(id: int): void {
        if (root.open(id))
            root.change(id, {phase: "dropped", text: ""});
    }

    // With the conversation. What is on its way goes on.
    function forget(): void {
        root.all = {};
    }
}
