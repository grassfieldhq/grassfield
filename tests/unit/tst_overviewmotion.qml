import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/overview/Motion.js" as Motion
import "../../shell/overview/DesktopRow.js" as DesktopRow

// The Overview's opening motion and its row of named desktops (cahier des charges R-7.7, § 6.4, R-8.3; docs/design-system.md
// sections 8, 11 and 12.13): shell/overview/Motion.js and DesktopRow.js, and the Overview's source for the wiring.
TestCase {
    name: "OverviewMotion"

    readonly property var spec: ({
            stagger: Tokens.motionOverviewStagger,
            duration: Tokens.motionOverviewOpen,
            ceiling: Tokens.overviewOpenCeiling,
            curve: Tokens.motionCurveEnter
        })

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(path), false);
        xhr.send();
        return xhr.responseText;
    }

    // R-7.7: about 300 ms, 70 ms between the windows, never longer than 650 ms; the new desktop grows from 60 %.
    function test_theTokens() {
        compare(Tokens.motionOverviewOpen, 300);
        compare(Tokens.motionOverviewStagger, 70);
        compare(Tokens.overviewOpenCeiling, 650);
        compare(Tokens.overviewNewDesktopScale, 0.6);
        verify(Tokens.motionReducedMax <= 100);
    }

    function test_ease() {
        compare(Motion.ease(Tokens.motionCurveEnter, 0), 0);
        fuzzyCompare(Motion.ease(Tokens.motionCurveEnter, 1), 1, 1e-6);
        // The enter curve decelerates: ahead of linear in the middle.
        verify(Motion.ease(Tokens.motionCurveEnter, 0.5) > 0.5);
        fuzzyCompare(Motion.ease([0, 0, 1, 1], 0.3), 0.3, 1e-4);
        compare(Motion.ease(Tokens.motionCurveEnter, -1), 0);
        fuzzyCompare(Motion.ease(Tokens.motionCurveEnter, 2), 1, 1e-6);
        let last = 0;
        for (let i = 1; i <= 20; i++) {
            const y = Motion.ease(Tokens.motionCurveEnter, i / 20);
            verify(y >= last, "monotonic at " + i);
            last = y;
        }
        compare(Motion.ease(undefined, 0.4), 0.4);
    }

    // One window after another, 70 ms apart, the whole within 650 ms.
    function test_theStagger() {
        compare(Motion.delay(0, 70, 300, 650), 0);
        compare(Motion.delay(1, 70, 300, 650), 70);
        compare(Motion.delay(5, 70, 300, 650), 350);
        compare(Motion.delay(6, 70, 300, 650), 350, "past the ceiling: starts with the last one that fits");
        compare(Motion.delay(-3, 70, 300, 650), 0);
        compare(Motion.timeline(0, 70, 300, 650), 300);
        compare(Motion.timeline(1, 70, 300, 650), 300);
        compare(Motion.timeline(3, 70, 300, 650), 440);
        compare(Motion.timeline(40, 70, 300, 650), 650);
        for (let n = 0; n < 30; n++)
            verify(Motion.timeline(n, spec.stagger, spec.duration, spec.ceiling) <= Tokens.overviewOpenCeiling, String(n));
    }

    function test_elementProgress() {
        // Opening (staggered): the first window and the row move at once, the third waits its turn.
        const n = 3;
        const total = Motion.timeline(n, spec.stagger, spec.duration, spec.ceiling);
        const at = ms => ms / total;
        compare(Motion.elementProgress(at(0), true, 0, n, spec), 0);
        verify(Motion.elementProgress(at(100), true, 0, n, spec) > 0);
        compare(Motion.elementProgress(at(100), true, 2, n, spec), 0, "the third starts at 140 ms");
        verify(Motion.elementProgress(at(200), true, 2, n, spec) > 0);
        fuzzyCompare(Motion.elementProgress(at(300), true, 0, n, spec), 1, 1e-6);
        verify(Motion.elementProgress(at(300), true, 2, n, spec) < 1);
        for (let r = 0; r < n; r++)
            fuzzyCompare(Motion.elementProgress(1, true, r, n, spec), 1, 1e-6, "all in place at the end");
        // Closing from fully open: every element together, the same curve played back.
        for (let r = 0; r < n; r++)
            fuzzyCompare(Motion.elementProgress(0.5, false, r, n, spec), Motion.ease(spec.curve, 0.5), 1e-9);
        compare(Motion.elementProgress(0, false, 2, n, spec), 0);
        // Both timelines agree at the ends: no jump when the open completes.
        for (let r = 0; r < n; r++) {
            fuzzyCompare(Motion.elementProgress(1, true, r, n, spec), Motion.elementProgress(1, false, r, n, spec), 1e-6);
            compare(Motion.elementProgress(0, true, r, n, spec), Motion.elementProgress(0, false, r, n, spec));
        }
        compare(Motion.ranks(["b", "a", "c"]), {b: 0, a: 1, c: 2});
        compare(Motion.ranks(null), {});
    }

    // The selection ring: the horizon line's colour where it holds on the Mist, else the text colour (docs/design-system.md 11).
    function test_ringColor() {
        const c = (r, g, b) => ({r: r, g: g, b: b});
        fuzzyCompare(DesktopRow.contrast(c(0, 0, 0), c(1, 1, 1)), 21, 1e-6);
        fuzzyCompare(DesktopRow.contrast(c(1, 1, 1), c(1, 1, 1)), 1, 1e-9);
        const line = Tokens.colorLight.accentLine;
        const tint = Tokens.colorLight.materialTint;
        const text = Tokens.colorLight.text;
        verify(DesktopRow.contrast(Qt.color(line), Qt.color(tint)) >= Tokens.controlFocusRingMinContrast, "the light accent line holds on the light Mist");
        compare(String(DesktopRow.ringColor(Qt.color(line), Qt.color(tint), Qt.color(text), Tokens.controlFocusRingMinContrast)), String(Qt.color(line)));
        const dark = Tokens.colorDark;
        verify(DesktopRow.contrast(Qt.color(dark.accentLine), Qt.color(dark.materialTint)) >= Tokens.controlFocusRingMinContrast, "the dark accent line holds on the dark Mist");
        // A line too pale for the surface gives way to the text colour.
        compare(String(DesktopRow.ringColor(Qt.color("#f0f0f0"), Qt.color("#ffffff"), Qt.color("#101010"), 3.5)), String(Qt.color("#101010")));
    }

    // A window's ring lies on the dimmed wallpaper (audit of 2026-12-24: dark on dark over the night hills).
    function test_windowRing() {
        const light = Tokens.colorBrand.surface, deep = Tokens.colorBrand.forest, min = Tokens.controlFocusRingMinContrast;
        const rings = (line, span) => DesktopRow.windowRing(Qt.color(line), span, Tokens.overviewBackdropOpacity, Qt.color(light), Qt.color(deep), min);
        const ring = (line, span) => String(rings(line, span).ring);
        const night = {lumMin: 0.002, lumMax: 0.03}, day = {lumMin: 0.1, lumMax: 0.75};
        compare(ring(Tokens.colorLight.accentLine, night), String(Qt.color(light)), "the light appearance's line does not show on a night picture");
        compare(ring(Tokens.colorDark.accentLine, night), String(Qt.color(Tokens.colorDark.accentLine)), "the dark appearance's does");
        verify([String(Qt.color(light)), String(Qt.color(deep)), String(Qt.color(Tokens.colorLight.accentLine))].indexOf(ring(Tokens.colorLight.accentLine, day)) >= 0);
        verify(ring(Tokens.colorLight.accentLine, null) !== "", "an unknown wallpaper still has a ring");
        // A3-34: on the light appearance's artwork, from the sun to the hills, no single colour shows everywhere: two lines.
        const both = rings(Tokens.colorLight.accentLine, day);
        compare([String(both.ring), String(both.edge)], [String(Qt.color(light)), String(Qt.color(deep))]);
        compare(rings(Tokens.colorDark.accentLine, night).edge, null, "one line where one shows");
        // Whatever lies under the ring, one of the two lines holds 3:1 against it.
        const lin = c => c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
        const lum = c => 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
        for (let l = 0; l <= 1; l += 0.01) {
            const ratio = c => (Math.max(lum(c), l) + 0.05) / (Math.min(lum(c), l) + 0.05);
            verify(Math.max(ratio(Qt.color(light)), ratio(Qt.color(deep))) >= 3, "luminance " + l);
        }
    }

    // The surface hands the palette's and the tokens' colours, which are texts: the same rings (audit of January 2027, VQ-028).
    function test_ringsFromTheTokensTexts() {
        const min = Tokens.controlFocusRingMinContrast, brand = Tokens.colorBrand;
        for (const c of [Tokens.colorLight, Tokens.colorDark])
            compare(DesktopRow.ringColor(c.accentLine, c.materialTint, c.text, min), c.accentLine, "the horizon line's colour holds on the Mist");
        const artwork = {lumMin: 0.05, lumMax: 0.75};
        const ring = dim => DesktopRow.windowRing(Tokens.colorLight.accentLine, artwork, dim, brand.surface, brand.forest, min);
        compare(ring(Tokens.overviewBackdropOpacity), {ring: brand.surface, edge: brand.forest}, "the artwork: two lines");
        compare(ring(Tokens.overviewBackdropOpacityOpaque), {ring: brand.surface, edge: null}, "nearly black (the Opaque level): one shows");
    }

    // R-8.3: the arrows in the row: Down from a miniature to its name, then out; Up back; Left and Right keep the row.
    function test_theKeyboardRow() {
        compare(DesktopRow.step("thumb", "down", true), {row: "name", leave: false});
        compare(DesktopRow.step("name", "down", true), {row: "thumb", leave: true});
        compare(DesktopRow.step("thumb", "down", false), {row: "thumb", leave: true}, "\"+\" or a Split View desktop: no name stop");
        compare(DesktopRow.step("name", "up", true), {row: "thumb", leave: false});
        compare(DesktopRow.step("thumb", "up", true), {row: "thumb", leave: false});
        compare(DesktopRow.step("name", "right", true), {row: "name", leave: false});
        compare(DesktopRow.step("name", "left", false), {row: "thumb", leave: false}, "onto \"+\": its miniature");
        compare(DesktopRow.step("thumb", "right", true), {row: "thumb", leave: false});
    }

    // The wiring: the opening's timeline and curve, the Reduce Motion form written beside them, the plugin's windows on the same
    // duration and curve, the current desktop's horizon line, the Mist band.
    function test_theOverviewSource() {
        const w = source("../../shell/overview/OverviewWindow.qml");
        verify(w.indexOf("Motion.elementProgress(win.progress, win.staggered, win.staggerRanks[key]") >= 0, "the windows one after another");
        verify(w.indexOf("Appearance.reduceMotion ? 1 : Motion.elementProgress") >= 0, "Reduce Motion: nothing moves");
        verify(w.indexOf("Appearance.duration(progressBehavior.targetValue >= 1 ? win.openTimeline : Tokens.motionOverviewOpen)") >= 0, "the timeline, at most reducedMax under Reduce Motion");
        verify(w.indexOf("curve: Tokens.motionCurveEnter") >= 0);
        verify(w.indexOf("y: box.y + win.stripShift") >= 0, "the minimized strip rises");
        verify(w.indexOf("y: -(1 - win.rowProgress) * height") >= 0, "the row comes down");
        verify(w.indexOf("objectName: \"desktopHorizon\"") >= 0 && w.indexOf("color: Appearance.colors.accentLine") >= 0, "the current desktop's horizon line");
        verify(w.indexOf("mistClass: \"overlay\"") >= 0, "the Mist overlay class");
        verify(w.indexOf("Appearance.focusRingColor") < 0, "one ring colour: the horizon line's");
        verify(w.indexOf("tile.grow = Tokens.overviewNewDesktopScale") >= 0 && w.indexOf("if (!Appearance.reduceMotion) {") >= 0, "a new desktop grows, or appears");
        const c = source("../../shell/overview/Overview.qml");
        verify(c.indexOf("Appearance.reduceMotion ? 0 : Tokens.motionOverviewOpen") >= 0, "the plugin's windows over the same time");
        verify(c.indexOf("Tokens.motionCurveEnter.slice(0, 4)") >= 0, "on the enter curve");
        // The plugin's windows one after another (lot D): the opening's request carries each window's delay, the chrome's own
        // stagger; a retarget while open and Reduce Motion carry none.
        verify(w.indexOf("rect.delayMs = Motion.delay(staggerRanks[w.address] ?? 0, Tokens.motionOverviewStagger, Tokens.motionOverviewOpen, Tokens.overviewOpenCeiling)") >= 0,
               "each window's delay is its place in the stagger");
        verify(c.indexOf("const list = layoutWindows(!live && durationMs > 0);") >= 0, "only the opening staggers, never under Reduce Motion");
    }
}
