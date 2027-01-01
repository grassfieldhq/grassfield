pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.jose
import qs.notifications
import qs.search
import qs.services
import Grassfield.Ui

// Ask on the REAL Search and José, her models and curl, against tests/shell/search_ask.d/ollama.py (tests/shell/search_ask.sh runs it and
// reads what the servers saw). Prints "search-ask: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var steps: []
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
            // An error in a step leaves no condition behind: it is a failure too.
            const u = root.until ?? {cond: () => false};
            if (++root.ticks > 400) {
                root.until = null;
                root.check("waited in vain for " + root.waited + " (" + JSON.stringify(Jose.last) + " " + JSON.stringify(search.detail) + ")", false);
                root.finish();
            } else if (u.cond()) {
                root.until = null;
                // After what the same change put off: the results are made again one turn after the model is found.
                Qt.callLater(u.then);
            }
        }
    }

    Search {
        id: search
        showApps: false
        showDocuments: false
        showRecents: false
        // As shell.qml does.
        onJose: (text, to, act, by, whole) => Jose.receive(text, to, act, by, whole)
        // (the other parts ask in her panel, where a question went before it was answered in Search)
        josesPlace: Quickshell.env("ASK_PART") === "here" ? inSearch : null
        InSearch {
            id: inSearch
            place: search
        }
    }

    readonly property var last: Jose.last

    // Asks `text` through the row, as a click does: José opens with it.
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

    // A button, once the time to read is over.
    function press(id: string): void {
        Jose.since = 0;
        Jose.run(id);
    }

    // The same for a view of Search (a command on a text, the text of the screen).
    function viewed(): bool {
        return search.detail !== null && search.detail.state !== "waiting";
    }

    function viewIds(): string {
        return search.detail.actions.map(a => a.id).join(" ");
    }

    // José answers where she was asked, in the view beside the results (InSearch.qml).
    function answeredHere(): void {
        search.show("");
        when("the model", () => search.localModel.model !== "", () => {
            ask("zqx lake");
            check("her answer comes beside the results: " + JSON.stringify(search.detail), search.open && !Jose.open && search.detail?.id === "jose" && search.detail.title === "José"
                && search.detail.state === "waiting" && search.detail.subtitle === "On this computer" && viewIds() === "stop");
            when("the answer in Search", viewed, () => {
                check("whole, with a way on in her panel first: " + viewIds(), search.detail.state === "done" && search.detail.text === root.last.text && viewIds().startsWith("continue copy"));
                check("it was seen: the menu bar says nothing", !Jose.unseen && Jose.phase === "");
                search.runDetailAction("continue");
                check("it goes on in her panel, where the exchange is", Jose.open && !search.open && root.last.asked === "zqx lake" && root.last.state === "done");
                Popups.close();
                ask("timer 6 minutes");
                check("what she knows by herself is answered there too, and asked of no model: " + JSON.stringify(search.detail), search.detail?.state === "done" && search.detail.subtitle === ""
                    && root.last.card?.type === "timer" && viewIds() === "continue undo");
                search.detailSince = 0;
                Jose.since = 0;
                search.runDetailAction("undo");
                check("and taken back there", search.open && Countdowns.items.length === 0);
                ask("slow lake");
                when("its start", () => search.detail.state === "waiting", () => {
                    search.setQuery("another");
                    check("typing goes on with Search, and she goes on with her answer", search.detail === null && Jose.phase === "waiting" && !Jose.inSearch);
                    search.activate(search.items.find(i => i.kind === "ask"), false);
                    check("another question meanwhile waits in her panel", Jose.open && !search.open && Jose.draft === "another" && root.last.asked === "slow lake");
                    Jose.stop();
                    Jose.clear();
                    Jose.draft = "";
                    Popups.close();
                    ask(root.long);
                    check("so does one that its row does not show whole", Jose.open && Jose.draft === "" && root.last.asked === root.long.trim() || Jose.draft === root.long);
                    finish();
                });
            });
        });
    }

    // The stand-in has another program's name: what Search says of where a question goes names it.
    function passedOn(): void {
        search.show("");
        when("the model behind a tunnel", () => search.localModel.model !== "", () => {
            search.setQuery("zqx lake");
            check("the row names what passes it on: " + root.rows[0]?.subtitle, root.rows[0]?.subtitle === "Through ssh");
            check("and Settings hears it", JSON.parse(search.ipc.localModels()).by === "ssh");
            check("so does the row that hands a picture over: " + search.screenText.entries.map(e => e.subtitle).join("; "),
                search.screenText.entries.length === 2 && search.screenText.entries.every(e => e.subtitle.endsWith("Through ssh")));
            search.panelWidth = 320;
            ask("a text that fits in a panel, but not in one so narrow");
            check("the width is the panel's: " + Jose.draft, root.last === null && Jose.draft === "a text that fits in a panel, but not in one so narrow");
            search.panelWidth = Tokens.searchWidth;
            search.show("");
            check("a long question about a picture is shown first", search.readFirst(root.long, () => {}) && search.detail.message.startsWith("Through ssh. "));
            search.setQuery("summarize " + root.long);
            search.activate(search.items.find(i => i.kind === "text"), false);
            check("a text command on a long text shows it whole first", search.detail.state === "done" && search.detail.text === root.long && /^send-/.test(viewIds()));
            ask(root.long);
            check("so does a long question, in the field of José, which says where it goes", root.last === null && Jose.draft === root.long && Jose.place === "Through ssh");
            Jose.submit();
            check("the second of two quick Returns does not send it", root.last === null && Jose.draft === root.long);
            Jose.placeSince = 0;
            Jose.submit();
            check("Return sends it: " + JSON.stringify(root.last), root.last.state === "waiting" && Jose.draft === "");
            when("its answer", ended, () => {
                check("sent when it is chosen", root.last.state === "done" && root.last.at === "local through ssh");
                ask("turn into socat");
                when("another program on the port", ended, () => {
                    ask("a short one");
                    when("the refusal", ended, wentElsewhere);
                });
            });
        });
    }

    readonly property string long: "a long question " + "that goes on ".repeat(20) + "to its end"

    // Another program answers on the port than the one that was named.
    function wentElsewhere(): void {
        check("nothing went another way than it was said: " + JSON.stringify(root.last), root.last.state === "failed" && ids() === "again"
            && root.last.message === "Nothing was sent, because it would go another way than it was said: Through socat");
        Jose.since = Date.now();
        Jose.run("again");
        check("the second of two quick Returns does not send it the new way", root.last.state === "failed");
        press("again");
        when("the same question", ended, () => {
            check("then it goes, and says where", root.last.state === "done" && root.last.at === "local through socat" && Jose.place === "Through socat");
            check("without what was said through the other program: " + root.last.turns, root.last.turns === 0);
            search.show("");
            inAView();
        });
    }

    // The stand-in takes another name while a view is open, and Search has looked again since: the view has said the old way.
    function turned(name: string, then: var): void {
        const xhr = new XMLHttpRequest();
        xhr.open("POST", "http://127.0.0.1:11434/api/generate");
        xhr.send(JSON.stringify({prompt: "turn into " + name}));
        when("the stand-in's name " + name, () => xhr.readyState === XMLHttpRequest.DONE, () => {
            search.localModel.detector.invalidate();
            search.localModel.look();
            when("a look that finds " + name, () => search.localModel.by === name, then);
        });
    }

    // Fits in a row, but not after the name of its command.
    function near(): string {
        let text = "x";
        while (search.whole(search.mkText({what: "summarize", to: "", text: text}).title))
            text += " x";
        return text;
    }

    function inAView(): void {
        const near = root.near();
        check("the text alone fits in a row", search.whole(near));
        search.setQuery("summarize " + near);
        search.activate(search.items.find(i => i.kind === "text"), false);
        check("the view says where the text goes: " + search.detail.subtitle, search.detail.subtitle === "Through socat");
        turned("ssh", () => {
            search.runDetailAction(search.detail.actions[0].id);
            when("the refusal of what an open view sends", viewed, () => {
                check("nor from a view that was open: " + JSON.stringify(search.detail), search.detail.state === "failed" && viewIds() === "again"
                    && search.detail.message === "Nothing was sent, because it would go another way than it was said: Through ssh");
                check("every open view says the new way: " + JSON.stringify(search.details), search.details.length === 2 && search.details.every(l => l.subtitle === "Through ssh"));
                search.runDetailAction("again");
                check("the new way: read whole again first", search.detail.state === "done" && search.detail.text === near && /^send-/.test(viewIds()));
                search.runDetailAction(search.detail.actions[0].id);
                when("the summary", viewed, () => {
                    check("then it goes", search.detail.state === "done" && search.detail.subtitle === "Through ssh");
                    aboutTheScreen();
                });
            });
        });
    }

    // A long question about a text that is on the screen: the row cuts it, so it is read whole first too.
    function aboutTheScreen(): void {
        const about = search.screenText;
        search.setQuery("");
        about.text = "Words of the screen";
        about.shown({id: about.textId, title: "Text on the Screen", subtitle: about.place, text: about.text, message: "", actions: about.actions()});
        search.setQuery(root.long);
        search.detailSince = 0; // the text was read
        search.activate(search.items.find(i => i.kind === "about"), false);
        check("a long question about the screen is shown whole first: " + JSON.stringify(search.detail), search.detail.text === root.long && viewIds() === "send");
        turned("socat", () => {
            search.runDetailAction("send");
            when("the refusal of what waited for Send", viewed, () => {
                check("it does not go another way either: " + search.detail.state, search.detail.id === about.answerId && search.detail.state === "failed");
                search.leaveDetail();
                check("and the way is said anew beside Send: " + JSON.stringify(search.detail), viewIds() === "send" && search.detail.subtitle === "Not sent yet"
                    && search.detail.message === "Through socat. Nothing is sent before you choose Send.");
                search.runDetailAction("send");
                when("the answer about the screen", viewed, () => {
                    check("and goes when it is chosen", search.detail.id === about.answerId && search.detail.state === "done");
                    finish();
                });
            });
        });
    }

    Component.onCompleted: {
        if (Quickshell.env("ASK_PART") === "passed") {
            passedOn();
            return;
        }
        if (Quickshell.env("ASK_PART") === "here") {
            answeredHere();
            return;
        }
        if (Quickshell.env("ASK_PART") === "measured") {
            measured();
            return;
        }
        check("no model before a look", search.localModel.model === "");
        check("Settings hears that it is looking", JSON.parse(search.ipc.localModels()).state === "looking");
        search.show("");
        search.setQuery("zqx lake");
        check("no row without a model", root.rows.length === 0 && root.none);
        when("the model", () => search.localModel.model !== "", offered);
    }

    function offered(): void {
        check("the local model, not the cloud one", search.localModel.model === "test:1b");
        check("Settings hears which models: " + search.ipc.localModels(), search.ipc.localModels() === '{"state":"present","models":[{"name":"test:1b","size":2000000000,"say":false},{"name":"vision:1b","size":2000000000,"say":false}],"sayWith":"qwen3.5:4b","other":false,"omarchy":false,"by":""}');
        const row = root.rows[0];
        check("the row joins the results", root.rows.length === 1 && row.kind === "ask" && row.title === "zqx lake");
        check("the row says where it goes", row.subtitle === "On this computer");
        check("it is not chosen for the person", search.selected === -1);
        check("it does not hide that nothing was found", root.none);
        search.activateSelected(false);
        check("Return right after typing asks nothing", root.last === null && search.open);
        search.move(1);
        check("Down chooses it", search.selected === 0);
        // An app installed or removed meanwhile makes the rows again, and the choice stays (UA-06).
        Apps.listChanged();
        check("a change of the apps leaves the choice", search.selected === 0);
        search.setQuery("lock");
        check("last after the results, which are chosen", !root.none && search.items.length > 1 && search.items[search.items.length - 1].kind === "ask" && search.selected === 0);
        search.toggleFilter(search.chips[0] ?? "commands");
        check("a chip shows results only", search.items.every(i => i.kind !== "ask"));
        ask("  what is a lake?  ");
        check("José opens with it, and Search closes", Jose.open && !search.open);
        check("it waits, with Stop", root.last.state === "waiting" && ids() === "stop" && root.last.asked === "what is a lake?" && Jose.draft === "" && Jose.phase === "waiting");
        when("an answer", ended, answered);
    }

    function answered(): void {
        check("the whole answer, its marks off: " + root.last.text, root.last.text === "Un lac est une étendue d’eau.");
        check("it is done, and seen", root.last.state === "done" && Jose.phase === "");
        check("and says that José can be wrong, with no model's name: " + root.last.message, root.last.message === "José can be wrong." && Jose.place === "");
        check("Copy, and no Paste without a window: " + ids(), ids() === "copy");
        Jose.draft = "and what is a river?";
        check("the last answer goes along with the next question", Jose.turns.length === 1);
        Jose.placeSince = 0;
        Jose.submit();
        check("one after the other", Jose.past.length === 1 && Jose.past[0].asked === "what is a lake?" && root.last.turns === 1);
        when("the next answer", ended, () => {
            Jose.clear();
            check("a new conversation keeps nothing of the last one", root.last === null && Jose.past.length === 0 && Jose.turns.length === 0);
            slow();
        });
    }

    function slow(): void {
        ask("slow one");
        when("its first words", () => root.last.text !== "", () => {
            check("shown while it goes on", root.last.state === "waiting" && root.last.text === "Un lac");
            Jose.run("stop");
            check("Stop keeps what came", root.last.state === "done" && root.last.text === "Un lac" && root.last.message === "Stopped" && ids() === "copy again");
            press("again");
            check("Try Again asks the same", root.last.state === "waiting" && root.last.asked === "slow one" && root.last.text === "");
            when("the second try", () => root.last.text !== "", folding);
        });
    }

    // Folded, José goes on, and the menu bar says when she is done.
    function folding(): void {
        Popups.close();
        check("folding the panel does not end the question", root.last.state === "waiting" && Jose.phase === "waiting");
        Jose.stop();
        check("the end of an answer nobody saw is said by her name", Jose.phase === "ready");
        Jose.show();
        check("and opening her sees it", Jose.phase === "");
        // Another question ends the one that goes on.
        Jose.clear();
        ask("slow two");
        when("words before a new conversation", () => root.last.text !== "", () => {
            Jose.clear();
            check("a new conversation ends it", root.last === null && !Jose.waiting);
            ask("slow three");
            when("words before a lock", () => root.last.text !== "", () => {
                Jose.lockChanged(true);
                check("a lock ends the answer and keeps what came: " + JSON.stringify(root.last), root.last.state === "done" && root.last.text === "Un lac" && root.last.message === "Stopped when the screen was locked" && Jose.phase === "");
                Jose.clear();
                ask("redirect me");
                when("the end of a redirect", ended, redirected);
            });
        });
    }

    function redirected(): void {
        check("a redirect is no answer", root.last.state === "failed" && root.last.text === "" && ids() === "again");
        ask("memory please");
        when("an error", ended, () => {
            check("the reason in our words: " + root.last.message, root.last.state === "failed" && root.last.message.indexOf("memory") >= 0 && root.last.message.indexOf("GiB") < 0);
            check("what failed does not go along", Jose.turns.length === 0);
            ask("cut here");
            when("an interruption", ended, () => {
                check("what came is kept", root.last.state === "failed" && root.last.text === "Un lac" && ids() === "copy again");
                reasoning();
            });
        });
    }

    // A model that reasons before it answers: it is told not to (audit of 2026-12-30, IA-01), and one that filled its room without a word of an answer gave none (IA-03).
    function reasoning(): void {
        ask("reason about a lake");
        when("an answer without a reasoning", ended, () => {
            check("it answers at once: " + JSON.stringify(root.last), root.last.state === "done" && root.last.text === "Un lac est une étendue d’eau." && ids() === "copy");
            Jose.clear();
            ask("never stops reasoning");
            when("the end of a reasoning", ended, () => {
                check("no answer is said as none, not as the start of one: " + JSON.stringify(root.last), root.last.state === "failed" && root.last.text === ""
                    && root.last.message === "José gave no answer" && ids() === "again");
                ask("a tale of a lake");
                when("an answer that fills the room", ended, () => {
                    check("the start of an answer is said as one: " + JSON.stringify(root.last), root.last.state === "done" && root.last.text === "Un lac sans"
                        && root.last.message === "The answer is too long: this is its start" && ids() === "copy");
                    turnedOff();
                });
            });
        });
    }

    function turnedOff(): void {
        search.localModel.enabled = false;
        search.show("");
        search.setQuery("zqx off");
        check("turned off: no row", root.rows.length === 0);
        check("Settings hears that it is off", search.ipc.localModels() === '{"state":"off","models":[],"sayWith":"qwen3.5:4b","other":false,"omarchy":false,"by":""}');
        finish();
    }

    // Ollama has a model that passed Say's measure, after others by name (audit of 2026-12-30, IA-04).
    function measured(): void {
        search.show("");
        when("the models", () => search.localModel.model !== "", () => {
            check("without a choice, the one that passed Say's measure: " + search.localModel.model, search.localModel.model === "qwen3.5:4b");
            search.setQuery("dark mode and Files on the left");
            check("so Say is there: " + root.rows.map(i => i.kind).join(" "), root.rows.some(i => i.kind === "say"));
            search.localModel.wanted = "able:1b";
            check("the person's choice comes first: " + search.localModel.model, search.localModel.model === "able:1b");
            search.localModel.wanted = "gone:1b";
            check("a choice that was removed is none: " + search.localModel.model, search.localModel.model === "qwen3.5:4b");
            finish();
        });
    }
}
