pragma ComponentBehavior: Bound
import QtQuick

// Glass surface (master-prompt 5.5, ADR-0024): the tint, a diffused shadow drawn outside the shape, and the macOS glass
// edge: one device pixel of darker edge outside, one of brighter specular rim inside (stronger along the top).
//
// This item does NOT blur. Blur comes from the compositor: the hosting window must
// declare this item's geometry as its blur region, e.g.
//     BackgroundEffect.blurRegion: Region { item: material; radius: material.radius }
// and only while material.blurActive is true.
Item {
    id: root

    // 0 = opaque, 1 = most transparent. Defaults to the global appearance value.
    property real transparency: Appearance.effectiveTransparency
    property real radius: Tokens.radiusDock
    property bool shadowEnabled: true
    property bool highlightEnabled: true
    property bool borderEnabled: true

    // false: the surface draws nothing of its own (no shadow, fill, rims, edge or grain) and only holds its content: the Dock's
    // horizon line form keeps its tiles in a shelf that is not drawn (cahier des charges R-4.2.6).
    property bool surfaceVisible: true
    // Host contract: request a blur region only when the surface is drawn and not opaque.
    readonly property bool blurActive: transparency > 0 && surfaceVisible
    // Surfaces without text (the Dock shelf) may be more translucent than the A2 clamp allows: an explicit tint alpha
    // (0..1, -1 = from `transparency`) that applies only while the surface is not opaque (Reduce Transparency wins).
    property real tintAlphaOverride: -1
    // Glass class (ADR-0024 section 2): "menu", "notification", "controls", "apps", "gallery" or "widgets" take the class tint, raised to keep
    // the text legible over the backdrop the shell knows for this output (Appearance.glassAlpha); "" keeps the one material
    // tint (Appearance.tintAlpha).
    property string glassClass: ""
    // Highland Mist (cahier des charges § 5.2, docs/design-system.md section 4): a class ("bar", "dock", "sidebar", "panel",
    // "menu", "notification", "overlay", "lock") makes this surface Mist instead of glass: the vegetal tint at the class density
    // (Appearance.mistAlpha), the grain fixed to the screen, the dew rim along the top, a matt one-pixel edge and no specular
    // rim. "" keeps the glass (ADR-0068: lot 1 prototypes Mist on Quick Settings, lot 4 moves every surface and retires glass).
    property string mistClass: ""
    readonly property bool mist: mistClass !== ""
    // The grain shows at the Mist and Light Mist levels; Opaque (Reduce Transparency) and Increase Contrast take it away.
    readonly property bool grainShown: mist && transparency > 0 && !Appearance.increaseContrast
    // Where the surface's top-left corner lies in its window: the grain is laid in window coordinates, so it stays where it is on
    // the screen while the content under it changes. Measured with the backdrop area (measureRect).
    property point windowOrigin: Qt.point(0, 0)
    // The tint colour (a host that adapts its tone to the backdrop sets it: the menu bar's band, Appearance.glassBand). The Mist
    // tint (mist.tintLight, mist.tintDark) is the material tint.
    property color tintColor: Appearance.colors.materialTint
    // The output this surface is shown on (the Screen attached property of its window).
    readonly property string screenName: Screen.name
    // Where the surface lies on that output (output px), for the backdrop under it (G-3 per surface, Appearance.glassAlpha):
    // a host whose window does not cover the output, or whose surface moves without moving itself (a card in a list), sets
    // the area to judge; empty: measured here when the window covers the output (its coordinates are the output's), unknown
    // otherwise (the whole output's range).
    property rect backdropRect: Qt.rect(0, 0, 0, 0)
    property rect measuredRect: Qt.rect(0, 0, 0, 0)
    readonly property rect glassRect: backdropRect.width > 0 ? backdropRect : measuredRect

    // Not while the host gives the area (backdropRect): a surface whose size animates (the Search panel) then costs nothing per
    // frame here. A host that moves a Material by moving an ancestor calls this when the motion ends, or gives backdropRect.
    function measureRect(): void {
        if (root.mist && root.Window.window)
            root.windowOrigin = root.mapToItem(null, 0, 0);
        if (root.backdropRect.width > 0)
            return;
        const w = root.Window.window;
        if (!w || !root.visible || w.width < Screen.width || w.height < Screen.height || root.width <= 0) {
            root.measuredRect = Qt.rect(0, 0, 0, 0);
            return;
        }
        const p = root.mapToItem(null, 0, 0);
        root.measuredRect = Qt.rect(p.x, p.y, root.width, root.height);
    }

    onVisibleChanged: Qt.callLater(root.measureRect)
    onXChanged: Qt.callLater(root.measureRect)
    onYChanged: Qt.callLater(root.measureRect)
    onWidthChanged: Qt.callLater(root.measureRect)
    onHeightChanged: Qt.callLater(root.measureRect)
    Component.onCompleted: Qt.callLater(root.measureRect)
    // Rims (default: the material tokens): the inner specular rim (highlight) and the outer edge (border), each one device
    // pixel wide at every scale. The outer edge is dark in both appearances, the inner rim light.
    property real highlightOpacity: Appearance.dark ? Tokens.materialHighlightOpacity : Tokens.materialHighlightOpacityLight
    // Mist's edge: Forêt at mist.edgeOpacityLight in the light appearance, white at mist.edgeOpacityDark in the dark one, doubled by
    // Increase Contrast; its rim: white at mist.rimOpacityLight / Dark along the top.
    readonly property color mistEdgeColor: Appearance.dark ? Appearance.colors.materialBorder : Tokens.colorBrand.forest
    readonly property real mistEdgeOpacity: (Appearance.dark ? Tokens.mistEdgeOpacityDark : Tokens.mistEdgeOpacityLight) * (Appearance.increaseContrast ? 2 : 1)
    readonly property real mistRimOpacity: Appearance.dark ? Tokens.mistRimOpacityDark : Tokens.mistRimOpacityLight
    // Increase Contrast raises both edges (material.edgeOpacityDark and material.borderOpacity; the dark one by ADR-0039 step 22).
    property real borderOpacity: Appearance.dark ? Math.max(Tokens.materialEdgeOpacityDark, Tokens.materialBorderOpacity) : Tokens.materialBorderOpacity
    property color borderColor: Appearance.dark ? Appearance.colors.shadow : Appearance.colors.materialBorder
    readonly property real hairline: 1 / Math.max(1, Screen.devicePixelRatio)
    readonly property real baseTintAlpha: tintAlphaOverride >= 0 && blurActive ? tintAlphaOverride : (glassClass !== "" ? Appearance.glassAlpha(glassClass, transparency, screenName, glassRect) : Appearance.tintAlpha(transparency))
    // Increase Contrast frosts every glass surface (ADR-0024 G-8); Reduce Transparency has already made it opaque. Mist has its own
    // rule (Appearance.mistAlpha: the class density, Opaque, and mist.contrastBoost).
    readonly property real tintAlpha: mist ? Appearance.mistAlpha(mistClass, transparency, screenName, glassRect) : Appearance.frosted(baseTintAlpha)
    // The tint as drawn: what a piece of the same glass outside the shape (a menu's or a tooltip's tail) fills with.
    readonly property color fillColor: Appearance.withAlpha(root.tintColor, root.tintAlpha)
    // The host window needs this much room around the shape for the shadow.
    readonly property int shadowMargin: Tokens.shadowBlur + Tokens.shadowOffsetY

    default property alias content: contentItem.data

    // Diffused shadow outside the shape, never under the glass: one ShaderEffect over the margin box (shaders/shadow.frag:
    // RectangularShadow's falloff with the shape cut out). No layer: two FBOs and a MultiEffect pass per surface did this
    // before, reallocated on every frame of a size animation (the Search panel's height, audit B-03).
    ShaderEffect {
        id: shadow
        visible: root.surfaceVisible && root.shadowEnabled && root.width > 0 && root.height > 0
        x: -root.shadowMargin
        y: -root.shadowMargin
        width: root.width + 2 * root.shadowMargin
        height: root.height + 2 * root.shadowMargin
        // Uniforms (names match shaders/shadow.frag). The shadow's box, radius and falloff are RectangularShadow's for this
        // blur (qquickrectangularshadow.cpp, antialiased, no spread), so the look is the one of the layers it replaces.
        readonly property real b: Tokens.shadowBlur
        readonly property color color: Appearance.withAlpha(Appearance.colors.shadow, Tokens.shadowOpacity * (0.35 + 0.65 * root.tintAlpha))
        readonly property size boxSize: Qt.size(shadow.width, shadow.height)
        readonly property rect shapeRect: Qt.rect(root.shadowMargin, root.shadowMargin, root.width, root.height)
        readonly property real shapeRadius: Math.max(0, Math.min(root.radius, root.width / 2, root.height / 2))
        readonly property point shadowCentre: Qt.point(root.shadowMargin + root.width / 2, root.shadowMargin + Tokens.shadowOffsetY + root.height / 2)
        readonly property size shadowHalf: Qt.size(root.width / 2 - 0.8 * shadow.b - 1, root.height / 2 - 0.8 * shadow.b - 1)
        readonly property real shadowRadius: Math.min(Math.max(0, root.radius - 0.75 * shadow.b), Math.min(root.width, root.height) / 2 - 0.75 * shadow.b)
        readonly property real shadowBlur: 2.1 * shadow.b + 1
        readonly property rect clipRect: Qt.rect(root.shadowMargin - shadow.b, root.shadowMargin + Tokens.shadowOffsetY - shadow.b, root.width + 2 * shadow.b, root.height + 2 * shadow.b)
        fragmentShader: Qt.resolvedUrl("shaders/shadow.frag.qsb")
    }

    Rectangle {
        visible: root.surfaceVisible
        anchors.fill: parent
        radius: root.radius
        color: root.fillColor
    }

    // Inner specular rim: one device pixel inside the edge, half strength all round and stronger toward the light, the top
    // left (ADR-0024 section 2.5, ADR-0039 step 22): full strength round the top-left corner, fading back to half along the
    // straight parts of the top and left edges.
    Rectangle {
        id: rim
        visible: root.surfaceVisible && root.highlightEnabled && !root.mist
        anchors.fill: parent
        anchors.margins: root.hairline
        radius: Math.max(0, root.radius - root.hairline)
        color: "transparent"
        border.width: root.hairline
        border.color: Appearance.withAlpha(Appearance.colors.materialHighlight, root.highlightOpacity / 2)
    }

    Item {
        id: lightCorner
        visible: root.surfaceVisible && root.highlightEnabled && !root.mist
        width: Math.min(root.radius, root.width / 2)
        height: Math.min(root.radius, root.height / 2)
        clip: true

        Rectangle {
            x: rim.x
            y: rim.y
            width: rim.width
            height: rim.height
            radius: rim.radius
            color: "transparent"
            border.width: root.hairline
            border.color: Appearance.withAlpha(Appearance.colors.materialHighlight, root.highlightOpacity)
        }
    }

    Rectangle {
        id: topLight
        visible: root.surfaceVisible && root.highlightEnabled && !root.mist
        x: lightCorner.width
        y: root.hairline
        width: Math.max(0, root.width - 2 * lightCorner.width)
        height: root.hairline
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: Appearance.withAlpha(Appearance.colors.materialHighlight, root.highlightOpacity)
            }
            GradientStop {
                position: 1
                color: Appearance.withAlpha(Appearance.colors.materialHighlight, 0)
            }
        }
    }

    Rectangle {
        id: leftLight
        visible: root.surfaceVisible && root.highlightEnabled && !root.mist
        x: root.hairline
        y: lightCorner.height
        width: root.hairline
        height: Math.max(0, root.height - 2 * lightCorner.height)
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Appearance.withAlpha(Appearance.colors.materialHighlight, root.highlightOpacity)
            }
            GradientStop {
                position: 1
                color: Appearance.withAlpha(Appearance.colors.materialHighlight, 0)
            }
        }
    }

    // Outer edge: one device pixel (Mist: its matt edge).
    Rectangle {
        objectName: "materialEdge"
        visible: root.surfaceVisible && root.borderEnabled
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.width: root.hairline
        border.color: root.mist ? Appearance.withAlpha(root.mistEdgeColor, root.mistEdgeOpacity) : Appearance.withAlpha(root.borderColor, root.borderOpacity)
    }

    // Mist's grain: one sample of the tile per pixel, in window coordinates (shaders/grain.frag). It never animates.
    Image {
        id: grainTile
        visible: false
        source: Qt.resolvedUrl("textures/mist-grain.png")
        smooth: false
    }

    ShaderEffect {
        id: grainEffect
        objectName: "mistGrain"
        visible: root.surfaceVisible && root.grainShown && root.width > 0 && root.height > 0
        anchors.fill: parent
        readonly property color grainColor: Appearance.dark ? Tokens.mistGrainDark : Tokens.mistGrainLight
        readonly property real strength: Appearance.dark ? Tokens.mistGrainStrengthDark : Tokens.mistGrainStrengthLight
        readonly property size itemSize: Qt.size(grainEffect.width, grainEffect.height)
        readonly property point origin: root.windowOrigin
        readonly property real tile: Tokens.mistGrainTile
        readonly property real radius: Math.max(0, Math.min(root.radius, root.width / 2, root.height / 2))
        readonly property Image grain: grainTile
        fragmentShader: Qt.resolvedUrl("shaders/grain.frag.qsb")
    }

    // Mist's dew rim: one device pixel of white along the top of the shape, round the top corners.
    Item {
        id: dewRim
        objectName: "mistRim"
        visible: root.surfaceVisible && root.mist && root.highlightEnabled
        width: root.width
        height: Math.max(root.radius, 2 * root.hairline)
        clip: true

        Rectangle {
            width: root.width
            height: root.height
            radius: root.radius
            color: "transparent"
            border.width: root.hairline
            border.color: Appearance.withAlpha(Appearance.colors.materialHighlight, root.mistRimOpacity)
        }
    }

    Item {
        id: contentItem
        anchors.fill: parent
    }
}
