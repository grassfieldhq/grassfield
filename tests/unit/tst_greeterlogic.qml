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

    // UI audit 2026-12-09, 10.5: PAM's words go behind Show Details, never as the message; "" for a plain wrong password.
    function test_failureReason() {
        compare(Logic.failureReason("pam_authenticate: AUTH_ERR", ""), "");
        compare(Logic.failureReason("Authentication failure", ""), "");
        compare(Logic.failureReason("", ""), "");
        compare(Logic.failureReason(undefined, undefined), "");
        compare(Logic.failureReason("Sorry, try again.", ""), "");
        compare(Logic.failureReason("pam_authenticate: AUTH_ERR", "Authentication failure"), "");
        // PAM's own words when they say more: a locked account, an expired one.
        compare(Logic.failureReason("pam_authenticate: AUTH_ERR", "The account is locked for 10 minutes."), "The account is locked for 10 minutes.");
        compare(Logic.failureReason("Your account has expired.", ""), "Your account has expired.");
        compare(Logic.failureReason("x", "a\nb"), "a b");
    }

    function test_cleanText() {
        compare(Logic.clean("a\nb\u0007c"), "a b c");
        compare(Logic.clean("x".repeat(500)).length, 160);
        compare(Logic.clean(null), "");
    }

    // Owner decision Q-31 (ADR-0071 A-14): the launcher's person accounts, validated.
    function test_accounts() {
        const list = Logic.accounts("ada:Ada Lovelace\nbuilder:\ngrace:Grace Hopper");
        compare(list.length, 3);
        compare(list[0].user, "ada");
        compare(list[0].name, "Ada Lovelace");
        compare(list[1].name, "");
        // Not a login name in the launcher's form, a repeat, a control character, a long name: skipped, kept once, cleaned, cut.
        const odd = Logic.accounts("Root:x\n../x:y\nada:A\nada:Again\nbob:B\u0007ob\n:empty\nlee:" + "n".repeat(100) + "\nmachine$:Box");
        compare(odd.map(a => a.user).join(","), "ada,bob,lee,machine$");
        compare(odd[1].name, "B ob");
        compare(Array.from(odd[2].name).length, 64);
        verify(odd[2].name.endsWith("…"));
        compare(Logic.accounts("").length, 0);
        compare(Logic.accounts(undefined).length, 0);
        let many = [];
        for (let i = 0; i < 40; i++)
            many.push("user" + i + ":User " + i);
        compare(Logic.accounts(many.join("\n")).length, Logic.ACCOUNTS_MAX);
    }

    function test_shownNameAndDefault() {
        compare(Logic.shownName({user: "builder", name: ""}), "builder");
        compare(Logic.shownName({user: "ada", name: "Ada Lovelace"}), "Ada Lovelace");
        compare(Logic.shownName(null), "");
        const list = [{user: "ada", name: ""}, {user: "grace", name: ""}];
        compare(Logic.defaultIndex(list, "grace"), 1);
        compare(Logic.defaultIndex(list, "nobody"), 0);
        compare(Logic.defaultIndex([], "ada"), 0);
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

    // A1-01, A1-02: the language of each account, and the layouts' names in it.
    function test_languagesAndLayoutTitles() {
        compare(Logic.languages("ada:fr_FR\nbob:de\nEvil Name:fr_FR\ncarol:fr_FR.UTF-8\ndave:\n:fr\nerin"), {ada: "fr_FR", bob: "de"});
        compare(Logic.languages(undefined), {});
        const names = "fr_FR\tFrançais (variante)\tAnglais (US)\nde\tFranzösisch\tEnglisch (US)";
        compare(Logic.layoutTitles(names, "fr_FR"), ["Français (variante)", "Anglais (US)"]);
        compare(Logic.layoutTitles(names, "de")[1], "Englisch (US)");
        compare(Logic.layoutTitles(names, "it"), [], "no names in that language: XKB's own are drawn");
        compare(Logic.layoutTitles(names, ""), []);
        compare(Logic.layoutTitles("fr\t" + "x".repeat(60), "fr")[0].length, Logic.LABEL_MAX);
        compare(Logic.layoutTitles(null, "fr"), []);
    }

    // ADR-0082: Restart and Shut Down are offered unless logind refuses them to this screen; it is asked again when a session opens or ends.
    function test_power() {
        compare(Logic.powerAnswer('s "no"\n'), "no");
        for (const other of ['s "yes"\n', 's "challenge"', 's "na"', "", undefined, "no", 's "none"'])
            compare(Logic.powerAnswer(other), "yes", String(other));
        const from = "/org/freedesktop/login1: org.freedesktop.login1.Manager.";
        verify(Logic.sessionsChanged(from + "SessionNew ('c7', objectpath '/org/freedesktop/login1/session/c7')"));
        verify(Logic.sessionsChanged(from + "SessionRemoved ('c7', objectpath '/org/freedesktop/login1/session/c7')"));
        for (const other of [from + "UserNew (uint32 963, objectpath '/org/freedesktop/login1/user/_963')", from + "PrepareForSleep (true,)",
                "/org/freedesktop/login1: org.freedesktop.DBus.Properties.PropertiesChanged ('org.freedesktop.login1.Manager', {}, @as [])", "", undefined])
            verify(!Logic.sessionsChanged(other), String(other));
    }
}
