pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/layouts"
import "../../shell/lib/layouts"
import "../../shell/lib/WindowLayouts.js" as WindowLayouts

// The Layout Editor offscreen (cahier des charges R-6.14.2, R-8.3, R-8.4; ADR-0079 section 2.2; docs/specs/tiling.md TL37): the zones
// lie where the plugin will place the windows, a split, a merge and a moved divider by the keys and the pointer, the names a screen
// reader reads, Undo, and leaving with changes. The rules themselves are tst_windowlayouts'. Test names state the user-visible rule.
TestCase {
    id: testCase
    name: "LayoutEditor"
    when: windowShown
    width: 1366
    height: 700
    visible: true

    LayoutCatalogue {
        id: catalogue
    }

    Component {
        id: component

        LayoutEditor {
            width: 1366
            height: 700
            focus: true
            templates: ["left-right", "thirds"].map(id => ({id: id, name: catalogue.names[id], zones: catalogue.zones[id]}))
        }
    }

    SignalSpy {
        id: savedSpy
        signalName: "saved"
    }

    SignalSpy {
        id: cancelledSpy
        signalName: "cancelled"
    }

    readonly property var mine: [
        {id: "user-1", name: "Work", zones: [[0, 0, 60, 120], [60, 0, 60, 120]]},
        {id: "user-4", name: "Read", zones: [[0, 0, 120, 120]]}
    ]

    function editor(layouts, id) {
        const e = createTemporaryObject(component, testCase);
        verify(e, "the editor loads");
        e.begin(layouts, id, {zones: catalogue.zones["left-right"]});
        e.forceActiveFocus();
        savedSpy.target = e;
        savedSpy.clear();
        cancelledSpy.target = e;
        cancelledSpy.clear();
        tryVerify(() => e.activeFocus);
        return e;
    }

    function shownZones(e) {
        return e.layout.zones;
    }

    function test_theZonesLieWhereTheWindowsWillBe() {
        const e = editor(mine, "user-1");
        compare(e.layout.name, "Work");
        const a = findChild(e, "zone0"), b = findChild(e, "zone1");
        compare([a.x, a.y, a.width, a.height], [8, 8, 671, 684], "one margin round it and between two zones");
        compare([b.x, b.x + b.width], [687, 1358]);
        verify(!findChild(e, "zone2").visible);
        compare(a.Accessible.name, "Zone 1 of 2");
        compare(a.Accessible.description, "50% × 100%, 671 × 684 px");
    }

    function test_theKeysSplitMergeAndMoveADivider() {
        const e = editor(mine, "user-4");
        keyClick(Qt.Key_C);
        compare(shownZones(e), [[0, 0, 60, 120], [60, 0, 60, 120]]);
        keyClick(Qt.Key_R);
        compare(shownZones(e), [[0, 0, 60, 60], [0, 60, 60, 60], [60, 0, 60, 120]], "the zone that has the focus");
        // Tab: three zones, then the dividers (columns' first).
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Tab);
        const divider = findChild(e, "divider0");
        verify(divider.activeFocus, "Tab reaches the dividers after the zones");
        compare(divider.Accessible.name, "Divider between columns");
        compare(divider.Accessible.description, "50% and 50%");
        keyClick(Qt.Key_Right);
        compare(shownZones(e)[2], [65, 0, 55, 120]);
        keyClick(Qt.Key_Left, Qt.ShiftModifier);
        compare(shownZones(e)[2], [64, 0, 56, 120], "Shift moves it by less");
        keyClick(Qt.Key_Up);
        compare(shownZones(e)[2], [64, 0, 56, 120], "a divider between columns does not go up");
        keyClick(Qt.Key_Delete);
        compare(shownZones(e).length, 3, "two zones on one side: nothing to merge");
        keyClick(Qt.Key_Tab);
        verify(findChild(e, "divider1").activeFocus);
        keyClick(Qt.Key_Delete);
        compare(shownZones(e), [[0, 0, 64, 120], [64, 0, 56, 120]]);
        verify(findChild(e, "zone0").activeFocus, "the merged zone has the focus");
    }

    function test_undoTakesActionsBackOneByOne() {
        const e = editor(mine, "user-4");
        keyClick(Qt.Key_C);
        keyClick(Qt.Key_R);
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(shownZones(e).length, 2);
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(shownZones(e), [[0, 0, 120, 120]]);
        verify(!e.changed);
        verify(!findChild(e, "undoButton").enabled);
    }

    // The pointer rests where the divider was: nothing reads one that is not there any more.
    function test_undoUnderThePointerTakesItsDividerAway() {
        failOnWarning(/TypeError/);
        const e = editor(mine, "user-4");
        keyClick(Qt.Key_C);
        mouseMove(e, 600, 350);
        mouseMove(e, 683, 350);
        compare(e.hoveredDivider, 0);
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(shownZones(e).length, 1);
    }

    function test_aDraggedDividerStopsOnThirdsAndOneUndoTakesTheDragBack() {
        const e = editor(mine, "user-1");
        const at = 683;
        mouseMove(e, at, 350);
        mousePress(e, at, 350);
        for (const x of [650, 600, 540, 500, 470])
            mouseMove(e, x, 350);
        mouseMove(e, 460, 350);
        compare(shownZones(e)[0], [0, 0, 40, 120], "a third, within the snap");
        mouseMove(e, 20, 350);
        compare(shownZones(e)[0], [0, 0, 12, 120], "never under the least zone");
        mouseRelease(e, 20, 350);
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(shownZones(e)[0], [0, 0, 60, 120]);
    }

    function test_aClickChoosesAZoneForTheActions() {
        const e = editor(mine, "user-1");
        mouseClick(e, 1000, 200);
        verify(findChild(e, "zone1").activeFocus);
        mouseClick(findChild(e, "rowsButton"));
        compare(shownZones(e), [[0, 0, 60, 120], [60, 0, 60, 60], [60, 60, 60, 60]]);
        verify(!findChild(e, "mergeButton").enabled, "a zone is chosen, not a divider");
    }

    function test_eightZonesAreTheMost() {
        const e = editor(mine, "user-4");
        for (const key of [Qt.Key_C, Qt.Key_C, Qt.Key_R])
            keyClick(key);
        while (shownZones(e).length < 8) {
            const before = shownZones(e).length;
            for (let i = 0; i < before && shownZones(e).length === before; i++) {
                e.showZone(i);
                keyClick(Qt.Key_R);
                if (shownZones(e).length === before)
                    keyClick(Qt.Key_C);
            }
            verify(shownZones(e).length > before);
        }
        verify(!findChild(e, "columnsButton").enabled);
        verify(!findChild(e, "rowsButton").enabled);
        keyClick(Qt.Key_C);
        compare(shownZones(e).length, 8);
        verify(findChild(e, "zone7").visible);
    }

    function test_newDuplicateRenameAndRemove() {
        const e = editor(mine, "user-1");
        mouseClick(findChild(e, "duplicateButton"));
        compare(e.session.layouts.map(l => l.id + " " + l.name), ["user-1 Work", "user-4 Read", "user-5 Work 2"]);
        const field = findChild(e, "nameField");
        compare(field.text, "Work 2");
        mouseClick(field);
        field.selectAll();
        for (const c of "Code")
            keyClick(c);
        keyClick(Qt.Key_Return);
        compare(e.layout.name, "Code", "typing C and R in the name splits nothing");
        compare(shownZones(e).length, 2);
        mouseClick(findChild(e, "newButton"));
        const menu = findChild(e, "newMenu");
        verify(menu.visible);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        verify(!menu.visible);
        compare(e.layout.name, "Thirds");
        compare(shownZones(e).length, 3);
        mouseClick(findChild(e, "removeButton"));
        compare(e.session.layouts.length, 3);
    }

    function test_savingGivesTheWholeListAndOnlyThen() {
        const e = editor(mine, "user-4");
        verify(!findChild(e, "saveButton").enabled);
        keyClick(Qt.Key_C);
        compare(savedSpy.count, 0);
        keyClick(Qt.Key_Return);
        compare(savedSpy.count, 1);
        compare(savedSpy.signalArguments[0][0], [mine[0], {id: "user-4", name: "Read", zones: [[0, 0, 60, 120], [60, 0, 60, 120]]}]);
    }

    function test_escapeAsksOnlyWhenSomethingChanged() {
        const e = editor(mine, "user-4");
        keyClick(Qt.Key_Escape);
        compare(cancelledSpy.count, 1);
        keyClick(Qt.Key_C);
        keyClick(Qt.Key_Escape);
        compare(cancelledSpy.count, 1);
        verify(e.asking);
        verify(findChild(e, "saveAnswer").activeFocus);
        keyClick(Qt.Key_Escape);
        verify(!e.asking, "Esc goes on editing");
        keyClick(Qt.Key_Escape);
        mouseClick(findChild(e, "discardButton"));
        compare(cancelledSpy.count, 2);
        compare(savedSpy.count, 0);
    }

    // The question enters as every alert: what is behind it (its ground, and the blur for the compositor) comes with it, where it is
    // drawn, and not before (audit of January 2027, VQ-063).
    function test_whatIsBehindTheQuestionComesWithIt() {
        const e = editor(mine, "user-4");
        compare(e.questionBox.width, 0, "nothing to blur before it asks");
        keyClick(Qt.Key_C);
        keyClick(Qt.Key_Escape);
        const question = findChild(e, "question");
        const ground = findChild(e, "questionBacking");
        let growing = 0;
        for (let i = 0; i < 200 && (question.scale < 1 || question.opacity < 1); i++) {
            compare(ground.opacity, question.opacity, "the ground fades in with it");
            compare(ground.scale, question.scale, "and grows with it");
            const at = question.mapToItem(e, 0, 0);
            if (question.opacity < Tokens.materialBlurThreshold) {
                compare(e.questionBox.width, 0, "no blur under an alert that is hardly drawn");
            } else {
                growing++;
                fuzzyCompare(e.questionBox.x, at.x, 0.01);
                fuzzyCompare(e.questionBox.width, question.width * question.scale, 0.01);
            }
            wait(5);
        }
        verify(growing > 0, "seen while it grew");
        compare(e.questionBox, Qt.rect(question.x, question.y, question.width, question.height), "the whole alert once it is there");
        keyClick(Qt.Key_Escape);
        compare(e.questionBox.width, 0, "and nothing once it is answered");
    }

    function test_withNoLayoutYetOneIsThereToWorkOn() {
        const e = editor([], "");
        compare(e.layout.name, "My Layout");
        compare(shownZones(e).length, 2, "from the desktop's active layout");
        verify(!e.changed, "nothing to lose yet");
        verify(e.canSave, "it can be kept as it is");
        keyClick(Qt.Key_Escape);
        compare(cancelledSpy.count, 1);
    }

    function test_withEveryLayoutRemovedThePanelSaysWhatToDo() {
        const e = editor([mine[0]], "user-1");
        mouseClick(findChild(e, "removeButton"));
        compare(e.layout, null);
        verify(!findChild(e, "zone0").visible);
        verify(findChild(e, "newButton").enabled);
        verify(findChild(e, "saveButton").enabled, "removing is saved too");
    }

    function test_thePanelStaysOnTheScreen_data() {
        return [{tag: "1366", w: 1366, h: 700}, {tag: "narrow", w: 900, h: 1200}];
    }

    function test_thePanelStaysOnTheScreen(data) {
        const e = editor(mine, "user-1");
        e.width = data.w;
        e.height = data.h;
        wait(0);
        const panel = findChild(e, "editorPanel");
        verify(panel.x >= 0 && panel.x + panel.width <= data.w, "x " + panel.x + " w " + panel.width);
        verify(panel.y >= 0 && panel.y + panel.height <= data.h);
        for (const name of ["newButton", "nameField", "saveButton", "cancelButton"]) {
            const item = findChild(e, name);
            const p = item.mapToItem(panel, 0, 0);
            verify(p.x >= 0 && p.x + item.width <= panel.width, name + " " + p.x + " " + item.width + " in " + panel.width);
        }
    }
}
