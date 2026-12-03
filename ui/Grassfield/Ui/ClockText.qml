pragma ComponentBehavior: Bound
import QtQuick

// The clock in the heading face (cahier des charges R-5.3.2, R-5.3.4, R-5.3.5; docs/design-system.md section 5; ADR-0068,
// ADR-0069): Fraunces at the clock role, typography.clockSize (96, following Text Size, never density) and typography.clockWeight
// (400), softness and wonky from the heading tokens, the optical size following the size (HeadingFont.axes). The shipped
// Fraunces has no tabular figures (ADR-0068, checked in lot 1), so the component lays the digits out itself (R-5.3.4): each digit
// 0 to 9 is centred in a cell as wide as the widest digit of the face at that size, so the time never moves sideways as its
// digits change; any other character (the separator) keeps its own advance. One face, no second font. For the lock screen and
// the first run (docs/design-system.md section 5, "Clock").
//
// Palette-free: the host gives `color` (the lock screen draws its dark palette whatever the appearance, ADR-0041 S4,
// tests/security/lock_palette.py), and nothing here reads the appearance. The host names it for assistive technologies; its
// glyphs are ignored one by one.
Item {
    id: root

    property string text: ""
    required property color color
    readonly property int pixelSize: Tokens.typographyClockSize
    readonly property var axes: HeadingFont.axes(root.pixelSize, Tokens.typographyClockWeight)
    // The widest digit's advance at this size and these axes: the cell of every digit.
    readonly property real cell: {
        void metrics.font;
        let widest = 0;
        for (let d = 0; d <= 9; d++)
            widest = Math.max(widest, metrics.advanceWidth(String(d)));
        return Math.ceil(widest);
    }

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    function isDigit(c: string): bool {
        return c.length === 1 && c >= "0" && c <= "9";
    }

    FontMetrics {
        id: metrics
        font.family: HeadingFont.family
        font.pixelSize: root.pixelSize
        font.weight: Tokens.typographyClockWeight
        font.variableAxes: root.axes
    }

    Row {
        id: row

        Repeater {
            model: root.text.length

            // One glyph: a digit centred in its cell, any other character at its own advance.
            Text {
                required property int index
                readonly property string glyph: root.text.charAt(index)
                readonly property bool digit: root.isDigit(glyph)
                textFormat: Text.PlainText
                text: glyph
                width: digit ? root.cell : implicitWidth
                horizontalAlignment: Text.AlignHCenter
                color: root.color
                font.family: HeadingFont.family
                font.pixelSize: root.pixelSize
                font.weight: Tokens.typographyClockWeight
                font.variableAxes: root.axes
                Accessible.ignored: true
            }
        }
    }
}
