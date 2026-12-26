import QtQuick
import QtTest
import "../../shell/search/PointerGate.js" as PointerGate

// Search selects with the pointer only when it moves (shell/search/PointerGate.js): a row that appears under a pointer at
// rest must not take the selection, so Return opens the best result.
TestCase {
    name: "SearchPointer"

    function test_the_first_position_is_not_a_move() {
        verify(!PointerGate.moved(null, 300, 200), "the panel opened under the pointer");
        verify(!PointerGate.moved(undefined, 300, 200));
    }

    function test_the_same_place_is_not_a_move() {
        const at = {x: 300, y: 200};
        verify(!PointerGate.moved(at, 300, 200), "a row rebuilt under the pointer reports its place again");
        verify(!PointerGate.moved(at, 300.25, 199.75), "a fraction from mapping between items");
    }

    function test_a_real_move_selects() {
        const at = {x: 300, y: 200};
        verify(PointerGate.moved(at, 301, 200));
        verify(PointerGate.moved(at, 300, 199));
        verify(PointerGate.moved(at, 280, 260));
    }
}
