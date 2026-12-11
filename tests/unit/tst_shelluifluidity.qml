import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/dock/Geometry.js" as Geometry
import "../../shell/dock/DockModel.js" as DockModel
import "../../shell/desktop/IconsLogic.js" as Icons
import "../../shell/desktop/HotCornerActions.js" as Corners
import "../../shell/menubar/ClockFormat.js" as ClockFormat

// The pure parts of the shell-ui fixes of the second audit round: Dock shrink to fit (A-05), the Dock's blur region steps,
// a Dock reorder on the pins as stored now (A-09), the desktop icons' stored slots (A-19), the hot corners in process (A-20) and
// the clock's crowding width (A-21). The QML behaviour is in tests/shell/dock_forms.sh, overview_keyed.sh, wallpaper_retarget.sh.
TestCase {
    name: "ShellUiFluidity"

    // A-05: a full Dock on a narrow screen: the shrink to fit is closed form (no magnified worst case to search since R-4.2.1),
    // so it costs microseconds per window and per rebuild, and its shelf is the largest that fits.
    function test_shrinkToFitIsCheap() {
        const t0 = Date.now();
        let size = 0;
        for (let k = 0; k < 2000; k++)
            size = Geometry.fitSize(128, 39, 1, 12, 4, 8, 1920, 16);
        const each = (Date.now() - t0) / 2000;
        verify(each < 0.05, "shrink to fit of 40 tiles: " + each + " ms");
        const shelf = n => 39 * n + 12 + 39 * 4 + 2 * 8;
        verify(shelf(size) <= 1920 && shelf(size + 1) > 1920, "size " + size);
    }

    function test_blurRegionSteps() {
        compare(Geometry.quantiseUp(300, 8), 304);
        compare(Geometry.quantiseUp(304, 8), 304);
        compare(Geometry.quantiseUp(300.5, 0), 300.5);
        compare(Geometry.regionStep(52), 7);
    }

    function lookup(id) {
        return ["foot", "chromium", "org.gnome.Nautilus", "kate"].indexOf(id) >= 0 ? {id: id, name: id, icon: id} : null;
    }

    // A-09: the tiles were built before a pin change made meanwhile (the rebuild waits for the drag): the drop moves one app in
    // the pins as they are now, and neither brings back an app unpinned meanwhile nor drops one pinned meanwhile.
    function test_reorderUsesThePinsAsStoredNow() {
        const stale = DockModel.withTail(DockModel.merge(["foot", "chromium", "kate"], [], lookup));
        const r = DockModel.reorder(stale, 1, 0, ["foot", "chromium"], lookup);
        verify(r.changed);
        compare(r.pinned.join(","), "chromium,foot", "kate was unpinned meanwhile");
        const r2 = DockModel.reorder(stale, 1, 0, ["foot", "chromium", "kate", "org.gnome.Nautilus"], lookup);
        compare(r2.pinned.join(","), "chromium,foot,kate,org.gnome.Nautilus", "Files pinned meanwhile");
    }

    // A-19: only names without a stored slot are stored; a stored slot outside the grid now stays stored.
    function test_onlyNewSlotsAreStored() {
        const saved = {a: {col: 0, row: 0}, far: {col: 9, row: 9}, junk: {col: "x"}};
        const lay = Icons.layout(["a", "far", "junk", "new"], saved, 2, 2, {});
        const add = Icons.newSlots(lay, saved);
        compare(Object.keys(add).sort().join(","), "junk,new");
        const merged = Icons.merged(saved, add);
        compare(merged.far.col, 9, "the out-of-grid slot is kept for the larger grid");
        compare(Object.keys(Icons.pick(lay, ["a", "nope"])).join(","), "a");
    }

    // A-20: the corners' requests go in process, as the keys' do.
    function test_cornerRequestsInProcess() {
        compare(JSON.stringify(Corners.request("overview")), JSON.stringify({target: "overview", fn: "toggle", args: []}));
        compare(JSON.stringify(Corners.request("apps")), JSON.stringify({target: "apps", fn: "toggle", args: []}));
        compare(Corners.request("lock"), null);
        compare(Corners.request("notifications"), null);
        compare(Corners.request("bogus"), null);
    }

    // A-21: the crowding's clock text does not change from one second to the next.
    function test_clockLayoutTextIgnoresTheTick() {
        compare(ClockFormat.layoutText("Mon 26 Oct 10:41:07"), ClockFormat.layoutText("Mon 26 Oct 10:41:08"));
        compare(ClockFormat.layoutText("Mon 26 Oct 10:41:59"), ClockFormat.layoutText("Mon 26 Oct 10:42:00"));
        verify(ClockFormat.layoutText("Mon 26 Oct") !== ClockFormat.layoutText("Tue 27 Oct"));
    }
}
