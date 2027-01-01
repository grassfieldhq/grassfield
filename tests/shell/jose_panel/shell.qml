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
        return Object.assign({asked: "What is a lake?", given: null, act: false, to: "", at: "local", by: "", state: "done", text: "A lake is still water, with land around it.",
            message: Jose.words.wrong, actions: [{id: "copy", text: "Copy"}], sent: "What is a lake?", kind: "typed", body: "What is a lake?"}, over);
    }

    // Every word the panel shows now.
    function words(): string {
        const items = [panel], out = [];
        while (items.length > 0) {
            const item = items.pop();
            if (!item.visible)
                continue;
            for (const t of [item.text, item.placeholderText, item.accessibleName, item.Accessible.name])
                if (typeof t === "string")
                    out.push(t);
            for (const c of item.children)
                items.push(c);
        }
        return out.join("\n");
    }

    // Nothing of what stands behind José is in the conversation (Q-193): no model, no company, no program, no choice of them.
    function silent(step: string): void {
        const said = /\bmodels?\b|llama|qwen|ollama|claude|codex|anthropic|openai/i.exec(root.words());
        root.check(step + " names nobody but José: " + (said ?? [""])[0], said === null);
    }

    readonly property string long: "A lake is a large body of still water with land around it. Rain, rivers and melting snow fill it. ".repeat(18)

    readonly property var oneModel: ({state: "present", models: ["llama3.2:3b"], readers: [], sizes: {"llama3.2:3b": 2000000000}})

    // Each step: what it sets, then, once drawn, what it checks.
    readonly property var steps: [
        {name: "nobody", set: () => {}, look: () => {
            root.check("without a model it says why: " + root.visibleText("joseNobody"), root.visibleText("joseNobody") === "José can’t answer for now. Settings says what she needs.");
            root.check("and leads to Settings", root.named("joseSettings", null).visible && !root.named("joseAsk", null).visible);
            root.check("the field cannot be typed in", !root.named("joseField", null).enabled);
        }},
        {name: "service", set: () => {
            Models.chosen = "claude";
            Models.claude.state = "ready";
            Jose.draft = "What is a lake?";
        }, look: () => {
            root.check("chosen in Settings, it answers, and what leaves is said: " + root.visibleText("josePlace"), Jose.able && Jose.to === "claude" && root.visibleText("josePlace") === "Over the internet" && root.named("joseAsk", null).enabled);
            Jose.placeSince = Date.now();
            Jose.submit();
            root.check("a Return as the way changes sends nothing", Jose.last === null && Jose.draft === "What is a lake?");
            Models.claude.state = "signed-out";
            root.check("it is signed out: nobody answers, and Settings is one button away", !Jose.able && root.visibleText("josePlace") === "" && root.visibleText("joseNobody") !== "" && root.named("joseSettings", null).visible);
            Models.local.found = root.oneModel;
            root.check("nor does this computer in its place, in silence", !Jose.able && Jose.to === "claude");
            Models.claude.state = "ready";
            root.check("back, it answers: it is the one that was chosen", Jose.able && Jose.to === "claude");
        }},
        {name: "empty", set: () => {
            Models.chosen = "";
            Jose.draft = "";
            Models.local.found = root.oneModel;
        }, look: () => {
            Models.local.found = Object.assign({by: "ssh"}, root.oneModel);
            root.check("a program that passes it on is named: " + root.visibleText("josePlace"), root.visibleText("josePlace") === "Through ssh");
            Models.local.found = root.oneModel;
            root.check("on this computer there is nothing to say of it", Jose.able && Jose.to === "" && root.visibleText("josePlace") === "" && !root.named("joseSettings", null).visible);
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
        {name: "waiting", set: () => {
            Models.chosen = "";
            Jose.draft = "";
            Jose.last = root.exchange({state: "waiting", text: "", message: "Waiting for an answer…", actions: [{id: "stop", text: "Stop"}]});
        }, look: () => {
            root.check("the horizon line, never alone", root.named("joseLine", null).visible && root.visibleText("joseMessage") === "Waiting for an answer…");
            root.check("Stop", root.named("joseButton0", null).text === "Stop");
            root.check("she looks for it", root.named("josePortrait", null).doing === "waiting");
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
            root.check("both go along with the next one", Jose.turns.length === 2);
            root.check("that she can be wrong is said once, under the last answer", root.words().split("José can be wrong.").length === 3 && root.visibleText("joseMessage") === "José can be wrong.");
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
            Models.chosen = "claude";
            Models.claude.state = "ready";
            Jose.given = null;
            Jose.last = root.exchange({asked: "make it shorter", given: {name: "Selected text", words: 252, text: root.long}, state: "review", text: root.long, at: "claude", to: "claude",
                message: Models.unsent("claude"), actions: [{id: "send", text: "Send"}]});
        }, look: () => {
            const talk = root.named("joseTalk", null);
            root.check("the whole text is there to be read", root.visibleText("joseText") === root.long);
            root.check("a long one scrolls, and the panel stays on the display (" + panel.height + ")", talk.contentHeight > talk.height && panel.height <= Tokens.josePanelMaxHeight && panel.height + Tokens.menubarHeight <= 768);
            root.check("with Send in view", root.named("joseButton0", null).mapToItem(panel, 0, 0).y < panel.height - Tokens.josePadding);
            root.check("that it leaves is said beside Send: " + root.visibleText("joseMessage"), root.named("joseButton0", null).text === "Send" && root.visibleText("joseMessage") === "This text leaves your computer when you choose Send, and not before.");
        }},
        {name: "list", set: () => {
            Models.chosen = "";
            Jose.past = [];
            Jose.last = root.exchange({asked: "work mode: dark, Files on the left", act: true, text: "• Dark Appearance\n• Move Files: Left", message: "Nothing has changed yet.", actions: [{id: "run", text: "Run"}]});
        }, look: () => {
            root.check("the list, then Run", root.visibleText("joseText").startsWith("• Dark") && root.named("joseButton0", null).text === "Run" && root.named("joseButton0", null).primary);
            root.check("a list is no part of a conversation", Jose.turns.length === 0);
        }},
        {name: "failed", set: () => {
            Jose.last = root.exchange({state: "failed", text: "", message: Models.endText("absent", true, ""), actions: [{id: "again", text: "Try Again"}, {id: "settings", text: "Open Settings…"}]});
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
            root.silent(step.name);
            step.look();
            root.shoot(step.name, () => {
                set = false;
                root.at++;
            });
        }
    }
}
