pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.jose
import qs.search
import qs.services

// A question to a service on the REAL Search and the real grassfield-ask, whose agent and unit are stand-ins (tests/shell/search_ask_service.sh runs it
// and reads what the agent got). Prints "search-ask-service: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0

    // The results without the ways on that Search offers when nothing is found (Search.elsewhere), and whether it says that nothing was.
    readonly property var rows: search.items.filter(i => i.kind !== "elsewhere" && i.kind !== "say")
    readonly property var says: search.items.filter(i => i.kind === "say")
    readonly property bool none: search.nothingFound || search.groups.some(g => g.id === "elsewhere")

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    // Runs `then` once `cond` holds; 10 s without it is a failure.
    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function finish(): void {
        console.log(failures.length === 0 ? "search-ask-service: PASS" : "search-ask-service: FAIL " + failures.join("; "));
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
            if (u.cond()) {
                root.until = null;
                u.then();
            } else if (++root.ticks > 500) {
                root.check("waited in vain for " + root.waited + " (" + JSON.stringify(Jose.last) + " " + search.ipc.askServices() + ")", false);
                root.finish();
                root.until = null;
            }
        }
    }

    Component {
        id: later

        AskService {}
    }

    Search {
        id: search
        showApps: false
        showDocuments: false
        showRecents: false
        // As shell.qml does.
        onJose: (text, to, act, by, whole) => Jose.receive(text, to, act, by, whole)
    }

    readonly property var last: Jose.last

    // A button, once the time to read is over.
    function press(id: string): void {
        Jose.since = 0;
        Jose.run(id);
    }

    function told(): var {
        return JSON.parse(search.ipc.askServices())[0];
    }

    function ask(text: string): void {
        if (!search.open)
            search.show("");
        search.setQuery(text);
        search.activate(search.items.find(i => i.kind === "ask"), false);
    }

    function ended(): bool {
        return root.last !== null && root.last.state !== "waiting";
    }

    function ids(): string {
        return root.last.actions.map(a => a.id).join(" ");
    }

    // The configuration has José answer with Codex (search_ask_service.sh); the rest chooses by itself, as Settings does.
    Component.onCompleted: when("the choice of Settings", () => Models.codex.enabled, () => {
        check("one service at a time", !Models.claude.enabled && Models.chosen === "codex");
        Models.chosen = "";
        start();
    })

    function start(): void {
        search.show("");
        search.setQuery("zqx sky");
        check("off: no row", root.rows.length === 0);
        when("Settings to hear that the agent is there", () => told().state === "found", () => {
            check("off, it says so and no account", !told().on && told().account === "");
            Models.chosen = "claude";
            check("on: it is asked", told().on && told().state === "looking");
            when("the agent's account", () => told().state === "ready", offered);
        });
    }

    function offered(): void {
        check("its account: " + told().account, told().account === "a@b.example · max");
        search.setQuery("zqx sky");
        const row = root.rows[0];
        check("one row, that says where it goes: " + JSON.stringify(row), root.rows.length === 1 && row.key === "ask" && row.to === "claude" && row.title === "zqx sky" && row.subtitle === "Over the internet");
        check("it is not chosen for the person", search.selected === -1 && root.none);
        search.activateSelected(false);
        check("Return right after typing sends nothing", root.last === null && search.open);
        check("and one that shows the actions (Q-187): " + JSON.stringify(root.says), root.says.length === 1 && root.says[0].key === "say" && root.says[0].to === "claude" && root.says[0].subtitle === "Over the internet. Shows the actions");
        search.setQuery("summarize some words");
        check("no text command without a model of this computer: " + search.items.map(i => i.key), search.items.every(i => i.kind !== "text"));
        check("José says that it leaves the computer, and names nobody: " + Jose.place, Jose.to === "claude" && Jose.place === "Over the internet");
        ask("why is it blue?");
        check("it waits, with Stop, and goes there", root.last.state === "waiting" && ids() === "stop" && root.last.at === "claude");
        when("an answer", ended, answered);
    }

    function answered(): void {
        check("the whole answer, its marks off: " + root.last.text, root.last.text === "The sky is blue." && root.last.message === "José can be wrong." && ids() === "copy");
        Jose.clear();
        const lines = "first line\nthe rest of it";
        whole(lines);
        const long = "a long question " + "with many words ".repeat(12) + "and its end";
        whole(long);
        // Sent once it was read: the second of two quick Returns was meant for the row.
        ask(lines);
        Jose.submit();
        check("a second Return at once sends nothing", root.last === null && Jose.draft === lines);
        const from = Date.now();
        when("the time to read", () => Date.now() - from > Tokens.panelAlertArmMs + 50, read);
    }

    function read(): void {
        Jose.submit();
        check("Return sends it: " + JSON.stringify(root.last), root.last.state === "waiting" && root.last.asked === "first line\nthe rest of it" && ids() === "stop");
        when("the answer to the text shown whole", ended, given);
    }

    // A text its row cannot show whole stands in José's field, whole, and nothing leaves.
    function whole(text: string): void {
        ask(text);
        check("shown whole first: " + JSON.stringify([root.last, Jose.draft]), root.last === null && Jose.draft === text.trim() && Jose.place === "Over the internet" && Jose.to === "claude");
        Jose.clear();
    }

    // A text the person gave is read whole, with Send, whatever its length (Q-183).
    function given(): void {
        Jose.clear();
        Jose.given = {kind: "given", text: "Some selected words", name: "Selected text", words: 3, start: "Some selected words"};
        Jose.draft = "translate it";
        Jose.placeSince = 0;
        Jose.submit();
        check("nothing leaves before Send: " + JSON.stringify(root.last), root.last.state === "review" && root.last.text === "Some selected words" && root.last.actions[0].text === "Send" && root.last.message === "This text leaves your computer when you choose Send, and not before.");
        Jose.run("send");
        check("nor by a second Return", root.last.state === "review");
        press("send");
        check("Send sends it", root.last.state === "waiting" && root.last.given.name === "Selected text");
        when("the answer about it", ended, () => {
            check("it is answered: " + root.last.text, root.last.text === "The sky is blue." && Jose.given === null);
            Jose.clear();
            Jose.given = {kind: "own", text: "A message", name: "Message", words: 2, start: "A message"};
            check("the person's own things have no service to go to", !Jose.able && Jose.to === "");
            Jose.draft = "summarize it";
            Jose.placeSince = 0;
            Jose.submit();
            check("so nothing is asked, and it is said", root.last.at === "known" && root.last.to === "" && root.last.actions.map(a => a.id).join(" ") === "settings web");
            Jose.clear();
            slow();
        });
    }

    function slow(): void {
        ask("slow one");
        when("its first words", () => root.last.text !== "", () => {
            check("shown while it goes on", root.last.state === "waiting" && root.last.text === "The");
            Jose.run("stop");
            check("Stop keeps what came", root.last.state === "done" && root.last.text === "The" && ids() === "copy again");
            press("again");
            check("Try Again sends the same to the same", root.last.state === "waiting" && root.last.asked === "slow one" && root.last.at === "claude");
            when("the second try", () => root.last.text !== "", () => {
                Jose.lockChanged(true);
                check("a lock ends it", !Jose.waiting && root.last.state === "done");
                Jose.clear();
                ask("slow one");
                when("its words again", () => root.last.text !== "", () => {
                    Models.chosen = "";
                    check("and so does another choice in Settings, at once", !Jose.waiting && root.last.state === "done" && root.last.text === "The");
                    Models.chosen = "claude";
                    when("the service again", () => told().state === "ready", () => {
                        Jose.clear();
                        ask("limit me");
                        when("the end at a limit", ended, acts);
                    });
                });
            });
        });
    }

    // Things to do, chosen by a service: shown, and run by the person alone.
    function acts(): void {
        check("the reason in our words: " + root.last.message, root.last.state === "failed" && root.last.message.indexOf("limit") >= 0 && root.last.message.indexOf("canary") < 0 && ids() === "again");
        // The same, had it been asked of this computer: it does not leave for a company by one press.
        Jose.last = Object.assign({}, Jose.last, {to: "", at: "local"});
        press("again");
        check("Try Again does not change to a company: " + JSON.stringify([root.last, Jose.draft, Jose.note]), root.last.state === "failed" && Jose.draft === "limit me" && Jose.note === "José answers another way now: Over the internet. Press Return to ask again.");
        Jose.submit();
        check("nor by a second Return", root.last.state === "failed" && Jose.draft === "limit me");
        Jose.last = Object.assign({}, Jose.last, {act: true, actions: [{id: "ask", text: "Ask"}]});
        press("ask");
        check("nor does a sentence that is asked after all", root.last.state === "failed" && Jose.draft === "limit me" && Jose.note === "José answers another way now, so nothing was sent.");
        Jose.clear();
        search.show("");
        search.setQuery("get everything dark and show my downloads");
        search.activate(root.says[0], false);
        check("the row asks the service it names: " + JSON.stringify(root.last), root.last.state === "waiting" && root.last.to === "claude" && root.last.at === "claude");
        when("the list", ended, () => {
            check("its answer in a code fence is read, and shown: " + JSON.stringify(root.last), root.last.state === "done" && root.last.text.split("\n").length === 2 && root.last.text.startsWith("• Dark Appearance\n• ") && root.last.text.endsWith("(can’t be undone)"));
            check("the same service answers in the panel", Jose.to === "claude");
            Jose.clear();
            Jose.draft = "get everything dark and show my downloads";
            check("and José offers it first for what is typed there", Jose.acts && Jose.actsFirst);
            Jose.draft = "explain the tides to me";
            check("but second to an answer without a word of an action", Jose.acts && !Jose.actsFirst);
            Jose.clear();
            refused();
        });
    }

    function refused(): void {
        ask("give it a tool");
        when("the end of a loose agent", ended, () => {
            search.show("");
            check("it is stopped: " + root.last.message, root.last.state === "failed" && root.last.text === "" && root.last.message === "José can’t answer for now. Settings says what she needs." && ids() === "again settings");
            search.setQuery("zqx again");
            check("and its row is gone", root.rows.length === 0 && !Models.claude.ready);
            check("Settings hears it", told().state === "old");
            Models.claude.state = "ready";
            check("even when it says again that it can be asked", !Models.claude.ready && told().state === "old");
            // Search goes some seconds after its last use: the next one knows it too.
            const next = later.createObject(root, {service: Models.claude.service, enabled: true});
            next.state = "ready";
            let end = "";
            next.ask("zqx", {piece: () => {}, end: why => end = why});
            check("nor by a Search built after this one: " + end, !next.ready && next.summary().state === "old" && end === "old");
            next.destroy();
            search.localModel.found = {state: "present", models: ["m:1b"], readers: [], sizes: {"m:1b": 1}};
            search.setQuery("zqx here");
            check("the model of this computer does not take its place in silence: " + search.items.map(i => i.key), root.rows.length === 0 && !Jose.able);
            Jose.given = {kind: "own", text: "A message", name: "Message", words: 2, start: "A message"};
            check("but it has what never leaves this computer", Jose.able && Jose.to === "" && Jose.place === "");
            Jose.given = null;
            Models.chosen = "";
            search.setQuery("zqx there");
            check("chosen, it answers, and no other: " + search.items.map(i => i.key), root.rows.length === 1 && root.rows[0].key === "ask" && root.rows[0].to === "" && root.rows[0].subtitle === "On this computer");
            Models.chosen = "claude";
            search.localModel.found = {state: "absent", models: [], readers: [], sizes: {}};
            AskStopped.ids = [];
            Models.claude.state = "ready";
            search.setQuery("zqx again");
            check("(there again for the rest)", root.rows.length === 1);
            const row = root.rows[0];
            Models.chosen = "";
            search.setQuery("zqx off");
            check("not chosen any more: no row", root.rows.length === 0);
            Jose.clear();
            search.activate(row, false);
            check("and a row drawn before sends nothing", root.last === null);
            check("José has nobody to ask", !Jose.able);
            search.show("");
            other();
        });
    }

    // The second service: its own agent, in the same row.
    function other(): void {
        const codex = () => JSON.parse(search.ipc.askServices())[1];
        when("Settings to hear of the other agent", () => codex().state === "found", () => {
            Models.chosen = "codex";
            when("the other account", () => codex().state === "ready", () => {
                check("how it is signed in", codex().account === "ChatGPT");
                search.setQuery("zqx both");
                const row = root.rows[0];
                check("the one row goes there: " + JSON.stringify(row), root.rows.length === 1 && row.key === "ask" && row.to === "codex" && row.subtitle === "Over the internet");
                ask("and now?");
                when("its answer", ended, () => {
                    check("its answer: " + root.last.text, root.last.text === "It is grey." && root.last.at === "codex");
                    finish();
                });
            });
        });
    }
}
