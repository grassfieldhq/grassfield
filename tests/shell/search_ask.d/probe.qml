pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.search

// Ask on the REAL Search, its LocalModel and curl, against tests/shell/search_ask.d/ollama.py (tests/shell/search_ask.sh runs it and
// reads what the servers saw). Prints "search-ask: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var steps: []
    property var until: null
    property string waited: ""
    property int ticks: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    // Runs `then` once `cond` holds; 8 s without it is a failure.
    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function finish(): void {
        console.log(failures.length === 0 ? "search-ask: PASS" : "search-ask: FAIL " + failures.join("; "));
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
            } else if (++root.ticks > 400) {
                root.check("waited in vain for " + root.waited + " (" + JSON.stringify(search.detail) + ")", false);
                root.finish();
                root.until = null;
            }
        }
    }

    Search {
        id: search
        showApps: false
        showDocuments: false
        showRecents: false
    }

    // Asks `text` through the row, as a click does.
    function ask(text: string): void {
        if (!search.open)
            search.show("");
        search.setQuery(text);
        search.activate(search.items.find(i => i.kind === "ask"), false);
    }

    function ended(): bool {
        return search.detail !== null && search.detail.state !== "waiting";
    }

    function ids(): string {
        return search.detail.actions.map(a => a.id).join(" ");
    }

    Component.onCompleted: {
        check("no model before a look", search.localModel.model === "");
        check("Settings hears that it is looking", JSON.parse(search.ipc.localModels()).state === "looking");
        search.show("");
        search.setQuery("zqx lake");
        check("no row without a model", search.items.length === 0 && search.nothingFound);
        when("the model", () => search.localModel.model !== "", offered);
    }

    function offered(): void {
        check("the local model, not the cloud one", search.localModel.model === "test:1b");
        check("Settings hears which models: " + search.ipc.localModels(), search.ipc.localModels() === '{"state":"present","models":[{"name":"test:1b","size":2000000000,"say":false},{"name":"vision:1b","size":2000000000,"say":false}],"sayWith":"qwen3.5:4b"}');
        const row = search.items[0];
        check("the row joins the results", search.items.length === 1 && row.kind === "ask" && row.title === "zqx lake");
        check("the row says where it goes", row.subtitle.startsWith("On this computer") && row.subtitle.indexOf("test:1b") >= 0);
        check("it is not chosen for the person", search.selected === -1);
        check("it does not hide that nothing was found", search.nothingFound);
        search.activateSelected(false);
        check("Return right after typing asks nothing", search.detail === null);
        search.move(1);
        check("Down chooses it", search.selected === 0);
        search.setQuery("lock");
        check("last after the results, which are chosen", !search.nothingFound && search.items.length > 1 && search.items[search.items.length - 1].kind === "ask" && search.selected === 0);
        search.toggleFilter(search.chips[0] ?? "commands");
        check("a chip shows results only", search.items.every(i => i.kind !== "ask"));
        ask("  what is a lake?  ");
        check("it waits, with Stop", search.detail.state === "waiting" && ids() === "stop" && search.detail.title === "what is a lake?");
        when("an answer", ended, answered);
    }

    function answered(): void {
        check("the whole answer, its marks off: " + search.detail.text, search.detail.text === "Un lac est une étendue d’eau.");
        check("it is done", search.detail.state === "done" && search.detail.message === "");
        check("Copy, and no Paste without a window: " + ids(), ids() === "copy");
        ask("slow one");
        when("its first words", () => search.detail.text !== "", () => {
            check("shown while it goes on", search.detail.state === "waiting" && search.detail.text === "Un lac");
            search.runDetailAction("stop");
            check("Stop keeps what came", search.detail.state === "done" && search.detail.text === "Un lac" && search.detail.message !== "" && ids() === "copy again");
            search.runDetailAction("again");
            check("Try Again asks the same", search.detail.state === "waiting" && search.detail.title === "slow one" && search.detail.text === "");
            when("the second try", () => search.detail.text !== "", closing);
        });
    }

    function closing(): void {
        search.hide();
        check("closing Search ends the question", search.question === null);
        ask("slow two");
        when("words before a new query", () => search.detail.text !== "", () => {
            search.setQuery("slow twos");
            check("typing ends it", search.question === null && search.detail === null);
            ask("slow three");
            when("words before a lock", () => search.detail.text !== "", () => {
                search.closeForLock();
                check("a lock ends it and forgets it", search.question === null && search.detail === null && search.askedText === "" && search.query === "");
                ask("redirect me");
                when("the end of a redirect", ended, redirected);
            });
        });
    }

    function redirected(): void {
        check("a redirect is no answer", search.detail.state === "failed" && search.detail.text === "" && ids() === "again");
        ask("memory please");
        when("an error", ended, () => {
            check("the reason in our words: " + search.detail.message, search.detail.state === "failed" && search.detail.message.indexOf("memory") >= 0 && search.detail.message.indexOf("GiB") < 0);
            ask("cut here");
            when("an interruption", ended, () => {
                check("what came is kept", search.detail.state === "failed" && search.detail.text === "Un lac" && ids() === "copy again");
                search.localModel.enabled = false;
                search.setQuery("zqx off");
                check("turned off: no row", search.items.length === 0);
                check("Settings hears that it is off", search.ipc.localModels() === '{"state":"off","models":[],"sayWith":"qwen3.5:4b"}');
                finish();
            });
        });
    }
}
