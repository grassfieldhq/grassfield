import QtQuick
import QtQuick.Shapes
import QtQuick.Window

// The one popover (docs/design-system.md section 12.10; UI audit of 2026-12-09, T4: the bar's popovers had no common scale,
// corners 12, 18 and 30, two Mist classes): a floating panel of Highland Mist, the panel class at the menu's elevation, the
// floating corner (radius.popover, section 6.1), with an optional tail of popover.tailWidth x popover.tailHeight on one edge
// pointing at what opened it. Its content goes inside, at the popover's size; the host sizes it.
// The tail (`tailEdge` "top", "bottom", "left" or "right"; "none" by default) points at `tailAt`, a position along that edge in
// the popover's coordinates, kept clear of the corners so it never reaches the curve. With a tail, the body and the tail are ONE
// shape (`outline`): one path filled once with the body's Mist tint and edged once with its matt edge, so no row is tinted twice
// where the two meet and the edge runs on round the tail (UI audit of 2026-12-12, P11: a tail laid over the body by one device
// pixel tinted that row twice). The Material then keeps the shadow, the grain and, unless the tail is on top, the dew rim; with
// a tail on top the rim follows the outline's top, round the tail. Without a tail the Material draws everything as before.
// The tail's box (`tail`) is on the device grid (PixelGrid, ADR-0073), its size whole device pixels; the blur is the host
// window's: it adds `tailSteps` to its blur region beside the body (`radius`).
Item {
    id: root

    // The edge the tail stands on, or "none".
    property string tailEdge: "none"
    // Where the tail's tip is along its edge (x for top and bottom, y for left and right), in the popover's coordinates.
    property real tailAt: (root.tailEdge === "left" || root.tailEdge === "right" ? root.height : root.width) / 2

    // Inside an app's window, where the compositor blurs nothing between it and what it covers: the Mist over the window's paper, so
    // the text under it never shows through (AlertFrame's `paper`, section 12.10).
    property bool paper: false

    // A popover's Mist class, elevation, corner (the host's blur region takes it) and tail, or those of the other surfaces with a
    // tail: the Dock's menu and its folder panel.
    property string mistClass: "panel"
    property string elevation: "menu"
    property real radius: Tokens.radiusPopover
    property real tailBase: Tokens.popoverTailWidth
    property real tailDepth: Tokens.popoverTailHeight
    // The body (a Material), the tail's box and the one shape, for the host's blur region and for tests.
    readonly property alias body: body
    readonly property alias tail: tail
    readonly property alias outline: outline
    readonly property bool hasTail: root.tailEdge === "top" || root.tailEdge === "bottom" || root.tailAcross
    // The body and the tail are drawn as one shape (`outline`).
    readonly property bool drawsShape: root.hasTail || root.paper
    // The tip clamped clear of the corners on both sides.
    readonly property bool tailAcross: root.tailEdge === "left" || root.tailEdge === "right"
    readonly property real edgeLength: root.tailAcross ? root.height : root.width
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real seam: PixelGrid.hairline(root.pixelRatio)
    // The tail's size in whole device pixels (19 x 13 is 23.75 x 16.25 at 1.25): its tip and its base ends land on pixel edges.
    readonly property real tailWidth: PixelGrid.snap(root.tailBase, root.pixelRatio)
    readonly property real tailHeight: PixelGrid.snap(root.tailDepth, root.pixelRatio)
    readonly property real tailTip: Math.max(root.radius + root.tailWidth / 2,
                                             Math.min(root.edgeLength - root.radius - root.tailWidth / 2, root.tailAt))
    // Where the tail's base starts along its edge, on the device grid and still clear of both corners.
    readonly property real tailStart: Math.max(PixelGrid.snapUp(root.radius, root.pixelRatio),
                                               Math.min(PixelGrid.snapDown(root.edgeLength - root.radius - root.tailWidth, root.pixelRatio),
                                                        PixelGrid.snap(root.tailTip - root.tailWidth / 2, root.pixelRatio)))

    // The outline of the body and its tail as an SVG path, `inset` logical pixels inside the shape (0: the shape itself, filled;
    // half a stroke: the centre line of a stroke that lies wholly inside, as the Material's edge does). `topOnly`: the part along
    // the top edge only, from the end of the left corner's curve to the end of the right one (the dew rim). Built in a frame
    // where the tail stands on top (u along the tail's edge, v across), then turned onto the real edge.
    function outlinePath(inset: real, topOnly: bool): string {
        const W = root.width, H = root.height;
        if (W <= 0 || H <= 0)
            return "";
        const edge = root.tailEdge;
        const L = root.tailAcross ? H : W;
        const D = root.tailAcross ? W : H;
        const d = inset;
        const r = Math.max(0, Math.min(root.radius, L / 2, D / 2));
        const ri = Math.max(0, r - d);
        const map = (u, v) => edge === "bottom" ? [u, H - v] : edge === "left" ? [v, u] : edge === "right" ? [W - v, u] : [u, v];
        // The frame's turn keeps or reverses the path's direction: a corner's sweep follows.
        const sweep = edge === "bottom" || edge === "left" ? 0 : 1;
        const pt = (u, v) => {
            const p = map(u, v);
            return p[0] + " " + p[1];
        };
        const arc = (u, v) => " A " + ri + " " + ri + " 0 0 " + sweep + " " + pt(u, v);
        let s = topOnly ? "M " + pt(d, r) + arc(r, d) : "M " + pt(r, d);
        if (root.hasTail) {
            // The tail's sides moved `d` inwards, met with the top edge moved `d` down (a = half the base, h = the depth).
            const a = root.tailWidth / 2, h = root.tailHeight, tx = root.tailStart + a;
            const len = Math.sqrt(a * a + h * h);
            const along = (d * len - a * d) / h;
            s += " L " + pt(tx - a + along, d) + " L " + pt(tx, -h + d * len / a) + " L " + pt(tx + a - along, d);
        }
        s += " L " + pt(L - r, d) + arc(L - d, r);
        if (topOnly)
            return s;
        s += " L " + pt(L - d, D - r) + arc(L - r, D - d) + " L " + pt(r, D - d) + arc(d, D - r) + " L " + pt(d, r) + arc(r, d) + " Z";
        return s;
    }

    default property alias content: contentLayer.data

    Material {
        id: body
        objectName: "popoverBody"
        anchors.fill: parent
        mistClass: root.mistClass
        elevation: root.elevation
        radius: root.radius
        // With a tail or over paper the one shape fills and edges the body (and rims it when the tail is on top).
        fillEnabled: !root.drawsShape
        borderEnabled: !root.drawsShape
        highlightEnabled: root.tailEdge !== "top" && !root.paper
    }

    // The tail's box: where the tail stands outside the body (and the one device pixel of the body under its base), on the device
    // grid. It draws nothing: the outline does.
    Item {
        id: tail
        objectName: "popoverTail"
        readonly property real depth: root.tailHeight + root.seam
        visible: root.hasTail
        x: root.tailEdge === "left" ? -root.tailHeight : root.tailEdge === "right" ? root.width - root.seam : root.tailStart
        y: root.tailEdge === "top" ? -root.tailHeight : root.tailEdge === "bottom" ? root.height - root.seam : root.tailStart
        width: root.tailAcross ? tail.depth : root.tailWidth
        height: root.tailAcross ? root.tailWidth : tail.depth
    }

    // The tail for the host's blur region: a region is made of rectangles, so one per logical pixel of its depth, each as long as
    // the triangle is there. Its box blurred what stands on both sides of the tip (audit of January 2027, VQ-076).
    property var tailSteps: []
    Repeater {
        model: root.hasTail && !root.paper ? Math.ceil(root.tailHeight) : 0
        onCountChanged: root.tailSteps = Array.from({length: count}, (_, i) => itemAt(i))

        Item {
            id: step
            required property int index
            // From the body (0) to the tip; the length half way through the step.
            readonly property real end: Math.min(root.tailHeight, step.index + 1)
            readonly property real half: root.tailWidth / 2 * (1 - (step.index + step.end) / 2 / root.tailHeight)
            readonly property real start: Math.round(root.tailStart + root.tailWidth / 2 - step.half)
            readonly property real length: Math.round(root.tailStart + root.tailWidth / 2 + step.half) - step.start
            x: root.tailEdge === "left" ? -step.end : root.tailEdge === "right" ? root.width + step.index : step.start
            y: root.tailEdge === "top" ? -step.end : root.tailEdge === "bottom" ? root.height + step.index : step.start
            width: root.tailAcross ? step.end - step.index : step.length
            height: root.tailAcross ? step.length : step.end - step.index
        }
    }

    // The window's paper under the Mist (`paper`), in the same shape.
    Shape {
        objectName: "popoverPaper"
        anchors.fill: parent
        visible: root.paper && body.surfaceVisible
        preferredRendererType: Shape.CurveRenderer
        Accessible.ignored: true

        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: Appearance.colors.windowBackground
            PathSvg {
                path: root.paper ? root.outlinePath(0, false) : ""
            }
        }
    }

    // The body and the tail in one shape: one fill, one matt edge (one device pixel inside the outline), and the dew rim round the
    // top when the tail is there.
    Shape {
        id: outline
        objectName: "popoverOutline"
        anchors.fill: parent
        visible: root.drawsShape && body.surfaceVisible
        preferredRendererType: Shape.CurveRenderer
        Accessible.ignored: true

        ShapePath {
            id: fillPath
            objectName: "popoverFill"
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: body.fillColor
            PathSvg {
                path: root.drawsShape ? root.outlinePath(0, false) : ""
            }
        }

        ShapePath {
            id: edgePath
            objectName: "popoverEdge"
            strokeWidth: root.seam
            strokeColor: Appearance.withAlpha(body.mistEdgeColor, body.mistEdgeOpacity)
            fillColor: "transparent"
            joinStyle: ShapePath.MiterJoin
            PathSvg {
                path: root.drawsShape ? root.outlinePath(root.seam / 2, false) : ""
            }
        }

        ShapePath {
            id: rimPath
            objectName: "popoverRim"
            strokeWidth: root.tailEdge === "top" || root.paper ? root.seam : -1
            strokeColor: Appearance.withAlpha(Appearance.colors.materialHighlight, body.mistRimOpacity)
            fillColor: "transparent"
            joinStyle: ShapePath.MiterJoin
            capStyle: ShapePath.FlatCap
            PathSvg {
                path: root.tailEdge === "top" || root.paper ? root.outlinePath(root.seam / 2, true) : ""
            }
        }
    }

    Item {
        id: contentLayer
        anchors.fill: parent
    }
}
