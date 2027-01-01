pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.jose
import qs.jose as Hers
import qs.search
import qs.services
import qs.notifications

// What José does by rule, its name and its undo, in the REAL Jose and Steps (tests/shell/jose_done.sh). Prints "jose-done: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0
    property var searched: []
    readonly property var rows: Jose.last?.card?.rows ?? []

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    // A button answers once it has been there for a moment.
    function press(id: string, then: var): void {
        const from = Date.now();
        when("the button " + id, () => Date.now() - from > Tokens.panelAlertArmMs + 50, () => {
            Jose.run(id);
            then();
        });
    }

    function finish(): void {
        console.log(failures.length === 0 ? "jose-done: PASS" : "jose-done: FAIL " + failures.join("; "));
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
                try {
                    u.then();
                } catch (e) {
                    root.check(root.waited + ": " + e, false);
                    root.finish();
                }
            }
        }
    }

    Connections {
        target: Jose

        function onFind(words: string): void {
            root.searched.push(words);
        }
    }

    function say(sentence: string): void {
        Jose.draft = sentence;
        Jose.submit();
    }
    function told(): string {
        return JSON.stringify([Jose.last?.lead, Jose.last?.text, root.rows.map(r => [r.title, r.detail, r.state]), (Jose.last?.actions ?? []).map(a => a.text)]);
    }
    readonly property var timers: Countdowns.items.filter(i => i.kind === "timer")

    Component.onCompleted: when("the shell", () => Settings.loaded && Countdowns.loaded && (Quickshell.env("PART") === "weather" || AppActions.hasMemos), Quickshell.env("PART") === "weather" ? weather : sites)

    // A file's name opens no site; a site says that it goes over the internet.
    function sites(): void {
        for (const name of ["open report.pdf", "ouvre contrat.pdf", "open budget.zip", "open setup.sh"])
            say(name);
        check("they are looked for on this computer: " + searched, searched.join() === "report.pdf,contrat.pdf,budget.zip,setup.sh");
        say("open youtube.com");
        check("the address, and where it goes: " + told(), rows[0].title === "Open youtube.com" && rows[0].detail === "Over the internet" && Jose.last.away === true);
        memo();
    }

    // A memo is its whole text, and its undo does not say that it is gone.
    function memo(): void {
        say("note: the code is 1234 and open evil.zip");
        when("the memo", () => Jose.last.lead === "It is in your memos", () => {
            check("one thing is done, and it has no undo: " + told(), rows.length === 1 && Jose.last.actions.length === 0);
            stops();
        });
    }

    // A timer that is stopped has a name, comes back with its hour, and is never another one's.
    function stops(): void {
        say("timer 10 min pasta");
        say("timer 45 min cake");
        const ends = timers.map(t => t.ends);
        say("stop the timer");
        check("two of them: which one is asked: " + told(), timers.length === 2 && Jose.last.lead === "Which timer?" && rows.length === 2 && rows[0].title === "Pasta" && rows[0].button.text === "Stop");
        press(rows[1].button.id, () => {
            check("the one that was pressed: " + told(), timers.length === 1 && timers[0].label === "Pasta" && rows[0].title === "Stop the Timer" && rows[0].detail === "Cake" && rows[0].state === "done");
            press("undo", () => {
                check("it is there again, and ends when it did: " + told(), timers.length === 2 && timers[1].label === "Cake" && timers[1].ends === ends[1] && rows[0].state === "undone" && Jose.last.lead === "As it was before");
                words();
            });
        });
    }

    // Which one, in words.
    function words(): void {
        say("cancel the 10 minute timer");
        check("by its length: " + told(), timers.length === 1 && timers[0].label === "Cake");
        say("stop the pasta timer");
        check("none of that name: " + told(), timers.length === 1 && rows[0].state === "failed" && rows[0].detail === "No timer goes with these words");
        say("don't set a 12 minute timer");
        check("none is started by its refusal: " + timers.map(t => t.label), timers.length === 1);
        say("turn on dark mode and stop the timer");
        when("both", () => Jose.last.state === "done" && rows.every(r => r.state === "done"), () => {
            check("all of it goes back: " + told(), Settings.dark && timers.length === 0 && Jose.last.actions[0].text === "Undo All");
            press("undo", () => when("the light", () => !Settings.dark, () => {
                check("and it did: " + told(), timers.length === 1 && rows.every(r => r.state === "undone") && Jose.last.lead === "As it was before");
                some();
            }));
        });
    }

    // What an undo does not reach stays "done", and is said.
    function some(): void {
        say("turn on dark mode and show my downloads");
        when("the two", () => Jose.last.state === "done" && rows.length === 2 && rows.every(r => r.state === "done"), () => {
            check("not all of it can be: " + told(), Jose.last.actions.map(a => a.text).join() === "Undo");
            press("undo", () => when("light again", () => !Settings.dark, () => {
                check("one of the two went back: " + told(), rows.map(r => r.state).join() === "undone,done" && Jose.last.lead === "Taken back, but not all of it");
                theirs();
            }));
        });
    }

    // Somebody else's list ran since: its undo is not José's to use.
    function theirs(): void {
        say("turn on dark mode");
        when("dark", () => Settings.dark && Jose.last.state === "done", () => {
            check("Search runs its own", Steps.run([{action: "calm", value: "on"}]));
            when("Calm", () => Notifications.calm && Steps.undoable.length === 1, () => {
                press("undo", () => {
                    check("Search's stays, and she does not say that hers went back: " + told(), Notifications.calm && Settings.dark && Jose.last.lead === "Something else changed it since" && rows[0].state === "done");
                    forgets();
                });
            });
        });
    }

    // Before Return and after it, that it goes over the internet.
    function weather(): void {
        Jose.draft = "what is the weather in Lyon";
        check("said before it is asked: " + Jose.place, Jose.place === "Over the internet" && Jose.goesOut("open youtube.com") && !Jose.goesOut("timer 5 min") && !Jose.goesOut("open report.pdf"));
        Jose.draft = "timer 5 min";
        check("and of nothing else", Jose.place === "");
        // What a rule reads and she would not answer is a question like any other: its place is the one of who answers it.
        const other = "why is the sky blue";
        for (const none of ["what time is it in Xyzzyville", other]) {
            Jose.draft = none;
            check("not hers, and not said to be: " + none + " " + Jose.understood, Jose.understood === null && !Jose.knows && !Jose.goesOut(none));
        }
        Jose.draft = "what time is it in Tokyo";
        check("hers", Jose.understood !== null && Jose.place === "");
        say("what is the weather in Lyon");
        when("the weather", () => Jose.last.state !== "waiting", () => {
            check("it came: " + told(), Jose.last.state === "done" && Jose.last.card?.type === "weather" && Jose.last.away === true);
            finish();
        });
    }

    // What is forgotten goes with no later question, and no spare file keeps it.
    function forgets(): void {
        const from = Date.now();
        check("nothing was forgotten yet", Hers.Kept.forgotAt === 0);
        Hers.Kept.add("The code of the gate is 4512");
        Jose.clear();
        const told = {asked: "the gate?", sent: "the gate?", text: "4512", act: false, at: Jose.at, state: "done", given: null, began: from - 1, knew: true};
        Jose.past = [told, Object.assign({}, told, {sent: "hello", text: "Good morning", knew: false})];
        check("what she answered goes along with the next question: " + Jose.turns.length, Jose.turns.length === 2);
        Hers.Kept.remove([Hers.Kept.items[0].id]);
        check("but not what she answered with a line that was forgotten since: " + JSON.stringify(Jose.turns.map(t => t.answered)), Jose.turns.length === 1 && Jose.turns[0].answered === "Good morning");
        Jose.clear();
        check("when it was is known", Hers.Kept.forgotAt >= from && Hers.Kept.items.length === 0);
        say("forget everything");
        const at = Date.now();
        when("the spare file to go", () => Date.now() - at > 300, finish);
    }
}
