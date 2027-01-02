pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/whatsnew"
import "../../shell/whatsnew/WhatsNewLogic.js" as Logic

// What's New (cahier des charges section 6.11, R-5.3.2, R-7.2, R-7.3, R-8.3; ADR-0033 d.8; docs/specs/updates.md U40): after
// an update, a window presents the signed notes of the version now running in the one alert form (AlertFrame: the symbol, the
// bold title, the version, three new things, Continue; UI audit 2026-12-09, 5.8), once; absent or invalid notes, no window. The
// rules of shell/whatsnew/WhatsNewLogic.js, the alert offscreen (WhatsNewPanel.qml: its words, keys, screen reader names, the
// alert's entrance and the fade) and the wiring of the parts that need Quickshell
// (WhatsNew.qml, WhatsNewWindow.qml), read from the source. Test names state the user-visible rule.
// Run with QML_XHR_ALLOW_FILE_READ=1 (the source checks read files).
TestCase {
    id: testCase
    name: "WhatsNew"
    when: windowShown
    width: 800
    height: 700
    visible: true

    readonly property string en: "Windows sprout as they open.\n\n- Alerts ring with Grassfield's own sounds.\n2. What's New shows once after an update.\nA fourth line that is not shown."
    readonly property string fr: "Les fenêtres poussent à l'ouverture.\nLes alertes sonnent avec les sons de Grassfield.\nQuoi de neuf s'affiche une fois après une mise à jour."

    function display(v) {
        return SoftwareUpdateLogic.displayVersion(v);
    }

    function rel(version, notes) {
        return {version: version, date: "2026-12-01", notes: notes || {en: testCase.en, fr: testCase.fr}};
    }

    // A successful answer of the checker that offers `available` (the shape software-update.json keeps, ADR-0033 d.7).
    function offer(available, notes, installed) {
        return {version: 1, state: "available", channel: "stable", checkedAt: "2026-12-01T10:00:00Z",
            grassfield: {installed: installed || "1.0.0-1", available: available, notes: notes, notesError: notes.length > 0 ? null : "unavailable"}};
    }

    function upToDate(installed) {
        return {version: 1, state: "up-to-date", channel: "stable", checkedAt: "2026-12-02T10:00:00Z",
            grassfield: {installed: installed, available: null, notes: [], notesError: null}};
    }

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    // ---- the notes and when they show (WhatsNewLogic.js) ----

    function test_threeNewThingsFromTheFirstLinesThatSaySomething() {
        compare(Logic.items(testCase.en), ["Windows sprout as they open.", "Alerts ring with Grassfield's own sounds.", "What's New shows once after an update."]);
        compare(Logic.items("  one  \n\n"), ["one"], "fewer lines: fewer things");
        compare(Logic.items("\n \n"), []);
        compare(Logic.items(null), []);
        const long = Logic.items(new Array(200).join("word "))[0];
        verify(long.length <= Logic.MAX_ITEM && long.endsWith("…"), "a very long line is cut at a word: " + long.length);
        // Cut in code points: an astral character at the cut is kept whole or dropped whole, never half a pair.
        const leafy = Logic.items("x".repeat(Logic.MAX_ITEM - 2) + "\u{1F33F}".repeat(10))[0];
        verify([...leafy].length <= Logic.MAX_ITEM, "at most MAX_ITEM characters");
        const before = leafy.charCodeAt(leafy.length - 2);
        verify(before < 0xd800 || before > 0xdbff, "no lone high surrogate before the ellipsis");
        compare(leafy, "x".repeat(Logic.MAX_ITEM - 2) + "\u{1F33F}" + "…");
    }

    // ADR-0033 d.8: control characters (but the line feed) and the bidirectional formatting characters never reach the window,
    // from the checker's answer or from whats-new.json, which any program of the user can write.
    function test_storedTextsAreFilteredAsTheCheckerFiltersThem() {
        const hostile = "- Pay \u202Etxt.exe\u202C\u0007\u061C now\r\n- Second\tline";
        const r = Logic.release({version: "1.0.2-1", date: "2026-12-01", notes: {en: hostile, fr: "\u2066\u0001"}});
        compare(r.notes.en, "- Pay txt.exe now\n- Secondline");
        compare(r.notes.fr, undefined, "a text that is nothing but unsafe characters is no text");
        compare(Logic.release({version: "1.0.2-1", date: "2026-12-01", notes: {en: "\u0007\u200F"}}), null);
        const state = {version: 1, seen: "", pending: {version: "1.0.2-1", date: "2026-12-01", notes: {en: hostile}}};
        compare(Logic.parse(JSON.stringify(state)).pending.notes.en, "- Pay txt.exe now\n- Secondline", "the state file is read through it");
        compare(Logic.items(Logic.parse(JSON.stringify(state)).pending.notes.en), ["Pay txt.exe now", "Secondline"]);
    }

    function test_theNotesOfTheReleaseOfferedAreKeptUntilItRuns() {
        let s = Logic.capture(Logic.empty(), offer("1.0.1-1", [rel("1.0.1-1")]), display);
        compare(s.pending.version, "1.0.1-1");
        compare(Logic.due(s, "1.0.0", "en", display), null, "not before the update");
        // The check right after the update finds nothing to offer: the notes stay.
        const after = Logic.capture(s, upToDate("1.0.1-1"), display);
        verify(after === s, "an answer that offers no release changes nothing");
        const view = Logic.due(after, "1.0.1", "en", display);
        compare(view.version, "1.0.1");
        compare(view.items.length, 3);
        compare(view.items[0], "Windows sprout as they open.");
    }

    function test_presentedOnceThenNeverAgain() {
        const s = Logic.capture(Logic.empty(), offer("1.0.1-1", [rel("1.0.1-1")]), display);
        const done = Logic.presented(s, "1.0.1");
        compare(done.seen, "1.0.1");
        compare(done.pending, null);
        compare(Logic.due(done, "1.0.1", "en", display), null);
        // The software-update file may still hold the answer from before the update: it is not presented a second time.
        const again = Logic.capture(done, offer("1.0.1-1", [rel("1.0.1-1")]), display);
        compare(again.pending, null);
        compare(Logic.due(again, "1.0.1", "en", display), null);
    }

    function test_absentOrInvalidNotesShowNothing() {
        // The checker refused the notes (unsigned, a rogue key, too large: notesError, no notes).
        compare(Logic.capture(Logic.empty(), offer("1.0.1-1", []), display).pending, null);
        // Notes of another release only.
        compare(Logic.capture(Logic.empty(), offer("1.0.2-1", [rel("1.0.1-1")]), display).pending, null);
        // Malformed: no English, a bad version, a bad date, an empty text.
        for (const bad of [{version: "1.0.1-1", date: "2026-12-01", notes: {fr: "x"}}, {version: "1.0.1", date: "2026-12-01", notes: {en: "x"}},
                           {version: "1.0.1-1", date: "1 Dec", notes: {en: "x"}}, {version: "1.0.1-1", date: "2026-12-01", notes: {en: " \n "}}])
            compare(Logic.capture(Logic.empty(), offer(bad.version, [bad]), display).pending, null, JSON.stringify(bad));
        // A newer offer with invalid notes drops what an older offer left.
        const s = Logic.capture(Logic.empty(), offer("1.0.1-1", [rel("1.0.1-1")]), display);
        compare(Logic.capture(s, offer("1.0.2-1", []), display).pending, null);
        // No answer yet, or no Grassfield in it.
        const e = Logic.empty();
        verify(Logic.capture(e, null, display) === e);
        verify(Logic.capture(e, {version: 1, state: "not-set-up"}, display) === e);
    }

    function test_theLastSuccessfulCheckIsTheOneRead() {
        // A failed check keeps the last success as `previous` (ADR-0033 d.6): its notes still count.
        const file = {version: 1, state: "failed", error: "offline", previous: offer("1.0.1-1", [rel("1.0.1-1")])};
        const s = Logic.capture(Logic.empty(), SoftwareUpdateLogic.lastSuccess(file), display);
        compare(s.pending.version, "1.0.1-1");
    }

    function test_theVersionIsTheOnePeopleRead() {
        const s = Logic.capture(Logic.empty(), offer("1.0.0rc10-1", [rel("1.0.0rc10-1")], "1.0.0rc9-1"), display);
        compare(Logic.due(s, "1.0.0-rc10", "en", display).version, "1.0.0-rc10");
        compare(Logic.due(s, "1.0.0-rc9", "en", display), null);
        // A rebuild of the version running (a new pkgrel) brings nothing new to present.
        const seen = Logic.presented(s, "1.0.0-rc10");
        compare(Logic.capture(seen, offer("1.0.0rc10-2", [rel("1.0.0rc10-2", {en: "Rebuilt for Hyprland 0.56.3"})], "1.0.0rc10-1"), display).pending, null);
    }

    function test_frenchWhenTheSessionIsFrenchAndTheReleaseHasIt() {
        const s = Logic.capture(Logic.empty(), offer("1.0.1-1", [rel("1.0.1-1")]), display);
        compare(Logic.due(s, "1.0.1", "fr_FR", display).items[0], "Les fenêtres poussent à l'ouverture.");
        const onlyEn = Logic.capture(Logic.empty(), offer("1.0.1-1", [rel("1.0.1-1", {en: testCase.en})]), display);
        compare(Logic.due(onlyEn, "1.0.1", "fr", display).items[0], "Windows sprout as they open.");
    }

    function test_theStateFileIsReadStrictly() {
        const s = Logic.capture(Logic.empty(), offer("1.0.1-1", [rel("1.0.1-1")]), display);
        const back = Logic.parse(Logic.serialize(s));
        compare(back, s);
        for (const text of ["", "{", "[]", "{\"version\":2}", null])
            compare(Logic.parse(text), Logic.empty(), String(text));
        compare(Logic.parse("{\"version\":1,\"seen\":\"1.0.1\\n\",\"pending\":null}").seen, "", "a seen version with a line break");
        const tooLong = {version: 1, seen: "", pending: rel("1.0.2-1", {en: new Array(Logic.MAX_TEXT + 2).join("x")})};
        compare(Logic.parse(JSON.stringify(tooLong)).pending, null);
    }

    // Characters are counted as the checker counts them, in code points: notes of MAX_TEXT code points written with astral
    // characters (two UTF-16 units each) are kept, one code point more is not; and the state file that holds two such texts,
    // escaped by JSON, reads back whole.
    function test_textsAreCountedInCodePoints() {
        const leaf = "\u{1F33F}";
        const full = new Array(Logic.MAX_TEXT + 1).join(leaf);
        compare(Logic.codePoints(leaf), 1, "an astral character is one");
        compare(Logic.codePoints(full), Logic.MAX_TEXT);
        verify(full.length > Logic.MAX_TEXT, "more UTF-16 units than the limit");
        const kept = Logic.release({version: "1.0.2-1", date: "2026-12-01", notes: {en: full, fr: full}});
        verify(kept !== null, "MAX_TEXT code points are kept");
        compare(kept.notes.fr, full);
        compare(Logic.release({version: "1.0.2-1", date: "2026-12-01", notes: {en: full + leaf}}), null);
        // (A quote: JSON.stringify escapes it, and the checker's filter keeps it.)
        const quoted = new Array(Logic.MAX_TEXT + 1).join("\"");
        const state = {version: 1, seen: "1.0.1", pending: {version: "1.0.2-1", date: "2026-12-01", notes: {en: quoted, fr: quoted}}};
        const text = JSON.stringify(state);
        verify(text.length > 4 * Logic.MAX_TEXT, "escaped beyond the old cap");
        compare(Logic.parse(text).seen, "1.0.1", "the state survives");
        compare(Logic.parse(text).pending.notes.en, quoted);
    }

    // ---- the panel ----

    Component {
        id: panelComponent
        Item {
            id: host

            readonly property var panel: loader.item
            property int continues: 0
            property real topScale: 0

            width: testCase.width
            height: testCase.height

            Loader {
                id: loader
                anchors.centerIn: parent
                source: Qt.resolvedUrl("../../shell/whatsnew/WhatsNewPanel.qml")
            }

            Connections {
                target: loader.item
                ignoreUnknownSignals: true

                function onContinued() {
                    host.continues++;
                }

                function onScaleChanged() {
                    host.topScale = Math.max(host.topScale, (loader.item as Item).scale);
                }
            }

            // The alert's own frame grows from motion.alertFrom (AlertFrame's entrance): its smallest and largest scale.
            property real lowScale: 2
            property real highScale: 0
            Connections {
                target: host.panel ? host.panel.frameItem : null
                ignoreUnknownSignals: true

                function onScaleChanged() {
                    host.lowScale = Math.min(host.lowScale, host.panel.frameItem.scale);
                    host.highScale = Math.max(host.highScale, host.panel.frameItem.scale);
                }
            }
        }
    }

    // The window's way: the notes are there from the window's creation.
    Component {
        id: createdWithNotes

        Item {
            id: win
            property var lastView: null
            property alias panel: made
            width: 800
            height: 600

            WhatsNewPanel {
                id: made
                items: win.lastView ? win.lastView.items : []
                all: win.lastView ? win.lastView.all : []
                maxListHeight: win.height / 2
            }

            Component.onCompleted: win.lastView = {items: ["One.", "Two.", "Three."], all: ["One.", "Two.", "Three.", "Four."]}
        }
    }

    function test_theNotesThereFromTheStartMakeNoBindingLoop() {
        failOnWarning(/Binding loop/);
        const host = createTemporaryObject(createdWithNotes, testCase);
        verify(host.panel.hasMore);
        const more = find(host.panel, i => i.Accessible.role === Accessible.Button && i.text === "Show All");
        const row = more.parent;
        verify(more.visible && more.width > 0 && row.implicitHeight >= more.height, "the row is laid out");
    }

    function makePanel(reduce) {
        Appearance.reduceMotion = reduce === true;
        const host = createTemporaryObject(panelComponent, testCase);
        verify(host !== null);
        tryVerify(() => host.panel !== null);
        host.panel.version = "1.0.1";
        host.panel.items = Logic.items(testCase.en);
        host.panel.forceActiveFocus();
        return host;
    }

    function cleanup() {
        Appearance.reduceMotion = false;
    }

    function find(item, pred) {
        if (pred(item))
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const r = find(item.children[i], pred);
            if (r)
                return r;
        }
        return null;
    }

    function test_theAlertFormWithItsTitleTheVersionAndTheNewThings() {
        const host = makePanel();
        const p = host.panel;
        const heading = find(p, i => i.Accessible.role === Accessible.Heading);
        verify(heading !== null, "a title");
        compare(heading.text, "What’s New");
        compare(heading.font.family, Appearance.fontFamily, "the alert's title: never a heading role (design-system 12.10)");
        compare(heading.font.weight, Tokens.typographyTitleWeight, "the title weight (700 is the menu bar's app name only, T5)");
        verify(find(p, i => i.text === "Grassfield 1.0.1") !== null, "the version");
        for (const thing of host.panel.items)
            verify(find(p, i => i.Accessible.role === Accessible.ListItem && i.Accessible.name === thing) !== null, thing);
        const button = find(p, i => i.Accessible.role === Accessible.Button && i.visible);
        compare(button.text, "Continue");
        compare(p.Accessible.role, Accessible.Dialog);
        compare(p.Accessible.name, "What’s New");
        compare(p.Accessible.description, "Grassfield 1.0.1");
        compare(p.width, Tokens.panelAlertWidth, "the alert's width");
        const material = p.surface;
        compare(material.mistClass, "panel", "Highland Mist, panel class");
        compare(material.elevation, "alert");
        compare(material.radius, Tokens.radiusAlert, "the alert's corner");
        compare(p.cornerRadius, Tokens.radiusAlert);
        verify(find(p, i => i.name === "sparkle") !== null, "the subject's symbol in the alert's symbol frame");
        verify(find(p, i => i.name === "grassfield-logo" || i.isGrassfieldMark === true) === null, "not the Grassfield mark (ADR-0040 IQ-B1 B: its few places)");
        verify(find(p, i => i.gap === Tokens.controlAlertButtonGap && i.stacked !== undefined) !== null, "the alert's buttons (AlertButtons)");
    }

    function test_continueByTheButtonReturnOrEscape() {
        const host = makePanel();
        const button = find(host.panel, i => i.Accessible.role === Accessible.Button && i.visible);
        verify(button.activeFocus, "Continue has the keyboard when the window opens");
        verify(!button.visualFocus, "and no ring: the ring is for the keyboard only (R-8.3)");
        keyClick(Qt.Key_Return);
        compare(host.continues, 1);
        keyClick(Qt.Key_Space);
        compare(host.continues, 2);
        keyClick(Qt.Key_Escape);
        compare(host.continues, 3);
        mouseClick(button);
        compare(host.continues, 4);
    }

    // A1-16: every line whole, and the lines past the third one press away.
    function test_noLineIsCutAndShowAllListsTheRest() {
        const long = "A new thing told in a sentence far too long for its place, ".repeat(6).trim();
        const notes = [long, "Second.", "Third.", "Fourth.", "Fifth."].join("\n");
        let s = Logic.capture(Logic.empty(), {grassfield: {available: "1.0.1-1", notes: [{version: "1.0.1-1", date: "2026-12-24", notes: {en: notes}}]}}, display);
        const view = Logic.due(s, "1.0.1", "en", display);
        compare(view.items.length, 3);
        compare(view.all.length, 5);
        const host = makePanel();
        const p = host.panel;
        p.items = view.items;
        compare(p.hasMore, false, "no more lines, no Show All");
        p.all = view.all;
        verify(p.hasMore);
        const text = find(p, i => i.text === long && i.lineCount !== undefined);
        verify(text !== null && text.lineCount > 4 && !text.truncated, "the whole sentence: " + (text ? text.lineCount : 0) + " lines");
        const more = find(p, i => i.Accessible.role === Accessible.Button && i.text === "Show All");
        verify(more.visible);
        more.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(host.continues, 0, "Return on Show All does not close the window");
        verify(find(p, i => i.Accessible.role === Accessible.ListItem && i.Accessible.name === "Fifth.") !== null);
        tryCompare(more, "visible", false);
        verify(find(p, i => i.Accessible.role === Accessible.Button && i.visible).activeFocus, "Continue has the keyboard again");
        // A list too tall for the display scrolls: with the arrows too.
        p.maxListHeight = 100;
        const list = find(p, i => i.contentY !== undefined);
        compare(list.height, 100);
        keyClick(Qt.Key_Down);
        verify(list.contentY > 0);
        keyClick(Qt.Key_Up);
        compare(list.contentY, 0);
    }

    // A simple alert, not a sprout (R-7.2): it enters as every alert, from motion.alertFrom (96 %) while it fades in, with no
    // overshoot; it leaves by a fade, without shrinking.
    function test_itEntersAsAnAlertThenFadesOut() {
        const host = makePanel();
        const p = host.panel;
        compare(p.opacity, 0, "nothing shows before the host shows it");
        host.lowScale = 2;
        host.highScale = 0;
        p.shown = true;
        compare(p.opacity, 1, "one fade in, the alert's own");
        tryCompare(p, "settled", true, Tokens.motionNormal * 6);
        verify(Math.abs(host.lowScale - Tokens.motionAlertFrom) < 1e-6, "from motion.alertFrom: " + host.lowScale);
        verify(host.highScale <= 1, "no overshoot: " + host.highScale);
        compare(p.scale, 1, "the panel itself never grows");
        p.shown = false;
        compare(p.frameItem.scale, 1, "leaving, it does not shrink back");
        tryCompare(p, "opacity", 0, Tokens.motionNormal * 4);
    }

    function test_reduceMotionIsAFadeInPlace() {
        const host = makePanel(true);
        const p = host.panel;
        host.lowScale = 2;
        host.highScale = 0;
        p.shown = true;
        tryCompare(p, "settled", true, Tokens.motionReducedMax * 6);
        verify(host.lowScale >= 1 && host.highScale <= 1, "no growth under Reduce Motion (R-7.3)");
    }

    // ---- the wiring that needs Quickshell (read from the source) ----

    function test_theWindowShowsOnlyWhatTheCheckerVerified() {
        const c = read("shell/whatsnew/WhatsNew.qml");
        verify(c.indexOf("Logic.capture(root.record, SoftwareUpdateLogic.lastSuccess(SoftwareUpdate.file), SoftwareUpdateLogic.displayVersion)") >= 0,
               "the notes come from the checker's answer (ADR-0033 d.8), never from elsewhere");
        verify(c.indexOf("Logic.due(root.record, root.running, root.language, SoftwareUpdateLogic.displayVersion)") >= 0);
        verify(c.indexOf("property string running: SystemInfo.grassfieldVersion") >= 0, "the version that runs");
        verify(/readonly property bool shown: root\.view !== null && root\.settled && !root\.held/.test(c), "not over the lock or a sheet, not before the session settled");
        verify(c.indexOf("readonly property bool held: root.locked || root.securitySheet") >= 0, "held by the lock and by a security sheet");
        verify(c.indexOf("onTriggered: root.settled = !root.held") >= 0, "settles again once both have gone");
        verify(c.indexOf("Mode.stateDir + \"/whats-new.json\"") >= 0 && c.indexOf("install -m 600") >= 0, "its own state file, 0600");
        verify(c.indexOf("grassfield-update-check") >= 0 && c.indexOf("pw-play") < 0 && c.indexOf("gpgv") < 0, "it verifies nothing itself and plays no sound");
    }

    function test_theWindowTakesTheKeyboardAndGivesItBack() {
        const w = read("shell/whatsnew/WhatsNewWindow.qml");
        verify(w.indexOf("WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None") >= 0);
        verify(w.indexOf("FocusReturn.opened(\"whatsnew\")") >= 0 && w.indexOf("FocusReturn.closed(\"whatsnew\", true)") >= 0);
        verify(w.indexOf("KeyboardRelease") >= 0);
        verify(/BackgroundEffect\.blurRegion: panel\.surface\.blurActive/.test(w), "Mist: the compositor blurs under the panel");
        const s = read("shell/shell.qml");
        verify(/WhatsNew \{\s*language: root\.language\s*locked: SessionState\.locked\s*securitySheet: SessionState\.securityKeyboard \|\| SessionState\.authorizing\s*\}/.test(s),
               "shell.qml builds it with the language, the lock and the security sheets (the capture toolbar's rule)");
    }
}
