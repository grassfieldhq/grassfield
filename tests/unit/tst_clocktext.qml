import QtQuick
import QtTest
import Grassfield.Ui

// The clock role of the heading face (cahier des charges R-5.3.2, R-5.3.4, R-5.3.5; docs/design-system.md section 5; ADR-0068,
// ADR-0069): ClockText draws Fraunces at typography.clockSize and typography.clockWeight with the heading axes (the optical size
// following the size), follows Text Size and never density, and lays its digits out in cells of one width, since the shipped
// Fraunces has no tabular figures: a time never moves sideways as its digits change, and a separator keeps its own advance. It
// is palette-free (the colour is the host's, the lock screen's dark palette whatever the appearance) and its glyphs are ignored
// by assistive technologies (the host names the clock).
TestCase {
    id: testCase
    name: "ClockText"
    width: 800
    height: 300
    visible: true
    when: windowShown

    Component {
        id: clockComponent
        ClockText {
            color: Tokens.colorDark.text
        }
    }

    function cleanup() {
        Appearance.textScale = 1;
        Appearance.density = "comfort";
        Appearance.dark = false;
    }

    function make(text) {
        const c = createTemporaryObject(clockComponent, testCase, {text: text});
        verify(c !== null);
        return c;
    }

    // The drawn glyphs, in order (the Repeater's delegates under the row).
    function glyphs(c) {
        const out = [];
        const stack = [c];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.textFormat !== undefined && it.visible && it.text !== undefined && it.glyph !== undefined)
                out.push(it);
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return out.sort((a, b) => a.x - b.x);
    }

    function test_theHeadingFaceAtTheClockRole() {
        tryCompare(HeadingFont, "ready", true, 5000);
        const c = make("9:41");
        compare(c.pixelSize, Tokens.typographyClockSize);
        compare(Tokens.typographyClockSize, 96);
        compare(Tokens.typographyClockWeight, 400);
        const g = glyphs(c);
        compare(g.length, 4);
        for (const t of g) {
            compare(t.font.family, "Fraunces");
            compare(t.font.pixelSize, Tokens.typographyClockSize);
            compare(t.font.weight, Tokens.typographyClockWeight);
            const axes = t.font.variableAxes;
            compare(axes["wght"], Tokens.typographyClockWeight);
            compare(axes["SOFT"], Tokens.typographyHeadingSoft);
            compare(axes["WONK"], Tokens.typographyHeadingWonk);
            compare(axes["opsz"], Tokens.typographyClockSize, "the optical size follows the size");
            verify(t.Accessible.ignored, "each glyph is ignored; the host names the clock");
        }
        compare(g.map(t => t.text).join(""), "9:41");
    }

    // R-5.3.4: Fraunces' digits are proportional (a "1" is far narrower than a "0"), so each digit takes the widest digit's cell.
    function test_digitsSitInCellsOfOneWidth() {
        tryCompare(HeadingFont, "ready", true, 5000);
        const narrow = make("1:11");
        const wide = make("0:00");
        verify(narrow.cell > 0);
        compare(narrow.implicitWidth, wide.implicitWidth, "the time does not move sideways as its digits change");
        const g = glyphs(narrow);
        compare(g[0].width, narrow.cell);
        compare(g[2].width, narrow.cell);
        compare(g[3].width, narrow.cell);
        verify(g[1].width < narrow.cell, "the separator keeps its own advance: " + g[1].width);
        // Every digit's own advance fits its cell.
        for (let d = 0; d <= 9; d++) {
            const one = make(String(d));
            compare(one.implicitWidth, one.cell, String(d));
        }
        // An hour that gains a digit is one cell wider, no more.
        fuzzyCompare(make("10:00").implicitWidth - make("9:59").implicitWidth, narrow.cell, 0.01);
        // The glyphs are centred in their cells, so the row's width is the cells' and the separator's.
        fuzzyCompare(narrow.implicitWidth, 3 * narrow.cell + g[1].implicitWidth, 0.01);
    }

    // Text Size scales the clock (typography.clockSize is marked textScale); density never does.
    function test_textSizeScalesItDensityNever() {
        const c = make("9:41");
        const before = c.implicitWidth;
        Appearance.density = "dense";
        compare(c.pixelSize, 96, "density leaves the clock alone");
        compare(c.implicitWidth, before);
        Appearance.textScale = 1.3;
        compare(c.pixelSize, Math.round(96 * 1.3), "Text Size scales it");
        // The row lays its glyphs out at the next polish.
        tryVerify(() => c.implicitWidth > before, 1000, "wider: " + c.implicitWidth);
        compare(glyphs(c)[0].font.pixelSize, Math.round(96 * 1.3));
        compare(glyphs(c)[0].font.variableAxes["opsz"], Math.round(96 * 1.3));
    }

    // The clock widget of the Feed (R-5.3.2): a smaller size, shrunk to a width when the time does not fit, never under the body
    // size; the cells follow the drawn size.
    function test_aSmallerSizeFitsAWidth() {
        tryCompare(HeadingFont, "ready", true, 5000);
        const c = createTemporaryObject(clockComponent, testCase, {text: "12:45", pixelSize: Tokens.widgetBigSize});
        verify(c !== null);
        compare(c.drawnSize, Tokens.widgetBigSize, "no width asked: the size asked");
        const natural = c.implicitWidth;
        c.fitWidth = Math.round(natural * 0.6);
        verify(c.drawnSize < Tokens.widgetBigSize, "shrunk: " + c.drawnSize);
        tryVerify(() => c.implicitWidth <= c.fitWidth + 1, 1000, c.implicitWidth + " in " + c.fitWidth);
        const g = glyphs(c);
        compare(g[0].font.pixelSize, c.drawnSize);
        compare(g[0].font.variableAxes["opsz"], c.drawnSize, "the optical size follows the drawn size");
        compare(g[0].width, c.cell);
        c.fitWidth = 1;
        compare(c.drawnSize, Tokens.typographyBodySize, "never under the body size");
        c.fitWidth = natural * 2;
        compare(c.drawnSize, Tokens.widgetBigSize, "room enough: the size asked");
    }

    // Palette-free: the host's colour on every glyph, whatever the appearance.
    function test_theHostsColourWhateverTheAppearance() {
        const c = make("12:05");
        for (const dark of [false, true]) {
            Appearance.dark = dark;
            for (const t of glyphs(c))
                verify(Qt.colorEqual(t.color, Tokens.colorDark.text), (dark ? "dark: " : "light: ") + t.color);
        }
        const src = (() => {
                const xhr = new XMLHttpRequest();
                xhr.open("GET", Qt.resolvedUrl("../../ui/Grassfield/Ui/ClockText.qml"), false);
                xhr.send();
                return xhr.responseText;
            })();
        verify(src.length > 0);
        verify(!/\bAppearance\b/.test(src.replace(/\/\/[^\n]*/g, "")), "ClockText reads nothing of the appearance");
    }
}
