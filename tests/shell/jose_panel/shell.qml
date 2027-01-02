pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import Quickshell
import qs.jose
import qs.notifications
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
    // The frames in which the welcome goes, and those that show it with the conversation, text on text (VQ-069).
    property int leaving: 0
    property int overlaid: 0
    property bool opened: false
    readonly property string shots: Quickshell.env("JOSE_SHOTS") ?? ""

    property bool wasDark: false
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

    // Every text that shows, the words of the buttons with it.
    function labels(): var {
        const items = [panel];
        const found = [];
        while (items.length > 0) {
            const item = items.pop();
            if (!item.visible)
                continue;
            if (item instanceof Text && item.text !== "")
                found.push(item.text);
            for (const c of item.children)
                items.push(c);
        }
        return found;
    }

    function shows(name: string): bool {
        const item = root.named(name, null);
        return item !== null && item.visible;
    }

    // The sentence typed, then Return: what José knows by herself answers at once.
    function say(sentence: string): void {
        Jose.draft = sentence;
        Jose.submit();
    }

    function exchange(over: var): var {
        return Object.assign({asked: "What is a lake?", given: null, act: false, to: "", at: "local", by: "", state: "done", text: "A lake is still water, with land around it.",
            message: Jose.words.wrong, actions: [{id: "copy", text: "Copy"}], sent: "What is a lake?", kind: "typed", body: "What is a lake?", known: false, lead: "", card: null, away: false}, over);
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
            root.check("before anything is asked, a greeting and ideas: " + root.visibleText("joseHello"), root.visibleText("joseHello") !== "" && root.shows("joseIdeas") && root.named("joseIdeas", null).children.filter(c => c.visible && c.text).length === 3);
            root.check("her portrait stands on the horizon, without a ground", root.named("joseWelcomePortrait", null).ready && !root.named("joseWelcomePortrait", null).cloth);
            root.check("the field takes words without a model", root.named("joseField", null).enabled && root.named("joseField", null).editor.activeFocus);
            root.say("explain the tides");
            root.check("what she cannot answer says so, with Settings and the web: " + Jose.last.lead, Jose.last.state === "done" && Jose.last.actions.map(a => a.id).join() === "settings,web");
        }},
        {name: "nobody-said", set: () => {}, look: () => {
            root.check("Settings is the first button, which Return presses", root.named("joseButton0", null).primary && root.named("joseButton0", null).text === "Open Settings…");
            Jose.clear();
        }},
        {name: "service", set: () => {
            Models.chosen = "claude";
            Models.claude.state = "ready";
            Jose.draft = "What is a lake?";
        }, look: () => {
            root.check("chosen in Settings, it answers, and what leaves is said: " + root.visibleText("josePlace"), Jose.able && Jose.to === "claude" && root.visibleText("josePlace") === "Over the internet");
            Jose.placeSince = Date.now();
            Jose.submit();
            root.check("a Return as the way changes sends nothing", Jose.last === null && Jose.draft === "What is a lake?");
            Models.claude.state = "signed-out";
            root.check("it is signed out: nobody answers", !Jose.able && root.visibleText("josePlace") === "");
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
            root.check("on this computer there is nothing to say of it", Jose.able && Jose.to === "" && root.visibleText("josePlace") === "");
            const send = root.named("joseSend", null);
            root.check("nothing is typed: the disc is the microphone", send.text === "Speak to José" && !send.filled);
            Jose.draft = "a";
            root.check("one letter is no question: it cannot be sent, and Return sends nothing", root.named("joseField", null).text === "a" && send.text === "Send to José" && !send.enabled);
            Jose.submit();
            Jose.draft = "why is the sky blue?";
            root.check("a question can", send.enabled && send.filled);
            Jose.draft = "";
            root.check("nothing was said, so nothing is new", !root.shows("joseNew"));
            root.check("it is the welcome, and no taller (" + panel.height + ")", panel.home && panel.height === Tokens.joseWelcomeHeight + Tokens.horizonThickness + Tokens.joseFieldHeight);
        }},
        {name: "offered", set: () => {
            held.x = panel.x + panel.width * 0.25;
            held.y = panel.y + panel.height * 0.75;
            held.Drag.active = true;
        }, look: () => {
            const pose = root.named("joseWelcomePortrait", null).pose;
            root.check("a file brought over the panel: the ring round it, and her eyes on it: " + JSON.stringify(pose), root.shows("dropRing") && pose.gazeX < 0 && pose.lean < 0);
            held.Drag.active = false;
        }},
        {name: "timer", set: () => {
            root.say("a 10 minute timer for the tea");
        }, look: () => {
            root.check("a timer is set at once, by rule, without a model: " + JSON.stringify(Jose.last.card), Jose.last.known && Jose.last.state === "done" && Jose.last.card.type === "timer" && Countdowns.items.length === 1);
            root.check("her face is at the head, and nothing goes on", root.named("josePortrait", null).ready && root.named("josePortrait", null).cloth && root.named("josePortrait", null).doing === "");
            root.check("Undo is there, and Return does not press it", root.named("joseButton0", null).text === "Undo" && !root.named("joseButton0", null).primary);
            Jose.since = 0;
            Jose.run("undo");
            root.check("which takes it back", Countdowns.items.length === 0 && Jose.last.lead === "As it was before");
        }},
        {name: "paused", set: () => {
            root.say("a 10 minute timer for the tea");
            root.say("pause the timer");
        }, look: () => {
            const item = Countdowns.items[0];
            root.check("the timer waits, and its card says so: " + JSON.stringify([item, Jose.last.lead, Jose.last.card]), item.left > 0 && Jose.last.lead === "The timer is paused" && Jose.last.card.type === "timer" && root.labels().includes("Paused")
                       && root.labels().includes("Resume") && !root.labels().includes("+1 min"));
            Jose.since = 0;
            Jose.run("undo");
            root.check("Undo lets it go on", Countdowns.items[0].left === undefined);
            Countdowns.remove(item.id);
        }},
        {name: "three", set: () => {
            root.wasDark = Appearance.dark;
            root.say("remind me at 5 pm to call Ana, add bread to my tasks and switch to dark mode");
        }, look: () => {
            root.check("three things in one sentence, each with how it went: " + JSON.stringify(Jose.last.card), Jose.last.card?.rows?.length === 3 && Jose.last.card.rows.every(x => x.state === "done"));
            root.check("they go back together", root.named("joseButton0", null).text === "Undo All");
            Jose.since = 0;
            Jose.run("undo");
            // (in the dark already, the third changed nothing, and it still is so)
            root.check("and all that changed is undone: " + [Jose.last.lead, JSON.stringify(Jose.last.card)], Jose.last.lead === "As it was before" && Jose.last.card.rows.slice(0, 2).every(x => x.state === "undone") && Jose.last.card.rows[2].state === (root.wasDark ? "done" : "undone") && Countdowns.items.length === 0);
            Jose.clear();
        }},
        {name: "sum", set: () => {
            root.say("what is 15% of 240?");
        }, look: () => {
            root.check("a sum: " + Jose.last.lead, Jose.last.lead === "36" && Jose.last.card === null);
            Jose.clear();
        }},
        {name: "day", set: () => {
            Tasks.add({text: "Water the plants", day: Tasks.today, first: false});
            root.say("what's my day like?");
        }, look: () => {
            root.check("her day: " + JSON.stringify(Jose.last), Jose.last.known && Jose.last.state === "done");
            Jose.clear();
        }},
        {name: "scene", set: () => {
            const at = (h, m) => new Date(new Date().getFullYear(), new Date().getMonth(), new Date().getDate() + 1, h, m).getTime();
            const event = (title, from, to, place) => ({title: title, start: from, end: to, allDay: false, place: place, link: "", calendar: "", colour: "", firstDay: Agenda.tomorrow, lastDay: Agenda.tomorrow, id: title});
            Agenda.present = true;
            Agenda.months = {[Agenda.tomorrow.slice(0, 7)]: [event("Delivery", at(9, 0), at(10, 0), "Workshop"), event("Fitting", at(14, 30), at(16, 0), "")]};
            Tasks.add({text: "An hour of sewing", day: Agenda.tomorrow, first: false});
            root.say("what do I have tomorrow?");
        }, look: () => {
            const scene = root.named("joseScene", null);
            root.check("tomorrow as a landscape: " + JSON.stringify(Jose.last), scene !== null && scene.hills.length === 2 && Jose.last.card.type === "day");
            root.check("the longest free stretch is the answer: " + Jose.last.lead, Jose.last.lead.startsWith("Free from"));
            scene.chosen = 15;
            root.check("the sun says the hour and what is there: " + scene.hourText, scene.hourText.startsWith("3:00") && scene.hourText.endsWith(", Fitting"));
            scene.chosen = 12;
            root.check("or that it is free: " + scene.hourText, scene.hourText.endsWith(", free"));
            root.check("the first task has its place there: " + JSON.stringify(Jose.last.actions), Jose.last.actions.length === 1 && /^An hour of sewing at 10:00\sAM$/.test(Jose.last.actions[0].text));
        }},
        {name: "held", set: () => {
            Jose.since = 0;
            Jose.run("hold");
        }, look: () => {
            const held = Countdowns.items.find(i => i.label === "An hour of sewing");
            root.check("a press puts a reminder: " + JSON.stringify([held, Jose.last.asked]), held !== undefined && held.kind === "reminder" && new Date(held.ends).getHours() === 10 && Jose.last.lead === "You will be reminded");
            root.say("what do I have tomorrow?");
            root.check("it is not offered twice", !Jose.last.actions.some(a => a.id === "hold"));
            Countdowns.remove(held.id);
            Jose.clear();
        }},
        {name: "missed", set: () => {
            const keys = [Notifications.postInternalAction("The cloth comes at 10", "Not at 9, the driver says.", () => root.opened = true), Notifications.addInternal("Amina", "Are you there at 3?", 1, [], "Letters")];
            keys.forEach(k => Notifications.miss(k));
            Settings.setNotificationsAppPreview("Letters", "never");
            root.say("what did I miss?");
        }, look: () => {
            const rows = Jose.last.card.rows;
            root.check("each with its words, and a button when it opens something: " + JSON.stringify(rows), rows.length === 2 && rows.some(r => r.title === "The cloth comes at 10" && r.detail.endsWith("Not at 9, the driver says.") && r.button?.text === "Open"));
            root.check("the words of an app whose previews are off do not show", rows.some(r => r.title === "Letters" && r.button === null) && !JSON.stringify(rows).includes("Amina") && !JSON.stringify(rows).includes("at 3"));
            root.say("read my latest messages");
            root.check("nor in the latest: " + JSON.stringify(Jose.last.card.rows), !JSON.stringify(Jose.last.card.rows).includes("Amina") && Jose.last.card.rows.length >= 2);
            Settings.setNotificationsAppPreview("Letters", "default");
            Jose.clear();
        }},
        {name: "scarf", set: () => {
            root.say("put on a green headscarf");
        }, look: () => {
            root.check("her headscarf is green, in her portrait and in her head: " + Settings.joseScarf, Settings.joseScarf === "green" && root.named("joseScarfPortrait", null).worn === "green" && root.named("josePortrait", null).worn === "green");
            root.named("joseScarves", null).chosen(5);
            root.check("another one is a click away", Settings.joseScarf === "violet" && root.shows("joseScarves"));
            Jose.since = 0;
            Jose.run("undo");
            root.check("and the pink one comes back", Settings.joseScarf === "pink" && Jose.last.lead === "As it was before");
            Jose.clear();
        }},
        {name: "keep", set: () => {
            root.say("remember that my sister is called Awa");
        }, look: () => {
            root.check("she keeps it, in the person's words: " + JSON.stringify(Jose.last), Jose.last.known && Jose.last.lead === "It is kept" && Kept.items.length === 1 && Kept.items[0].text === "My sister is called Awa");
            root.say("what is my sister called?");
            root.check("and says it again, without a model: " + Jose.last.lead, Jose.last.known && Jose.last.lead === "My sister is called Awa");
            root.say("remember that my password is moon42");
            root.check("a secret is not kept: " + Jose.last.lead, Kept.items.length === 1 && Jose.last.actions.length === 0);
            Jose.clear();
        }},
        {name: "kept", set: () => {
            root.say("remember that the code of the gate is 4512");
            root.say("remember I am allergic to peanuts");
            Jose.clear();
            root.say("what do you know about me?");
        }, look: () => {
            root.check("all of it, the newest first: " + JSON.stringify(Jose.last.card), Jose.last.card.rows.map(x => x.title).join("|") === "I am allergic to peanuts|The code of the gate is 4512|My sister is called Awa");
            Jose.since = 0;
            Jose.run(Jose.last.card.rows[1].button.id);
            root.check("one is forgotten at a press", Kept.items.length === 2 && Jose.last.text === "The code of the gate is 4512");
            Jose.since = 0;
            Jose.run("undo");
            root.check("and comes back at its place", Kept.items.map(i => i.id).join() === "3,2,1");
            root.say("forget everything");
            root.check("all of it is asked first: " + Jose.last.lead, Kept.items.length === 3 && Jose.last.actions[0].id === "forgetAll");
            Jose.since = 0;
            Jose.run("forgetAll");
            root.check("then forgotten", Kept.items.length === 0);
            Jose.clear();
        }},
        {name: "weather", set: () => {
            Jose.begin(root.exchange(root.weather));
        }, look: () => {
            root.check("the weather says that it came over the internet", root.shows("joseAway"));
        }},
        {name: "asking-weather", set: () => {
            Jose.begin(root.exchange({asked: "Will it rain in Dschang?", known: true, away: true, state: "waiting", text: "", message: "Asking for the weather…", actions: []}));
        }, look: () => {
            root.check("while it is asked, the line is dots, and the head says it", root.shows("joseDots") && !root.shows("joseLine") && root.visibleText("joseState") === "Asking for the weather…");
        }},
        {name: "waiting", set: () => {
            Models.chosen = "";
            Jose.clear();
            Jose.last = root.exchange({state: "waiting", text: "", message: "Waiting for an answer…", actions: [{id: "stop", text: "Stop"}]});
        }, look: () => {
            root.check("the horizon line, never alone", root.shows("joseLine") && root.visibleText("joseState") === "Waiting for an answer…");
            root.check("the disc stops it", root.named("joseSend", null).text === "Stop" && root.named("joseSend", null).enabled);
            root.check("she looks for it", root.named("josePortrait", null).doing === "waiting");
        }},
        {name: "answer", set: () => {
            Jose.past = [root.exchange({})];
            Jose.last = root.exchange({asked: "And why is it blue?", text: "The water and the sky\nIt mirrors the sky, and water takes a little of the red out of the light.\n\n• On a grey day, it is grey.\n• Over sand, it is green.", sent: "And why is it blue?"});
        }, look: () => {
            root.check("both are there", said().height > 0 && root.visibleText("joseAsked") === "And why is it blue?");
            root.check("a short first line is the heading", root.named("joseText", null).parts.lead === "The water and the sky" && root.named("joseText", null).parts.blocks.length === 3);
            root.check("the line is gone", !root.shows("joseLine"));
            const face = root.named("josePortrait", null);
            root.check("nothing goes on any more", face.doing === "" && face.gesture !== "nodding");
            Jose.answered();
            root.check("a whole answer: she nods", face.gesture === "nodding");
            root.check("both go along with the next one", Jose.turns.length === 2);
            root.check("that she can be wrong is said once, under the last answer", root.words().split("José can be wrong.").length === 3 && root.visibleText("joseWrong") === "José can be wrong.");
            root.check("a new conversation can start", root.shows("joseNew"));
            root.check("the whole answer can be copied", root.shows("joseCopy"));
        }},
        {name: "paste", set: () => {
            Clipboard.watchTarget("0xabc");
            Jose.last = root.exchange({actions: [{id: "copy", text: "Copy"}, {id: "paste", text: "Paste"}]});
        }, look: () => {
            root.check("Paste has a window to go to", root.named("joseButton0", null).enabled && root.named("joseButton0", null).text === "Paste");
            Clipboard.pasteTargetClosed = true;
            root.check("which closed: Paste waits, Copy does not", !root.named("joseButton0", null).enabled && root.named("joseCopy", null).enabled);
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
            root.check("with Send in view", root.named("joseButton0", null).mapToItem(panel, 0, 0).y < panel.height - Tokens.joseFieldHeight);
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
            root.check("what can be done with a text, without a word to type: " + JSON.stringify(Jose.commands), panel.home && root.shows("joseCommands") && root.shows("joseCommand_summarize"));
        }},
        {name: "listening", set: () => {
            Jose.given = null;
            Jose.voice.phase = "listening";
        }, look: () => {
            root.check("the microphone is open: the field says it, the hills rise, and she leans", root.named("joseField", null).placeholderText === "Listening…" && root.named("joseHills", null).up && root.named("joseWelcomePortrait", null).doing === "listening");
            root.check("the disc closes it", root.named("joseSend", null).text === "Stop Listening");
        }},
        {name: "listening-said", set: () => {
            Jose.past = [];
            Jose.last = root.exchange({});
        }, look: () => {
            root.check("under a conversation the hills have their own room", root.visibleText("joseState") === "Listening…");
        }}
    ]

    readonly property var weather: ({asked: "Will it rain today?", known: true, away: true, lead: "Rain around 4:00 PM", text: "", message: "", actions: [], card: {type: "weather", place: "Bamenda",
        now: {symbol: "cloud-sun", temp: "22°", name: "Partly Cloudy", range: "17° to 24°"}, days: [],
        hours: [["1:00 PM", "cloud-sun", "23°"], ["2:00 PM", "cloud-sun", "24°"], ["3:00 PM", "cloud", "23°"], ["4:00 PM", "cloud-rain", "20°"], ["5:00 PM", "cloud-rain", "19°"]].map(h => ({text: h[0], symbol: h[1], temp: h[2]}))}})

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
    Binding {
        target: Appearance
        property: "reduceTransparency"
        value: Settings.reduceTransparency
    }
    Binding {
        target: Appearance
        property: "reduceMotion"
        value: Settings.reduceMotion
    }
    Binding {
        target: Appearance
        property: "increaseContrast"
        value: Settings.increaseContrast
    }
    Binding {
        target: Appearance
        property: "textScale"
        value: Settings.textSize
    }

    FloatingWindow {
        implicitWidth: 1366
        implicitHeight: 768
        color: Appearance.colors.windowBackground

        // What a picture holds: the panel over a plain ground, as over a wallpaper.
        Rectangle {
            id: stage
            x: 400 - Tokens.spacingLg
            width: panel.width + 2 * Tokens.spacingLg
            height: panel.height + Tokens.menubarHeight + Tokens.spacingLg
            color: Appearance.dark ? Tokens.colorBrand.slate : Tokens.colorBrand.sage

            JosePanel {
                id: panel
                x: Tokens.spacingLg
                y: Tokens.menubarHeight
            }

            // What the pointer holds while files are dragged.
            Item {
                id: held
                width: 1
                height: 1
                Drag.active: false
                Drag.keys: ["text/uri-list"]
            }
        }
    }

    function shoot(name: string, then: var): void {
        if (root.shots === "") {
            then();
            return;
        }
        const taken = stage.grabToImage(result => {
            result.saveToFile(root.shots + "/" + root.at + "-" + name + ".png");
            root.shooting = false;
            then();
        }, Qt.size(stage.width * 2, stage.height * 2));
        root.shooting = taken;
        if (!taken)
            then();
    }

    FrameAnimation {
        running: true
        onTriggered: {
            const welcome = root.named("joseWelcome", null);
            const talk = root.named("joseTalk", null);
            if (!panel.home && welcome.visible && welcome.opacity > 0) {
                root.leaving++;
                if (talk.visible && talk.opacity > 0)
                    root.overlaid++;
            }
        }
    }

    Timer {
        // Longer than the panel takes to grow.
        interval: Tokens.motionNormal + 80
        repeat: true
        running: true
        property bool set: false
        onTriggered: {
            if (root.shooting)
                return;
            const step = root.steps[root.at];
            if (step === undefined) {
                stop();
                root.check("the welcome is seen leaving (" + root.leaving + " frames)", root.leaving > 0);
                root.check("and is gone before the conversation comes (" + root.overlaid + " frames of both)", root.overlaid === 0);
                console.info(root.failures.length === 0 ? "jose-panel: PASS" : "jose-panel: FAIL " + root.failures.join("; "));
                Qt.quit();
                return;
            }
            if (!set) {
                step.set();
                set = true;
                return;
            }
            root.shoot(step.name, () => {
                try {
                    root.silent(step.name);
                    step.look();
                } catch (e) {
                    root.failures.push(step.name + ": " + e);
                }
                set = false;
                root.at++;
            });
        }
    }
}
