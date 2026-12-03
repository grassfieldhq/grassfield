import QtQuick
import QtQuick.Shapes

// The symbol of a capsule button (WindowControls; cahier des charges R-4.1.3, R-4.1.7; docs/design-system.md, the Capsule
// component): × (close), − (minimize), a square (zoom) or the full-screen arrows (zoom with Option/Alt held), stroked in `ink`
// on a `window.capsuleGlyphSize` box with `window.capsuleGlyphStroke` and round caps. Each button is told apart by its symbol,
// never by colour alone. Drawn as paths (the box sits on whole pixels; a stroke has no box of its own to fall between them).
// The compositor plugin's titlebar draws the same symbols (compositor/src/core/TitlebarLayout.cpp glyphMask).
Item {
    id: root

    // "close", "minimize", "zoom" or "arrows".
    property string kind: "close"
    property color ink: Appearance.colors.text
    readonly property real box: Tokens.windowCapsuleGlyphSize
    readonly property real stroke: Tokens.windowCapsuleGlyphStroke
    // The strokes' ends stay inside the box (half a stroke in from its edges), as the plugin's mask keeps its round caps.
    readonly property real lo: root.stroke / 2
    readonly property real hi: root.box - root.stroke / 2

    width: root.box
    height: root.box

    // × : the box's two diagonals.
    Shape {
        objectName: "closeSymbol"
        anchors.fill: parent
        visible: root.kind === "close"
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.ink
            strokeWidth: root.stroke
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            startX: root.lo
            startY: root.lo
            PathLine {
                x: root.hi
                y: root.hi
            }
            PathMove {
                x: root.lo
                y: root.hi
            }
            PathLine {
                x: root.hi
                y: root.lo
            }
        }
    }

    // − : one bar across the box.
    Shape {
        objectName: "minimizeSymbol"
        anchors.fill: parent
        visible: root.kind === "minimize"
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.ink
            strokeWidth: root.stroke
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            startX: root.lo
            startY: root.box / 2
            PathLine {
                x: root.hi
                y: root.box / 2
            }
        }
    }

    // The square of zoom: the box's outline, its corners rounded by the stroke.
    Shape {
        objectName: "zoomSymbol"
        anchors.fill: parent
        visible: root.kind === "zoom"
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.ink
            strokeWidth: root.stroke
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            startX: root.lo
            startY: root.lo
            PathLine {
                x: root.hi
                y: root.lo
            }
            PathLine {
                x: root.hi
                y: root.hi
            }
            PathLine {
                x: root.lo
                y: root.hi
            }
            PathLine {
                x: root.lo
                y: root.lo
            }
        }
    }

    // Full-screen arrows: two triangles pointing at opposite corners.
    Shape {
        objectName: "arrows"
        visible: root.kind === "arrows"
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: root.ink
            strokeColor: "transparent"
            startX: 0
            startY: root.box
            PathLine {
                x: 0
                y: root.box / 2
            }
            PathLine {
                x: root.box / 2
                y: root.box
            }
        }
        ShapePath {
            fillColor: root.ink
            strokeColor: "transparent"
            startX: root.box
            startY: 0
            PathLine {
                x: root.box
                y: root.box / 2
            }
            PathLine {
                x: root.box / 2
                y: 0
            }
        }
    }
}
