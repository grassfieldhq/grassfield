pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

// The Grassfield mark "Horizon" (ADR-0040; branding/LICENSES.md: the owner's mark, all rights reserved): two hills, the mist
// cut between them, and the horizon line under them, in one colour. Drawn in two parts so that the line is sharp at every size
// and scale, which one static file cannot be (an SVG's line falls on whole pixels at some sizes only):
//   - the hills, from a hills-only SVG (mark/grassfield-mark-hills*.svg, written by branding/brandkit-proposal/build-horizon.py:
//     its viewBox is the mark's width by the hills' height, so the baseline is the bottom edge), decoded at whole device pixels
//     in both directions and tinted as Icon tints its glyphs (shaders/glyph.frag);
//   - the horizon line, a fully rounded Rectangle whose top and thickness are whole device pixels, under a mist gap of at least
//     one device pixel.
// The proportions are the mark.* tokens (the geometry's, checked by `just check-brand`): the optical version (its thicker line
// and wider mist read at 16-24 px) or the full one, by `version`. The mark's own geometry is whole
// device pixels from its origin, and the ink is put on the window's device grid wherever the host places the mark (the host's
// own position may be off it: a centred row, a scrolled pane, a scale of 1.25), so the line never straddles a pixel row.
Item {
    id: root

    // The mark's width in logical pixels (the line spans it). Its height follows from the proportions.
    property real size: Tokens.menubarIconSize
    property color color: Appearance.glyphTint(root)
    // A mark beside text that follows Text Size (a Settings row, a pane heading) follows it as a symbol does
    // (Appearance.symbolSize); fixed chrome (the menu bar) and a picture-sized mark keep `size`.
    property bool followsText: false
    // Which drawing: "auto" (the default) takes the full version from a drawn width of mark.fullFrom and the optical one below
    // it; "optical" and "full" force one. A place whose size follows Text Size across mark.fullFrom (About: 30 px at 1, 39 at
    // 1.3) forces its version, so a Text Size change scales the mark and never swaps its drawing.
    property string version: "auto"
    // The mark is a picture: hidden from assistive technology unless a host names it.
    property string accessibleName: ""
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073); a host whose window cannot report it sets it.
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    // Told apart from other items by tests and scanners (tests/ci/mark_places.py).
    readonly property bool isGrassfieldMark: true

    readonly property real scaledSize: root.followsText ? Appearance.symbolSize(root.size) : root.size
    readonly property bool full: root.version === "full" || (root.version !== "optical" && root.scaledSize >= Tokens.markFullFrom)
    // Device pixels: the width, the hills, the mist gap under them, the line. Each a whole count, the gap and the line at least one.
    readonly property int widthPixels: PixelGrid.devicePixels(root.scaledSize, root.pixelRatio)
    readonly property int hillsPixels: PixelGrid.devicePixels(root.widthPixels * (root.full ? Tokens.markFullHills : Tokens.markOpticalHills), 1)
    readonly property int gapPixels: PixelGrid.devicePixels(root.widthPixels * (root.full ? Tokens.markFullGap : Tokens.markOpticalGap), 1)
    readonly property int linePixels: PixelGrid.devicePixels(root.widthPixels * (root.full ? Tokens.markFullLine : Tokens.markOpticalLine), 1)
    readonly property int heightPixels: root.hillsPixels + root.gapPixels + root.linePixels

    // Where the ink sits in the item: centred, then moved onto the window's device grid (align()).
    property real inkX: 0
    property real inkY: 0
    // Exposed for tests: the line's and the hills' boxes in the item's coordinates.
    readonly property alias lineItem: line
    readonly property alias hillsItem: hills

    implicitWidth: root.widthPixels / root.pixelRatio
    implicitHeight: root.heightPixels / root.pixelRatio
    Accessible.role: Accessible.Graphic
    Accessible.name: root.accessibleName
    Accessible.ignored: root.accessibleName === ""

    // The ink's offset: the mark centred in the item, its origin on the nearest device pixel of the window. Called when the
    // mark, one of its ancestors, the window or the ratio moves or changes size.
    function align(): void {
        const r = root.pixelRatio;
        const cx = (root.width - ink.width) / 2;
        const cy = (root.height - ink.height) / 2;
        const p = root.mapToItem(null, cx, cy);
        root.inkX = cx + PixelGrid.snap(p.x, r) - p.x;
        root.inkY = cy + PixelGrid.snap(p.y, r) - p.y;
    }
    function scheduleAlign(): void {
        Qt.callLater(root.align);
    }

    // The ancestors whose moves move the mark (a Row laying it out, a Flickable's content, a Loader's centring): their x and y
    // are watched, so the ink goes back on the grid after a layout or a scroll. Their parents are watched too: an item above the
    // mark that is re-parented after the mark is built (a control's contentItem, a Flickable's content, a Loader's item put in
    // place) changes the chain, which is then watched again up to the window's root (on-screen captures of PR #98 at 1.25: a
    // mark in a Settings row's Loader stayed 0.27 device px off the grid after its row was placed). One mapToItem per change,
    // nothing per frame.
    property list<Item> watched
    function watchAncestors(): void {
        root.unwatchAncestors();
        const chain = [];
        for (let p = root.parent; p; p = p.parent) {
            p.xChanged.connect(root.scheduleAlign);
            p.yChanged.connect(root.scheduleAlign);
            p.parentChanged.connect(root.scheduleWatch);
            chain.push(p);
        }
        root.watched = chain;
        root.scheduleAlign();
    }
    function unwatchAncestors(): void {
        for (const p of root.watched) {
            if (!p)
                continue;
            p.xChanged.disconnect(root.scheduleAlign);
            p.yChanged.disconnect(root.scheduleAlign);
            p.parentChanged.disconnect(root.scheduleWatch);
        }
        root.watched = [];
    }
    function scheduleWatch(): void {
        Qt.callLater(root.watchAncestors);
    }

    onParentChanged: root.scheduleWatch()
    onXChanged: root.scheduleAlign()
    onYChanged: root.scheduleAlign()
    onWidthChanged: root.scheduleAlign()
    onHeightChanged: root.scheduleAlign()
    onVisibleChanged: root.scheduleAlign()
    onPixelRatioChanged: root.scheduleAlign()
    onHeightPixelsChanged: root.scheduleAlign()
    onWidthPixelsChanged: root.scheduleAlign()
    Window.onWindowChanged: root.scheduleWatch()
    Component.onCompleted: root.watchAncestors()
    Component.onDestruction: root.unwatchAncestors()

    Item {
        id: ink
        x: root.inkX
        y: root.inkY
        width: root.widthPixels / root.pixelRatio
        height: root.heightPixels / root.pixelRatio
        // Dev-only glyph mask (Appearance.devGlyphMode, tests/visual), as Icon: a hidden marker colour hides the mark.
        opacity: Appearance.devGlyphMode === "hidden" && Appearance.isGlyphMarker(root.color) ? 0 : 1

        Image {
            id: hills
            width: parent.width
            height: root.hillsPixels / root.pixelRatio
            source: root.full ? Qt.resolvedUrl("mark/grassfield-mark-hills.svg") : Qt.resolvedUrl("mark/grassfield-mark-hills-optical.svg")
            // Whole device pixels in both directions (the file does not keep its aspect): the baseline is the bottom row.
            sourceSize: Qt.size(root.widthPixels, root.hillsPixels)
            fillMode: Image.Stretch
            smooth: true
            visible: false
        }

        // The hills in their colour: one ShaderEffect sampling the Image's texture, as Icon (shaders/glyph.frag).
        ShaderEffect {
            id: tinted
            width: hills.width
            height: hills.height
            visible: hills.status === Image.Ready && !tinted.failed
            opacity: root.color.a
            // Uniforms (names match shaders/glyph.frag).
            readonly property var source: hills
            readonly property color ink: Qt.rgba(root.color.r, root.color.g, root.color.b, 1)
            fragmentShader: Qt.resolvedUrl("shaders/glyph.frag.qsb")
            readonly property bool failed: tinted.status === ShaderEffect.Error
            onFailedChanged: {
                if (tinted.failed)
                    console.warn("GrassfieldMark: the glyph shader failed to load, the hills are drawn by MultiEffect: " + tinted.log);
            }
        }

        // Only when the shader cannot run: Icon's fallback (brightness lifts the black hills to white, colorization tints them).
        Loader {
            width: hills.width
            height: hills.height
            active: tinted.failed

            sourceComponent: MultiEffect {
                source: hills
                autoPaddingEnabled: false
                brightness: 1.0
                colorization: 1.0
                colorizationColor: tinted.ink
                opacity: tinted.opacity
            }
        }

        // The horizon line: the mark's width, fully rounded, its top and thickness whole device pixels.
        Rectangle {
            id: line
            y: (root.hillsPixels + root.gapPixels) / root.pixelRatio
            width: parent.width
            height: root.linePixels / root.pixelRatio
            radius: line.height / 2
            color: root.color
        }
    }
}
