import QtQuick
import QtTest
import Grassfield.Ui

// The horizon line as the form of every progress and wait (owner decision Q-53, cahier des charges section 13;
// docs/design-system.md section 12.22): HorizonProgress (determinate, indeterminate, a wait) and HorizonPager (pages as dashes).
// A 2 px line in whole device pixels with round ends, in colors.accentLine over its track at horizon.trackOpacity; Reduce Motion
// turns the moving forms into a still full line. Run with QML_XHR_ALLOW_FILE_READ=1 (the sites are read from the tree).
TestCase {
    id: tc

    name: "HorizonProgress"
    width: 400
    height: 300
    visible: true
    when: windowShown

    Column {
        x: 20
        y: 20
        spacing: 12

        HorizonProgress {
            id: line
            width: 200
            value: 0.5
            accessibleName: "Copy"
        }

        HorizonProgress {
            id: busy
            width: 200
            indeterminate: true
        }

        HorizonProgress {
            id: springLine
            width: 200
            waitDuration: 300
        }

        HorizonPager {
            id: pager
            count: 4
            current: 1
            label: "Featured"
        }

        HorizonPager {
            id: column
            vertical: true
            count: 3
            current: 2
            label: "Apps"
        }
    }

    property var picks: []

    Connections {
        target: pager
        function onPicked(index: int): void {
            tc.picks.push(index);
        }
    }

    readonly property real ratio: PixelGrid.ratio(line.Window.window, Screen.devicePixelRatio)

    function cleanup() {
        Appearance.reduceMotion = false;
        Appearance.increaseContrast = false;
        Appearance.dark = false;
        line.value = 0.5;
        line.enabled = true;
        springLine.waiting = false;
    }

    function test_theLineIsTwoPixelsOnTheGridWithRoundEnds() {
        const l = findChild(line, "horizonLine");
        const track = findChild(line, "horizonTrack");
        const fill = findChild(line, "horizonFill");
        compare(Tokens.horizonThickness, Tokens.windowActiveLineHeight, "the Dock's 2 px weight");
        compare(line.drawnThickness, PixelGrid.stroke(Tokens.horizonThickness, tc.ratio));
        verify(PixelGrid.onGrid(l.height, tc.ratio), "whole device pixels: " + l.height);
        verify(PixelGrid.onGrid(l.mapToItem(null, 0, 0).y, tc.ratio), "on a device row");
        tryVerify(() => Math.abs(fill.width - PixelGrid.snap(0.5 * line.lineWidth, tc.ratio)) < 1e-6, 1000, "settled");
        verify(PixelGrid.onGrid(fill.width, tc.ratio), "the fill ends on a device pixel: " + fill.width);
        compare(track.radius, l.height / 2, "round ends of half its thickness");
        compare(fill.radius, l.height / 2);
    }

    function test_colourAndTrack() {
        for (const dark of [false, true]) {
            Appearance.dark = dark;
            const fill = findChild(line, "horizonFill");
            const track = findChild(line, "horizonTrack");
            verify(Qt.colorEqual(fill.color, Appearance.colors.accentLine), "the horizon line's colour");
            verify(Qt.colorEqual(track.color, Appearance.withAlpha(Appearance.colors.accentLine, Tokens.horizonTrackOpacity)), "its track");
            fuzzyCompare(track.color.a, Tokens.opacityO14, 0.01, "the ladder's quiet step");
        }
        Appearance.increaseContrast = true;
        fuzzyCompare(findChild(line, "horizonTrack").color.a, Tokens.opacityO40, 0.01, "Increase Contrast raises the track");
    }

    function test_determinateGrowsToTheValue() {
        const fill = findChild(line, "horizonFill");
        line.value = 1;
        tryVerify(() => Math.abs(fill.width - line.lineWidth) < 0.01, 1000, "it glides to the value");
        line.value = 0;
        tryVerify(() => !fill.visible, 1000, "nothing done, nothing drawn");
        line.value = 0.001;
        tryVerify(() => fill.width >= line.drawnThickness, 1000, "never shorter than it is thick");
        Appearance.reduceMotion = true;
        line.value = 0.75;
        compare(fill.width, PixelGrid.snap(0.75 * line.lineWidth, tc.ratio), "at once under Reduce Motion");
    }

    function test_indeterminateSweepsAndRestsStillUnderReduceMotion() {
        verify(busy.sweeping);
        compare(busy.filled, Tokens.horizonSweepFraction);
        const fill = findChild(busy, "horizonFill");
        const x0 = fill.x;
        tryVerify(() => Math.abs(fill.x - x0) > 1, 1000, "the segment crosses the line");
        Appearance.reduceMotion = true;
        verify(!busy.sweeping, "no movement under Reduce Motion");
        compare(busy.filled, 1, "a still full line");
        compare(fill.x, 0);
        compare(fill.width, busy.lineWidth);
    }

    function test_aWaitFillsOverItsDuration() {
        compare(Tokens.dropSpringDelay, 500, "the one spring delay");
        compare(springLine.filled, 0);
        springLine.waiting = true;
        tc.wait(springLine.waitDuration / 2);
        verify(springLine.filled > 0.2 && springLine.filled < 0.9, "half way: " + springLine.filled);
        tryCompare(springLine, "filled", 1, 1000);
        springLine.waiting = false;
        compare(springLine.filled, 0, "leaving the target empties it at once");
        Appearance.reduceMotion = true;
        springLine.waiting = true;
        compare(springLine.filled, 1, "under Reduce Motion, a still full line");
        const l = findChild(springLine, "horizonLine");
        tryCompare(l, "shown", 1, Tokens.motionReducedMax + 200, "which fades in within motion.reducedMax");
    }

    function test_disabledDims() {
        line.enabled = false;
        fuzzyCompare(findChild(line, "horizonLine").opacity, Tokens.materialDisabledOpacity, 1e-6);
    }

    function test_accessibleName() {
        compare(line.Accessible.role, Accessible.ProgressBar);
        compare(line.Accessible.name, "Copy");
    }

    function dashes(p) {
        const out = [];
        const stack = [p];
        while (stack.length) {
            const it = stack.shift();
            if (it.objectName === "horizonDash")
                out.push(it);
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return out;
    }

    // Pages are dashes whose length tells the shown one, never dots (Q-53, R-8.4).
    function test_pagesAreDashesToldByTheirLength() {
        for (const p of [pager, column]) {
            const d = dashes(p);
            compare(d.length, p.count);
            const along = p.vertical ? "height" : "width";
            const across = p.vertical ? "width" : "height";
            for (let i = 0; i < d.length; i++) {
                tryCompare(d[i], along, i === p.current ? Tokens.horizonPagerDashShown : Tokens.horizonPagerDash);
                verify(d[i][along] > d[i][across], "a dash, not a dot");
                compare(d[i][across], PixelGrid.stroke(Tokens.horizonPagerThickness, tc.ratio));
                verify(Qt.colorEqual(d[i].color, i === p.current ? Appearance.colors.accentLine : p.restColor));
            }
        }
        compare(Tokens.horizonPagerThickness, Tokens.dockIndicatorThickness, "as thick as the Dock's line under an open app");
        verify(column.height > column.width, "the vertical pager is a line of dashes along an edge");
        verify(column.width <= Tokens.densityMinHit);
    }

    function test_aDashPicksItsPage() {
        tc.picks = [];
        const d = dashes(pager);
        mouseClick(d[3].parent);
        compare(tc.picks, [3]);
        compare(d[2].parent.Accessible.name, "Featured 3 of 4");
        verify(d[1].parent.Accessible.selected);
        verify(d[1].parent.height >= Tokens.densityMinHit, "a target of density.minHit");
    }

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    // Q-53's sites draw the shared line, each with a number, a length or a word beside it. Their behaviour: tst_storemain
    // (the page's loading line), tst_filessidebar (the spring wait), tst_appspanel (the pages), tst_controlsmisc and tst_onfill
    // (the progress bar and the slider); the Dock's needs the shell (nested pass).
    function test_theSitesDrawTheHorizonLine() {
        const dock = read("shell/dock/Dock.qml");
        const line = read("shell/dock/ProgressLine.qml");
        verify(/HorizonProgress \{\s*objectName: "dockProgressLine"/.test(line) && (dock.match(/ProgressLine \{/g) || []).length === 2, "the Dock's progress under an app's and a folder's icon");
        verify(/progressText/.test(dock) && /tile\.progressText, attentive/.test(dock), "its percentage in the tile's name");
        verify(/HorizonPager \{\s*id: pager/.test(read("shell/apps/AppsWindow.qml")), "the Apps panel's pages");
        verify(/HorizonProgress \{\s*id: pageLoading/.test(read("apps/store/qml/Main.qml")), "the Store's page loading");
        verify(/HorizonPager \{\}/.test(read("apps/store/qml/CarouselPager.qml")), "the Store's carousels");
        for (const f of ["FileList", "IconView", "ColumnView", "Sidebar", "TabBar"])
            verify(/HorizonProgress \{\s*objectName: "springLine"/.test(read("apps/files/qml/" + f + ".qml")), "Files' spring wait in " + f);
        verify(/contentItem: HorizonProgress/.test(read("ui/Grassfield/Ui/ProgressBar.qml")), "the progress bar");
    }

    function test_aSinglePageShowsNoPager() {
        pager.count = 1;
        verify(!pager.visible);
        pager.count = 4;
        verify(pager.visible);
    }
}
