pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.platform
import qs.search
import qs.services

// Say (ADR-0094 D-10; docs/specs/say.md) on the REAL Search, its LocalModel, curl and services, against search_say.d/ollama.py, over the test's
// own files (tests/shell/search_say.sh). Prints "search-say: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0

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
                root.check("waited in vain for " + root.waited + " (" + JSON.stringify(search.detail) + ")", false);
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
    }

    function row(kind: string): var {
        return search.items.find(i => i.kind === kind) ?? null;
    }

    // Says `text` through its row, as Return does, then goes on once the answer is there.
    function say(text: string, then: var): void {
        if (!search.open)
            search.show("");
        search.setQuery(text);
        if (row("say") === null) {
            check("no row for: " + text, false);
            finish();
            return;
        }
        search.activate(row("say"), false);
        when("an answer to: " + text, () => search.detail !== null && search.detail.state !== "waiting", then);
    }

    // The list was there long enough to be read.
    function read(then: var): void {
        const from = Date.now();
        when("the time to read", () => Date.now() - from > Tokens.panelAlertArmMs + 50, then);
    }

    function ids(): string {
        return search.detail.actions.map(a => a.id).join(" ");
    }

    function shows(name: string, text: string, message: string, actions: string): void {
        const d = search.detail;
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
        search.setQuery("dark and paper left");
        check("the model that was chosen did not pass: Ask only", search.localModel.model === "other:1b" && row("say") === null && row("ask") !== null);
        const told = JSON.parse(search.ipc.localModels());
        check("Settings hears which one passed: " + JSON.stringify(told), told.models.map(m => m.say).join() === "false,true" && told.sayWith === "qwen3.5:4b");
        search.localModel.wanted = "qwen3.5:4b";
        when("the row", () => row("say") !== null, () => {
            check("before Ask, under a word of its own", search.items.map(i => i.kind).slice(-2).join() === "say,ask" && search.groups.some(g => g.id === "say"));
            check("the row says where the sentence goes", row("say").title === "dark and paper left" && row("say").subtitle === "On this computer, with qwen3.5:4b. Shows the actions");
            search.setQuery("zqx zqy");
            check("nothing found stays said, and nothing is chosen for the person", search.nothingFound && search.selected === -1 && search.items.length === 2);
            for (const none of ["dark", "is it dark now?", "why is it slow", "summarize this", "translate hello to French"]) {
                search.setQuery(none);
                check("no row for: " + none, row("say") === null);
            }
            search.showCommands = false;
            search.setQuery("dark and paper left");
            check("commands turned off in Settings: no row", row("say") === null);
            search.showCommands = true;
            search.setQuery("");
            say("dark, louder and paper left", listed);
        });
    }

    function listed(): void {
        shows("the list, in the words of the commands", "• Dark Appearance\n• Set Volume to 60%\n• Move Paper: Left", "Nothing has changed yet.", "run");
        check("nothing ran", Settings.appearance === "light" && fakeWindows.calls.length === 0);
        search.runDetailAction("run");
        check("a Return as it comes runs nothing", Settings.appearance === "light" && search.detail.message === "Nothing has changed yet.");
        read(() => {
            search.runDetailAction("run");
            when("the end of the list", () => search.detail.state !== "waiting", ran);
        });
    }

    function ran(): void {
        shows("what was done", "• Dark Appearance\n• Set Volume to 60%\n• Move Paper: Left", "Done.", "done undo keep");
        check("Undo All, by its name", search.detail.actions[1].text === "Undo All");
        check("it was done, on the window used last", Settings.appearance === "dark" && Math.round(fakeSink.audio.volume * 100) === 60 && fakeWindows.calls.join() === "tile a2 left");
        // The person changes one of them.
        fakeSink.audio.volume = 0.3;
        search.runDetailAction("undo");
        when("the undo", () => fakeWindows.calls.length === 2, () => {
            check("put back, but for what the person changed", Settings.appearance === "light" && Math.round(fakeSink.audio.volume * 100) === 30 && fakeWindows.calls[1] === "tile a2 previous");
            check("said so: " + search.detail.message, search.detail.message === "Undone, except what you changed since." && ids() === "done");
            search.runDetailAction("done");
            check("Done closes Search", !search.open);
            say("open paper then this window left", front);
        });
    }

    function front(): void {
        shows("no window in front: nothing runs", "• Open Paper (can’t be undone)\n• No window is in front", "Nothing runs until every line can.", "");
        FocusReturn.previous = {address: "a1"};
        say("open paper then this window left", () => {
            shows("what cannot be undone says so", "• Open Paper (can’t be undone)\n• Move Window: Left", "Nothing has changed yet.", "run");
            read(() => {
                // The window closes before Return.
                fakeWindows.toplevels = {values: [{appId: "org.test.Paper", address: "a2"}]};
                search.runDetailAction("run");
                shows("what changed since is read again", "• Open Paper (can’t be undone)\n• Move Window: Left (no such window is open)", "Nothing runs until every line can.", "");
                say("two apps", () => {
                    shows("an app that is not there, two that answer, a thing this computer lacks",
                        "• No app is called “Zebra”\n• “Pap” can be several apps: Papaya, Paper\n• Arrange Windows: Left & Right (not on this computer now)", "Nothing runs until every line can.", "");
                    say("empty the trash", refused);
                });
            });
        });
    }

    function refused(): void {
        check("what is not in the list is said: " + JSON.stringify(search.detail), search.detail.state === "done" && search.detail.text === "" && search.detail.message.indexOf("can’t do all of this") > 0 && ids() === "ask");
        say("an unknown action", () => {
            shows("an unknown action refuses the whole answer", "", "The model’s answer can’t be used, so nothing was run.", "ask");
            check("as a failure", search.detail.state === "failed");
            say("no json here", () => {
                check("so does another form", search.detail.state === "failed" && ids() === "ask");
                search.runDetailAction("ask");
                check("Ask puts the sentence as a question", search.detail.id === "ask" && search.detail.title === "no json here");
                when("its answer", () => search.detail.state !== "waiting", keeping);
            });
        });
    }

    function keeping(): void {
        say("work mode: dark", () => read(() => {
            search.runDetailAction("run");
            when("the end of one", () => search.detail.state !== "waiting", () => {
                check("one action: Undo", search.detail.actions[1].text === "Undo");
                search.runDetailAction("keep");
                check("Keep asks for a name, from the sentence: " + search.query, search.naming && search.query === "work mode" && search.detail === null);
                search.activate(search.items[0], false);
                check("kept", !search.naming && search.items.some(i => i.kind === "command" && i.title === "work mode"));
                say("work mode: light", () => read(() => {
                    search.runDetailAction("run");
                    when("the end of it", () => search.detail.state !== "waiting", stale);
                }));
            });
        }));
    }

    function stale(): void {
        check("light", Settings.appearance === "light");
        // Another list runs from elsewhere.
        Steps.run([{action: "volume", value: 80}]);
        search.runDetailAction("undo");
        check("Undo is of this list only: " + search.detail.message, search.detail.message === "This can’t be undone any more." && Math.round(fakeSink.audio.volume * 100) === 80);
        search.setQuery("never answered");
        search.activate(row("say"), false);
        when("its request", () => search.question !== null && search.question.handle !== null, () => {
            check("it waits, with Stop", search.detail.state === "waiting" && ids() === "stop" && search.detail.message === "Choosing the actions…");
            read(() => {
                search.runDetailAction("stop");
                check("stopped", search.detail.message === "Stopped" && ids() === "again");
                say("work mode: dark", () => read(() => {
                    SessionState.locked = true;
                    check("a lock closes the list and forgets it", !search.open && search.detail === null && search.question === null && search.query === "");
                    search.runDetailAction("run");
                    SessionState.locked = false;
                    search.runDetailAction("run");
                    check("so it never runs", Settings.appearance === "light");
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
