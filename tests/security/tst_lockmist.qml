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
//     layer or effect, and the content's fade is unchanged (three items fade: the Mist, the date and clock, the account column);
//   - the clock is the heading face's clock role (ClockText), the date and the name stay Inter;
//   - "Change user" is shown only with several accounts: the lock offers no account switch at all (docs/specs/security.md);
//   - the security process's other surfaces (the sheets, their notices, the safe mode alert) are Mist of the panel class with
//     an alert's elevation, and no glass is left in shell/security.
TestCase {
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
        const v = source("shell/security/lock/LockView.qml");
        const mist = block(v, "Rectangle {\n        id: scrim");
        verify(/readonly property real transparency: Appearance\.effectiveTransparency\n/.test(mist));
        verify(/readonly property real density: Appearance\.mistDensity\("lock", scrim\.transparency, true\)\n/.test(mist));
        verify(/readonly property real farAlpha: Appearance\.mistRaised\(scrim\.density, scrim\.transparency\)\n/.test(mist));
        verify(/readonly property real nearAlpha: Appearance\.mistRaised\(Math\.max\(Tokens\.lockMistBandAlpha, scrim\.density\), scrim\.transparency\)\n/.test(mist));
        verify(/readonly property color near: Appearance\.withAlpha\(root\.colors\.materialTint, scrim\.nearAlpha\)\n/.test(mist));
        verify(/readonly property color far: Appearance\.withAlpha\(root\.colors\.materialTint, scrim\.farAlpha\)\n/.test(mist));
        // Two reliefs: the near plane at both ends, the far plane only in the two middle stops.
        compare((mist.match(/color: scrim\.near\n/g) || []).length, 4);
        compare((mist.match(/color: scrim\.banded \? scrim\.far : scrim\.near\n/g) || []).length, 2);
        // The grain: in the Mist (it fades with it), the dark Mist's, only at the Mist levels without Increase Contrast.
        verify(/readonly property bool grainShown: scrim\.transparency > 0 && !Appearance\.increaseContrast\n/.test(mist));
        const grain = block(mist, "MistGrain {");
        verify(/visible: scrim\.grainShown\n/.test(grain) && /grainColor: Tokens\.mistGrainDark\n/.test(grain) && /strength: Tokens\.mistGrainStrengthDark\n/.test(grain), grain);
        compare((v.match(/\bMistGrain \{/g) || []).length, 1);
        // No material of the shell (it follows the appearance) and no blur (IQ-W4 A).
        verify(!/\bMaterial \{/.test(v) && !/blurEnabled|blurMax|BackgroundEffect/.test(v));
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
        const mist = block(v, "Rectangle {\n        id: scrim");
        // Nothing of the field, its focus or its input in the Mist, and no handler there.
        verify(!/field|focus|submitted|edited|on[A-Z]\w*\s*:/.test(mist), mist);
        // The fade is unchanged: the Mist, the date and clock, the account column.
        compare((v.match(/opacity: root\.contentOpacity/g) || []).length, 3);
        // The field and the two alert lines keep no layer or effect.
        const field = block(v, "PasswordField {");
        verify(!/layer\.|MultiEffect/.test(field));
        verify(/radius: Tokens\.lockFieldRadius\n/.test(field), "radius 26 (docs/design-system.md 12.16)");
        const passwordField = source("shell/security/PasswordField.qml");
        verify(/Tokens\.lockSubmitFillOpacity \* 2 : Tokens\.lockSubmitFillOpacity\)/.test(passwordField));
        verify(passwordField.indexOf("materialHighlightOpacity") < 0, "the glass rim's opacity is gone from the field");
    }

    function test_theClockIsTheHeadingFacesClockRole() {
        const v = source("shell/security/lock/LockView.qml");
        const top = block(v, "Column {\n        id: dateClock");
        const clock = block(top, "ClockText {");
        verify(/text: Qt\.formatTime\(FixedTime\.date\(clock\.date\), Machine\.clockFormat\(Qt\.locale\(\)\.timeFormat\(Locale\.ShortFormat\)\)\)\n/.test(clock));
        verify(/color: root\.colors\.text\n/.test(clock));
        verify(/Accessible\.name: qsTr\("Time: %1"\)\.arg\(text\)\n/.test(clock), "the same string, in the same context: its French stays");
        // The former Inter clock tokens are not the lock's any more (the login greeter still reads them: ADR-0042).
        verify(v.indexOf("lockClockSize") < 0 && v.indexOf("lockClockWeight") < 0);
        // The date stays Inter (fontFamilyFor), the clock the heading face.
        const date = block(top, "Text {");
        verify(/font\.family: Appearance\.fontFamilyFor\(Tokens\.lockDateSize\)/.test(date));
        const ct = source("ui/Grassfield/Ui/ClockText.qml");
        verify(/readonly property int pixelSize: Tokens\.typographyClockSize\n/.test(ct));
        verify(/font\.family: HeadingFont\.family\n/.test(ct) && /font\.weight: Tokens\.typographyClockWeight\n/.test(ct));
        verify(/readonly property var axes: HeadingFont\.axes\(root\.pixelSize, Tokens\.typographyClockWeight\)\n/.test(ct));
        verify(/width: digit \? root\.cell : implicitWidth\n/.test(ct), "fixed-width digits (R-5.3.4)");
        verify(!/\bAppearance\b/.test(ct), "palette-free");
    }

    // Cahier des charges § 6.8: "Change user" appears only with several accounts (docs/specs/security.md). The lock offers no
    // account switch at all today: none appears on a machine with one account, and one for several accounts needs its own
    // change (a way to reach the greeter, its strings, the security review), which this test makes visible.
    function test_noAccountSwitchOnTheLock() {
        for (const f of ["Lock.qml", "LockView.qml", "LockAvatar.qml", "LockStills.qml", "LockStill.qml", "LockWallpaper.qml", "LockViewLoader.qml", "LockPublisher.qml"]) {
            const s = source("shell/security/lock/" + f);
            verify(!/switch.?user|change.?user|other.?user|SwitchToGreeter|switch-to-greeter|dm-tool|userModel|loginctl/i.test(s), f);
        }
        verify(!/switch.?user|change.?user/i.test(source("shell/security/PasswordField.qml")));
    }

    // The security process's other surfaces: Mist of the panel class with an alert's elevation; no glass left in shell/security.
    function test_theSecuritySurfacesAreMist() {
        for (const path of ["shell/security/polkit/AuthDialog.qml", "shell/security/polkit/AuthAgent.qml", "shell/security/secret/SecretSheet.qml",
                 "shell/security/secret/SecretAgent.qml", "shell/security/safemode/SafeModeCard.qml"]) {
            const s = source(path);
            const all = (s.match(/\bMaterial \{/g) || []).length;
            compare(all, 1, path);
            const m = block(s, "Material {");
            verify(/mistClass: "panel"\n/.test(m) && /elevation: "alert"\n/.test(m), path + ": " + m);
            verify(s.indexOf("glassClass") < 0, path);
        }
        verify(/readonly property int margin: card\.shadowMargin\n/.test(source("shell/security/safemode/SafeModeNotice.qml")), "room for the alert's shadow");
    }
}
