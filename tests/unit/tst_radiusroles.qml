import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml

// Radius roles and concentric shapes (ADR-0039 step 13, G5; docs/audits/design-polish-2026-10-29.md § 3.11, measured on release
// captures): a Settings group has its own corner, the switcher's selection is a card inside its
// panel, Force Quit's rows and the stack's rows with what holds them, a cover art and a notification's icon tile have their
// own corner, a tiling suggestion's thumbnail is rounded. The Settings group is built here; the shell's surfaces need
// Quickshell, so their sources are read.
TestCase {
    id: tc

    name: "RadiusRoles"
    width: 400
    height: 200
    visible: true
    when: windowShown

    SettingsQml.SettingsGroup {
        id: group
        width: 300
        caption: "Group"
    }

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    // The scale of R-4.5.1 and the roles of docs/design-system.md section 6.1 (the UI audit of 2026-12-09: 44 corners were off the
    // scale): every radius token is a scale value, a role that refers to one, or a drawing's own corner.
    function test_theTokens() {
        compare(Tokens.radiusControl, 6);
        compare(Tokens.radiusHighlight, 7);
        compare(Tokens.radiusMenu, 12);
        compare(Tokens.radiusGroup, 12);
        compare(Tokens.radiusSheet, 17);
        compare(Tokens.radiusPanel, 18);
        compare(Tokens.radiusBanner, 18);
        compare(Tokens.radiusDock, 24);
        compare(Tokens.radiusAlert, 26);
        compare(Tokens.radiusSearch, 26);
        compare(Tokens.radiusHighlight, Tokens.radiusMenu - Tokens.menuPadding, "the menu highlight is nested in the menu");
        compare(Tokens.radiusSmall, Tokens.radiusControl / 2);
        compare(Tokens.radiusArtwork, 10, "the picture role");
        // The Switcher floats (a panel) and its selection is a card inside it.
        compare(Tokens.switcherPanelRadius, Tokens.radiusPanel);
        compare(Tokens.switcherSelectionRadius, Tokens.radiusGroup);
    }

    // Each role's tokens take their primitive (a sample of every role; tokens.json's "ref" binds them, gen-tokens.py checks the
    // values agree).
    function test_theRoles() {
        // Row: a selected row, whatever the sidebar or list.
        for (const r of [Tokens.settingsSidebarItemRadius, Tokens.filesSidebarItemRadius, Tokens.storeSidebarRowRadius, Tokens.previewPlateRadius, Tokens.emojiCellRadius])
            compare(r, Tokens.radiusHighlight);
        // Nested: Search's selected row hugs the panel (the Apps panel's floating corner since the field moved into it, UI audit
        // 5.7).
        compare(Tokens.searchRowRadius, Tokens.searchPanelRadius - Tokens.searchRowInset);
        compare(Tokens.searchPanelRadius, Tokens.radiusPanel);
        // Card: boxes in a window or a panel.
        for (const r of [Tokens.quicksettingsRadiusTile, Tokens.quicksettingsRadiusSlider, Tokens.storeCardRadius, Tokens.storeHeroRadius, Tokens.storeGroundRadius, Tokens.storeFactRadius, Tokens.storeGroupRadius, Tokens.storeNoticeRadius, Tokens.storeLockupHoverRadius, Tokens.plateausRingRadius])
            compare(r, Tokens.radiusGroup);
        // Picture: 10, or the control's 6 under 64 px.
        for (const r of [Tokens.overviewThumbRadius, Tokens.settingsWallpaperTileRadius, Tokens.settingsWallpaperPreviewRadius, Tokens.settingsGlassPreviewRadius, Tokens.storeScreenshotRadius, Tokens.tilingSuggestThumbRadius])
            compare(r, Tokens.radiusArtwork);
        for (const r of [Tokens.settingsAppearanceThumbRadius, Tokens.notificationThumbnailRadius, Tokens.filesPreviewThumbRadius])
            compare(r, Tokens.radiusControl);
        // Floating: over the desktop.
        for (const r of [Tokens.widgetRadius, Tokens.captureThumbnailRadius])
            compare(r, Tokens.radiusBanner);
        // Tile: 0.225 of the edge.
        fuzzyCompare(Tokens.notificationIconRadius, Tokens.notificationBannerIconSize * Tokens.radiusTileRatio, 1e-9);
        compare(Tokens.iconModeSysPlateRadius, Tokens.radiusTileRatio);
        compare(Tokens.storeIconRadiusRatio, Tokens.radiusTileRatio);
        compare(Tokens.radiusDockIcon, Math.round(48 * Tokens.radiusTileRatio));
        // Full: half the height.
        compare(Tokens.windowCapsuleRadius, Tokens.windowCapsuleHeight / 2);
        compare(Tokens.captureCountdownRadius, Tokens.captureCountdownSize / 2);
        // Small.
        compare(Tokens.controlCheckRadius, Tokens.radiusSmall);
    }

    // A corner inside another is never rounder than its container: the Switcher's selection, Quick Settings' tiles.
    function test_noInnerCornerIsRounderThanItsContainer() {
        verify(Tokens.switcherSelectionRadius < Tokens.switcherPanelRadius);
        verify(Tokens.quicksettingsRadiusTile < Tokens.radiusPanel);
        verify(Tokens.storeCardRadius <= Tokens.radiusSheet);
        verify(Tokens.searchRowRadius < Tokens.searchPanelRadius);
    }

    // A Settings group draws the group's corner.
    function test_aSettingsGroupHasItsOwnCorner() {
        const stack = [group];
        let found = false;
        while (stack.length > 0) {
            const it = stack.shift();
            if (String(it).indexOf("QQuickRectangle") === 0 && it.radius === Tokens.radiusGroup && it.width === group.width)
                found = true;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        verify(found, "the group's box takes radius.group");
    }

    // Settings no longer borrows the menus' radius for its groups; Software Update's sheet followed in step 26, and the colour
    // well's popover is the one Popover since the UI audit of 2026-12-12, K6 (radius.popover, its tail).
    function test_settingsBorrowsNoMenuRadius() {
        for (const path of ["ColorWell", "SettingsGroup", "SettingsRow", "ListFooter", "GestureRow", "GestureHeader", "NetworkRow",
                            "BluetoothDeviceRow", "DisplayHeader", "PrinterRow", "LoginItemsPage", "PrivacyCategoryPage",
                            "SoundDeviceTable", "LayoutPickerSheet", "AddPrinterSheet", "AppPickerSheet", "KeyboardShortcutsSheet", "Main",
                            "SoftwareUpdateSheet"])
            verify(source("apps/settings/qml/" + path + ".qml").indexOf("Tokens.radiusMenu") < 0, path);
        verify(source("apps/settings/qml/ColorWell.qml").indexOf("Popover {") >= 0, "the colour well opens the one popover");
    }

    function test_theShellsInnerShapes_data() {
        return [
            {tag: "Force Quit's row, concentric with its well", path: "shell/overlay/ForceQuitPanel.qml", line: "radius: Tokens.radiusControl - Tokens.spacingXs"},
            // The stack opens in a Mist panel (cahier des charges R-4.2.3) with a panel's corner (R-4.5.1): its rows hug that corner.
            {tag: "the stack's back row, concentric", path: "shell/overlay/StackPopup.qml", line: "radius: Tokens.radiusPanel - backRow.x"},
            {tag: "the stack's Open row, concentric", path: "shell/overlay/StackPopup.qml", line: "radius: Tokens.radiusPanel - openRow.x"},
            // One cover art for Quick Settings and for the capsule of what goes on.
            {tag: "the shell's cover art", path: "shell/overlay/controlcenter/Artwork.qml", line: "radius: Tokens.radiusArtwork"},
            {tag: "Quick Settings' cover art", path: "shell/overlay/controlcenter/NowPlaying.qml", line: "Artwork {"},
            {tag: "the capsule's cover art", path: "shell/overlay/ongoing/NowPlayingDetails.qml", line: "Artwork {"},
            {tag: "the Now Playing widget's art", path: "shell/widgets/builtin/nowplaying/NowPlaying.qml", line: "radius: Tokens.radiusArtwork"},
            {tag: "a notification's icon tile", path: "shell/notifications/NotificationContent.qml", line: "radius: Tokens.notificationIconRadius"},
            {tag: "a tiling suggestion's thumbnail", path: "shell/overlay/TilingSuggestions.qml", line: "radius: Tokens.tilingSuggestThumbRadius"}
        ];
    }

    function test_theShellsInnerShapes(data) {
        verify(source(data.path).indexOf(data.line) >= 0, data.tag);
    }

    function test_noDockRadiusInANotification() {
        verify(source("shell/notifications/NotificationContent.qml").indexOf("radiusDockIcon") < 0);
    }

    // The suggestion's thumbnail is masked by its rounded shape, as the Overview's.
    function test_theSuggestionThumbnailIsMasked() {
        const text = source("shell/overlay/TilingSuggestions.qml");
        verify(text.indexOf("maskSource: thumbMask") >= 0);
        verify(/id: thumbMask[\s\S]*?visible: false[\s\S]*?layer\.enabled: true/.test(text));
    }
}
