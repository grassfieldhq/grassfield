pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.notifications
import qs.overlay

// Lot 6 of ADR-0068 on the real components (scripts/dev/test.sh: `qs -p tests/shell/quick_feed`, offscreen, a dev session without
// the D-Bus server; see the dev-session marker file): Quick Settings (shell/overlay/QuickSettings.qml) and the head of Le Fil / The
// Feed (shell/notifications/FeedHead.qml) in plain windows (their own windows are layer surfaces that need a compositor).
// Cahier des charges § 6.7, R-4.8.5, R-7.3, R-7.7; docs/design-system.md sections 8, 12.11 and 12.12.
//  - Quick Settings is one Mist panel (its only surface, the panel class) that comes in from the right edge: it starts its own
//    width and its inset to the right of its place and settles there within motion.panel; under Reduce Motion it does not move
//    and fades in within motion.reducedMax;
//  - its Quiet tile is notifications.dnd (the lexicon's word), the tile wears the accent while it is on;
//  - the Feed's head: "The Feed" in Fraunces, Calm's switch (Quiet) that asks the host, Clear All only with something to clear.
// Prints "quick-feed: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var steps: []
    property int stepAt: 0
    property var quick: null
    property real startX: -1
    property real midX: -1
    property var asked: []
    property int cleared: 0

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
            quiet: Notifications.dnd
            onQuietToggled: on => root.asked = root.asked.concat([on])
            onClearAllRequested: root.cleared++
        }
    }

    Component {
        id: quickComponent
        QuickSettings {}
    }

    Component.onCompleted: {
        Appearance.reduceMotion = false;
        if (Notifications.dnd)
            Notifications.setDnd(false);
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
            // 2. The Quiet tile is notifications.dnd.
            const toggles = root.childNamed(root.quick, "toggles");
            let quiet = null;
            for (let i = 0; toggles && i < toggles.children.length; i++) {
                if (toggles.children[i].title === "Quiet")
                    quiet = toggles.children[i];
            }
            root.check("a Quiet tile", quiet !== null && quiet.visible);
            root.check("off: the tile at rest", quiet !== null && !quiet.on);
            if (quiet)
                quiet.row.activated();
            root.check("its switch turns Quiet on", Notifications.dnd === true);
            root.check("the tile wears the accent", quiet !== null && quiet.on);
            if (quiet)
                quiet.row.activated();
            root.check("and off again", Notifications.dnd === false);
            root.quick.destroy();
            // 3. Reduce Motion: no slide, a fade within motion.reducedMax.
            Appearance.reduceMotion = true;
            root.quick = quickComponent.createObject(host);
            root.check("under Reduce Motion it does not move", root.quick.surfaces[0].x === 0);
            root.check("it fades in", root.quick.surfaces[0].opacity < 1);
        }, Tokens.motionReducedMax + Tokens.motionFast);
        step(() => {
            root.check("the fade is done within motion.reducedMax", root.quick.surfaces[0].opacity === 1 && root.quick.surfaces[0].x === 0);
            Appearance.reduceMotion = false;
            root.quick.destroy();
            // 4. The Feed's head.
            const title = root.childNamed(head, "headTitle");
            root.check("the head's name is The Feed", title !== null && title.text === "The Feed");
            root.check("in Fraunces, the small heading", title !== null && title.role === "small" && title.font.family === HeadingFont.family);
            root.check("the head is Mist of the notification class", head.plate.mistClass === "notification");
            root.check("Calm's switch shows Quiet", head.quietSwitch.checked === Notifications.dnd);
            head.quietSwitch.toggled(true);
            root.check("the switch asks the host", root.asked.length === 1 && root.asked[0] === true);
            root.check("and changes nothing by itself", Notifications.dnd === false);
            root.check("no Clear All with nothing to clear", !head.clearAllButton.visible);
            head.clearAllButton.Accessible.pressAction();
            root.check("a hidden Clear All does nothing", root.cleared === 0);
            head.clearShown = true;
            head.clearAllButton.Accessible.pressAction();
            root.check("Clear All with something to clear", head.clearAllButton.visible && root.cleared === 1);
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
