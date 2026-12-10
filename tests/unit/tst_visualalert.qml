import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/services/VisualAlertLogic.js" as VisualAlertLogic

// The visual alert (cahier des charges section 11 and section 13, Q-27; docs/specs/osd.md § Visual alert): a setting of
// Accessibility, off by default; when on, every alert bell lights the active display's edge in Highland Mist, motion.fast in
// and motion.normal out (a fade of at most 100 ms each under Reduce Motion), never more than three flashes a second (WCAG
// 2.3.1). The rule is VisualAlertLogic.js; the window and the wiring are read as source (a shell surface needs a compositor).
// Test names state the user-visible rule. Run with QML_XHR_ALLOW_FILE_READ=1.
TestCase {
    id: testCase
    name: "VisualAlert"

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    function test_itIsOffByDefault() {
        compare(SettingsContract.ALL_DEFAULTS["accessibility.visualAlert"], false);
        compare(JSON.parse(read("config/defaults/grassfield.json")).accessibility.visualAlert, false);
        const key = JSON.parse(read("config/schema/grassfield.schema.json")).properties.accessibility.properties.visualAlert;
        compare(key.type, "boolean");
        compare(SettingsContract.validate("accessibility.visualAlert", "yes") !== "", true, "only a boolean");
    }

    function test_onlyWithTheSettingOn() {
        verify(!VisualAlertLogic.allowed(false, -1, 0, Tokens.osdAlertMinIntervalMs));
        verify(!VisualAlertLogic.allowed("true", -1, 0, Tokens.osdAlertMinIntervalMs), "only an exact true");
        verify(VisualAlertLogic.allowed(true, -1, 0, Tokens.osdAlertMinIntervalMs));
    }

    // WCAG 2.3.1: a burst of bells (a terminal ringing every 10 ms for 3 s) never flashes more than three times in any second.
    function test_neverMoreThanThreeFlashesASecond() {
        verify(Tokens.osdAlertMinIntervalMs >= Math.ceil(1000 / VisualAlertLogic.MAX_PER_SECOND));
        verify(Tokens.osdAlertMinIntervalMs >= Tokens.motionFast + Tokens.motionNormal, "a flash ends before the next starts");
        let last = -1;
        const starts = [];
        for (let t = 0; t < 3000; t += 10) {
            if (VisualAlertLogic.allowed(true, last, t, Tokens.osdAlertMinIntervalMs)) {
                starts.push(t);
                last = t;
            }
        }
        for (let i = 0; i < starts.length; i++) {
            const inSecond = starts.filter(s => s >= starts[i] && s < starts[i] + 1000).length;
            verify(inSecond <= VisualAlertLogic.MAX_PER_SECOND, inSecond + " flashes from " + starts[i] + " ms");
        }
        // Even a token set too low keeps the limit.
        verify(!VisualAlertLogic.allowed(true, 0, 300, 0));
        verify(VisualAlertLogic.allowed(true, 0, 334, 0));
        // A clock that went back never blocks for good.
        verify(VisualAlertLogic.allowed(true, 5000, 10, Tokens.osdAlertMinIntervalMs));
    }

    // The flash: a band of Highland Mist along the four edges, token-driven, the horizon line on its inner side, motion from the
    // motion tokens with the Reduce Motion form, no input, no keyboard, mapped only while it shows, on the active display.
    function test_theFlashIsAMistBandOnTheActiveDisplay() {
        const w = read("shell/osd/EdgeFlashWindow.qml");
        compare((w.match(/Material \{\s*id: side\w+\s*mistClass: "panel"/g) || []).length, 4, "four sides of Mist, the panel class");
        verify(/Tokens\.osdAlertEdge/.test(w) && /border\.width: Tokens\.osdAlertLine/.test(w), "sizes from the tokens");
        verify(/border\.color: Appearance\.colors\.accentLine/.test(w), "the horizon line's colour");
        verify(/duration: Appearance\.duration\(VisualAlert\.shown \? Tokens\.motionFast : Tokens\.motionNormal\)/.test(w),
               "motion.fast in, motion.normal out, Reduce Motion capped by Appearance.duration");
        verify(/easing\.bezierCurve: VisualAlert\.shown \? Tokens\.motionCurveEnter : Tokens\.motionCurveExit/.test(w));
        verify(/mask: Region \{\}/.test(w), "no input");
        verify(/WlrLayershell\.keyboardFocus: WlrKeyboardFocus\.None/.test(w), "never the keyboard");
        verify(/visible: primary && showing/.test(w), "mapped only while a flash shows");
        verify(/modelData\.name === VisualAlert\.screenName/.test(w));
        const service = read("shell/services/VisualAlert.qml");
        verify(/root\.screenName = Compositor\.activeScreenName;/.test(service), "the active display (Q-22)");
        verify(/interval: Appearance\.duration\(Tokens\.motionFast\)/.test(service), "held as long as it takes to come in");
        verify(/VisualAlertLogic\.allowed\(root\.enabled, root\.lastMs, now, Tokens\.osdAlertMinIntervalMs\)/.test(service));
        verify(/readonly property bool enabled: Settings\.visualAlert/.test(service));
    }

    // Every alert bell feeds it, as it feeds the alert sound; Quiet and Calm hold both (Q-28); the window is built while the
    // setting is on.
    function test_everyAlertBellFlashes() {
        const sounds = read("shell/services/Sounds.qml");
        verify(/function onBell\(address: string\): void \{\s*root\.bell\(\);/.test(sounds), "the compositor's bell");
        verify(/function bell\(\): void \{\s*root\.play\("alert"\);\s*if \(!root\.quiet\)\s*VisualAlert\.alert\(\);/.test(sounds),
               "the sound and the flash; Quiet holds the flash too");
        verify(/singleton VisualAlert 1\.0 VisualAlert\.qml/.test(read("shell/services/qmldir")));
        verify(/LazyLoader \{\s*activeAsync: Settings\.visualAlert && !root\.deferredHeld\s*EdgeFlashWindow \{\}/.test(read("shell/shell.qml")));
    }
}
