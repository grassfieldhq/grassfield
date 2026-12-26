pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import Grassfield.Ui
import qs.agent
import qs.notifications
import qs.overlay
import qs.services

// The request before an agent's change, as the person answers it (ADR-0094 D-5): the REAL panel (shell/overlay/AgentRequestPanel.qml) on
// the REAL Agreement, with real keys and clicks, in a plain window (the Overlay's needs a Wayland compositor).
//  - keys typed for another window when it appears answer nothing and move nothing, and start the wait again; Esc refuses at once;
//  - Return and Space answer Don't Allow until the person moves the focus; Tab goes down the buttons as they are drawn, and round;
//  - the words: what will happen, who asks, and that a list of windows is one.
// Prints "agent-request: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var steps: []
    property int at: 0
    property var answers: []

    // What the channel of an agent is to Agreement (AgentLink.qml).
    component Agent: QtObject {
        property string name: "Claude Code"
        property var handles: ({})
        property bool agreed: false
        property string entry: ""
        property double refusedUntil: 0

        function answerLater(asked: var, value: var): void {
            root.answers.push(value);
        }
    }
    Component {
        id: agentComponent
        Agent {}
    }
    property var agent: null

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    function step(then: var, wait: int): void {
        root.steps.push({then: then, wait: wait});
    }

    // A new agent asks for `tool`; the panel is made for it, as the Overlay does.
    function ask(tool: string, args: var): void {
        root.agent = agentComponent.createObject(root);
        root.answers = [];
        const said = Agreement.ask(root.agent, {n: 1, tool: tool, args: args});
        root.check(tool + ": the person is asked", said === null && Popups.kind === "agentRequest");
    }

    function button(what: string): Item {
        return holder.item === null ? null : (holder.item as AgentRequestPanel).buttons.find(b => b["answer"] === what) ?? null;
    }

    function focused(what: string): bool {
        return button(what) !== null && button(what).activeFocus;
    }

    Window {
        id: win

        visible: true
        width: 600
        height: 600

        Loader {
            id: holder

            focus: true
            active: Popups.kind === "agentRequest"
            sourceComponent: AgentRequestPanel {}
            onLoaded: item.forceActiveFocus()
        }
    }

    TestCase {
        id: keys
        name: "AgentRequest"
        when: false
    }

    function run(): void {
        const past = Tokens.panelAlertArmMs + 150;
        const off = {calm: "on"};

        step(() => {
            win.requestActivate();
            root.ask("set_calm", off);
        }, past - 300);
        step(() => {
            const panel = holder.item as AgentRequestPanel;
            root.check("the window is active", win.active);
            root.check("the words of the command", panel.title === "Turn Calm On");
            root.check("who asks, by its own word", panel.message.startsWith("A program that calls itself “Claude Code” asks for this change."));
            root.check("Don't Allow has the focus and is the default", root.focused("no") && root.button("no")["primary"] === true && root.button("once")["primary"] === false && root.button("session")["primary"] === false);
            // Typed for the window that was there before.
            keys.keyClick(Qt.Key_Tab);
            keys.keyClick(Qt.Key_Return);
            keys.keyClick(Qt.Key_A);
            root.check("typed at once: the focus stays", root.focused("no"));
            keys.mouseClick(root.button("once"));
            root.check("typed or clicked at once: no answer", root.answers.length === 0 && Agreement.current !== null);
            root.button("no").forceActiveFocus();
        }, past - 300);
        step(() => {
            keys.keyClick(Qt.Key_Space);
            root.check("a key starts the wait again", root.answers.length === 0 && Agreement.current !== null);
        }, past);
        step(() => {
            keys.keyClick(Qt.Key_Return);
            root.check("Return: not allowed", root.answers.join() === "declined" && !Notifications.calm && Agreement.current === null && Popups.kind === "");
            root.ask("set_calm", off);
        }, past);
        step(() => {
            keys.keyClick(Qt.Key_Space);
            root.check("Space: not allowed", root.answers.join() === "declined" && !Notifications.calm);
            root.ask("set_calm", off);
        }, 50);
        step(() => {
            keys.keyClick(Qt.Key_Escape);
            root.check("Esc at once: not allowed", root.answers.join() === "declined" && !Notifications.calm);
            root.ask("set_calm", off);
        }, past);
        step(() => {
            const order = [];
            for (let i = 0; i < 4; i++) {
                order.push(["no", "once", "session"].find(w => root.focused(w)));
                keys.keyClick(Qt.Key_Tab);
            }
            keys.keyClick(Qt.Key_Backtab, Qt.ShiftModifier);
            root.check("Tab goes round the buttons: " + order, order.join() === "no,once,session,no" && root.focused("no"));
            const y = w => root.button(w).mapToItem(null, 0, 0).y;
            root.check("as they are drawn, the default on top", y("no") < y("once") && y("once") < y("session"));
            keys.keyClick(Qt.Key_Tab);
            keys.keyClick(Qt.Key_Return);
            root.check("Allow Once: done, and only once", root.answers.length === 1 && root.answers[0].changed === true && Notifications.calm && !root.agent.agreed);
            Notifications.setCalm(false);
            root.ask("set_calm", off);
        }, past);
        step(() => {
            keys.mouseClick(root.button("session"));
            root.check("Allow Until It Ends: done, and agreed", root.answers.length === 1 && Notifications.calm && root.agent.agreed && root.agent.entry !== "");
            Agreement.ended(root.agent);
            root.check("until its end", !root.agent.agreed && root.agent.entry === "");
            Notifications.setCalm(false);
            root.ask("list_windows", {});
        }, 50);
        step(() => {
            const panel = holder.item as AgentRequestPanel;
            root.check("a list of windows is said to be one", panel.title === "See the List of Open Windows" && panel.message.indexOf("never its title") > 0);
            Agreement.answer("no");
        }, 1);
    }

    // A step that threw starts no other.
    Timer {
        interval: 20000
        running: true
        onTriggered: {
            console.log("agent-request: FAIL stopped at step " + root.at + "; " + root.failures.join("; "));
            Qt.exit(1);
        }
    }

    Timer {
        id: runner

        interval: 300
        running: true
        onTriggered: {
            if (root.steps.length === 0)
                root.run();
            if (root.at >= root.steps.length) {
                console.log(root.failures.length === 0 ? "agent-request: PASS" : "agent-request: FAIL " + root.failures.join("; "));
                Qt.exit(root.failures.length === 0 ? 0 : 1);
                return;
            }
            const s = root.steps[root.at++];
            s.then();
            runner.interval = s.wait;
            runner.start();
        }
    }
}
