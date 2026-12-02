import QtQuick
import QtTest
import Grassfield.Ui

// Highland Mist on every surface, the glass retired (cahier des charges R-4.4.1, R-5.2.1, § 5.2; docs/design-system.md sections
// 4.3, 7 and 12; ADR-0068 lots 4 and 6): every Material names its Mist class (shell/security's too since lot 6, R12), popovers
// and alerts their elevation; a class with text is never under the legibility floor; a tail fills with its body's Mist; a close
// capsule with no blur under it follows Reduce Transparency and Increase Contrast. The former glass (a Material with no class)
// is drawn by no surface since lot 6; until its code and tokens go (glass.menu, glass.contrastFrost, material.highlightOpacity*)
// it keeps its look: its inner rim stronger toward the top left, its dark edge raised by Increase Contrast. (Named for the glass
// classes it replaced: lot 4 rewrote it for the Mist.)
TestCase {
    id: tc

    name: "GlassClasses"
    width: 300
    height: 200
    visible: true
    when: windowShown

    Rectangle {
        id: scene
        width: 300
        height: 200
        color: Appearance.colors.windowBackground

        // The former glass (no Mist class): no surface draws it since lot 6; its two tests below go with it.
        Material {
            id: glass
            x: 40
            y: 40
            width: 200
            height: 100
            radius: 20
            shadowEnabled: false
            borderEnabled: false
        }
    }

    Tooltip {
        id: tip
        text: "Finder"
        tail: true
    }

    property bool wasDark: false

    function initTestCase() {
        tc.wasDark = Appearance.dark;
    }

    function cleanup() {
        Appearance.dark = tc.wasDark;
        Appearance.increaseContrast = false;
        Appearance.reduceTransparency = false;
        Appearance.transparency = Tokens.materialDefaultTransparency;
        Appearance.backdrops = {};
        Appearance.mistLevel = "mist";
        glass.borderEnabled = false;
    }

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    // A class that carries text is never under the legibility floor (the worst case over an unknown backdrop), at the Mist and
    // the Light Mist levels, in both appearances; the Dock's shelf takes its density as it is.
    function test_everyClassWithTextHoldsItsFloor() {
        const t = Tokens.materialDefaultTransparency;
        for (const dark of [false, true]) {
            Appearance.dark = dark;
            const floor = Appearance.mistFloor(null);
            verify(floor > 0.5 && floor < Tokens.mistLevelOpaque, "the worst-case floor: " + floor);
            for (const level of ["mist", "light"]) {
                Appearance.mistLevel = level;
                for (const cls of ["bar", "sidebar", "panel", "menu", "notification", "overlay"]) {
                    const a = Appearance.mistAlpha(cls, t, "nowhere", Qt.rect(0, 0, 0, 0));
                    verify(a >= floor - 1e-9, cls + " " + level + (dark ? " dark: " : " light: ") + a);
                    verify(a >= Appearance.mistDensity(cls, t, dark) - 1e-9 || a === Tokens.mistLevelOpaque, cls + ": its density");
                }
                fuzzyCompare(Appearance.mistAlpha("dock", t, "nowhere", Qt.rect(0, 0, 0, 0)), Appearance.mistDensity("dock", t, dark), 1e-9);
            }
        }
        // Over a known dark backdrop in the dark appearance the floor is lower: the class density shows (the overlay is clearer
        // than the worst case).
        Appearance.dark = true;
        Appearance.mistLevel = "mist";
        Appearance.backdrops = {"out": {lumMin: 0.01, lumMax: 0.05}};
        fuzzyCompare(Appearance.mistAlpha("overlay", t, "out", Qt.rect(0, 0, 0, 0)), Tokens.mistClassOverlayDark, 1e-9);
        verify(Appearance.mistAlpha("overlay", t, "nowhere", Qt.rect(0, 0, 0, 0)) > Tokens.mistClassOverlayDark);
    }

    // Every surface declares its Mist class, popovers and alerts their elevation (the shell's are read as source: Quickshell is
    // not loaded here). The list is every file that draws a Material, shell/security's included since lot 6 (R12).
    function test_everySurfaceHasAClass_data() {
        return [
            {tag: "Overview", path: "shell/overview/OverviewWindow.qml", classes: ["overlay", "menu"]},
            {tag: "widget gallery", path: "shell/widgets/WidgetGallery.qml", classes: ["panel"]},
            {tag: "widgets", path: "shell/widgets/WidgetHost.qml", classes: ["panel"]},
            {tag: "weather location", path: "shell/widgets/LocationEditor.qml", classes: ["panel"], elevation: "menu"},
            {tag: "switcher", path: "shell/switcher/SwitcherWindow.qml", classes: ["panel"]},
            {tag: "Plateaus plates", path: "shell/plateaus/Tier.qml", classes: ["panel"]},
            {tag: "Plateaus drag ghost", path: "shell/plateaus/Plateaus.qml", classes: ["panel"]},
            {tag: "About This Wallpaper", path: "shell/desktop/AttributionCard.qml", classes: ["panel"], elevation: "menu"},
            {tag: "menu bar", path: "shell/menubar/MenuBar.qml", classes: ["bar", "bar"]},
            {tag: "Search", path: "shell/search/SearchPanel.qml", classes: ["overlay", "overlay", "overlay"]},
            {tag: "Apps", path: "shell/launchpad/AppsWindow.qml", classes: ["overlay"]},
            {tag: "OSD", path: "shell/osd/OsdWindow.qml", classes: ["panel"]},
            // Quick Settings is one panel (cahier des charges § 6.7, lot 6); its tiles are no surfaces. The Now Playing popover
            // shows the tile on a panel of its own.
            {tag: "Quick Settings", path: "shell/overlay/QuickSettings.qml", classes: ["panel"], elevation: "menu"},
            {tag: "Now Playing popover", path: "shell/overlay/NowPlayingPopover.qml", classes: ["panel"], elevation: "menu"},
            {tag: "Dock folder", path: "shell/overlay/StackPopup.qml", classes: ["panel"]},
            {tag: "sound menu", path: "shell/overlay/VolumeMenu.qml", classes: ["menu"]},
            {tag: "in progress menu", path: "shell/overlay/OngoingPopover.qml", classes: ["menu"]},
            {tag: "layout menu", path: "shell/overlay/TilingPopover.qml", classes: ["menu"]},
            {tag: "tiling suggestions", path: "shell/overlay/TilingSuggestions.qml", classes: ["panel"], elevation: "menu"},
            {tag: "emoji", path: "shell/overlay/EmojiPanel.qml", classes: ["panel"], elevation: "menu"},
            {tag: "dialog", path: "shell/overlay/Dialog.qml", classes: ["panel"], elevation: "alert"},
            {tag: "What's New", path: "shell/whatsnew/WhatsNewPanel.qml", classes: ["panel"], elevation: "alert"},
            {tag: "banner", path: "shell/notifications/Banner.qml", classes: ["notification"]},
            // Le Fil (lot 6): the footer pill and the close circle; its head's plate; its list: the empty card and the cards (no
            // stack layers: a group that is not opened says "N more").
            {tag: "Le Fil", path: "shell/notifications/Feed.qml", classes: ["notification", "notification"]},
            {tag: "Le Fil's head", path: "shell/notifications/FeedHead.qml", classes: ["notification"]},
            {tag: "Le Fil's list", path: "shell/notifications/NotificationList.qml", classes: ["notification", "notification"]},
            {tag: "capture countdown", path: "shell/capture/CaptureCountdown.qml", classes: ["panel"]},
            {tag: "capture thumbnail", path: "shell/capture/CaptureThumbnailCard.qml", classes: ["panel", "panel", "panel"]},
            {tag: "capture toolbar", path: "shell/capture/CaptureToolbar.qml", classes: ["menu", "panel"]},
            {tag: "Dock", path: "shell/dock/Dock.qml", classes: ["dock", "dock"]},
            {tag: "tooltip", path: "ui/Grassfield/Ui/Tooltip.qml", classes: ["menu"]},
            {tag: "menu", path: "ui/Grassfield/Ui/PopupMenu.qml", classes: ["menu"]},
            {tag: "sheet", path: "ui/Grassfield/Ui/Sheet.qml", classes: ["panel"], elevation: "alert"},
            {tag: "sidebar", path: "ui/Grassfield/Ui/SidebarPanel.qml", classes: ["sidebar"]},
            {tag: "Viewer's Info", path: "apps/preview/qml/Viewer.qml", classes: ["panel"], elevation: "menu"},
            {tag: "Viewer's play control", path: "apps/preview/qml/ImageView.qml", classes: ["panel"]},
            {tag: "Viewer's code chip", path: "apps/preview/qml/CodeChip.qml", classes: ["panel"]},
            {tag: "colour well", path: "apps/settings/qml/ColorWell.qml", classes: ["panel"], elevation: "menu"},
            {tag: "material preview", path: "apps/settings/qml/GlassPreview.qml", classes: ["panel"]},
            // Lot 6 (R12, the security review): the sheets of the security process, their notices and the safe mode alert.
            {tag: "authorization sheet", path: "shell/security/polkit/AuthDialog.qml", classes: ["panel"], elevation: "alert"},
            {tag: "authorization notice", path: "shell/security/polkit/AuthAgent.qml", classes: ["panel"], elevation: "alert"},
            {tag: "password sheet", path: "shell/security/secret/SecretSheet.qml", classes: ["panel"], elevation: "alert"},
            {tag: "password notice", path: "shell/security/secret/SecretAgent.qml", classes: ["panel"], elevation: "alert"},
            {tag: "safe mode alert", path: "shell/security/safemode/SafeModeCard.qml", classes: ["panel"], elevation: "alert"}
        ];
    }

    function test_everySurfaceHasAClass(data) {
        const text = source(data.path);
        const all = text.match(/\bMaterial \{/g) ?? [];
        const classes = [];
        const re = /\bMaterial \{[^}]*?mistClass: "(\w+)"/g;
        let m;
        while ((m = re.exec(text)) !== null)
            classes.push(m[1]);
        compare(classes.length, all.length, "every Material in " + data.path + " has a Mist class");
        compare(classes, data.classes);
        verify(text.indexOf("glassClass") < 0, data.path + " names no glass class");
        if (data.elevation !== undefined)
            verify(new RegExp("\\bMaterial \\{[^}]*?elevation: \"" + data.elevation + "\"").test(text), data.path + ": the " + data.elevation + " elevation");
    }

    // Lot 6 (R12): the security process draws Mist too. Its sheets, their notices and the safe mode alert are the panel class
    // with an alert's elevation (above), the lock screen draws its own Mist (shell/security/lock/LockView.qml, held by
    // tests/security/lock_palette.py and tst_lockmist.qml), and no file of shell/ names a glass class any more. The safe mode
    // window leaves room for the alert's shadow, whatever its elevation.
    function test_theSecurityModulesDrawMist() {
        const card = source("shell/security/safemode/SafeModeCard.qml");
        verify(card.indexOf("glassClass") < 0, "the safe mode alert's \"menu\" glass is gone");
        verify(/readonly property int shadowMargin: material\.shadowMargin/.test(card));
        verify(/readonly property int margin: card\.shadowMargin\n/.test(source("shell/security/safemode/SafeModeNotice.qml")));
        for (const path of ["shell/security/lock/LockView.qml", "shell/security/PasswordField.qml"]) {
            const text = source(path);
            verify(!/\bMaterial \{/.test(text) && text.indexOf("glassClass") < 0, path);
            verify(text.indexOf("materialHighlightOpacity") < 0, path + ": no specular rim's opacity");
        }
    }

    function tailPath(item) {
        const stack = [item];
        while (stack.length > 0) {
            const it = stack.shift();
            if (String(it).indexOf("QQuickShape") === 0)
                return it.data[0]; // the first: the bottom tail
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    function materialOf(item) {
        const stack = [item];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.mistClass !== undefined && it.fillColor !== undefined)
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    function test_aTailFillsWithItsBodysMist() {
        const path = tailPath(tip);
        const body = materialOf(tip);
        verify(path !== null && body !== null);
        compare(body.mistClass, "menu");
        verify(Qt.colorEqual(path.fillColor, body.fillColor), "at rest");
        const rest = body.tintAlpha;
        Appearance.increaseContrast = true;
        fuzzyCompare(body.tintAlpha, Math.min(Tokens.mistLevelOpaque, rest + Tokens.mistContrastBoost), 1e-9);
        verify(Qt.colorEqual(path.fillColor, body.fillColor), "raised by Increase Contrast with its body");
        Appearance.increaseContrast = false;
        Appearance.reduceTransparency = true;
        compare(body.tintAlpha, Tokens.mistLevelOpaque);
        verify(Qt.colorEqual(path.fillColor, body.fillColor), "Opaque under Reduce Transparency with its body");
    }

    Component {
        id: menuComponent
        PopupMenu {
            model: [{id: "a", text: "Open"}]
        }
    }

    // A menu is the menu class with a menu's elevation (docs/design-system.md sections 7 and 12.6), and shows its Mist to its tail.
    function test_aMenuShowsItsMistToItsTail() {
        const menu = createTemporaryObject(menuComponent, tc);
        verify(menu !== null);
        const body = materialOf(menu);
        compare(body.mistClass, "menu");
        compare(body.elevation, "menu");
        compare(body.shadowMargin, Tokens.shadowMenuBlur + Tokens.shadowMenuOffsetY);
        compare(body.radius, Tokens.radiusMenu);
        verify(Qt.colorEqual(menu.glassFill, body.fillColor));
        Appearance.increaseContrast = true;
        verify(Qt.colorEqual(menu.glassFill, body.fillColor));
        verify(Qt.color(menu.glassFill).a >= Tokens.mistClassMenuLight - 0.005);
    }

    function test_aCloseCapsuleFollowsTheSettings() {
        const a = Tokens.notificationCloseTintOpacity;
        compare(Appearance.fixedMistAlpha(a), a);
        Appearance.increaseContrast = true;
        fuzzyCompare(Appearance.fixedMistAlpha(a), Math.min(Tokens.mistLevelOpaque, a + Tokens.mistContrastBoost), 1e-9);
        Appearance.increaseContrast = false;
        Appearance.reduceTransparency = true;
        compare(Appearance.fixedMistAlpha(a), Tokens.mistLevelOpaque, "Opaque under Reduce Transparency");
        Appearance.reduceTransparency = false;
        Appearance.transparency = 0;
        compare(Appearance.fixedMistAlpha(a), Tokens.mistLevelOpaque, "Opaque with the slider at opaque");
        for (const path of ["shell/notifications/Banner.qml", "shell/notifications/Feed.qml", "shell/notifications/NotificationList.qml"]) {
            const text = source(path);
            verify(text.indexOf("Tokens.notificationCloseTintOpacity)") < 0 || text.indexOf("fixedMistAlpha(Tokens.notificationCloseTintOpacity)") >= 0, path);
            compare(text.split("Appearance.withAlpha(Appearance.colors.materialTint, Tokens.notificationCloseTintOpacity)").length, 1, path + ": no fixed tint left");
        }
    }

    // The former glass's inner rim at the start and the end of a straight edge (one device pixel inside the shape at 1x): no surface
    // draws it since lot 6; it goes with material.highlightOpacity*.
    function test_theRimIsStrongerTowardTheTopLeft() {
        Appearance.reduceTransparency = true; // an opaque tint: the rim is read against a flat colour
        Appearance.dark = true;
        wait(50);
        const img = grabImage(scene);
        const lum = (c) => 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
        const at = (x, y) => lum(img.pixel(glass.x + x, glass.y + y));
        const r = glass.radius;
        const top0 = at(r + 2, 1), top1 = at(glass.width - r - 2, 1);
        const left0 = at(1, r + 2), left1 = at(1, glass.height - r - 2);
        const bottom = at(glass.width / 2, glass.height - 2), right = at(glass.width - 2, glass.height / 2);
        verify(top0 > top1, "the top edge fades from the left: " + top0 + " " + top1);
        verify(left0 > left1, "the left edge fades from the top: " + left0 + " " + left1);
        verify(Math.abs(top1 - bottom) < 0.02 && Math.abs(left1 - right) < 0.02, "its far ends are the half rim of the bottom and right");
        // Round the corners: the brightest pixel where the rim crosses the diagonal, top left against bottom right.
        const d = Math.round(r - (r - 1.5) / Math.SQRT2);
        let tl = 0, br = 0;
        for (let i = -1; i <= 1; i++) {
            for (let j = -1; j <= 1; j++) {
                tl = Math.max(tl, at(d + i, d + j));
                br = Math.max(br, at(glass.width - 1 - d + i, glass.height - 1 - d + j));
            }
        }
        verify(tl > br, "the top-left corner stronger than the bottom-right one: " + tl + " " + br);
    }

    function edgeOf(m) {
        for (let i = 0; i < m.children.length; i++) {
            if (m.children[i].objectName === "materialEdge")
                return m.children[i];
        }
        return null;
    }

    // The former glass: Increase Contrast raises its dark edge (material.edgeOpacityDark, material.borderOpacity); it goes with it.
    function test_increaseContrastRaisesTheDarkEdge() {
        glass.borderEnabled = true;
        const edge = edgeOf(glass);
        verify(edge !== null && edge.visible);
        Appearance.dark = true;
        fuzzyCompare(Qt.color(edge.border.color).a, Tokens.materialEdgeOpacityDark, 0.005);
        const rest = Qt.color(edge.border.color).a;
        Appearance.increaseContrast = true;
        compare(Tokens.materialEdgeOpacityDark, 0.96);
        verify(Qt.color(edge.border.color).a > rest, "raised: " + rest + " to " + Qt.color(edge.border.color).a);
        Appearance.dark = false;
        fuzzyCompare(Qt.color(edge.border.color).a, Tokens.materialBorderOpacity, 0.005);
        compare(Tokens.materialBorderOpacity, 0.5);
    }
}
