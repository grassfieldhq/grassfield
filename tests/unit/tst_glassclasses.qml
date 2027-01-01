import QtQuick
import QtTest
import Grassfield.Ui

// Highland Mist on every surface, the glass retired (cahier des charges R-4.4.1, R-5.2.1, § 5.2; docs/design-system.md sections
// 4.3, 7 and 12; ADR-0068 lots 4 and 6): every Material names its Mist class (shell/security's too since lot 6, R12), popovers
// and alerts their elevation; a class with text is never under the legibility floor; a tail fills with its body's Mist; a close
// capsule with no blur under it follows Reduce Transparency and Increase Contrast. The former glass is retired (its class-less
// tint, `glassClass`, the specular rims and the dark edge, with glass.*, material.highlightOpacity* and material.edgeOpacityDark;
// docs/design-system.md section 15): a Material that names no class is the panel class, its dew rim even along the top (no
// light from the top left, R-4.4.1) and its matt edge doubled by Increase Contrast. (Named for the glass classes it replaced:
// lot 4 rewrote it for the Mist.)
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

        // A Material that names no class: the panel class (Material.mistClass's default).
        Material {
            id: plain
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
        plain.borderEnabled = false;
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
            {tag: "weather location", path: "shell/widgets/LocationEditor.qml", classes: []},
            {tag: "switcher", path: "shell/switcher/SwitcherWindow.qml", classes: ["panel"]},
            {tag: "Plateaus plates", path: "shell/plateaus/Tier.qml", classes: ["panel"]},
            {tag: "Plateaus' line of the groups that do not fit, and the drag ghost", path: "shell/plateaus/Plateaus.qml", classes: ["panel", "panel"]},
            {tag: "About This Wallpaper", path: "shell/desktop/AttributionCard.qml", classes: []},
            {tag: "menu bar", path: "shell/menubar/MenuBar.qml", classes: ["bar", "bar"]},
            {tag: "Search", path: "shell/search/SearchPanel.qml", classes: ["overlay", "overlay"]},
            {tag: "Apps", path: "shell/apps/AppsWindow.qml", classes: ["overlay"]},
            {tag: "OSD", path: "shell/osd/OsdWindow.qml", classes: ["panel"]},
            // Quick Settings is one panel (cahier des charges § 6.7, lot 6); its tiles are no surfaces. The Now Playing popover
            // shows the tile on the one popover form (Popover, below), no Material of its own; so does the In Progress popover,
            // with its tail (docs/design-system.md section 12.10).
            {tag: "Quick Settings", path: "shell/overlay/QuickSettings.qml", classes: ["panel"], elevation: "menu"},
            {tag: "Now Playing popover", path: "shell/overlay/NowPlayingPopover.qml", classes: []},
            {tag: "Agent Usage popover", path: "shell/overlay/AgentUsagePopover.qml", classes: []},
            {tag: "World Clock popover", path: "shell/overlay/WorldClockPopover.qml", classes: []},
            {tag: "José's panel", path: "shell/jose/JosePanel.qml", classes: []},
            {tag: "System Stats popover", path: "shell/overlay/SystemStatsPopover.qml", classes: []},
            {tag: "In Progress popover", path: "shell/overlay/OngoingPopover.qml", classes: []},
            // The weather location, About This Wallpaper, the tiling suggestions, Emoji & Characters, the Viewer's Info and the
            // colour well draw the one popover too (UI audit of 2026-12-12, K6; test_thePopoversAreThePopover in tst_popover).
            {tag: "popover", path: "ui/Grassfield/Ui/Popover.qml", classes: ["panel"], elevation: "menu"},
            {tag: "Dock folder", path: "shell/overlay/StackPopup.qml", classes: []},
            {tag: "sound menu", path: "shell/overlay/VolumeMenu.qml", classes: ["menu"]},
            {tag: "layout menu", path: "shell/overlay/TilingPopover.qml", classes: ["menu"]},
            {tag: "tiling suggestions", path: "shell/overlay/TilingSuggestions.qml", classes: []},
            {tag: "emoji", path: "shell/overlay/EmojiPanel.qml", classes: []},
            {tag: "dialog", path: "shell/overlay/Dialog.qml", classes: ["panel"], elevation: "alert"},
            {tag: "banner", path: "shell/notifications/Banner.qml", classes: ["notification"]},
            // Le Fil (lot 6): the footer pill and the close circle; its head's plate; its list: the empty card and the cards (no
            // stack layers: a group that is not opened says "N more").
            {tag: "Le Fil", path: "shell/notifications/Feed.qml", classes: ["notification", "notification"]},
            {tag: "Le Fil's head", path: "shell/notifications/FeedHead.qml", classes: ["notification"]},
            {tag: "Le Fil's list", path: "shell/notifications/NotificationList.qml", classes: ["notification", "notification"]},
            {tag: "capture countdown", path: "shell/capture/CaptureCountdown.qml", classes: ["panel", "panel"]},
            {tag: "capture thumbnail", path: "shell/capture/CaptureThumbnailCard.qml", classes: ["panel", "panel", "panel", "panel"]},
            {tag: "frozen screen's tools", path: "shell/capture/FrozenToolBar.qml", classes: ["panel"]},
            {tag: "Draw on Screen's bar", path: "shell/capture/DrawBar.qml", classes: ["panel"]},
            {tag: "capture loupe", path: "shell/capture/FrozenLoupe.qml", classes: ["menu"]},

            {tag: "capture toolbar", path: "shell/capture/CaptureToolbar.qml", classes: ["menu", "panel"]},
            {tag: "Dock", path: "shell/dock/Dock.qml", classes: ["dock", "dock"]},
            {tag: "tooltip", path: "ui/Grassfield/Ui/Tooltip.qml", classes: ["menu"]},
            {tag: "menu", path: "ui/Grassfield/Ui/PopupMenu.qml", classes: ["menu"]},
            {tag: "sheet", path: "ui/Grassfield/Ui/Sheet.qml", classes: ["panel"], elevation: "alert"},
            {tag: "sidebar", path: "ui/Grassfield/Ui/SidebarPanel.qml", classes: ["sidebar"]},
            {tag: "Viewer's Info", path: "apps/preview/qml/Viewer.qml", classes: []},
            {tag: "what an app says it did", path: "ui/Grassfield/Ui/SaidCapsule.qml", classes: ["panel"]},
            {tag: "Viewer's play control", path: "apps/preview/qml/ImageView.qml", classes: ["panel"]},
            {tag: "Viewer's code chip", path: "apps/preview/qml/CodeChip.qml", classes: ["panel"]},
            {tag: "colour well", path: "apps/settings/qml/ColorWell.qml", classes: []},
            {tag: "material preview", path: "apps/settings/qml/GlassPreview.qml", classes: ["panel"]},
            // The one form of every alert (the UI audit of 2026-12-09, section 10.5): the security process's sheets, their
            // notices and the safe mode alert (R12), and the portal's permission alerts draw it (test_theAlertsShareOneFrame).
            {tag: "alert frame", path: "ui/Grassfield/Ui/AlertFrame.qml", classes: ["panel"], elevation: "alert"}
        ];
    }

    function test_everySurfaceHasAClass(data) {
        const text = source(data.path);
        const all = text.match(/\bMaterial \{/g) ?? [];
        const classes = [];
        // Popover takes its class and elevation from its host; its own are the defaults.
        const ownOf = name => (text.match(new RegExp("property string " + name + ": \"(\\w+)\"")) ?? [])[1];
        const re = /\bMaterial \{[^}]*?mistClass: (?:"(\w+)"|root\.mistClass)/g;
        let m;
        while ((m = re.exec(text)) !== null)
            classes.push(m[1] ?? ownOf("mistClass"));
        compare(classes.length, all.length, "every Material in " + data.path + " has a Mist class");
        compare(classes, data.classes);
        verify(text.indexOf("glassClass") < 0, data.path + " names no glass class");
        if (data.elevation !== undefined)
            verify(new RegExp("\\bMaterial \\{[^}]*?elevation: \"" + data.elevation + "\"").test(text) || (ownOf("elevation") === data.elevation && /\bMaterial \{[^}]*?elevation: root\.elevation/.test(text)), data.path + ": the " + data.elevation + " elevation");
    }

    // Lot 6 (R12): the security process draws Mist too. Its sheets, their notices and the safe mode alert are the panel class
    // with an alert's elevation (above), the lock screen draws its own Mist (Grassfield.Ui's LockMist in LockView.qml, held by
    // tests/security/lock_palette.py and tst_lockmist.qml), and no file of shell/ names a glass class any more. The safe mode
    // window leaves room for the alert's shadow, whatever its elevation.
    function test_theSecurityModulesDrawMist() {
        const card = source("shell/security/safemode/SafeModeCard.qml");
        verify(card.indexOf("glassClass") < 0, "the safe mode alert's \"menu\" glass is gone");
        verify(/readonly property int shadowMargin: frame\.shadowMargin/.test(card));
        verify(/readonly property int margin: card\.shadowMargin\n/.test(source("shell/security/safemode/SafeModeNotice.qml")));
        for (const path of ["shell/security/lock/LockView.qml", "ui/Grassfield/Ui/PasswordField.qml", "ui/Grassfield/Ui/LockMist.qml"]) {
            const text = source(path);
            verify(!/\bMaterial \{/.test(text) && text.indexOf("glassClass") < 0, path);
            verify(text.indexOf("materialHighlightOpacity") < 0, path + ": no specular rim's opacity");
        }
    }

    // One alert form (the UI audit of 2026-12-09, section 10.5): every system prompt draws Grassfield.Ui's AlertFrame (the panel
    // Mist, an alert's elevation, radius.alert, panel.alertWidth) and no Material of its own: the polkit sheet and its notice, the
    // secret sheet and its notice, the safe mode alert, the portal's permission alert.
    function test_theAlertsShareOneFrame_data() {
        return [
            {tag: "authorization sheet", path: "shell/security/polkit/AuthDialog.qml", frames: 1},
            {tag: "authorization notice", path: "shell/security/polkit/AuthAgent.qml", frames: 1},
            {tag: "password sheet", path: "shell/security/secret/SecretSheet.qml", frames: 1},
            {tag: "password notice", path: "shell/security/secret/SecretAgent.qml", frames: 1},
            {tag: "safe mode alert", path: "shell/security/safemode/SafeModeCard.qml", frames: 1},
            {tag: "permission alert", path: "apps/files/qml/AccessAlert.qml", frames: 1},
            // What's New is a simple alert (UI audit of 2026-12-09, 5.8).
            {tag: "What’s New", path: "shell/whatsnew/WhatsNewPanel.qml", frames: 1}
        ];
    }

    function test_theAlertsShareOneFrame(data) {
        const text = source(data.path);
        compare((text.match(/\bAlertFrame \{/g) ?? []).length, data.frames, data.path + " draws the alert frame");
        verify(!/\bMaterial \{/.test(text), data.path + " draws no Material of its own");
        verify(text.indexOf("radiusDialog") < 0 && text.indexOf("panelDialogWidth") < 0, data.path + ": no dialog radius or width");
        const frame = source("ui/Grassfield/Ui/AlertFrame.qml");
        // The frame draws radius.alert, or nothing of a corner when the window's corner is the alert's (windowCut: the portal's
        // permission alert, UI audit of 2026-12-12, O4).
        verify(/radius: root\.drawnRadius/.test(frame) && /readonly property real cornerRadius: Tokens\.radiusAlert/.test(frame)
               && /readonly property real drawnRadius: root\.windowCut \? 0 : root\.cornerRadius/.test(frame));
        verify(/width: Tokens\.panelAlertWidth/.test(frame));
    }

    // The shell's alerts are that one form too (UI audit of 2026-12-12, K7: shell/overlay/Dialog.qml drew its own frame and a copy
    // of the buttons' layout): a confirmation and a notice draw AlertFrame with AlertButtons; the sheet shape (Force Quit, Share,
    // an app's About) keeps the sheet's corner and footer, the shell's sheet form, beside Grassfield.Ui's Sheet for the apps.
    Component {
        id: alertButton
        Button {}
    }

    function test_theShellsAlertsAreTheAlertFrame() {
        const text = source("shell/overlay/Dialog.qml");
        compare((text.match(/\bAlertFrame \{/g) ?? []).length, 1, "the alert frame");
        compare((text.match(/\bAlertButtons \{/g) ?? []).length, 1, "the alert's buttons");
        verify(/Material \{\s*id: sheetMaterial\s*visible: root\.sheet/.test(text), "a Material of its own for the sheet only");
        verify(!/\bstacked\s*=/.test(text), "no copy of the buttons' stacking");
        const component = Qt.createComponent(Qt.resolvedUrl("../../shell/overlay/Dialog.qml"));
        compare(component.status, Component.Ready, component.errorString());
        const dialog = createTemporaryObject(component, tc, {title: "Empty the Trash?", message: "The items are deleted.", icon: "info"});
        verify(dialog !== null);
        const cancel = createTemporaryObject(alertButton, null, {text: "Cancel"});
        const empty = createTemporaryObject(alertButton, null, {text: "Empty Trash", primary: true});
        dialog.buttons = [cancel, empty];
        wait(50);
        let frame = dialog.surface;
        while (frame && frame.drawnRadius === undefined)
            frame = frame.parent;
        verify(frame !== null, "the surface is the alert frame's Mist");
        compare(dialog.surface.radius, Tokens.radiusAlert);
        compare(dialog.surface.elevation, "alert");
        compare(dialog.width, Tokens.panelAlertWidth);
        compare(frame.entrance, false, "the Overlay owns the entrance");
        verify(cancel.parent.stacked !== undefined && cancel.parent === empty.parent, "the buttons are in AlertButtons");
        verify(cancel.capsule && empty.capsule, "capsules");
        compare(cancel.width, empty.width, "one width");
        compare(dialog.height, frame.height, "the dialog is the frame's size");
        const title = find(frame, it => it.text === "Empty the Trash?");
        verify(title !== null, "the title is in the frame");
        compare(title.mapToItem(dialog, 0, 0).x, Tokens.panelAlertTextInset, "left-aligned panel.alertTextInset from the edge");
    }

    function find(root, test) {
        const stack = [root];
        while (stack.length > 0) {
            const it = stack.shift();
            if (test(it))
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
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

    // A menu is the menu class with a menu's elevation (docs/design-system.md sections 7 and 12.6). Its host can draw its Mist in one
    // shape with a tail instead (the Dock's menu, tst_popover).
    function test_aMenuIsTheMenuClass() {
        const menu = createTemporaryObject(menuComponent, tc);
        verify(menu !== null);
        const body = materialOf(menu);
        compare(body.mistClass, "menu");
        compare(body.elevation, "menu");
        compare(body.shadowMargin, Tokens.shadowMenuBlur + Tokens.shadowMenuOffsetY);
        compare(body.radius, Tokens.radiusMenu);
        verify(menu.surfaceDrawn && body.visible);
        menu.surfaceDrawn = false;
        verify(!body.visible, "nothing drawn twice under the host's shape");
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

    // A Material that names no class draws the panel class's Mist: the dew rim along the top, one device pixel, as strong at the
    // left of the edge as at its right and round the top-left corner as round the top-right one; no rim down the sides. The
    // former glass's specular rim, stronger toward the top left, is gone (R-4.4.1: no specular reflection).
    function test_theRimIsEvenAlongTheTop() {
        compare(plain.mistClass, "panel");
        Appearance.reduceTransparency = true; // an opaque tint: the rim is read against a flat colour
        Appearance.dark = true;
        wait(50);
        const img = grabImage(scene);
        const lum = (c) => 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
        const at = (x, y) => lum(img.pixel(plain.x + x, plain.y + y));
        const r = plain.radius;
        const w = plain.width, h = plain.height;
        const top0 = at(r + 2, 0), top1 = at(w - r - 2, 0);
        const inside = at(w / 2, h / 2);
        verify(top0 > inside + 0.02, "the dew rim along the top: " + top0 + " over " + inside);
        verify(Math.abs(top0 - top1) < 0.02, "even from left to right: " + top0 + " " + top1);
        verify(Math.abs(at(r + 2, 1) - at(w - r - 2, 1)) < 0.02, "no rim fading from the left inside the edge either");
        const left0 = at(1, r + 2), left1 = at(1, h - r - 2), right = at(w - 2, h / 2), bottom = at(w / 2, h - 2);
        verify(Math.abs(left0 - left1) < 0.02 && Math.abs(left0 - right) < 0.02, "no rim down the sides: " + [left0, left1, right].join(" "));
        verify(Math.abs(bottom - inside) < 0.02, "none along the bottom: " + bottom);
        // Round the top corners: the brightest pixel where the rim crosses the diagonal, top left against top right.
        const d = Math.round(r - (r - 0.5) / Math.SQRT2);
        let tl = 0, tr = 0;
        for (let i = -1; i <= 1; i++) {
            for (let j = -1; j <= 1; j++) {
                tl = Math.max(tl, at(d + i, d + j));
                tr = Math.max(tr, at(w - 1 - d + i, d + j));
            }
        }
        verify(Math.abs(tl - tr) < 0.02, "the top-left corner no stronger than the top-right one: " + tl + " " + tr);
    }

    function edgeOf(m) {
        for (let i = 0; i < m.children.length; i++) {
            if (m.children[i].objectName === "materialEdge")
                return m.children[i];
        }
        return null;
    }

    // A Material that names no class draws Mist's matt edge: white at mist.edgeOpacityDark in the dark appearance, Forêt at
    // mist.edgeOpacityLight in the light one, doubled by Increase Contrast. The former glass's dark edge (material.edgeOpacityDark,
    // material.borderOpacity) is gone.
    function test_increaseContrastDoublesTheMattEdge() {
        plain.borderEnabled = true;
        const edge = edgeOf(plain);
        verify(edge !== null && edge.visible);
        Appearance.dark = true;
        const c = Qt.color(edge.border.color);
        fuzzyCompare(c.a, Tokens.mistEdgeOpacityDark, 0.005);
        verify(c.hslLightness > 0.9, "a light edge in the dark appearance, not the glass's near black: " + c);
        Appearance.increaseContrast = true;
        fuzzyCompare(Qt.color(edge.border.color).a, 2 * Tokens.mistEdgeOpacityDark, 0.005);
        Appearance.dark = false;
        fuzzyCompare(Qt.color(edge.border.color).a, 2 * Tokens.mistEdgeOpacityLight, 0.005);
        Appearance.increaseContrast = false;
        const light = Qt.color(edge.border.color);
        fuzzyCompare(light.a, Tokens.mistEdgeOpacityLight, 0.005);
        verify(Qt.colorEqual(Qt.rgba(light.r, light.g, light.b, 1), Tokens.colorBrand.forest), "Forêt in the light appearance: " + light);
    }

    // The glass is retired (ADR-0068 lot 6; docs/design-system.md section 15): its tokens, its helpers in Appearance and Material's
    // glass class (GlassTint's in tst_glasstint.qml). material.borderOpacity stays: the controls read it. (Read by name: the
    // members are gone, so the linter cannot look them up.)
    function test_theGlassIsRetired() {
        for (const name of ["glassMenu", "glassContrastFrost", "materialHighlightOpacity", "materialHighlightOpacityLight", "materialEdgeOpacityDark"])
            verify(Tokens[name] === undefined, "Tokens." + name + " is retired");
        verify(Tokens["materialBorderOpacity"] !== undefined, "material.borderOpacity stays");
        for (const name of ["glassAlpha", "frosted"])
            verify(Appearance[name] === undefined, "Appearance." + name + " is retired");
        const gone = "glassClass";
        verify(plain[gone] === undefined, "Material.glassClass is retired");
        verify(plain.mist, "every Material is Mist");
    }
}
