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
