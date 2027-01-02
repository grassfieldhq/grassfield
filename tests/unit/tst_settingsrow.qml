import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml

// Settings' one row (UI audit of 2026-12-09, 5.10; docs/specs/settings.md "One row anatomy"): its variants (label and control,
// label and line, navigation, slider, check, symbol, picture, info button), its one height scale (settings.rowHeight,
// settings.rowHeightTall, following density), its fluid layout (the controls under the title when the title cannot keep its
// column; a long title in two lines, then an ellipsis and a tooltip) and its symbol without a tile.
TestCase {
    id: testCase
    name: "SettingsRow"
    width: 600
    height: 700
    visible: true
    when: windowShown

    Component {
        id: groupComponent
        SettingsQml.SettingsGroup {
            width: 468
        }
    }

    Component {
        id: plainRow
        SettingsQml.SettingsRow {
            title: "Show items"
            Toggle {
                accessibleName: "Show items"
            }
        }
    }

    Component {
        id: lineRow
        SettingsQml.SettingsRow {
            title: "Plateaus"
            subtitle: "Keep the windows of one app in front and stage the other recent apps on plates behind them."
            Toggle {
                accessibleName: "Plateaus"
            }
        }
    }

    Component {
        id: navRow
        SettingsQml.SettingsRow {
            title: "Zoom"
            symbol: "zoom-in"
            navigation: true
            valueText: "Off"
        }
    }

    Component {
        id: pickerRow
        SettingsQml.SettingsRow {
            title: "Window title bar double-click action"
            ComboBox {
                accessibleName: "Window title bar double-click action"
                model: [{id: "fill", text: "Fill"}, {id: "minimize", text: "Minimize"}]
                value: "fill"
            }
        }
    }

    // A control taller than a button: pictures with their names, a slider with its words.
    Component {
        id: tallRow
        SettingsQml.SettingsRow {
            title: "Appearance"
            Item {
                objectName: "pictures"
                implicitWidth: 120
                implicitHeight: 60
            }
        }
    }

    Component {
        id: sliderRow
        SettingsQml.SettingsRow {
            title: "Output volume"
            wide: true
            Slider {
                width: parent.width
                accessibleName: "Output volume"
            }
        }
    }

    Component {
        id: checkRow
        SettingsQml.SettingsRow {
            property var toggledTo: []
            title: "Wi-Fi"
            symbol: "wifi-3"
            check: true
            checkedState: true
            onCheckToggled: c => toggledTo.push(c)
        }
    }

    Component {
        id: infoRow
        SettingsQml.SettingsRow {
            title: "Headphones"
            subtitle: "Connected"
            dotColor: Appearance.colors.statusOn
            symbol: "headphones"
            activatable: true
            SettingsQml.InfoButton {
                accessibleName: "Details of Headphones"
            }
        }
    }

    // The group's column, where its rows go (SettingsGroup's default property).
    function columnOf(group) {
        for (let i = 0; i < group.children.length; i++) {
            if (group.children[i].populate !== undefined)
                return group.children[i];
        }
        return group;
    }

    function rowsIn(group, components) {
        return components.map(c => createTemporaryObject(c, columnOf(group)));
    }

    function findByName(item, name) {
        if (item.objectName === name)
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const found = findByName(item.children[i], name);
            if (found)
                return found;
        }
        return null;
    }

    function cleanup() {
        Appearance.textScale = 1;
        Appearance.density = "comfort";
    }

    // One scale: a row of one line is settings.rowHeight, a row with a line under its title or a picture settings.rowHeightTall,
    // plus the separator above every row but the first.
    // A group's caption is Grassfield.Ui's one section header (docs/design-system.md section 12.21; UI audit 8.4): 13/600,
    // never 700, its description in Callout, at the rows' inset, its first baseline on the pane's caption line, the rows at its
    // foot; a long caption wraps (French) and pushes the rows down, never under them.
    function test_theCaptionIsTheSectionHeader() {
        const group = createTemporaryObject(groupComponent, testCase, {caption: "Search Results", captionDetail: "Allows these results to appear in Search."});
        rowsIn(group, [plainRow]);
        const header = group.header;
        verify(header.visible);
        compare(header.text, "Search Results");
        compare(header.detail, "Allows these results to appear in Search.");
        compare(header.inset, Tokens.settingsRowInset);
        compare(header.Accessible.role, Accessible.Heading);
        const title = findByName(header, "sectionTitle");
        compare(title.font.pixelSize, Tokens.typographyHeadlineSize);
        compare(title.font.weight, Tokens.typographyTitleWeight, "600, not the bold 700 of before");
        compare(title.mapToItem(group, 0, 0).x, Tokens.settingsRowInset, "at the rows' inset");
        compare(header.y + header.baselineOffset, Tokens.settingsCaptionFirstBaseline, "the first group's caption line");
        verify(findByName(header, "sectionDetail").visible);
        const column = columnOf(group);
        compare(column.y, Math.round(header.y + header.height), "the rows at the header's foot");
        const before = column.y;
        group.caption = "Réglages du Dock pour l’écran choisi, et une phrase de plus pour que le titre passe à la ligne en français";
        verify(title.lineCount > 1, "a long caption wraps");
        tryVerify(() => column.y > before, 1000, "and the rows go under it");
    }

    function test_noCaptionNoHeader() {
        const group = createTemporaryObject(groupComponent, testCase);
        verify(!group.header.visible);
        compare(columnOf(group).y, 0);
    }

    function test_oneHeightScale() {
        const group = createTemporaryObject(groupComponent, testCase);
        const rows = rowsIn(group, [plainRow, navRow, lineRow]);
        waitForRendering(group);
        compare(rows[0].height, Tokens.settingsRowHeight);
        compare(rows[1].height, Tokens.settingsRowHeight + 1);
        verify(rows[2].height >= Tokens.settingsRowHeightTall + 1, "a row with a line is at least the tall step: " + rows[2].height);
    }

    // Density acts on the rows: Dense (0.75) makes a one-line row shorter, never shorter than a hit target and its control.
    function test_densityActsOnTheRowHeight() {
        const group = createTemporaryObject(groupComponent, testCase);
        const row = createTemporaryObject(plainRow, columnOf(group));
        waitForRendering(group);
        const comfort = row.height;
        Appearance.density = "dense";
        waitForRendering(group);
        verify(row.height < comfort, "Dense: " + row.height + " under " + comfort);
        verify(row.height >= Tokens.densityMinHit, "never under a hit target: " + row.height);
        compare(Tokens.settingsRowHeight, Math.round(38 * Tokens.densityDense));
    }

    // Text Size grows the row with its text: a two-line row is taller at 1.3 than at 1.
    // Visual audit of January 2027, VQ-031: a Dense row left 2.5 px around such a control, so that a picture's ring crossed the group's
    // edge and its name stood on the separator.
    function test_aTallControlKeepsTheTextsRoom() {
        const row = createTemporaryObject(tallRow, testCase, {width: 468});
        const pictures = findChild(row, "pictures");
        for (const d of ["comfort", "compact", "dense"]) {
            Appearance.density = d;
            tryVerify(() => row.height >= 60 + 2 * Tokens.spacingSm, 1000, d + ": " + row.height);
            const top = pictures.mapToItem(row, 0, 0).y;
            verify(top >= Tokens.spacingSm - 0.5, d + ": " + top + " above the pictures");
            verify(row.height - top - 60 >= Tokens.spacingSm - 0.5, d + ": " + (row.height - top - 60) + " under them");
        }
    }

    function test_textSizeGrowsTheRow() {
        const group = createTemporaryObject(groupComponent, testCase);
        const row = createTemporaryObject(lineRow, columnOf(group));
        waitForRendering(group);
        const before = row.height;
        Appearance.textScale = 1.3;
        waitForRendering(group);
        verify(row.height > before, row.height + " after " + before);
    }

    // Beside its control while the title keeps its column; under the title once it cannot (560 px window, French, Text Size 1.3).
    function test_controlsStackUnderTheTitleWhenNarrow() {
        const group = createTemporaryObject(groupComponent, testCase);
        const row = createTemporaryObject(pickerRow, columnOf(group));
        waitForRendering(group);
        verify(!row.stacked, "468 wide: side by side");
        const controls = findByName(row, "rowControls");
        const title = findByName(row, "rowTitle");
        verify(controls.x > title.x + title.width - 1, "the pop-up is after the title");
        group.width = 297;
        Appearance.textScale = 1.3;
        waitForRendering(group);
        verify(row.stacked, "297 wide at 1.3: stacked");
        verify(controls.y >= title.mapToItem(row, 0, title.height).y, "the pop-up is under the title");
        compare(controls.x, title.mapToItem(row, 0, 0).x);
        verify(controls.x + controls.width <= row.width, "the pop-up stays inside the row");
        verify(row.height >= controls.y + controls.height, "the row holds its stacked control");
    }

    // A short title never stacks, whatever the width.
    function test_shortTitleStaysBeside() {
        const group = createTemporaryObject(groupComponent, testCase);
        group.width = 297;
        const row = createTemporaryObject(plainRow, columnOf(group));
        waitForRendering(group);
        verify(!row.stacked);
    }

    // A wide control (slider) takes the trailing half beside its title, so the sliders of a group line up, and the whole width
    // once stacked.
    function test_sliderRowTakesTheTrailingHalf() {
        const group = createTemporaryObject(groupComponent, testCase);
        const rows = rowsIn(group, [sliderRow, sliderRow]);
        rows[1].title = "Alert volume, much longer";
        waitForRendering(group);
        const a = findByName(rows[0], "rowControls");
        const b = findByName(rows[1], "rowControls");
        compare(a.x, b.x);
        compare(a.width, b.width);
        verify(a.width >= Tokens.settingsRowWideControlMinWidth);
        group.width = 300;
        waitForRendering(group);
        verify(rows[0].stacked, "300 wide: the slider goes under its title");
        compare(a.width, rows[0].width - Tokens.settingsRowInset - a.x);
    }

    // A long title wraps to three lines (audit 2, A8-08: two cut the longer French ones at 130 %), then ends in an ellipsis; the tooltip
    // says it whole. One that would not fit beside its control goes above it, whole.
    function test_longTitleElidesWithATooltip() {
        const group = createTemporaryObject(groupComponent, testCase);
        group.width = 297;
        const row = createTemporaryObject(pickerRow, columnOf(group));
        row.title = "Afficher les fenêtres de toutes les apps ouvertes sur ce bureau quand on clique sur une icône du Dock, même réduites, sauf celles que l’on a rangées à la main dans un autre bureau de cet écran";
        waitForRendering(group);
        const title = findByName(row, "rowTitle");
        verify(title.lineCount <= 3, "three lines at most: " + title.lineCount);
        verify(title.truncated, "the end is an ellipsis");
        // The shared cut text (ElidedText): its whole title for assistive technology, and in the tooltip over the row.
        compare(title.Accessible.name, row.title);
        compare(title.effectiveHost, row);
        mouseMove(row, row.width / 4, row.height / 4);
        tryVerify(() => title.tipShown, 3000, "the tooltip shows the whole title");
    }

    // A navigation row: a chevron, its value before it, the button role; a click, Space and Return emit clicked.
    function test_navigationRow() {
        const group = createTemporaryObject(groupComponent, testCase);
        const row = createTemporaryObject(navRow, columnOf(group));
        const spy = createTemporaryObject(spyComponent, testCase, {target: row, signalName: "clicked"});
        waitForRendering(group);
        compare(row.Accessible.role, Accessible.Button);
        compare(row.Accessible.name, "Zoom, Off");
        compare(row.focusPolicy, Qt.StrongFocus);
        mouseClick(row);
        compare(spy.count, 1);
        row.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Return);
        compare(spy.count, 3);
        compare(findByName(row, "rowValue").text, "Off");
    }

    // A plain row is no button: no focus of its own, the group role, its control named.
    function test_plainRowIsNoButton() {
        const group = createTemporaryObject(groupComponent, testCase);
        const row = createTemporaryObject(plainRow, columnOf(group));
        compare(row.focusPolicy, Qt.NoFocus);
        compare(row.Accessible.role, Accessible.Grouping);
        compare(row.Accessible.name, "Show items");
    }

    // The symbol is monochrome in the window's secondary ink, on no tile (the sidebar's form; UI audit 2026-12-09, 5.10).
    function test_symbolIsMonochromeOnNoTile() {
        const group = createTemporaryObject(groupComponent, testCase);
        const row = createTemporaryObject(navRow, columnOf(group));
        waitForRendering(group);
        const symbol = findByName(row, "rowSymbol");
        verify(symbol.visible);
        compare(symbol.size, Tokens.settingsRowSymbolSize);
        compare(String(symbol.color), String(Appearance.windowSecondary));
        compare(symbol.parent.children.filter(c => c instanceof Rectangle && c.visible && c.gradient).length, 0, "no tile");
    }

    // A check row: the box before the symbol and the title, its own name, its toggle reported.
    function test_checkRow() {
        const group = createTemporaryObject(groupComponent, testCase);
        const row = createTemporaryObject(checkRow, columnOf(group));
        waitForRendering(group);
        const symbol = findByName(row, "rowSymbol");
        const title = findByName(row, "rowTitle");
        verify(symbol.x > Tokens.settingsRowInset + Tokens.controlCheckBoxSize, "the symbol after the box");
        verify(title.mapToItem(row, 0, 0).x > symbol.x + symbol.width);
        mouseClick(row, Tokens.settingsRowInset + Tokens.controlCheckBoxSize / 2, row.height / 2);
        compare(row.toggledTo, [false]);
    }

    // R-5.4.3: a click anywhere on the row of one switch, or of one check box, is that control's (the switch is 16 px tall in a row of
    // 38: a click on its name, in the gap or just above it did nothing). A row with more than one control keeps each to itself.
    Component {
        id: twoControlsRow
        SettingsQml.SettingsRow {
            title: "Two"
            Toggle {
                accessibleName: "Two"
            }
            Button {
                text: "Options"
            }
        }
    }

    function test_theWholeRowIsTheControls() {
        const group = createTemporaryObject(groupComponent, testCase);
        const row = createTemporaryObject(plainRow, columnOf(group));
        waitForRendering(group);
        const toggle = findByName(row, "rowControls").visibleChildren[0];
        const asked = [];
        toggle.toggled.connect(value => asked.push(value));
        mouseClick(row, Tokens.settingsRowInset + 4, row.height / 2);
        mouseClick(row, row.width / 2, row.height / 2);
        mouseClick(row, row.width - Tokens.settingsRowInset - 4, 4);
        compare(asked, [true, true, true], "the name, the gap and above the switch");
        mouseClick(row, row.width - Tokens.settingsRowInset - toggle.width / 2, row.height / 2);
        compare(asked.length, 4, "the switch itself answers once");
        toggle.enabled = false;
        mouseClick(row, Tokens.settingsRowInset + 4, row.height / 2);
        compare(asked.length, 4, "not while it is disabled");
    }

    function test_theWholeRowIsTheCheckBoxs() {
        const group = createTemporaryObject(groupComponent, testCase);
        const row = createTemporaryObject(checkRow, columnOf(group));
        waitForRendering(group);
        mouseClick(row, row.width / 2, row.height / 2);
        compare(row.toggledTo, [false]);
        row.checkEnabled = false;
        mouseClick(row, row.width / 2, row.height / 2);
        compare(row.toggledTo, [false], "not while the box is disabled");
    }

    function test_twoControlsKeepTheirClicks() {
        const group = createTemporaryObject(groupComponent, testCase);
        const row = createTemporaryObject(twoControlsRow, columnOf(group));
        waitForRendering(group);
        const asked = [];
        findByName(row, "rowControls").visibleChildren[0].toggled.connect(value => asked.push(value));
        mouseClick(row, Tokens.settingsRowInset + 4, row.height / 2);
        compare(asked, []);
    }

    // A status line leads with its dot; an info button sits at the trailing end; the row is the action.
    function test_statusLineAndInfoButton() {
        const group = createTemporaryObject(groupComponent, testCase);
        const row = createTemporaryObject(infoRow, columnOf(group));
        waitForRendering(group);
        verify(row.hasDot);
        compare(row.Accessible.role, Accessible.Button);
        const controls = findByName(row, "rowControls");
        compare(controls.x + controls.width, row.width - Tokens.settingsRowInset);
        verify(controls.height >= Tokens.densityMinHit, "the info button is a hit target");
    }

    Component {
        id: spyComponent
        SignalSpy {}
    }

    // A search leads to a row of a pane that is still being read: what grows above it does not push it out of sight, until the person
    // scrolls (audit 2, A11-41: Updates' snapshots, under a status that came later).
    Component {
        id: growingPage
        SettingsQml.SettingsPage {
            id: page
            property alias above: above
            width: 508
            height: 300
            title: "Updates"
            Item {
                id: above
                width: parent.width
                height: 40
            }
            SettingsQml.SettingsRow {
                id: asked
                place: "snapshots"
                title: "Snapshots"
            }
            Item {
                width: parent.width
                height: 600
            }
        }
    }
    function test_aRowStaysInSightWhileItsPaneGrows() {
        const page = createTemporaryObject(growingPage, testCase);
        verify(page.showPlace("snapshots"));
        compare(page.contentY, 0);
        page.above.height = 500;
        const bottom = () => {
            const r = page.rowOf(page.contentItem, "snapshots");
            return r.mapToItem(page.contentItem, 0, 0).y + r.height;
        };
        tryVerify(() => bottom() <= page.contentY + page.height && page.contentY > 0, 1000, "scrolled to it again");
        // The person's own scrolling ends it.
        page.flick(0, 900);
        tryVerify(() => page.followed === null);
        page.cancelFlick();
        const at = page.contentY;
        page.above.height = 900;
        wait(60);
        compare(page.contentY, at);
    }
}
