pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.services
import qs.widgets
import qs.overlay

// The real WorldClock singleton and the World Clock popover (docs/specs/menubar.md item 6, "World Clock"), offscreen
// (scripts/dev/test.sh: `qs -p tests/shell/world_clock`, `dev-session` marker; prints "world-clock: PASS" or the failures).
// Checks, in order:
// - with no popover nothing runs: no fetch;
// - your own city is the first row, with a valid time, from the system's zone;
// - adding a city writes the setting and adds its row after yours, with its distance, its day and its daylight;
// - your own city, a city already there and a bad name are not added;
// - the search finds a city by name and leaves out those shown;
// - the popover loads with a height and counts as a user while open;
// - a dev session without its loopback test server never fetches the weather (no network from a nested shell);
// - removing the city writes the setting and drops the row.
ShellRoot {
    id: root

    property var failures: []
    property string step: "idle"
    property double stepStarted: Date.now()

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    function go(next: string): void {
        root.step = next;
        root.stepStarted = Date.now();
    }

    function finish(): void {
        tick.stop();
        if (root.failures.length === 0)
            console.info("world-clock: PASS");
        else
            console.info("world-clock: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    FloatingWindow {
        id: host
        implicitWidth: 400
        implicitHeight: 900
        visible: popoverLoader.active

        Loader {
            id: popoverLoader
            active: false
            sourceComponent: WorldClockPopover {}
        }
    }

    Timer {
        id: tick
        interval: 100
        repeat: true
        running: true
        onTriggered: {
            const w = WorldClock;
            const waited = Date.now() - root.stepStarted;
            switch (root.step) {
            case "idle":
                // The system's zone comes from a readlink and tzdata's tables from files: wait for them.
                if (!(DayPhase.zone !== "" && DayPhase.tables !== null) && waited < 5000)
                    return;
                root.check("nothing runs without a popover", !w.active && w.fetchCount === 0);
                root.check("your own zone is known", w.home !== "");
                root.check("your own city is the first row", w.rows.length >= 1 && w.rows[0].here && w.rows[0].zone === w.home);
                root.check("its time is valid", w.rows.length >= 1 && w.rows[0].info.valid && w.rows[0].info.hour >= 0 && w.rows[0].info.hour < 24);
                root.check("your own city is no distance from you", w.rows.length >= 1 && w.rows[0].distance.minutes === 0 && w.rows[0].dayDelta === 0);
                // A city far from any likely home: Kiritimati is UTC+14, so its day is never behind yours.
                root.extra = w.home === "Pacific/Kiritimati" ? "Pacific/Pago_Pago" : "Pacific/Kiritimati";
                w.add(root.extra);
                root.go("added");
                return;
            case "added": {
                if (w.zones.indexOf(root.extra) < 0 && waited < 3000)
                    return;
                root.check("the city is in the setting", Settings.menubarWorldClockZones.indexOf(root.extra) >= 0);
                const row = w.rows.find(r => r.zone === root.extra);
                root.check("the city has a row after yours", w.rows.length === 2 && w.rows[1].zone === root.extra && row !== undefined);
                root.check("its row has a name", row !== undefined && row.city !== "");
                root.check("its distance is whole quarter hours", row !== undefined && row.distance.minutes % 15 === 0);
                root.check("its day is never more than one from yours", row !== undefined && Math.abs(row.dayDelta) <= 1);
                root.check("its daylight is known (zone1970.tab has its point)", row !== undefined && row.daylight.kind !== "unknown");
                const before = Settings.menubarWorldClockZones.slice();
                w.add(w.home);
                w.add(root.extra);
                w.add("not a zone");
                root.check("your own, a repeated and a bad city are not added", JSON.stringify(w.zones) === JSON.stringify(before));
                const found = w.search("Tokyo");
                root.check("the search finds Tokyo", found.length > 0 && found[0].id === "Asia/Tokyo");
                root.check("the search leaves out the cities shown", w.search(w.rows[1].city).every(m => m.id !== root.extra));
                root.check("an empty search finds nothing", w.search("  ").length === 0);
                popoverLoader.active = true;
                root.go("popover");
                return;
            }
            case "popover":
                if (waited < 1500)
                    return;
                root.check("the popover counts as a user", w.users === 1 && w.active);
                root.check("the popover has a height", (popoverLoader.item as WorldClockPopover)?.height > 0);
                root.check("a dev session without its test server fetches nothing", w.fetchCount === 0 && w.baseUrl === "");
                popoverLoader.active = false;
                w.remove(root.extra);
                root.go("removed");
                return;
            case "removed":
                if (w.zones.indexOf(root.extra) >= 0 && waited < 3000)
                    return;
                root.check("closing the popover ends its use", w.users === 0 && !w.active);
                root.check("the city left the setting", Settings.menubarWorldClockZones.indexOf(root.extra) < 0);
                root.check("only your own row is left", w.rows.length === 1 && w.rows[0].here);
                root.finish();
                return;
            }
        }
    }

    property string extra: ""
}
