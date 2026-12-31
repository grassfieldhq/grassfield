pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import Quickshell
import Quickshell.Io
import qs.jose
import qs.notifications
import qs.search
import qs.services

// "Look Through My Things" on the REAL Jose, her panel, Affairs and curl, against stand-ins for Ollama and busctl (tests/shell/jose_affairs.sh). Prints
// "jose-affairs: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0
    readonly property JosePanel panel: loader.item as JosePanel

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function after(ms: int, then: var): void {
        const from = Date.now();
        when(ms + " ms", () => Date.now() - from >= ms, then);
    }

    function finish(): void {
        console.log(failures.length === 0 ? "jose-affairs: PASS" : "jose-affairs: FAIL " + failures.join("; "));
        Qt.exit(failures.length === 0 ? 0 : 1);
    }

    Timer {
        interval: 10
        repeat: true
        running: true
        onTriggered: {
            const u = root.until ?? {cond: () => false};
            if (++root.ticks > 800) {
                root.until = null;
                root.check("waited in vain for " + root.waited, false);
                root.finish();
            } else if (u.cond()) {
                root.until = null;
                u.then();
            }
        }
    }

    FloatingWindow {
        implicitWidth: 1366
        implicitHeight: 768

        Loader {
            id: loader
            active: Jose.open
            focus: true
            sourceComponent: JosePanel {}
        }
    }

    function named(name: string): var {
        const items = [root.panel];
        while (items.length > 0) {
            const item = items.pop();
            if (item.objectName === name)
                return item;
            for (const c of item.children)
                items.push(c);
        }
        return null;
    }

    function ask(text: string, then: var): void {
        named("joseField").text = text;
        Jose.placeSince = 0;
        const before = Jose.last;
        Jose.submit();
        when("the answer to " + text, () => Jose.last !== before && Jose.last !== null && Jose.last.state !== "waiting", then);
    }

    readonly property string config: Quickshell.env("GRASSFIELD_CONFIG_HOME") + "/grassfield.json"

    Process {
        id: sh
    }

    // What José may look through, as Settings writes it.
    function on(keys: var): void {
        const entries = {};
        for (const k of ["memos", "messages", "notifications"])
            entries[k] = keys.indexOf(k) >= 0;
        sh.command = ["sh", "-c", "printf '%s' \"$2\" >\"$1\"", "sh", root.config, JSON.stringify({version: 1, jose: {looksIn: entries}, notifications: {appPreviews: [{app: "Vault", previews: "never"}]}})];
        sh.running = true;
    }

    function note(app: string, summary: string, body: string): var {
        return {key: app, nid: -1, appName: app, appIcon: "", desktop: "", summary: summary, body: body, time: Date.now(), urgency: 1, transient: false, resident: false, actions: [], restored: false, origin: "", replyTo: ""};
    }

    Component.onCompleted: when("the settings", () => Settings.loaded, asShipped)

    function asShipped(): void {
        Connect.devices = [{id: "pixel", name: "Pixel", kind: "phone", reachable: true, battery: -1, charging: false, can: ["messages"]}, {id: "tablet", name: "Tablet", kind: "tablet", reachable: true, battery: -1, charging: false, can: ["files"]}];
        Connect.callers = [{phone: "AA:BB:CC:00:11:22", name: "iPhone"}];
        Notifications.setHistory([note("Bank", "Your card was paid", "12 €"), note("Vault", "Secret", "of the plumber")]);
        Jose.show();
        when("the model", () => Jose.able, () => {
            check("nothing is looked through as shipped", !Jose.looksThrough && !named("joseLookThrough").visible);
            Jose.lookThrough();
            check("not even when it is asked for", Jose.given === null);
            on(["memos", "messages", "notifications"]);
            when("the switches", () => Jose.places === "Memos, Messages, Notifications", all);
        });
    }

    function all(): void {
        check("offered then, and it says what", named("joseLookThrough").visible);
        named("joseLookThrough").clicked();
        check("said while it reads: " + named("joseGiven").visible, Jose.reading && Jose.ofAffairs && !named("joseLookThrough").visible);
        named("joseField").text = "too early";
        Jose.placeSince = 0;
        Jose.submit();
        check("nothing is asked before", Jose.last === null);
        named("joseField").text = "";
        when("what is there", () => !Jose.reading, () => {
            check("for this computer alone: " + JSON.stringify(Jose.choices), Jose.given.kind === "own" && Jose.choices.length === 1 && Jose.to === "");
            check("nothing goes without a question: " + Jose.chosenTitle, Jose.given.start === "Memos, Messages, Notifications" && Jose.commands.length === 0 && Jose.chosen.passages.length === 0 && named("joseGivenNote").text.startsWith("Type a question: what they say"));
            named("joseField").text = "when is the concert";
            check("nor when none has its words: " + named("joseGivenNote").text, named("joseGivenNote").text === "None of them has these words." && !named("joseAsk").enabled);
            Jose.placeSince = 0;
            Jose.submit();
            check("asked all the same, it stays", Jose.last === null && Jose.draft === "when is the concert");
            named("joseField").text = "secret of the vault";
            check("an app that never shows its text is not there: " + JSON.stringify(Jose.chosenQuotes), Jose.chosen.how === "none");
            named("joseField").text = "when was my card paid";
            check("a notification: " + JSON.stringify(Jose.chosenQuotes), Jose.chosenQuotes.length === 1 && Jose.chosenQuotes[0].head.endsWith("· Notification") && Jose.chosenQuotes[0].text.startsWith("Bank, ") && Jose.chosenQuotes[0].text.endsWith("Your card was paid\n12 €"));
            named("joseField").text = "cite it: when does the plumber come";
            check("the messages of that day, together: " + JSON.stringify(Jose.chosenQuotes), named("josePassages").visible && Jose.chosenQuotes.length === 1 && Jose.chosenQuotes[0].head.endsWith("· Messages") && Jose.chosenQuotes[0].text.startsWith("With Ana, "));
            ask("cite it: when does the plumber come", () => {
                check("the answer stands over what it cites", Jose.last.state === "done" && Jose.last.quotes.length === 1 && Jose.last.quotes[0].text.indexOf("plumber") > 0);
                check("they stay for the next question", Jose.ofAffairs && Jose.given.file !== null);
                ask("which locker is mine", () => {
                    instead();
                });
            });
        });
    }

    // A file was being read when they were asked for: it does not come in their place.
    function instead(): void {
        Jose.askAbout("/nowhere/lease hold.pdf");
        check("a file is read: " + Jose.note, Jose.reading && !Jose.ofAffairs);
        Jose.lookThrough();
        when("what is there, not the file", () => Jose.given !== null && !Jose.reading, () => {
            check("theirs: " + JSON.stringify(Jose.given), Jose.ofAffairs && JSON.stringify(Jose.given.file).indexOf("lease") < 0 && JSON.stringify(Jose.given.file).indexOf("Locker") > 0);
            Popups.close();
            when("the panel to fold", () => !Jose.open, folded);
        });
    }

    function folded(): void {
        check("what was read goes with the panel", Jose.given === null);
        Jose.clear();
        Jose.show();
        when("the panel again", () => Jose.open && Jose.able, () => {
            Jose.lookThrough();
            check("again", Jose.reading);
            on(["notifications"]);
            when("a switch that is turned off", () => Jose.places === "Notifications", () => {
                check("drops what was being read", Jose.given === null);
                Notifications.setHistory([]);
                Jose.lookThrough();
                when("nothing there", () => Jose.given === null, () => {
                    check("said: " + Jose.note, Jose.note === "There is nothing there yet.");
                    Connect.devices = [];
                    Connect.callers = [];
                    on(["messages"]);
                    when("no phone", () => Jose.places === "", () => {
                        check("no phone gives its messages: nothing to look through", !Jose.looksThrough);
                        finish();
                    });
                });
            });
        });
    }
}
