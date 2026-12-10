pragma ComponentBehavior: Bound
import QtQuick

// The clock in the heading face (cahier des charges R-5.3.2, R-5.3.4, R-5.3.5; docs/design-system.md section 5; ADR-0068,
// ADR-0069): Fraunces at the clock role, typography.clockSize (96, following Text Size, never density) and typography.clockWeight
// (400), softness and wonky from the heading tokens, the optical size following the size (HeadingFont.axes). The shipped
// Fraunces has no tabular figures (ADR-0068, checked in lot 1), so the component lays the digits out itself (R-5.3.4): each digit
// 0 to 9 is centred in a cell as wide as the widest digit of the face at that size, so the time never moves sideways as its
// digits change; any other character (the separator) keeps its own advance. One face, no second font. For the lock screen,
// the first run (docs/design-system.md section 5, "Clock") and the clock widget of the Feed, which sets a smaller `pixelSize`
// and a `fitWidth`: the size then shrinks until the time fits that width, never under typography.bodySize.
//
// Palette-free: the host gives `color` (the lock screen draws its dark palette whatever the appearance, ADR-0041 S4,
// tests/security/lock_palette.py), and nothing here reads the appearance. The host names it for assistive technologies; its
// glyphs are ignored one by one.
Item {
    id: root

    property string text: ""
    required property color color
    // The size asked for: the clock role by default.
    property int pixelSize: Tokens.typographyClockSize
    // Above 0: the width the time must fit in; the drawn size shrinks to it (the widget's tile).
    property real fitWidth: 0
    // The time's width at `pixelSize`: every digit in its cell, the other characters at their advance.
    readonly property real naturalWidth: root.widthAt(sizing, root.cellOf(sizing))
    // The size the glyphs are drawn at.
    readonly property int drawnSize: root.fitWidth > 0 && root.naturalWidth > root.fitWidth ? Math.max(Tokens.typographyBodySize, Math.floor(root.pixelSize * root.fitWidth / root.naturalWidth)) : root.pixelSize
    readonly property var axes: HeadingFont.axes(root.drawnSize, Tokens.typographyClockWeight)
    // The widest digit's advance at the drawn size and these axes: the cell of every digit.
    readonly property real cell: root.cellOf(metrics)

    function cellOf(m: FontMetrics): real {
        void m.font;
        let widest = 0;
        for (let d = 0; d <= 9; d++)
            widest = Math.max(widest, m.advanceWidth(String(d)));
        return Math.ceil(widest);
    }

    function widthAt(m: FontMetrics, cell: real): real {
        void m.font;
        let w = 0;
        for (let i = 0; i < root.text.length; i++) {
            const c = root.text.charAt(i);
            w += root.isDigit(c) ? cell : m.advanceWidth(c);
        }
        return w;
    }

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    function isDigit(c: string): bool {
        return c.length === 1 && c >= "0" && c <= "9";
    }

    FontMetrics {
        id: metrics
        font.family: HeadingFont.family
        font.pixelSize: root.drawnSize
        font.weight: Tokens.typographyClockWeight
        font.variableAxes: root.axes
    }

    // The face at the size asked for, to measure the time before it is fitted.
    FontMetrics {
        id: sizing
        font.family: HeadingFont.family
        font.pixelSize: root.pixelSize
        font.weight: Tokens.typographyClockWeight
        font.variableAxes: HeadingFont.axes(root.pixelSize, Tokens.typographyClockWeight)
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
                font.pixelSize: root.drawnSize
                font.weight: Tokens.typographyClockWeight
                font.variableAxes: root.axes
                Accessible.ignored: true
            }
        }
    }
}
