import QtQuick
import QtTest
import Grassfield.Ui

TestCase {
    id: testCase
    name: "Tokens"

    function init() {
        Appearance.dark = true;
        Appearance.transparency = Tokens.materialDefaultTransparency;
        Appearance.reduceTransparency = false;
        Appearance.reduceMotion = false;
    }

    function test_tintAlphaEndpoints() {
        compare(Appearance.tintAlpha(0), 1.0);
        fuzzyCompare(Appearance.tintAlpha(1), Tokens.materialTintAlphaMin, 1e-9);
    }

    function test_tintAlphaDefaultIsHighOpacity() {
        fuzzyCompare(Tokens.materialDefaultTransparency, 0.25, 1e-9);
        fuzzyCompare(Appearance.tintAlpha(0.25), 1 - 0.25 * (1 - Tokens.materialTintAlphaMin), 1e-9);
        // Frosted at the default: the tint is at most 0.85 (master-prompt 5.5), and above the A2 clamp (unclamped).
        verify(Appearance.tintAlpha(0.25) <= 0.85 + 1e-9);
        verify(Appearance.tintAlpha(0.25) >= Tokens.materialTintAlphaClamp);
    }

    function test_tintAlphaClampOnlyAtHighTransparency() {
        // Up to tintClampUntil the tint never drops below the clamp; the clamp is not active at the default.
        for (const t of [0.3, 0.4, 0.5, 0.6])
            verify(Appearance.tintAlpha(t) >= Tokens.materialTintAlphaClamp - 1e-9);
        fuzzyCompare(Appearance.tintAlpha(0.6), Tokens.materialTintAlphaClamp, 1e-9);
        fuzzyCompare(Appearance.tintAlpha(Tokens.materialTintClampUntil), Tokens.materialTintAlphaClamp, 1e-9);
        // Past it the slider keeps working, down to tintAlphaMin at 1.
        verify(Appearance.tintAlpha(0.8) < Tokens.materialTintAlphaClamp);
        verify(Appearance.tintAlpha(0.9) < Appearance.tintAlpha(0.8));
    }

    function test_tintAlphaMonotonicAndClamped() {
        verify(Appearance.tintAlpha(0.6) <= Appearance.tintAlpha(0.3));
        verify(Appearance.tintAlpha(0.6) < Appearance.tintAlpha(0.1));
        verify(Appearance.tintAlpha(1) < Appearance.tintAlpha(0.6));
        compare(Appearance.tintAlpha(-5), 1.0);
        fuzzyCompare(Appearance.tintAlpha(7), Tokens.materialTintAlphaMin, 1e-9);
    }

    // GF-125: the compositor blur follows the transparency (docs/specs/ui.md "Material blur").
    function test_blurDefaultIsWhatTheConfigShips() {
        compare(Appearance.blurSize(Tokens.materialDefaultTransparency), 18, "looknfeel.lua ships size 18");
        compare(Appearance.blurPasses(Tokens.materialDefaultTransparency), 2, "and 2 passes, the Balanced effects");
        compare(Appearance.compositorBlurSize, 18);
        compare(Appearance.compositorBlurPasses, 2);
    }

    // A11-25, cahier des charges section 5.2: Full 3 passes, Balanced 2, Reduced no blur; Light Mist blurs less than Mist.
    function test_theThreeEffects() {
        compare(Appearance.effects, "balanced", "the default");
        Appearance.effects = "full";
        compare(Appearance.compositorBlurPasses, 3);
        verify(Appearance.blurPasses(0.05) < 3, "a nearly opaque material uses fewer passes");
        Appearance.effects = "reduced";
        compare(Appearance.compositorBlurPasses, 0);
        verify(Appearance.effectiveTransparency > 0, "the tint and the grain stay");
        Appearance.effects = "balanced";
        Appearance.mistLevel = "light";
        compare(Appearance.blurSize(0.25), Math.round(18 * 18 / 28));
        Appearance.mistLevel = "mist";
        compare(Appearance.blurSize(0.25), 18);
    }

    function test_blurGrowsWithTransparency() {
        let last = 0;
        for (let t = 0; t <= 1.0001; t += 0.05) {
            const size = Appearance.blurSize(t);
            verify(size >= last, "size is monotonic at " + t);
            last = size;
        }
        compare(Appearance.blurSize(0), Tokens.materialBlurSizeMin);
        compare(Appearance.blurSize(1), Tokens.materialBlurSizeMax);
        verify(Appearance.blurSize(0.05) < Appearance.blurSize(0.25), "a less transparent material blurs less");
        verify(Appearance.blurSize(0.6) > Appearance.blurSize(0.25), "a more transparent one blurs more");
        compare(Appearance.blurSize(-3), Tokens.materialBlurSizeMin);
        compare(Appearance.blurSize(9), Tokens.materialBlurSizeMax);
    }

    function test_blurFollowsTheEffectiveTransparency() {
        Appearance.transparency = 0.6;
        compare(Appearance.compositorBlurSize, Appearance.blurSize(0.6));
        Appearance.reduceTransparency = true;
        compare(Appearance.compositorBlurSize, Tokens.materialBlurSizeMin, "Reduce Transparency: the minimum, and no surface asks for blur");
    }

    function test_reduceTransparencyIsOpaque() {
        Appearance.transparency = 0.5;
        fuzzyCompare(Appearance.effectiveTransparency, 0.5, 1e-9);
        Appearance.reduceTransparency = true;
        compare(Appearance.effectiveTransparency, 0);
        compare(Appearance.tintAlpha(Appearance.effectiveTransparency), 1.0);
    }

    function test_reduceMotionCapsDurations() {
        compare(Appearance.duration(350), 350);
        Appearance.reduceMotion = true;
        compare(Appearance.duration(350), Tokens.motionReducedMax);
        compare(Appearance.duration(50), 50);
        verify(Tokens.motionReducedMax <= 100);
    }

    function test_appearanceSelectsPalette() {
        compare(Appearance.colors.text, Tokens.colorDark.text);
        Appearance.dark = false;
        compare(Appearance.colors.text, Tokens.colorLight.text);
    }

    function test_paletteRolesMatch() {
        const dark = Object.keys(Tokens.colorDark).sort();
        const light = Object.keys(Tokens.colorLight).sort();
        compare(dark.join(","), light.join(","));
        for (const role of dark) {
            verify(/^#[0-9A-Fa-f]{6}$/.test(Tokens.colorDark[role]), role);
            verify(/^#[0-9A-Fa-f]{6}$/.test(Tokens.colorLight[role]), role);
        }
    }

    function test_sizes() {
        compare(Tokens.menubarHeight, 24);
        verify(Tokens.dockIconSize > 0);
        compare(Tokens.motionCurveStandard.length % 6, 0);
        compare(Tokens.typographyFamily, "Inter");
        compare(Tokens.typographyFallbackFamily, "Noto Sans");
    }

    // F1 fidelity pass 1 (docs/testing/f1-reference-gaps.md): the measured values, in points.
    function test_referenceMetrics() {
        compare(Tokens.menuItemHeight, 24);
        compare(Tokens.menuSeparatorHeight, 11);
        compare(Tokens.radiusMenu, 12);
        compare(Tokens.controlToggleWidth, 36);
        compare(Tokens.controlToggleHeight, 16);
        compare(Tokens.controlToggleKnobWidth, 21);
        compare(Tokens.controlToggleKnobHeight, 12);
        compare(Tokens.controlSliderTrack, 6);
        compare(Tokens.menubarItemPadding, 10);
        compare(Tokens.panelAlertWidth, 260);
        compare(Tokens.searchWidth, 520);
        compare(Tokens.searchRowHeight, 48);
        compare(Tokens.widgetRadius, Tokens.radiusBanner, "widgets float in the Feed's column, with the banners");
        compare(Tokens.widgetDesktopMargin, 16);
        compare(Tokens.overviewTileWidth, 138);
        compare(Tokens.filesIconCellWidth, 112);
        compare(Tokens.desktopIconCellWidth, 112);
        compare(Tokens.filesInfoWindowWidth, 264);
        // Quick Settings: 4 columns of 63 with 13 gaps are 291 wide; the Notifications column is a banner wide.
        compare(Tokens.panelControlCenterWidth, 4 * Tokens.quicksettingsCell + 3 * Tokens.quicksettingsGap);
        compare(Tokens.quicksettingsCell, 63);
        compare(Tokens.quicksettingsIconDisk, 36);
        compare(Tokens.panelCcIconButton, Tokens.quicksettingsIconDisk);
        // Controls that share a size with the icon disk by accident keep their own tokens.
        compare(Tokens.panelCcJoinButton, 30);
        verify(Tokens.panelCcJoinButton <= Tokens.panelCcRowHeight);
        // One of the two icon-button sizes (UI audit of 2026-12-12, K14: it was 26).
        compare(Tokens.panelCcTransportButton, Tokens.controlToolButtonCompactSize);
        // At least density.minHit (R-5.4.3; UI audit of 2026-12-12, K4: it was 22).
        compare(Tokens.panelWidgetTransportButton, Tokens.densityMinHit);
        compare(Tokens.notificationCenterWidth, Tokens.notificationBannerWidth);
        fuzzyCompare(Tokens.materialSeparatorOpacityLight, 0.08, 1e-9);
        Appearance.dark = false;
        fuzzyCompare(Appearance.separatorOpacity, Tokens.materialSeparatorOpacityLight, 1e-9);
        Appearance.dark = true;
        fuzzyCompare(Appearance.separatorOpacity, Tokens.materialSeparatorOpacity, 1e-9);
    }

    // Owner decision Q-56: one tooltip delay, 500 ms, the Dock's names included (dock.tooltipDelay refers to it); the warm window
    // that shows the next name at once stays, shorter than the delay it skips.
    function test_oneTooltipDelay() {
        compare(Tokens.controlTooltipDelay, 500);
        compare(Tokens.dockTooltipDelay, Tokens.controlTooltipDelay);
        verify(Tokens.dockTooltipWarm > 0);
    }

    Component {
        id: toolButtonComponent
        ToolButton {
            iconName: "plus"
            accessibleName: "Add"
        }
    }

    // Two icon-button sizes and no third (UI audit of 2026-12-12, K14; docs/design-system.md section 12.7): the regular 28 box
    // with a 20 symbol and the compact 24 box with a 16 symbol, both symbols at an optical size of the grid (Q-49) and both
    // boxes at least the hit target (R-5.4.3); a ToolButton takes one by `compact`.
    function test_iconButtonSizes() {
        compare(Tokens.controlToolButtonSize, 28);
        compare(Tokens.controlToolIconSize, 20);
        compare(Tokens.controlToolButtonCompactSize, 24);
        compare(Tokens.controlToolIconCompactSize, 16);
        verify(Tokens.controlToolButtonCompactSize >= Tokens.densityMinHit, "the compact box is still a hit target");
        compare(Tokens.controlToolButtonSize - Tokens.controlToolIconSize, Tokens.controlToolButtonCompactSize - Tokens.controlToolIconCompactSize,
                "the same room round the symbol in both");
        for (const size of [Tokens.controlToolIconSize, Tokens.controlToolIconCompactSize])
            verify([16, 20, 24].indexOf(size) >= 0, "an optical size of the symbol grid: " + size);
        const regular = createTemporaryObject(toolButtonComponent, testCase);
        compare(regular.implicitWidth, Tokens.controlToolButtonSize);
        compare(regular.implicitHeight, Tokens.controlToolButtonSize);
        compare(regular.glyphSize, Tokens.controlToolIconSize);
        const compact = createTemporaryObject(toolButtonComponent, testCase, {compact: true});
        compare(compact.implicitWidth, Tokens.controlToolButtonCompactSize);
        compare(compact.implicitHeight, Tokens.controlToolButtonCompactSize);
        compare(compact.glyphSize, Tokens.controlToolIconCompactSize);
        // The sites that had a size of their own take one of the two (the transports, a list's footer, the Feed's close).
        compare(Tokens.panelCcTransportButton, Tokens.controlToolButtonCompactSize);
        compare(Tokens.panelWidgetTransportButton, Tokens.controlToolButtonCompactSize);
        compare(Tokens.settingsFooterButtonWidth, Tokens.controlToolButtonCompactSize);
        compare(Tokens.emojiBarButtonSize, Tokens.controlToolButtonSize);
    }

    Component {
        id: materialComponent
        Material {
            width: 100
            height: 40
            mistClass: "panel"
        }
    }

    // The host asks for a blur region while the surface is not opaque; its tint is its Mist class's (the former glass's one tint,
    // Appearance.tintAlpha(0.25), and its opaque 1 went with the glass: Reduce Transparency is the Mist's Opaque level).
    function test_materialBlurContract() {
        const m = createTemporaryObject(materialComponent, testCase);
        verify(m !== null);
        verify(m.blurActive);
        fuzzyCompare(m.tintAlpha, Appearance.mistAlpha("panel", Tokens.materialDefaultTransparency, m.screenName, m.glassRect), 1e-9);
        Appearance.reduceTransparency = true;
        verify(!m.blurActive);
        compare(m.tintAlpha, Tokens.mistLevelOpaque);
    }
}
