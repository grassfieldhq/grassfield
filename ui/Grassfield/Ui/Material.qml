pragma ComponentBehavior: Bound
import QtQuick

// A surface of Highland Mist (cahier des charges § 5.2, R-4.4.1, R-5.2.1; docs/design-system.md sections 4 and 7; ADR-0068), the
// only translucent material: the vegetal tint at its class density, a diffused shadow outside the shape (the elevation of
// section 7), the grain fixed to the screen, the dew rim along the top and a matt one-pixel edge. It diffuses; it never
// refracts, lenses or shines.
//
// This item does NOT blur. Blur comes from the compositor: the hosting window must
// declare this item's geometry as its blur region, e.g.
//     BackgroundEffect.blurRegion: Region { item: material; radius: material.radius }
// and only while material.blurActive is true.
//
// Every surface names its class (`mistClass`). Lot 6 (R12): a Material with no class is the glass that shell/security still
// draws until its security review (the one material tint, or `glassClass` "menu"; specular rims and a dark edge); nothing else
// may use it (tests/unit/tst_glassclasses.qml), and it goes in lot 6.
Item {
    id: root

    // 0 = opaque, 1 = most transparent. Defaults to the global appearance value.
    property real transparency: Appearance.effectiveTransparency
    property real radius: Tokens.radiusDock
    property bool shadowEnabled: true
    // The rim along the top: Mist's dew rim (the lot 6 glass: its specular rims).
    property bool highlightEnabled: true
    // The one-pixel edge round the shape: Mist's matt edge (the lot 6 glass: its dark edge).
    property bool borderEnabled: true

    // false: the surface draws nothing of its own (no shadow, fill, rims, edge or grain) and only holds its content: the Dock's
    // horizon line form keeps its tiles in a shelf that is not drawn (cahier des charges R-4.2.6).
    property bool surfaceVisible: true
    // Host contract: request a blur region only when the surface is drawn and not opaque.
    readonly property bool blurActive: transparency > 0 && surfaceVisible
    // A host's own tint alpha (0..1, -1 = the class's own): the menu bar's band, which adapts its tone to the strip under it
    // (Appearance.mistBand). It applies only while the surface is not opaque (Reduce Transparency wins) and is raised by Increase
    // Contrast as every Mist is (Appearance.mistRaised).
    property real tintAlphaOverride: -1
    // The Mist class (docs/design-system.md section 4.3): "bar" (the menu bar), "dock" (the Dock's shelf and veil), "sidebar",
    // "panel" (panels, sheets, alerts, popovers, Quick Settings, the OSD, desktop widgets), "menu" (menus, tooltips, small text
    // plates), "notification" (banners, Le Fil), "overlay" (the Overview, the Apps panel, Search) or "lock". Its tint: the class
    // density at the level (Appearance.mistAlpha), never under the alpha that keeps its text legible over the backdrop.
    property string mistClass: ""
    readonly property bool mist: mistClass !== ""
    // Lot 6 only (shell/security's safe mode card): the glass class of a Material with no Mist class (Appearance.glassAlpha).
    property string glassClass: ""
    // The shadow (docs/design-system.md section 7): "menu" (menus and popovers: 0 18 44 at 24 %), "alert" (alerts and sheets:
    // 0 30 80 at 32 %), "notification" (banners: 0 12 32 at 20 %), or "" (every other surface: shadow.blur, shadow.offsetY and
    // shadow.opacity, lighter on a clearer surface). A menu and a notification take theirs by class; a popover or an alert of
    // the panel class names it.
    property string elevation: mistClass === "menu" ? "menu" : mistClass === "notification" ? "notification" : ""
    readonly property int shadowBlur: elevation === "menu" ? Tokens.shadowMenuBlur : elevation === "alert" ? Tokens.shadowAlertBlur
        : elevation === "notification" ? Tokens.shadowNotificationBlur : Tokens.shadowBlur
    readonly property int shadowOffsetY: elevation === "menu" ? Tokens.shadowMenuOffsetY : elevation === "alert" ? Tokens.shadowAlertOffsetY
        : elevation === "notification" ? Tokens.shadowNotificationOffsetY : Tokens.shadowOffsetY
    readonly property real shadowOpacity: elevation === "menu" ? Tokens.shadowMenuOpacity : elevation === "alert" ? Tokens.shadowAlertOpacity
        : elevation === "notification" ? Tokens.shadowNotificationOpacity : Tokens.shadowOpacity * (0.35 + 0.65 * root.tintAlpha)
    // The grain shows at the Mist and Light Mist levels; Opaque (Reduce Transparency) and Increase Contrast take it away.
    readonly property bool grainShown: mist && transparency > 0 && !Appearance.increaseContrast
    // Where the surface's top-left corner lies in its window: the grain is laid in window coordinates, so it stays where it is on
    // the screen while the content under it changes. Measured with the backdrop area (measureRect).
    property point windowOrigin: Qt.point(0, 0)
    // The tint colour: the material tint, which is the Mist tint (mist.tintLight, mist.tintDark). A host that adapts its tone to
    // the backdrop sets it (the menu bar's band: the tint of its tone, Appearance.mistBand).
    property color tintColor: Appearance.colors.materialTint
    // The output this surface is shown on (the Screen attached property of its window).
    readonly property string screenName: Screen.name
    // Where the surface lies on that output (output px), for the backdrop under it (the legibility floor, Appearance.mistAlpha):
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
    // Mist's edge: Forêt at mist.edgeOpacityLight in the light appearance, white at mist.edgeOpacityDark in the dark one, doubled by
    // Increase Contrast; its rim: white at mist.rimOpacityLight / Dark along the top.
    readonly property color mistEdgeColor: Appearance.dark ? Appearance.colors.materialBorder : Tokens.colorBrand.forest
    readonly property real mistEdgeOpacity: (Appearance.dark ? Tokens.mistEdgeOpacityDark : Tokens.mistEdgeOpacityLight) * (Appearance.increaseContrast ? 2 : 1)
    readonly property real mistRimOpacity: Appearance.dark ? Tokens.mistRimOpacityDark : Tokens.mistRimOpacityLight
    // One device pixel at every scale: the rim and the edge.
    readonly property real hairline: 1 / Math.max(1, Screen.devicePixelRatio)
    // The tint alpha: the class's (Appearance.mistAlpha), or the host's own raised as Mist is; the lot 6 glass: its own, frosted
    // by Increase Contrast.
    readonly property real tintAlpha: root.mist
        ? (root.tintAlphaOverride >= 0 && root.blurActive ? Appearance.mistRaised(root.tintAlphaOverride, root.transparency) : Appearance.mistAlpha(root.mistClass, root.transparency, root.screenName, root.glassRect))
        : Appearance.frosted(root.tintAlphaOverride >= 0 && root.blurActive ? root.tintAlphaOverride : Appearance.glassAlpha(root.glassClass, root.transparency, root.screenName, root.glassRect))
    // The tint as drawn: what a piece of the same Mist outside the shape (a menu's or a tooltip's tail) fills with.
    readonly property color fillColor: Appearance.withAlpha(root.tintColor, root.tintAlpha)
    // The host window needs this much room around the shape for the shadow.
    readonly property int shadowMargin: root.shadowBlur + root.shadowOffsetY

    default property alias content: contentItem.data

    // Lot 6 (R12): the edge and the rims of the glass that shell/security still draws (a Material with no Mist class). Its dark
    // edge (material.edgeOpacityDark, material.borderOpacity; Increase Contrast raises both) and its inner specular rim
    // (material.highlightOpacity, material.highlightOpacityLight) go with it in lot 6.
    QtObject {
        id: glassOfLot6
        readonly property real rimOpacity: Appearance.dark ? Tokens.materialHighlightOpacity : Tokens.materialHighlightOpacityLight
        readonly property real edgeOpacity: Appearance.dark ? Math.max(Tokens.materialEdgeOpacityDark, Tokens.materialBorderOpacity) : Tokens.materialBorderOpacity
        readonly property color edgeColor: Appearance.dark ? Appearance.colors.shadow : Appearance.colors.materialBorder
        readonly property bool rimShown: root.surfaceVisible && root.highlightEnabled && !root.mist
    }

    // Diffused shadow outside the shape, never under the surface: one ShaderEffect over the margin box (shaders/shadow.frag:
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
        // blur (qquickrectangularshadow.cpp, antialiased, no spread), at the elevation's blur, drop and opacity.
        readonly property real b: root.shadowBlur
        readonly property color color: Appearance.withAlpha(Appearance.colors.shadow, root.shadowOpacity)
        readonly property size boxSize: Qt.size(shadow.width, shadow.height)
        readonly property rect shapeRect: Qt.rect(root.shadowMargin, root.shadowMargin, root.width, root.height)
        readonly property real shapeRadius: Math.max(0, Math.min(root.radius, root.width / 2, root.height / 2))
        readonly property point shadowCentre: Qt.point(root.shadowMargin + root.width / 2, root.shadowMargin + root.shadowOffsetY + root.height / 2)
        readonly property size shadowHalf: Qt.size(root.width / 2 - 0.8 * shadow.b - 1, root.height / 2 - 0.8 * shadow.b - 1)
        readonly property real shadowRadius: Math.min(Math.max(0, root.radius - 0.75 * shadow.b), Math.min(root.width, root.height) / 2 - 0.75 * shadow.b)
        readonly property real shadowBlur: 2.1 * shadow.b + 1
        readonly property rect clipRect: Qt.rect(root.shadowMargin - shadow.b, root.shadowMargin + root.shadowOffsetY - shadow.b, root.width + 2 * shadow.b, root.height + 2 * shadow.b)
        fragmentShader: Qt.resolvedUrl("shaders/shadow.frag.qsb")
    }

    Rectangle {
        visible: root.surfaceVisible
        anchors.fill: parent
        radius: root.radius
        color: root.fillColor
    }

    // Lot 6, the glass's inner specular rim: one device pixel inside the edge, half strength all round and stronger toward the
    // top left. Never on Mist (R-4.4.1: no specular reflection).
    Rectangle {
        id: rim
        visible: glassOfLot6.rimShown
        anchors.fill: parent
        anchors.margins: root.hairline
        radius: Math.max(0, root.radius - root.hairline)
        color: "transparent"
        border.width: root.hairline
        border.color: Appearance.withAlpha(Appearance.colors.materialHighlight, glassOfLot6.rimOpacity / 2)
    }

    Item {
        id: lightCorner
        visible: glassOfLot6.rimShown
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
            border.color: Appearance.withAlpha(Appearance.colors.materialHighlight, glassOfLot6.rimOpacity)
        }
    }

    Rectangle {
        id: topLight
        visible: glassOfLot6.rimShown
        x: lightCorner.width
        y: root.hairline
        width: Math.max(0, root.width - 2 * lightCorner.width)
        height: root.hairline
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: Appearance.withAlpha(Appearance.colors.materialHighlight, glassOfLot6.rimOpacity)
            }
            GradientStop {
                position: 1
                color: Appearance.withAlpha(Appearance.colors.materialHighlight, 0)
            }
        }
    }

    Rectangle {
        id: leftLight
        visible: glassOfLot6.rimShown
        x: root.hairline
        y: lightCorner.height
        width: root.hairline
        height: Math.max(0, root.height - 2 * lightCorner.height)
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Appearance.withAlpha(Appearance.colors.materialHighlight, glassOfLot6.rimOpacity)
            }
            GradientStop {
                position: 1
                color: Appearance.withAlpha(Appearance.colors.materialHighlight, 0)
            }
        }
    }

    // The edge: one device pixel, Mist's matt edge (the lot 6 glass: its dark edge).
    Rectangle {
        objectName: "materialEdge"
        visible: root.surfaceVisible && root.borderEnabled
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.width: root.hairline
        border.color: root.mist ? Appearance.withAlpha(root.mistEdgeColor, root.mistEdgeOpacity) : Appearance.withAlpha(glassOfLot6.edgeColor, glassOfLot6.edgeOpacity)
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
