pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.menubar
import qs.osd
import qs.platform
import qs.services
// platform/Ongoing.js exists only on the staged shell (panel_stub.d/stage.sh copies the module): not on disk beside this file.
// qmllint disable import
import "platform/Ongoing.js" as Ongoing
// qmllint enable import

// `barInstances` is the staging's own property of MenuBar: qmllint reads the shipped module.
// qmllint disable unqualified missing-property

// The real menu bar (shell/menubar, staged by tests/shell/menubar_capsule.sh with a PanelWindow stand-in), offscreen, and its In
// Progress capsule (ADR-0074, owner decision Q-51). Activities are fed through MenuBridge.receiveOngoing / receiveOngoingEnd,
// the path of the bridge's own lines:
//   - a transfer that starts is an item and no moment (Q-51.1: moments only);
//   - one that reaches 1 and ends is "done": its item stays with the check symbol and says it in words while its capsule hangs
//     under the bar, leading edge under the item, ongoing.capsuleGap under the bar, ongoing.capsuleHeight tall, within the
//     screen, at most ongoing.capsuleMaxWidth; the line full; the capsule falls as a drop (ADR-0126);
//   - after ongoing.momentMs it folds back and the item goes;
//   - locked: no moment; an open menu of the bar cuts a shown capsule and drops the moment;
//   - resting on a live item shows its capsule with its percent and no moment;
//   - Reduce Motion: no fall, a fade;
//   - a click opens the large capsule, another item is the small drop beside it, a second click folds both (ADR-0074 amendment 3);
//   - files held (HeldFiles) are an item, with their number, whose large capsule puts them down;
//   - the volume is said by the capsule, with its value, and Calm keeps it out.
// Prints "menubar-capsule: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int step: 0
    property var win: null
    property bool done: false
    property real at: 0
    readonly property string keyA: "00000000000000a1"
    readonly property string keyB: "00000000000000b2"
    readonly property string keyC: "00000000000000c3"

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    MenuBar {
        id: bar
    }

    function barWindow(): var {
        const list = bar.barInstances ?? [];
        return list.length > 0 ? list[0] : null;
    }
    function activity(id: string, fields: var): var {
        return Ongoing.parse(Object.assign({
            id: id,
            app: "org.grassfield.Files",
            kind: "transfer",
            title: "Copying 3 items to “Docs”",
            subtitle: "",
            progress: 0.5,
            started: null,
            ends: null,
            actions: [],
            redacted: false
        }, fields));
    }
    property int popupHeight: 0

    function state(): var {
        return root.win.capsuleState();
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
        Appearance.reduceMotion = false;
        SessionState.locked = false;
        console.log(root.failures.length === 0 ? "menubar-capsule: PASS" : "menubar-capsule: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    Timer {
        interval: 90000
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
            case 0:
                root.win = root.barWindow();
                if (!root.win || !root.win.entered)
                    return;
                Appearance.reduceMotion = false;
                MenuBridge.receiveOngoing(root.activity(root.keyA, {}));
                root.go(1);
                return;
            case 1: {
                if (!root.later(300))
                    return;
                const b = root.win.ongoingButton(root.keyA);
                root.check("a transfer that starts is an item", b !== null && b.visible);
                root.check("and no moment", root.state().moment === null && !root.state().visible);
                MenuBridge.receiveOngoing(root.activity(root.keyA, {progress: 1}));
                MenuBridge.receiveOngoingEnd(root.keyA);
                root.go(2);
                return;
            }
            case 2: {
                if (!root.later(150))
                    return;
                const s = root.state();
                root.check("its end at 1 is a moment, done (" + JSON.stringify(s.moment) + ")", s.moment !== null && s.moment.id === root.keyA && s.moment.outcome === "done");
                root.check("the capsule shows", s.visible && s.drawn !== null && s.drawn.id === root.keyA);
                root.check("it falls as a drop (" + s.place + ")", s.place > 0 && s.place <= 1);
                const b = root.win.ongoingButton(root.keyA);
                root.check("the ended item stays while its moment is out", b !== null && b.visible);
                root.check("it says what became of it (" + (b ? b.accessibleName : "") + ")", b !== null && b.accessibleName.indexOf(", done") > 0);
                root.check("the moment is said once (" + s.spoken + ")", s.spoken.indexOf("Copying 3 items") >= 0 && s.spoken.indexOf(", done") > 0);
                root.check("a check after the title", s.trailing.kind === "check");
                root.check("the horizon line full", s.line.kind === "fill" && s.line.value === 1);
                root.check("ongoing.capsuleGap under the bar (" + s.y + ")", s.y === Tokens.menubarHeight + Tokens.ongoingCapsuleGap);
                root.check("ongoing.capsuleHeight tall", s.h === Tokens.ongoingCapsuleHeight);
                const hang = Popups.capsuleHang;
                root.check("the banners are told where it hangs (" + JSON.stringify(hang) + ")", hang !== null && hang.screen === root.win.outputName && hang.left === s.x && hang.right === s.x + s.w && hang.foot === s.y + s.h);
                root.popupHeight = s.popupHeight;
                root.check("at most ongoing.capsuleMaxWidth, at least its item (" + s.w + ")", s.w <= Tokens.ongoingCapsuleMaxWidth && s.w >= s.itemW);
                root.check("within the screen", s.x >= Tokens.menubarInsetLeft - 1 && s.x + s.w <= root.win.width - Tokens.menubarInsetRight + 1);
                root.check("its leading edge under the item's, shifted only to stay on screen (" + s.x + " / " + s.itemX + ")", s.x === s.itemX || s.x + s.w >= root.win.width - Tokens.menubarInsetRight - 1);
                root.check("never centred", Math.abs(s.x + s.w / 2 - root.win.width / 2) > 1 || s.x === s.itemX);
                root.go(3);
                return;
            }
            case 3: {
                if (!root.later(Tokens.ongoingMomentMs + Tokens.motionNormal + 600))
                    return;
                const s = root.state();
                root.check("after ongoing.momentMs the moment is over", s.moment === null);
                root.check("the capsule folded back", !s.visible && !s.folding);
                root.check("the banners have their place back", Popups.capsuleHang === null);
                root.check("and the ended item went", root.win.ongoingButton(root.keyA) === null);
                // Locked: no moment.
                SessionState.locked = true;
                MenuBridge.receiveOngoing(root.activity(root.keyA, {progress: 0.3}));
                MenuBridge.receiveOngoingEnd(root.keyA);
                root.go(4);
                return;
            }
            case 4: {
                if (!root.later(300))
                    return;
                root.check("locked: no moment", root.state().moment === null && !root.state().visible);
                SessionState.locked = false;
                // A stopped transfer comes forward with the word; an open menu of the bar cuts it and drops the moment.
                MenuBridge.receiveOngoing(root.activity(root.keyB, {progress: 0.4}));
                MenuBridge.receiveOngoingEnd(root.keyB);
                root.go(5);
                return;
            }
            case 5: {
                if (!root.later(300))
                    return;
                const s = root.state();
                root.check("stopped: a moment with the word", s.moment !== null && s.moment.outcome === "stopped" && s.trailing.kind === "word");
                Popups.open("controlcenter", root.win.outputName, root.win.width - 40, Tokens.menubarHeight, "right", {});
                root.go(6);
                return;
            }
            case 6: {
                if (!root.later(200))
                    return;
                const s = root.state();
                root.check("an open menu cuts the capsule at once", !s.visible);
                root.check("and drops the moment", s.moment === null && s.waiting === 0);
                Popups.close();
                // Resting on a live item shows its capsule (no moment): its percent.
                MenuBridge.receiveOngoing(root.activity(root.keyA, {progress: 0.42}));
                root.go(7);
                return;
            }
            case 7: {
                if (!root.later(300))
                    return;
                root.win.restingOngoingId = root.keyA;
                root.go(8);
                return;
            }
            case 8: {
                if (!root.later(Tokens.motionDropOut + 300))
                    return;
                const s = root.state();
                root.check("resting on the item shows its capsule (" + JSON.stringify(s.wanted) + ")", s.visible && s.wanted !== null && s.wanted.id === root.keyA && s.wanted.outcome === null);
                root.check("with its percent", s.trailing.kind === "percent" && s.trailing.value === 42);
                root.check("the drop settles at its place", s.place === 1 && s.fade === 1);
                root.check("no moment for it", s.moment === null);
                // Its place is read as it appears, not carried over from the previous capsule (R12/integrator review of rc14:
                // sprout() read the item's place before naming the capsule's item, so it kept the last capsule's place).
                root.check("resting: its leading edge under the item's as it appears (" + s.x + " / " + s.itemX + ")", s.x === s.itemX || s.x + s.w >= root.win.width - Tokens.menubarInsetRight - 1);
                root.win.restingOngoingId = "";
                root.go(9);
                return;
            }
            case 9: {
                if (!root.later(Tokens.motionNormal + 300))
                    return;
                root.check("leaving folds it", !root.state().visible);
                // Reduce Motion: no fall, a fade.
                Appearance.reduceMotion = true;
                MenuBridge.receiveOngoing(root.activity(root.keyA, {progress: 1}));
                MenuBridge.receiveOngoingEnd(root.keyA);
                root.go(10);
                return;
            }
            case 10: {
                if (!root.later(50))
                    return;
                const s = root.state();
                root.check("Reduce Motion: no fall (" + s.place + ")", s.visible && s.place === 1);
                root.go(11);
                return;
            }
            case 11: {
                if (!root.later(Tokens.motionReducedMax + 200))
                    return;
                root.check("and faded in within motion.reducedMax", root.state().fade === 1);
                Appearance.reduceMotion = false;
                MenuBridge.receiveOngoing(root.activity(root.keyB, {progress: 0.4}));
                MenuBridge.receiveOngoing(root.activity(root.keyC, {title: "Copying 1 item to “Music”", progress: 0.7}));
                root.go(12);
                return;
            }
            case 12: {
                if (!root.later(Tokens.ongoingMomentMs + Tokens.motionNormal + 600))
                    return;
                root.win.toggleCapsule(root.keyB);
                root.go(13);
                return;
            }
            case 13: {
                if (!root.later(2 * Tokens.motionDropOut + 400))
                    return;
                const s = root.state();
                root.check("a click opens the large capsule (" + JSON.stringify(s.drawn) + ")", s.visible && s.drawn !== null && s.drawn.id === root.keyB && s.drawn.large);
                root.check("as wide as its details, taller than the small one (" + s.w + " × " + s.h + ")", s.w === Tokens.ongoingPopoverWidth && s.h > Tokens.ongoingCapsuleHeight);
                root.check("in the popup that the small one had: it never grows while it is drawn (" + root.popupHeight + ", " + s.popupHeight + ")", root.popupHeight > 0 && s.popupHeight === root.popupHeight);
                root.check("the other one is a small drop beside it (" + s.beside + ", " + s.aside + ")", s.beside === root.keyC && s.aside === 1);
                root.check("within the screen", s.x >= Tokens.menubarInsetLeft - 1 && s.x + s.w <= root.win.width - Tokens.menubarInsetRight + 1);
                root.win.toggleCapsule(root.keyB);
                root.go(14);
                return;
            }
            case 14: {
                if (!root.later(Tokens.motionDropOut + 500))
                    return;
                root.check("a second click folds it", !root.state().visible);
                root.check("two files are held", HeldFiles.hold(["/tmp/a b.txt", "/tmp/c.png"]));
                root.check("the same one once", HeldFiles.hold(["/tmp/c.png"]) && HeldFiles.paths.length === 2);
                root.check("not without end", !HeldFiles.hold(Array.from({length: 80}, (v, i) => "/tmp/" + i)) && HeldFiles.paths.length === 2);
                root.go(15);
                return;
            }
            case 15: {
                if (!root.later(300))
                    return;
                const item = Ongoing.find(MenuBridge.ongoing, HeldFiles.entry);
                root.check("they are an item with their number", item !== null && item.kind === "files" && item.text === "2" && root.win.ongoingButton(HeldFiles.entry) !== null);
                root.check("which can be put down (no device here)", item !== null && item.actions.length === 1 && item.actions[0].id === "release");
                root.win.toggleCapsule(HeldFiles.entry);
                root.go(16);
                return;
            }
            case 16: {
                if (!root.later(Tokens.motionDropOut + 300))
                    return;
                root.check("in the same popup too (" + root.state().popupHeight + ")", root.state().popupHeight === root.popupHeight);
                root.check("their capsule is the large one", root.state().drawn !== null && root.state().drawn.id === HeldFiles.entry && root.state().drawn.large);
                // Dragged out of it: the capsule they are dragged from stays, and takes nothing.
                HeldFiles.dragging = true;
                let action = -1;
                const drop = {getDataAsString: () => "file:///tmp/d.txt\r\n", accept: a => action = a};
                root.win.holdFiles(drop);
                root.check("dropped back: nothing changes (" + action + ")", action === Qt.IgnoreAction && HeldFiles.paths.length === 2);
                root.go(161);
                return;
            }
            case 161: {
                if (!root.later(Tokens.ongoingMomentMs + 700))
                    return;
                root.check("it stays as long as the drag", root.state().visible && root.state().drawn.id === HeldFiles.entry);
                HeldFiles.dragging = false;
                root.check("why files are refused is said", HeldFiles.refusal([]) !== "" && HeldFiles.refusal(Array.from({length: 80}, (v, i) => "/tmp/" + i)) !== "" && HeldFiles.refusal(["/tmp/e"]) === "");
                MenuBridge.ongoingAction(HeldFiles.entry, "release");
                root.go(17);
                return;
            }
            case 17: {
                if (!root.later(Tokens.motionDropOut + 500))
                    return;
                root.check("put down: nothing is held", HeldFiles.paths.length === 0 && HeldFiles.entry === "");
                root.check("and the capsule went (" + JSON.stringify(root.state().drawn) + ")", !root.state().visible);
                Osd.showOn(root.win.outputName, "volume", 0.4, false);
                root.go(18);
                return;
            }
            case 18: {
                if (!root.later(Tokens.motionDropOut + 200))
                    return;
                const s = root.state();
                root.check("the volume is said by the capsule (" + JSON.stringify(s.drawn) + ")", s.visible && s.drawn !== null && s.drawn.id === "message-volume" && !s.drawn.large);
                root.check("with its value, for a screen reader too (" + s.spoken + ")", s.spoken.indexOf("40") > 0);
                root.check("and no card beside it", !Osd.cardShown);
                root.finish();
                return;
            }
            }
        }
    }
}
