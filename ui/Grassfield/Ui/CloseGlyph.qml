import QtQuick
import QtQuick.Shapes

// The close symbol, drawn once (cahier des charges R-4.9.2: each symbol is drawn once and reused everywhere; R-4.1.3; the UI
// audit of 2026-12-09, section 8.3): the capsule's × (WindowGlyph "close"), two diagonals with round caps in
// `window.capsuleGlyphStroke`, at one of two spans:
// - "regular" (`control.closeSpan`, the default): banners, cards, the Feed, tabs, the Apps delete badge, a toolbar's close;
// - "field" (`control.closeSpanField`): inside a field, a chip or a small filled disc (clear a search, a tag, stop a copy).
// The host gives the ink and keeps the click target at least `density.minHit` (R-5.4.3); it names the button, the symbol is
// ignored by assistive technologies.
Item {
    id: root

    // "regular" or "field".
    property string variant: "regular"
    // The glyph colour of its host, as Icon takes it (a ToolButton's glyphColor; Appearance.glyphTint).
    property color ink: Appearance.glyphTint(root)
    readonly property real span: root.variant === "field" ? Tokens.controlCloseSpanField : Tokens.controlCloseSpan
    readonly property real stroke: Tokens.windowCapsuleGlyphStroke
    readonly property real half: root.span / 2
    readonly property real mid: root.width / 2

    implicitWidth: Math.ceil(root.span + root.stroke)
    implicitHeight: root.implicitWidth
    width: root.implicitWidth
    height: root.implicitHeight
    Accessible.ignored: true

    Shape {
        objectName: "closeSymbol"
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.ink
            strokeWidth: root.stroke
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            startX: root.mid - root.half
            startY: root.mid - root.half
            PathLine {
                x: root.mid + root.half
                y: root.mid + root.half
            }
            PathMove {
                x: root.mid - root.half
                y: root.mid + root.half
            }
            PathLine {
                x: root.mid + root.half
                y: root.mid - root.half
            }
        }
    }
}
