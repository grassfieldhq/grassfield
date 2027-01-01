pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.search
import qs.services

// A text of the screen on the REAL Search, its LocalModel and curl, against stand-ins for Ollama and grassfield-capture
// (tests/shell/search_screen.sh). Prints "search-screen: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name + " [" + JSON.stringify([search.open, search.query, search.detail]) + "]");
    }

    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function finish(): void {
        console.log(failures.length === 0 ? "search-screen: PASS" : "search-screen: FAIL " + failures.join("; "));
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

    // What is on the screen, and how the stand-in ends; `hold`: it waits, as for an area that is still being drawn.
    Process {
        id: put
    }

    function screen(text: string, code: int, hold: bool, then: var): void {
        put.command = ["sh", "-c", "printf '%s' \"$2\" >\"$1/text\"; echo \"$3\" >\"$1/code\"; if $4; then touch \"$1/hold\"; else rm -f \"$1/hold\"; fi", "sh", Quickshell.env("GF_SCREEN"), text, code, hold];
        put.running = true;
        when("the screen", () => !put.running, then);
    }

    function ids(): string {
        return search.detail === null ? "" : search.detail.actions.map(a => a.id).join(" ");
    }

    // Runs the command; Search must be closed when the helper starts. The panel says when it has left the screen (there is none here).
    property bool picture: false

    function choose(): void {
        search.show("");
        search.setQuery(picture ? "ask about a picture on the screen" : "ask about text on the screen");
        check("the command", search.items.length > 0 && search.items[0].title === (picture ? "Ask About a Picture on the Screen…" : "Ask About Text on the Screen…") && search.items[0].subtitle === "Draw an area. On this computer");
        search.activate(search.items[0], false);
        check("Search leaves first, and the helper waits for it", !search.open && !about.reading && about.closing);
        search.released();
        check("then the helper runs", about.reading && !about.closing);
    }

    function chosen(text: string, code: int, then: var): void {
        screen(text, code, false, () => {
            choose();
            when("the text", () => !about.reading, then);
        });
    }

    readonly property var about: search.screenText
    readonly property string lake: "Un lac.\n  <b>Bleu</b> & $(id)"

    Component.onCompleted: {
        search.show("");
        search.setQuery("ask about text on the screen");
        check("no model, no command", !search.items.some(i => i.kind === "command"));
        search.setQuery("ask about a picture on the screen");
        check("nor the other", !search.items.some(i => i.kind === "command"));
        when("the model", () => search.localModel.model !== "", () => chosen("\n" + lake + "\u200b\n", 0, shown));
    }

    function shown(): void {
        check("Search is back, empty, with the whole text and nothing sent", search.open && search.query === "" && search.asking && search.details.length === 1 && search.detail.id === "screen" && search.detail.text === lake && ids() === "explain summarize translate" && search.question === null);
        check("one row, not chosen", search.items.length === 1 && search.items[0].title === "Type a question about this text" && search.selected === -1);
        search.setQuery("How deep is it?");
        check("the question is the row, and what Return does", search.items.length === 1 && search.items[0].title === "How deep is it?" && search.selected === 0 && ids() === "ask" && search.detail.text === lake);
        check("typing sends nothing", search.question === null);
        search.runDetailAction("ask");
        check("the answer covers it", search.details.length === 2 && search.detail.id === "about" && search.detail.title === "How deep is it?" && ids() === "stop");
        when("the answer", () => search.detail.state !== "waiting", () => {
            check("the answer", search.detail.state === "done" && search.detail.text === "Un lac est une étendue d’eau." && ids() === "copy" && search.query === "How deep is it?");
            search.leaveDetail();
            check("Escape: back to the text", search.detail.id === "screen" && search.query === "How deep is it?");
            search.leaveDetail();
            check("Escape: the question goes", search.open && search.query === "" && search.asking && ids() === "explain summarize translate");
            search.runDetailAction("summarize");
            check("a text command on it", search.details.length === 2 && search.detail.id === "answer" && search.detail.title === "Summarize");
            when("the summary", () => search.detail.state === "done", () => {
                search.leaveDetail();
                search.leaveDetail();
                check("Escape: Search closes", !search.open);
                search.released();
                check("and the text is forgotten", !search.asking && about.text === "" && search.query === "" && search.detail === null);
                again();
            });
        });
    }

    function again(): void {
        chosen("Snail water", 0, () => {
            search.setQuery("what is it");
            search.activateSelected(false);
            check("nothing goes before the text could be read", search.question === null && search.details.length === 1);
            search.detailSince = 0; // it was
            search.activateSelected(false);
            when("the first words", () => search.detail.text === "Un lac", () => {
                search.setQuery("what is it no");
                check("typing goes back to the text and ends the question", search.details.length === 1 && search.detail.id === "screen" && search.question === null && ids() === "ask");
                search.setQuery("what is it");
                search.runDetailAction("ask");
                when("the first words again", () => search.detail.text === "Un lac", () => {
                    search.hide();
                    check("closing Search ends it", search.question === null);
                    search.released();
                    check("and forgets", !search.asking && search.detail === null);
                    seen();
                });
            });
        });
    }

    // A picture goes to the model that reads pictures, and to no other.
    readonly property string chart: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="

    function seen(): void {
        picture = true;
        chosen(chart, 0, () => {
            check("the picture is shown, and nothing sent", search.askingPicture && search.asking && about.text === "" && search.detail.id === "screen" && search.detail.title === "Picture on the Screen" && search.detail.picture === chart && search.detail.text === "" && ids() === "describe" && search.question === null);
            check("its row", search.items.length === 1 && search.items[0].title === "Type a question about this picture" && search.items[0].subtitle === "On this computer");
            search.runDetailAction("describe");
            check("Describe", search.detail.id === "about" && search.detail.title === "Describe" && search.detail.subtitle === "On this computer" && search.detail.picture === "");
            when("the description", () => search.detail.state === "done", () => {
                check("with a word of care", search.detail.message === "José can misread a picture. Escape shows it again.");
                search.setQuery("which month?");
                check("typing goes back to the picture", search.detail.id === "screen" && search.detail.picture === chart && ids() === "ask");
                search.runDetailAction("ask");
                when("the answer about it", () => search.detail.state === "done", () => {
                    search.hide();
                    search.released();
                    check("forgotten", !search.asking && about.picture === "" && search.detail === null);
                    chosen("", 1, () => {
                        check("no picture", search.open && !search.asking && search.detail.state === "failed" && search.detail.message === "The screen could not be read." && ids() === "choose");
                        chosen("<svg/>", 0, () => {
                            check("what is not a picture is not shown nor sent", !search.asking && search.detail.state === "failed");
                            picture = false;
                            refused();
                        });
                    });
                });
            });
        });
    }

    function refused(): void {
        chosen(" \n", 4, () => {
            check("no text", search.open && !search.asking && search.detail.state === "failed" && search.detail.message === "No text was found there." && ids() === "choose");
            chosen("", 5, () => {
                check("nothing to read it with", search.detail.state === "failed" && search.detail.message === "Text recognition is not installed." && ids() === "");
                chosen("", 1, () => {
                    check("it failed", search.detail.state === "failed" && search.detail.message === "The screen could not be read." && ids() === "choose");
                    chosen("a".repeat(20001), 0, () => {
                        check("too long is refused, never cut", !search.asking && search.detail.text === "" && search.detail.message.indexOf("20,001") > 0 && ids() === "choose");
                        search.runDetailAction("choose");
                        check("another area: Search leaves again", !search.open && about.closing);
                        search.show("");
                        check("opened meanwhile: given up", !about.closing && !about.reading);
                        chosen("x", 3, () => {
                            check("no area: Search stays closed", !search.open && !search.asking);
                            screen("late", 0, true, late);
                        });
                    });
                });
            });
        });
    }

    function late(): void {
        choose();
        // The stand-in has begun, and waits.
        put.command = ["sh", "-c", "until [ $(wc -l <\"$1/asked\") = 11 ]; do sleep 0.02; done", "sh", Quickshell.env("GF_SCREEN")];
        put.running = true;
        when("the helper", () => !put.running, () => {
            search.show("");
            check("Search opened while the area is drawn: it is given up", search.open && !about.reading && !about.closing);
            search.hide();
            search.released();
            locked();
        });
    }

    function locked(): void {
        search.show("");
        search.setQuery("ask about text on the screen");
        search.activate(search.items[0], false);
        SessionState.locked = true;
        search.released();
        check("locked before the helper runs: it does not", !about.closing && !about.reading);
        about.choose();
        check("never under the lock", !about.closing && !about.reading);
        SessionState.locked = false;
        choose();
        SessionState.locked = true;
        check("locked while the area is drawn: it is given up", !about.closing && !about.reading);
        SessionState.locked = false;
        screen("late", 0, false, () => wait.start());
    }

    // Long enough for a late text to come back, were it still wanted.
    Timer {
        id: wait
        interval: 300
        onTriggered: {
            root.check("a text that comes too late is not shown", !search.open && !search.asking && search.detail === null);
            root.finish();
        }
    }
}
