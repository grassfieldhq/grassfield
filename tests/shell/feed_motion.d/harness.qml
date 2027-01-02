pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.notifications
import qs.services

// How the cards of the Feed leave, come and make room (VQ-066), on the real Feed in a stand-in window, frame by frame:
//   - a card that is cleared goes out to the right while it fades, and its exit survives the layouts that come meanwhile (the view's own remove transition does not);
//   - the widgets under the cards glide with them, and nothing is cut at the end of the list on its way up;
//   - a card of a group that opens fades in at its place; one that its group folds away (Show Less) fades there, and does not go out to
//     the right as a cleared one;
//   - cards cleared together each leave from where they were, also when a new one arrives meanwhile;
//   - a timer that goes takes its line away, and the cards, the widgets and the button under them come up together (VQ-070);
//   - below the last card the list takes no pointer: a click there closes the Feed.
// Prints "feed-motion: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int step: 0
    property int seq: 0
    readonly property real base: Date.now()
    property var list: null
    property var keys: ({})
    // Where each card was when they were all cleared.
    property var places: ({})
    // What the frames since the last step showed.
    property var seen: ({})

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    Feed {
        id: feed
    }

    function named(item: var, name: string): var {
        if (!item)
            return null;
        if (item.objectName === name)
            return item;
        for (const c of item.children) {
            const found = root.named(c, name);
            if (found !== null)
                return found;
        }
        return null;
    }

    function add(app: string): string {
        root.seq++;
        Notifications.addEntry({
            key: "t-" + root.seq,
            nid: -1,
            appName: app,
            appIcon: "",
            image: "",
            summary: app + " " + root.seq,
            body: "",
            bodyHtml: "",
            time: root.base + root.seq,
            urgency: 1,
            transient: true,
            resident: false,
            actions: [],
            restored: false
        });
        return "t-" + root.seq;
    }

    function watch(): void {
        root.seen = {exit: -1, leaving: 0, faded: 0, glided: 0, cut: 0, astray: 0, changed: 0, came: false, after: 0, lifted: 0, parted: 0};
    }

    function shiftOf(area: var): real {
        return area.transform.length > 0 ? area.transform[0].y : 0;
    }

    function cards(): int {
        return root.list.contentItem.children.filter(c => c.key !== undefined).length;
    }

    Timer {
        id: late
        interval: 60
        onTriggered: {
            root.add("e");
            root.seen.came = true;
        }
    }

    FrameAnimation {
        running: root.list !== null
        onTriggered: {
            const area = root.list.footerItem;
            const end = area.y + area.height + root.shiftOf(area) - root.list.contentY;
            if (Math.abs(root.shiftOf(area)) > 0.5)
                root.seen.glided++;
            if (Math.abs(root.shiftOf(root.list)) > 0.5)
                root.seen.lifted++;
            // The button stays as far under the widgets as it is at rest.
            const button = root.list.editTarget.parent;
            const gap = button.y + root.shiftOf(button) - root.list.y - root.shiftOf(root.list) - end;
            if (Math.abs(gap - Tokens.spacingLg) > 1)
                root.seen.parted++;
            if (end > root.list.height + 0.5)
                root.seen.cut++;
            for (const c of root.list.contentItem.children) {
                if (c.removing === true && c.leave > 0 && c.leave < 1) {
                    root.seen.leaving++;
                    root.seen.exit = c.exit;
                    if (c.appName === "a" && !c.expanded)
                        root.seen.changed++;
                    if (root.places[c.key] !== undefined && Math.abs(c.y + c.shift + c.held - root.places[c.key]) > 0.5)
                        root.seen.astray++;
                    if (root.seen.came)
                        root.seen.after++;
                } else if (c.removing === false && c.opacity > 0 && c.opacity < 1 && c.slide === 0) {
                    root.seen.faded++;
                }
            }
        }
    }

    Timer {
        interval: 700
        repeat: true
        running: true
        onTriggered: {
            switch (root.step) {
            case 0:
                Notifications.centerScreen = "OFF-1";
                Notifications.centerOpen = true;
                break;
            case 1:
                for (const w of feed.instances)
                    root.list = root.list ?? root.named(w.contentItem, "notificationList");
                root.check("the Feed is open", root.list !== null);
                if (root.list === null) {
                    root.finish();
                    return;
                }
                root.keys = {a1: root.add("a"), a2: root.add("a"), b: root.add("b")};
                break;
            case 2:
                root.check("the widgets are there", root.list.footerItem.height > 50);
                root.check("the list has room left", root.list.filled < root.list.height);
                root.check("the pointer on the last card is the list's", root.list.contains(Qt.point(20, root.list.filled - 5)));
                root.check("below it, it is not", !root.list.contains(Qt.point(20, root.list.filled + 5)));
                root.watch();
                Notifications.clear(root.keys.b);
                break;
            case 3:
                root.check("a cleared card is seen leaving (" + root.seen.leaving + " frames)", root.seen.leaving > 2);
                root.check("to the right (" + root.seen.exit + ")", root.seen.exit === root.list.width);
                root.check("the widgets glide with the cards (" + root.seen.glided + " frames)", root.seen.glided > 2);
                root.check("and are not cut on their way (" + root.seen.cut + " frames)", root.seen.cut === 0);
                root.watch();
                Notifications.setExpanded("a", true);
                break;
            case 4:
                root.check("a card of a group that opens fades in (" + root.seen.faded + " frames)", root.seen.faded > 2);
                root.check("the widgets make room for it (" + root.seen.glided + " frames)", root.seen.glided > 2);
                root.watch();
                Notifications.setExpanded("a", false);
                break;
            case 5:
                root.check("a card that is folded away is seen leaving (" + root.seen.leaving + " frames)", root.seen.leaving > 2);
                root.check("where it is (" + root.seen.exit + ")", root.seen.exit === 0);
                root.check("nothing is left on its way", root.shiftOf(root.list.footerItem) === 0);
                root.keys.c = root.add("c");
                root.keys.d = root.add("d");
                Notifications.setExpanded("a", true);
                break;
            case 6:
                // Every card at once, and a new one 60 ms later: those that leave stay where they were, and are seen to the end.
                root.watch();
                for (const c of root.list.contentItem.children) {
                    if (c.key !== undefined && c.removing === false)
                        root.places[c.key] = c.y + c.shift;
                }
                Notifications.clearKeys(Notifications.history.map(e => e.key));
                late.start();
                break;
            case 7:
                root.check("cleared together, the cards are seen leaving (" + root.seen.leaving + ")", root.seen.leaving > 6);
                root.check("each where it was (" + root.seen.astray + " frames astray)", root.seen.astray === 0);
                root.check("and as it was, its group still open (" + root.seen.changed + " frames changed)", root.seen.changed === 0);
                root.check("also once another card came (" + root.seen.after + " frames)", root.seen.after > 2);
                root.check("and are gone at the end", root.cards() === 1);
                Countdowns.add({kind: "timer", ms: 600000, label: ""});
                break;
            case 8:
                root.watch();
                Countdowns.remove(Countdowns.items[0].id);
                break;
            case 9:
                root.check("a timer that goes lets the cards glide up (" + root.seen.lifted + " frames)", root.seen.lifted > 2);
                root.check("the button with the widgets (" + root.seen.parted + " frames apart)", root.seen.parted === 0);
                root.check("each to its place", root.shiftOf(root.list) === 0);
                root.finish();
                return;
            }
            root.step++;
        }
    }

    function finish(): void {
        console.log(root.failures.length === 0 ? "feed-motion: PASS" : "feed-motion: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    // A run that never ends is a failure, not a hang.
    Timer {
        interval: 60000
        running: true
        onTriggered: {
            root.check("the steps ended in time (stuck at step " + root.step + ")", false);
            root.finish();
        }
    }
}
