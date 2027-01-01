pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.jose
import qs.platform
import qs.search
import qs.services

// Say (ADR-0094 D-10; docs/specs/say.md) on the REAL Search, José, her models, curl and services, against search_say.d/ollama.py, over the test's
// own files (tests/shell/search_say.sh). Prints "search-say: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0

    // The results without the ways on that Search offers when nothing is found (Search.elsewhere), and whether it says that nothing was.
    readonly property var rows: search.items.filter(i => i.kind !== "elsewhere")
    readonly property bool none: search.nothingFound || search.groups.some(g => g.id === "elsewhere")

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function finish(): void {
        console.log(failures.length === 0 ? "search-say: PASS" : "search-say: FAIL " + failures.join("; "));
        Qt.exit(failures.length === 0 ? 0 : 1);
    }

    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            const u = root.until;
            if (u === null)
                return;
            // Counted first: a condition that throws ends the test too.
            if (++root.ticks > 400) {
                root.check("waited in vain for " + root.waited + " (" + JSON.stringify(root.last) + ")", false);
                root.until = null;
                root.finish();
            } else if (u.cond()) {
                root.until = null;
                u.then();
            }
        }
    }

    // The compositor: two windows of Paper, the second one used last.
    QtObject {
        id: fakeWindows

        property bool canTile: true
        property bool canArrange: false
        property var toplevels: ({values: [{appId: "org.test.Paper", address: "a1"}, {appId: "org.test.Paper", address: "a2"}]})
        property var calls: []

        function toplevelByAddress(address: string): var {
            return toplevels.values.find(t => t.address === address) ?? null;
        }
        function addressOf(top: var): string {
            return top.address;
        }
        function isMinimized(top: var): bool {
            return false;
        }
        function mostRecent(list: var): var {
            return list.length > 0 ? list[list.length - 1] : null;
        }
        function tile(top: var, place: string): bool {
            calls.push("tile " + top.address + " " + place);
            fakeTiling.places = Object.assign({}, fakeTiling.places, {[top.address]: {place: place, layout: "", zone: -1, group: 0}});
            return true;
        }
    }

    // The plugin's reply about the windows' places, one event-loop turn later as the real one.
    QtObject {
        id: fakeTiling

        property var places: ({})
        signal placesRead

        function refresh(): void {
            Qt.callLater(() => placesRead());
        }
    }

    Search {
        id: search
        showDocuments: false
        showRecents: false
        // As shell.qml does.
        onJose: (text, to, act, by, whole) => Jose.receive(text, to, act, by, whole)
    }

    Connections {
        target: Jose

        function onKeep(text: string): void {
            search.keepLast(text);
        }
    }

    // As the Overlay does: the window that had the keyboard is remembered while a popup is open.
    Connections {
        target: Popups

        function onActiveChanged(): void {
            if (Popups.active)
                FocusReturn.opened("popup");
            else
                FocusReturn.closed("popup", false);
        }
    }

    readonly property var last: Jose.last

    // A button, once the time to read is over.
    function press(id: string): void {
        Jose.since = 0;
        Jose.run(id);
    }

    function row(kind: string): var {
        return search.items.find(i => i.kind === kind) ?? null;
    }

    // The window in front when Search opens, null for none: there is no compositor here.
    property var over: null

    // Says `text` through its row, as Return does, then goes on once the answer is there.
    function say(text: string, then: var): void {
        if (!search.open)
            search.show("");
        if (root.over !== null)
            FocusReturn.previous = root.over;
        search.setQuery(text);
        if (row("say") === null) {
            check("no row for: " + text, false);
            finish();
            return;
        }
        search.activate(row("say"), false);
        when("an answer to: " + text, () => root.last !== null && root.last.state !== "waiting", then);
    }

    // The list was there long enough to be read.
    function read(then: var): void {
        const from = Date.now();
        when("the time to read", () => Date.now() - from > Tokens.panelAlertArmMs + 50, then);
    }

    function ids(): string {
        return root.last.actions.map(a => a.id).join(" ");
    }

    function shows(name: string, text: string, message: string, actions: string): void {
        const d = root.last;
        check(name + ": " + JSON.stringify(d), d !== null && d.text === text && d.message === message && ids() === actions);
    }

    Component.onCompleted: {
        Audio.sinkOverride = fakeSink;
        Steps.windows = fakeWindows;
        Steps.tiling = fakeTiling;
        search.show("");
        when("the apps and a model", () => search.appRecords.length === 2 && search.localModel.model !== "" && Settings.loaded, offered);
    }

    function offered(): void {
        search.localModel.wanted = "other:1b";
        search.setQuery("dark and paper left");
        check("the model that was chosen did not pass: Ask only", search.localModel.model === "other:1b" && row("say") === null && row("ask") !== null);
        const told = JSON.parse(search.ipc.localModels());
        check("Settings hears which one passed: " + JSON.stringify(told), told.models.map(m => m.say).join() === "false,true" && told.sayWith === "qwen3.5:4b");
        // Without a choice, the one that passed, though the other is first by name (audit of 2026-12-30, IA-04).
        search.localModel.wanted = "";
        when("the row", () => row("say") !== null, () => {
            check("before Ask, under a word of its own", search.items.map(i => i.kind).slice(-2).join() === "say,ask" && search.groups.some(g => g.id === "say"));
            check("the row says where the sentence goes", row("say").title === "dark and paper left" && row("say").subtitle === "On this computer. Shows the actions");
            search.setQuery("zqx zqy");
            check("nothing found stays said, and nothing is chosen for the person", root.none && search.selected === -1 && root.rows.length === 2);
            for (const none of ["dark", "is it dark now?", "why is it slow", "summarize this", "translate hello to French"]) {
                search.setQuery(none);
                check("no row for: " + none, row("say") === null);
            }
            search.showCommands = false;
            search.setQuery("dark and paper left");
            check("commands turned off in Settings: no row", row("say") === null);
            search.showCommands = true;
            search.setQuery("");
            say("at work: dark, louder and paper left", listed);
        });
    }

    function listed(): void {
        shows("the list, in the words of the commands", "• Dark Appearance\n• Set Volume to 60%\n• Move Paper: Left", "Nothing has changed yet.", "run");
        check("nothing ran", Settings.appearance === "light" && fakeWindows.calls.length === 0);
        Jose.run("run");
        check("a Return as it comes runs nothing", Settings.appearance === "light" && root.last.message === "Nothing has changed yet.");
        read(() => {
            Jose.run("run");
            when("the end of the list", () => root.last.state !== "waiting", ran);
        });
    }

    function ran(): void {
        shows("what was done", "• Dark Appearance\n• Set Volume to 60%\n• Move Paper: Left", "Done.", "done undo keep");
        check("Undo All, by its name", root.last.actions[1].text === "Undo All");
        check("it was done, on the window used last", Settings.appearance === "dark" && Math.round(fakeSink.audio.volume * 100) === 60 && fakeWindows.calls.join() === "tile a2 left");
        // The person changes one of them.
        fakeSink.audio.volume = 0.3;
        press("undo");
        when("the undo", () => fakeWindows.calls.length === 2, () => {
            check("put back, but for what the person changed", Settings.appearance === "light" && Math.round(fakeSink.audio.volume * 100) === 30 && fakeWindows.calls[1] === "tile a2 previous");
            check("said so: " + root.last.message, root.last.message === "Undone, except what you changed since." && ids() === "done");
            press("done");
            check("Done folds the panel", !Jose.open);
            say("at work: open paper then this window left", front);
        });
    }

    function front(): void {
        shows("no window in front: nothing runs", "• Open Paper (can’t be undone)\n• No window is in front", "Nothing runs until every line can.", "");
        root.over = {address: "a1"};
        say("at work: open paper then this window left", () => {
            shows("what cannot be undone says so", "• Open Paper (can’t be undone)\n• Move Window: Left", "Nothing has changed yet.", "run");
            read(() => {
                // The window closes before Return.
                fakeWindows.toplevels = {values: [{appId: "org.test.Paper", address: "a2"}]};
                Jose.run("run");
                shows("what changed since is read again", "• Open Paper (can’t be undone)\n• Move Window: Left (no such window is open)", "Nothing runs until every line can.", "");
                say("two apps", () => {
                    shows("an app that is not there, two that answer, a thing this computer lacks",
                        "• No app is called “Zebra”\n• “Pap” can be several apps: Papaya, Paper\n• Arrange Windows: Left & Right (not on this computer now)", "Nothing runs until every line can.", "");
                    say("at work: empty the trash", refused);
                });
            });
        });
    }

    function refused(): void {
        check("what is not in the list is said: " + JSON.stringify(root.last), root.last.state === "done" && root.last.text === "" && root.last.message.indexOf("can’t do all of this") > 0 && ids() === "ask");
        say("an unknown action", () => {
            shows("an unknown action refuses the whole answer", "", "José’s answer can’t be used, so nothing was run.", "ask");
            check("as a failure", root.last.state === "failed");
            say("no json here", () => {
                check("so does another form", root.last.state === "failed" && ids() === "ask");
                press("ask");
                check("Ask puts the sentence as a question", !root.last.act && root.last.asked === "no json here" && !Jose.past.some(e => e.asked === "no json here"));
                when("its answer", () => root.last.state !== "waiting", keeping);
            });
        });
    }

    function keeping(): void {
        say("work mode: dark", () => read(() => {
            Jose.run("run");
            when("the end of one", () => root.last.state !== "waiting", () => {
                check("one action: Undo", root.last.actions[1].text === "Undo");
                press("keep");
                check("Keep asks for a name, from the sentence: " + search.query, search.naming && search.query === "work mode" && !Jose.open);
                search.activate(root.rows[0], false);
                check("kept", !search.naming && search.items.some(i => i.kind === "command" && i.title === "work mode"));
                say("work mode: light", () => read(() => {
                    Jose.run("run");
                    when("the end of it", () => root.last.state !== "waiting", stale);
                }));
            });
        }));
    }

    function stale(): void {
        check("light", Settings.appearance === "light");
        // Another list runs from elsewhere.
        Steps.run([{action: "volume", value: 80}]);
        press("undo");
        check("Undo is of this list only: " + root.last.message, root.last.message === "This can’t be undone any more." && Math.round(fakeSink.audio.volume * 100) === 80);
        search.show("");
        search.setQuery("never answered");
        search.activate(row("say"), false);
        when("its request", () => Jose.waiting && root.last.asked === "never answered", () => {
            check("it waits, with Stop", root.last.state === "waiting" && ids() === "stop" && root.last.message === "Choosing the actions…");
            read(() => {
                Jose.run("stop");
                check("stopped", root.last.message === "Stopped" && ids() === "again");
                say("work mode: dark", () => read(() => {
                    SessionState.locked = true;
                    check("a lock folds the panel", !Jose.open);
                    Jose.run("run");
                    check("and nothing runs behind it", Settings.appearance === "light");
                    SessionState.locked = false;
                    Jose.clear();
                    Jose.run("run");
                    check("a new conversation forgets the list", Settings.appearance === "light" && root.last === null);
                    finish();
                }));
            });
        });
    }

    component Mixer: QtObject {
        property real volume: 0.5
        property bool muted: false
    }

    // The output.
    QtObject {
        id: fakeSink
        property Mixer audio: Mixer {}
        property var properties: ({})
        property string name: "fake"
        property string description: "Fake"
        property string nickname: ""
        property int id: 1
        property bool ready: true
    }
}
