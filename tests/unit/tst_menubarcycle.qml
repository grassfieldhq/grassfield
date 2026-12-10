import QtQuick
import QtTest
import "../../shell/menubar/StatusLogic.js" as Logic

// One step of the menu bar's keyboard cycle (R-8.3; docs/specs/menubar.md 2a; StatusLogic.cycleStep): every item of the bar,
// wrapping; from an open menu the next menu opens, an item that opens none takes the focus ring; with the ring shown, the ring
// moves. The real bar walked offscreen: tests/shell/menubar_keyboard.sh.
TestCase {
    name: "MenuBarCycle"

    // The mark, the app's name, the named desktop (no menu), Wi-Fi, Search (no menu), the clock (no menu).
    readonly property var bar: [true, true, false, true, false, false]

    function test_fromAnOpenMenuTheNextMenuOpens() {
        compare(Logic.cycleStep(bar, 0, 1, true), {at: 1, action: "open"});
        compare(Logic.cycleStep(bar, 3, -1, true), {at: 2, action: "focus"}, "the named desktop opens no menu: the ring");
    }

    function test_theRingMovesWithoutOpening() {
        compare(Logic.cycleStep(bar, 2, 1, false), {at: 3, action: "focus"}, "Wi-Fi does not open: Down or Return does");
        compare(Logic.cycleStep(bar, 0, 1, false), {at: 1, action: "focus"});
    }

    function test_itWraps() {
        compare(Logic.cycleStep(bar, 5, 1, false), {at: 0, action: "focus"});
        compare(Logic.cycleStep(bar, 0, -1, false), {at: 5, action: "focus"}, "Left from the mark: the clock");
        compare(Logic.cycleStep(bar, 5, 1, true), {at: 0, action: "open"});
    }

    function test_nowhereToGo() {
        compare(Logic.cycleStep([true], 0, 1, true), null, "one item");
        compare(Logic.cycleStep(bar, -1, 1, true), null, "the keyboard is on no item");
        compare(Logic.cycleStep(bar, 9, 1, true), null);
        compare(Logic.cycleStep(bar, 0, 2, true), null, "a step is one item");
        compare(Logic.cycleStep(undefined, 0, 1, true), null);
    }
}
