import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/services/BarToneLogic.js" as BarLogic

// The Mist's legibility floor and the menu bar's band (GlassTint.js; cahier des charges § 5.2 "Contraste", § 6.1;
// docs/design-system.md section 4.3, ADR-0068 lot 4): a Mist class with text is raised to keep its text at 4.5:1 over the
// backdrop, the worst case (black to white) when the shell does not know it, its own density over a known bare desktop that
// needs less; the band of the bar holds its text in every state. Rewritten in lot 4 from the glass classes it replaced.
TestCase {
    id: testCase

    name: "GlassTint"
    width: 200
    height: 200
    visible: true
    when: windowShown

    Material {
        id: material
        width: 100
        height: 60
        mistClass: "overlay"
    }

    function cleanup() {
        Appearance.backdrops = {};
        Appearance.increaseContrast = false;
        Appearance.mistLevel = "mist";
        material.mistClass = "overlay";
        material.tintAlphaOverride = -1;
        material.backdropRect = Qt.rect(0, 0, 0, 0);
        Appearance.dark = true;
        Appearance.reduceTransparency = false;
        Appearance.transparency = Tokens.materialDefaultTransparency;
    }

    function floorOf(dark, lumMin, lumMax, need) {
        const c = dark ? Tokens.colorDark : Tokens.colorLight;
        return GlassTint.floorAlpha(c.materialTint, [c.text, c.textSecondary], c.fill, Tokens.materialFillOpacity, lumMin, lumMax, need);
    }

    // The Mist tint over any backdrop: the secondary text is the binding constraint (light 0.81, dark 0.82). Light was 0.79 with
    // the warm neutrals of 2026-10-30 (ADR-0040) and 0.78 with the cool ones before them; 0.81 since the Mist tint of palette v2
    // (ADR-0068 lot 1, docs/design-system.md § 14). Appearance.mistFloor is that floor.
    function test_worstCaseFloors() {
        compare(floorOf(false, 0, 1, 4.5), 0.81);
        compare(floorOf(true, 0, 1, 4.5), 0.82);
        Appearance.dark = false;
        compare(Appearance.mistFloor(null), 0.81);
        Appearance.dark = true;
        compare(Appearance.mistFloor(null), 0.82);
        compare(GlassTint.legibleFloor(null, Tokens.colorDark.materialTint, [Tokens.colorDark.text, Tokens.colorDark.textSecondary], Tokens.colorDark.fill, Tokens.materialFillOpacity, Tokens.mistContrastMargin), 0.82);
    }

    // The floor is kept per set of inputs (audit B-01): a kept answer is the searched one, and another palette, range or
    // contrast never reads it.
    function test_floorIsKeptPerInput() {
        const first = floorOf(true, 0.6, 0.9, 4.7);
        compare(floorOf(true, 0.6, 0.9, 4.7), first);
        compare(floorOf(false, 0, 1, 4.5), 0.81);
        compare(floorOf(true, 0, 1, 4.5), 0.82);
        compare(floorOf(false, 0, 1, 4.5), 0.81);
        verify(floorOf(true, 0.01, 0.05, 4.7) < first);
        verify(floorOf(true, 0.6, 0.9, 3) < first);
        compare(floorOf(true, 0.6, 0.9, 4.7), first);
    }

    // The former glass's tint is retired with it (lot 6 moved its last user, the safe mode card's "menu" glass, to Mist, R12):
    // GlassTint's targetAlpha and alpha, Appearance's glassAlpha and frosted (tst_glassclasses.qml holds the tokens). Read by
    // name: the members are gone, so the linter cannot look them up.
    function test_theGlassTintIsRetired() {
        for (const name of ["targetAlpha", "alpha"])
            verify(GlassTint[name] === undefined, "GlassTint." + name + " is retired");
        for (const name of ["glassAlpha", "frosted"])
            verify(Appearance[name] === undefined, "Appearance." + name + " is retired");
        verify(typeof GlassTint.legibleFloor === "function" && typeof GlassTint.bandAlpha === "function", "the Mist's rule stays");
    }

    // Independent check of a band (not GlassTint.bandAlpha's own loop): the text's contrast over the tint, at rest, under the
    // open title's capsule at its real fill (BarButton: hover opacity x active factor, in the palette's hover colour) and dimmed
    // (band and text at the inactive opacity), over the greys at both ends of the range.
    function bandStates(c, alpha, range) {
        const ink = GlassTint.channels(c.text);
        const cap = Tokens.materialHoverOpacity * Tokens.materialHoverActiveFactor;
        const r = {rest: 99, capsule: 99, dim: 99};
        // The greys at both ends and the saturated colours that bound them (the same cover as the floor: backdropsOf).
        for (const back of GlassTint.backdropsOf(range.lumMin).concat(GlassTint.backdropsOf(range.lumMax))) {
            const base = GlassTint.over(GlassTint.channels(c.materialTint), alpha, back);
            r.rest = Math.min(r.rest, GlassTint.ratio(ink, base));
            r.capsule = Math.min(r.capsule, GlassTint.ratio(ink, GlassTint.over(GlassTint.channels(c.hover), cap, base)));
            const dimBase = GlassTint.over(GlassTint.channels(c.materialTint), alpha * Tokens.menubarInactiveOpacity, back);
            r.dim = Math.min(r.dim, GlassTint.ratio(GlassTint.over(ink, Tokens.menubarInactiveOpacity, dimBase), dimBase));
        }
        return r;
    }

    function bandOf(range, t) {
        const tone = BarLogic.stripTone(range.lumMin, range.lumMax, "", Tokens.menubarToneNeededContrast, Tokens.menubarToneMargin).tone;
        Appearance.transparency = t;
        return Appearance.barBand(range, BarLogic.bandIsDark(tone));
    }

    // The bar class's density of a tint at slider t, never over Opaque: the least the band takes.
    function barLeast(t, darkTone) {
        return Math.min(Tokens.mistLevelOpaque, Appearance.mistDensity("bar", t, darkTone));
    }

    readonly property var strips: ({owner: {lumMin: 0.0528, lumMax: 0.35}, dark: {lumMin: 0.005, lumMax: 0.02}, light: {lumMin: 0.8, lumMax: 0.95}, mixed: {lumMin: 0.01, lumMax: 0.45}})

    // The tone mapping and the palettes: light text sits on the dark Mist (the dark palette: its tint and its text), dark text on the
    // light Mist, whatever the appearance; the colours are the real ones, not only the flag.
    function test_bandTonePalette() {
        compare(BarLogic.bandIsDark("light"), true);
        compare(BarLogic.bandIsDark("dark"), false);
        for (const appearanceDark of [false, true]) {
            Appearance.dark = appearanceDark;
            const dk = Appearance.mistBand(0.49, strips.dark, true);
            compare(dk.dark, true);
            compare(dk.colors.text, Tokens.colorDark.text);
            compare(dk.colors.materialTint, Tokens.colorDark.materialTint);
            compare(dk.colors.text, "#F8F5F0");
            const lt = Appearance.mistBand(0.49, strips.light, false);
            compare(lt.dark, false);
            compare(lt.colors.text, Tokens.colorLight.text);
            compare(lt.colors.materialTint, Tokens.colorLight.materialTint);
            compare(lt.colors.text, "#1D1B18");
        }
    }

    // The band keeps its text legible in every state over the strip, with BOTH tones, in both appearances and at both Mist levels
    // (A2): rest and the open capsule 4.5:1, dimmed 3:1; never below the bar class's density; the floor uses the BAND's palette,
    // not the appearance's.
    function test_bandHoldsA2InEveryState() {
        const rows = [];
        for (const appearanceDark of [false, true]) {
            Appearance.dark = appearanceDark;
            for (const level of ["mist", "light"]) {
                Appearance.mistLevel = level;
                for (const t of [0.1, 0.25, 0.49, 0.6]) {
                    for (const name of Object.keys(strips)) {
                        for (const darkGlass of [true, false]) {
                            const b = Appearance.mistBand(t, strips[name], darkGlass);
                            const st = bandStates(b.colors, b.alpha, strips[name]);
                            if (level === "mist" && (t === 0.25 || t === 0.49))
                                rows.push((appearanceDark ? "dark" : "light") + " appearance t=" + t + " " + name + " " + (darkGlass ? "dark" : "light") + " Mist: alpha=" + b.alpha.toFixed(2) + " text=" + b.colors.text + " rest=" + st.rest.toFixed(2) + " capsule=" + st.capsule.toFixed(2) + " dim=" + st.dim.toFixed(2));
                            verify(st.rest >= 4.5, "rest " + name + " " + darkGlass + " " + t + " " + level);
                            verify(st.capsule >= 4.5, "capsule " + name + " " + darkGlass + " " + t + " " + level);
                            verify(st.dim >= 3, "dim " + name + " " + darkGlass + " " + t + " " + level);
                            verify(b.alpha >= barLeast(t, darkGlass) - 1e-9, "never under the bar class");
                            verify(b.alpha <= 1);
                            // What the band's Material draws (its host alpha, never lowered): the alpha judged here.
                            compare(Appearance.mistRaised(b.alpha, t), b.alpha);
                        }
                    }
                }
            }
        }
        console.info("band table:\n" + rows.join("\n"));
    }

    // Each state is judged on its own (GlassTint.bandAlpha): the open capsule raises the floor by itself (no dimming in play), and
    // the dimmed state does too (no capsule), and the band uses the real fill of BarButton (hover opacity x active factor). Judged
    // from a low least alpha so that each state binds; the band itself starts from the bar class's density.
    function test_bandStatesBindOnTheirOwn() {
        const c = Tokens.colorDark;
        const r = strips.owner;
        const at = (least, cap, dim, dimNeed) => GlassTint.bandAlpha(least, r, c.materialTint, c.text, c.hover, cap, dim, 4.5, dimNeed, Tokens.mistContrastMargin);
        const a = (cap, dim, dimNeed) => at(0.3, cap, dim, dimNeed);
        const real = Tokens.materialHoverOpacity * Tokens.materialHoverActiveFactor;
        verify(a(real, 1, 0) > a(0, 1, 0), "the capsule must raise the floor");
        verify(a(0, Tokens.menubarInactiveOpacity, 3) > a(0, 1, 0) || a(0, Tokens.menubarInactiveOpacity, 3) >= a(0, 1, 0), "dimmed");
        verify(a(0, 0.5, 6) > a(0, 1, 0), "the dimmed state must raise the floor when it binds");
        verify(a(real, 1, 0) > a(0.14, 1, 0), "the real capsule fill is above the 0.14 of the generic floor");
        compare(at(0.9, 0, 1, 0), 0.9, "never under the least");
        Appearance.dark = false;
        compare(Appearance.mistBand(0.49, r, true).alpha, at(barLeast(0.49, true), real, Tokens.menubarInactiveOpacity, 3));
    }

    // The floor is judged with the band's own palette: the dark Mist over a bright strip needs more than the light Mist does there.
    function test_bandFloorUsesTheBandPalette() {
        Appearance.dark = false;
        const bright = strips.light;
        const darkGlass = Appearance.mistBand(0.49, bright, true).alpha;
        const lightGlass = Appearance.mistBand(0.49, bright, false).alpha;
        verify(darkGlass > lightGlass);
        Appearance.dark = true;
        compare(Appearance.mistBand(0.49, bright, true).alpha, darkGlass);
        compare(Appearance.mistBand(0.49, bright, false).alpha, lightGlass);
    }

    // The owner's strip: the dark Mist, below the appearance's worst-case floor (0.81) and the legacy 0.82; the open capsule holds.
    function test_ownerStripBand() {
        Appearance.dark = false;
        const b = bandOf(strips.owner, 0.49);
        compare(b.dark, true);
        compare(b.colors.text, "#F8F5F0");
        verify(b.alpha < 0.79);
        verify(b.alpha < Appearance.tintAlpha(0.49));
        verify(b.alpha >= barLeast(0.49, true) - 1e-9);
        verify(bandStates(b.colors, b.alpha, strips.owner).capsule >= 4.5);
    }

    // Reduce Transparency, an unknown strip: the appearance's own colours (Appearance.barBand, what MenuBar draws), Opaque or the
    // bar class over the worst case.
    function test_barBandOpaqueAndUnknown() {
        for (const appearanceDark of [false, true]) {
            Appearance.dark = appearanceDark;
            Appearance.reduceTransparency = true;
            compare(Appearance.barBand(strips.dark, true), null);
            const r = Appearance.mistBand(0, strips.dark, true);
            compare(r.alpha, Tokens.mistLevelOpaque);
            compare(r.dark, appearanceDark);
            compare(r.colors, Appearance.colors);
            Appearance.reduceTransparency = false;
            compare(Appearance.barBand(null, true), null);
            const u = Appearance.mistBand(0.49, null, true);
            compare(u.dark, appearanceDark);
            compare(u.colors, Appearance.colors);
            compare(u.alpha, Appearance.mistAlpha("bar", 0.49, "nowhere", Qt.rect(0, 0, 0, 0)));
            verify(Appearance.barBand(strips.dark, true) !== null);
        }
    }

    // What the bar's logo, titles, status items and clock take (MenuBar's barText and barTint): the band's own text and hover over
    // a band, the appearance's when the band has no strip, the wallpaper's tone without a background.
    function test_barForegroundFollowsTheBand() {
        for (const appearanceDark of [false, true]) {
            Appearance.dark = appearanceDark;
            const darkBand = Appearance.mistBand(0.49, strips.dark, true);
            const lightBand = Appearance.mistBand(0.49, strips.light, false);
            compare(Appearance.barForeground(true, darkBand, false).text, Tokens.colorDark.text);
            compare(Appearance.barForeground(true, darkBand, false).hover, Tokens.colorDark.hover);
            compare(Appearance.barForeground(true, lightBand, true).text, Tokens.colorLight.text);
            compare(Appearance.barForeground(true, lightBand, true).hover, Tokens.colorLight.hover);
            // No strip to adapt to: the appearance's own.
            compare(Appearance.barForeground(true, null, true).text, Appearance.colors.text);
            compare(Appearance.barForeground(true, null, false).hover, Appearance.colors.hover);
            // No background: the wallpaper's tone ("dark" tone: black text).
            compare(Appearance.barForeground(false, darkBand, true).text, Tokens.colorLight.barText);
            compare(Appearance.barForeground(false, darkBand, false).text, Tokens.colorDark.barText);
        }
    }

    // A Material's tint colour defaults to the appearance's material tint (every other surface keeps it).
    function test_materialTintColorDefault() {
        for (const appearanceDark of [false, true]) {
            Appearance.dark = appearanceDark;
            compare(String(material.tintColor).toLowerCase(), String(Appearance.colors.materialTint).toLowerCase());
        }
        const m = createTemporaryObject(plainMaterial, testCase);
        m.tintColor = "#112233";
        compare(String(m.tintColor), "#112233");
    }

    Component {
        id: plainMaterial
        Material {
            width: 10
            height: 10
        }
    }

    // An unknown backdrop: the worst-case floor under a class whose density is lower (the overlay), the density above it (the
    // menu); Opaque at transparency 0; at transparency 1 the floor holds the text.
    function test_unknownBackdropTakesTheWorstCase() {
        const d = Tokens.materialDefaultTransparency;
        const none = Qt.rect(0, 0, 0, 0);
        Appearance.dark = false;
        compare(Appearance.mistAlpha("overlay", d, "nowhere", none), 0.81);
        compare(Appearance.mistAlpha("menu", d, "nowhere", none), Tokens.mistClassMenuLight);
        Appearance.dark = true;
        compare(Appearance.mistAlpha("overlay", d, "nowhere", none), 0.82);
        compare(Appearance.mistAlpha("menu", 0, "nowhere", none), Tokens.mistLevelOpaque);
        compare(Appearance.mistAlpha("menu", 1, "nowhere", none), 0.82);
        // The safe mode card's "menu" glass is Mist since lot 6 (R12): the panel class with the alert elevation keeps the same
        // worst case (its glass alpha went with the glass: test_theGlassTintIsRetired).
        compare(Appearance.mistAlpha("panel", d, "nowhere", none), 0.82);
        compare(Appearance.mistAlpha("panel", 0, "nowhere", none), Tokens.mistLevelOpaque);
    }

    // A dark wallpaper behind the dark Mist: light text holds on its own, the class density applies.
    function test_knownDarkBackdropInTheDarkAppearance() {
        const d = Tokens.materialDefaultTransparency;
        const none = Qt.rect(0, 0, 0, 0);
        Appearance.dark = true;
        Appearance.backdrops = {"out": {lumMin: 0.01, lumMax: 0.05}};
        fuzzyCompare(Appearance.mistAlpha("overlay", d, "out", none), Tokens.mistClassOverlayDark, 1e-9);
        fuzzyCompare(Appearance.mistAlpha("notification", d, "out", none), Tokens.mistClassNotificationDark, 1e-9);
        // A bright wallpaper behind the same Mist needs more tint than the density.
        Appearance.backdrops = {"out": {lumMin: 0.6, lumMax: 0.9}};
        verify(Appearance.mistAlpha("overlay", d, "out", none) > Tokens.mistClassOverlayDark);
    }

    function test_knownBrightBackdropInTheLightAppearance() {
        Appearance.dark = false;
        Appearance.backdrops = {"out": {lumMin: 0.7, lumMax: 0.9}};
        fuzzyCompare(Appearance.mistAlpha("overlay", Tokens.materialDefaultTransparency, "out", Qt.rect(0, 0, 0, 0)), Tokens.mistClassOverlayLight, 1e-9);
    }

    // A 4 x 2 grid over a 400 x 200 output: the left half dark, the right half bright (G-3 per surface).
    readonly property var splitGrid: ({width: 400, height: 200, cols: 4, rows: 2, min: [0.01, 0.01, 0.7, 0.7, 0.01, 0.01, 0.7, 0.7], max: [0.04, 0.05, 0.9, 0.9, 0.04, 0.05, 0.9, 0.9]})

    function test_gridRange() {
        const left = GlassTint.gridRange(splitGrid, Qt.rect(10, 10, 60, 150), 0);
        fuzzyCompare(left.lumMin, 0.01, 1e-9);
        fuzzyCompare(left.lumMax, 0.04, 1e-9);
        // A wider area takes the cells it reaches.
        fuzzyCompare(GlassTint.gridRange(splitGrid, Qt.rect(10, 10, 150, 150), 0).lumMax, 0.05, 1e-9);
        // The blur's reach brings the bright cell beside it in.
        compare(GlassTint.gridRange(splitGrid, Qt.rect(110, 10, 60, 20), 40).lumMax, 0.9);
        // Outside the output: clamped to the edge cells.
        compare(GlassTint.gridRange(splitGrid, Qt.rect(500, -50, 30, 30), 0).lumMin, 0.7);
        // No answer without a grid or an area: the caller keeps the whole output's range.
        compare(GlassTint.gridRange(null, Qt.rect(0, 0, 10, 10), 0), null);
        compare(GlassTint.gridRange(splitGrid, Qt.rect(0, 0, 0, 0), 0), null);
        compare(GlassTint.gridRange({width: 400, height: 200, cols: 4, rows: 2, min: [0], max: [1]}, Qt.rect(0, 0, 10, 10), 0), null);
    }

    // The wallpaper under a surface that always lies on it (the menu bar's band while the bar keeps its strip): the output's
    // wallpaper range narrowed to the cells under the surface, known whatever windows the output shows (owner 2026-11-07: the
    // band was opaque on every display with a window open, translucent on a bare one).
    function test_wallpaperUnder() {
        const range = {lumMin: 0.01, lumMax: 0.9};
        const strip = GlassTint.wallpaperUnder(range, splitGrid, Qt.rect(0, 0, 90, 24), 0);
        fuzzyCompare(strip.lumMin, 0.01, 1e-9);
        fuzzyCompare(strip.lumMax, 0.04, 1e-9);
        compare(GlassTint.wallpaperUnder(range, null, Qt.rect(0, 0, 90, 24), 0), {lumMin: 0.01, lumMax: 0.9}, "no grid: the whole range");
        compare(GlassTint.wallpaperUnder(null, splitGrid, Qt.rect(0, 0, 90, 24), 0), null, "an unknown wallpaper: unknown");
        compare(GlassTint.wallpaperUnder({lumMin: "x", lumMax: 1}, null, Qt.rect(0, 0, 90, 24), 0), null);
        // Over the measured strip the overlay's Mist stays at its density in the dark appearance, below the worst case.
        Appearance.dark = true;
        fuzzyCompare(Appearance.mistTint("overlay", Tokens.materialDefaultTransparency, strip), Tokens.mistClassOverlayDark, 1e-9);
        verify(Appearance.mistTint("overlay", Tokens.materialDefaultTransparency, strip) < Appearance.mistTint("overlay", Tokens.materialDefaultTransparency, null));
    }

    function test_gridOf() {
        // 4 x 2 pixels, two cells across: black and white on the left, a mid grey on the right.
        const px = [0, 0, 0, 255, 255, 255, 255, 255, 119, 119, 119, 255, 119, 119, 119, 255, 0, 0, 0, 255, 255, 255, 255, 255, 119, 119, 119, 255, 119, 119, 119, 255];
        const g = GlassTint.gridOf(px, 4, 2, 2, 1, 1920, 1080);
        compare(g.cols, 2);
        compare(g.width, 1920);
        fuzzyCompare(g.min[0], 0, 1e-9);
        fuzzyCompare(g.max[0], 1, 1e-9);
        fuzzyCompare(g.min[1], g.max[1], 1e-9);
        verify(g.min[1] > 0.15 && g.min[1] < 0.2);
    }

    // The Mist over the dark half takes the class density; over the bright half it is raised (dark appearance).
    // A plain white wallpaper (R7-REQ-13, the Dock over #ffffff): a one-cell grid and a range of exactly 1.0..1.0 are a valid backdrop (no zero-variance guard), and the Dock's
    // icons are light on it; the grid of the previous wallpaper must not be kept (it wins over the range in wallpaperUnder).
    function test_uniformWhiteWallpaper() {
        const px = [];
        for (let i = 0; i < 16 * 16; i++)
            px.push(255, 255, 255, 255);
        const span = GlassTint.gridOf(px, 16, 16, 1, 1, 1920, 1080);
        compare(span.min[0], 1);
        compare(span.max[0], 1);
        const white = {lumMin: span.min[0], lumMax: span.max[0]};
        compare(GlassTint.wallpaperUnder(white, null, Qt.rect(0, 1000, 600, 80), 0), {lumMin: 1, lumMax: 1});
        const dark = {width: 1920, height: 1080, cols: 1, rows: 1, min: [0.02], max: [0.07]};
        compare(GlassTint.wallpaperUnder(white, dark, Qt.rect(0, 1000, 600, 80), 0), {lumMin: 0.02, lumMax: 0.07}, "a stale grid beats the range: the host clears it with the override");
        const glass = IconModes.surfaceLuma(1, 0.017, Tokens.dockTintAlphaLight);
        verify(glass > 0.9, `glass over white ${glass}`);
        compare(IconModes.surfaceIsDark(true, glass, true, Tokens), false, "light icons on white, whatever the previous look");
    }

    function test_materialUsesTheAreaUnderIt() {
        Appearance.dark = true;
        Appearance.transparency = Tokens.materialDefaultTransparency;
        const backs = {};
        backs[material.screenName] = {lumMin: 0.01, lumMax: 0.9, grid: splitGrid};
        Appearance.backdrops = backs;
        material.backdropRect = Qt.rect(10, 10, 60, 60);
        fuzzyCompare(material.tintAlpha, Tokens.mistClassOverlayDark, 1e-9);
        material.backdropRect = Qt.rect(330, 10, 60, 60);
        verify(material.tintAlpha > Tokens.mistClassOverlayDark);
        // Without an area (and in a window smaller than the output) the whole output's range applies.
        material.backdropRect = Qt.rect(0, 0, 0, 0);
        compare(material.tintAlpha, Appearance.mistAlpha("overlay", Tokens.materialDefaultTransparency, material.screenName, Qt.rect(0, 0, 0, 0)));
    }

    // Text straight on the wallpaper (Le Fil's title): the ink that holds 4.5:1 over the whole range, else none (the caller puts a
    // plate of Mist behind it).
    function test_inkOn() {
        const inks = [Tokens.colorDark.text, Tokens.colorLight.text];
        compare(GlassTint.inkOn({lumMin: 0.01, lumMax: 0.1}, inks, 4.5), Tokens.colorDark.text);
        compare(GlassTint.inkOn({lumMin: 0.6, lumMax: 0.95}, inks, 4.5), Tokens.colorLight.text);
        compare(GlassTint.inkOn({lumMin: 0.02, lumMax: 0.88}, inks, 4.5), "");
        compare(GlassTint.inkOn(null, inks, 4.5), "");
    }

    // Increase Contrast raises the Mist by mist.contrastBoost whatever the backdrop and the class, never over Opaque (cahier des
    // charges § 5.2 "Contraste").
    function test_increaseContrastRaisesTheMist() {
        Appearance.dark = true;
        const backs = {};
        backs[material.screenName] = {lumMin: 0.01, lumMax: 0.05};
        Appearance.backdrops = backs;
        Appearance.increaseContrast = true;
        fuzzyCompare(material.tintAlpha, Tokens.mistClassOverlayDark + Tokens.mistContrastBoost, 1e-9);
        material.mistClass = "menu";
        fuzzyCompare(material.tintAlpha, Math.min(Tokens.mistLevelOpaque, Tokens.mistClassMenuDark + Tokens.mistContrastBoost), 1e-9);
        material.mistClass = "overlay";
        Appearance.increaseContrast = false;
        fuzzyCompare(material.tintAlpha, Tokens.mistClassOverlayDark, 1e-9);
    }

    // A host's own alpha (Material.tintAlphaOverride: the menu bar's band) as it is really drawn: Appearance.mistRaised in every
    // appearance, Reduce Transparency and Increase Contrast state (Opaque, raised by mist.contrastBoost, never over Opaque). The
    // Dock's shelf (mistClass "dock", no host alpha) draws what the Dock judges its icons on (Appearance.mistAlpha "dock",
    // R7-REQ-13), and the luminance its icons follow over white is that Mist's over white.
    function test_aHostAlphaAndTheShelfAreWhatTheyDraw() {
        const white = {lumMin: 1, lumMax: 1};
        const host = 0.5;
        for (const dark of [true, false]) {
            for (const reduce of [false, true]) {
                for (const contrast of [false, true]) {
                    Appearance.dark = dark;
                    Appearance.reduceTransparency = reduce;
                    Appearance.increaseContrast = contrast;
                    const label = `${dark ? "dark" : "light"}${reduce ? " reduce transparency" : ""}${contrast ? " increase contrast" : ""}`;
                    material.mistClass = "bar";
                    material.tintAlphaOverride = host;
                    const drawn = Appearance.mistRaised(host, Appearance.effectiveTransparency);
                    fuzzyCompare(material.tintAlpha, drawn, 1e-9, `${label}: the host's alpha drawn`);
                    if (reduce)
                        compare(drawn, Tokens.mistLevelOpaque, `${label}: Opaque`);
                    else if (contrast)
                        fuzzyCompare(drawn, host + Tokens.mistContrastBoost, 1e-9, `${label}: raised`);
                    else
                        compare(drawn, host, `${label}: the host's alpha`);
                    material.tintAlphaOverride = -1;
                    material.mistClass = "dock";
                    const shelf = Appearance.mistAlpha("dock", Appearance.effectiveTransparency, material.screenName, Qt.rect(0, 0, 0, 0));
                    fuzzyCompare(material.tintAlpha, shelf, 1e-9, `${label}: the shelf`);
                    const luma = Appearance.surfaceLumaOver(white, shelf);
                    const tint = GlassTint.luminance(GlassTint.channels(Appearance.colors.materialTint));
                    verify(luma >= Math.min(tint, 1) - 1e-9 && luma <= 1 + 1e-9, `${label}: between the tint and white: ${luma}`);
                    if (reduce)
                        verify(Math.abs(luma - tint) <= (1 - Tokens.mistLevelOpaque) + 1e-9, `${label}: an Opaque shelf is nearly its tint over any wallpaper`);
                    verify(IconModes.overWallpaperLook(2, false, Appearance.effectiveTransparency, false, false, 0, Tokens, luma) === (luma >= Tokens.iconModeSurfaceToneThreshold - Tokens.iconModeSurfaceToneHysteresis && luma < Tokens.iconModeClearSmokeSurfaceMax), `${label}: the smoked rule on ${luma}`);
                }
            }
        }
        Appearance.dark = true;
        Appearance.reduceTransparency = false;
        Appearance.increaseContrast = false;
    }

    function test_materialFollowsItsClassAndOutput() {
        Appearance.dark = true;
        Appearance.transparency = Tokens.materialDefaultTransparency;
        compare(material.tintAlpha, 0.82);
        const backs = {};
        backs[material.screenName] = {lumMin: 0.01, lumMax: 0.05};
        Appearance.backdrops = backs;
        fuzzyCompare(material.tintAlpha, Tokens.mistClassOverlayDark, 1e-9);
        material.mistClass = "dock";
        fuzzyCompare(material.tintAlpha, Tokens.mistClassDockDark, 1e-9);
        // Light Mist: the class densities x mist.levelLightScale, the floor still under them.
        material.mistClass = "overlay";
        Appearance.mistLevel = "light";
        verify(material.tintAlpha >= Appearance.mistFloor(Appearance.backdrops[material.screenName]) - 1e-9);
        material.mistClass = "notification";
        fuzzyCompare(material.tintAlpha, Math.max(Tokens.mistClassNotificationDark * Tokens.mistLevelLightScale, Appearance.mistFloor(Appearance.backdrops[material.screenName])), 1e-9);
    }
}
