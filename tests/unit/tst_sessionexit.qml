import QtQuick
import QtTest
import Grassfield.Ui
import "../../ui/Grassfield/Ui/Artwork.js" as Artwork

// ADR-0040 step 7, the exit cover (ID-10): its tokens hold together, its ground is the compositor's background colour (ID-2:
// what shows once the shell itself has stopped is the same colour), the compositor adds no fade of its own and no blur, and its
// IPC is the one packaging/bin/grassfield-session-end calls. The cover (shell/overlay/ExitCover.qml) needs Quickshell, so its
// contract is read from the sources here; the helper's side runs against fakes in tests/shell/session_end.sh.
TestCase {
    name: "SessionExit"

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    function cleanup() {
        Appearance.reduceMotion = false;
    }

    function test_theGroundIsTheCompositorsBackground() {
        const m = /^\s*background_color = "rgba\(([0-9a-fA-F]{6})ff\)",/m.exec(source("config/hypr/grassfield/looknfeel.lua"));
        verify(m !== null, "looknfeel.lua sets an opaque background_color");
        compare(("#" + m[1]).toUpperCase(), Tokens.sessionGround.toUpperCase());
    }

    // Session continuity (finish plan J6; ADR-0040 P-1 one ground, ADR-0042, ADR-0071): every stage before a wallpaper is known
    // starts on the same ground, session.ground, never on black: the boot screen (Plymouth's two colours and the theme's
    // generated values), the login screen's compositor and its windows, the default artwork they draw (the dark Grassfield
    // evening, whose ground it is), the session's compositor (above) and the lock's fallback. Only this test reads the greeter's
    // and the lock's files; it changes none of them (R12).
    function test_everyStageStartsOnTheGround() {
        const ground = Tokens.sessionGround.toUpperCase();
        const plymouth = source("packaging/plymouth/grassfield.plymouth");
        for (const key of ["BackgroundStartColor", "BackgroundEndColor"]) {
            const m = new RegExp("^" + key + "=0x([0-9a-fA-F]{6})$", "m").exec(plymouth);
            verify(m !== null, key);
            compare(("#" + m[1]).toUpperCase(), ground, "the boot screen's " + key);
        }
        compare(/^plymouth_ground='(#[0-9A-Fa-f]{6})'$/m.exec(source("packaging/plymouth/tokens.sh"))[1].toUpperCase(), ground, "the boot theme's images");
        const greeterLua = /^\s*background_color = "rgba\(([0-9a-fA-F]{6})ff\)",/m.exec(source("packaging/greetd/greeter.lua"));
        verify(greeterLua !== null, "the login screen's compositor sets an opaque background_color");
        compare(("#" + greeterLua[1]).toUpperCase(), ground, "the login screen's compositor");
        const greeter = source("packaging/greetd/ui/GreeterScreen.qml");
        verify(/^    color: Tokens\.sessionGround$/m.test(greeter), "the login screen's windows");
        verify(/GrassfieldArtwork \{\s*anchors\.fill: parent\s*variant: root\.variant\s*\}/.test(greeter), "the login screen draws the default artwork");
        verify(/readonly property string variant: TimeOfDay\.at\(root\.minute, null, TimeOfDay\.rules\(Tokens\)\)\.phase \+ "\.dark"/.test(greeter), "at the hour it is (Q-197)");
        verify(/opacity: content\.entered && !root\.login\.launching \? 1 : 0/.test(greeter), "it leaves to that ground");
        compare(Artwork.palette(Tokens, "grassfield", Artwork.DEFAULT_VARIANT).ground, ground, "whose ground is the session's");
        const lock = source("shell/security/lock/Lock.qml");
        verify(/return root\.stills \? root\.stills\.ground : Tokens\.sessionGround;/.test(lock), "the lock's fallback");
        // A lock surface whose screen is not known yet shows that ground too, never black (finish plan J6).
        verify(/WlSessionLockSurface \{\s*id: surface\s*(\/\/[^\n]*\s*)*color: root\.groundOf\(""\)$/m.test(lock), "the lock surface before its screen is known");
        verify(!/WlSessionLockSurface \{[^}]*colorDark\.shadow/.test(lock), "no shadow colour on the lock surface");
        verify(/: Tokens\.sessionGround$/m.test(source("shell/security/lock/LockWallpaper.qml")), "the lock's backdrop fallback");
    }

    function test_theTimesHoldTogether() {
        compare(Tokens.sessionExitCountdownSeconds, 60, "60 seconds (ID-21)");
        verify(Tokens.sessionExitFadeMs <= Tokens.sessionExitWaitMs, "the helper waits for the whole fade");
        verify(Tokens.sessionExitCoverHoldMs > 10 * Tokens.sessionExitWaitMs, "a slow but real exit is never uncovered");
        Appearance.reduceMotion = true;
        verify(Appearance.duration(Tokens.sessionExitFadeMs) <= Tokens.motionReducedMax, "Reduce Motion caps the fade (P-7)");
    }

    function test_theCoverIsTheShellsAlone() {
        const cover = source("shell/overlay/ExitCover.qml");
        const ns = /WlrLayershell\.namespace: "([a-z-]+)"/.exec(cover);
        verify(ns !== null);
        compare(ns[1], "grassfield-exit-cover");
        verify(/WlrLayershell\.layer: WlrLayer\.Overlay/.test(cover), "above the menu bar, the Dock and the popups");
        // The ground of what is on screen (ADR-0040 step 3), the compositor's background colour too (Compositor.qml pushes it);
        // the static session.ground until a wallpaper reports one.
        // The cover fades to the colour Hyprland accepted (review of 4457edc1, m2): what shows once the shell has stopped.
        verify(/color: Ground\.accepted/.test(cover));
        const ground = source("shell/services/Ground.qml");
        verify(/property string accepted: Tokens\.sessionGround/.test(ground), "the config's static default until Hyprland accepted another");
        verify(/readonly property string current: WallpaperConfig\.groundFor\(root\.grounds, root\.firstScreen, Tokens\.sessionGround\)/.test(ground));
        const comp = source("shell/platform/Compositor.qml");
        verify(/readonly property string ground: Ground\.current/.test(comp) && /Minimized\.groundCall\(root\.ground\)/.test(comp), "the compositor gets the shown ground");
        verify(/if \(sock\.what === "ground" && answer === "ok"\) \{\s*Ground\.accepted = sock\.value;\s*WallpaperState\.setGround\(sock\.value\);\s*\}/.test(comp), "only an accepted ground is the cover's");
        verify(/if \(!root\.groundKnown \|\| root\.groundRejected/.test(comp), "nothing pushed before the first screen reported (no flash at a restart)");
        verify(/duration: root\.fadeMs/.test(cover) && /readonly property int fadeMs: Appearance\.duration\(Tokens\.sessionExitFadeMs\)/.test(cover));
        // The compositor neither fades it (one owner of motion, ID-4) nor blurs it (it is opaque).
        const lua = source("config/hypr/grassfield/windows.lua");
        const noAnim = (lua.match(/^hl\.layer_rule\(\{.*no_anim = true.*\}\)$/gm) || []).map(r => /namespace = "([^"]+)"/.exec(r)[1]);
        verify(noAnim.some(p => new RegExp(p).test(ns[1])), "a no_anim layer rule matches " + ns[1]);
        const blur = (lua.match(/^hl\.layer_rule\(\{.*blur = true.*\}\)$/gm) || []).map(r => /namespace = "([^"]+)"/.exec(r)[1]);
        verify(blur.length > 0 && !blur.some(p => new RegExp(p).test(ns[1])), "no blur rule matches " + ns[1]);
    }

    // The cover lifts by itself session.exitCoverHoldMs after it came up. Each call started that time again, so a caller that asked
    // again and again kept an opaque screen over the desktop for good (the stability audit of 2026-12-30, ST-V07). The cover's own
    // lines (cover, lift, the timer) run here with a short hold: asked every 40 ms, the cover still lifts 200 ms after it came up.
    function test_theCoverLiftsHoweverOftenItIsAsked() {
        const cover = source("shell/overlay/ExitCover.qml");
        const part = re => {
            const m = re.exec(cover);
            verify(m !== null, String(re));
            return m[0].replace(/SessionState\./g, "session.");
        };
        const timer = part(/^    Timer \{\s*id: hold[^]*?^    \}$/m);
        verify(/interval: Tokens\.sessionExitCoverHoldMs/.test(timer));
        const text = "import QtQuick\nimport Grassfield.Ui\nItem {\nid: root\nproperty bool shown: false\nreadonly property int fadeMs: 1\nproperty int lifts: 0\n"
            + "onShownChanged: if (!shown) lifts++\n"
            + "QtObject { id: session; function refuses(what: string): bool { return false; } }\n"
            + part(/^    function cover\(\): int \{[^]*?^    \}$/m) + "\n" + part(/^    function lift\(\): void \{[^]*?^    \}$/m) + "\n"
            + timer.replace("interval: Tokens.sessionExitCoverHoldMs", "interval: 200") + "\n}";
        const rig = Qt.createQmlObject(text, this, "ExitCoverHold");
        const start = Date.now();
        verify(rig.cover() > 0);
        verify(rig.shown);
        while (rig.lifts === 0 && Date.now() - start < 2000) {
            wait(40);
            if (rig.lifts === 0)
                rig.cover();
        }
        compare(rig.lifts, 1, "the cover lifted by itself while it was asked for every 40 ms");
        verify(Date.now() - start < 1000, "after its one hold (" + (Date.now() - start) + " ms)");
        verify(!rig.shown);
        // A later exit covers again, with a hold of its own; the helper's lift ends both.
        rig.cover();
        verify(rig.shown);
        rig.lift();
        verify(!rig.shown);
        wait(300);
        compare(rig.lifts, 2, "a lifted cover's hold does not run on");
        rig.destroy();
    }

    function test_theHelperCallsWhatTheShellServes() {
        const cover = source("shell/overlay/ExitCover.qml");
        verify(/target: "session"/.test(cover));
        for (const f of ["cover", "lift", "state"])
            verify(new RegExp("function " + f + "\\(\\): string \\{").test(cover), f);
        verify(/return Math\.min\(root\.fadeMs, Tokens\.sessionExitWaitMs\);/.test(cover), "the answer never asks for more than the bound");
        verify(/function cover\(\): int \{\s*if \(SessionState\.refuses\("exit cover"\)\)\s*return 0;/.test(cover), "refused while locked: nothing to wait for");
        verify(/interval: Tokens\.sessionExitCoverHoldMs/.test(cover), "the cover lifts by itself");
        verify(/if \(VisualFixtures\.active\)\s*hold\.stop\(\);/.test(cover) && /readonly property bool active: Mode\.fixtures/.test(source("shell/services/VisualFixtures.qml")), "but in a capture session");
        verify(/function state\(\): string \{\s*if \(!VisualFixtures\.dev\)\s*return "";/.test(cover), "state is a dev hook");
        const helper = source("packaging/bin/grassfield-session-end");
        verify(/^COVER = "qs ipc -p \/usr\/share\/grassfield\/shell call session cover"  # i18n-ignore \(a command line\)$/m.test(helper));
        verify(/^LIFT = "qs ipc -p \/usr\/share\/grassfield\/shell call session lift"  # i18n-ignore \(a command line\)$/m.test(helper));
        verify(/shell_call\(COVER, EXIT_WAIT\)/.test(helper) && /shell_call\(LIFT, EXIT_WAIT\)/.test(helper));
        verify(/^\s+ExitCover \{\}$/m.test(source("shell/shell.qml")), "the shell builds the cover");
        verify(/^ExitCover 1\.0 ExitCover\.qml$/m.test(source("shell/overlay/qmldir")));
    }
}
