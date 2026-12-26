import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/apps/Model.js" as Model

// The Apps panel of lot 5 (cahier des charges section 6.9, R-5.3.2, R-5.3.5, R-7.3, R-8.3, R-8.5; docs/design-system.md sections
// 5, 8, 12.8 and 12.15; ADR-0068): one Mist overlay holding its heading "Apps" in Fraunces (the page role) and its search field
// on one row, then the chips and the grid; no separate field above the panel (ADR-0024's capsule). The row's geometry is
// Model.headerLayout (pure); the window needs Quickshell, so its wiring is read as source, as tst_glassclasses does.
TestCase {
    id: tc

    name: "AppsHeader"
    width: 900
    height: 200
    visible: true
    when: windowShown

    // The real heading and field, for their sizes (the same components AppsWindow draws).
    Heading {
        id: heading
        role: "page"
        text: qsTr("Apps")
    }

    SearchField {
        id: field
        y: 60
        width: Tokens.launcherFieldWidth
    }

    property real wasTextScale: 1
    property bool wasReduceMotion: false

    function initTestCase() {
        tc.wasTextScale = Appearance.textScale;
        tc.wasReduceMotion = Appearance.reduceMotion;
    }

    function cleanup() {
        Appearance.textScale = tc.wasTextScale;
        Appearance.reduceMotion = tc.wasReduceMotion;
    }

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    function opts(o) {
        return Object.assign({padding: 20, headingWidth: 80, headingHeight: 42, fieldWidth: 280, fieldHeight: 28, gap: 12}, o ?? {});
    }

    function overlaps(h) {
        return h.headingX + h.headingWidth > h.fieldX;
    }

    // ---- the heading's row (Model.headerLayout) --------------------------------------------------------------------------

    function test_headingAtTheStartFieldAtTheEnd() {
        const h = Model.headerLayout(844, opts());
        compare(h.rowY, 20);
        compare(h.rowHeight, 42);
        compare(h.headingX, 20);
        compare(h.headingY, 20);
        compare(h.fieldWidth, 280);
        compare(h.fieldX, 844 - 20 - 280);
        // The field is centred on the heading's row.
        compare(h.fieldY, 20 + 7);
        // The heading has the rest of the row, never under the field.
        compare(h.headingWidth, 844 - 40 - 280 - 12);
        verify(!overlaps(h));
        // The chips start a gap under the row.
        compare(h.chipsY, 20 + 42 + 12);
    }

    function test_aTallerFieldSetsTheRow() {
        const h = Model.headerLayout(844, opts({headingHeight: 30, fieldHeight: 36}));
        compare(h.rowHeight, 36);
        compare(h.fieldY, 20);
        compare(h.headingY, 20 + 3);
    }

    function test_narrowPanelsShrinkTheFieldNotTheHeading() {
        // 640 x 480 output: the panel is 592 wide; a very narrow panel still keeps the heading whole and a field beside it.
        for (const w of [592, 400, 300]) {
            const h = Model.headerLayout(w, opts());
            verify(!overlaps(h), "no overlap at " + w);
            verify(h.headingWidth >= 80, "the heading keeps its width at " + w + ": " + h.headingWidth);
            verify(h.fieldWidth > 0 && h.fieldWidth <= 280, "a field at " + w + ": " + h.fieldWidth);
            compare(h.fieldX + h.fieldWidth, w - 20);
        }
        compare(Model.headerLayout(300, opts()).fieldWidth, 300 - 40 - 12 - 80);
    }

    function test_aLongHeadingEndsWithAnEllipsisAtHalfTheRow() {
        // A translation much longer than "Apps" (R-8.5): the field keeps the other half of the row, the heading elides.
        const h = Model.headerLayout(844, opts({headingWidth: 700}));
        compare(h.fieldWidth, 280);
        verify(!overlaps(h));
        const n = Model.headerLayout(500, opts({headingWidth: 700}));
        compare(n.fieldWidth, Math.floor(500 - 40 - 12 - (500 - 40) / 2));
        verify(!overlaps(n));
        verify(n.headingWidth < 700);
    }

    function test_wholePixels() {
        const h = Model.headerLayout(843, opts({headingWidth: 79.6, headingHeight: 41.3, fieldHeight: 28.2}));
        for (const k of ["rowHeight", "headingY", "headingWidth", "fieldX", "fieldY", "fieldWidth", "chipsY"])
            compare(h[k], Math.round(h[k]), k);
    }

    // ---- the real panel at 1366 x 768 and at 1080 ------------------------------------------------------------------------

    function panelFor(w, hgt) {
        return Model.panelRect(w, hgt, {
            width: Tokens.launcherPanelWidth,
            edgeMargin: Tokens.launcherEdgeMargin,
            heightFraction: Tokens.launcherHeightFraction,
            minHeight: Tokens.launcherMinHeight,
            topFraction: Tokens.launcherTopFraction,
            topOffset: 0,
            bottomClearance: Tokens.launcherBottomClearance
        });
    }

    function gridRows(p) {
        const g = Model.grid(p.w - 2 * Tokens.launcherPadding, {columns: Tokens.launcherColumns, minColumns: Tokens.launcherMinColumns,
            minCellWidth: Tokens.launcherMinCellWidth, cellHeight: Tokens.launcherCellHeight});
        const h = Model.headerLayout(p.w, {
            padding: Tokens.launcherPadding,
            inset: Model.columnInset(g.cellW, Tokens.launcherIconSize),
            headingWidth: heading.implicitWidth,
            headingHeight: heading.implicitHeight,
            fieldWidth: Tokens.launcherFieldWidth,
            fieldHeight: field.implicitHeight,
            gap: Tokens.spacingMd
        });
        verify(!overlaps(h));
        const gridY = h.chipsY + Tokens.launcherChipHeight;
        const gridHeight = p.h - gridY - Tokens.appsBorderWidth - (Tokens.spacingSm + Tokens.launcherGridGap);
        return gridHeight / Tokens.launcherCellHeight;
    }

    function test_thePanelKeepsItsFootprint() {
        // The field moved inside: the panel starts where the field above it started and ends where the panel ended.
        const p = panelFor(1920, 1080);
        compare(p.y, Math.round(1080 * Tokens.launcherTopFraction));
        verify(p.y + p.h <= 1080 - Tokens.launcherBottomClearance);
        verify(Math.abs(p.h - Math.round(1080 * 0.59) - 96) <= 2, "the room of the former field and panel: " + p.h);
    }

    function test_fitsAt1366x768AtEveryTextSize() {
        const p = panelFor(1366, 768);
        compare(p.w, Tokens.launcherPanelWidth);
        verify(p.y + p.h <= 768 - Tokens.launcherBottomClearance);
        for (const scale of [1, 1.3]) {
            Appearance.textScale = scale;
            tryVerify(() => heading.implicitHeight > 0);
            const rows = gridRows(p);
            verify(rows >= 3, "at least three rows of apps under the heading and the chips at " + scale + ": " + rows);
        }
        // Grid columns at the smallest supported screen: all seven.
        compare(Model.grid(p.w - 2 * Tokens.launcherPadding, {columns: Tokens.launcherColumns, minColumns: Tokens.launcherMinColumns,
            minCellWidth: Tokens.launcherMinCellWidth, cellHeight: Tokens.launcherCellHeight}).cols, Tokens.launcherColumns);
    }

    // ---- the heading and the field ---------------------------------------------------------------------------------------

    function test_theHeadingIsFrauncesInThePageRole() {
        tryCompare(HeadingFont, "ready", true, 5000);
        compare(heading.font.family, HeadingFont.family);
        compare(heading.font.pixelSize, Tokens.typographyHeading);
        compare(heading.Accessible.role, Accessible.Heading);
        compare(heading.Accessible.name, "Apps");
    }

    function test_theFieldFillStaysInsideTheA2FillOverlay() {
        // The shared SearchField over the Mist: its fill is the text colour at toolbar.fieldFillOpacity (dark: *Dark), at most the
        // fill the A2 material roles already blend (material.fillOpacity), so "apps label, chip and field text" covers the query.
        verify(Tokens.toolbarFieldFillOpacity <= Tokens.materialFillOpacity);
        verify(Tokens.toolbarFieldFillOpacityDark <= Tokens.materialFillOpacity);
        compare(field.Accessible.role, Accessible.EditableText);
        verify(field.Accessible.searchEdit);
    }

    // UI audit 2026-12-09, 5.7: the grid stood 22 px inside the title and the chips (580 against 558). The heading, the field and
    // the chips stand on the grid's column: the first icon's left edge under the heading's start, the last icon's right edge
    // under the field's end, at every column count.
    function test_theRowAndTheChipsStandOnTheGridColumn() {
        for (const w of [844, 592, 400]) {
            const inner = w - 2 * Tokens.launcherPadding;
            const g = Model.grid(inner, {columns: Tokens.launcherColumns, minColumns: Tokens.launcherMinColumns,
                minCellWidth: Tokens.launcherMinCellWidth, cellHeight: Tokens.launcherCellHeight});
            const inset = Model.columnInset(g.cellW, Tokens.launcherIconSize);
            const h = Model.headerLayout(w, opts({inset: inset}));
            const firstIcon = Tokens.launcherPadding + (g.cellW - Tokens.launcherIconSize) / 2;
            const lastIconEnd = Tokens.launcherPadding + (g.cols - 1) * g.cellW + (g.cellW + Tokens.launcherIconSize) / 2;
            verify(Math.abs(h.headingX - firstIcon) <= 0.5, w + ": the heading over the first icon (" + h.headingX + " / " + firstIcon + ")");
            verify(Math.abs(h.columnX - firstIcon) <= 0.5, w + ": the chips from the first icon");
            verify(Math.abs(h.fieldX + h.fieldWidth - lastIconEnd) <= 0.5, w + ": the field ends over the last icon");
            verify(Math.abs(h.columnX + h.columnWidth - lastIconEnd) <= 0.5, w + ": the chips' row ends there too");
            verify(!overlaps(h), w + ": no overlap");
        }
        compare(Model.columnInset(106, 62), 22);
        compare(Model.columnInset(50, 62), 0, "never outside the cell");
        compare(Model.headerLayout(844, opts()).headingX, 20, "no inset: the padding");
        const text = source("shell/apps/AppsWindow.qml");
        verify(text.indexOf("inset: Model.columnInset(root.controller.tileGrid.cellW, Tokens.launcherIconSize)") > 0, "the window passes the grid's inset, as a list too");
        verify(/x: panel\.header\.columnX - ringRoom/.test(text) && /width: panel\.header\.columnWidth - viewButton\.width - Tokens\.spacingSm \+ 2 \* ringRoom/.test(text), "the chips on the column, up to the View button");
        verify(/id: viewButton[\s\S]{0,120}x: panel\.header\.columnX \+ panel\.header\.columnWidth - width/.test(text), "which ends on it");
    }

    // The chips' labels are running text's size (body), not larger (UI audit 2026-12-09, 5.7).
    function test_theChipsAreAtBodySize() {
        const text = source("shell/apps/AppsChip.qml");
        verify(text.indexOf("font.pixelSize: Tokens.typographyBodySize") > 0);
        verify(text.indexOf("launcherChipTextSize") < 0);
    }

    // ---- AppsWindow's wiring (source) ------------------------------------------------------------------------------------

    function test_oneMistPanelHoldsTheField() {
        const text = source("shell/apps/AppsWindow.qml");
        // One Mist overlay: the panel; no capsule of its own above it.
        compare((text.match(/\bMaterial \{/g) ?? []).length, 1);
        verify(/\bMaterial \{[^}]*mistClass: "overlay"[^}]*radius: Tokens\.radiusPanel/.test(text), "the panel's Mist and corner");
        verify(text.indexOf("searchCapsule") < 0, "no separate search capsule");
        verify(text.indexOf("capsuleFrame") < 0);
        // The blur region is the panel, and a menu while one is open.
        verify(/Region \{\s*id: blur\s*item: frame\s*radius: Tokens\.radiusPanel\s*(?:\/\/[^\n]*\s*)*Region \{\s*item: root\.controller\.menuKey !== "" \? menuLoader : null\s*radius: Tokens\.radiusMenu\s*\}\s*\}/.test(text), "the panel's blur region, and the open menu's");
        // The heading and the field are children of the panel, in its header row.
        const panelAt = text.indexOf("id: panel");
        verify(panelAt > 0);
        const headingAt = text.indexOf("Heading {", panelAt);
        const fieldAt = text.indexOf("SearchField {", panelAt);
        verify(headingAt > panelAt && fieldAt > headingAt, "the heading, then the field, inside the panel");
        verify(/Heading \{[^}]*role: "page"[^}]*text: qsTr\("Apps"\)/.test(text), "the page heading Apps");
        verify(/SearchField \{[^}]*focusRing: fieldFocus\.active/.test(text), "the field's ring for a key's focus only");
        verify(text.indexOf("fieldFocus.pointer = true") > 0, "no ring when Apps opens with the field focused");
        verify(/x: panel\.header\.fieldX/.test(text) && /y: panel\.header\.chipsY - ringRoom/.test(text), "laid out by headerLayout");
    }

    function test_theOpeningRisesAndReduceMotionOnlyFades() {
        const text = source("shell/apps/AppsWindow.qml");
        // Rise, not a scale (the zoom of before is gone).
        verify(!/\bscale:/.test(text), "no scale on the panel");
        verify(text.indexOf("y: Appearance.reduceMotion ? 0 : Tokens.launcherOpenRise * (1 - win.progress)") > 0, "the rise, none under Reduce Motion");
        verify(text.indexOf("opacity: win.progress") > 0, "the fade");
        verify(/Behavior on progress \{[^}]*duration: root\.controller\.gesture\.active \? 0 : Appearance\.duration\(Tokens\.motionNormal\)[^}]*progressMotion\.targetValue > 0 \? Tokens\.motionCurveEnter : Tokens\.motionCurveExit/.test(text),
            "the open eases in on the enter curve, the close leaves on the exit curve (lot D), capped by Appearance.duration");
        // Reduce Motion: the fade lasts at most motion.reducedMax.
        Appearance.reduceMotion = true;
        verify(Appearance.duration(Tokens.motionNormal) <= Tokens.motionReducedMax);
        Appearance.reduceMotion = false;
        compare(Appearance.duration(Tokens.motionNormal), Tokens.motionNormal);
        verify(Tokens.launcherOpenRise > 0 && Tokens.launcherOpenRise <= Tokens.spacingXl);
    }

    // The chips take the focus ring; a cell's selection is the one selection ring (UI audit of 2026-12-12, K11).
    function test_theSharedRingOnChipsAndCells() {
        for (const [path, ring] of [["shell/apps/AppsChip.qml", "FocusRing {"], ["shell/apps/AppsCell.qml", "SelectionRing {"]]) {
            const text = source(path);
            verify(text.indexOf(ring) > 0, path + ": the shared ring");
            verify(text.indexOf("border.color: Appearance.focusRingColor") < 0, path + ": no hand-made ring");
        }
    }

    function test_noMacOSJustificationInTheComments() {
        // R-4.8.4: a comment cites a rule or an ADR, never "as macOS does".
        for (const path of ["shell/apps/AppsWindow.qml", "shell/apps/AppsController.qml", "shell/apps/AppsCell.qml",
                "shell/apps/AppsChip.qml", "shell/apps/AppsGrid.qml", "shell/apps/Model.js", "shell/apps/hidden-entries.sh"]) {
            const text = source(path);
            verify(!/macOS|Launchpad|Spotlight|Apple|Tahoe/.test(text), path);
        }
    }
}
