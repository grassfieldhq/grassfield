import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/overlay/controlcenter" as CC

// Quick Settings in Grassfield's form (lot 6 of ADR-0068; cahier des charges § 6.7, R-7.3, R-7.7, R-8.4, R-4.8.5;
// docs/design-system.md sections 8 and 12.12):
//  - one unified panel of Mist (the panel class), the tiles on it are no surfaces of their own;
//  - the tiles on the grid of 12.12 (cells of 63, gap 13, tile corner 30, levels corner 20), the toggles in rows: 2x1 first,
//    then the 1x1 tiles, a hidden toggle leaving no hole;
//  - a toggle's state is a shape and a word as well as a colour; its glyph holds 3:1 on its disk and its text 4.5:1 on its tile
//    in every accent and appearance, over the panel's Mist at its floor;
//  - the entrance from the edge on motion.panel and the panel curve (its overshoot slight), a fade within motion.reducedMax under
//    Reduce Motion;
//  - the lexicon's words (Calm, Plateaus), never Do Not Disturb, Control Center or Focus.
// QuickSettings.qml itself needs Quickshell's services (a nested session): its wiring is read as source.
TestCase {
    id: tc
    name: "QuickSettingsForm"
    width: 400
    height: 400
    visible: true
    when: windowShown

    readonly property var accents: ["multicolor", "blue", "purple", "pink", "red", "orange", "yellow", "green", "graphite"]

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    // The source without its comments: only code is judged.
    function code(path) {
        return source(path).replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
    }

    function hex(c) {
        const q = Qt.color(c);
        const h = v => ("0" + Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16)).slice(-2);
        return "#" + h(q.r) + h(q.g) + h(q.b);
    }

    // `top` at `alpha` over the opaque `under`.
    function over(top, alpha, under) {
        const t = Qt.color(top);
        const u = Qt.color(under);
        return Qt.rgba(t.r * alpha + u.r * (1 - alpha), t.g * alpha + u.g * (1 - alpha), t.b * alpha + u.b * (1 - alpha), 1);
    }

    function init() {
        Appearance.dark = false;
        Appearance.accentSetting = "multicolor";
        Appearance.increaseContrast = false;
        Appearance.reduceMotion = false;
        Appearance.reduceTransparency = false;
        Appearance.transparency = Tokens.materialDefaultTransparency;
        Appearance.mistLevel = "mist";
        Appearance.backdrops = ({});
    }

    function cleanupTestCase() {
        init();
        Appearance.dark = true;
    }

    Component {
        id: tileComponent
        CC.Tile {}
    }

    Component {
        id: toggleComponent
        CC.ToggleTile {
            cols: 2
            iconName: "moon"
            title: "Calm"
            subtitle: "Off"
        }
    }

    Component {
        id: flowComponent
        Flow {
            width: Tokens.panelControlCenterWidth
            spacing: Tokens.quicksettingsGap

            CC.ToggleTile { objectName: "wifi"; cols: 2; title: "Wi-Fi" }
            CC.ToggleTile { objectName: "bluetooth"; cols: 2; title: "Bluetooth" }
            CC.ToggleTile { objectName: "calm"; cols: 2; title: "Calm" }
            CC.ToggleTile { objectName: "appearance"; cols: 2; title: "Appearance" }
            CC.ToggleTile { objectName: "airplane"; cols: 1; title: "Airplane Mode" }
            CC.ToggleTile { objectName: "plateaus"; cols: 1; title: "Plateaus" }
            CC.ToggleTile { objectName: "nightLight"; cols: 1; title: "Night Light" }
            CC.ToggleTile { objectName: "lowPower"; cols: 1; title: "Low Power Mode" }
            CC.ToggleTile { objectName: "stayAwake"; cols: 4; title: "Stay Awake" }
        }
    }

    function childNamed(item, name) {
        for (let i = 0; i < item.children.length; i++) {
            if (item.children[i].objectName === name)
                return item.children[i];
            const found = childNamed(item.children[i], name);
            if (found)
                return found;
        }
        return null;
    }

    // ---- the grid and the panel (12.12) ----

    function test_theGridIsTheDesignSystems() {
        compare(Tokens.quicksettingsCell, 63);
        compare(Tokens.quicksettingsGap, 13);
        // Tiles and the levels are cards in the panel (docs/design-system.md section 6.1), not pills.
        compare(Tokens.quicksettingsRadiusTile, Tokens.radiusGroup);
        compare(Tokens.quicksettingsRadiusSlider, Tokens.radiusGroup);
        compare(Tokens.panelControlCenterWidth, 4 * Tokens.quicksettingsCell + 3 * Tokens.quicksettingsGap);
        // The panel's padding is one gap: a tile is as far from the panel's edge as from the next tile.
        compare(Tokens.quicksettingsPanelPadding, Tokens.quicksettingsGap);
        // A level row keeps the hit target at every density (R-5.4.3).
        verify(Tokens.quicksettingsLevelRowHeight >= Tokens.densityMinHit);
        verify(Tokens.quicksettingsIconDisk < Tokens.quicksettingsCell);
    }

    function test_onePanelOfMistTheTilesAreNoSurfaces() {
        const qs = code("shell/overlay/QuickSettings.qml");
        compare((qs.match(/\bMaterial \{/g) ?? []).length, 1, "one Mist surface: the panel");
        verify(/Material \{[^}]*?mistClass: "panel"/.test(qs), "of the panel class (docs/design-system.md 4.3)");
        verify(/Material \{[^}]*?radius: Tokens\.radiusPanel/.test(qs), "with a panel's corner (R-4.5.1)");
        verify(/readonly property var surfaces: \[panel\]/.test(qs), "the Overlay blurs that one surface");
        for (const f of ["Tile.qml", "ToggleTile.qml", "RadioRow.qml", "NowPlaying.qml", "PlateausToggle.qml"])
            verify(!/\bMaterial \{/.test(code("shell/overlay/controlcenter/" + f)), f + " draws no surface of its own");
        verify(!/Variants|floating/.test(qs), "no floating modules");
    }

    function test_theTogglesComeInRowsAndCloseUp() {
        const flow = createTemporaryObject(flowComponent, tc);
        verify(flow !== null);
        const pitch = Tokens.quicksettingsCell + Tokens.quicksettingsGap;
        const at = name => {
            const t = childNamed(flow, name);
            return [Math.round(t.x / pitch), Math.round(t.y / pitch)];
        };
        tryVerify(() => flow.height > 0);
        compare(at("wifi"), [0, 0]);
        compare(at("bluetooth"), [2, 0]);
        compare(at("calm"), [0, 1]);
        compare(at("appearance"), [2, 1]);
        compare(at("airplane"), [0, 2]);
        compare(at("plateaus"), [1, 2]);
        compare(at("nightLight"), [2, 2]);
        compare(at("lowPower"), [3, 2]);
        compare(at("stayAwake"), [0, 3], "a row of its own under full rows");
        compare(childNamed(flow, "stayAwake").width, Tokens.panelControlCenterWidth);
        compare(childNamed(flow, "wifi").width, 2 * Tokens.quicksettingsCell + Tokens.quicksettingsGap);
        // A toggle with nothing behind it is not shown: the others close up, no hole is left.
        childNamed(flow, "bluetooth").available = false;
        childNamed(flow, "airplane").available = false;
        flow.forceLayout();
        compare(at("calm"), [2, 0]);
        compare(at("appearance"), [0, 1]);
        compare(at("plateaus"), [2, 1]);
        compare(at("lowPower"), [0, 2]);
        // The order is the source's too (Tab follows the rows).
        const qs = code("shell/overlay/QuickSettings.qml");
        const order = ["id: wifi", "id: bluetooth", "id: calm", "id: appearance", "id: profile", "id: connectTile", "id: airplane", "PlateausToggle {", "id: nightLight", "id: onScreenKeyboard",
                       "id: rotationLock", "id: lowPower", "id: stayAwake"]

            .map(s => qs.indexOf(s));
        for (let i = 0; i < order.length; i++)
            verify(order[i] > 0 && (i === 0 || order[i] > order[i - 1]), "toggle " + i + " in row order");
    }

    // ---- the state: shape, word and colour (R-8.4) ----

    function test_aToggleThatIsOnWearsTheAccent() {
        const tile = createTemporaryObject(toggleComponent, tc);
        verify(tile !== null);
        const plate = childNamed(tile, "tilePlate");
        const disk = childNamed(tile, "toggleDisk");
        verify(plate !== null && disk !== null);
        // At rest: the text colour's fill, no disk (the glyph alone).
        verify(Qt.colorEqual(disk.color, "transparent"), "off: no disk");
        fuzzyCompare(plate.color.a, Tokens.quicksettingsTileFillOpacityLight, 0.01);
        compare(hex(plate.color), hex(Appearance.colors.text));
        fuzzyCompare(plate.border.color.a, Tokens.quicksettingsTileOutlineOpacity, 0.01);
        // On: the disk in the selection colour, the tile in the accent's tint and outline (the colours change on motion.fast).
        tile.toggleOn = true;
        verify(tile.on);
        tryVerify(() => hex(disk.color) === hex(Appearance.colors.selection), 1000, "the disk in the selection colour");
        tryVerify(() => Math.abs(plate.color.a - Tokens.quicksettingsTileOnTintOpacity) < 0.01 && hex(plate.color) === hex(Appearance.colors.accent),
                  1000, "the tile in the accent's tint");
        fuzzyCompare(plate.border.color.a, Tokens.quicksettingsTileOnOutlineOpacity, 0.01);
        // Increase Contrast doubles the outline.
        Appearance.increaseContrast = true;
        fuzzyCompare(plate.border.color.a, Math.min(1, 2 * Tokens.quicksettingsTileOnOutlineOpacity), 0.01);
        // The state is also the word: the accessible name says it.
        compare(tile.row.accessibleName, "Calm, Off");
        verify(tile.row.checked);
        // A toggle with nothing behind it is not shown.
        tile.available = false;
        verify(!tile.visible);
    }

    function test_theGlyphHoldsOnItsDiskInEveryAccent() {
        for (const dark of [false, true]) {
            Appearance.dark = dark;
            for (const accent of tc.accents) {
                Appearance.accentSetting = accent;
                const ratio = Accent.contrast(hex(Appearance.colors.selectionText), hex(Appearance.colors.selection));
                verify(ratio >= 3, accent + (dark ? " dark: " : " light: ") + ratio.toFixed(2));
            }
        }
    }

    // A tile's text over the panel's Mist at its legibility floor (the backdrop unknown: the worst case) with the tile's fill or
    // the accent's tint over it, on a black and on a white wallpaper: 4.5:1 for the name and the state (A2).
    function test_theTextHoldsOnItsTile() {
        for (const dark of [false, true]) {
            Appearance.dark = dark;
            const alpha = Appearance.mistAlpha("panel", Appearance.effectiveTransparency, "nowhere", Qt.rect(0, 0, 0, 0));
            for (const accent of tc.accents) {
                Appearance.accentSetting = accent;
                for (const wallpaper of ["#000000", "#ffffff"]) {
                    const mist = over(Appearance.colors.materialTint, alpha, wallpaper);
                    const rest = over(Appearance.colors.text, dark ? Tokens.quicksettingsTileFillOpacityDark : Tokens.quicksettingsTileFillOpacityLight, mist);
                    const on = over(Appearance.colors.accent, Tokens.quicksettingsTileOnTintOpacity, mist);
                    for (const tile of [rest, on]) {
                        for (const ink of ["text", "textSecondary"]) {
                            const ratio = Accent.contrast(hex(Appearance.colors[ink]), hex(tile));
                            verify(ratio >= 4.5, [accent, dark ? "dark" : "light", wallpaper, ink, ratio.toFixed(2)].join(" "));
                        }
                    }
                }
            }
        }
    }

    // ---- the entrance (R-7.7, R-7.3) ----

    // The way in and out is PanelMotion's (shell/platform/PanelMotion.qml, tests/unit/tst_panelmotion.qml): in over motion.panel
    // on the panel curve, out over motion.normal on the exit curve, back to the right edge (lot D).
    function test_theEntranceIsThePanelMotion() {
        compare(Tokens.motionPanel, 650, "a panel comes in in 650 ms (R-7.7)");
        // The panel curve overshoots its mark, slightly (a few hundredths of the travel at most).
        const c = Tokens.motionCurvePanel;
        const y = t => 3 * (1 - t) * (1 - t) * t * c[1] + 3 * (1 - t) * t * t * c[3] + t * t * t;
        let peak = 0;
        for (let i = 0; i <= 1000; i++)
            peak = Math.max(peak, y(i / 1000));
        verify(peak > 1, "it overshoots: " + peak);
        verify(peak < 1.05, "slightly: " + peak);
        const qs = code("shell/overlay/QuickSettings.qml");
        const motion = code("shell/platform/PanelMotion.qml");
        verify(/PanelMotion \{\s*enter: "panel"\s*\}/.test(qs), "a panel that comes in from its edge and goes back to it");
        verify(motion.indexOf("readonly property bool slides: !fades && !Appearance.reduceMotion") > 0, "no slide under Reduce Motion");
        verify(motion.indexOf('enter === "panel" ? Tokens.motionPanel') > 0, "over motion.panel");
        verify(motion.indexOf('root.enter === "panel" && !Appearance.reduceMotion ? Tokens.motionCurvePanel') > 0, "on the panel curve");
        verify(motion.indexOf("readonly property int exitDuration: Tokens.motionNormal") > 0, "out over motion.normal");
        verify(motion.indexOf("easing.bezierCurve: Appearance.curveExit") > 0, "on the exit curve");
        // From the screen's right edge: the panel starts its width and its inset to the right of its place, and goes back there.
        verify(qs.indexOf("readonly property real entranceTravel: panel.width + Tokens.quicksettingsEdgeMargin") > 0);
        verify(/Material \{[^}]*?x: root\.panelMotion\.away \* root\.entranceTravel/.test(qs), "the panel itself moves (its blur region follows it)");
        // Under Reduce Motion: a fade in place within motion.reducedMax, in and out.
        Appearance.reduceMotion = true;
        verify(Appearance.duration(Tokens.motionNormal) <= Tokens.motionReducedMax);
        verify(Appearance.duration(Tokens.motionPanel) <= Tokens.motionReducedMax);
        verify(motion.indexOf("Appearance.duration(root.enterDuration)") > 0 && motion.indexOf("Appearance.duration(root.exitDuration)") > 0);
        verify(/Material \{[^}]*?opacity: root\.panelMotion\.opacity/.test(qs));
    }

    // ---- words (R-4.8.5, R-4.8.3) ----

    function test_theWordsAreTheLexicons() {
        const files = ["shell/overlay/QuickSettings.qml", "shell/overlay/NowPlayingPopover.qml"].concat(
            ["Tile.qml", "ToggleTile.qml", "RadioRow.qml", "NowPlaying.qml", "PlateausToggle.qml", "AppearanceSection.qml",
             "WifiList.qml", "BluetoothList.qml", "SoundList.qml", "ListRow.qml", "NavItem.qml"].map(f => "shell/overlay/controlcenter/" + f));
        const visible = /qsTr\(\s*"([^"]*)"/g;
        for (const f of files) {
            const text = code(f);
            let m;
            while ((m = visible.exec(text)) !== null)
                verify(!/Do Not Disturb|Control Cent(er|re)|Notification Cent(er|re)|\bFocus\b|Stage Manager|\bStages?\b/.test(m[1]), f + ": " + m[1]);
        }
        const qs = code("shell/overlay/QuickSettings.qml");
        verify(qs.indexOf("title: qsTr(\"Calm\")") > 0, "the Calm tile (Calme)");
        verify(qs.indexOf("PlateausToggle {") > 0, "the Plateaus tile");
        // The reworked module's own identifiers lost their old names (R-4.8.3); the popup kind, the IPC target and the
        // settings keys keep theirs (wire names).
        verify(code("shell/overlay/Overlay.qml").indexOf("QuickSettings {}") > 0);
        verify(code("shell/overlay/Overlay.qml").indexOf("ControlCenter") < 0);
        verify(code("shell/overlay/Overlay.qml").indexOf("case \"controlcenter\":") > 0, "the popup kind keeps its name");
    }

    // The UI audit of 2026-12-09, 5.4: the levels' tracks on one vertical, the media strip only while something plays, the
    // Appearance tile a button, the pointer answered on the tiles and the disks, one inset with the Feed.
    function test_theFinish() {
        const qs = code("shell/overlay/QuickSettings.qml");
        compare((qs.match(/width: (displayRow|keyboardRow|soundRow)\.trackWidth/g) || []).length, 4, "every track takes the row's track width, a display's name too");
        compare((qs.match(/LevelTrail \{\}/g) || []).length, 2, "the rows without a chevron keep its column");
        verify(/values: root\.brightnessTargets\.map\(t => t\.kind \+ " " \+ t\.output\)/.test(qs), "one brightness slider a display, the same one while its level changes");
        verify(/NowPlaying \{[^}]*visible: root\.expanded === "" && StatusLogic\.nowPlayingShown\(true, Media\.available, Media\.playing, Media\.title\)/.test(qs));
        verify(/iconName: "appearance"\s*switches: false/.test(qs), "Appearance is a button");
        const row = code("shell/overlay/controlcenter/RadioRow.qml");
        verify(row.indexOf("checkable: root.switches") > 0);
        verify(row.indexOf("objectName: \"diskHover\"") > 0 && (row.match(/hoverEnabled: true/g) || []).length === 2, "the disk and the name answer the pointer");
        // Every toggle says its name and its state in words (audit of 2026-12-24: four were a glyph alone, one cell wide).
        verify(/^ {4}cols: 2$/m.test(code("shell/overlay/controlcenter/ToggleTile.qml")) && !/cols: 1\b/.test(qs) && !/cols: 1\b/.test(code("shell/overlay/controlcenter/PlateausToggle.qml")), "two cells each");
        const tile = code("shell/overlay/controlcenter/Tile.qml");
        verify(tile.indexOf("objectName: \"tileHover\"") > 0 && /HoverInk \{\s*objectName: "tileHover"/.test(tile));
        compare(Tokens.quicksettingsEdgeMargin, Tokens.notificationCenterInset);
        compare(Tokens.quicksettingsTopGap, Tokens.notificationCenterInset);
    }
}
