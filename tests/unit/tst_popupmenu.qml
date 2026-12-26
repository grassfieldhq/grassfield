import QtQuick
import QtTest
import Grassfield.Ui

// The PopupMenu component driven by real key events (navigation model is in tst_menunav).
TestCase {
    id: testCase
    name: "PopupMenu"
    width: 400
    height: 400
    // Shown, so that pointer events reach the menus (a TestCase item starts hidden).
    visible: true
    when: windowShown

    Component {
        id: menuComponent
        PopupMenu {
            model: [
                {id: "a", text: "Alpha", shortcut: "Ctrl+A"},
                {separator: true},
                {id: "b", text: "Beta", enabled: false},
                {id: "c", text: "Gamma"},
                {id: "d", text: "Delta", submenu: [{id: "d1", text: "Delta one"}, {id: "d2", text: "Delta two"}]}
            ]
        }
    }

    Component {
        id: swatchMenuComponent
        PopupMenu {
            model: [
                {id: "open", text: "Open"},
                {id: "tags", swatches: [{id: "tag:0", color: Tokens.filesTagRed, name: "Red", state: 2}, {id: "tag:1", color: Tokens.filesTagOrange, name: "Orange", state: 1},
                        {id: "tag:2", color: Tokens.filesTagYellow, name: "Yellow", state: 0}], accessibleName: "Tags"},
                {id: "notags", swatches: [{id: "tag:0", color: Tokens.filesTagRed, name: "Red", state: 0}], enabled: false, caption: "This volume can’t store tags."},
                {id: "copy", text: "Copy"}
            ]
        }
    }

    // Window > Move & Resize (docs/specs/tiling.md TL25): headed sections, glyph rows and Alt alternates, in a submenu.
    Component {
        id: tilingMenuComponent
        PopupMenu {
            model: [
                {id: "fill", text: "Fill", glyph: {zones: [[0, 0, 12, 12]], own: 0}},
                {id: "move", text: "Move & Resize", submenu: [
                        {header: true, text: "Arrange"},
                        {id: "arrange", layout: "left-right", text: "Left & Right", glyph: {zones: [[0, 0, 6, 12], [6, 0, 6, 12]], own: 0},
                            alternate: {id: "arrange", layout: "left-quarters", text: "Left & Quarters", glyph: {zones: [[0, 0, 6, 12], [6, 0, 6, 6], [6, 6, 6, 6]], own: 0}}},
                        {id: "arrange", layout: "quarters", text: "Quarters"}
                    ]},
                {id: "plain", text: "Plain", alternate: {id: "other", text: "Other"}}
            ]
        }
    }

    // A submenu on the first row, rows under it: the pointer crosses them on its way to the submenu (submenu aim).
    Component {
        id: aimMenuComponent
        PopupMenu {
            model: [
                {id: "share", text: "Share", submenu: [{id: "s1", text: "Mail"}, {id: "s2", text: "Messages"}, {id: "s3", text: "Nearby"},
                        {id: "s4", text: "Notes"}, {id: "s5", text: "Memos"}]},
                {id: "export", text: "Export"},
                {id: "yank", text: "Yank"}
            ]
        }
    }

    Component {
        id: itemComponent
        MenuItem {
            width: 300
        }
    }

    // What lies under a menu, as the overlay's click-outside area does: a press that reaches it would close the menu.
    Component {
        id: outsideComponent
        MouseArea {
            property int presses: 0
            anchors.fill: parent
            onPressed: presses++
        }
    }

    SignalSpy {
        id: activatedSpy
        signalName: "activated"
    }

    SignalSpy {
        id: closeSpy
        signalName: "closeRequested"
    }

    function makeMenu() {
        const m = createTemporaryObject(menuComponent, testCase);
        m.forceActiveFocus();
        activatedSpy.target = m;
        activatedSpy.clear();
        closeSpy.target = m;
        closeSpy.clear();
        return m;
    }

    function test_sizing() {
        const m = makeMenu();
        verify(m.width >= Tokens.menuMinWidth);
        verify(m.height > 0);
    }

    function textItem(root: Item, text: string): var {
        for (const child of root.children) {
            if (child.text === text)
                return child;
            const found = textItem(child, text);
            if (found)
                return found;
        }
        return null;
    }

    // Shortcuts form a right-aligned column whatever the label's length (docs/specs/ui.md).
    function test_shortcutsAlignRight() {
        const short = createTemporaryObject(itemComponent, testCase, {text: "Open", shortcut: "Ctrl+O"});
        const long = createTemporaryObject(itemComponent, testCase, {text: "Glance at “Report.pdf”", shortcut: "Space"});
        for (const row of [short, long]) {
            const hint = textItem(row, row.shortcut);
            verify(hint !== null);
            fuzzyCompare(hint.mapToItem(row, hint.width, 0).x, row.width - Tokens.menuItemPadding, 0.5);
        }
    }

    // Menu layout (ADR-0024): the label sits menuItemPadding inside the row; a section that holds a checkable row
    // moves its labels after the check column; an icon moves only its own row; the highlight is concentric with the menu.
    Component {
        id: layoutMenuComponent
        PopupMenu {
            model: [
                {id: "a", text: "Plain"},
                {id: "b", text: "With icon", iconName: "lock"},
                {separator: true},
                {id: "c", text: "Checked", checked: true},
                {id: "d", text: "Unchecked", checked: false},
                {separator: true},
                {id: "e", text: "After"}
            ]
        }
    }

    Component {
        id: plainMenuComponent
        PopupMenu {
            model: [{id: "a", text: "One"}, {separator: true}, {id: "b", text: "Two"}]
        }
    }

    function test_labelsFollowTheirRowAndSection() {
        const m = createTemporaryObject(layoutMenuComponent, testCase);
        wait(0);
        // The label Text of a row (a MenuItem carries the same `text`, so look for the QQuickText itself).
        const label = (root, name) => {
            for (const child of root.children) {
                if (/^(QQuickText|ElidedText)(?![A-Za-z])/.test(String(child)) && child.text === name)
                    return child;
                const found = label(child, name);
                if (found)
                    return found;
            }
            return null;
        };
        const left = name => {
            const t = label(m, name);
            verify(t !== null, name);
            return t.mapToItem(m, 0, 0).x;
        };
        // Capture defect 9: the check hangs in a leading column the whole menu keeps, so every label lines up with the checked one.
        compare(left("Plain"), Tokens.menuPadding + Tokens.menuCheckInset, "a menu with a checkable row keeps the column for every row");
        compare(left("With icon"), Tokens.menuPadding + Tokens.menuCheckInset + Tokens.menuIconSize + Tokens.spacingSm);
        compare(left("Checked"), Tokens.menuPadding + Tokens.menuCheckInset);
        compare(left("Unchecked"), Tokens.menuPadding + Tokens.menuCheckInset, "the checked and unchecked rows align");
        compare(left("After"), Tokens.menuPadding + Tokens.menuCheckInset, "the next section aligns too");
        const plain = createTemporaryObject(plainMenuComponent, testCase);
        wait(0);
        compare(plain.checkColumns.some(c => c), false, "a menu without a checkable row has no column");
        verify(Math.abs(m.width - Math.round(m.width)) < 1e-9, "whole-pixel width " + m.width);
    }

    Component {
        id: headerMenuComponent
        PopupMenu {
            model: [{header: true, text: "A section header much wider than any row below it"}, {id: "a", text: "A", checked: true}]
        }
    }

    // Review NIT 6: a header after the check column keeps its right padding (its width counted the plain inset only).
    function test_aHeaderKeepsItsRightPaddingAfterTheCheckColumn() {
        const m = createTemporaryObject(headerMenuComponent, testCase);
        wait(50);
        const find = root => {
            for (const child of root.children) {
                if (/^(QQuickText|ElidedText)(?![A-Za-z])/.test(String(child)) && child.text.indexOf("A section header") === 0)
                    return child;
                const found = find(child);
                if (found)
                    return found;
            }
            return null;
        };
        const t = find(m);
        verify(t !== null);
        const right = t.mapToItem(m, t.width, 0).x;
        verify(right <= m.width - Tokens.menuPadding - Tokens.menuItemPadding + 0.5, "right edge " + right + " in a menu " + m.width + " wide");
    }

    // One section header for every menu (ADR-0039 step 8, G17): MenuHeader, PopupMenu's `header` rows and the shell's
    // hand-built menus (the sound menu, the tiling popover) alike: a row tall, the caption size in bold, the secondary colour,
    // at the leading edge of the rows below it, after the check column when the menu keeps one.
    Component {
        id: headedMenuComponent
        PopupMenu {
            model: [{header: true, text: "Section"}, {id: "a", text: "Checked row", checked: true}, {id: "b", text: "Plain row"}]
        }
    }

    Component {
        id: headedPlainMenuComponent
        PopupMenu {
            model: [{header: true, text: "Section"}, {id: "a", text: "Plain row"}]
        }
    }

    function quickText(root, text) {
        for (const child of root.children) {
            if (/^(QQuickText|ElidedText)(?![A-Za-z])/.test(String(child)) && child.text === text)
                return child;
            const found = quickText(child, text);
            if (found)
                return found;
        }
        return null;
    }

    function test_aHeaderStartsWithTheLabelsBelowIt_data() {
        return [
            {tag: "after the check column", component: headedMenuComponent, x: Tokens.menuCheckInset},
            {tag: "at the plain inset", component: headedPlainMenuComponent, x: Tokens.menuItemPadding}
        ];
    }

    function test_aHeaderStartsWithTheLabelsBelowIt(data) {
        const m = createTemporaryObject(data.component, testCase);
        wait(0);
        const header = quickText(m, "Section");
        const label = quickText(m, "Plain row");
        verify(header !== null && label !== null);
        compare(header.mapToItem(m, 0, 0).x, Tokens.menuPadding + data.x);
        compare(header.mapToItem(m, 0, 0).x, label.mapToItem(m, 0, 0).x, "the header starts with the labels");
        compare(header.parent.height, Tokens.menuItemHeight, "a row tall");
        compare(header.font.pixelSize, Tokens.typographyCaptionSize);
        // The title weight, 600: 700 is the menu bar's app name only (UI audit of 2026-12-12, T5).
        compare(header.font.weight, Tokens.typographyTitleWeight);
        verify(Qt.colorEqual(header.color, Appearance.colors.textSecondary));
        compare(header.parent.Accessible.role, Accessible.Heading);
    }

    Component {
        id: headerComponent
        MenuHeader {
            width: 200
        }
    }

    // A hand-built menu's header (the sound menu's Output) is the same one.
    function test_aMenuHeaderStandsAlone() {
        const plain = createTemporaryObject(headerComponent, testCase, {text: "Output"});
        const checked = createTemporaryObject(headerComponent, testCase, {text: "Output", checkColumn: true});
        compare(quickText(plain, "Output").x, Tokens.menuItemPadding);
        compare(quickText(checked, "Output").x, Tokens.menuCheckInset);
        compare(plain.implicitHeight, Tokens.menuItemHeight);
        compare(checked.implicitWidth, Math.ceil(Tokens.menuCheckInset + quickText(checked, "Output").implicitWidth + Tokens.menuItemPadding));
    }

    function test_highlightIsConcentricWithTheMenu() {
        const row = createTemporaryObject(itemComponent, testCase, {text: "Open", highlighted: true});
        let fill = null;
        for (const child of row.children) {
            if (String(child).indexOf("QQuickRectangle") === 0 && child.visible)
                fill = child;
        }
        verify(fill !== null);
        // docs/design-system.md section 12.6 (ADR-0068 lot 4): radius 7 in the accent with the accent's text.
        compare(fill.radius, Tokens.radiusMenu - Tokens.menuPadding);
        compare(fill.radius, 7);
        compare(fill.color, Qt.color(Appearance.colors.accent));
        compare(row.foreground, Qt.color(Appearance.colors.accentText));
        compare(row.implicitHeight, Tokens.menuItemHeight);
        compare(Tokens.menuItemHeight, 24);
        compare(Tokens.radiusMenu, 12);
    }

    function test_downSkipsDisabledAndSeparator() {
        const m = makeMenu();
        keyClick(Qt.Key_Down);
        compare(m.currentIndex, 0);
        keyClick(Qt.Key_Down);
        compare(m.currentIndex, 3);
    }

    // Every MenuItem under `item` (told by what it reports: `highlighted` and `shortcut`), in the reading order.
    function rowsIn(item) {
        const out = [];
        const stack = [item];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.highlighted !== undefined && it.shortcut !== undefined)
                out.push(it);
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return out;
    }

    // The keyboard stays on the menu; the row the keys reached is the one a screen reader is told about (R-8.2).
    function test_theRowTheKeysReachIsSaid() {
        const m = makeMenu();
        const rows = rowsIn(m);
        compare(rows.map(r => r.text), ["Alpha", "Beta", "Gamma", "Delta"]);
        verify(rows.every(r => !r.Accessible.focused), "no row before a key");
        keyClick(Qt.Key_Down);
        verify(rows[0].Accessible.focused, "Alpha");
        compare(rows[0].Accessible.description, "Ctrl+A");
        keyClick(Qt.Key_Down);
        verify(!rows[0].Accessible.focused);
        verify(rows[2].Accessible.focused, "Gamma");
        compare(rows.filter(r => r.Accessible.focused).length, 1, "one at a time");
    }

    function test_returnActivatesCurrent() {
        const m = makeMenu();
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        compare(activatedSpy.count, 1);
        compare(activatedSpy.signalArguments[0][0].id, "a");
        compare(activatedSpy.signalArguments[0][1], false, "chosen by the keyboard");
    }

    // How a row was chosen reaches the host (ADR-0039 step 8): a popup opened for it shows its ring after a key only.
    function test_aClickIsThePointers() {
        const m = makeMenu();
        wait(50);
        const p = centreOf(m, "Gamma");
        const local = m.mapFromItem(null, p.x, p.y);
        mouseClick(m, local.x, local.y);
        compare(activatedSpy.count, 1);
        compare(activatedSpy.signalArguments[0][0].id, "c");
        compare(activatedSpy.signalArguments[0][1], true, "chosen by the pointer");
    }

    function test_escapeRequestsClose() {
        makeMenu();
        keyClick(Qt.Key_Escape);
        compare(closeSpy.count, 1);
    }

    function test_disabledNeverActivates() {
        const m = makeMenu();
        m.currentIndex = 2;
        keyClick(Qt.Key_Return);
        compare(activatedSpy.count, 0);
    }

    function test_submenuOpensAndActivates() {
        const m = makeMenu();
        keyClick(Qt.Key_Up);
        compare(m.currentIndex, 4);
        compare(m.extent.width, m.width);
        keyClick(Qt.Key_Right);
        compare(m.openIndex, 4);
        wait(100);
        // A host sized by extent (the desktop's PopupWindow) includes the submenu, which opens to the right.
        const sub = m.submenuItem;
        compare(m.extent.width, sub.mapToItem(m, sub.width, 0).x);
        verify(m.extent.width > m.width);
        verify(m.extent.height >= m.height);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        compare(activatedSpy.count, 1);
        compare(activatedSpy.signalArguments[0][0].id, "d2");
        compare(activatedSpy.signalArguments[0][1], false, "the submenu passes the keyboard on");
    }

    // Swatch rows (Files colour tags): the keyboard reaches the row, Left/Right pick a swatch, Return activates the
    // swatch itself; a disabled row is skipped and shows its reason; a click on a swatch activates it.
    function test_swatchRowKeyboard() {
        const m = createTemporaryObject(swatchMenuComponent, testCase);
        m.forceActiveFocus();
        activatedSpy.target = m;
        activatedSpy.clear();
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        compare(m.currentIndex, 1);
        compare(m.swatchIndex, 0);
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Right);
        compare(m.swatchIndex, 2);
        keyClick(Qt.Key_Right);
        compare(m.swatchIndex, 0, "wraps");
        keyClick(Qt.Key_Left);
        compare(m.swatchIndex, 2);
        keyClick(Qt.Key_Return);
        compare(activatedSpy.count, 1);
        compare(activatedSpy.signalArguments[0][0].id, "tag:2");
        compare(activatedSpy.signalArguments[0][1], false);
        // Down skips the disabled row.
        keyClick(Qt.Key_Down);
        compare(m.currentIndex, 3);
    }

    function test_theSwatchTheKeysReachIsSaid() {
        const m = createTemporaryObject(swatchMenuComponent, testCase);
        m.forceActiveFocus();
        const swatches = [];
        const stack = [m];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.objectName.startsWith("swatch_"))
                swatches.push(it);
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        keyClick(Qt.Key_Down);
        verify(swatches.every(w => !w.Accessible.focused));
        keyClick(Qt.Key_Down);
        verify(swatches[0].Accessible.focused);
        keyClick(Qt.Key_Right);
        verify(!swatches[0].Accessible.focused);
        verify(swatches[1].Accessible.focused);
    }

    function test_swatchRowPointer() {
        const m = createTemporaryObject(swatchMenuComponent, testCase);
        activatedSpy.target = m;
        activatedSpy.clear();
        waitForRendering(m);
        // The second swatch of the tags row (row 1, under the one-line "Open" row): menu padding, the row's padding and
        // the ring around each swatch.
        const step = Tokens.menuSwatchSize + 2 * Tokens.menuSwatchRing + Tokens.menuSwatchGap;
        const p = Qt.point(Tokens.menuPadding + Tokens.menuItemPadding + step + Tokens.menuSwatchRing + Tokens.menuSwatchSize / 2,
                           Tokens.menuPadding + Tokens.menuItemHeight + Tokens.spacingXs + Tokens.menuSwatchRing + Tokens.menuSwatchSize / 2);
        mouseMove(m, p.x - 1, p.y);
        mouseMove(m, p.x, p.y);
        compare(m.currentIndex, 1);
        compare(m.swatchIndex, 1);
        mouseClick(m, p.x, p.y);
        compare(activatedSpy.count, 1);
        compare(activatedSpy.signalArguments[0][0].id, "tag:1");
        compare(activatedSpy.signalArguments[0][1], true);
    }

    // ---- pointer relay: press, drag, release with the pointer held by another surface (the menu bar) ----

    // Centre of the row showing `text`, in scene coordinates (what the menu bar reports).
    function centreOf(root: Item, text: string): point {
        const row = textItem(root, text);
        verify(row !== null, "no row " + text);
        return row.mapToItem(null, row.width / 2, row.height / 2);
    }

    // A disabled row takes no highlight, and the pointer on it leaves the row it came from unhighlighted too. A click on it
    // does nothing: it stays the menu's and never reaches what lies under the menu.
    function test_hoveringADisabledRowClearsTheHighlight() {
        const outside = createTemporaryObject(outsideComponent, testCase);
        const m = makeMenu();
        wait(50);
        const alpha = m.mapFromItem(null, centreOf(m, "Alpha").x, centreOf(m, "Alpha").y);
        mouseMove(m, alpha.x - 1, alpha.y);
        mouseMove(m, alpha.x, alpha.y);
        compare(m.currentIndex, 0);
        const beta = m.mapFromItem(null, centreOf(m, "Beta").x, centreOf(m, "Beta").y);
        mouseMove(m, beta.x, beta.y);
        compare(m.currentIndex, -1);
        mouseClick(m, beta.x, beta.y);
        compare(activatedSpy.count, 0);
        compare(outside.presses, 0, "the press stayed on the menu");
    }

    function test_relayRowAt() {
        const m = makeMenu();
        wait(50);
        compare(m.rowAt(centreOf(m, "Alpha").x, centreOf(m, "Alpha").y), 0);
        compare(m.rowAt(centreOf(m, "Gamma").x, centreOf(m, "Gamma").y), 3);
        compare(m.rowAt(centreOf(m, "Delta").x, centreOf(m, "Delta").y), 4);
        // A disabled row, the separator and the outside are no row.
        compare(m.rowAt(centreOf(m, "Beta").x, centreOf(m, "Beta").y), -1);
        const sep = centreOf(m, "Alpha");
        compare(m.rowAt(sep.x, sep.y + (centreOf(m, "Beta").y - sep.y) / 2), -1);
        compare(m.rowAt(-50, -50), -1);
        compare(m.rowAt(m.mapToItem(null, 0, 0).x + m.width + 40, sep.y), -1);
        verify(m.containsPoint(sep.x, sep.y));
        verify(!m.containsPoint(-50, -50));
    }

    function test_relayTrackHighlightsTheRowUnderThePointer() {
        const m = makeMenu();
        wait(50);
        m.trackPointer(centreOf(m, "Gamma").x, centreOf(m, "Gamma").y);
        compare(m.currentIndex, 3);
        m.trackPointer(centreOf(m, "Alpha").x, centreOf(m, "Alpha").y);
        compare(m.currentIndex, 0);
        // A disabled row and the outside clear the highlight (the pointer is on no row), nothing runs.
        m.trackPointer(centreOf(m, "Beta").x, centreOf(m, "Beta").y);
        compare(m.currentIndex, -1);
        m.trackPointer(centreOf(m, "Gamma").x, centreOf(m, "Gamma").y);
        m.trackPointer(-30, -30);
        compare(m.currentIndex, -1);
        compare(activatedSpy.count, 0);
    }

    function test_relayReleaseRunsTheRowUnderThePointer() {
        const m = makeMenu();
        wait(50);
        const p = centreOf(m, "Gamma");
        m.trackPointer(p.x, p.y);
        verify(m.releasePointer(p.x, p.y));
        compare(activatedSpy.count, 1);
        compare(activatedSpy.signalArguments[0][0].id, "c");
        compare(activatedSpy.signalArguments[0][1], true, "a release over the row is the pointer's");
        compare(closeSpy.count, 0);
    }

    function test_relayReleaseOutsideARowLeavesTheMenuOpen() {
        const m = makeMenu();
        wait(50);
        const beta = centreOf(m, "Beta");
        verify(!m.releasePointer(beta.x, beta.y));
        verify(!m.releasePointer(-20, -20));
        // Back on the bar title (above the menu): nothing either.
        verify(!m.releasePointer(m.mapToItem(null, 0, 0).x + 5, m.mapToItem(null, 0, 0).y - 10));
        compare(activatedSpy.count, 0);
        compare(closeSpy.count, 0);
    }

    function test_relaySubmenuRowOpensItAndRunsItsRows() {
        const m = makeMenu();
        wait(50);
        const d = centreOf(m, "Delta");
        m.trackPointer(d.x, d.y);
        compare(m.openIndex, 4);
        wait(100);
        const sub = m.submenuItem;
        verify(sub !== null);
        const one = centreOf(sub, "Delta one");
        verify(m.containsPoint(one.x, one.y));
        // The pointer moves into the submenu: its row is highlighted, the parent keeps the open row.
        m.trackPointer(one.x, one.y);
        compare(sub.currentIndex, 0);
        compare(m.currentIndex, 4);
        compare(m.openIndex, 4);
        const two = centreOf(sub, "Delta two");
        m.trackPointer(two.x, two.y);
        compare(sub.currentIndex, 1);
        // Released on a submenu row: that row runs.
        verify(m.releasePointer(two.x, two.y));
        compare(activatedSpy.count, 1);
        compare(activatedSpy.signalArguments[0][0].id, "d2");
        compare(activatedSpy.signalArguments[0][1], true, "the submenu passes the pointer on");
    }

    function test_relayReleaseOnASubmenuRowKeepsTheMenuOpen() {
        const m = makeMenu();
        wait(50);
        const d = centreOf(m, "Delta");
        m.trackPointer(d.x, d.y);
        wait(100);
        verify(m.releasePointer(d.x, d.y));
        compare(activatedSpy.count, 0);
        compare(m.openIndex, 4);
        compare(closeSpy.count, 0);
    }

    function test_relayMovingToAPlainRowClosesTheSubmenu() {
        const m = makeMenu();
        wait(50);
        const d = centreOf(m, "Delta");
        m.trackPointer(d.x, d.y);
        compare(m.openIndex, 4);
        const g = centreOf(m, "Gamma");
        m.trackPointer(g.x, g.y);
        compare(m.openIndex, -1);
        compare(m.currentIndex, 3);
    }

    function test_leftClosesSubmenu() {
        const m = makeMenu();
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Right);
        wait(100);
        keyClick(Qt.Key_Left);
        compare(m.openIndex, -1);
        compare(closeSpy.count, 0);
    }

    // Option (Alt) variants (the Dock menu): the menu reports whether Alt is down, live, and nothing else changes.
    function test_altHeldFollowsTheKey() {
        const m = makeMenu();
        verify(!m.altHeld);
        keyClick(Qt.Key_Down);
        keyPress(Qt.Key_Alt, Qt.AltModifier);
        verify(m.altHeld);
        compare(m.currentIndex, 0);
        compare(activatedSpy.count, 0);
        compare(closeSpy.count, 0);
        keyRelease(Qt.Key_Alt, Qt.NoModifier);
        verify(!m.altHeld);
    }

    function test_altHeldReachesTheTopMenuFromASubmenu() {
        const m = makeMenu();
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Right);
        wait(100);
        verify(m.openIndex >= 0);
        keyPress(Qt.Key_Alt, Qt.AltModifier);
        verify(m.altHeld);
        keyRelease(Qt.Key_Alt, Qt.NoModifier);
        verify(!m.altHeld);
    }

    function makeTilingMenu() {
        const m = createTemporaryObject(tilingMenuComponent, testCase);
        m.forceActiveFocus();
        activatedSpy.target = m;
        activatedSpy.clear();
        return m;
    }

    // Alt shows each row's alternate in place and runs it; the rows come back on release (Option alternates, M28).
    function test_alternatesWhileAltIsHeld() {
        const m = makeTilingMenu();
        compare(m.displayModel[2].id, "plain");
        keyPress(Qt.Key_Alt, Qt.AltModifier);
        compare(m.displayModel[2].id, "other");
        compare(m.displayModel[0].id, "fill", "a row without an alternate stays");
        keyClick(Qt.Key_Up, Qt.AltModifier);
        keyClick(Qt.Key_Return, Qt.AltModifier);
        compare(activatedSpy.count, 1);
        compare(activatedSpy.signalArguments[0][0].id, "other");
        keyRelease(Qt.Key_Alt, Qt.NoModifier);
        compare(m.displayModel[2].id, "plain");
    }

    // A submenu opened by the pointer has no keyboard: it follows the Alt of the menu that opened it. Its header is skipped by
    // the keys and its first row is selected.
    function test_submenuFollowsTheParentsAltAndSkipsItsHeader() {
        const m = makeTilingMenu();
        m.openSubmenuAt(1, false, false);
        wait(50);
        const sub = m.submenuItem;
        verify(sub !== null);
        compare(sub.displayModel[1].layout, "left-right");
        m.altHeld = true;
        compare(sub.displayModel[1].layout, "left-quarters");
        compare(sub.displayModel[2].layout, "quarters");
        m.altHeld = false;
        compare(sub.displayModel[1].layout, "left-right");
        sub.forceActiveFocus();
        keyClick(Qt.Key_Down);
        compare(sub.currentIndex, 1, "the header is skipped");
        keyPress(Qt.Key_Alt, Qt.AltModifier);
        keyClick(Qt.Key_Return, Qt.AltModifier);
        keyRelease(Qt.Key_Alt, Qt.NoModifier);
        compare(activatedSpy.count, 1);
        compare(activatedSpy.signalArguments[0][0].layout, "left-quarters");
    }

    // A glyph row shifts its label like an icon row; a header row is text only.
    function test_glyphAndHeaderRows() {
        const m = makeTilingMenu();
        const glyphRow = createTemporaryObject(itemComponent, testCase, {text: "Fill", glyph: {zones: [[0, 0, 12, 12]], own: 0}});
        const plainRow = createTemporaryObject(itemComponent, testCase, {text: "Fill"});
        compare(glyphRow.labelX, plainRow.labelX + Tokens.menuIconSize + Tokens.spacingSm);
        verify(m.width >= Tokens.menuMinWidth);
    }

    SignalSpy {
        id: stepSpy
        signalName: "menuStepRequested"
    }

    // GF-002 (audit): Right and Left in an open bar menu ask the bar for the next or previous title, also with the host's
    // `bounds` set (the overlay sets it on every menu) and with no row selected (a menu opened with the pointer).
    function test_rightAndLeftStepTheBarMenus() {
        const m = makeMenu();
        m.bounds = testCase;
        m.currentIndex = -1;
        stepSpy.target = m;
        stepSpy.clear();
        keyClick(Qt.Key_Right);
        compare(stepSpy.count, 1);
        compare(stepSpy.signalArguments[0][0], 1);
        keyClick(Qt.Key_Left);
        compare(stepSpy.count, 2);
        compare(stepSpy.signalArguments[1][0], -1);
    }

    // No row is highlighted when a menu opens, and a submenu opened by the pointer has none either, until the pointer
    // or a key selects one (a submenu opened with Right or Return highlights its first row).
    function test_noHighlightUntilSelected() {
        const m = makeMenu();
        compare(m.currentIndex, -1);
        wait(50);
        const d = centreOf(m, "Delta");
        m.trackPointer(d.x, d.y);
        compare(m.openIndex, 4);
        wait(100);
        compare(m.submenuItem.currentIndex, -1);
        m.closeSubmenu();
        m.currentIndex = 4;
        keyClick(Qt.Key_Right);
        wait(100);
        compare(m.submenuItem.currentIndex, 0);
    }

    // An item's name in a row (Files' and the desktop's item menus: Compress “name”, Glance at “name”) is drawn shortened in
    // its middle to menu.nameMaxWidth, its start, its end and the words around it kept, so that a long file name leaves the
    // menu at its usual width (owner report 2026-11-07: the menu grew to menu.maxWidth). The accessible name keeps it whole.
    Component {
        id: namedMenuComponent
        PopupMenu {
            property string itemName: ""
            model: [
                {id: "open", text: "Open"},
                {id: "compress", text: "Compress “%1”", name: itemName},
                {id: "glance", text: "Glance at “%1”", name: itemName, shortcut: "Space"}
            ]
        }
    }

    function rowsOf(root: Item): var {
        const out = [];
        const stack = [root];
        while (stack.length) {
            const it = stack.pop();
            if (it.shownText !== undefined && it.hasSubmenu !== undefined)
                out.push(it);
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return out;
    }

    function test_aLongNameIsShortenedInTheMiddleAndTheMenuKeepsItsWidth() {
        const longName = "Quarterly report of the regional office, final version approved by everyone 2026-11-07.pdf";
        const shortMenu = createTemporaryObject(namedMenuComponent, testCase, {itemName: "Report.pdf"});
        const longMenu = createTemporaryObject(namedMenuComponent, testCase, {itemName: longName});
        wait(0);
        const glance = rowsOf(longMenu).filter(r => r.text === "Glance at “%1”")[0];
        verify(glance !== undefined);
        const shown = glance.shownText;
        verify(shown.startsWith("Glance at “Quarterly"), "the start of the name: " + shown);
        verify(shown.endsWith(".pdf”"), "its end and the closing quote: " + shown);
        verify(shown.indexOf("…") > 0, "shortened in its middle: " + shown);
        compare(glance.Accessible.name, "Glance at “" + longName + "”", "the accessible name is whole");
        const metrics = Qt.createQmlObject("import QtQuick; FontMetrics {}", testCase);
        metrics.font = glance.children.filter(c => c.text === shown && c.truncated !== undefined)[0].font;
        const name = shown.substring("Glance at “".length, shown.length - 1);
        verify(metrics.advanceWidth(name) <= Tokens.menuNameMaxWidth + 0.5, "the name within menu.nameMaxWidth: " + metrics.advanceWidth(name));
        verify(longMenu.width < Tokens.menuMaxWidth, "the menu stays below its cap: " + longMenu.width);
        verify(longMenu.width - shortMenu.width <= Tokens.menuNameMaxWidth, "and no wider than a row with the longest name drawn");
        const whole = rowsOf(shortMenu).filter(r => r.text === "Compress “%1”")[0];
        compare(whole.shownText, "Compress “Report.pdf”", "a short name is drawn whole");
        metrics.destroy();
    }

    // The cap follows Text Size as the rows do: at 1.3 Files' longest commands were shortened beside their keys (2026-12-25).
    function test_theCapFollowsTheTextSize() {
        const cap = Tokens.menuMaxWidth;
        const item = {id: "a", text: "Supprimer immédiatement…", shortcut: "Ctrl+Alt+Retour arrière"};
        const m = createTemporaryObject(namedMenuComponent, testCase);
        m.model = [item];
        wait(0);
        verify(m.width < cap);
        Appearance.textScale = 1.3;
        compare(Tokens.menuMaxWidth, Math.round(cap * 1.3));
        m.model = [Object.assign({}, item)];
        wait(0);
        const width = m.width;
        const full = m.rowsWidth;
        Appearance.textScale = 1;
        verify(full + 2 * m.padding <= width + 1, "the whole row: " + full + " in " + width);
    }

    // A row longer than the cap (a label without a name: a recent file, a tray label) still stops the menu at menu.maxWidth and
    // is shortened in its middle (UI audit 2026-11-05 U10).
    function test_aLongLabelStopsTheMenuAtItsCap() {
        const m = createTemporaryObject(namedMenuComponent, testCase);
        m.model = [{id: "a", text: "An extremely long tray label that is much wider than any menu should ever be, ending here"}];
        wait(0);
        compare(m.width, Tokens.menuMaxWidth);
        let label = null;
        const stack = [m];
        while (stack.length && !label) {
            const it = stack.pop();
            if (it.text === m.model[0].text && it.truncated !== undefined)
                label = it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        verify(label !== null);
        compare(label.elide, Text.ElideMiddle);
        verify(label.truncated, "the label is shortened");
    }

    // Type to select (the finish plan of 2026-12-12, J5): the first letters select the first row they begin; a repeated letter
    // steps on; disabled rows and separators are skipped; a pause starts a new prefix; Space alone still activates.
    function test_typeAheadSelectsARow() {
        const m = makeMenu();
        keyClick(Qt.Key_G, Qt.NoModifier);
        compare(m.currentIndex, 3, "g: Gamma");
        keyClick(Qt.Key_A, Qt.NoModifier);
        compare(m.currentIndex, 3, "ga: still Gamma");
        wait(Tokens.controlTypeAheadResetMs + 50);
        keyClick(Qt.Key_B, Qt.NoModifier);
        compare(m.currentIndex, 3, "b: Beta is disabled, the selection stays");
        wait(Tokens.controlTypeAheadResetMs + 50);
        keyClick(Qt.Key_D, Qt.NoModifier);
        compare(m.currentIndex, 4, "after a pause, d: Delta");
        compare(m.openIndex, -1, "typing selects, it does not open the submenu");
        compare(activatedSpy.count, 0);
        wait(Tokens.controlTypeAheadResetMs + 50);
        keyClick(Qt.Key_Space);
        compare(m.openIndex, 4, "Space alone keeps its meaning: it opens Delta's submenu");
    }

    function test_typeAheadIgnoresShortcuts() {
        const m = makeMenu();
        keyClick(Qt.Key_G, Qt.ControlModifier);
        compare(m.currentIndex, -1, "Ctrl+G is a shortcut, not a letter");
    }

    // Submenu aim (the finish plan of 2026-12-12, J5; MenuNav.aimsAtSubmenu): the pointer leaves the submenu's row toward the
    // submenu across the next row: the submenu stays open and the crossed row waits; it stops there, and the row takes the
    // highlight menu.submenuAimMs later at most. Moving straight down gives the row at once.
    function test_submenuAimKeepsTheSubmenuOpen() {
        // The test's own pointer away from the menus: only the relayed pointer moves here.
        mouseMove(testCase, testCase.width - 1, testCase.height - 1);
        const m = createTemporaryObject(aimMenuComponent, testCase);
        m.forceActiveFocus();
        wait(50);
        const share = centreOf(m, "Share");
        const exportRow = centreOf(m, "Export");
        const right = m.mapToItem(null, m.width, 0).x;
        m.trackPointer(right - 24, share.y);
        compare(m.openIndex, 0);
        wait(50);
        verify(m.submenuItem !== null);
        // Down and right, inside the triangle toward the submenu's left edge, onto Export.
        m.trackPointer(right - 14, exportRow.y);
        compare(m.currentIndex, 0, "the crossed row does not take the highlight");
        compare(m.openIndex, 0, "the submenu stays open");
        compare(m.aimIndex, 1);
        tryCompare(m, "currentIndex", 1, Tokens.menuSubmenuAimMs + 500, "stopped on Export: it takes the highlight");
        compare(m.openIndex, -1, "and the submenu closes");
    }

    function test_movingStraightDownIsNoAim() {
        mouseMove(testCase, testCase.width - 1, testCase.height - 1);
        const m = createTemporaryObject(aimMenuComponent, testCase);
        wait(50);
        const share = centreOf(m, "Share");
        const exportRow = centreOf(m, "Export");
        m.trackPointer(share.x, share.y);
        compare(m.openIndex, 0);
        wait(50);
        m.trackPointer(share.x, exportRow.y);
        compare(m.currentIndex, 1, "straight down: Export at once");
        compare(m.openIndex, -1);
    }

    function test_reachingTheSubmenuEndsTheAim() {
        mouseMove(testCase, testCase.width - 1, testCase.height - 1);
        const m = createTemporaryObject(aimMenuComponent, testCase);
        wait(50);
        const share = centreOf(m, "Share");
        const exportRow = centreOf(m, "Export");
        const right = m.mapToItem(null, m.width, 0).x;
        m.trackPointer(right - 24, share.y);
        wait(50);
        m.trackPointer(right - 14, exportRow.y);
        compare(m.aimIndex, 1);
        const notes = centreOf(m.submenuItem, "Notes");
        m.trackPointer(notes.x, notes.y);
        compare(m.aimIndex, -1, "the pointer reached the submenu");
        wait(Tokens.menuSubmenuAimMs + 100);
        compare(m.openIndex, 0, "the submenu is still open");
        compare(m.currentIndex, 0);
        compare(m.submenuItem.currentIndex, 3);
    }

    // Audit of 2026-12-24, D7: a menu taller than its room was cut, its last rows out of reach.
    Component {
        id: longComponent

        Item {
            id: room
            property alias menu: longMenu
            width: 400
            height: 200

            PopupMenu {
                id: longMenu
                bounds: room
                y: Tokens.spacingSm
                model: Array.from({length: 20}, (_, i) => ({id: "r" + i, text: "Row " + i, submenu: i === 18 ? [{id: "s", text: "Sub"}, {id: "t", text: "Sub two"}] : undefined}))
            }
        }
    }

    function test_aMenuTallerThanItsRoomScrolls() {
        const room = createTemporaryObject(longComponent, testCase);
        const menu = room.menu;
        menu.measure();
        menu.forceActiveFocus();
        verify(menu.scrolls);
        verify(menu.y + menu.height <= room.height - Tokens.spacingSm + 1, "inside its room: " + menu.height);
        const up = findChild(menu, "menuScrollUp"), down = findChild(menu, "menuScrollDown");
        verify(up.visible && down.visible && !up.usable && down.usable, "the end is still to come");
        // The keyboard keeps its row in view, to the last and back to the first.
        keyClick(Qt.Key_End);
        compare(menu.currentIndex, 19);
        compare(menu.scrollY, menu.scrollMax);
        verify(up.usable && !down.usable);
        const spyIndex = menu.rowAt(room.mapToItem(null, 40, menu.y + menu.height - Tokens.menuPadding - menu.stripHeight - 4).x, room.mapToItem(null, 40, menu.y + menu.height - Tokens.menuPadding - menu.stripHeight - 4).y);
        compare(spyIndex, 19, "the last row is under the pointer there");
        const under = room.mapToItem(null, 40, menu.y + menu.height - Tokens.menuPadding - 4);
        compare(menu.rowAt(under.x, under.y), -1, "the strip is no row");
        // A submenu opens beside its row where the row is now, and closes when the rows move.
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Right);
        tryVerify(() => menu.submenuItem !== null);
        const box = menu.submenuItem.mapToItem(room, 0, 0);
        verify(box.y >= Tokens.spacingSm && box.y + menu.submenuItem.height <= room.height, "the submenu is inside too: " + box.y);
        menu.scrollBy(-Tokens.menuItemHeight);
        compare(menu.openIndex, -1);
        menu.forceActiveFocus();
        keyClick(Qt.Key_Home);
        compare(menu.currentIndex, 0);
        compare(menu.scrollY, 0);
        // The wheel, and the pointer resting on a strip.
        mouseWheel(menu, 40, menu.height / 2, 0, -240);
        verify(menu.scrollY > 0, "the wheel");
        menu.scrollY = 0;
        const d = down.mapToItem(testCase, down.width / 2, down.height / 2);
        mouseMove(testCase, d.x, d.y);
        tryVerify(() => menu.scrollY >= 2 * Tokens.menuItemHeight, 2000, "the strip moves the rows");
        mouseMove(testCase, 399, 399);
    }

    // The pointer rests in a long list; a key that scrolls the list keeps the highlight, whatever row slid under the pointer (audit of
    // 2026-12-24, A2a-41: Home, then Return, in the list of languages set the computer to Traditional Chinese). A real move takes it.
    function test_aRestingPointerDoesNotTakeWhatTheKeysChose() {
        const room = createTemporaryObject(longComponent, testCase);
        const menu = room.menu;
        menu.measure();
        menu.forceActiveFocus();
        const x = 40, y = menu.y + menu.height / 2;
        mouseMove(testCase, x, y);
        tryVerify(() => menu.currentIndex >= 0, 1000, "the pointer chose a row");
        keyClick(Qt.Key_End);
        wait(150);
        compare(menu.currentIndex, 19, "End");
        keyClick(Qt.Key_Home);
        wait(150);
        compare(menu.currentIndex, 0, "Home");
        mouseMove(testCase, x, y + Tokens.menuItemHeight);
        tryVerify(() => menu.currentIndex > 0, 1000, "the pointer moved: its row");
        mouseMove(testCase, 399, 399);
    }

    // The same when the menu had not heard of the pointer yet (it opened under a resting one): its first report changes nothing.
    function test_aPointerThatWasThereFirstOnlySaysWhereItIs() {
        const m = makeMenu();
        keyClick(Qt.Key_Down);
        compare(m.currentIndex, 0);
        m.hoverRow(3, Qt.point(40, 60));
        compare(m.currentIndex, 0, "at rest");
        m.hoverRow(3, Qt.point(40, 60));
        compare(m.currentIndex, 0, "and again when the rows redraw");
        m.hoverRow(3, Qt.point(42, 61));
        compare(m.currentIndex, 3, "it moved");
        m.hoverRow(0, Qt.point(42, 61));
        compare(m.currentIndex, 0, "no key since: the row under it, as when the wheel scrolls");
    }

    function test_aMenuThatFitsDoesNotScroll() {
        const menu = createTemporaryObject(menuComponent, testCase);
        menu.measure();
        verify(!menu.scrolls && menu.stripHeight === 0);
        const height = menu.height;
        menu.maximumHeight = height;
        compare(menu.height, height);
        verify(!menu.scrolls);
    }
}
