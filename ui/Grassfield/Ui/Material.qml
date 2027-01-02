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
// Every Material is Mist (R-4.4.1: Grassfield's material is the Mist). Every surface names its class (`mistClass`),
// shell/security's too since lot 6 (R12; tests/unit/tst_glassclasses.qml); a Material that names none is the panel class
// (section 4.3's row of panels, sheets and popovers, and the class Appearance.mistDensity gives a name it does not know). The
// former glass (its class-less tint, `glassClass`, the specular rims and the dark edge) is retired with glass.*,
// material.highlightOpacity* and material.edgeOpacityDark (docs/design-system.md section 15; ADR-0068 lot 6).
Item {
    id: root

    // 0 = opaque, 1 = most transparent. Defaults to the global appearance value.
    property real transparency: Appearance.effectiveTransparency
    property real radius: Tokens.radiusDock
    property bool shadowEnabled: true
    // The rim along the top: Mist's dew rim.
    property bool highlightEnabled: true
    // The one-pixel edge round the shape: Mist's matt edge.
    property bool borderEnabled: true
    // The tint fill. false: a host that draws the tint itself in a shape of its own (the Popover's body and tail as one path, so
    // no row is tinted twice: UI audit of 2026-12-12, P11) keeps the shadow, the grain and the rim here.
    property bool fillEnabled: true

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
    // "panel" when the host names none; a name the class table does not know draws as the panel class too
    // (Appearance.mistDensity), so no Material falls back to another material.
    property string mistClass: "panel"
    // Always true: every Material is Mist (tests/shell/dock_forms.d reads it on the Dock's shelf and veil).
    readonly property bool mist: true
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
    readonly property bool grainShown: transparency > 0 && !Appearance.increaseContrast
    // The host draws the grain itself for a while (a sheet that slides as an image: Sheet.qml draws it beside the image, so it stays
    // fixed to the screen, docs/design-system.md section 8 "the Mist grain never moves"; UI audit 2026-12-09 T5.7).
    property bool grainHeld: false
    readonly property color grainColor: Appearance.dark ? Tokens.mistGrainDark : Tokens.mistGrainLight
    readonly property real grainStrength: Appearance.dark ? Tokens.mistGrainStrengthDark : Tokens.mistGrainStrengthLight
    // Where the surface's top-left corner lies in its window, measured with the backdrop area (measureRect), for hosts that place
    // things against the window. The grain does not need it: its shader lays it by the fragment's own window position.
    property point windowOrigin: Qt.point(0, 0)
    // The tint colour: the Mist tint of the appearance on this surface's output (mist.tintLight, mist.tintDark, or the phase's
    // where the output's wallpaper has phases: Appearance.mistTintOn, owner decision Q-52, ADR-0075). A host that adapts its tone
    // to the backdrop sets it (the menu bar's band: the tint of its tone, Appearance.mistBand).
    property color tintColor: Appearance.mistTintOn(root.screenName, Appearance.dark)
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
        if (root.Window.window)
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
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073); a host whose window cannot report the output's scale
    // sets it.
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    // One device pixel at every scale: the rim and the edge.
    readonly property real hairline: PixelGrid.hairline(root.pixelRatio)
    // The tint alpha: the class's (Appearance.mistAlpha), or the host's own raised as Mist is.
    readonly property real tintAlpha: root.tintAlphaOverride >= 0 && root.blurActive ? Appearance.mistRaised(root.tintAlphaOverride, root.transparency)
        : Appearance.mistAlpha(root.mistClass, root.transparency, root.screenName, root.glassRect)
    // The tint as drawn: what a piece of the same Mist outside the shape (a menu's or a tooltip's tail) fills with.
    readonly property color fillColor: Appearance.withAlpha(root.tintColor, root.tintAlpha)
    // The host window needs this much room around the shape for the shadow.
    readonly property int shadowMargin: root.shadowBlur + root.shadowOffsetY

    default property alias content: contentItem.data

    // Diffused shadow outside the shape, never under the surface: one ShaderEffect over the margin box (shaders/shadow.frag:
    // RectangularShadow's falloff with the shape cut out). No layer: two FBOs and a MultiEffect pass per surface did this
    // before, reallocated on every frame of a size animation (the Search panel's height, audit B-03).
    ShaderEffect {
        id: shadow
        objectName: "materialShadow"
        visible: root.surfaceVisible && root.shadowEnabled && root.width > 0 && root.height > 0
        x: -root.shadowMargin
        y: -root.shadowMargin
        width: root.width + 2 * root.shadowMargin
        height: root.height + 2 * root.shadowMargin
        // Uniforms (names match shaders/shadow.frag). The shadow's box, radius and falloff are RectangularShadow's for this
        // blur (qquickrectangularshadow.cpp, antialiased, no spread), at the elevation's blur, drop and opacity.
        readonly property real b: root.shadowBlur
        // The shadow colour of this output: black, or the phase's (Appearance.shadowOn, Q-52).
        readonly property color color: Appearance.withAlpha(Appearance.shadowOn(root.screenName), root.shadowOpacity)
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
        objectName: "materialFill"
        visible: root.surfaceVisible && root.fillEnabled
        anchors.fill: parent
        radius: root.radius
        color: root.fillColor
    }

    // The edge: one device pixel, Mist's matt edge.
    Rectangle {
        objectName: "materialEdge"
        visible: root.surfaceVisible && root.borderEnabled
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.width: root.hairline
        border.color: Appearance.withAlpha(root.mistEdgeColor, root.mistEdgeOpacity)
    }

    // Mist's grain (MistGrain: one sample of the tile per pixel, in window coordinates; the lock screen draws the same). It never
    // animates.
    MistGrain {
        id: grainEffect
        objectName: "mistGrain"
        visible: root.surfaceVisible && root.grainShown && !root.grainHeld && root.width > 0 && root.height > 0
        anchors.fill: parent
        grainColor: root.grainColor
        strength: root.grainStrength
        radius: Math.max(0, Math.min(root.radius, root.width / 2, root.height / 2))
    }

    // Mist's dew rim: one device pixel of white along the top of the shape. It ends half-way round each top corner, where the edge
    // turns from the light: down to the end of the corner it ran along the sides and stopped there on the matt edge, a break on
    // every panel in the light appearance (audit of January 2027, VQ-002).
    Item {
        id: dewRim
        objectName: "mistRim"
        visible: root.surfaceVisible && root.highlightEnabled
        width: root.width
        height: Math.max(root.radius * (1 - Math.SQRT1_2), 2 * root.hairline)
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
