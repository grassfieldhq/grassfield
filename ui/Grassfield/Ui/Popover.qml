import QtQuick
import QtQuick.Shapes
import QtQuick.Window

// The one popover (docs/design-system.md section 12.10; UI audit of 2026-12-09, T4: the bar's popovers had no common scale,
// corners 12, 18 and 30, two Mist classes): a floating panel of Highland Mist, the panel class at the menu's elevation, the
// floating corner (radius.popover, section 6.1), with an optional tail of popover.tailWidth x popover.tailHeight on one edge
// pointing at what opened it. Its content goes inside, at the popover's size; the host sizes it.
// The tail (`tailEdge` "top", "bottom", "left" or "right"; "none" by default) points at `tailAt`, a position along that edge in
// the popover's coordinates, kept clear of the corners so it never reaches the curve. It is filled with the body's own Mist
// fill and overlaps the body by one device pixel, the rim it has to cover (more doubled the tint: the Dock menu's tail, UI
// audit 2026-11-05). The blur is the host window's: it adds `tail` to its blur region beside the body (`radius`).
Item {
    id: root

    // The edge the tail stands on, or "none".
    property string tailEdge: "none"
    // Where the tail's tip is along its edge (x for top and bottom, y for left and right), in the popover's coordinates.
    property real tailAt: (root.tailEdge === "left" || root.tailEdge === "right" ? root.height : root.width) / 2

    // The body's corner, for the host's blur region.
    readonly property real radius: Tokens.radiusPopover
    // The body (a Material) and the tail, for the host's blur region and for tests.
    readonly property alias body: body
    readonly property alias tail: tail
    // The tip clamped clear of the corners on both sides.
    readonly property bool tailAcross: root.tailEdge === "left" || root.tailEdge === "right"
    readonly property real edgeLength: root.tailAcross ? root.height : root.width
    readonly property real tailTip: Math.max(root.radius + Tokens.popoverTailWidth / 2,
                                             Math.min(root.edgeLength - root.radius - Tokens.popoverTailWidth / 2, root.tailAt))
    readonly property real seam: 1 / Math.max(1, Screen.devicePixelRatio)

    default property alias content: contentLayer.data

    Material {
        id: body
        objectName: "popoverBody"
        anchors.fill: parent
        mistClass: "panel"
        elevation: "menu"
        radius: root.radius
    }

    // The tail: a triangle on the chosen edge, its base along the edge, its tip outwards.
    Shape {
        id: tail
        objectName: "popoverTail"
        readonly property real depth: Tokens.popoverTailHeight + root.seam
        visible: root.tailEdge === "top" || root.tailEdge === "bottom" || root.tailAcross
        x: root.tailEdge === "left" ? -Tokens.popoverTailHeight : root.tailEdge === "right" ? root.width - root.seam : root.tailTip - Tokens.popoverTailWidth / 2
        y: root.tailEdge === "top" ? -Tokens.popoverTailHeight : root.tailEdge === "bottom" ? root.height - root.seam : root.tailTip - Tokens.popoverTailWidth / 2
        width: root.tailAcross ? tail.depth : Tokens.popoverTailWidth
        height: root.tailAcross ? Tokens.popoverTailWidth : tail.depth
        preferredRendererType: Shape.CurveRenderer
        Accessible.ignored: true

        ShapePath {
            strokeWidth: 0
            fillColor: body.fillColor
            // The base's two ends on the body's side, then the tip.
            startX: root.tailEdge === "left" ? tail.width : 0
            startY: root.tailEdge === "top" ? tail.height : 0
            PathLine {
                x: root.tailAcross ? (root.tailEdge === "left" ? tail.width : 0) : tail.width
                y: root.tailAcross ? tail.height : (root.tailEdge === "top" ? tail.height : 0)
            }
            PathLine {
                x: root.tailEdge === "left" ? 0 : root.tailEdge === "right" ? tail.width : tail.width / 2
                y: root.tailEdge === "top" ? 0 : root.tailEdge === "bottom" ? tail.height : tail.height / 2
            }
            PathLine {
                x: root.tailEdge === "left" ? tail.width : 0
                y: root.tailEdge === "top" ? tail.height : 0
            }
        }
    }

    Item {
        id: contentLayer
        anchors.fill: parent
    }
}
