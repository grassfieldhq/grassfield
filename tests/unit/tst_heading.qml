import QtQuick
import QtTest
import Grassfield.Ui

// Fraunces headings (cahier des charges R-5.3.2, R-5.3.4, R-5.3.5; docs/design-system.md section 5; ADR-0069): the font ships in
// Grassfield.Ui and loads in any process, a Heading takes the size of its role from the tokens, follows Text Size and never
// density, sets the axes of the tokens with the optical size following the size, reads as a heading, and ends a text too long
// with an ellipsis.
TestCase {
    id: testCase
    name: "Heading"
    width: 600
    height: 200
    visible: true
    when: windowShown

    Component {
        id: headingComponent
        Heading {
            text: "Réglages « Apparence »"
        }
    }

    function cleanup() {
        Appearance.textScale = 1;
        Appearance.density = "comfort";
    }

    function test_theFontShipsWithTheModuleAndLoads() {
        tryCompare(HeadingFont, "ready", true, 5000);
        compare(HeadingFont.family, Tokens.typographyHeadingFamily);
        compare(HeadingFont.family, "Fraunces");
    }

    function test_rolesTakeTheirSizeAndFollowTextSize() {
        const h = createTemporaryObject(headingComponent, testCase);
        compare(h.role, "page");
        compare(h.font.pixelSize, Tokens.typographyHeading);
        h.role = "large";
        compare(h.font.pixelSize, Tokens.typographyHeadingLarge);
        h.role = "small";
        compare(h.font.pixelSize, Tokens.typographyHeadingSmall);
        Appearance.density = "dense";
        compare(h.font.pixelSize, 26, "density leaves a heading's size alone");
        Appearance.textScale = 1.3;
        compare(h.font.pixelSize, Math.round(26 * 1.3), "Text Size scales it");
    }

    function test_theAxesOfTheTokens() {
        tryCompare(HeadingFont, "ready", true, 5000);
        const h = createTemporaryObject(headingComponent, testCase);
        compare(h.font.family, "Fraunces");
        compare(h.font.weight, Tokens.typographyHeadingWeight);
        const axes = h.font.variableAxes;
        compare(axes["wght"], Tokens.typographyHeadingWeight);
        compare(axes["SOFT"], Tokens.typographyHeadingSoft);
        compare(axes["WONK"], Tokens.typographyHeadingWonk);
        compare(axes["opsz"], Tokens.typographyHeading, "the optical size follows the size");
        // Clamped to the font's range.
        compare(HeadingFont.axes(4, 400)["opsz"], Tokens.typographyHeadingOpticalMin);
        compare(HeadingFont.axes(400, 400)["opsz"], Tokens.typographyHeadingOpticalMax);
    }

    function test_aHeadingReadsAsOneAndEllipsises() {
        const h = createTemporaryObject(headingComponent, testCase);
        compare(h.Accessible.role, Accessible.Heading);
        compare(h.Accessible.name, h.text);
        h.width = 60;
        verify(h.truncated, "a title too long ends with an ellipsis");
        compare(h.Accessible.name, "Réglages « Apparence »", "and keeps its whole text as its name");
        compare(Qt.color(h.color), Qt.color(Appearance.colors.text));
    }
}
