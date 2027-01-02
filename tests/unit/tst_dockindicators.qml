import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/dock/Indicators.js" as Indicators

// The Dock's forms and line indicators (cahier des charges R-4.2.1, R-4.2.2, R-4.2.4, R-4.2.6, R-4.2.8; docs/design-system.md
// section 12.4): shell/dock/Indicators.js, and the Dock's source for what must never come back.
TestCase {
    name: "DockIndicators"

    readonly property var shares: ({one: Tokens.dockIndicatorOne, two: Tokens.dockIndicatorTwo, many: Tokens.dockIndicatorMany})
    readonly property var pale: ({minimized: Tokens.dockMinimizedOpacity, launching: Tokens.dockLaunchingOpacity})

    function dockSource() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/dock/Dock.qml"), false);
        xhr.send();
        return xhr.responseText;
    }

    // A13-17: an app that is not open says what it is for, unless its name does.
    function test_trade() {
        compare(Indicators.trade("Sanaga", "Web Browser"), "Web Browser");
        compare(Indicators.trade("Calculator", "Calculator"), "");
        compare(Indicators.trade("GNOME Text Editor", "text editor"), "");
        compare(Indicators.trade("Foot", ""), "");
        compare(Indicators.trade("Foot", undefined), "");
    }

    function test_theTokens() {
        compare(Tokens.dockForm, "horizon");
        compare(Tokens.dockLineThickness, 2);
        compare(Tokens.dockIndicatorThickness, 4);
        compare(Tokens.dockIndicatorOne, 0.25);
        compare(Tokens.dockIndicatorTwo, 0.5);
        compare(Tokens.dockIndicatorMany, 0.7);
        for (const gone of ["dockMagnificationMax", "dockMagnificationRadius", "dockMagnificationTau", "dockMagnificationMaxDt", "dockIconOversample", "dockFitSlack"])
            compare(Tokens[gone], undefined, gone + ": no magnification (R-4.2.1)");
        verify(Tokens.dockLaunchingPulseLow > 0 && Tokens.dockLaunchingPulseLow < Tokens.dockLaunchingOpacity, "the pulse stays visible and pale");
    }

    function test_theForm() {
        compare(Indicators.form("horizon"), "horizon");
        compare(Indicators.form("shelf"), "shelf");
        compare(Indicators.form("open"), "open");
        for (const v of ["", "Shelf", "Open", "glass", "magnify", undefined, null, 3])
            compare(Indicators.form(v), "horizon", String(v));
    }

    // Q-58: open air draws nothing under the icons (no long line) and keeps the horizon line's veil; the shelf has neither.
    function test_whatEachFormDraws() {
        compare(Indicators.hasHorizonLine("horizon"), true);
        compare(Indicators.hasHorizonLine("shelf"), false);
        compare(Indicators.hasHorizonLine("open"), false);
        compare(Indicators.hasVeil("horizon"), true);
        compare(Indicators.hasVeil("open"), true);
        compare(Indicators.hasVeil("shelf"), false);
    }

    // R-4.2.4: open, only minimized, launching, nothing.
    function test_theState() {
        compare(Indicators.state(0, 0, false), "none");
        compare(Indicators.state(0, 0, true), "launching");
        compare(Indicators.state(1, 0, false), "open");
        compare(Indicators.state(1, 0, true), "open", "a window ends the launch");
        compare(Indicators.state(2, 1, false), "open", "one window still shown");
        compare(Indicators.state(2, 2, false), "minimized");
        compare(Indicators.state(1, 1, false), "minimized");
    }

    // One window 25 % of the icon's width, two 50 %, three or more 70 %; a launch the share of one.
    function test_theLengthSaysTheWindowCount() {
        compare(Indicators.share("open", 1, shares), 0.25);
        compare(Indicators.share("open", 2, shares), 0.5);
        compare(Indicators.share("open", 3, shares), 0.7);
        compare(Indicators.share("open", 12, shares), 0.7);
        compare(Indicators.share("minimized", 2, shares), 0.5, "the length counts minimized windows too");
        compare(Indicators.share("launching", 0, shares), 0.25);
        compare(Indicators.share("none", 0, shares), 0);
        verify(shares.one < shares.two && shares.two < shares.many && shares.many < 1, "longer with more windows, never the whole icon");
    }

    function test_paleStates() {
        compare(Indicators.opacity("open", pale), 1);
        compare(Indicators.opacity("minimized", pale), Tokens.dockMinimizedOpacity);
        compare(Indicators.opacity("launching", pale), Tokens.dockLaunchingOpacity);
        compare(Indicators.opacity("none", pale), 0);
        // Pulsing only while launching, and never with Reduce Motion or with "Animate opening apps" off.
        verify(Indicators.pulses("launching", false, true));
        verify(!Indicators.pulses("launching", true, true));
        verify(!Indicators.pulses("launching", false, false));
        verify(!Indicators.pulses("minimized", false, true));
        verify(!Indicators.pulses("open", false, true));
    }

    function test_theGroundInk() {
        const light = Tokens.colorBrand.surface, deep = Tokens.colorBrand.forest;
        compare(Indicators.ink(0, false, light, deep), light, "over black, the light ground");
        compare(Indicators.ink(1, true, light, deep), deep, "over white, the deep ground");
        compare(Indicators.ink(-1, true, light, deep), light, "no reading: the appearance's");
        compare(Indicators.ink(-1, false, light, deep), deep);
        compare(Indicators.luminance("#FFFFFF"), 1);
        compare(Indicators.luminance("#000000"), 0);
    }

    // The ink judged over the strip under the lines (Indicators.inkOver, Dock.qml lineSpan; 2026-12-09 audit): the worst case over the
    // span decides, never its middle.
    function test_theInkOverASpan() {
        const light = Tokens.colorBrand.surface, deep = Tokens.colorBrand.forest;
        // The default artwork under a bottom Dock: the dark band under the icons (#16391F, about 0.033) with lighter hill cells around it
        // (about 0.17): the middle of the whole shelf (0.451 there) picked the deep ground, 1.05:1 against the band.
        compare(Indicators.inkOver(0.033, 0.17, false, light, deep), light, "a dark band under light hills: the light ground");
        verify(Indicators.worstRatio(Indicators.luminance(light), 0.033, 0.17) >= 3, "and it holds 3:1 over the whole span");
        compare(Indicators.inkOver(0.7, 0.95, true, light, deep), deep, "a light span: the deep ground");
        compare(Indicators.inkOver(-1, 0.5, true, light, deep), light, "no reading: the appearance's");
        compare(Indicators.inkOver(0.5, 0.2, false, light, deep), deep, "no span (high under low): the appearance's");
        // A span that holds a ground's own luminance gives that ground 1:1, so the other one wins.
        compare(Indicators.worstRatio(0.5, 0.2, 0.8), 1);
        compare(Indicators.inkOver(0.03, 0.95, false, light, deep), Indicators.worstRatio(Indicators.luminance(light), 0.03, 0.95) >= Indicators.worstRatio(Indicators.luminance(deep), 0.03, 0.95) ? light : deep);
        // ink() of one luminance is inkOver() of a span of one.
        for (const l of [0, 0.05, 0.18, 0.4, 0.7, 1])
            compare(Indicators.ink(l, false, light, deep), Indicators.inkOver(l, l, false, light, deep), "luminance " + l);
    }

    function ratio(a, b) {
        return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
    }

    // Gate A2 for the indicators (3:1, a glyph): whole, in the ground ink the Dock picks, they hold over any uniform surface, black to
    // white (the worst is a mid grey). The thin horizon line at dock.lineOpacity is the Dock's form, not information: not gated.
    function test_theIndicatorsHoldThreeToOneOverAnySurface() {
        const light = Tokens.colorBrand.surface, deep = Tokens.colorBrand.forest;
        let worst = 99;
        for (let i = 0; i <= 200; i++) {
            const g = i / 200;
            const c = g <= 0.04045 ? g / 12.92 : Math.pow((g + 0.055) / 1.055, 2.4);
            const inkLum = Indicators.luminance(Indicators.ink(c, false, light, deep));
            worst = Math.min(worst, ratio(inkLum, c));
        }
        verify(worst >= 3, "worst " + worst);
    }

    // The thin line and the thick indicator share a middle, 4 px below a bottom Dock's icons; whole pixels on every edge.
    function test_theLinesShareAMiddle() {
        const middle = Indicators.across(Tokens.dockIndicatorGap, Tokens.dockIndicatorThickness);
        compare(middle, 4);
        const thick = Indicators.lineRect("bottom", 48, middle, 12, 4);
        compare(thick.x, 18);
        compare(thick.y, 50);
        compare(thick.w, 12);
        compare(thick.h, 4);
        const line = Indicators.horizonRect("bottom", 400, 68, 10, 48, middle, 2);
        compare(line.x, 0);
        compare(line.w, 400, "along the whole Dock");
        compare(line.y + line.h / 2, 10 + 48 + middle, "the line's middle");
        compare(thick.y + thick.h / 2 + 10, line.y + line.h / 2, "the indicator thickens the line itself");
        for (const edge of ["bottom", "left", "right"]) {
            for (const size of [32, 47, 48, 61, 96]) {
                const r = Indicators.lineRect(edge, size, middle, size * 0.7, 4);
                for (const k of ["x", "y", "w", "h"])
                    compare(r[k] % 1, 0, edge + " " + size + " " + k);
            }
        }
        // Side Docks: the line on the screen-edge side of the icons.
        verify(Indicators.lineRect("left", 48, middle, 12, 4).x < 0);
        verify(Indicators.lineRect("right", 48, middle, 12, 4).x > 48);
        compare(Indicators.horizonRect("left", 68, 400, 10, 48, middle, 2).h, 400);
    }

    function test_theVeil() {
        const v = Indicators.veilRect(0, 0, 48, Tokens.dockVeilInset);
        compare(v.x, -7);
        compare(v.w, 62);
        verify(v.w - 48 <= 2 * Tokens.dockSpacing, "it reaches its neighbours' edges, not over them");
        compare(Tokens.dockVeilRadius, 24);
        compare(Indicators.veilRadius(24, 48, 48), 24);
        compare(Indicators.veilRadius(24, 32, 48), 16, "a small Dock's veil is no disc (VQ-088)");
        compare(Indicators.veilRadius(24, 96, 48), 48);
    }

    // R-4.2.1: the Mist shelf lifts the hovered icon 3 px; the horizon line and open air have the veil instead; Reduce Motion keeps it still.
    function test_theLift() {
        compare(Indicators.hoverLift("shelf", true, false, Tokens.dockShelfLift), 3);
        compare(Indicators.hoverLift("shelf", false, false, 3), 0);
        compare(Indicators.hoverLift("horizon", true, false, 3), 0);
        compare(Indicators.hoverLift("open", true, false, 3), 0);
        compare(Indicators.hoverLift("shelf", true, true, 3), 0);
    }

    // One translated sentence, "%1 · %2" (R-0.6, UI audit 2026-12-09 § 10.2): a translation may reorder it.
    function test_theLabelSaysTheWindows() {
        compare(Indicators.label("Files", 0, "%1 · %2", "0 windows"), "Files");
        compare(Indicators.label("Files", 1, "%1 · %2", "1 window"), "Files · 1 window");
        compare(Indicators.label("Files", 3, "%1 · %2", "3 windows"), "Files · 3 windows");
        compare(Indicators.label("Files", 3, "%2 — %1", "3 fenêtres"), "3 fenêtres — Files", "the pattern orders the parts");
        compare(Indicators.label("50%2 off", 2, "%1 · %2", "2 windows"), "50%2 off · 2 windows", "a name is never read as a pattern");
    }

    Component {
        id: labelComponent
        Tooltip {
            tail: true
            shown: true
            delay: 0
            maxWidth: Tokens.dockTooltipMaxWidth
        }
    }

    // The Dock label never grows past dock.tooltipMaxWidth (the room a side Dock keeps): a long name ends in an ellipsis and the
    // label's accessible name keeps it whole (R-8.5); a short one keeps its own width.
    function test_theLabelIsBounded() {
        const long = createTemporaryObject(labelComponent, this, {text: "Gestionnaire de paquets et de mises à jour du système · 12 fenêtres"});
        verify(long.width <= Tokens.dockTooltipMaxWidth + 1, "bounded: " + long.width);
        compare(long.Accessible.name, "Gestionnaire de paquets et de mises à jour du système · 12 fenêtres");
        const short = createTemporaryObject(labelComponent, this, {text: "Files"});
        verify(short.width < Tokens.dockTooltipMaxWidth / 2, "a short label keeps its width: " + short.width);
        verify(dockSource().indexOf("maxWidth: Tokens.dockTooltipMaxWidth") >= 0, "the Dock's label sets the bound");
        verify(dockSource().indexOf('qsTr("%1 · %2", "an app\'s name, then how many windows it has")') >= 0, "the tooltip is one sentence");
    }

    // The accessible name: the name and state, then each detail through the translated joiner.
    function test_theSpokenNameJoinsWholePhrases() {
        compare(Indicators.spoken("Files, running", ["3 updates", "needs attention"], "%1, %2"), "Files, running, 3 updates, needs attention");
        compare(Indicators.spoken("Files", ["", "needs attention"], "%1, %2"), "Files, needs attention");
        compare(Indicators.spoken("Files", [], "%1, %2"), "Files");
        compare(Indicators.spoken("Files", ["2 notifications"], "%1 (%2)"), "Files (2 notifications)");
    }

    // R-4.2.5: the Dock knows each window's desktop. With dock.currentDesktopOnly the line and the count tell the windows of the
    // current desktop (and the minimized ones, which come back there); off, every window.
    function test_countedByDesktop() {
        const w = (here, minimized) => ({here: here, minimized: minimized});
        const mixed = [w(true, false), w(false, false), w(false, false), w(true, true)];
        compare(Indicators.counted(mixed, false), {windows: 4, minimized: 1});
        compare(Indicators.counted(mixed, true), {windows: 2, minimized: 1});
        const elsewhere = [w(false, false), w(false, false)];
        compare(Indicators.counted(elsewhere, true), {windows: 0, minimized: 0});
        compare(Indicators.state(Indicators.counted(elsewhere, true).windows, 0, false), "none", "no window here: no line");
        compare(Indicators.state(Indicators.counted(elsewhere, false).windows, 0, false), "open");
        compare(Indicators.counted([w(true, true)], true), {windows: 1, minimized: 1}, "a minimized window: the pale line here");
        compare(Indicators.counted([{minimized: false}], true), {windows: 1, minimized: 0}, "a window not known elsewhere counts");
        compare(Indicators.counted(null, true), {windows: 0, minimized: 0});
        const src = dockSource();
        verify(src.indexOf("Indicators.counted(Settings.dockCurrentDesktopOnly") >= 0, "the Dock counts through it");
        verify(src.indexOf("Compositor.windowInfo(w)") >= 0, "a window's desktop from the platform (windowInfo.here)");
    }

    // Remove from Dock (docs/design-system.md section 8): the icon dissolves into Mist in motion.normal; under Reduce Motion a fade
    // within motion.reducedMax and no veil.
    function test_dissolvePlan() {
        compare(Indicators.dissolvePlan(false, Tokens.motionNormal, Tokens.motionReducedMax), {duration: Tokens.motionNormal, veil: true});
        compare(Indicators.dissolvePlan(true, Tokens.motionNormal, Tokens.motionReducedMax), {duration: Tokens.motionReducedMax, veil: false});
        compare(Indicators.dissolvePlan(true, 80, 100).duration, 80, "never longer than the motion it replaces");
    }

    // The dissolve fades in place on the exit curve, with the removal sound: no scale, no move, no bounce; the Dock plays the
    // sound only through it.
    function test_theDissolveFadesInPlaceWithItsSound() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/dock/DockDissolve.qml"), false);
        xhr.send();
        const src = xhr.responseText.replace(/\/\/.*$/gm, "");
        verify(src.indexOf("Sounds.play(\"dock-remove\")") >= 0, "its sound starts with it");
        verify(src.indexOf("easing.bezierCurve: Appearance.curveExit") >= 0, "the exit curve");
        verify(src.indexOf("mistClass: \"dock\"") >= 0, "into the Dock's Mist");
        for (const gone of ["scale", "property: \"x\"", "property: \"y\"", "Easing.Out", "Easing.In", "rotation"])
            verify(src.indexOf(gone) < 0, "the dissolve has no " + gone);
        const dock = dockSource();
        verify(dock.indexOf("win.dissolve(item, tileItem.label, letGo)") >= 0, "a removal dissolves the icon where it was let go");
        compare(dock.split("Sounds.play(\"dock-remove\")").length - 1, 1, "the Dock plays the removal sound only when no dissolve could be made");
    }

    // What the direction change retired from the Dock must not come back (R-4.2.1 to R-4.2.4; CLAUDE.md "Never").
    function test_noDotNoPuffNoBounce() {
        const src = dockSource();
        for (const gone of ["dockDotHalo", "Tokens.dockIndicatorGap, Tokens.dockIndicatorSize", "Geometry.dotOrigin", "poof", "Poof", "Easing.OutBounce",
                            "dockBounce", "dockAttentionHeightScale", "setDockMagnification", "cfg.magnification", "StackPile",
                            "StackWatch", "Magnify", "maxScale", "scaleList", "tileScale", "xScale"])
            verify(src.indexOf(gone) < 0, "the Dock no longer has: " + gone);
        verify(src.indexOf("surfaceVisible: win.form === \"shelf\"") >= 0, "no shelf is drawn with the horizon line");
        verify(src.indexOf("mistClass: \"dock\"") >= 0, "the shelf and the veil are Highland Mist");
    }
}
