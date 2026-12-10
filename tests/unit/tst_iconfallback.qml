pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui

// An app without an icon never leaves a blank slot (TintedIcon `fallback: "app"`; the UI audit of 2026-12-09, priority 12):
// Grassfield's tile in Sauge at the system plate's inset and radius, the app's initial in the brand ink from iconMode.minSize
// up; nothing for a file icon. And the Appearance symbol is its own, not Quiet's moon (one symbol, one meaning).
TestCase {
    id: tc
    name: "IconFallback"
    width: 200
    height: 200
    visible: true
    when: windowShown

    Component {
        id: iconComponent
        TintedIcon {
            size: Tokens.launcherIconSize
            mode: "default"
            asynchronous: false
        }
    }

    function find(item, pred) {
        if (!item)
            return null;
        if (pred(item))
            return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            const hit = find(kids[i], pred);
            if (hit)
                return hit;
        }
        return null;
    }

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(path), false);
        xhr.send();
        return xhr.responseText;
    }

    function luminance(c) {
        const f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
    }

    function test_anAppWithoutAnIconGetsTheTile() {
        const icon = createTemporaryObject(iconComponent, tc, {source: "", fallback: "app", fallbackLabel: "uuctl"});
        verify(icon !== null);
        verify(icon.fallbackShown);
        const tile = find(icon, i => i.objectName === "fallbackTile");
        verify(tile && tile.visible);
        verify(Qt.colorEqual(tile.color, Tokens.colorBrand.sage));
        compare(tile.x, Math.round(icon.width * Tokens.iconModeSysPlateInset));
        compare(tile.width, icon.width - 2 * tile.x);
        fuzzyCompare(tile.radius, tile.width * Tokens.iconModeSysPlateRadius, 0.001);
        const letter = find(tile, i => i.text !== undefined && i.font !== undefined);
        verify(letter && letter.visible);
        compare(letter.text, "U");
        verify(Qt.colorEqual(letter.color, Tokens.colorBrand.ink));
        // The initial reads on the tile at text contrast (A2, 4.5:1).
        const a = luminance(Qt.color(Tokens.colorBrand.sage)), b = luminance(Qt.color(Tokens.colorBrand.ink));
        verify((Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05) >= 4.5);
    }

    function test_aPictureThatFailsGetsTheTileToo() {
        const icon = createTemporaryObject(iconComponent, tc, {source: Qt.resolvedUrl("no-such-icon.png"), fallback: "app", fallbackLabel: "Notes"});
        tryCompare(icon, "status", Image.Error);
        verify(icon.fallbackShown);
        verify(find(icon, i => i.objectName === "fallbackTile").visible);
    }

    function test_noTileWithoutTheFallbackOrWithAPicture() {
        const file = createTemporaryObject(iconComponent, tc, {source: ""});
        verify(!file.fallbackShown, "a file icon draws nothing of its own");
        verify(!find(file, i => i.objectName === "fallbackTile"), "and builds nothing");
        const app = createTemporaryObject(iconComponent, tc, {source: Qt.resolvedUrl("../../branding/icons/symbolic/apps.svg"), fallback: "app", fallbackLabel: "Apps"});
        tryCompare(app, "status", Image.Ready);
        verify(!app.fallbackShown);
    }

    function test_noLetterBelowTheModesMinimum() {
        const small = createTemporaryObject(iconComponent, tc, {source: "", fallback: "app", fallbackLabel: "uuctl", size: Tokens.iconModeMinSize - 8});
        const tile = find(small, i => i.objectName === "fallbackTile");
        verify(tile.visible);
        verify(!find(tile, i => i.text !== undefined && i.font !== undefined).visible, "a letter too small to read is not drawn");
    }

    function test_theDockAppsAndSearchAskForIt() {
        for (const f of ["../../shell/dock/Dock.qml", "../../shell/launchpad/AppsCell.qml", "../../shell/search/SearchPanel.qml"])
            verify(/fallback: [^\n]*"app"/.test(read(f)), f);
    }

    function test_appearanceHasItsOwnSymbol() {
        verify(read("../../branding/icons/symbolic/appearance.svg").length > 0);
        const qs = read("../../shell/overlay/QuickSettings.qml");
        verify(/iconName: "appearance"/.test(qs), "Quick Settings' Appearance tile");
        verify(!/Appearance\.dark \? "moon"/.test(qs), "not the moon of Quiet");
        verify(/icon: "appearance"/.test(read("../../apps/settings/qml/Main.qml")), "Settings' Appearance row");
    }
}
