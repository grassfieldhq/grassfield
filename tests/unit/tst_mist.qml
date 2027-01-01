import QtQuick
import QtTest
import Grassfield.Ui

// Highland Mist, the lot 1 prototype (cahier des charges § 5.2, R-5.2.1, R-5.2.2; docs/design-system.md section 4; ADR-0068): a
// Material with a Mist class takes the class density at the Mist level, Light Mist's x0.78, Opaque's 1 at transparency 0,
// Increase Contrast's +0.12 without grain and with the edge doubled; it never goes under the alpha that keeps its text legible
// (the legibility floor, Appearance.mistFloor); it draws the dew rim and the matt edge, never the specular rims; its grain is laid
// in window coordinates. Quick Settings was the surface it was prototyped on; every surface is Mist since lot 4, and every
// Material since the glass was retired after lot 6: one that names no class is the panel class.
TestCase {
    id: testCase
    name: "Mist"
    width: 400
    height: 300
    visible: true
    when: windowShown

    Component {
        id: materialComponent
        Material {
            x: 30
            y: 40
            width: 200
            height: 120
            radius: Tokens.quicksettingsRadiusTile
        }
    }

    function cleanup() {
        Appearance.dark = false;
        Appearance.increaseContrast = false;
        Appearance.reduceTransparency = false;
        Appearance.transparency = Tokens.materialDefaultTransparency;
        Appearance.mistLevel = "mist";
    }

    function make(mistClass) {
        const m = createTemporaryObject(materialComponent, testCase, {mistClass: mistClass});
        verify(m);
        return m;
    }

    function named(item, name) {
        for (let i = 0; i < item.children.length; i++) {
            if (item.children[i].objectName === name)
                return item.children[i];
        }
        return null;
    }

    function test_theClassDensityAtTheDefaultTransparency() {
        const t = Tokens.materialDefaultTransparency;
        for (const dark of [false, true]) {
            Appearance.dark = dark;
            // The Dock carries no text over the backdrop: its density is the class value itself.
            compare(Appearance.mistAlpha("dock", t, "", Qt.rect(0, 0, 0, 0)), dark ? Tokens.mistClassDockDark : Tokens.mistClassDockLight);
            // A class with text is never under what keeps that text legible (the legibility floor over the backdrop, here the
            // worst case: no backdrop is known; lot 4 moved the floor under mist.*).
            const panel = Appearance.mistAlpha("panel", t, "", Qt.rect(0, 0, 0, 0));
            verify(panel >= (dark ? Tokens.mistClassPanelDark : Tokens.mistClassPanelLight));
            verify(panel >= Appearance.mistFloor(null) - 1e-9);
            verify(panel <= Tokens.mistLevelOpaque);
        }
    }

    function test_theLevels() {
        const t = Tokens.materialDefaultTransparency;
        Appearance.mistLevel = "light";
        compare(Appearance.mistAlpha("dock", t, "", Qt.rect(0, 0, 0, 0)), Tokens.mistClassDockLight * Tokens.mistLevelLightScale);
        Appearance.mistLevel = "mist";
        // Opaque: the transparency at 0 (the slider at its end, or Reduce Transparency through effectiveTransparency).
        compare(Appearance.mistAlpha("dock", 0, "", Qt.rect(0, 0, 0, 0)), Tokens.mistLevelOpaque);
        Appearance.reduceTransparency = true;
        const m = make("panel");
        compare(m.tintAlpha, Tokens.mistLevelOpaque);
        verify(!m.grainShown, "Opaque has no grain");
    }

    // The transparency slider keeps working on the class values: more transparency, a lighter tint, never above Opaque.
    function test_theSliderMovesTheDensity() {
        const a = Appearance.mistAlpha("dock", 0.6, "", Qt.rect(0, 0, 0, 0));
        const b = Appearance.mistAlpha("dock", Tokens.materialDefaultTransparency, "", Qt.rect(0, 0, 0, 0));
        const c = Appearance.mistAlpha("dock", 0.1, "", Qt.rect(0, 0, 0, 0));
        verify(a < b && b < c, [a, b, c].join(" "));
        verify(c <= Tokens.mistLevelOpaque);
    }

    function test_increaseContrast() {
        const t = Tokens.materialDefaultTransparency;
        const before = Appearance.mistAlpha("dock", t, "", Qt.rect(0, 0, 0, 0));
        const m = make("panel");
        verify(m.grainShown);
        const edge = m.mistEdgeOpacity;
        Appearance.increaseContrast = true;
        fuzzyCompare(Appearance.mistAlpha("dock", t, "", Qt.rect(0, 0, 0, 0)), Math.min(Tokens.mistLevelOpaque, before + Tokens.mistContrastBoost), 1e-9);
        verify(!m.grainShown, "Increase Contrast takes the grain away");
        fuzzyCompare(m.mistEdgeOpacity, 2 * edge, 1e-9, "and doubles the edge");
    }

    // A Material that names no class is the panel class (Material.mistClass's default), and a name the class table does not
    // know, an empty one included, draws as the panel class: no Material falls back to the former glass.
    function test_aMaterialWithNoClassIsThePanelMist() {
        const plain = createTemporaryObject(materialComponent, testCase);
        verify(plain);
        compare(plain.mistClass, "panel");
        verify(plain.mist);
        const panel = make("panel");
        for (const m of [plain, make(""), make("unknown")]) {
            verify(m.mist, "Mist: " + m.mistClass);
            fuzzyCompare(m.tintAlpha, panel.tintAlpha, 1e-9, "the panel's tint: \"" + m.mistClass + "\"");
            compare(m.elevation, "", "the panel's shadow: \"" + m.mistClass + "\"");
            verify(m.grainShown && named(m, "mistGrain").visible, "the grain: \"" + m.mistClass + "\"");
            verify(named(m, "mistRim").visible, "the dew rim: \"" + m.mistClass + "\"");
        }
    }

    // The rim ends half-way round the corners, not on the straight sides (audit of January 2027, VQ-002).
    function test_theDewRimEndsInTheCorners() {
        const m = make("panel");
        m.radius = Tokens.radiusPanel;
        const rim = named(m, "mistRim");
        verify(rim.clip && rim.height < m.radius / 2, "above the sides: " + rim.height);
        verify(rim.height >= 2 * m.hairline, "the top edge whole");
        m.radius = 0;
        verify(rim.height >= 2 * m.hairline, "square corners too");
    }

    function test_mistDrawsItsRimAndEdgeNeverTheSpecularRims() {
        const m = make("panel");
        verify(m.mist);
        verify(Qt.colorEqual(m.tintColor, Appearance.colors.materialTint), "the material tint: " + m.tintColor);
        verify(Qt.colorEqual(m.tintColor, Tokens.mistTintLight), "the Mist tint is the material tint: " + m.tintColor);
        verify(named(m, "mistRim").visible, "the dew rim");
        verify(named(m, "mistGrain").visible, "the grain");
        verify(Qt.colorEqual(m.mistEdgeColor, Tokens.colorBrand.forest), "a Forêt edge in the light appearance: " + m.mistEdgeColor);
        compare(m.mistEdgeOpacity, Tokens.mistEdgeOpacityLight);
        compare(m.mistRimOpacity, Tokens.mistRimOpacityLight);
        Appearance.dark = true;
        compare(m.mistEdgeOpacity, Tokens.mistEdgeOpacityDark);
        compare(m.mistRimOpacity, Tokens.mistRimOpacityDark);
        verify(Qt.colorEqual(m.tintColor, Tokens.mistTintDark), "the dark Mist tint: " + m.tintColor);
        // No specular rim on Mist: every rim item but the dew rim is hidden (the matt edge, white in the dark appearance, is
        // "materialEdge", outside the rim).
        verify(named(m, "materialEdge").visible, "the matt edge");
        let specular = 0;
        for (let i = 0; i < m.children.length; i++) {
            const c = m.children[i];
            if (c.objectName === "" && c.visible && c.border !== undefined && c.color !== undefined && c.border.width > 0 && Qt.color(c.border.color).hslLightness > 0.9)
                specular++;
        }
        compare(specular, 0);
    }

    // The grain is fixed to the screen: the shader lays it by the fragment's own position in the window (gl_FragCoord), so a
    // surface that moves, measured or not, never carries its grain along (R-7.7).
    function test_theGrainIsLaidInWindowCoordinates() {
        const m = make("panel");
        tryCompare(m, "windowOrigin", Qt.point(30, 40));
        const g = named(m, "mistGrain");
        compare(g.origin, undefined, "no origin to measure");
        verify(g.dpr > 0);
        compare(g.tile, Tokens.mistGrainTile);
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../ui/Grassfield/Ui/shaders/grain.frag"), false);
        xhr.send();
        verify(xhr.responseText.indexOf("texture(grain, fract(gl_FragCoord.xy / (max(dpr, 1.0) * tile)))") >= 0, "laid by gl_FragCoord");
        verify(xhr.responseText.indexOf("origin") < 0, "no origin uniform");
        // The tile is the generated one (ui/tools/gen-mist-grain.py) and loads.
        tryCompare(g.grain, "status", Image.Ready);
        compare(g.grain.sourceSize.width, Tokens.mistGrainTile);
    }
}
