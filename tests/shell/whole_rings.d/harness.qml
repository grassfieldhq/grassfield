pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.apps
import qs.notifications
import qs.overlay
import qs.search
import qs.services
import "rings.js" as Rings

// Each surface opened in a stand-in window, its rings measured where they are: a ring past the view that holds it is cut. One under the
// keyboard is looked at as it shows; a row of chips, whose ring is the surface's own to place, is measured on every chip in view.
// Prints "whole-rings: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int step: 0
    property var list: null
    // Its window is given by STAGE_SED (whole_rings.sh).
    readonly property var appsScope: appsWindows

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    function find(item: var, test: var): var {
        if (!item)
            return null;
        if (test(item))
            return item;
        for (const c of item.children) {
            const found = root.find(c, test);
            if (found !== null)
                return found;
        }
        return null;
    }

    // The ring under the keyboard, in this surface.
    function wrong(name: string, item: var): void {
        const what = item ? Rings.wrong(item) : "not open";
        root.check(name + ": " + what, what === "");
    }

    // Every chip in view of a row, at the place where it is.
    function chips(name: string, window: var): void {
        const chip = root.find(window?.contentItem ?? null, i => i.focused !== undefined && i.active !== undefined && i.label !== undefined && i.visible);
        root.check(name + " are there", chip !== null);
        if (chip === null)
            return;
        let view = chip.parent;
        while (view.contentX === undefined)
            view = view.parent;
        for (const c of chip.parent.children) {
            const ring = root.find(c, i => i.outset !== undefined);
            const at = c.mapToItem(view, 0, 0).x;
            if (ring !== null && at >= 0 && at + c.width <= view.width)
                root.check(name + ", " + c.label + ": cut by " + Rings.cut(ring), Rings.cut(ring) < 0.1);
        }
    }

    Feed {
        id: feed
    }
    AppsController {
        id: apps
        ipcEnabled: false
    }
    AppsWindow {
        id: appsWindows
        controller: apps
    }
    Search {
        id: finder
        ipcEnabled: false
    }
    SearchPanel {
        id: searchWindows
        controller: finder
    }
    HelpPages {
        id: guide
    }
    FloatingWindow {
        id: desk
        implicitWidth: 1000
        implicitHeight: 800
        visible: true

        HelpPanel {
            id: help
            x: 100
            y: 20
        }
    }

    function finish(): void {
        console.info("whole-rings: " + (root.failures.length === 0 ? "PASS" : "FAIL " + root.failures.join("; ")));
        Qt.quit();
    }

    Timer {
        interval: 700
        repeat: true
        running: true
        onTriggered: {
            const topics = root.find(help, i => i.objectName === "helpTopics");
            switch (root.step++) {
            case 0:
                topics.forceActiveFocus(Qt.TabFocusReason);
                help.choose(0);
                break;
            case 1:
                root.wrong("Help, the first topic", topics);
                help.choose(help.pages.length - 1);
                break;
            case 2:
                root.wrong("Help, the last topic", topics);
                help.choose(5);
                break;
            case 3:
                root.wrong("Help, one in the middle", topics);
                apps.show();
                apps.screenName = "OFF-1";
                break;
            case 4:
                root.chips("the chips of Apps", root.appsScope.window);
                apps.hide();
                finder.toggle();
                break;
            case 5:
                finder.setQuery("s");
                break;
            case 6:
                root.chips("the chips of Search", searchWindows.instances[0]);
                finder.hide();
                Notifications.centerScreen = "OFF-1";
                Notifications.centerOpen = true;
                break;
            case 7:
                for (const w of feed.instances)
                    root.list = root.list ?? root.find(w.contentItem, i => i.objectName === "notificationList");
                root.check("the Feed is open", root.list !== null);
                if (root.list === null) {
                    root.finish();
                    return;
                }
                for (let n = 0; n < 24; n++)
                    Notifications.addEntry({key: "t-" + n, nid: -1, appName: "app " + n, appIcon: "", image: "", summary: "card " + n, body: "", bodyHtml: "", time: Date.now() + n, urgency: 1, transient: true, resident: false, actions: [], restored: false});
                break;
            case 8:
                // Every stop of the list from its first card to its last widget, each brought in view, and back.
                root.list.itemAtIndex(0).rowItem.forceActiveFocus(Qt.TabFocusReason);
                walk.start();
                running = false;
                break;
            }
        }
    }

    Timer {
        id: walk

        property int stops: 0
        property bool back: false

        interval: 30
        repeat: true
        onTriggered: {
            const item = root.list.activeItem();
            if (root.list.regionOf(item) >= 0 && walk.stops < 200) {
                walk.stops++;
                if (Rings.shown(root.list).length > 0)
                    root.wrong("the Feed, " + item.Accessible.name + (walk.back ? ", going up" : ", going down"), root.list);
            } else {
                // Out of the list: the other way, once.
                root.check("the walk goes through the cards and the widgets (" + walk.stops + " stops)", walk.stops > 48 && walk.stops < 200);
                if (walk.back) {
                    root.finish();
                    return;
                }
                walk.back = true;
                walk.stops = 0;
            }
            root.list.tabStep(!walk.back);
        }
    }
}
