pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.notifications
import qs.overlay
import qs.services

// Lot 6 of ADR-0068 on the real components (scripts/dev/test.sh: `qs -p tests/shell/quick_feed`, offscreen, a dev session without
// the D-Bus server; see the dev-session marker file): Quick Settings (shell/overlay/QuickSettings.qml) and the head of Le Fil / The
// Feed (shell/notifications/FeedHead.qml) in plain windows (their own windows are layer surfaces that need a compositor).
// Cahier des charges § 6.7, R-4.8.5, R-7.3, R-7.7; docs/design-system.md sections 8, 12.11 and 12.12.
//  - Quick Settings is one Mist panel (its only surface, the panel class) that comes in from the right edge: it starts its own
//    width and its inset to the right of its place and settles there within motion.panel; under Reduce Motion it does not move
//    and fades in within motion.reducedMax;
//  - it leaves back to that edge within motion.normal (lot D, PanelMotion), taking no input from the moment it closes and
//    present until it is there; opened again on the way it comes back from where it is; under Reduce Motion it fades out where
//    it stands within motion.reducedMax;
//  - its Calm tile is calm.on (the lexicon's word, Q-42), the tile wears the accent while it is on;
//  - the Feed's head: "The Feed" in the small heading, Calm's switch that asks the host, Clear All only with something to clear.
// Prints "quick-feed: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var steps: []
    property int stepAt: 0
    property var quick: null
    property real startX: -1
    property real midX: -1
    property real leftX: -1
    property var asked: []
    property int cleared: 0
    property bool wanted: false

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    function step(fn, ms: int): void {
        steps.push({fn: fn, ms: ms});
    }

    function childNamed(item: var, name: string): var {
        for (let i = 0; i < item.children.length; i++) {
            if (item.children[i].objectName === name)
                return item.children[i];
            const found = childNamed(item.children[i], name);
            if (found)
                return found;
        }
        return null;
    }

    Window {
        id: win

        visible: true
        width: 800
        height: 700

        Item {
            id: host
            x: 20
            y: 20
            width: 360
            height: 660
        }

        FeedHead {
            id: head
            x: 420
            y: 20
            width: Tokens.notificationCenterWidth
            calm: Notifications.calm
            onCalmToggled: on => root.asked = root.asked.concat([on])
            onClearAllRequested: root.cleared++
        }
    }

    Component {
        id: quickComponent
        QuickSettings {}
    }

    Component.onCompleted: {
        Appearance.reduceMotion = false;
        if (Notifications.calm)
            Notifications.setCalm(false);
        // 1. The entrance: from the right edge on motion.panel.
        step(() => {
            root.quick = quickComponent.createObject(host);
            const panel = root.quick.surfaces[0];
            root.startX = panel.x;
            root.check("one surface: the panel", root.quick.surfaces.length === 1 && panel.mistClass === "panel");
            root.check("it starts off its place by its width and its inset", Math.abs(root.startX - (panel.width + Tokens.quicksettingsEdgeMargin)) < 1);
        }, Tokens.motionPanel / 3);
        step(() => {
            root.midX = root.quick.surfaces[0].x;
            root.check("it is on its way", root.midX > 0 && root.midX < root.startX);
        }, Tokens.motionPanel);
        step(() => {
            root.check("it has come to its place within motion.panel", Math.abs(root.quick.surfaces[0].x) < 0.5);
            root.check("and is fully there", root.quick.surfaces[0].opacity === 1);
            // 2. The Calm tile is calm.on.
            const toggles = root.childNamed(root.quick, "toggles");
            let calm = null;
            for (let i = 0; toggles && i < toggles.children.length; i++) {
                if (toggles.children[i].title === "Calm")
                    calm = toggles.children[i];
            }
            root.check("a Calm tile", calm !== null && calm.visible);
            root.check("off: the tile at rest", calm !== null && !calm.on);
            if (calm)
                calm.row.activated();
            root.check("its switch turns Calm on", Notifications.calm === true);
            root.check("the tile wears the accent", calm !== null && calm.on);
            if (calm)
                calm.row.activated();
            root.check("and off again", Notifications.calm === false);
            // 3. The exit (lot D): back to the right edge within motion.normal, no input from the start.
            root.quick.panelMotion.shown = false;
            root.check("closed, it takes no input at once", root.quick.panelMotion.interactive === false);
            root.check("and is still present (mapped, drawn)", root.quick.panelMotion.present === true);
            root.check("the exit has only started", root.quick.surfaces[0].x < root.quick.entranceTravel / 2);
        }, Tokens.motionNormal / 2);
        step(() => {
            root.check("it is leaving towards its edge", root.quick.surfaces[0].x > 0 && root.quick.surfaces[0].opacity === 1);
        }, Tokens.motionNormal + Tokens.motionFast);
        step(() => {
            const panel = root.quick.surfaces[0];
            root.check("it has reached its edge within motion.normal", Math.abs(panel.x - root.quick.entranceTravel) < 1);
            root.check("and is no longer present", root.quick.panelMotion.present === false);
            // Opened again: it comes back in from the edge.
            root.quick.panelMotion.shown = true;
        }, Tokens.motionPanel + Tokens.motionFast);
        step(() => {
            root.check("opened again, it is back at its place", Math.abs(root.quick.surfaces[0].x) < 0.5);
            root.quick.panelMotion.shown = false;
        }, Tokens.motionNormal / 2);
        step(() => {
            root.leftX = root.quick.surfaces[0].x;
            root.quick.panelMotion.shown = true;
            root.check("opened during its exit, it comes back from where it is (no jump)", Math.abs(root.quick.surfaces[0].x - root.leftX) < 2);
            root.check("and takes input again", root.quick.panelMotion.interactive === true);
        }, Tokens.motionPanel + Tokens.motionFast);
        step(() => {
            root.check("and settles at its place", Math.abs(root.quick.surfaces[0].x) < 0.5);
            // The brightness and volume tile (rc13, finding D): it reads its rows' own conditions, so it is back when the panel
            // is opened a second time. Hiding the panel's parent stands for the window being unmapped between two openings: it
            // turns every child's effective `visible` false, which a tile built on the rows' `visible` could not recover from.
            const levels = root.childNamed(root.quick, "levels");
            root.wanted = root.quick.brightnessTargets.length > 0 || Brightness.kbdAvailable || Audio.ready;
            root.check("the levels tile exists", levels !== null);
            // The fixtures (the visual-fixtures marker) give the machine a sink and a backlight: the check below always has a row.
            root.check("a level row exists under the fixtures (the check is not empty)", root.wanted);
            root.check("first opening: the tile shows when a level row exists (" + root.wanted + ")", levels !== null && levels.visible === root.wanted);
            host.visible = false;
            root.check("closed, nothing of the panel shows", levels !== null && !levels.visible);
            host.visible = true;
            root.check("second opening: the tile shows again when a level row exists", levels !== null && levels.visible === root.wanted);
        }, 50);
        step(() => {
            root.quick.destroy();
            // 4. Reduce Motion: no slide, a fade within motion.reducedMax.
            Appearance.reduceMotion = true;
            root.quick = quickComponent.createObject(host);
            root.check("under Reduce Motion it does not move", root.quick.surfaces[0].x === 0);
            root.check("it fades in", root.quick.surfaces[0].opacity < 1);
        }, Tokens.motionReducedMax + Tokens.motionFast);
        step(() => {
            root.check("the fade is done within motion.reducedMax", root.quick.surfaces[0].opacity === 1 && root.quick.surfaces[0].x === 0);
            root.quick.panelMotion.shown = false;
            root.check("under Reduce Motion it does not move out either", root.quick.surfaces[0].x === 0);
        }, Tokens.motionReducedMax + Tokens.motionFast);
        step(() => {
            root.check("it has faded out where it stands within motion.reducedMax", root.quick.surfaces[0].opacity === 0 && root.quick.surfaces[0].x === 0 && !root.quick.panelMotion.present);
            Appearance.reduceMotion = false;
            root.quick.destroy();
            // 5. The Feed's head.
            const title = root.childNamed(head, "headTitle");
            root.check("the head's name is The Feed", title !== null && title.text === "The Feed");
            root.check("the small heading", title !== null && title.role === "small");
            root.check("the head is Mist of the notification class", head.plate.mistClass === "notification");
            root.check("Calm's switch shows Calm", head.calmSwitch.checked === Notifications.calm);
            head.calmSwitch.toggled(true);
            root.check("the switch asks the host", root.asked.length === 1 && root.asked[0] === true);
            root.check("and changes nothing by itself", Notifications.calm === false);
            root.check("no Clear All with nothing to clear", !head.clearAllButton.visible);
            head.clearAllButton.Accessible.pressAction();
            root.check("a hidden Clear All does nothing", root.cleared === 0);
            head.clearShown = true;
            head.clearAllButton.Accessible.pressAction();
            root.check("Clear All with something to clear", head.clearAllButton.visible && root.cleared === 1);
            head.undoShown = true;
        }, 50);
        // Undo and Clear All together: the switch's name gives way, never the Feed's own (audit of January 2027, VQ-005).
        step(() => {
            const title = root.childNamed(head, "headTitle");
            const calmWord = root.childNamed(head, "calmLabel");
            root.check("the head's name is whole beside Undo and Clear All", !title.truncated);
            root.check("the switch's name gives way", !calmWord.visible && head.calmSwitch.visible);
            head.undoShown = false;
        }, 50);
        step(() => {
            root.check("the switch's name comes back", root.childNamed(head, "calmLabel").visible && !root.childNamed(head, "headTitle").truncated);
        }, 50);
        runner.start();
    }

    Timer {
        id: runner

        interval: 300
        onTriggered: {
            if (root.stepAt >= root.steps.length) {
                if (root.failures.length === 0) {
                    console.log("quick-feed: PASS");
                    Qt.exit(0);
                } else {
                    console.log("quick-feed: FAIL " + root.failures.join(", "));
                    Qt.exit(1);
                }
                return;
            }
            const s = root.steps[root.stepAt++];
            s.fn();
            runner.interval = s.ms;
            runner.restart();
        }
    }
}
