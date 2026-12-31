pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import Quickshell
import qs.jose
import qs.search
import qs.services
import "search/Passages.js" as Passages

// José's panel (docs/specs/jose.md, "The panel"), offscreen, at the size it has on a 1366 x 768 display (scripts/dev/test.sh: `qs -p tests/shell/jose_panel`,
// `dev-session` marker; prints "jose-panel: PASS" or the failures). The models are said to be there, none is asked: what the panel shows of an exchange is put in Jose
// itself (what José does with a real answer is tests/shell/search_ask.sh and search_say.sh). JOSE_SHOTS=DIR writes a picture of each step, in the appearance of the settings.
ShellRoot {
    id: root

    property var failures: []
    property int at: 0
    property bool shooting: false
    readonly property string shots: Quickshell.env("JOSE_SHOTS") ?? ""

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    function named(name: string, from: Item): Item {
        const items = [from ?? panel];
        while (items.length > 0) {
            const item = items.pop();
            if (item.objectName === name)
                return item;
            for (const c of item.children)
                items.push(c);
        }
        return null;
    }

    function visibleText(name: string): string {
        const item = root.named(name, null);
        return item !== null && item.visible ? item.text : "";
    }

    function exchange(over: var): var {
        return Object.assign({asked: "What is a lake?", given: null, act: false, to: "", at: "local", by: "", place: Jose.place, state: "done", text: "A lake is still water, with land around it.",
            message: Jose.place + ". A model can be wrong.", actions: [{id: "copy", text: "Copy"}], sent: "What is a lake?", kind: "typed", body: "What is a lake?"}, over);
    }

    readonly property string long: "A lake is a large body of still water with land around it. Rain, rivers and melting snow fill it. ".repeat(18)

    // Each step: what it sets, then, once drawn, what it checks.
    readonly property var steps: [
        {name: "nobody", set: () => {}, look: () => {
            root.check("without a model it says why: " + root.visibleText("joseNobody"), root.visibleText("joseNobody").indexOf("needs a model") > 0);
            root.check("and leads to Settings", root.named("joseSettings", null).visible && !root.named("joseAsk", null).visible);
            root.check("the field cannot be typed in", !root.named("joseField", null).enabled);
        }},
        {name: "choose", set: () => {
            Models.claude.enabled = true;
            Models.claude.state = "ready";
            Jose.draft = "What is a lake?";
        }, look: () => {
            root.check("a service alone does not answer before it is chosen: " + root.visibleText("joseWhere"), !Jose.able && root.visibleText("joseWhere") === "No model of this computer answers now. Nothing goes to a service until you choose it above.");
            root.check("it can be, and a question can be typed", root.named("joseWho", null).visible && root.named("joseField", null).enabled && !root.named("joseAsk", null).visible && root.visibleText("joseNobody") === "");
            Jose.placeSince = 0;
            Jose.submit();
            root.check("a Return sends nothing", Jose.last === null && Jose.draft === "What is a lake?");
        }},
        {name: "chosen", set: () => {
            Jose.choose("claude");
        }, look: () => {
            root.check("chosen, it answers: " + root.visibleText("joseWhere"), Jose.able && root.visibleText("joseWhere") === "Sent to Anthropic, with Claude" && root.named("joseAsk", null).visible);
        }},
        {name: "empty", set: () => {
            Models.claude.enabled = false;
            Jose.wanted = "";
            Jose.draft = "";
            Models.local.found = {state: "present", models: ["llama3.2:3b"], readers: [], sizes: {"llama3.2:3b": 2000000000}};
        }, look: () => {
            root.check("one model: its name, and no choice", root.visibleText("joseName") === "llama3.2:3b" && !root.named("joseWho", null).visible);
            root.check("where a question goes is under the field: " + root.visibleText("joseWhere"), root.visibleText("joseWhere") === "On this computer, with llama3.2:3b");
            root.check("her face is at the head, and nothing goes on", root.named("josePortrait", null).ready && root.named("josePortrait", null).cloth && root.named("josePortrait", null).doing === "");
            root.check("the field has the keyboard", root.named("joseField", null).editor.activeFocus);
            root.check("Ask waits for a question", !root.named("joseAsk", null).enabled);
            Jose.draft = "a";
            root.check("one letter is no question: Ask waits still, and Return sends nothing", root.named("joseField", null).text === "a" && !root.named("joseAsk", null).enabled);
            Jose.submit();
            Jose.draft = "";
            root.check("nothing was said, so nothing is new", !root.named("joseNew", null).visible);
            root.check("it is short (" + panel.height + ")", panel.height < 200);
        }},
        {name: "two", set: () => {
            Models.claude.enabled = true;
            Models.claude.state = "ready";
            Jose.draft = "What is a lake?";
        }, look: () => {
            const who = root.named("joseWho", null);
            root.check("two places: a choice, this computer first", who.visible && Jose.choices.map(c => c.name).join() === "llama3.2:3b,Claude" && Jose.to === "");
            root.check("what is typed is in the field", root.named("joseField", null).text === "What is a lake?" && root.named("joseAsk", null).enabled);
            Jose.choose("claude");
            root.check("the choice changes what is said under the field: " + root.visibleText("joseWhere"), root.visibleText("joseWhere") === "Sent to Anthropic, with Claude");
            Jose.submit();
            root.check("a Return as the place changes sends nothing", Jose.last === null);
            Models.claude.state = "signed-out";
            root.check("the one that was chosen is gone: this computer, and it is said", Jose.to === "" && root.visibleText("joseWhere") === "On this computer, with llama3.2:3b");
            Models.claude.state = "ready";
            root.check("it does not come back by itself", Jose.to === "");
            const found = Models.local.found;
            Models.local.found = {state: "absent", models: [], readers: [], sizes: {}};
            Jose.placeSince = 0;
            Jose.submit();
            root.check("nor does it take the place of the model of this computer when that one stops: " + root.visibleText("joseWhere"), Jose.last === null && !Jose.able && root.visibleText("joseWhere").startsWith("No model of this computer"));
            Models.local.found = found;
        }},
        {name: "waiting", set: () => {
            Jose.choose("");
            Jose.draft = "";
            Jose.last = root.exchange({state: "waiting", text: "", message: "Waiting for an answer…", actions: [{id: "stop", text: "Stop"}]});
        }, look: () => {
            root.check("the horizon line, never alone", root.named("joseLine", null).visible && root.visibleText("joseMessage") === "Waiting for an answer…");
            root.check("Stop", root.named("joseButton0", null).text === "Stop");
            root.check("she looks for it", root.named("josePortrait", null).doing === "waiting");
            root.check("the place cannot change meanwhile", !root.named("joseWho", null).enabled);
        }},
        {name: "answer", set: () => {
            Jose.past = [root.exchange({})];
            Jose.last = root.exchange({asked: "And why is it blue?", text: "It mirrors the sky, and water takes a little of the red out of the light.", sent: "And why is it blue?"});
        }, look: () => {
            root.check("both are there", said().height > 0 && root.visibleText("joseAsked") === "And why is it blue?");
            root.check("the line is gone", !root.named("joseLine", null).visible);
            const face = root.named("josePortrait", null);
            root.check("nothing goes on any more", face.doing === "" && face.gesture !== "nodding");
            Jose.answered();
            root.check("a whole answer: she nods", face.gesture === "nodding");
            root.check("what goes along is said: " + root.visibleText("joseWhere"), root.visibleText("joseWhere") === "On this computer, with llama3.2:3b. 2 earlier questions and their answers go with this one");
            root.check("a new conversation can start", root.named("joseNew", null).visible);
        }},
        {name: "paste", set: () => {
            Clipboard.watchTarget("0xabc");
            Jose.last = root.exchange({actions: [{id: "copy", text: "Copy"}, {id: "paste", text: "Paste"}]});
        }, look: () => {
            root.check("Paste has a window to go to", root.named("joseButton1", null).enabled);
            Clipboard.pasteTargetClosed = true;
            root.check("which closed: Paste waits, Copy does not", !root.named("joseButton1", null).enabled && root.named("joseButton0", null).enabled);
            Clipboard.watchTarget("");
            Jose.last = Jose.past[0];
        }},
        {name: "given", set: () => {
            Jose.given = {kind: "given", text: root.long, name: "Selected text", words: 252, start: "A lake is a large body of still water with land around it. Rain, rivers and…"};
        }, look: () => {
            const row = root.named("joseGiven", null);
            root.check("the text that goes with the question has its row", row.visible && root.named("joseDropGiven", row).visible);
        }},
        {name: "review", set: () => {
            Jose.choose("claude");
            Jose.given = null;
            Jose.last = root.exchange({asked: "make it shorter", given: {name: "Selected text", words: 252, text: root.long}, state: "review", text: root.long, at: "claude", to: "claude",
                message: Models.unsent(Models.claude, ""), actions: [{id: "send", text: "Send to Anthropic"}]});
        }, look: () => {
            const talk = root.named("joseTalk", null);
            root.check("the whole text is there to be read", root.visibleText("joseText") === root.long);
            root.check("a long one scrolls, and the panel stays on the display (" + panel.height + ")", talk.contentHeight > talk.height && panel.height <= Tokens.josePanelMaxHeight && panel.height + Tokens.menubarHeight <= 768);
            root.check("with Send in view", root.named("joseButton0", null).mapToItem(panel, 0, 0).y < panel.height - Tokens.josePadding);
            root.check("Send names who gets it", root.named("joseButton0", null).text === "Send to Anthropic");
        }},
        {name: "list", set: () => {
            Jose.choose("");
            Jose.past = [];
            Jose.last = root.exchange({asked: "work mode: dark, Files on the left", act: true, text: "• Dark Appearance\n• Move Files: Left", message: "Nothing has changed yet.", actions: [{id: "run", text: "Run"}]});
        }, look: () => {
            root.check("the list, then Run", root.visibleText("joseText").startsWith("• Dark") && root.named("joseButton0", null).text === "Run" && root.named("joseButton0", null).primary);
            root.check("a list is no part of a conversation", Jose.turns.length === 0);
        }},
        {name: "failed", set: () => {
            Jose.last = root.exchange({state: "failed", text: "", message: "Ollama isn’t running on this computer any more", actions: [{id: "again", text: "Try Again"}]});
        }, look: () => {
            root.check("a failure is an alert", root.named("joseMessage", null).Accessible.role === Accessible.AlertMessage);
        }},
        {name: "file", set: () => {
            Jose.last = null;
            Jose.given = {kind: "given", name: "Lease of the house.pdf", path: "/x/Lease of the house.pdf", file: root.lease(), text: "", words: 4210, start: "This lease is made between the owner and the tenant, for the house…"};
            Jose.draft = "when is the deposit paid";
        }, look: () => {
            root.check("what the file says about the question is shown: " + Jose.chosenTitle, root.named("josePassages", null).visible && Jose.chosenQuotes.length > 0 && Jose.chosenQuotes[0].text.indexOf("deposit") >= 0);
            root.check("and the panel stays on the display", panel.height + Tokens.menubarHeight <= 768);
        }},
        {name: "affairs", set: () => {
            Jose.last = null;
            Jose.given = {kind: "own", name: "My things", path: "", file: root.things(), text: "", words: 1240, start: "Memos, Messages, Notifications"};
            Jose.draft = "when does the plumber come";
        }, look: () => {
            root.check("what they say about the question is shown, for this computer alone: " + JSON.stringify(Jose.chosenQuotes), root.named("josePassages", null).visible && Jose.chosenQuotes.map(q => q.head).join() === "1 · Messages,2 · Memo" && Jose.to === "");
        }},
        {name: "cited", set: () => {
            Jose.draft = "";
            Jose.last = root.exchange({asked: "When is the deposit paid?", given: {name: "Lease of the house.pdf", words: 4210, text: "", passages: {passages: []}}, text: "On the first day of the lease [1].", quotesTitle: "What the answer cites:",
                quotes: [{head: "1 · Page 7", text: "A deposit of 1 280 € is paid on the first day, and given back within a month of the last one."}]});
        }, look: () => {
            root.check("the passage it cites is under the answer", root.named("joseCited", null).visible);
            root.check("a later question does not carry its number", Jose.turns[0].answered === "On the first day of the lease.");
        }},
        {name: "commands", set: () => {
            Jose.last = null;
            Jose.given = {kind: "given", text: root.long, name: "Selected text", words: 252, start: "A lake is a large body of still water with land around it. Rain, rivers and…"};
        }, look: () => {
            root.check("what can be done with a text, without a word to type: " + JSON.stringify(Jose.commands), root.named("joseCommands", null).visible && root.named("joseCommand_summarize", null).visible);
        }},
        {name: "listening", set: () => {
            Jose.given = null;
            Jose.voice.phase = "listening";
        }, look: () => {
            root.check("the microphone is open, in words and with the line", root.named("joseVoiceLine", null).visible && root.visibleText("joseVoice").startsWith("Listening"));
        }}
    ]

    // A file of thirty pages, as FileText gives it.
    function lease(): var {
        const pages = [];
        for (let n = 1; n <= 30; n++)
            pages.push(Array.from({length: 8}, (x, i) => "Clause " + n + "." + (i + 1) + " says that the party of the first part keeps the lawn, the hedge and the shed of the house in good order.").join("\n"));
        pages[6] += "\n\nThe deposit\nA deposit of 1 280 € is paid on the first day, and given back within a month of the last one.";
        const file = Passages.open({kind: "pdf", pages: pages, whole: true});
        while (!Passages.read(file, 100)) {}
        return file;
    }

    function things(): var {
        const file = Passages.openOwn([{from: "Messages", head: "With Ana, Sunday, December 27, 2026", text: "Ana, 14:05: The plumber comes on Tuesday at five\nMe, 14:06: I will be there"},
            {from: "Memo", head: "Saturday, December 19, 2026", text: "Plumber: 01 55 50 10 00, ask for the bill"}, {from: "Notification", head: "Bank, Friday, December 18, 2026, 09:12", text: "Your card was paid\n12 €"}]);
        while (!Passages.read(file, 100)) {}
        return file;
    }

    function said(): Item {
        return root.named("joseLast", null);
    }

    // As shell.qml does: the appearance of the settings is the one drawn.
    Binding {
        target: Appearance
        property: "dark"
        value: Settings.dark
    }

    FloatingWindow {
        implicitWidth: 1366
        implicitHeight: 768
        color: Appearance.colors.windowBackground

        JosePanel {
            id: panel
            x: 400
            y: Tokens.menubarHeight
        }
    }

    function shoot(name: string, then: var): void {
        if (root.shots === "") {
            then();
            return;
        }
        root.shooting = true;
        panel.grabToImage(result => {
            result.saveToFile(root.shots + "/" + root.at + "-" + name + ".png");
            root.shooting = false;
            then();
        }, Qt.size(panel.width * 2, panel.height * 2));
    }

    Timer {
        interval: 120
        repeat: true
        running: true
        property bool set: false
        onTriggered: {
            if (root.shooting)
                return;
            const step = root.steps[root.at];
            if (step === undefined) {
                stop();
                console.info(root.failures.length === 0 ? "jose-panel: PASS" : "jose-panel: FAIL " + root.failures.join("; "));
                Qt.quit();
                return;
            }
            if (!set) {
                step.set();
                set = true;
                return;
            }
            step.look();
            root.shoot(step.name, () => {
                set = false;
                root.at++;
            });
        }
    }
}
