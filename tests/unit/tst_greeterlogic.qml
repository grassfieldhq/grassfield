import QtQuick
import QtTest
import "../../packaging/greetd/ui/Login.js" as Logic

// The login greeter's pure rules (ADR-0071; packaging/greetd/ui/Login.js): what to do with each message of greetd's conversation,
// which words reach the screen after a failed attempt, the keyboard layouts the launcher exported.
TestCase {
    name: "GreeterLogic"

    function test_promptAction() {
        // (responseRequired, echoResponse, held)
        compare(Logic.promptAction(false, false, true), "show");
        compare(Logic.promptAction(false, false, false), "show");
        compare(Logic.promptAction(true, false, true), "answer");
        // A second secret prompt: the password was answered already, nothing is left to give.
        compare(Logic.promptAction(true, false, false), "refuse-secret");
        // A visible prompt (a user name, a one-time code) is never answered with the password, held or not.
        compare(Logic.promptAction(true, true, true), "refuse-visible");
        compare(Logic.promptAction(true, true, false), "refuse-visible");
    }

    function test_failureText() {
        const generic = "Wrong password";
        compare(Logic.failureText("pam_authenticate: AUTH_ERR", "", generic), generic);
        compare(Logic.failureText("Authentication failure", "", generic), generic);
        compare(Logic.failureText("", "", generic), generic);
        compare(Logic.failureText(undefined, undefined, generic), generic);
        compare(Logic.failureText("Sorry, try again.", "", generic), generic);
        // PAM's own words win when they say more: a locked account.
        compare(Logic.failureText("pam_authenticate: AUTH_ERR", "The account is locked for 10 minutes.", generic), "The account is locked for 10 minutes.");
        compare(Logic.failureText("Your account has expired.", "", generic), "Your account has expired.");
    }

    function test_cleanText() {
        compare(Logic.clean("a\nb\u0007c"), "a b c");
        compare(Logic.clean("x".repeat(500)).length, 160);
        compare(Logic.clean(null), "");
    }

    function test_layouts() {
        compare(JSON.stringify(Logic.layouts("us,fr", "")), JSON.stringify([{code: "us", variant: ""}, {code: "fr", variant: ""}]));
        compare(JSON.stringify(Logic.layouts("us,fr", ",oss")), JSON.stringify([{code: "us", variant: ""}, {code: "fr", variant: "oss"}]));
        compare(Logic.layouts("", "").length, 0);
        // Not a layout code: dropped, not run.
        compare(Logic.layouts("us;rm -rf,fr", "").length, 1);
        // Without XKB's names (unread, unreadable): the codes.
        compare(Logic.layoutLabel({code: "fr", variant: "oss"}), "fr (oss)");
        compare(Logic.layoutLabel({code: "us", variant: ""}), "us");
        compare(Logic.layoutLabel({code: "us", variant: ""}, {}), "us");
        compare(Logic.layoutLabel(undefined), "");
        compare(Logic.nextIndex(0, 2), 1);
        compare(Logic.nextIndex(1, 2), 0);
        compare(Logic.nextIndex(0, 0), 0);
    }

    // The layout button's readable name: XKB's own names, from its rules list (the initials moved to Grassfield.Ui's LockFace.js,
    // tested in tests/security/tst_lockmachine.qml).
    function test_xkbNames() {
        const lst = "! model\n  pc105           Generic 105-key PC\n\n! layout\n  us              English (US)\n  fr              French\n"
            + "  bad;x           Nope\n\n! variant\n  oss             fr: French (alt.)\n  intl            us: English (US, intl., with dead keys)\n"
            + "\n! option\n  grp             Switching to another layout\n";
        const n = Logic.xkbNames(lst);
        compare(n.layouts.us, "English (US)");
        compare(n.layouts.fr, "French");
        compare(n.layouts.pc105, undefined, "a model is not a layout");
        compare(n.layouts["bad;x"], undefined);
        compare(n.variants["fr/oss"], "French (alt.)");
        compare(n.variants["us/intl"], "English (US, intl., with dead keys)");
        compare(n.layouts.grp, undefined, "an option is not a layout");
        compare(Logic.layoutLabel({code: "us", variant: ""}, n), "English (US)");
        compare(Logic.layoutLabel({code: "fr", variant: "oss"}, n), "French (alt.)");
        // A variant XKB does not name: the layout's name and the variant's code.
        compare(Logic.layoutLabel({code: "fr", variant: "bepo"}, n), "French (bepo)");
        // A layout XKB does not name: the code.
        compare(Logic.layoutLabel({code: "zz", variant: ""}, n), "zz");
        // Cut to fit the foot at 1366 x 768.
        const long = Logic.layoutLabel({code: "us", variant: "intl"}, {layouts: {}, variants: {"us/intl": "x".repeat(60)}});
        compare(Array.from(long).length, 32);
        verify(long.endsWith("…"));
        compare(JSON.stringify(Logic.xkbNames("")), JSON.stringify({layouts: {}, variants: {}}));
        compare(JSON.stringify(Logic.xkbNames(undefined)), JSON.stringify({layouts: {}, variants: {}}));
    }

    // The names of the machine's own rules list, when it is installed (xkeyboard-config).
    function test_installedRules() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "file:///usr/share/X11/xkb/rules/evdev.lst", false);
        xhr.send();
        if (xhr.responseText.length === 0)
            skip("no /usr/share/X11/xkb/rules/evdev.lst here");
        const n = Logic.xkbNames(xhr.responseText);
        compare(Logic.layoutLabel({code: "us", variant: ""}, n), "English (US)");
        compare(Logic.layoutLabel({code: "fr", variant: ""}, n), "French");
        compare(Logic.layoutLabel({code: "fr", variant: "oss"}, n), "French (alt.)");
    }
}
