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
        compare(Logic.layoutLabel({code: "fr", variant: "oss"}), "fr (oss)");
        compare(Logic.layoutLabel({code: "us", variant: ""}), "us");
        compare(Logic.layoutLabel(undefined), "");
        compare(Logic.nextIndex(0, 2), 1);
        compare(Logic.nextIndex(1, 2), 0);
        compare(Logic.nextIndex(0, 0), 0);
    }

    function test_initials() {
        compare(Logic.initials("Ada Lovelace"), "AL");
        compare(Logic.initials("ada"), "A");
        compare(Logic.initials(""), "");
        compare(Logic.initials("  grace  brewster  hopper "), "GH");
    }
}
