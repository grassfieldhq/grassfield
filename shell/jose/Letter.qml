pragma Singleton
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui

// The messages José prepares (ADR-0127 D-8; docs/specs/jose.md section 11): to whom, their words, and what became of them. In memory alone, with the conversation. The button Send of a card (Card.qml) is
// the one thing that calls send(): a message leaves for somebody else, so neither Return, nor a voice, nor a model, nor a list of steps does (tests/shell/jose_letter.sh looks for it).
Singleton {
    id: root

    // {<number>: {to: {name, number, device, phone}, text, phase, since, met, left}}. `phase`: "draft", "sending", "sent" (the phone took it), "given" (it is on its way to the phone, which has said nothing
    // yet), "dropped", "unknown", "invalid" or "failed"; `since`: when it took it, and a press that was on its way by then is not for it. `met`: its card had the keyboard once. `left`: its conversation is over.
    property var all: ({})
    property int count: 0
    // When what is under the pointer changed last: the panel opened, its conversation moved (JosePanel.qml).
    property double movedAt: 0

    // What became of one that was sent: `gone` when it left.
    signal ended(id: int, gone: bool)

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

    function moved(): void {
        root.movedAt = Date.now();
    }
    // A press that was on its way to something else.
    function early(since: double): bool {
        const age = Date.now() - Math.max(since, root.movedAt);
        return age >= 0 && age < Tokens.panelAlertArmMs;
    }

    function send(id: int): void {
        const it = root.all[id];
        if (!root.open(id) || it.text.trim() === "" || root.early(it.since) || SessionState.refuses("jose message") || SessionState.refusesUnderSheet("jose message"))
            return;
        root.change(id, {phase: "sending"});
        Connect.write(it.to.device, it.to.number, it.text.trim(), error => {
            root.change(id, {phase: error === "" ? "sent" : ["given", "unknown", "invalid"].includes(error) ? error : "failed", since: Date.now()});
            root.ended(id, error === "" || error === "given");
            if (root.all[id]?.left)
                root.forgetOne(id);
        });
    }

    // What became of it, in words; "" for one that waits for the person.
    function told(id: int): string {
        const it = root.all[id], phone = it?.to.phone ?? "";
        switch (it?.phase) {
        case "sending":
            return qsTr("Sending…");
        case "sent":
            return qsTr("Handed to “%1”, which sends it.").arg(phone);
        case "given":
            return qsTr("On its way to “%1”. Messages shows it once the phone has sent it.").arg(phone);
        case "dropped":
            return qsTr("Nothing was sent.");
        case "unknown":
            return qsTr("“%1” is not connected any more. Nothing was sent.").arg(phone);
        case "invalid":
            return qsTr("“%1” cannot send this.").arg(phone);
        case "failed":
            return qsTr("“%1” did not say that it took it. Look in Messages before you send it again.").arg(phone);
        default:
            return "";
        }
    }

    // Not sent, and not kept.
    function drop(id: int): void {
        if (root.open(id))
            root.change(id, {phase: "dropped", text: ""});
    }

    // With the conversation. What is on its way goes on, and is forgotten once it is known.
    function forget(): void {
        const going = {};
        for (const id in root.all) {
            if (root.all[id].phase === "sending")
                going[id] = Object.assign({}, root.all[id], {left: true});
        }
        root.all = going;
    }
    function forgetOne(id: int): void {
        const rest = Object.assign({}, root.all);
        delete rest[id];
        root.all = rest;
    }
}
