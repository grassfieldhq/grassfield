pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.search

// The text commands on the REAL Search, its LocalModel, copied-text.sh and curl, against stand-ins for Ollama and wl-paste
// (tests/shell/search_text.sh). Prints "search-text: PASS" or the failures.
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
            failures.push(name + " [" + JSON.stringify(search.detail) + "]");
    }

    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function finish(): void {
        console.log(failures.length === 0 ? "search-text: PASS" : "search-text: FAIL " + failures.join("; "));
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
        showDocuments: false
        showRecents: false
    }

    // What is copied: its types, and its text.
    Process {
        id: clip
        property string types: ""
        property string text: ""
        property string next: ""
        command: ["sh", "-c", "printf '%s' \"$2\" >\"$1/types\"; printf '%s' \"$3\" >\"$1/text\"; printf '%s' \"$4\" >\"$1/next\"", "sh", Quickshell.env("GF_CLIP"), types, text, next]
    }

    // `next`: what a password manager copies once the types were asked for.
    function copy(types: string, text: string, then: var, next: var): void {
        clip.next = next ?? "";
        clip.types = types;
        clip.text = text;
        clip.running = true;
        when("the copy", () => !clip.running, then);
    }

    function ids(): string {
        return search.detail === null ? "" : search.detail.actions.map(a => a.id).join(" ");
    }

    // Types `query` and runs its first row, which must be `title`; goes on when the copied text was read.
    function run(query: string, title: string, then: var): void {
        search.show("");
        search.setQuery(query);
        check(query + ": " + title, search.items.length > 0 && search.items[0].title === title && search.items[0].subtitle === "On this computer" && search.selected === 0);
        search.activateSelected(false);
        when("the copied text", () => search.detail !== null && search.detail.id === "text" && search.detail.state !== "waiting", then);
    }

    readonly property string plain: "text/plain;charset=utf-8\ntext/html\n"

    Component.onCompleted: {
        search.show("");
        search.setQuery("summarize copied text");
        check("no model, no command", root.rows.length === 0);
        when("the model", () => search.localModel.model !== "", () => copy(plain, "Un lac.\n  <b>Bleu</b> & $(id)\n", whole));
    }

    function whole(): void {
        run("summarize copied text", "Summarize Copied Text", () => {
            check("shown whole, and nothing sent", search.detail.text === "Un lac.\n  <b>Bleu</b> & $(id)\n" && ids() === "send-en" && search.question === null);
            search.runDetailAction("send-en");
            check("the answer covers it", search.details.length === 2 && search.detail.id === "answer" && search.detail.title === "Summarize" && search.detail.state === "waiting" && ids() === "stop");
            when("the answer", () => search.detail.state !== "waiting", () => {
                check("the answer", search.detail.state === "done" && search.detail.text === "Un lac est une étendue d’eau." && ids() === "copy");
                search.leaveDetail();
                check("back to the text", search.detail.id === "text" && ids() === "send-en" && search.textCommands.current !== null);
                search.leaveDetail();
                check("closed, forgotten", search.detail === null && search.textCommands.current === null);
                words();
            });
        });
    }

    function words(): void {
        run("translate this to spanish", "Translate Copied Text to Spanish", () => {
            check("to the language that was said", ids() === "send-es" && search.detail.actions[0].text === "Translate to Spanish");
            search.hide();
            check("closing Search forgets it", search.textCommands.current === null);
            search.show("");
            search.setQuery("translate to spanish zqx good morning");
            check("a typed text is on its row, over Ask, and nothing is chosen", root.rows.length === 2 && root.rows[0].title === "Translate to Spanish: zqx good morning" && root.rows[1].kind === "ask" && search.selected === -1);
            search.activate(root.rows[0], false);
            check("its row sends it", search.details.length === 1 && search.detail.id === "answer" && search.question !== null);
            when("the translation", () => search.detail.state === "done", refused);
        });
    }

    function refused(): void {
        copy("text/plain;charset=utf-8\nx-kde-passwordManagerHint\n", "hunter2", () => run("improve copied text", "Improve Copied Text", () => {
            check("a password is not read", search.detail.state === "failed" && search.detail.text === "" && search.detail.message.indexOf("password") > 0);
            copy(plain, "a text", () => run("improve copied text", "Improve Copied Text", () => {
                check("nor one copied while a text was being read", search.detail.state === "failed" && search.detail.text === "" && search.detail.message.indexOf("password") > 0);
                refusedMore();
            }), "hunter2");
        }));
    }

    function refusedMore(): void {
        copy("image/png\n", "PNG", () => run("explain this", "Explain Copied Text", () => {
            check("a picture is not a text", search.detail.state === "failed" && search.detail.message === "What you copied is not a text.");
            copy(plain, "a".repeat(20001), () => run("explain this", "Explain Copied Text", () => {
                check("too long is refused, never cut", search.detail.state === "failed" && search.detail.text === "" && search.detail.message.indexOf("20,001") > 0);
                copy("", "", () => run("explain this", "Explain Copied Text", () => {
                    check("nothing copied", search.detail.state === "failed" && ids() === "again");
                    copy(plain, "Snail water", () => {
                        search.runDetailAction("again");
                        when("the text at last", () => search.detail.state === "done", stopped);
                    });
                }));
            }));
        }));
    }

    function stopped(): void {
        check("try again reads it again", search.detail.text === "Snail water");
        search.runDetailAction("send-en");
        when("the first words", () => search.detail.text !== "", () => {
            search.runDetailAction("stop");
            check("Stop keeps them", search.detail.text === "Un lac" && ids() === "copy again");
            search.runDetailAction("again");
            when("the first words again", () => search.detail.text !== "", () => {
                search.leaveDetail();
                check("leaving the answer ends it", search.question === null && search.detail.id === "text");
                search.hide();
                search.localModel.enabled = false;
                search.show("");
                search.setQuery("translate to spanish good morning");
                check("no model, no row", root.rows.length === 0);
                finish();
            });
        });
    }
}
