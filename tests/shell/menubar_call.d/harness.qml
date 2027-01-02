pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import Grassfield.Ui
import qs.menubar
import qs.overlay
import qs.platform
import qs.services

// `barInstances` and `acts` are the staging's own properties: qmllint reads the shipped modules.
// qmllint disable unqualified missing-property

// A phone's call (docs/specs/connect.md CN-12, docs/specs/menubar.md "The In Progress capsule"):
//   - it rings: its capsule comes with Decline and Answer, within ongoing.callCapsuleMaxWidth, and stays past ongoing.momentMs; an open
//     menu cuts it, and it comes back when the menu closes;
//   - Answer asks for it, and nothing opens; answered, the capsule folds with its buttons as they were, from where it is, though its item
//     now says more, and its words stay whole while they fade (VQ-073);
//   - its item says who it is with, and since when, as long as it lasts;
//   - given up while it rings, it goes and nothing says "stopped";
//   - a call made from the phone comes without a capsule;
//   - its popover: Mute, Keypad and Sound while the sound is here, the digits of the keypad and of the keyboard, Hang Up; it stays open.
// Prints "menubar-call: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int step: 0
    property var win: null
    property bool done: false
    property real at: 0
    property var suppressed: []
    // The capsule that folds: where it was before, and the frames in which it is elsewhere or its name is cut.
    property var folds: null
    property real foldFrom: 0
    property int foldFrames: 0
    property int astray: 0
    property int cutFrames: 0
    readonly property string key: "00000000000000c1"
    readonly property string other: "00000000000000c2"

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    MenuBar {
        id: bar
    }

    Window {
        id: host
        visible: true
        width: 400
        height: 700

        OngoingPopover {
            id: popover
            x: 20
            y: 20
            focus: true
        }

        TestCase {
            id: input
            name: "input"
            when: false
        }
    }

    Connections {
        target: Audio
        function onDevSuppressed(what: string): void {
            root.suppressed.push(what);
        }
    }

    function tell(id: string, phase: string, here: bool, fields: var): void {
        const move = here ? [] : [{id: "move-here", label: "Move the Call Here"}];
        Connect.activity(Object.assign({
            type: "ongoing",
            id: id,
            app: "org.grassfield.Connect",
            kind: "call",
            title: "Ewa",
            subtitle: "",
            started: phase === "active" ? Date.now() - 65000 : null,
            phase: phase,
            here: here,
            phone: "AA:BB:CC:DD:EE:0F",
            actions: phase === "ringing" ? [{id: "decline", label: "Decline"}, {id: "answer", label: "Answer"}] : [{id: "hang-up", label: "Hang Up"}].concat(move)
        }, fields ?? {}));
    }
    function named(item: var, name: string): var {
        for (const c of item.children) {
            if (!c.visible)
                continue;
            const found = c.objectName === name ? c : root.named(c, name);
            if (found)
                return found;
        }
        return null;
    }
    function capsuleButton(action: string): var {
        for (const w of root.capsules()) {
            const b = root.named(w.contentItem, "ongoingCapsule-" + action);
            if (b)
                return b;
        }
        return null;
    }
    function capsules(): var {
        return root.win.data.filter(d => d.drawnId !== undefined && d.contentItem);
    }
    function state(): var {
        return root.win.capsuleState();
    }
    function asked(): var {
        const acts = Connect.acts;
        Connect.acts = [];
        return JSON.stringify(acts);
    }
    function later(ms: int): bool {
        return Date.now() - root.at >= ms;
    }
    function go(next: int): void {
        root.step = next;
        root.at = Date.now();
    }

    function finish(): void {
        if (root.done)
            return;
        root.done = true;
        console.log(root.failures.length === 0 ? "menubar-call: PASS" : "menubar-call: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    FrameAnimation {
        running: root.folds !== null
        onTriggered: {
            if (!root.folds.visible)
                return;
            root.foldFrames++;
            if (Math.abs(root.folds.rest.x - root.foldFrom) > 0.5)
                root.astray++;
            const title = root.named(root.folds.contentItem, "ongoingCapsuleTitle");
            if (title && title.truncated && root.folds.ink > 0)
                root.cutFrames++;
        }
    }

    Timer {
        interval: 60000
        running: true
        onTriggered: {
            root.check("finished in time (step " + root.step + ")", false);
            root.finish();
        }
    }

    Timer {
        interval: 100
        repeat: true
        running: true
        onTriggered: {
            switch (root.step) {
            case 0: {
                const list = bar.barInstances ?? [];
                root.win = list.length > 0 ? list[0] : null;
                if (!root.win || !root.win.entered)
                    return;
                Appearance.reduceMotion = false;
                root.tell(root.key, "ringing", false, {title: "+237 6 99 12 34 56"});
                root.go(1);
                return;
            }
            case 1: {
                if (!root.later(Tokens.ongoingMomentMs + 800))
                    return;
                const s = root.state();
                root.check("a call that rings keeps its capsule (" + JSON.stringify(s.moment) + ")", s.visible && s.moment !== null && s.moment.outcome === "incoming");
                root.check("it says so (" + s.spoken + ")", s.spoken.indexOf("incoming call") > 0);
                root.check("within its width (" + s.w + ")", s.w <= Tokens.ongoingCallCapsuleMaxWidth && s.w > Tokens.ongoingCapsuleMaxWidth / 2);
                root.check("its place", s.y === Tokens.menubarHeight + Tokens.ongoingCapsuleGap && s.h === Tokens.ongoingCapsuleHeight);
                root.check("no line under it", s.line.kind === "none");
                const no = root.capsuleButton("decline"), yes = root.capsuleButton("answer");
                root.check("with Decline and Answer", no !== null && yes !== null && no.text === "Decline" && yes.text === "Answer" && no.x + no.width < yes.x);
                Popups.open("controlcenter", root.win.outputName, root.win.width - 40, Tokens.menubarHeight, "right", {});
                root.go(2);
                return;
            }
            case 2:
                if (!root.later(200))
                    return;
                root.check("an open menu cuts it", !root.state().visible);
                Popups.close();
                root.go(3);
                return;
            case 3: {
                if (!root.later(Tokens.motionSproutDuration + 500))
                    return;
                root.check("and it comes back after it", root.state().visible && root.capsuleButton("answer") !== null);
                const b = root.capsuleButton("answer");
                if (b)
                    input.mouseClick(b);
                root.check("Answer asks for it, once", root.asked() === "[\"answer\"]");
                root.check("and opens nothing", !Popups.active);
                root.folds = root.capsules().find(w => w.visible && w.drawnId === root.key) ?? null;
                root.foldFrom = root.folds ? root.folds.rest.x : 0;
                root.tell(root.key, "active", true);
                root.go(4);
                return;
            }
            case 4: {
                const s = root.state();
                if (s.folding)
                    root.check("its buttons stay as it folds", root.capsuleButton("answer") !== null && !root.capsuleButton("answer").enabled);
                if (!root.later(Tokens.motionNormal + 500))
                    return;
                root.check("answered, it folds", !s.visible && s.moment === null);
                root.check("and is seen to (" + root.foldFrames + " frames)", root.foldFrames > 2);
                root.check("from where it is (" + root.astray + " frames elsewhere)", root.astray === 0);
                root.check("with its words whole (" + root.cutFrames + " frames cut)", root.cutFrames === 0);
                root.folds = null;
                const b = root.win.ongoingButton(root.key);
                root.check("and its item counts (" + (b ? b.compactText : "") + ")", b !== null && b.compactText.startsWith("1:0"));
                const who = b ? root.named(b, "menubar-ongoing-name") : null;
                root.check("beside the name (" + (who ? who.text + ", " + who.width : "") + ")", who !== null && who.text === "Ewa" && who.width > 0 && who.width < Tokens.ongoingCallNameMaxWidth);
                root.tell(root.key, "active", true, {title: "Marguerite Ngo Bassong épouse Tchakounté"});
                const long = root.named(root.win.ongoingButton(root.key), "menubar-ongoing-name");
                root.check("a long one is cut (" + (long ? long.width : "") + ")", long !== null && long.width === Tokens.ongoingCallNameMaxWidth && long.truncated);
                root.tell(root.key, "active", true);
                // A second one, given up while it rings.
                root.tell(root.other, "ringing", false);
                root.go(5);
                return;
            }
            case 5:
                if (!root.later(500))
                    return;
                root.check("a second call comes forward", root.state().moment !== null && root.state().moment.id === root.other);
                Connect.activityEnded(root.other);
                root.go(6);
                return;
            case 6:
                if (!root.later(Tokens.motionNormal + 500))
                    return;
                root.check("given up, it goes", !root.state().visible && root.state().moment === null && root.win.ongoingButton(root.other) === null);
                root.tell(root.other, "dialing", true);
                root.go(7);
                return;
            case 7:
                if (!root.later(400))
                    return;
                root.check("a call made from the phone has no capsule", !root.state().visible && root.win.ongoingButton(root.other) !== null);
                root.check("and says who it is with", root.named(root.win.ongoingButton(root.other), "menubar-ongoing-name")?.text === "Ewa");
                Connect.activityEnded(root.other);
                // The popover, as the Overlay shows it.
                popover.activityId = root.key;
                root.go(8);
                return;
            case 8: {
                if (!root.later(300))
                    return;
                const mute = root.named(popover, "callMute"), pad = root.named(popover, "callKeypad"), sound = root.named(popover, "callSound");
                root.check("the controls", mute !== null && pad !== null && sound !== null);
                if (!mute || !pad || !sound) {
                    root.finish();
                    return;
                }
                root.check("no progress bar for a call", popover.height < 260);
                input.mouseClick(mute);
                root.check("Mute goes through the audio's one exit (" + root.suppressed + ")", root.suppressed.includes("call microphone"));
                root.check("the keypad is closed", root.named(popover, "callKey5") === null);
                input.mouseClick(pad);
                root.go(9);
                return;
            }
            case 9: {
                if (!root.later(300))
                    return;
                const five = root.named(popover, "callKey5"), hash = root.named(popover, "callKey#");
                root.check("the keypad opens", five !== null && hash !== null);
                if (five && hash) {
                    input.mouseClick(five);
                    input.mouseClick(hash);
                }
                root.check("its keys are sent", root.asked() === "[\"tone-5\",\"tone-hash\"]");
                host.requestActivate();
                popover.forceActiveFocus();
                root.go(12);
                return;
            }
            case 12: {
                if (!host.active)
                    return;
                input.keyClick("7");
                input.keyClick("a");
                const typed = root.asked();
                root.check("and the keyboard's " + typed, typed === "[\"tone-7\"]");
                input.mouseClick(root.named(popover, "callSound"));
                root.go(10);
                return;
            }
            case 10: {
                if (!root.later(300))
                    return;
                root.check("Sound takes the keypad's place", root.named(popover, "callKey5") === null);
                const end = root.named(popover, "ongoingAction-hang-up");
                root.check("Hang Up is there", end !== null && end.destructive);
                if (end)
                    input.mouseClick(end);
                root.check("and hangs up", root.asked() === "[\"hang-up\"]");
                // The phone takes its sound back.
                root.tell(root.key, "active", false);
                root.go(11);
                return;
            }
            case 11:
                if (!root.later(300))
                    return;
                root.check("no controls for a sound that is not here", root.named(popover, "callMute") === null && root.named(popover, "ongoingAction-move-here") !== null);
                SessionState.locked = true;
                root.check("locked: nothing is sent", !MenuBridge.ongoingAction(root.key, "hang-up") && root.asked() === "[]");
                root.check("locked: no name", root.named(root.win.ongoingButton(root.key), "menubar-ongoing-name") === null);
                SessionState.locked = false;
                Connect.lost();
                root.check("Connect gone: no call left", root.win.ongoingItems.length === 0);
                root.finish();
                return;
            }
        }
    }
}
