import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml" as FilesQml

// Toolbar glyphs (refinement batch 6): boxes at the optical size 20 (Q-49), a dark grey rather than the full text colour, and
// Back / Forward as the one chevron (chevron-right.svg) at the tool glyph size, Back turned half a turn (UI audit of 2026-12-12,
// T2: a drawn 8 x 14 chevron stood beside the symbol).
TestCase {
    id: tc
    name: "ToolbarGlyphs"
    width: 200
    height: 80
    visible: true
    when: windowShown

    Row {
        ToolButton {
            id: back
            capsule: true
            buttonSize: Tokens.toolbarGroupButton
            navigation: "back"
            accessibleName: "Back"
        }

        ToolButton {
            id: forward
            capsule: true
            buttonSize: Tokens.toolbarGroupButton
            navigation: "forward"
            enabled: false
            accessibleName: "Forward"
        }

        ToolButton {
            id: hosted
            accessibleName: "Hosted"

            Icon {
                id: hostedGlyph
                anchors.centerIn: parent
                name: "columns"
            }
        }

        // The Files sidebar's busy eject: a disabled button whose glyph takes the button's colour (Sidebar.qml).
        ToolButton {
            id: busy
            enabled: false
            accessibleName: "Busy"

            Icon {
                id: busyIcon
                anchors.centerIn: parent
                name: "eject"
                size: Tokens.filesSidebarEjectSize
                followsText: false
                color: busy.glyphColor
            }
        }

        ToolButton {
            id: plain
            iconName: "gear"
            accessibleName: "Settings"
        }
    }

    Component {
        id: switcherComponent

        FilesQml.ViewSwitcher {}
    }

    function find(root, test) {
        const stack = [root];
        while (stack.length > 0) {
            const it = stack.shift();
            if (test(it))
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    function test_theSizesAreTheMeasuredOnes() {
        // The optical size 20 (owner decision Q-49; UI audit of 2026-12-12, T1: 18 was between two optical sizes).
        compare(Tokens.controlToolIconSize, 20);
        compare(Tokens.filesToolbarIconSize, 20);
        compare(Tokens.previewToolbarIconSize, 20);
        // One chevron, two sizes: 16 (menus, rows, disclosures, pop-up buttons) and 20 (a toolbar's Back and Forward).
        compare(Tokens.controlChevronSize, 16);
        compare(Tokens.toolbarNavChevronSize, Tokens.controlToolIconSize);
        for (const s of [Tokens.panelCcChevron, Tokens.settingsNavChevronSize, Tokens.filesChevronSize, Tokens.filesGroupChevronSize,
                         Tokens.filesViewPopupChevronSize, Tokens.captureToolbarChevronSize, Tokens.activityChevronSize])
            compare(s, Tokens.controlChevronSize, "every other chevron is the small size");
        // Group By and the folded view switcher, the same capsule, on the grid: whole at 1, 1.25 and 2 (they were 46.5 and 46).
        compare(Tokens.filesViewPopupWidth, Tokens.filesGroupButtonWidth);
        compare(Tokens.filesViewPopupInset, Tokens.filesGroupButtonInset);
        for (const r of [1, 1.25, 2]) {
            verify(PixelGrid.onGrid(Tokens.filesGroupButtonWidth, r), "Group By's width at " + r);
            verify(PixelGrid.onGrid(Tokens.filesGroupChevronSize, r), "Group By's chevron at " + r);
        }
        compare(plain.glyphSize, Tokens.controlToolIconSize, "a tool button draws its glyph at the tool size");
    }

    // Every symbol of Files' toolbar is one of the set (R-4.9.2, VQ-100): none is drawn in QML.
    function test_theFilesToolbarDrawsWithTheSymbolSet() {
        const switcher = createTemporaryObject(switcherComponent, tc, {tab: {viewMode: "icons"}, menuLayer: null});
        const shown = [];
        const walk = i => {
            if (i instanceof Icon && i.visible && i.name !== "")
                shown.push(i.name);
            for (const c of i.children)
                walk(c);
        };
        walk(switcher);
        compare(shown, ["grid", "list", "columns", "gallery"]);
        switcher.compact = true;
        for (const [mode, name] of [["icons", "grid"], ["list", "list"], ["columns", "columns"], ["gallery", "gallery"]]) {
            switcher.tab = {viewMode: mode};
            shown.length = 0;
            walk(switcher);
            compare(shown, [name, "chevron-up-down"], mode);
        }
    }

    function test_backAndForwardDrawTheOneChevron() {
        const chevron = find(back.contentItem, i => i.forward !== undefined);
        verify(chevron !== null, "a NavChevron in Back");
        verify(chevron.visible && !chevron.forward);
        compare(chevron.name, "chevron-right", "the symbol set's chevron, not a drawing of its own");
        compare(chevron.size, Tokens.toolbarNavChevronSize);
        compare(chevron.width, Tokens.toolbarNavChevronSize);
        compare(chevron.height, Tokens.toolbarNavChevronSize);
        compare(chevron.rotation, 180, "Back is the chevron turned half a turn");
        verify(!chevron.followsText, "toolbar chrome: the button's box does not follow Text Size");
        const ahead = find(forward.contentItem, i => i.forward !== undefined);
        verify(ahead !== null && ahead.forward, "Forward points right");
        compare(ahead.rotation, 0);
        const icon = find(back.contentItem, i => i.name !== undefined && i.directory !== undefined && i.forward === undefined);
        verify(icon !== null && !icon.visible, "no other symbol behind it");
    }

    function test_theChevronDoesNotGrowWithTextSize() {
        const chevron = find(back.contentItem, i => i.forward !== undefined);
        Appearance.textScale = 1.3;
        compare(chevron.width, Tokens.toolbarNavChevronSize);
        compare(plain.contentItem.children[0].width, Tokens.controlToolIconSize, "a tool button's glyph keeps its size");
        Appearance.textScale = 1;
    }

    function test_glyphsAreDarkGreyAndADisabledOneLighter() {
        const on = find(back.contentItem, i => i.forward !== undefined);
        const off = find(forward.contentItem, i => i.forward !== undefined);
        compare(on.opacity, 1, "the dimming is in the colour, not an item opacity");
        verify(Qt.colorEqual(Qt.rgba(on.color.r, on.color.g, on.color.b, 1), Appearance.colors.text), "enabled: the text colour");
        fuzzyCompare(on.color.a, Tokens.controlToolGlyphOpacity, 0.01);
        verify(off.color.a < on.color.a, "disabled: lighter");
        fuzzyCompare(off.color.a, Tokens.controlToolGlyphOpacity * Tokens.materialDisabledOpacity, 0.01);
    }

    // Qt applies an item's opacity to each part of a glyph drawn from several items, so their overlaps would draw darker: the
    // slot never has an opacity, and the host's glyph takes the dimming in its colour.
    function test_aHostDrawnGlyphIsDimmedInItsColourNotByAnOpacity() {
        compare(hostedGlyph.parent.opacity, 1, "the slot opacity is 1");
        compare(hostedGlyph.opacity, 1);
        verify(Qt.colorEqual(hostedGlyph.color, hosted.glyphColor), "the glyph takes the button's glyph colour by default");
        fuzzyCompare(hostedGlyph.color.a, Tokens.controlToolGlyphOpacity, 0.01);
    }

    function test_aBusyEjectLooksDisabled() {
        verify(Qt.colorEqual(busyIcon.color, busy.glyphColor), "the button's colour");
        fuzzyCompare(busyIcon.color.a, Tokens.controlToolGlyphOpacity * Tokens.materialDisabledOpacity, 0.01);
        compare(busyIcon.parent.opacity, 1);
    }

    function test_theGlyphColourFollowsTheButtonsState() {
        const live = Appearance.withAlpha(Appearance.colors.text, Tokens.controlToolGlyphOpacity);
        verify(Qt.colorEqual(plain.glyphColor, live));
        plain.enabled = false;
        const disabled = Appearance.withAlpha(Appearance.colors.text, Tokens.controlToolGlyphOpacity * Tokens.materialDisabledOpacity);
        fuzzyCompare(plain.glyphColor.a, disabled.a, 0.01);
        plain.enabled = true;
        // Disabled and not key dim together, never to a darker glyph than an enabled one.
        verify(plain.dimAlpha <= 1);
    }
}
