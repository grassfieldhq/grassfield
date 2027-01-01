import QtQuick
import QtTest
import Grassfield.Ui

// Density (cahier des charges R-5.4, ADR-0068 lot 1; docs/specs/ui.md, Density): the tokens marked `density` follow
// Appearance.densityScale, a hit target never goes under density.minHit, and text keeps its size.
TestCase {
    name: "Density"

    // Before any case sets it (the cases run in name order and cleanup() resets the density, so the default is read here).
    function initTestCase() {
        compare(Appearance.density, "comfort", "Comfort is the default");
        compare(Appearance.densityScale, Tokens.densityComfort);
    }

    function cleanup() {
        Appearance.density = "comfort";
        Appearance.textScale = 1;
    }

    function test_theThreeDensities() {
        compare(Tokens.densityComfort, 1);
        compare(Tokens.densityCompact, 0.875);
        compare(Tokens.densityDense, 0.75);
        compare(Tokens.densityMinHit, 24);
        compare(Appearance.densityScale, 1);
        Appearance.density = "compact";
        compare(Appearance.densityScale, 0.875);
        Appearance.density = "dense";
        compare(Appearance.densityScale, 0.75);
        Appearance.density = "something else";
        compare(Appearance.densityScale, 1, "an unknown name is Comfort");
    }

    // The spacing scale of the design system (§ 3): 4, 8, 12, 16, 24, 32 in Comfort, each rounded to a whole pixel.
    function test_theSpacingScaleFollowsDensity() {
        const comfort = [4, 8, 12, 16, 24, 32];
        const now = () => [Tokens.spacingXs, Tokens.spacingSm, Tokens.spacingMd, Tokens.spacingLg, Tokens.spacingXl, Tokens.spacingXxl];
        compare(now(), comfort);
        Appearance.density = "compact";
        compare(now(), comfort.map(v => Math.round(v * 0.875)));
        Appearance.density = "dense";
        compare(now(), [3, 6, 9, 12, 18, 24]);
    }

    // R-5.4.3: a hit target stays 24 or more in Dense.
    function test_aHitTargetNeverGoesUnderTheFloor() {
        for (const d of ["comfort", "compact", "dense"]) {
            Appearance.density = d;
            verify(Tokens.controlButtonHeight >= Tokens.densityMinHit, d + ": " + Tokens.controlButtonHeight);
        }
        Appearance.density = "dense";
        compare(Tokens.controlButtonHeight, 24);
    }

    // The audit of 2026-12-24, A11-11: rows, bars and icons follow the density, not Settings' rows alone (R-5.4.2). [token, Comfort,
    // Compact, Dense].
    function test_rowsBarsAndIconsFollow() {
        const all = [["sidebarRowHeight", 32, 28, 24], ["settingsSidebarItemHeight", 32, 28, 24], ["filesSidebarItemHeight", 32, 28, 24], ["storeSidebarRowHeight", 32, 28, 24],
            ["filesListRowHeight", 20, 18, 17], ["activityRowHeight", 20, 18, 17], ["searchRowHeight", 48, 42, 38], ["searchRowIconSize", 36, 32, 27],
            ["panelCcRowHeight", 34, 30, 26], ["quicksettingsLevelRowHeight", 32, 28, 24], ["filesTabBarHeight", 36, 32, 27], ["filesPathBarHeight", 26, 24, 24],
            ["controlToolIconSize", 20, 18, 16], ["settingsRowHeight", 38, 33, 29], ["menuItemHeight", 24, 24, 24], ["menubarHeight", 24, 24, 24]];
        const at = {comfort: 1, compact: 2, dense: 3};
        for (const d in at) {
            Appearance.density = d;
            for (const t of all)
                compare(Tokens[t[0]], t[at[d]], t[0] + " in " + d);
            // What is drawn inside still fits: the join button in its row, a row's icon in the row, a tab in its bar.
            verify(Tokens.panelCcJoinButton <= Tokens.panelCcRowHeight);
            verify(Tokens.searchRowIconSize < Tokens.searchRowHeight);
            verify(Tokens.filesTabHeight <= Tokens.filesTabBarHeight);
            verify(Tokens.controlToolIconSize < Tokens.densityMinHit);
        }
    }

    // A row never goes under its own line of text, larger text included.
    function test_aRowHoldsItsLine() {
        for (const d of ["comfort", "compact", "dense"]) {
            Appearance.density = d;
            for (const s of [1, 1.15, 1.3]) {
                Appearance.textScale = s;
                for (const t of ["filesListRowHeight", "activityRowHeight", "filesStatusBarHeight", "filesGoRowHeight", "previewInfoRowHeight", "filesPreviewRowHeight"])
                    verify(Tokens[t] >= Tokens.typographyBodyLineHeight, t + " in " + d + " at " + s);
            }
        }
    }

    // Visual audit of January 2027, VQ-030: in Dense a result of Search was 36 tall for its two lines, which touched the selection's
    // ring (and overflowed at a larger Text Size), and its text stayed where the larger icon ended.
    function test_aRowOfTwoLinesHoldsThem() {
        for (const d of ["comfort", "compact", "dense"]) {
            Appearance.density = d;
            compare(Tokens.searchRowTextInset - Tokens.searchRowIconInset - Tokens.searchRowIconSize, Tokens.spacingMd, "the text starts after its icon in " + d);
            for (const s of [1, 1.15, 1.3]) {
                Appearance.textScale = s;
                verify(Tokens.searchRowHeight >= Tokens.typographyBodyLineHeight + Tokens.typographyCalloutLineHeight + 2 * Tokens.spacingXs, d + " at " + s + ": " + Tokens.searchRowHeight);
            }
            Appearance.textScale = 1;
        }
    }

    // Text follows Text Size, never density (docs/design-system.md § 3), the headings and the clock as much as the body.
    function test_textKeepsItsSize() {
        const sizes = () => [Tokens.typographyBodySize, Tokens.typographyHeadlineSize, Tokens.typographyCalloutSize,
                             Tokens.typographyHeading, Tokens.typographyHeadingSmall, Tokens.typographyHeadingLarge,
                             Tokens.typographyClockSize];
        const comfort = [13, 13, 12, 34, 26, 44, 96];
        compare(sizes(), comfort);
        Appearance.density = "dense";
        compare(sizes(), comfort, "density leaves text alone");
        Appearance.textScale = 1.3;
        compare(sizes(), comfort.map(v => Math.round(v * 1.3)), "Text Size scales every text size");
    }
}
