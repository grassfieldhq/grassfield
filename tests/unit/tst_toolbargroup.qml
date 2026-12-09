import QtQuick
import QtTest
import Grassfield.Ui

// The toolbar's one group (docs/design-system.md section 12.9; the UI audit of 2026-12-09, section 8.2): as tall as the window
// capsule, no padding of its own, each button's plate nested inside it, and a divider between two shown buttons that are not
// selected.
TestCase {
    id: tc
    name: "ToolbarGroup"
    width: 400
    height: 120
    visible: true
    when: windowShown

    ToolbarGroup {
        id: group

        ToolButton {
            id: first
            capsule: true
            accessibleName: "First"
        }
        ToolButton {
            id: second
            capsule: true
            checkable: true
            accessibleName: "Second"
        }
        ToolButton {
            id: third
            capsule: true
            accessibleName: "Third"
        }
    }

    function dividers(): var {
        const found = [];
        for (let i = 0; i < group.children.length; i++) {
            const it = group.children[i];
            if (it.objectName === "groupDivider" && it.visible)
                found.push(it);
        }
        return found;
    }

    function init() {
        first.visible = true;
        second.checked = false;
        group.dividers = true;
        tryCompare(group, "width", 3 * Tokens.toolbarGroupButtonWidth);
    }

    function test_theGeometry() {
        compare(group.height, Tokens.windowCapsuleHeight, "as tall as the window capsule");
        compare(group.width, 3 * Tokens.toolbarGroupButtonWidth, "no padding of its own");
        compare(group.radius, group.height / 2);
        for (const b of [first, second, third]) {
            compare(b.height, Tokens.toolbarGroupButton);
            compare(b.width, Tokens.toolbarGroupButtonWidth);
            compare(b.background.height, b.height - 2 * Tokens.toolbarButtonInset, "the plate nested top and bottom");
            compare(b.background.width, b.width - 2 * Tokens.toolbarButtonInset, "and at the ends: concentric");
            compare(b.background.radius, b.background.height / 2);
        }
        compare(group.shadowMargin, 0, "flat: no shadow");
    }

    function test_aDividerBetweenTwoButtons() {
        tryVerify(() => tc.dividers().length === 2, 1000, "2 dividers: " + tc.dividers().length);
        const d = dividers();
        compare(d[0].height, Tokens.toolbarDividerHeight);
        compare(d[0].width, group.hairline);
        compare(d[0].x + d[0].width / 2, Tokens.toolbarGroupButtonWidth, "on the boundary");
    }

    function test_noDividerBesideTheSelected() {
        second.checked = true;
        tryVerify(() => tc.dividers().length === 0, 1000, "0 dividers: " + tc.dividers().length);
        second.checked = false;
        tryVerify(() => tc.dividers().length === 2, 1000, "2 dividers: " + tc.dividers().length);
    }

    function test_aHiddenButtonTakesItsDividerAway() {
        first.visible = false;
        tryVerify(() => tc.dividers().length === 1, 1000, "1 dividers: " + tc.dividers().length);
        tryCompare(group, "width", 2 * Tokens.toolbarGroupButtonWidth);
    }

    function test_dividersCanBeOff() {
        group.dividers = false;
        tryVerify(() => tc.dividers().length === 0, 1000, "0 dividers: " + tc.dividers().length);
    }
}
