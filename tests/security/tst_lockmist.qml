import QtQuick
import QtTest
import Grassfield.Ui

// The lock screen's look, ADR-0068 lot 6 (cahier des charges § 6.8, § 5.2, R-4.4.1, R-5.3.2; docs/design-system.md sections 4, 5,
// 12.16; R12: display only, held for the security review). The lock module needs Quickshell, so its contract is read from the
// sources (as tst_lockbackdrop.qml does) and the Mist's arithmetic is run through the same Appearance functions it calls.
// Invariants:
//   - the lock is Highland Mist of the lock class, in the dark Mist's tint whatever the appearance (ADR-0041 S4, with
//     tests/security/lock_palette.py): the far plane at the class's dark density at the Mist's level, the near plane under the
//     text raised to lock.mistBandAlpha, both Opaque under Reduce Transparency and raised by Increase Contrast; its grain fixed
//     to the screen, gone at Opaque and with Increase Contrast; no blur (IQ-W4 A's sharp backdrop, no effect on it);
//   - the Mist is decoration: it reaches neither the field nor its input, the field and the error and notice lines keep no
//     layer or effect, and the content's fade is one (the Mist, the date and clock, the account column, Change User);
//   - the clock is the clock role (ClockText), the date and the name the text face;
//   - "Change User" is shown only with several accounts, and reaches one fixed command, never the lock's own state (ADR-0096);
//   - the security process's other surfaces (the sheets, their notices, the safe mode alert) are Mist of the panel class with
//     an alert's elevation, and no glass is left in shell/security.
TestCase {
    id: testCase
    name: "LockMist"

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        // Comments out: a rule must hold in the code, not in a sentence about it.
        return xhr.responseText.split("\n").map(l => l.replace(/^\s*\/\/.*$/, "")).join("\n");
    }

    function block(text, start) {
        const i = text.indexOf(start);
        verify(i >= 0, start);
        let depth = 0;
        for (let j = text.indexOf("{", i); j < text.length; j++) {
            if (text[j] === "{")
                depth++;
            else if (text[j] === "}" && --depth === 0)
                return text.substring(i, j + 1);
        }
        fail("unbalanced " + start);
        return "";
    }

    function cleanup() {
        Appearance.dark = true;
        Appearance.increaseContrast = false;
        Appearance.reduceTransparency = false;
        Appearance.transparency = Tokens.materialDefaultTransparency;
        Appearance.mistLevel = "mist";
        Appearance.textScale = 1;
    }

    // The same expressions as LockView's Mist (test_theMistIsTheLockClass holds the view to them).
    function far(): real {
        const t = Appearance.effectiveTransparency;
        return Appearance.mistRaised(Appearance.mistDensity("lock", t, true), t);
    }
    function near(): real {
        const t = Appearance.effectiveTransparency;
        return Appearance.mistRaised(Math.max(Tokens.lockMistBandAlpha, Appearance.mistDensity("lock", t, true)), t);
    }

    function test_theMistIsTheLockClass() {
        // The Mist is Grassfield.Ui's LockMist since the login screen shares the lock face (ADR-0071): the lock draws exactly one,
        // banded on its two text columns, faded with the content, and no Mist or grain of its own.
        const view = source("shell/security/lock/LockView.qml");
        compare((view.match(/\bLockMist \{/g) || []).length, 1);
        const inst = block(view, "LockMist {");
        verify(/id: scrim\n/.test(inst) && /anchors\.fill: parent\n/.test(inst) && /opacity: root\.contentOpacity\n/.test(inst), inst);
        verify(/upperY: dateClock\.y \+ dateClock\.height\n/.test(inst) && /lowerY: account\.y\n/.test(inst), inst);
        verify(!/\bMistGrain \{|gradient:|GradientStop/.test(view), "no Mist of the view's own");
        const v = source("ui/Grassfield/Ui/LockMist.qml");
        verify(/readonly property var colors: Appearance\.darkColors\n/.test(v), "the dark Mist whatever the appearance");
        verify(/readonly property real upperEdge: root\.upperY \/ Math\.max\(1, height\)\n/.test(v));
        verify(/readonly property real lowerEdge: root\.lowerY \/ Math\.max\(1, height\)\n/.test(v));
        const mist = block(v, "Rectangle {\n        id: scrim");
        verify(/readonly property real transparency: Appearance\.effectiveTransparency\n/.test(mist));
        verify(/readonly property real density: Appearance\.mistDensity\("lock", scrim\.transparency, true\)\n/.test(mist));
        verify(/readonly property real farAlpha: Appearance\.mistRaised\(scrim\.density, scrim\.transparency\)\n/.test(mist));
        verify(/readonly property real nearAlpha: Appearance\.mistRaised\(Math\.max\(Tokens\.lockMistBandAlpha, scrim\.density\), scrim\.transparency\)\n/.test(mist));
        verify(/readonly property color near: Appearance\.withAlpha\(root\.tint, scrim\.nearAlpha\)\n/.test(mist));
        verify(/readonly property color far: Appearance\.withAlpha\(root\.tint, scrim\.farAlpha\)\n/.test(mist));
        // Two reliefs: the near plane at both ends, the far plane half way between the edges, eased ramps between them (audit of
        // 2026-12-24, D9: no band edge shows).
        compare((mist.match(/color: scrim\.near\n/g) || []).length, 4);
        compare((mist.match(/color: scrim\.banded \? scrim\.far : scrim\.near\n/g) || []).length, 1);
        compare((mist.match(/color: scrim\.banded \? scrim\.ramp\(0\.(25|5|75)\) : scrim\.near\n/g) || []).length, 6);
        // The grain: in the Mist (it fades with it), the dark Mist's, only at the Mist levels without Increase Contrast.
        verify(/readonly property bool grainShown: scrim\.transparency > 0 && !Appearance\.increaseContrast\n/.test(mist));
        const grain = block(mist, "MistGrain {");
        verify(/visible: scrim\.grainShown\n/.test(grain) && /grainColor: Tokens\.mistGrainDark\n/.test(grain) && /strength: Tokens\.mistGrainStrengthDark\n/.test(grain), grain);
        compare((v.match(/\bMistGrain \{/g) || []).length, 1);
        // No material of the shell (it follows the appearance) and no blur (IQ-W4 A).
        verify(!/\bMaterial \{/.test(v) && !/blurEnabled|blurMax|BackgroundEffect/.test(v));
    }

    Component {
        id: mistComponent

        LockMist {}
    }

    // The hour's dark tint over the hills (Q-52, ADR-0075; VQ-102), the day's over anything else, by the gates of every Mist.
    function test_theMistTakesTheHourOfItsHills() {
        const mist = createTemporaryObject(mistComponent, testCase);
        const day = Tokens.colorDark.materialTint;
        for (const [variant, tint] of [["", day], ["light", day], ["day.dark", day], ["dawn.dark", Tokens.mistTintDarkDawn], ["evening.light", Tokens.mistTintDarkEvening],
                                       ["evening.dark", Tokens.mistTintDarkEvening], ["night.dark", Tokens.mistTintDarkNight]]) {
            mist.variant = variant;
            for (const dark of [false, true]) {
                Appearance.dark = dark;
                verify(Qt.colorEqual(mist.tint, tint), variant + ": " + mist.tint);
            }
        }
        Appearance.increaseContrast = true;
        verify(Qt.colorEqual(mist.tint, Appearance.darkColors.materialTint), "Increase Contrast: the day's");
        Appearance.increaseContrast = false;
        Appearance.reduceTransparency = true;
        verify(Qt.colorEqual(mist.tint, day), "Opaque: the day's");
        Appearance.reduceTransparency = false;
        const view = source("shell/security/lock/LockView.qml");
        verify(/variant: root\.backdrop !== null && root\.backdrop\.kind === "art" && \(root\.backdrop\.artwork \|\| "grassfield"\) === "grassfield" \? root\.backdrop\.variant : ""/.test(block(view, "LockMist {")),
            "the lock gives it the picture it lies on");
    }

    function test_theMistsLevels() {
        const d = Tokens.materialDefaultTransparency;
        // The Mist level: the far plane is the lock class's dark density, the near plane lock.mistBandAlpha, denser.
        fuzzyCompare(far(), Tokens.mistClassLockDark, 1e-9);
        compare(near(), Tokens.lockMistBandAlpha);
        verify(near() > far());
        // Light Mist: the far plane lighter (x mist.levelLightScale), the near plane held at its floor.
        Appearance.mistLevel = "light";
        fuzzyCompare(far(), Tokens.mistClassLockDark * Tokens.mistLevelLightScale, 1e-9);
        compare(near(), Tokens.lockMistBandAlpha);
        Appearance.mistLevel = "mist";
        // Increase Contrast: both raised by mist.contrastBoost, never over Opaque.
        Appearance.increaseContrast = true;
        fuzzyCompare(far(), Tokens.mistClassLockDark + Tokens.mistContrastBoost, 1e-9);
        fuzzyCompare(near(), Math.min(Tokens.mistLevelOpaque, Tokens.lockMistBandAlpha + Tokens.mistContrastBoost), 1e-9);
        Appearance.increaseContrast = false;
        // Reduce Transparency: Opaque, both planes.
        Appearance.reduceTransparency = true;
        compare(far(), Tokens.mistLevelOpaque);
        compare(near(), Tokens.mistLevelOpaque);
        Appearance.reduceTransparency = false;
        // The appearance changes nothing (the lock's Mist is the dark one: mistDensity names it).
        for (const dark of [false, true]) {
            Appearance.dark = dark;
            fuzzyCompare(far(), Tokens.mistClassLockDark, 1e-9);
            compare(near(), Tokens.lockMistBandAlpha);
        }
        compare(d, Appearance.effectiveTransparency);
    }

    // A2 (cahier § 5.2 "Contraste", every level): the near plane is at least the legibility floor of the lock's text over any
    // wallpaper (the dark Mist tint, black to white), with Increase Contrast's palette too.
    function test_theNearPlaneHoldsTheFloor() {
        for (const ic of [false, true]) {
            Appearance.increaseContrast = ic;
            const c = Appearance.darkColors;
            const floor = GlassTint.legibleFloor(null, c.materialTint, [c.text], c.fill, 0, 0);
            verify(floor > Tokens.mistClassLockDark, "the class alone would not hold: " + floor);
            verify(Tokens.lockMistBandAlpha >= floor, "lock.mistBandAlpha " + Tokens.lockMistBandAlpha + " under the floor " + floor);
            verify(near() >= floor);
        }
    }

    function test_theMistIsDecorationOnly() {
        const v = source("shell/security/lock/LockView.qml");
        const mist = block(source("ui/Grassfield/Ui/LockMist.qml"), "Rectangle {\n        id: scrim");
        // Nothing of the field, its focus or its input in the Mist, and no handler there.
        verify(!/field|focus|submitted|edited|on[A-Z]\w*\s*:/.test(mist), mist);
        verify(!/field|focus|submitted|edited|on[A-Z]\w*\s*:/.test(block(v, "LockMist {").replace(/"grassfield"/g, "")));
        // The fade is one: the Mist, the date and clock, the account column, Change User.
        compare((v.match(/opacity: root\.contentOpacity/g) || []).length, 4);
        // The field and the two alert lines keep no layer or effect.
        const field = block(v, "PasswordField {");
        verify(!/layer\.|MultiEffect/.test(field));
        verify(/radius: Tokens\.lockFieldRadius\n/.test(field), "radius 26 (docs/design-system.md 12.16)");
        const passwordField = source("ui/Grassfield/Ui/PasswordField.qml");
        compare((passwordField.match(/Appearance\.withAlpha\(root\.textColor, Tokens\.lockSubmitFillOpacity\)/g) || []).length, 2, "the disc, and once more over it under the pointer");
        verify(passwordField.indexOf("materialHighlightOpacity") < 0, "the glass rim's opacity is gone from the field");
        // The two lines under the field are LockMessage (Grassfield.Ui), which has no layer or effect, at lock.messageSize.
        compare((v.match(/\bLockMessage \{/g) || []).length, 2);
        for (const b of v.split(/\bLockMessage \{/).slice(1))
            verify(!/layer\.|MultiEffect/.test(b.substring(0, b.indexOf("}"))));
        const line = source("ui/Grassfield/Ui/LockMessage.qml");
        verify(!/layer\.|MultiEffect|opacity/.test(line), "nothing can hide an error");
        verify(/font\.pixelSize: Tokens\.lockMessageSize\n/.test(line) && /Accessible\.role: Accessible\.AlertMessage\n/.test(line));
    }

    function test_theClockIsTheHeadingFacesClockRole() {
        // The date and the clock are Grassfield.Ui's LockClock since the login screen shares the lock face (ADR-0071): the lock
        // gives it its wall clock (through the visual fixtures' FixedTime) and its palette's text colour.
        const v = source("shell/security/lock/LockView.qml");
        compare((v.match(/\bLockClock \{/g) || []).length, 1);
        const inst = block(v, "LockClock {");
        verify(/id: dateClock\n/.test(inst) && /date: FixedTime\.date\(clock\.date\)\n/.test(inst) && /textColor: root\.colors\.text\n/.test(inst), inst);
        // 12 or 24 h by the menu bar clock's own setting, which Lock.qml passes (UI audit 2026-12-09, 5.9).
        verify(/hours: root\.clockHours\n/.test(inst), inst);
        verify(/clockHours: Settings\.menubarClockHours\n/.test(source("shell/security/lock/Lock.qml")));
        verify(/y: Tokens\.lockTopMargin\n/.test(inst) && /layer\.effect: TextShadow \{\}/.test(inst), inst);
        const top = source("ui/Grassfield/Ui/LockClock.qml");
        const clock = block(top, "ClockText {");
        // The pattern has no AM/PM: ClockHours writes its hour, or Qt would write it from 0 to 23 (audit of January 2027, VQ-029).
        verify(/text: ClockHours\.timeText\(root\.date, Face\.clockFormat\(Qt\.locale\(\)\.timeFormat\(Locale\.ShortFormat\), root\.hours\)\)\n/.test(clock));
        verify(/color: root\.textColor\n/.test(clock));
        verify(/Accessible\.name: qsTr\("Time: %1"\)\.arg\(text\)\n/.test(clock), "the same string (its context is LockClock now)");
        // The former Inter clock tokens are not the lock's any more (the screen saver's clock still refers to them: ADR-0032).
        verify(v.indexOf("lockClockSize") < 0 && v.indexOf("lockClockWeight") < 0);
        verify(top.indexOf("lockClockSize") < 0 && top.indexOf("lockClockWeight") < 0);
        verify(!("lockClockWeight" in Tokens), "the former Inter clock's weight is retired (wave 7)");
        // The date at its optical size, the clock in its role; the date in the region's order.
        const date = block(top, "Text {");
        verify(/font\.family: Appearance\.fontFamily\n/.test(date) && /font\.variableAxes: Appearance\.axes\(Tokens\.lockDateSize\)\n/.test(date));
        verify(/text: Qt\.locale\(\)\.toString\(root\.date, Face\.datePattern\(qsTr\("dddd d MMMM"\), Qt\.locale\(\)\.dateFormat\(Locale\.LongFormat\)\)\)\n/.test(date));
        const ct = source("ui/Grassfield/Ui/ClockText.qml");
        // The clock role's size by default (the Feed's widget asks a smaller one and a width to fit; the lock sets neither).
        verify(/property int pixelSize: Tokens\.typographyClockSize\n/.test(ct));
        verify(!/\bpixelSize:|\bfitWidth:/.test(clock), "the lock's clock is the clock role's size");
        verify(/font\.family: TextFace\.family\n/.test(ct) && /font\.weight: Tokens\.typographyClockWeight\n/.test(ct));
        verify(/readonly property var axes: TextFace\.axes\(root\.pixelSize\)\n/.test(ct));
        verify(/"tnum": 1\n/.test(ct), "tabular digits (R-5.3.4)");
        compare(ct.match(/font\.features: root\.digits\n/g).length, 2, "in the text drawn and in its measure");
        verify(!/\bAppearance\b/.test(ct), "palette-free");
    }

    Component {
        id: lockClockComponent

        LockClock {
            // A long date in English (the test's locale): Wednesday 30 September.
            date: new Date(2026, 8, 30, 23, 58)
            hours: "24"
        }
    }

    TextMetrics {
        id: frenchDate
        // The longest French day and month together ("mercredi", "septembre"), the same font as the date.
        text: "mercredi 30 septembre"
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.lockDateSize
        font.weight: Tokens.lockDateWeight
        font.variableAxes: Appearance.axes(Tokens.lockDateSize)
    }

    // UI audit of 2026-12-12, T6 (the R12 review): the date is on the type scale, Heading small's 26, and
    // follows Text Size as the clock does. At the largest Text Size the date and the clock still fit a 1366 x 768 screen: as wide
    // as the screen at most, and in its top half (the account column is anchored to the bottom, under lock.bottomMargin).
    function test_theDateIsOnTheScaleAndFits_data() {
        return [{tag: "Text Size 1", scale: 1}, {tag: "Text Size 1.3", scale: 1.3}];
    }

    function test_theDateIsOnTheScaleAndFits(data) {
        compare(Tokens.lockDateSize, Tokens.typographyHeadingSmall, "the scale's display step");
        Appearance.textScale = data.scale;
        compare(Tokens.lockDateSize, Math.round(26 * data.scale));
        const face = createTemporaryObject(lockClockComponent, testCase);
        verify(face !== null);
        const date = face.children[0];
        compare(date.font.pixelSize, Tokens.lockDateSize);
        verify(date.text.indexOf("September") >= 0, date.text);
        verify(face.width <= 1366 && frenchDate.advanceWidth <= 1366, face.width + ", " + frenchDate.advanceWidth);
        verify(Tokens.lockTopMargin + face.height <= 768 / 2, "date and clock end at " + (Tokens.lockTopMargin + face.height));
    }

    // Cahier des charges § 6.8, ADR-0096: "Change User" appears only with several accounts, and all it can do is ask for a login screen on
    // another console, by one fixed command without a word of who asks. The session stays locked: nothing of it reaches the controller,
    // the session lock or PAM.
    function test_changeUserOnlyAsksForALoginScreen() {
        const one = source("shell/security/lock/LockSwitchUser.qml");
        verify(/readonly property bool offered: !root\.dev && unit\.found && Machine\.personCount\(root\.accounts\) > 1\n/.test(one), "several accounts, and Grassfield's login screen; never in a development session");
        verify(/readonly property bool dev: RunMode\.dev\(Quickshell\.env\("GRASSFIELD_DEV"\), Quickshell\.env\("GRASSFIELD_SESSION"\)\)\n/.test(one), "the run mode's one rule (ADR-0019)");
        compare((one.match(/command: /g) || []).length, 1);
        verify(/command: \["timeout", "-k", "2", "40", "systemctl", "--no-ask-password", "start", "grassfield-switch-user\.service"\]\n/.test(one), "one fixed command");
        verify(!/Lock\.|controller|sessionLock|PamContext|WlSessionLock|unlock|loginctl/.test(one), "it knows nothing of the lock");
        const lock = source("shell/security/lock/Lock.qml");
        compare((lock.match(/switchUser\.\w+/g) || []).sort(), ["switchUser.accounts", "switchUser.ask", "switchUser.askOnceLocked", "switchUser.failed", "switchUser.offered", "switchUser.offered", "switchUser.running"]);
        // The Grassfield menu (amendment 1): it locks like "Lock Screen", and the login screen waits for the lock.
        verify(/function changeUser\(\): string \{\s*const answer = root\.lock\("menu"\);\s*if \(!answer\.startsWith\("refused"\)\)\s*switchUser\.askOnceLocked\(\);\s*return answer;\s*\}/.test(lock), "it locks first");
        verify(/id: switchUser\s*lockState: root\.publicState\s*held: root\.readerHeld\s*\}/.test(lock), "it is told the lock's public state, and when the person is away");
        verify(/canChangeUser: switchUser\.offered && !root\.sleepPending\n/.test(lock));
        const view = source("shell/security/lock/LockView.qml");
        verify(/visible: root\.canChangeUser && !root\.releasing\n/.test(view), "never while the session opens");
        // Nowhere else in the lock, and never by another way.
        for (const f of ["LockAvatar.qml", "LockStills.qml", "LockStill.qml", "LockWallpaper.qml", "LockViewLoader.qml", "LockLayout.qml"])
            verify(!/switch.?user|change.?user|other.?user|loginctl/i.test(source("shell/security/lock/" + f)), f);
        // The lock state says whether it is offered, for the menu: one boolean, written and nothing else.
        const publisher = source("shell/security/lock/LockPublisher.qml");
        compare(publisher.match(/.*(?:switch.?user|change.?user|other.?user|loginctl).*/gi).map(l => l.trim().replace(/^const text = LockState\.format\(.*root\.refused, root\.changeUser\) \+ "\\n";$/, "format")),
            ["property bool changeUser: false", "format", "onChangeUserChanged: root.publish(\"accounts\")"]);
        for (const f of ["PasswordField.qml", "LockMist.qml", "LockClock.qml", "AccountPicture.qml", "LockMessage.qml", "ShakeCue.qml", "LockFace.js"])
            verify(!/switch.?user|change.?user/i.test(source("ui/Grassfield/Ui/" + f)), f);
    }

    // The security process's other surfaces: Mist of the panel class with an alert's elevation; no glass left in shell/security.
    // Since the UI audit of 2026-12-09 (section 10.5) every system prompt draws the one alert form, Grassfield.Ui's AlertFrame,
    // whose one Material is the panel class with an alert's elevation; none draws a Material of its own.
    function test_theSecuritySurfacesAreMist() {
        for (const path of ["shell/security/polkit/AuthDialog.qml", "shell/security/polkit/AuthAgent.qml", "shell/security/secret/SecretSheet.qml",
                 "shell/security/secret/SecretAgent.qml", "shell/security/safemode/SafeModeCard.qml"]) {
            const s = source(path);
            compare((s.match(/\bMaterial \{/g) || []).length, 0, path + ": no Material of its own");
            compare((s.match(/\bAlertFrame \{/g) || []).length, 1, path + ": the alert frame");
            verify(s.indexOf("glassClass") < 0, path);
        }
        const frame = source("ui/Grassfield/Ui/AlertFrame.qml");
        compare((frame.match(/\bMaterial \{/g) || []).length, 1);
        const m = block(frame, "Material {");
        verify(/mistClass: "panel"\n/.test(m) && /elevation: "alert"\n/.test(m), m);
        verify(/readonly property int margin: card\.shadowMargin\n/.test(source("shell/security/safemode/SafeModeNotice.qml")), "room for the alert's shadow");
    }
}
