import QtQuick
import QtTest
import "../../shell/platform/SpaceGeometry.js" as SG

// The output size a desktop miniature is scaled against: logical pixels, on every output scale.
TestCase {
    name: "SpaceGeometry"

    function test_aScreenAnswersInLogicalPixels() {
        const screens = [{name: "DP-1", width: 2560, height: 1440}, {name: "HDMI-A-1", width: 1920, height: 1080}];
        compare(SG.logicalSize(screens, "DP-1", {width: 3840, height: 2160, lastIpcObject: {scale: 1.5}}), {w: 2560, h: 1440});
    }

    function test_withoutAScreenTheMonitorPixelsAreDividedByTheScale() {
        compare(SG.logicalSize([], "DP-1", {width: 3840, height: 2160, lastIpcObject: {scale: 1.5}}), {w: 2560, h: 1440});
        compare(SG.logicalSize([], "DP-1", {width: 3840, height: 2160, lastIpcObject: {scale: 2}}), {w: 1920, h: 1080});
        compare(SG.logicalSize(null, "DP-1", {width: 1920, height: 1080, lastIpcObject: {scale: 1}}), {w: 1920, h: 1080});
        // No scale reported: scale 1.
        compare(SG.logicalSize([], "DP-1", {width: 1920, height: 1080}), {w: 1920, h: 1080});
    }

    function test_aWindowKeepsItsShareOfTheScreenOnAScaledOutput() {
        // A 1280 x 720 logical window on a 3840 x 2160 px output at scale 2 (1920 x 1080 logical) fills two thirds of its width.
        const size = SG.logicalSize([], "DP-1", {width: 3840, height: 2160, lastIpcObject: {scale: 2}});
        fuzzyCompare(1280 / size.w, 2 / 3, 0.001);
        // The pixel size would have halved it.
        fuzzyCompare(1280 / 3840, 1 / 3, 0.001);
    }

    function test_unknownOutput() {
        compare(SG.logicalSize([], "DP-9", null), {w: 0, h: 0});
        compare(SG.logicalSize([{name: "DP-1", width: 0, height: 0}], "DP-1", {width: 0, height: 0}), {w: 0, h: 0});
    }

    // What an auto-hidden Dock has under it when it comes out: the wallpaper, unless a window is there (docs/specs/ui.md; visual audit 2027-01, VQ-039).
    function test_aStripIsCoveredByAWindowThatLiesOverIt_data() {
        const strip = Qt.rect(378, 748, 610, 12);
        return [
            {tag: "no window", windows: [], strip: strip, covered: false},
            {tag: "a window above it", windows: [{at: [1929, 229], size: [240, 260]}], strip: strip, covered: false},
            {tag: "a window that ends at its edge", windows: [{at: [1920, 24], size: [1366, 724]}], strip: strip, covered: false},
            {tag: "a window over it", windows: [{at: [1929, 229], size: [240, 260]}, {at: [1920, 24], size: [1366, 744]}], strip: strip, covered: true},
            {tag: "a window beside it", windows: [{at: [1920, 24], size: [300, 744]}], strip: strip, covered: false},
            {tag: "a hidden window over it", windows: [{at: [1920, 24], size: [1366, 744], hidden: true}], strip: strip, covered: false},
            {tag: "a window Hyprland has said nothing of", windows: [null, {}], strip: strip, covered: false}
        ];
    }
    function test_aStripIsCoveredByAWindowThatLiesOverIt(data) {
        // An output that starts at 1920 in the layout.
        compare(SG.covered(data.windows, {x: 1920, y: 0}, data.strip), data.covered);
        compare(SG.covered(data.windows, null, data.strip), false, "an output Hyprland does not know");
    }

    function test_theDockAsksForEachOfItsStrips() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/dock/Dock.qml"), false);
        xhr.send();
        const dock = xhr.responseText;
        verify(/return !fullscreen && \(!autohide \|\| !Compositor\.windowOver\(screenName, strip\)\);/.test(dock), "the wallpaper unless a window is there");
        compare((dock.match(/win\.onWallpaper\((win\.shelfStrip|strip)\)/g) || []).length, 2, "the icons' strip, and the lines' own");
        verify(/onOverWindowsChanged: \{\s*if \(overWindows\)\s*Compositor\.refreshToplevels\(\);/.test(dock), "the windows' places read when the shelf comes out");
    }
}
