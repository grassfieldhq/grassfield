import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/services/PopupKinds.js" as PopupKinds

// The Overlay's blur region has the corner its popup draws (ADR-0039 step 4, G2): Force Quit and an app's About are sheets
// (radius.sheet, the window's corner: 16 since step 10, 17 since ADR-0024's note of 2026-11-04), a confirmation and a notice are alerts (radius.alert, 26 since step 10); the region once
// asked radius.alert for all four, so a sheet's blur did not follow its glass. The rule is PopupKinds.blurCorner, run here; its list of dialog kinds is
// held to what the Overlay builds (every kind of its Loader, the root type of the component it loads), so a new kind built on
// Dialog cannot fall back to a menu's corner unnoticed. The Overlay needs Quickshell: that it hands the loaded Dialog's corner
// to the rule is read from its source. The Dialog itself (Grassfield.Ui only) is built and measured.
TestCase {
    name: "OverlayBlur"

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    function exists(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        return xhr.responseText.length > 0;
    }

    // {kind: the type the Overlay loads for it}, from the Loader's switch and the Components it names.
    function overlayKinds() {
        const overlay = source("shell/overlay/Overlay.qml");
        const start = overlay.indexOf("sourceComponent: {");
        const end = overlay.indexOf("return null;", start);
        verify(start >= 0 && end > start, "the Overlay's Loader switch");
        const body = overlay.slice(start, end);
        const kinds = {};
        let pending = [];
        for (const line of body.split("\n")) {
            const c = /case "([A-Za-z]+)":/.exec(line);
            if (c)
                pending.push(c[1]);
            const r = /return ([A-Za-z]+);/.exec(line);
            if (r) {
                const component = new RegExp("Component \\{\\s*id: " + r[1] + "\\s+([A-Z][A-Za-z]*) \\{").exec(overlay);
                verify(component !== null, "the Component " + r[1]);
                for (const k of pending)
                    kinds[k] = component[1];
                pending = [];
            }
        }
        return kinds;
    }

    // The file of a shell QML type in one of the shell's modules, or "" (a type of Grassfield.Ui or Qt).
    function fileOf(type) {
        for (const dir of ["overlay", "overlay/controlcenter", "menubar", "dock", "services", "platform"]) {
            const path = "shell/" + dir + "/" + type + ".qml";
            if (exists(path))
                return path;
        }
        return "";
    }

    // The chain of root types under a shell QML type, followed through the shell's own types (a kind built on a type built on
    // Dialog is built on Dialog): ["ForceQuitPanel", "Dialog", "FocusScope"].
    function rootChain(type) {
        const chain = [type];
        for (let path = fileOf(type); path !== ""; path = fileOf(chain[chain.length - 1])) {
            const m = /^(?:[A-Za-z]+\.)?([A-Z][A-Za-z]*) \{$/m.exec(source(path));
            verify(m !== null, path + " has a root object");
            if (chain.indexOf(m[1]) >= 0)
                break;
            chain.push(m[1]);
        }
        return chain;
    }

    function test_theDialogKindsAreTheOverlaysDialogs() {
        const kinds = overlayKinds();
        compare(Object.keys(kinds).sort(), PopupKinds.kinds.slice().sort(), "every kind is built by the Overlay");
        verify(fileOf(Object.values(kinds)[0]) !== "", "the kinds' types are found in the shell");
        const built = Object.keys(kinds).filter(k => rootChain(kinds[k]).indexOf("Dialog") >= 0).sort();
        compare(built, PopupKinds.dialogs.slice().sort(), "PopupKinds.dialogs are exactly the kinds built on Dialog");
    }

    function test_theBlurTakesTheDialogsCorner_data() {
        return [
            {tag: "a sheet", corner: Tokens.radiusSheet},
            {tag: "an alert", corner: Tokens.radiusAlert}
        ];
    }

    function test_theBlurTakesTheDialogsCorner(data) {
        for (const kind of PopupKinds.dialogs)
            compare(PopupKinds.blurCorner(kind, data.corner, Tokens), data.corner, kind + ", " + data.tag);
    }

    // A type built on a type built on Dialog is a dialog too (the chain is followed, not the direct root alone).
    function test_theChainIsFollowed() {
        compare(rootChain("ForceQuitPanel").slice(0, 2), ["ForceQuitPanel", "Dialog"]);
        verify(rootChain("ForceQuitPanel").length > 2, "Dialog's own root is read too: " + rootChain("ForceQuitPanel"));
    }

    function test_theOtherKinds() {
        // A dialog not loaded yet, and the kinds that are no dialog.
        compare(PopupKinds.blurCorner("forcequit", undefined, Tokens), Tokens.radiusMenu);
        // Now Playing draws the one popover form (Grassfield.Ui's Popover, docs/design-system.md section 12.10): its corner.
        compare(PopupKinds.blurCorner("nowplaying", undefined, Tokens), Tokens.radiusPopover);
        verify(source("shell/overlay/NowPlayingPopover.qml").indexOf("Popover {") >= 0, "the popover's glass has that corner");
        compare(PopupKinds.blurCorner("agentusage", undefined, Tokens), Tokens.radiusPopover);
        verify(source("shell/overlay/AgentUsagePopover.qml").indexOf("Popover {") >= 0, "the Agent Usage popover's glass has that corner");
        compare(PopupKinds.blurCorner("worldclock", undefined, Tokens), Tokens.radiusPopover);
        verify(source("shell/overlay/WorldClockPopover.qml").indexOf("Popover {") >= 0, "the World Clock popover's glass has that corner");
        compare(PopupKinds.blurCorner("jose", undefined, Tokens), Tokens.radiusPopover);
        // And beside a selected text, where she is the same glass (ADR-0127 D-7).
        compare(PopupKinds.blurCorner("josebeside", undefined, Tokens), Tokens.radiusPopover);
        verify(source("shell/jose/Beside.qml").indexOf("Popover {") >= 0, "the glass beside a text has that corner");
        verify(source("shell/jose/JosePanel.qml").indexOf("Popover {") >= 0, "José's panel has that corner");
        compare(PopupKinds.blurCorner("systemstats", undefined, Tokens), Tokens.radiusPopover);
        verify(source("shell/overlay/SystemStatsPopover.qml").indexOf("Popover {") >= 0, "the System Stats popover's glass has that corner");
        // So does In Progress (lot C: the bar's popovers on the one form), with its tail.
        compare(PopupKinds.blurCorner("ongoing", undefined, Tokens), Tokens.radiusPopover);
        verify(source("shell/overlay/OngoingPopover.qml").indexOf("Popover {") >= 0, "the In Progress popover's glass has that corner");
        // The Emoji & Symbols popover and the tiling suggestions draw the one popover (UI audit of 2026-12-12, K6): the blur takes
        // its corner.
        compare(PopupKinds.blurCorner("emoji", undefined, Tokens), Tokens.radiusPopover);
        verify(source("shell/overlay/EmojiPanel.qml").indexOf("Popover {") >= 0, "the popover's glass has that corner");
        compare(PopupKinds.blurCorner("tilingSuggest", undefined, Tokens), Tokens.radiusPopover);
        verify(source("shell/overlay/TilingSuggestions.qml").indexOf("Popover {") >= 0, "the suggestions' glass has that corner");
        // A Dock stack opens in a Mist panel (cahier des charges R-4.2.3) with a panel's corner (R-4.5.1): the blur takes it.
        compare(PopupKinds.blurCorner("dockstack", undefined, Tokens), Tokens.radiusPanel);
        verify(source("shell/overlay/StackPopup.qml").indexOf("radius: Tokens.radiusPanel") >= 0, "the stack's panel has that corner");
        for (const kind of PopupKinds.kinds.filter(k => PopupKinds.dialogs.indexOf(k) < 0 && k !== "nowplaying" && k !== "agentusage" && k !== "systemstats" && k !== "worldclock" && k !== "jose" && k !== "josebeside" && k !== "ongoing" && k !== "emoji" && k !== "tilingSuggest" && k !== "dockstack"))
            compare(PopupKinds.blurCorner(kind, Tokens.radiusSheet, Tokens), Tokens.radiusMenu, kind + " takes a menu's corner");
    }

    function test_theOverlayHandsTheRuleTheDialogsCorner() {
        const overlay = source("shell/overlay/Overlay.qml");
        const region = overlay.indexOf("id: blurRegion");
        verify(region >= 0);
        const line = overlay.slice(region, overlay.indexOf("\n", overlay.indexOf("radius:", region)));
        // The kind drawn: the open popup's, or the panel still playing its exit (lot D, Overlay.drawnKind).
        verify(line.indexOf("radius: PopupKinds.blurCorner(win.drawnKind, (holder.item as Dialog)?.cornerRadius, Tokens)") >= 0, line);
    }

    // A popover's tail is blurred too (Grassfield.Ui's Popover, docs/design-system.md section 12.10: the host's blur region takes
    // `radius` and the tail): the In Progress popover's, a region of its own inside the popup's.
    function test_theBlurTakesThePopoversTail() {
        const overlay = source("shell/overlay/Overlay.qml");
        const region = overlay.slice(overlay.indexOf("id: blurRegion"), overlay.indexOf("HoverHandler {", overlay.indexOf("id: blurRegion")));
        verify(region.indexOf("regions: tailRegions.instances") >= 0, region);
        // The triangle, step by step, never the tail's box: that blurred the ground on both sides of the tip (VQ-076).
        verify(region.indexOf("model: (holder.item as OngoingPopover)?.tailSteps ?? (holder.item as DockMenu)?.tailSteps ?? (holder.item as StackPopup)?.tailSteps ?? []") >= 0, region);
        verify(source("shell/overlay/DockMenu.qml").indexOf("readonly property alias tailSteps: shape.tailSteps") >= 0);
        verify(source("shell/overlay/StackPopup.qml").indexOf("readonly property alias tailSteps: panel.tailSteps") >= 0);
        const popover = source("shell/overlay/OngoingPopover.qml");
        verify(popover.indexOf("readonly property alias tailSteps: popover.tailSteps") >= 0);
        verify(popover.indexOf("tailEdge: \"top\"") >= 0, "the tail points up at the bar item");
        verify(!/\bMaterial \{/.test(popover), "no menu glass of its own");
    }

    // Each dialog kind's shape: Force Quit, Keyboard Shortcuts and an app's About are sheets, the others alerts.
    // A popup is blurred by a layer rule, whole: above its shadow and below the clearest Mist, or the shadow is blurred as well and the popup
    // wears a halo (audit of January 2027, VQ-026: the desktop's menu).
    function test_aPopupsShadowIsNotBlurred() {
        const rules = source("config/hypr/grassfield/windows.lua").split("\n").filter(l => /^hl\.layer_rule\(.*blur_popups = true/.test(l));
        verify(rules.length >= 2, "the desktop's popups and the menu bar's");
        const clearest = Math.min(Tokens.mistClassMenuLight, Tokens.mistClassMenuDark, Tokens.mistClassPanelLight, Tokens.mistClassPanelDark) * Tokens.mistLevelLightScale;
        for (const rule of rules) {
            const alpha = Number((/ignore_alpha = ([0-9.]+)/.exec(rule) ?? [])[1]);
            verify(alpha > Tokens.shadowMenuOpacity && alpha < clearest, rule);
        }
    }

    // Visual audit of January 2027, VQ-034: Hyprland fades out the last picture of a surface that is gone, and blurs under it whatever is over
    // the rule's threshold: the shadow of a banner or of the Switcher, and the whole screen behind a password prompt (its veil). The
    // threshold stays under the clearest Mist of the Transparency slider, or the surface would lose its blur while it is shown too.
    function test_aSurfaceThatFadesOutIsBlurredAloneNotItsShadowNorItsVeil() {
        // What shaders/shadow.frag draws just under a surface's lower edge, where its shadow is the strongest outside the shape.
        const outside = (opacity, blur, drop) => {
            const t = (0.8 * blur + 1 - drop) / (2.1 * blur + 1);
            return opacity * Math.pow(1 - t * t * (3 - 2 * t), 2);
        };
        const over = (a, b) => 1 - (1 - a) * (1 - b);
        const base = outside(Tokens.shadowOpacity, Tokens.shadowBlur, Tokens.shadowOffsetY);
        const menu = outside(Tokens.shadowMenuOpacity, Tokens.shadowMenuBlur, Tokens.shadowMenuOffsetY);
        const alert = outside(Tokens.shadowAlertOpacity, Tokens.shadowAlertBlur, Tokens.shadowAlertOffsetY);
        const banner = outside(Tokens.shadowNotificationOpacity, Tokens.shadowNotificationBlur, Tokens.shadowNotificationOffsetY);
        // The clearest a class gets: Light Mist, Transparency at its end (Appearance.mistDensity).
        const clearest = (light, dark) => Math.min(light, dark) * Tokens.mistLevelLightScale * Appearance.tintAlpha(1) / Appearance.tintAlpha(Tokens.materialDefaultTransparency);
        const panel = clearest(Tokens.mistClassPanelLight, Tokens.mistClassPanelDark);
        const limits = {
            "switcher": [base, panel],
            "osd": [base, panel],
            "layout-strip": [base, panel],
            // The Plateaus: the hover's veil over a group's live window (VQ-046: the window under the pointer was blurred), under the Mist
            // of the plates.
            "stages": [Tokens.materialHoverOpacity, panel],
            // A live miniature (VQ-048: its shadow was a halo round it for as long as it was open).
            "miniature": [base, panel],
            "widgets-menu": [menu, clearest(Tokens.mistClassMenuLight, Tokens.mistClassMenuDark)],
            "banners": [banner, clearest(Tokens.mistClassNotificationLight, Tokens.mistClassNotificationDark)],
            "polkit": [over(Tokens.shadowOpacity, alert), over(Tokens.shadowOpacity, panel)],
            "secret": [over(Tokens.shadowOpacity, alert), over(Tokens.shadowOpacity, panel)]
        };
        const seen = {};
        for (const rule of source("config/hypr/grassfield/windows.lua").split("\n").filter(l => /^hl\.layer_rule\(.*[^_]blur = true/.test(l))) {
            const alpha = Number((/ignore_alpha = ([0-9.]+)/.exec(rule) ?? [])[1]);
            for (const name of (/namespace = "\^grassfield-\(?([a-z|-]+)/.exec(rule) ?? ["", ""])[1].split("|")) {
                verify(seen[name] === undefined, name + " has one rule");
                seen[name] = alpha;
            }
        }
        for (const name in limits)
            verify(seen[name] > limits[name][0] && seen[name] < limits[name][1], name + ": " + seen[name] + " between " + limits[name].map(v => v.toFixed(3)).join(" and "));
        for (const name of ["menubar", "dock", "overlay", "overview", "search", "notification-center", "apps", "widgets", "layouts"])
            compare(seen[name], 0.01, name + " keeps its blur");
    }

    // Visual audit of January 2027, VQ-063: a Region that follows an item hears the item's own place and size, not its scale nor its
    // parents' moves. Quick Settings (placed once its window has its width), the Dock's veil (its tile glides) and the alerts that grow
    // as they enter give theirs in numbers, built from what does change; the alerts only from the middle of their fade (Q-47).
    // Behaviour: tests/shell/quick_settings_blur.sh, dock_forms.sh, whats_new_service.sh, tst_layouteditor.qml, tst_alertframe.qml.
    function test_aSurfaceThatItsParentsMoveOrThatGrowsIsBlurredWhereItIsDrawn_data() {
        return [
            {tag: "Quick Settings", file: "shell/overlay/Overlay.qml", region: "id: quickSettingsRegion", place: "holder.x + panel.x"},
            {tag: "the Dock's veil", file: "shell/dock/Dock.qml", region: "id: veilRegion", place: "win.veilItem.place"},
            {tag: "What's New", file: "shell/whatsnew/WhatsNewWindow.qml", region: "id: blur\n", place: "panel.frameItem.drawn", fade: "Appearance.blurShown(panel.opacity * panel.frameItem.opacity)"},
            {tag: "safe mode", file: "shell/security/safemode/SafeModeNotice.qml", region: "id: blurRegion", place: "card.frameItem.drawn", fade: "Appearance.blurShown(card.frameItem.opacity)"},
            {tag: "the layout editor's question", file: "shell/layouts/LayoutEditorWindow.qml", region: "x: Math.round(editorItem.questionBox.x)", place: "editorItem.questionBox.x"}
        ];
    }

    function test_aSurfaceThatItsParentsMoveOrThatGrowsIsBlurredWhereItIsDrawn(data) {
        const text = source(data.file);
        const at = text.indexOf(data.region);
        verify(at >= 0, data.region);
        const region = text.slice(at, text.indexOf("}", at));
        verify(region.indexOf(data.place) >= 0, region);
        verify(!/^\s*item:/m.test(region), "no item to follow");
        for (const side of ["x", "y", "width", "height"])
            verify(new RegExp("^\\s*" + side + ": ", "m").test("  " + region), side);
        if (data.fade)
            verify(text.indexOf(data.fade) >= 0, "from the middle of its fade");
    }

    // A surface whose rule blurs from 0.01 gives the shape to blur (BackgroundEffect); without it the rule blurs everything it draws, its
    // shadow and its hover included (VQ-046, VQ-048).
    function test_aSurfaceBlurredFromTheFirstPixelGivesItsShape() {
        const files = {
            "menubar": "menubar/MenuBar.qml",
            "dock": "dock/Dock.qml",
            "overlay": "overlay/Overlay.qml",
            "overview": "overview/OverviewWindow.qml",
            "search": "search/SearchPanel.qml",
            "notification-center": "notifications/Feed.qml",
            "apps": "apps/AppsWindow.qml",
            "widgets": "desktop/DesktopWidgets.qml",
            "layouts": "layouts/LayoutEditorWindow.qml",
            "capture": "capture/CaptureToolbar.qml",
            "capture-countdown": "capture/CaptureCountdown.qml",
            "capture-thumbnail": "capture/CaptureThumbnailCard.qml",
            "miniature-part": "miniature/PartPickerHost.qml"
        };
        const rule = source("config/hypr/grassfield/windows.lua").split("\n").find(l => /^hl\.layer_rule\(\{ name = "gf-shell-blur"/.test(l));
        const names = /\^grassfield-\(([a-z|-]+)\)\$/.exec(rule)[1].split("|");
        compare(names.slice().sort(), Object.keys(files).sort(), "the surfaces of the rule");
        for (const name of names) {
            const text = source("shell/" + files[name]);
            verify(text.indexOf("grassfield-" + name + "\"") >= 0, name + " is that file's surface");
            verify(/\bBackgroundEffect\.blurRegion:/.test(text), name + " gives its shape");
        }
    }

    function test_everyDialogKindHasItsShape_data() {
        return [
            {tag: "forcequit", file: "ForceQuitPanel.qml", sheet: true},
            {tag: "shortcuts", file: "ShortcutsPanel.qml", sheet: true},
            {tag: "appabout", file: "AppAboutPanel.qml", sheet: true},
            {tag: "resume", file: "ResumePanel.qml", sheet: true},
            {tag: "wirelessDisplay", file: "WirelessDisplayPanel.qml", sheet: true},
            {tag: "phoneCamera", file: "PhoneCameraPanel.qml", sheet: true},
            {tag: "confirm", file: "ConfirmDialog.qml", sheet: false},
            {tag: "power", file: "PowerDialog.qml", sheet: false},
            {tag: "notice", file: "NoticeDialog.qml", sheet: false}
        ];
    }

    function test_everyDialogKindHasItsShape(data) {
        compare(/^\s*sheet: true$/m.test(source("shell/overlay/" + data.file)), data.sheet,
                data.file + (data.sheet ? " is a sheet" : " is an alert"));
    }

    function test_aDialogDrawsTheCornerItStates_data() {
        return [
            {tag: "sheet", sheet: true, radius: Tokens.radiusSheet},
            {tag: "alert", sheet: false, radius: Tokens.radiusAlert}
        ];
    }

    function test_aDialogDrawsTheCornerItStates(data) {
        const component = Qt.createComponent(Qt.resolvedUrl("../../shell/overlay/Dialog.qml"));
        compare(component.status, Component.Ready, component.errorString());
        const dialog = createTemporaryObject(component, this, {sheet: data.sheet, title: "Title"});
        verify(dialog !== null);
        compare(dialog.cornerRadius, data.radius);
        compare(dialog.surface.radius, dialog.cornerRadius, "the glass is drawn with the corner the blur takes");
    }
}
