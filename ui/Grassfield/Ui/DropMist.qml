pragma ComponentBehavior: Bound
import QtQuick
import "DropPath.js" as DropPath

// Highland Mist in the shape of the In Progress capsule's drop (owner decisions Q-190, Q-191; ADR-0126; docs/design-system.md section
// 8): the capsule, its foot under the menu bar, the neck between them and the small drop beside it, one tint without a seam
// (shaders/drop.frag). The host lays it over its popup, gives the shapes DropPath.js answers, and draws the shadow, the grain and what
// the capsule says with a Material whose own fill is off, of the same class: `color` is that Material's fillColor.
ShaderEffect {
    id: root

    // {body, foot, necks} of DropPath.shapeAt, in this item's coordinates.
    required property var shape
    // The same for the small drop beside it, or null.
    property var beside: null
    property color color
    // The Mist's edge while the shape moves; at rest the Material's own takes its place.
    property color edge: "transparent"
    // The bar's lower edge: nothing is drawn above it.
    property real ceiling: 0
    property real hairline: 1

    readonly property var parts: root.shape.necks.concat(root.beside ? root.beside.necks : [])
    readonly property size boxSize: Qt.size(root.width, root.height)
    readonly property rect body: Qt.rect(root.shape.body.x, root.shape.body.y, root.shape.body.w, root.shape.body.h)
    readonly property real bodyRadius: root.shape.body.r
    readonly property rect side: root.beside ? Qt.rect(root.beside.body.x, root.beside.body.y, root.beside.body.w, root.beside.body.h) : Qt.rect(0, 0, 0, 0)
    readonly property real sideRadius: root.beside ? root.beside.body.r : 0
    readonly property vector3d foot: Qt.vector3d(root.shape.foot.x, root.shape.foot.y, root.shape.foot.r)
    readonly property vector4d neckA: root.ends(0)
    readonly property vector3d neckARadii: root.radii(0)
    readonly property vector4d neckB: root.ends(1)
    readonly property vector3d neckBRadii: root.radii(1)
    readonly property vector4d neckC: root.ends(2)
    readonly property vector3d neckCRadii: root.radii(2)
    // Two parts at rest do not reach for each other.
    readonly property real melt: root.parts.length > 0 || root.shape.foot.r > 0 ? DropPath.MELT : 0

    function ends(i: int): vector4d {
        const n = root.parts[i];
        return n ? Qt.vector4d(n.ax, n.ay, n.bx, n.by) : Qt.vector4d(0, 0, 0, 0);
    }
    function radii(i: int): vector3d {
        const n = root.parts[i];
        return n ? Qt.vector3d(n.ra, n.rb, n.pinch) : Qt.vector3d(0, 0, 0);
    }

    fragmentShader: Qt.resolvedUrl("shaders/drop.frag.qsb")
}
