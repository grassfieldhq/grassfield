pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.search
import qs.services

// A found file asked about on the REAL Search, its LocalModel and curl, against stand-ins for Ollama and the confined reader
// (tests/shell/search_file.sh). Prints "search-file: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name + " [" + JSON.stringify([search.open, search.query, search.items.map(i => i.title), search.detail]).slice(0, 900) + "]");
    }

    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function finish(): void {
        console.log(failures.length === 0 ? "search-file: PASS" : "search-file: FAIL " + failures.join("; "));
        Qt.exit(failures.length === 0 ? 0 : 1);
    }

    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            // An error in a step leaves no condition behind: it is a failure too.
            const u = root.until ?? {cond: () => false};
            if (++root.ticks > 500) {
                root.until = null;
                root.check("waited in vain for " + root.waited, false);
                root.finish();
            } else if (u.cond()) {
                root.until = null;
                u.then();
            }
        }
    }

    Search {
        id: search
        showApps: false
        showRecents: false
    }

    readonly property var file: search.fileText
    readonly property string place: "On this computer"

    function ids(): string {
        return search.detail === null ? "" : search.detail.actions.map(a => a.id).join(" ");
    }

    // The row of the file `name`: a question can have the same words.
    function at(name: string): int {
        return search.items.findIndex(i => i.kind === "file" && i.title === name);
    }

    // Finds `name` by its name, and chooses the action on its row.
    function choose(name: string, then: var): void {
        search.show("");
        search.setQuery(name);
        when("the file " + name, () => at(name) >= 0, () => {
            search.selected = at(name);
            check("the action of " + name, search.openActions() && search.actionList.map(a => a.id).join(" ") === "open reveal ask" && search.actionList[2].text === "Ask About This File…");
            search.runAction("ask");
            check("Search stays, its field empty, and says that it reads", search.open && search.query === "" && search.askingFile && search.details.length === 1 && search.detail.title === name && search.detail.subtitle === place
                && search.detail.state === "waiting" && search.detail.message === "Reading the file…" && ids() === "");
            search.detailSince = 0; // as after a long wait
            when(name + " read", () => search.detail !== null && search.detail.state !== "waiting", then);
        });
    }

    Component.onCompleted: {
        check("no model, no action", search.localModel.model === "" && !file.reads("/x/lease.txt"));
        search.show("");
        when("the model", () => search.localModel.model !== "", () => {
            search.setQuery("lease photo");
            when("a photo", () => at("lease photo.png") >= 0, () => {
                search.selected = at("lease photo.png");
                check("not on a picture", search.openActions() && search.actionList.map(a => a.id).join(" ") === "open reveal");
                choose("lease note.txt", small);
            });
        });
    }

    readonly property string rent: "Dear all,\nThe rent of the house is 640 € a month, and it is due on the fifth. $(id) <b>x</b>"

    function small(): void {
        check("a short file: all of it, and nothing sent", search.detail.quotes.length === 1 && search.detail.quotes[0].text === rent && search.detail.quotes[0].head === "1 · Line 1"
            && search.detail.quotesTitle === "The whole file goes with your question. Nothing is sent before you ask." && ids() === "summarize explain" && search.question === null);
        search.chooseDetailAction("summarize");
        check("a Return that was on its way sends nothing: the text has just come", search.question === null && search.details.length === 1);
        search.setQuery("how much is the rent");
        search.chooseDetailAction("ask");
        search.activateSelected(false);
        check("nor does a question that was typed while it was read, by its button or its row", ids() === "ask" && search.question === null && search.details.length === 1);
        search.setQuery("");
        check("one row, not chosen", search.items.length === 1 && search.items[0].title === "Type a question about this file" && search.items[0].subtitle === place && search.selected === -1);
        search.setQuery("how much is the rent");
        check("the question is the row, and what Return does", search.items.length === 1 && search.items[0].title === "how much is the rent" && search.selected === 0 && ids() === "ask"
            && search.detail.quotesTitle === "The whole file goes with the question:" && search.detail.quotes[0].text === rent);
        check("typing sends nothing", search.question === null);
        const from = Date.now();
        when("the time to read", () => Date.now() - from > Tokens.panelAlertArmMs + 50, asked);
    }

    function asked(): void {
        search.activateSelected(false);
        check("the answer covers it", search.details.length === 2 && search.detail.id === "file-answer" && search.detail.title === "how much is the rent" && search.detail.subtitle === place && ids() === "stop" && search.detail.quotes.length === 0);
        when("the answer", () => search.detail.state !== "waiting", () => {
            check("an answer that cites nothing says so, over what it was given", search.detail.state === "done" && search.detail.text === "Un lac est une étendue d’eau." && ids() === "copy"
                && search.detail.quotesTitle === "The answer cites nothing. What José was given:" && search.detail.quotes.length === 1);
            search.detailSince = 0; // as after a long answer
            search.leaveDetail();
            check("Escape: back to the file", search.detail.id === "file" && search.query === "how much is the rent");
            search.leaveDetail();
            check("Escape: the question goes", search.query === "" && search.askingFile && ids() === "summarize explain");
            search.chooseDetailAction("summarize");
            check("what comes back is there to be read too", search.question === null && search.details.length === 1);
            const from = Date.now();
            when("the time to read", () => Date.now() - from > Tokens.panelAlertArmMs + 50, () => {
                search.chooseDetailAction("summarize");
                check("a text command on the whole of it", search.details.length === 2 && search.detail.id === "answer" && search.detail.title === "Summarize");
                when("the summary", () => search.detail.state === "done", () => {
                    search.leaveDetail();
                    search.leaveDetail();
                    check("Escape: back to what was found, and the file is forgotten", search.open && search.query === "lease note.txt" && search.detail === null && !search.asking && file.path === "" && file.file === null && file.chosen === null);
                    when("the files again", () => at("lease note.txt") >= 0, () => choose("lease.pdf", long));
                });
            });
        });
    }

    function long(): void {
        const all = file.file.passages.length;
        check("a long file: its start, and no command on the whole", all > 25 && search.detail.quotes.length > 1 && search.detail.quotes[0].head === "1 · Page 1" && ids() === ""
            && search.detail.quotesTitle === "Type a question: what the file says about it shows here, and goes with it. Nothing is sent before you ask.");
        search.setQuery("cite it: what is the deposit?");
        const quotes = search.detail.quotes;
        const at = quotes.findIndex(q => q.text.indexOf("A deposit of 1\u202f280\u00a0€ is paid") >= 0 || q.text.indexOf("A deposit of 1 280 € is paid") >= 0);
        check("the passage about it is there, with its page", at >= 0 && quotes[at].head === (at + 1) + " · Page 7" && quotes[at].text.indexOf("\u200b") < 0);
        check("among how many", search.detail.quotesTitle === "Goes with the question, chosen among " + all + " passages:" && quotes.length < all);
        search.setQuery("who keeps the lawn?");
        const first = search.detail.quotes.map(q => q.text).join("|");
        check("most of the file is about it: there are passages after these", ids() === "ask more" && search.detail.actions[1].text === "Next Passages");
        search.runDetailAction("more");
        check("the next ones, under the same question", search.detail.quotes.length > 1 && search.detail.quotes.every(q => first.indexOf(q.text) < 0) && search.query === "who keeps the lawn?" && search.question === null && ids().indexOf("ask") === 0);
        search.setQuery("who keeps the lawn");
        check("another question starts again with the best ones", search.detail.quotes.map(q => q.text).join("|") === first);
        search.setQuery("zebra crossing");
        check("none of its words: the start, and it says so", search.detail.quotesTitle === "The file has none of these words. Its start goes with the question:" && search.detail.quotes[0].head === "1 · Page 1");
        search.setQuery("cite it: what is the deposit?");
        search.runDetailAction("ask");
        when("the answer", () => search.detail.state !== "waiting", () => {
            check("only the passages it cites, under their numbers", search.detail.text === "1 280 € [1], as [77] says." && search.detail.quotesTitle === "What the answer cites:" && search.detail.quotes.length === 1
                && search.detail.quotes[0].head.indexOf("1 · Page ") === 0);
            search.setQuery("Snail?");
            check("another question goes back to the file", search.details.length === 1 && search.detail.id === "file" && ids() === "ask");
            search.runDetailAction("ask");
            when("the first words", () => search.detail.text === "Un lac", () => {
                search.hide();
                check("closing Search ends it", search.question === null);
                search.released();
                check("and forgets", !search.asking && search.detail === null && file.path === "" && file.file === null && search.query === "");
                choose("lease long.txt", part);
            });
        });
    }

    function part(): void {
        check("a file read in part says so, and has no command on the whole", search.detail.quotesTitle.indexOf("Only the start of this file was read. ") === 0 && ids() === "");
        search.leaveDetail();
        refused([["lease locked.pdf", "This file is protected by a password.", "open"], ["lease odd.odt", "This file holds no text that can be read here.", "open"],
            ["lease scan.pdf", "No text was found in this file: its pages may be pictures. Open it, then use Ask About Text on the Screen.", "open"],
            ["lease gone.md", "This file isn’t there any more.", ""], ["lease lies.pdf", "This file could not be read.", "open"], ["lease bad.docx", "This file could not be read.", "open"]]);
    }

    function refused(list: var): void {
        if (list.length === 0) {
            held();
            return;
        }
        const [name, message, actions] = list[0];
        choose(name, () => {
            check(name, search.detail.state === "failed" && search.detail.message === message && ids() === actions && !search.asking && search.items.length === 0);
            search.leaveDetail();
            check(name + ": back to what was found", search.query === name && search.detail === null);
            refused(list.slice(1));
        });
    }

    // Typed while it is read: the question waits for the file. Then the session locks.
    function held(): void {
        search.setQuery("lease hold.pdf");
        when("the file that takes long", () => at("lease hold.pdf") >= 0, () => {
            search.selected = at("lease hold.pdf");
            search.openActions();
            search.runAction("ask");
            search.setQuery("when is it due");
            check("the question waits", search.askingFile && search.detail.state === "waiting" && search.items[0].title === "when is it due");
            search.runDetailAction("ask");
            search.activateSelected(false);
            check("and nothing is asked yet", search.question === null && search.details.length === 1);
            when("the reader", () => file.source.reader !== null && file.source.reader.didStart, () => settle.start());
        });
    }

    Timer {
        id: settle
        interval: 400
        onTriggered: {
            SessionState.locked = true;
            search.closeForLock();
            root.check("the lock gives it up", root.file.path === "" && root.file.source.reader === null && search.detail === null && search.query === "");
            root.file.choose("/tmp/lease.pdf", "");
            root.check("never under the lock", root.file.path === "" && search.detail === null);
            SessionState.locked = false;
            root.file.tool = ["/nonexistent/reader", "--document-text"];
            root.choose("lease note.txt", () => {
                root.check("a reader that is not there", search.detail.state === "failed" && search.detail.message === "This file could not be read." && !search.asking);
                root.finish();
            });
        }
    }
}
