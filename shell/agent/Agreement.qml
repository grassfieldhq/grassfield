pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import qs.lib
import qs.platform
import qs.search
import qs.services
import "../search/Steps.js" as StepsJs
import "Tools.js" as Tools

// The person's agreement to what an agent asks (ADR-0094 D-5, docs/specs/act.md section 3): the shell shows its own request
// (shell/overlay/AgentRequestPanel.qml, popup kind "agentRequest"), one at a time, before the first change; only what the person answers
// there gives an agreement, for once or until the channel ends. No IPC function does, but a dev session's hook. While an agreement lasts, In
// Progress shows it with Stop. A change goes through Steps.apply, as the rows of Search.
// The texts name their context. Under Quickshell, qsTr in a function takes the context of the first caller whose file has a file:// address:
// here a key on a Grassfield.Ui Button, whose file has no text of its own, and the answer then came in English in a French session.
Singleton {
    id: root

    // What waits for the person: {channel, asked, step (null for the list of windows), title}, or null.
    property var current: null
    readonly property string kind: "agentRequest"
    // No answer in this time is a refusal; a program refused is refused again without a request for as long.
    property int waitMs: 30000

    // What a call of `channel` gives: an object (the answer), a word (a refusal), or null (the person is asked; `channel` is answered later).
    function ask(channel: var, asked: var): var {
        const tool = Tools.find(asked.tool);
        let step = null;
        let title = qsTranslate("Agreement", "See the List of Open Windows");
        if (asked.tool !== "list_windows") {
            const address = tool.window ? channel.handles[asked.args.window] ?? "" : "";
            if (tool.window && (address === "" || Steps.windows.toplevelByAddress(address) === null))
                return "window";
            step = Tools.step(asked.tool, asked.args, address, Steps.state({
                action: "volume"
            }));
            if (!Steps.available(step.action))
                return "unavailable";
            if (tool.states && StepsJs.holds(step, Steps.state(step)))
                return {done: true, changed: false};
            const app = tool.window ? Steps.appOf(Steps.windows.toplevelByAddress(address)) : "";
            title = root.describe(app !== "" && step.action !== "arrange" ? {action: step.action, value: step.value, app: app} : step);
        }
        if (channel.agreed)
            return root.run(channel, asked, step);
        if (Date.now() < channel.refusedUntil)
            return "declined";
        // Never in the place of what the person has open.
        if (root.current !== null || Popups.kind !== "")
            return "later";
        root.current = {channel: channel, asked: asked, step: step, title: title};
        Popups.openCentered(root.kind, {}, "");
        if (Popups.kind !== root.kind) {
            root.current = null;
            return "later";
        }
        wait.restart();
        return null;
    }

    // The person's answer: "no", "once" or "session" (until the channel ends).
    function answer(what: string): void {
        const c = root.current;
        if (c === null)
            return;
        root.finish();
        if (what !== "once" && what !== "session") {
            root.refuse(c, "declined");
            return;
        }
        if (what === "session") {
            c.channel.agreed = true;
            root.publish(c.channel);
        }
        c.channel.answerLater(c.asked, root.run(c.channel, c.asked, c.step));
    }

    function refuse(c: var, why: string): void {
        c.channel.refusedUntil = Date.now() + root.waitMs;
        root.log(c.channel, c.asked, why);
        c.channel.answerLater(c.asked, why);
    }

    // The request leaves the screen.
    function finish(): void {
        root.current = null;
        wait.stop();
        if (Popups.kind === root.kind)
            Popups.close();
    }

    // `channel` ended: its request goes, and its agreement.
    function ended(channel: var): void {
        if (root.current !== null && root.current.channel === channel)
            root.finish();
        root.withdraw(channel);
    }

    // The program gives its request up: it goes, and is not answered.
    function cancelled(channel: var, n: int): void {
        if (root.current !== null && root.current.channel === channel && root.current.asked.n === n)
            root.finish();
    }

    function run(channel: var, asked: var, step: var): var {
        const done = step === null || Steps.apply(step);
        root.log(channel, asked, done ? "done" : "failed");
        if (!done)
            return "failed";
        return step === null ? {windows: root.list(channel)} : {done: true, changed: true};
    }

    // One line per change or refusal: the tool, who asked by its own word, what became of it. Never a window or its app.
    function log(channel: var, asked: var, what: string): void {
        console.info("grassfield: agent " + JSON.stringify(channel.name) + " " + asked.tool + ": " + what);
    }

    // The windows, by application and display only: a title names documents (D-4).
    function list(channel: var): var {
        const all = (Steps.windows.toplevels ? Steps.windows.toplevels.values : []).map(t => ({
                    address: Steps.windows.addressOf(t),
                    app: Apps.nameFor(Steps.appOf(t)),
                    display: t.workspace?.monitor?.name ?? null
                })).filter(w => w.address !== "" && w.app !== "");
        channel.handles = Tools.handles(channel.handles, all.map(w => w.address), Math.random);
        const handleOf = a => Object.keys(channel.handles).find(h => channel.handles[h] === a);
        return all.map(w => ({window: handleOf(w.address), app: w.app, display: w.display}));
    }

    // The entry of In Progress. The shell's own: published by grassfield-mcp, it would carry the terminal's name (ADR-0052 D2).
    function publish(channel: var): void {
        channel.entry = MenuBridge.showOwn({
            kind: "progress",
            title: qsTranslate("Agreement", "An agent can change this desktop"),
            subtitle: root.who(channel.name),
            actions: [
                {
                    id: "stop",
                    label: qsTranslate("Agreement", "Stop")
                }
            ]
        }, () => root.stop(channel));
    }

    function withdraw(channel: var): void {
        channel.agreed = false;
        if (channel.entry !== "")
            MenuBridge.endOwn(channel.entry);
        channel.entry = "";
    }

    function stop(channel: var): void {
        root.withdraw(channel);
        channel.refusedUntil = Date.now() + root.waitMs;
        console.info("grassfield: agent " + JSON.stringify(channel.name) + ": stopped by the person");
    }

    function who(name: string): string {
        return name !== "" ? qsTranslate("Agreement", "A program that calls itself “%1”").arg(name) : qsTranslate("Agreement", "A program that gives no name");
    }

    Timer {
        id: wait
        interval: root.waitMs
        onTriggered: {
            const c = root.current;
            if (c === null)
                return;
            root.finish();
            root.refuse(c, "unanswered");
        }
    }

    // Another popup took the request's place, or it closed another way: a refusal.
    Connections {
        target: Popups
        function onKindChanged(): void {
            if (root.current !== null && Popups.kind !== root.kind)
                root.answer("no");
        }
    }

    // What a step does, in the words of its row in Search. Made for one sentence: it follows every state of the rows while it lives.
    function describe(step: var): string {
        const words = wordsComponent.createObject(root) as BuiltinCommands;
        const text = words.describe(step);
        words.destroy();
        return text;
    }

    Component {
        id: wordsComponent
        BuiltinCommands {}
    }
}
