import QtQuick
import QtTest
import Grassfield.Ui
import "../../ui/Grassfield/Ui/Artwork.js" as Artwork
import "../../ui/Grassfield/Ui/Hills.js" as HillsLogic
import "../../shell/services/BarToneLogic.js" as BarToneLogic
import "../../shell/dock/Indicators.js" as Indicators

// The Grassfield hills as pictures (ADR-0131): every file there and read, what was measured of them (HillsSeen.js) true of the pixels,
// the menu bar's text and the Dock's line readable on all eight, and the moving layers the same picture at their start.
TestCase {
    id: testCase
    name: "Hills"
    width: 640
    height: 400
    visible: true
    when: windowShown

    function variants() {
        const out = [];
        for (const phase of ["dawn", "day", "evening", "night"])
            for (const set of ["light", "dark"])
                out.push(phase + "." + set);
        return out;
    }

    Component {
        id: hillsComponent
        GrassfieldHills {
            variant: "day.light"
            width: 320
            height: 180
        }
    }
    Component {
        id: artComponent
        GrassfieldArtwork {
            width: 320
            height: 180
        }
    }

    function test_thePictureCoversAndKeepsItsFoot() {
        for (const [w, h] of [[1920, 1080], [1366, 768], [1920, 1200], [3440, 1440], [1080, 1920]]) {
            const f = HillsLogic.frame(w, h);
            verify(f.x <= 1e-9 && f.y <= 1e-9 && f.x + f.width >= w - 1e-9, w + " x " + h);
            fuzzyCompare(f.y + f.height, h, 1e-6, "the land is never cut");
            fuzzyCompare(f.x + f.width / 2, w / 2, 1e-6, "centred");
            fuzzyCompare(f.width / f.height, 16 / 9, 1e-9);
        }
        compare(HillsLogic.file("day.light", 200), {name: "hills/day-light-small.webp", width: 640});
        compare(HillsLogic.file("day.dark", 641), {name: "hills/day-dark.webp", width: 1280});
        compare(HillsLogic.file("day.dark", 1920), {name: "hills/day-dark.webp", width: 1920});
        compare(HillsLogic.file("night.dark", 3840), {name: "hills/night-dark.webp", width: 2560});
        compare(HillsLogic.grid("noon.light", 16, 10, 1366, 768, false), null);
        compare(HillsLogic.strip("noon.light", 1366, 768, 24, false), null);
    }

    // Both files of each hour and appearance, at their sizes, read at once: no first frame without its hills.
    function test_everyPictureIsThere() {
        for (const v of variants()) {
            verify(HillsLogic.known(v), v);
            for (const [width, expected] of [[320, 640], [1920, 1920]]) {
                const item = createTemporaryObject(hillsComponent, testCase, {variant: v, width: width, height: width * 9 / 16});
                const still = findChild(item, "still");
                compare(still.status, Image.Ready, v + " at " + width + ", without waiting");
                compare(still.implicitWidth, expected, v);
                verify(!item.failed);
            }
        }
        const item = createTemporaryObject(hillsComponent, testCase, {variant: "day.light", active: false});
        compare(findChild(item, "still").status, Image.Null, "not active: nothing is read");
        item.active = true;
        compare(findChild(item, "still").status, Image.Ready);
    }

    // Nothing but the eight names gives a file, on the lock too.
    function test_noOtherNameGivesAFile_data() {
        return ["", "evening", "evening.darker", "../evening.dark", "constructor", "__proto__", "toString"].map(v => ({tag: v === "" ? "empty" : v, variant: v}));
    }
    function test_noOtherNameGivesAFile(d) {
        verify(!HillsLogic.known(d.variant));
        compare(HillsLogic.look(d.variant), null);
        const item = createTemporaryObject(hillsComponent, testCase, {variant: d.variant, width: 320, height: 180});
        compare(String(findChild(item, "still").source), "");
    }

    // The lock reads its picture ahead, outside any window (LockStill.qml): the file and the size the lock surface then asks for.
    function test_readAheadForTheLock() {
        const ahead = createTemporaryObject(hillsComponent, null, {variant: "evening.dark", width: 1536, height: 960, pixelRatio: 1.25, asynchronous: true, visible: false});
        const shown = createTemporaryObject(hillsComponent, testCase, {variant: "evening.dark", width: 1536, height: 960, pixelRatio: 1.25});
        const a = findChild(ahead, "still"), b = findChild(shown, "still");
        compare(a.source, b.source);
        compare(a.sourceSize, b.sourceSize);
        compare(b.sourceSize.width, 2560);
        tryCompare(a, "status", Image.Ready);
        // A variant without a picture reads nothing.
        ahead.variant = "";
        compare(a.status, Image.Null);
    }

    // What the desktop is told of the light holds the pixels: a cell's range every pixel of it, on a 16:9, a 16:10 and a wide output.
    function test_theMeasuresHoldThePixels() {
        for (const v of variants()) {
            for (const [w, h] of [[320, 180], [320, 200], [320, 134]]) {
                const item = createTemporaryObject(artComponent, testCase, {variant: v, width: w, height: h});
                const grid = item.luminanceGrid(Tokens.mistGridColumns, Tokens.mistGridRows, w, h);
                const shot = grabImage(item);
                let out = 0, seen = 0;
                for (let y = 2; y < h; y += 4) {
                    for (let x = 2; x < w; x += 4) {
                        const c = shot.pixel(x, y);
                        const l = GlassTint.luminance([c.r, c.g, c.b]);
                        const i = Math.floor(y * grid.rows / h) * grid.cols + Math.floor(x * grid.cols / w);
                        seen++;
                        if (l < grid.min[i] - 0.03 || l > grid.max[i] + 0.03)
                            out++;
                    }
                }
                // (The measure is taken on means of 20 x 20 of the picture's pixels; a grabbed one is a single blade or star.)
                verify(out <= seen * 0.01, v + " on " + w + " x " + h + ": " + out + " of " + seen + " pixels outside their cell's range");
                item.destroy();
            }
        }
    }

    // Gate A2: the bar's text at 4.5:1 or more on every picture, where the clouds left it or anywhere else, without the band on 16:9, 16:10
    // and upright outputs; a wide output may ask for the band, as a photograph does (BarTone.reportStrip).
    function test_theBarReadsOnEveryPicture() {
        for (const v of variants()) {
            for (const moved of [false, true]) {
                for (const [w, h] of [[1366, 768], [1536, 864], [1920, 1080], [1440, 900], [2560, 1600], [1080, 1920]]) {
                    const s = HillsLogic.strip(v, w, h, Tokens.menubarHeight, moved).all;
                    const tone = BarToneLogic.stripTone(s.p5, s.p95, "", Tokens.menubarToneNeededContrast, Tokens.menubarToneMargin);
                    verify(!tone.assist, v + " on " + w + " x " + h + (moved ? ", moved" : "") + ": " + tone.best);
                }
            }
            // The dark appearance keeps light text, the light one dark text, but for the night.
            const s = HillsLogic.strip(v, 1920, 1080, Tokens.menubarHeight, false).all;
            const tone = BarToneLogic.stripTone(s.p5, s.p95, "", Tokens.menubarToneNeededContrast, Tokens.menubarToneMargin).tone;
            compare(tone, v === "night.light" || v.endsWith(".dark") ? "light" : "dark", v);
        }
    }

    function test_theDockLineHasItsInkEverywhere() {
        const light = String(Tokens.colorBrand.surface), deep = String(Tokens.colorBrand.forest);
        const lum = c => GlassTint.luminance(GlassTint.channels(c));
        for (const v of variants()) {
            const grid = HillsLogic.grid(v, Tokens.mistGridColumns, Tokens.mistGridRows, 1366, 768, false);
            const r = GlassTint.gridRange(grid, Qt.rect(330, 750, 700, 18), 0);
            const ink = Indicators.inkOver(r.lumMin, r.lumMax, v.endsWith(".dark"), light, deep);
            verify(Indicators.worstRatio(lum(ink), r.lumMin, r.lumMax) >= 3, v + ": " + ink + " " + Indicators.worstRatio(lum(ink), r.lumMin, r.lumMax));
        }
    }

    // Moved: a cell may take any value of its row, so every range only widens.
    function test_movedOnlyWidens() {
        for (const v of variants()) {
            const a = HillsLogic.grid(v, 16, 10, 1920, 1080, false), b = HillsLogic.grid(v, 16, 10, 1920, 1080, true);
            for (let i = 0; i < a.min.length; i++)
                verify(b.min[i] <= a.min[i] && b.max[i] >= a.max[i], v + " cell " + i);
            const s = HillsLogic.strip(v, 1920, 1080, 24, false).all, m = HillsLogic.strip(v, 1920, 1080, 24, true).all;
            verify(m.p5 <= s.p5 && m.p95 >= s.p95, v);
        }
        const seen = HillsLogic.seenOn("day.light", 1920, 1080, 24, false);
        verify(seen.range.lumMin < seen.strip.all.p5 && seen.range.lumMax >= seen.strip.all.p95);
        fuzzyCompare(GlassTint.luminance(GlassTint.channels(seen.low)), seen.strip.all.p5, 0.01);
        fuzzyCompare(GlassTint.luminance(GlassTint.channels(seen.high)), seen.strip.all.p95, 0.01);
    }

    // Qt binds a texture by the name qsb leaves it: a name GLSL has for itself is changed (`noise` to `_noise`), and that texture is never
    // bound, so what showed was whatever had been read last.
    function test_noLayerHasANameOfGlsls() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../ui/Grassfield/Ui/shaders/hills.frag"), false);
        xhr.send();
        const names = xhr.responseText.match(/uniform sampler2D \w+;/g).map(m => m.slice(18, -1));
        compare(names, ["land", "sky", "clouds", "mist", "depth", "grain"]);
    }

    // The lock and the login screen draw this file: whatever it reads is the package's own, by a name written here or by one of the eight.
    function test_everySourceIsThePackages() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../ui/Grassfield/Ui/GrassfieldHills.qml"), false);
        xhr.send();
        const sources = xhr.responseText.match(/^\s*(source|fragmentShader|vertexShader): .*$/gm).map(l => l.trim());
        compare(sources, [
            'source: root.active && root.width > 0 && root.height > 0 && Hills.known(root.variant) ? Qt.resolvedUrl(root.file.name) : ""',
            'source: Qt.resolvedUrl("hills/" + part)',
            'fragmentShader: Qt.resolvedUrl("shaders/hills.frag.qsb")'
        ]);
        compare(xhr.responseText.match(/^\s*part: .*$/gm).map(l => l.trim()), ['part: hills.hour + "-land.webp"', 'part: hills.hour + "-sky.webp"', 'part: hills.hour + "-clouds.webp"', 'part: hills.hour + "-mist.webp"', 'part: "depth.png"', 'part: "noise.png"']);
        for (const v of variants())
            verify(/^hills\/[a-z]+-(light|dark)(-small)?\.webp$/.test(HillsLogic.file(v, 1920).name), v);
    }

    // Without shaders the picture stays: its layers would show nothing (the security review of 2027-01-02).
    function test_withoutShadersThePictureStays() {
        if (GraphicsInfo.api !== GraphicsInfo.Software)
            skip("this renderer has shaders");
        const item = createTemporaryObject(hillsComponent, testCase, {variant: "day.light", width: 320, height: 180, moving: true, playing: true});
        wait(300);
        verify(!item.movingNow);
        compare(findChild(item, "layers").item, null);
        compare(findChild(item, "still").opacity, 1);
    }

    // The layers take over from the still picture without a jump, then move; a host that does not move reads none of them.
    function test_theLayersStartAsTheStillPicture() {
        const still = createTemporaryObject(hillsComponent, testCase, {variant: "evening.light", width: 480, height: 270});
        verify(!still.movingNow);
        compare(findChild(still, "layers").item, null);
        if (GraphicsInfo.api === GraphicsInfo.Software)
            skip("no shader on the software renderer");
        const before = grabImage(still);
        for (const v of variants()) {
            const item = createTemporaryObject(hillsComponent, testCase, {variant: v, width: 480, height: 270});
            const a = grabImage(item);
            item.moving = true;
            tryVerify(() => item.movingNow, 10000, v + ": the six layers are read");
            const b = grabImage(item);
            // By patches of 30 x 30: at this size a blade of grass is less than a pixel, and the two are made smaller in two ways.
            let worst = 0, sum = 0;
            for (let y0 = 0; y0 < 270; y0 += 30) {
                for (let x0 = 0; x0 < 480; x0 += 30) {
                    const d = [0, 0, 0];
                    for (let y = y0 + 1; y < y0 + 30; y += 4) {
                        for (let x = x0 + 1; x < x0 + 30; x += 4) {
                            const p = a.pixel(x, y), q = b.pixel(x, y);
                            d[0] += (p.r - q.r) / 64;
                            d[1] += (p.g - q.g) / 64;
                            d[2] += (p.b - q.b) / 64;
                        }
                    }
                    const off = Math.max(...d.map(Math.abs));
                    worst = Math.max(worst, off);
                    sum += off / 144;
                }
            }
            verify(sum < 0.03 && worst < 0.12, v + ": the two differ by " + sum + ", at most " + worst);
            item.motionMs = 120000;
            compare(findChild(item, "still").opacity, 0);
            const c = grabImage(item);
            let moved = 0;
            for (let x = 3; x < 480; x += 9)
                moved += Math.abs(c.pixel(x, 60).g - b.pixel(x, 60).g);
            verify(moved > 0.1, v + ": the clouds did not move: " + moved);
            item.destroy();
        }
        verify(before !== null);
        // While it plays the still goes away softly.
        const played = createTemporaryObject(hillsComponent, testCase, {variant: "day.light", moving: true, playing: true});
        tryVerify(() => played.movingNow, 10000);
        verify(findChild(played, "still").opacity > 0);
        tryCompare(findChild(played, "still"), "opacity", 0, Tokens.wallpaperCrossfadeMs * 3);
    }
}
