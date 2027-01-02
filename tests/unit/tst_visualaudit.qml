import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/menubar/ClockFormat.js" as Clock

// Values of the visual audit 2026-10-25 (docs/audits/visual-tahoe-2026-10-25.md, "Priorities" 1-7): the measured
// numbers the tokens now carry, and the geometry derived from them. A change here is a design decision, not a refactor.
TestCase {
    name: "VisualAudit"

    // Priority 1: the plain menu text inset is menu padding + item padding (the audit measured 16, there were 37 to 38).
    function test_menuTextInsetWithoutSlot() {
        const inset = Tokens.menuPadding + Tokens.menuItemPadding;
        verify(inset >= 15 && inset <= 16);
        verify(inset + Tokens.menuIconSize + Tokens.spacingSm >= 37);
    }

    // Priority 2: Search rows, in the type scale since the UI audit of 2026-12-09 (5.7; owner decision Q-35): the title in the body
    // role, its line in the callout role, rows of 48 in one Search panel whose first row is the query's field, as in Apps.
    function test_searchRowMetrics() {
        compare(Tokens.searchTitleSize, Tokens.typographyBodySize, "the body role");
        compare(Tokens.searchSubtitleSize, Tokens.typographyCalloutSize, "the callout role");
        compare(Tokens.searchRowRadius, Tokens.searchPanelRadius - Tokens.searchRowInset, "nested in the panel");
        compare(Tokens.searchRowInset, Tokens.spacingMd);
        compare(Tokens.searchRowHeight, 48);
        // Two lines of the row type fit the row, with room above and below.
        verify(Tokens.searchTitleSize * 1.2 + Tokens.searchSubtitleSize * 1.2 + 2 * Tokens.spacingXs < Tokens.searchRowHeight);
        // The icon ends before the text starts, with a gap; the icon stands inside the selected row's plate.
        const iconEnd = Tokens.searchRowIconInset + Tokens.searchRowIconSize;
        compare(Tokens.searchRowTextInset - iconEnd, Tokens.spacingMd);
        compare(Tokens.searchRowIconInset - Tokens.searchRowInset, Tokens.spacingMd);
        // The field is in the panel: the shared search field, Apps' panel corner and place, no capsule of its own.
        compare(Tokens.searchPanelRadius, Tokens.radiusPanel);
        compare(Tokens.searchTopFraction, Tokens.launcherTopFraction, "where Apps opens");
        verify(Tokens.searchPanelRadius < (2 * Tokens.searchFieldInset + Tokens.toolbarSearchHeight) / 2, "the empty panel is no pill");
    }

    // Priority 3: notifications. Cards 6 apart, banners start at the column's top, equal 22-pt capsules.
    function test_notificationMetrics() {
        compare(Tokens.notificationBannerGap, 6);
        compare(Tokens.notificationActionHeight, Tokens.controlButtonHeight); // VQ-087
        verify(Tokens.notificationCenterInset >= Tokens.notificationBannerGap);
    }

    // Priority 5: Dock. No band under the icons, the dot inside the padding with its centre 6 above the shelf edge (
    // docs/audits/ui-finesse-2026-10-25/f1-macos27.md § Dock).
    function test_dockMetrics() {
        compare(Tokens.dockIndicatorArea, 0);
        verify(Tokens.dockIndicatorGap >= 0 && Tokens.dockIndicatorGap + Tokens.dockIndicatorSize <= Tokens.dockPadding);
        compare(Tokens.dockPadding - Tokens.dockIndicatorGap - Tokens.dockIndicatorSize / 2, 6);
        verify(Tokens.dockSeparatorSpace > 2 * Tokens.dockSpacing + Tokens.dockSeparatorWidth);
        verify(Tokens.dockSeparatorOpacity >= 0.25);
        // The room above the shelf holds the label (24 + 7 tail) and the 8-pt gap to the shelf.
        verify(Tokens.dockTooltipArea >= 24 + 7 + Tokens.dockTooltipGap);
    }

    // Priority 6: light controls on light glass. White chips and wells, a 6 % grey secondary button, and the dark appearance
    // keeps the material fill.
    function test_lightControlFills() {
        const dark = Appearance.dark;
        Appearance.dark = false;
        // Near-white chips on the window paper: the vegetal #FBFCFA since palette v2 (cahier R-5.5.2, docs/design-system.md § 2.2;
        // the warm white #FDFCF9 of 2026-10-30 before).
        compare(Appearance.chipFill.r, Qt.color(Tokens.colorLight.chipFill).r);
        for (const channel of [Appearance.chipFill.r, Appearance.chipFill.g, Appearance.chipFill.b])
            verify(channel > 0.97, "a near-white chip: " + channel);
        fuzzyCompare(Appearance.chipFill.a, Tokens.materialChipFillOpacityLight, 0.01);
        fuzzyCompare(Appearance.buttonFill.a, Tokens.materialFillOpacityLight, 0.01);
        verify(Appearance.buttonFill.r < 0.1);
        fuzzyCompare(Appearance.lightWellFill.a, Tokens.materialWellFillOpacityLight, 0.01);
        verify(Tokens.materialFillOpacityLight <= 0.08);
        Appearance.dark = true;
        fuzzyCompare(Appearance.chipFill.a, Tokens.materialFillOpacity, 0.01);
        fuzzyCompare(Appearance.buttonFill.a, Tokens.materialFillOpacity, 0.01);
        Appearance.dark = dark;
    }

    // Priority 8: Quick Settings. The glyph in a disk is about 20, a 1x1 module is a circle one cell wide.
    function test_quickSettingsMetrics() {
        compare(Tokens.quicksettingsDiskGlyph, 20);
        verify(Tokens.quicksettingsDiskGlyph < Tokens.quicksettingsIconDisk);
        // A circle module (cols 1, rows 1) is rounded to a full circle by Module's radius rule (height <= cell).
        verify(Tokens.quicksettingsCell > 0);
    }

    // Priority 9: Apps; since lot 5 (cahier des charges section 6.9, docs/design-system.md section 12.15, ADR-0068) the search
    // field is inside the panel: the heading's row ("Apps" and the 280-wide field) at the panel's padding, the 26-pt chips
    // a spacing.md under it (Model.headerLayout, tests/unit/tst_appsheader.qml; launcher.chipsTop, 20 below the top, is retired
    // with the capsule above the panel), the first icon row about 34 under the chips.
    function test_appsHeaderMetrics() {
        compare(Tokens.launcherFieldWidth, 280);
        const inner = Tokens.launcherPanelWidth - 2 * Tokens.launcherPadding;
        verify(inner - Tokens.launcherFieldWidth - Tokens.spacingMd >= inner / 2, "the field leaves the heading at least half the row");
        compare(Tokens.launcherChipHeight, 26);
        // The gap to the grid and the grid's own top margin (spacing.sm): about 34 to the first icon.
        const toIcons = Tokens.launcherGridGap + Tokens.spacingSm;
        verify(toIcons >= 30 && toIcons <= 42, String(toIcons));
    }

    // Priority 10, ADR-0024 lot 1: the Settings sidebar (10 pt inset for the selection, 32-pt rows, a 20-pt column for its symbols, which carry no tile since the UI audit of 2026-12-09, 5.10); Files rows 32.
    function test_sidebarMetrics() {
        compare(Tokens.settingsSidebarInset, 10);
        compare(Tokens.settingsSidebarItemHeight, 32);
        compare(Tokens.settingsSidebarIconSize, 20);
        verify(Tokens.settingsSidebarGlyphSize < Tokens.settingsSidebarIconSize);
        compare(Tokens.filesSidebarItemHeight, 32);
        verify(Tokens.settingsSidebarItemRadius > Tokens.radiusControl);
    }

    // Priority 11, amended by the UI audit of 2026-12-09 (section 8.2): toolbar capsules are as tall as the window capsule,
    // and their buttons fill them.
    function test_toolbarCapsules() {
        compare(Tokens.toolbarCapsule, Tokens.windowCapsuleHeight);
        compare(Tokens.toolbarGroupButton, Tokens.toolbarCapsule);
        verify(Tokens.filesSearchWidth >= 180);
    }

    // Priority 12: Overview. The wallpaper is not dimmed (docs/audits/ui-finesse-2026-10-25/f1-macos27.md § Mission
    // Control), a desktop is a miniature of its windows.
    function test_overviewMetrics() {
        compare(Tokens.overviewBackdropOpacity, 0);
        // Reduce Transparency keeps its opaque dim.
        verify(Tokens.overviewBackdropOpacityOpaque > 0.8);
        // And as sharp as before the opening (VQ-103): a full-screen blur used to come at once when the opening ended.
        verify(!/^\s*BackgroundEffect\.|\bRegion \{\s*id:/m.test(readFile(Qt.resolvedUrl("../../shell/overview/OverviewBackdrop.qml"))));
        verify(Tokens.overviewMiniMaxWindows >= 4);
        verify(Tokens.overviewMiniIconScale > 0 && Tokens.overviewMiniIconScale < 1);
    }

    function readFile(url) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", url, false);
        xhr.send();
        return xhr.responseText;
    }

    // Priority 7: menu bar. 16-pt glyphs with heavier strokes (our own SVGs, icons-bar/ the bold weight of
    // branding/icons/symbolic), every status glyph at that one size (the UI audit of 2026-12-09, 5.1: the Wi-Fi and the speaker
    // were scaled 1.3 and 1.25 beside the others; they are drawn to fill the grid instead), a floating highlight, desktop icons
    // 10 from the edge.
    function test_menuBarMetrics() {
        compare(Tokens.menubarIconSize, 16);
        // The app name starts at 48 and the mark is centred at 20: inset + icon + two paddings.
        compare(Tokens.menubarInsetLeft + Tokens.menubarIconSize + 2 * Tokens.menubarItemPadding, 48);
        compare(Tokens.menubarInsetLeft + Tokens.menubarIconSize / 2, 20);
        // One margin at both ends, from the spacing scale (R-4.5.2).
        compare(Tokens.menubarInsetLeft, Tokens.spacingMd);
        compare(Tokens.menubarInsetRight, Tokens.spacingMd);
        // The speaker's body fills the grid: its ink (17 units and the stroke, 18.75 of 24) is 12-13.5 tall at the one size.
        const speakerInk = Tokens.menubarIconSize * 18.75 / 24;
        verify(speakerInk >= 12 && speakerInk <= 13.5, String(speakerInk));
        const bar = readFile(Qt.resolvedUrl("../../shell/menubar/MenuBar.qml"));
        verify(!/IconScale/.test(bar), "no status glyph is scaled beside the others");
        verify(Tokens.menubarHoverInsetTop >= 1 && Tokens.menubarHoverInsetBottom >= 1);
        compare(Tokens.desktopIconMargin, 10);
    }

    function test_barGlyphsAreTheBoldWeightOfTheSameSymbols() {
        // The Grassfield mark is not one of them: the menu bar draws it with GrassfieldMark (ADR-0040).
        verify(!readFile(Qt.resolvedUrl("../../ui/Grassfield/Ui/icons-bar/grassfield-logo.svg")), "no heavy twin of the mark");
        const names = ["wifi-1", "wifi-2", "wifi-3", "wifi-off", "network-wired", "volume-1", "volume-2", "volume-3", "volume-mute",
            "battery", "battery-charging", "search", "now-playing", "moon", "control-center", "record-stop", "capture-selection", "desktop", "checkmark", "cup"];
        for (const n of names) {
            for (const size of ["", "20/", "16/"]) {
                const base = readFile(Qt.resolvedUrl("../../ui/Grassfield/Ui/icons/" + size + n + ".svg"));
                const bar = readFile(Qt.resolvedUrl("../../ui/Grassfield/Ui/icons-bar/" + size + n + ".svg"));
                verify(base.length > 0 && bar.length > 0 && bar !== base, size + n);
            }
        }
    }


    Component {
        id: markImage

        Image {
            sourceSize: Qt.size(96, 96)
        }
    }

    // The Grassfield mark's two files (branding/LICENSES.md, ADR-0040 "Brand"): grassfield-logo is the 16-24 px optical
    // version in one file (the website draws it; the interface draws GrassfieldMark from the hills files below);
    // grassfield-logo-full is the full mark for 32 px and more (the brand kit, the website, the boot screen). This is the test
    // that keeps them loadable: both decode with Qt's SVG reader, on the 24 grid, and stay two different drawings. The hills
    // files GrassfieldMark draws decode too, 96 units wide (the mark's width) by the hills' height (mark.*Hills).
    function test_markFilesLoad() {
        const dir = "../../ui/Grassfield/Ui/icons/";
        for (const n of ["grassfield-logo", "grassfield-logo-full"]) {
            const img = createTemporaryObject(markImage, null, {source: Qt.resolvedUrl(dir + n + ".svg")});
            verify(img, n);
            tryVerify(() => img.status === Image.Ready || img.status === Image.Error, 3000, n);
            compare(img.status, Image.Ready, n);
            compare(img.implicitWidth, 96, n);
            compare(img.implicitHeight, 96, n);
            verify(readFile(Qt.resolvedUrl(dir + n + ".svg")).indexOf('viewBox="0 0 24 24"') >= 0, n);
        }
        verify(readFile(Qt.resolvedUrl(dir + "grassfield-logo.svg")) !== readFile(Qt.resolvedUrl(dir + "grassfield-logo-full.svg")));
        const hills = {"grassfield-mark-hills-optical": Tokens.markOpticalHills, "grassfield-mark-hills": Tokens.markFullHills};
        for (const n in hills) {
            const url = Qt.resolvedUrl("../../ui/Grassfield/Ui/mark/" + n + ".svg");
            const img = createTemporaryObject(markImage, null, {source: url, sourceSize: Qt.size(96, 40)});
            verify(img, n);
            tryVerify(() => img.status === Image.Ready || img.status === Image.Error, 3000, n);
            compare(img.status, Image.Ready, n);
            const box = /viewBox="0 0 96 ([0-9.]+)"/.exec(readFile(url));
            verify(box, n + ": 96 units wide");
            fuzzyCompare(Number(box[1]) / 96, hills[n], 1e-4, n + ": the hills' height");
        }
    }

    function test_menuBarClockGap() {
        verify(Tokens.menubarClockGap.length >= 2);
        compare(Clock.join("Sat Oct 17", "09:41", Tokens.menubarClockGap), "Sat Oct 17" + Tokens.menubarClockGap + "09:41");
    }

    // WCAG relative luminance and contrast of two "#rrggbb" colours.
    function lum(hex) {
        const ch = k => {
            const v = parseInt(hex.substr(1 + 2 * k, 2), 16) / 255;
            return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        };
        return 0.2126 * ch(0) + 0.7152 * ch(1) + 0.0722 * ch(2);
    }

    function ratio(a, b) {
        const la = lum(a), lb = lum(b);
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
    }

    // Priority 4: opaque windows. White window, an app-only lighter secondary text that still holds 4.5:1 on it (A2 for
    // windows; the material's textSecondary stays for the shell surfaces).
    function test_windowSurfaceColours() {
        // The vegetal paper of palette v2 (cahier R-5.5.2, docs/design-system.md § 2.2); the warm white #FDFCF9 of 2026-10-30 and
        // #FFFFFF before it.
        compare(Tokens.colorLight.windowBackground, "#FBFCFA");
        for (const palette of [Tokens.colorLight, Tokens.colorDark]) {
            verify(ratio(palette.windowTextSecondary, palette.windowBackground) >= 4.5, palette.windowTextSecondary);
            verify(ratio(palette.text, palette.windowBackground) >= 7);
        }
        // Lighter than the material's secondary text, which is darker for A2 on the blurred wallpaper (light appearance).
        verify(lum(Tokens.colorLight.windowTextSecondary) > lum(Tokens.colorLight.textSecondary));
    }

    // Dark appearance: the window secondary text stays a step below the material's textSecondary, which read like the titles on
    // the window (ADR-0039 Q3). Its value and the window's are palette v2's vegetal ones (cahier R-5.5.2, docs/design-system.md
    // § 2.2): #A3B0A7 (6.8:1) on #1F2722; before, the warm #A4A19C on #2B2925 (ADR-0040).
    function test_darkWindowValues() {
        compare(Tokens.colorDark.windowTextSecondary, "#A3B0A7");
        verify(lum(Tokens.colorDark.windowTextSecondary) < lum(Tokens.colorDark.textSecondary), "a step below the material's");
        compare(Tokens.colorDark.windowBackground, "#1F2722");
    }

    // Search rows follow Accessibility > Text Size like every other text.
    function test_searchTextFollowsTheTextSize() {
        const saved = Appearance.textScale;
        Appearance.textScale = 1;
        compare(Tokens.searchTitleSize, 13);
        compare(Tokens.searchSubtitleSize, 12);
        Appearance.textScale = 1.3;
        compare(Tokens.searchTitleSize, 17);
        compare(Tokens.searchSubtitleSize, 16);
        verify((Tokens.searchTitleSize + Tokens.searchSubtitleSize) * 1.2 < Tokens.searchRowHeight);
        Appearance.textScale = saved;
    }

    // The window surface switch changes the window's own roles only: the popup material (menus, sheets, tooltips, combo popups) in
    // Settings and Files is the one on main, `materialTint`, in both appearances (ADR-0024 lot 1).
    function test_windowSurfaceSwitch() {
        const saved = Appearance.windowSurface;
        const dark = Appearance.dark;
        for (const isDark of [false, true]) {
            Appearance.dark = isDark;
            const pal = isDark ? Tokens.colorDark : Tokens.colorLight;
            Appearance.windowSurface = false;
            compare(String(Appearance.colors.materialTint).toLowerCase(), pal.materialTint.toLowerCase());
            compare(String(Appearance.windowFill).toLowerCase(), pal.materialTint.toLowerCase());
            compare(String(Appearance.windowSecondary).toLowerCase(), pal.textSecondary.toLowerCase());
            Appearance.windowSurface = true;
            compare(String(Appearance.colors.materialTint).toLowerCase(), pal.materialTint.toLowerCase(), "popup material unchanged in an app window");
            compare(String(Appearance.windowFill).toLowerCase(), pal.windowBackground.toLowerCase());
            compare(String(Appearance.windowSecondary).toLowerCase(), pal.windowTextSecondary.toLowerCase());
            compare(String(Appearance.colors.textSecondary).toLowerCase(), pal.textSecondary.toLowerCase());
        }
        Appearance.windowSurface = saved;
        Appearance.dark = dark;
    }

    // Settings pane geometry (ADR-0024 lot 1: groups 468 wide, 20 margins, 10 apart, rows 38).
    function test_settingsMetrics() {
        compare(Tokens.settingsContentMaxWidth, 468);
        compare(Tokens.settingsContentMargin, 20);
        compare(Tokens.settingsGroupGap, 10);
        compare(Tokens.settingsRowHeight, 38);
    }
}
