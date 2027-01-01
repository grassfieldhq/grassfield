import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml

// Settings > José (owner decision Q-195, ADR-0128; docs/specs/jose.md, docs/specs/settings.md): her portrait and the dedication; the model of this computer and what is
// missing before there is one; what she may look through; who answers; the answers read aloud. The store and the shell are fakes.
TestCase {
    id: testCase
    name: "SettingsJose"
    width: 508
    height: 700
    visible: true
    when: windowShown

    Component {
        id: storeComponent
        QtObject {
            property var values: Object.assign({}, SettingsContract.ALL_DEFAULTS)
            property var writes: []
            function value(key: string): var {
                return values[key];
            }
            function setMany(entries: var): bool {
                writes.push(entries);
                values = Object.assign({}, values, entries);
                return true;
            }
            function set(key: string, v: var): bool {
                const e = {};
                e[key] = v;
                return setMany(e);
            }
        }
    }

    Component {
        id: pageComponent
        SettingsQml.JosePage {
            width: 508
            height: 700
        }
    }

    // The shell's answers to askShellForModels, one after the other; the last one again after that.
    Component {
        id: backendComponent
        QtObject {
            id: fake
            property var answers: []
            property int asked: 0
            signal finished(string tag, bool ok, string output)
            property bool installed: false
            property bool voice: false
            function hasCommand(name: string): bool {
                return name === "ollama" && installed || name === "spd-say" && voice;
            }
            function askShellForModels(tag: string): void {
                const a = answers[Math.min(asked, answers.length - 1)];
                asked++;
                Qt.callLater(() => fake.finished(tag, a !== null, a === null ? "" : JSON.stringify(a) + "\n"));
            }
            // The same for askShellForServices; none: no shell.
            property var services: [null]
            property int serviceAsked: 0
            function askShellForServices(tag: string): void {
                const a = services[Math.min(serviceAsked, services.length - 1)];
                serviceAsked++;
                Qt.callLater(() => fake.finished(tag, a !== null, a === null ? "" : JSON.stringify(a) + "\n"));
            }
        }
    }

    function make(answers, values, services) {
        const store = createTemporaryObject(storeComponent, testCase);
        store.values = Object.assign({}, store.values, values ?? {});
        const backend = answers ? createTemporaryObject(backendComponent, testCase, {answers: answers, services: services ?? [null]}) : null;
        const page = createTemporaryObject(pageComponent, testCase, {store: store, backend: backend});
        verify(page);
        return {store: store, page: page, backend: backend};
    }

    function row(t, title) {
        return find(t.page.contentItem, i => i.title === title && i.subtitle !== undefined);
    }

    function cleanup() {
        Appearance.dark = true;
    }

    // The choice of who answers, by its title.
    function pick(t, title) {
        return find(row(t, title), i => i instanceof RadioButton);
    }

    // A click where it stands: the rows that have just come have their places first.
    function press(item) {
        const window = testCase.Window.window;
        if (isPolishScheduled(window))
            verify(waitForPolish(window, 3000));
        mouseClick(item);
    }

    // Her face is on the page, whole, in the light and in the dark, and says nothing that her name beside it does not.
    function test_portrait() {
        const t = make([twoModels]);
        const face = find(t.page.contentItem, i => i.objectName === "josePagePortrait");
        verify(face);
        for (const dark of [false, true]) {
            Appearance.dark = dark;
            tryVerify(() => face.ready, 3000, dark ? "dark" : "light");
        }
        verify(Math.abs(face.height - Tokens.josePortraitLargeSize) < 1, face.height);
        compare(face.accessibleName, "");
        const heading = find(t.page.contentItem, i => i.objectName === "paneHeading");
        compare(heading.text, "José");
        verify(heading.mapToItem(face, 0, 0).x >= face.width, "her name is beside it");
        const detail = find(t.page.contentItem, i => i.objectName === "paneHeadingDetail");
        verify(detail.mapToItem(face, 0, 0).y >= face.height, "nothing is over it");
    }

    // The smallest place is not smaller than the drawing can be read.
    function test_portraitSize() {
        const small = createTemporaryObject(portraitComponent, testCase, {size: 8});
        verify(Math.abs(small.width - Tokens.josePortraitMinSize) < 1, small.width);
        const own = createTemporaryObject(portraitComponent, testCase);
        verify(Math.abs(own.width - Tokens.josePortraitSize) < 1, own.width);
    }

    Component {
        id: portraitComponent
        JosePortrait {}
    }

    function test_dedication() {
        const t = make([twoModels]);
        const words = find(t.page.contentItem, i => i.objectName === "joseDedication");
        verify(words && words.visible && !words.truncated);
        compare(words.text, "José bears the name of a mother.\nHer face is drawn in her memory.");
    }

    function test_menuBar() {
        const t = make([twoModels]);
        const toggle = named(t.page.contentItem, "Show José in the menu bar");
        verify(toggle.checked, "in the bar as shipped (Q-181)");
        toggle.toggled(false);
        compare(last(t.store), {"menubar.showJose": false});
    }

    readonly property var twoModels: ({state: "present", models: [{name: "llama3.2:3b", size: 2019393189}, {name: "mistral:7b", size: 4113301824}]})

    // Ask (ADR-0094 slice 1.3): the models the shell found, which one is asked and what it takes.
    function test_askModels() {
        const t = make([{state: "looking", models: []}, twoModels]);
        verify(!row(t, "Model").visible, "nothing is said before the answer");
        verify(!row(t, "No model found").visible);
        tryVerify(() => row(t, "Model").visible, 3000);
        compare(t.backend.asked, 2, "asked again while the shell looks");
        const box = named(t.page.contentItem, "Model");
        compare(box.model.map(m => m.id), ["llama3.2:3b", "mistral:7b"]);
        compare(box.value, "llama3.2:3b", "the first one without a choice");
        verify(row(t, "Model").subtitle.indexOf("2.0 GB") > 0, row(t, "Model").subtitle);
        box.picked("mistral:7b");
        compare(last(t.store), {"search.localModel.model": "mistral:7b"});
        compare(box.value, "mistral:7b");
        verify(row(t, "Model").subtitle.indexOf("4.1 GB") > 0, row(t, "Model").subtitle);
        t.store.set("search.localModel.model", "gone:1b");
        compare(box.value, "llama3.2:3b", "a model that was removed: the first one, as the shell does");
    }

    // Say (slice 2.5): offered with a model that passed, and the page says so when the chosen one did not.
    function test_say() {
        const some = Object.assign({}, twoModels, {sayWith: "mistral:7b", models: twoModels.models.map(m => Object.assign({say: m.name === "mistral:7b"}, m))});
        const t = make([some]);
        tryVerify(() => row(t, "Say what you want done").visible);
        compare(named(t.page.contentItem, "Model").value, "mistral:7b", "without a choice, the one that passed, as the shell does");
        verify(row(t, "Say what you want done").subtitle.indexOf("nothing runs before") > 0);
        t.store.set("search.localModel.model", "llama3.2:3b");
        verify(row(t, "Say what you want done").subtitle.indexOf("Not with this model") === 0, row(t, "Say what you want done").subtitle);
        verify(row(t, "Say what you want done").subtitle.indexOf("mistral:7b") > 0, "it names one that did");
        t.store.set("search.localModel.model", "mistral:7b");
        verify(row(t, "Say what you want done").subtitle.indexOf("nothing runs before") > 0);
        t.store.set("search.localModel.enabled", false);
        verify(!row(t, "Say what you want done").visible);
        t.store.set("jose.answersWith", "claude");
        verify(row(t, "Say what you want done").visible, "a service that is on does it too (Q-187)");
        verify(row(t, "Say what you want done").subtitle.indexOf("nothing runs before") > 0);
        const old = make([twoModels]);
        tryVerify(() => row(old, "Model").visible);
        verify(!row(old, "Say what you want done").visible, "a shell that does not say it");
    }

    // The answers read aloud (ADR-0123 D-10): off as shipped, offered once there is a voice; without one, the line that installs it.
    function test_readAloud() {
        const t = make([twoModels]);
        const aloud = () => row(t, "Read Answers Aloud");
        verify(aloud().visible);
        verify(aloud().subtitle.endsWith("grassland install speech-dispatcher espeak-ng"), aloud().subtitle);
        const toggle = named(t.page.contentItem, "Read Answers Aloud");
        verify(!toggle.visible && !toggle.checked, "no switch that would do nothing");
        t.page.watchMs = 10;
        const copy = find(aloud(), i => i.push === true && i.text !== undefined);
        verify(copy.visible);
        copy.clicked();
        compare(t.page.voiceCopied, true);
        t.backend.voice = true;
        t.page.findVoice();
        tryVerify(() => toggle.visible);
        verify(!copy.visible);
        verify(aloud().subtitle.indexOf("Escape stops her") > 0);
        toggle.toggled(true);
        compare(last(t.store), {"jose.readAloud": true});
        t.store.set("accessibility.screenReader", true);
        verify(aloud().subtitle.indexOf("screen reader is on") > 0);
        t.store.set("search.localModel.enabled", false);
        verify(!aloud().visible, "nobody answers");
        t.store.set("jose.answersWith", "claude");
        verify(aloud().visible, "a service does");
    }

    // What José may look through (ADR-0123 D-11): nothing as shipped, one switch each, and no row without a model of this computer.
    function test_looksIn_data() {
        return [{tag: "memos", title: "Look Through My Memos"}, {tag: "messages", title: "Look Through My Messages"}, {tag: "notifications", title: "Look Through My Notifications"}];
    }

    function test_looksIn(data) {
        const t = make([twoModels]);
        verify(row(t, data.title).visible);
        const toggle = named(t.page.contentItem, data.title);
        verify(!toggle.checked, "off as shipped");
        toggle.toggled(true);
        const e = {};
        e["jose.looksIn." + data.tag] = true;
        compare(last(t.store), e);
        t.store.set("search.localModel.enabled", false);
        t.store.set("jose.answersWith", "claude");
        verify(!row(t, data.title).visible, "a service never gets them");
    }

    function test_askSwitch() {
        const t = make([twoModels]);
        tryVerify(() => row(t, "Model").visible);
        const toggle = named(t.page.contentItem, "Use a Model of This Computer");
        verify(toggle.checked, "on by default: it does nothing without a model");
        toggle.toggled(false);
        compare(last(t.store), {"search.localModel.enabled": false});
        verify(!row(t, "Model").visible);
        const asked = t.backend.asked;
        toggle.toggled(true);
        compare(t.backend.asked, asked + 1, "turned on: asked again");
        // The shell may not have read the switch yet.
        const off = make([{state: "off", models: []}, twoModels]);
        tryVerify(() => row(off, "Model").visible, 3000);
        const never = make([twoModels], {"search.localModel.enabled": false});
        compare(never.backend.asked, 0, "off: nothing is asked");
    }

    function claude(on, state, account) {
        return [{id: "claude", on: on, state: state, account: account ?? ""}];
    }
    function codex(on, state, account) {
        return [{id: "codex", on: on, state: state, account: account ?? ""}];
    }

    // Who answers (Q-193; ADR-0094 D-2): this computer until a service is chosen here, with what is sent and by whom in words before it is.
    function test_service() {
        const t = make([twoModels], {}, [claude(false, "looking"), claude(false, "found"), claude(true, "looking"), claude(true, "ready", "a@b.example · max")]);
        verify(!row(t, "Claude").visible && !row(t, "This Computer").visible, "no choice before the agent is found");
        tryVerify(() => row(t, "Claude").visible, 3000);
        verify(pick(t, "This Computer").checked && !pick(t, "Claude").checked, "this computer as shipped");
        verify(!row(t, "Claude account").visible);
        const says = row(t, "Claude").subtitle;
        for (const word of ["Anthropic", "Claude Code", "account", "date", "version", "shell", "folder", "identifies this computer"])
            verify(says.indexOf(word) >= 0, word + ": " + says);
        const asked = t.backend.serviceAsked;
        press(pick(t, "Claude"));
        compare(last(t.store), {"jose.answersWith": "claude"});
        verify(pick(t, "Claude").checked && !pick(t, "This Computer").checked, "one answers");
        compare(t.backend.serviceAsked, asked + 1, "chosen: asked again");
        tryVerify(() => row(t, "Claude account").visible, 3000);
        compare(row(t, "Claude account").subtitle, "Signed in as a@b.example · max");
        const writes = t.store.writes.length;
        press(row(t, "Claude"));
        compare(t.store.writes.length, writes, "chosen already: nothing is written");
        press(row(t, "This Computer"));
        compare(last(t.store), {"jose.answersWith": "computer"});
        verify(pick(t, "This Computer").checked && !pick(t, "Claude").checked);
        verify(!row(t, "Claude account").visible);
    }

    // This computer is chosen again after its model was turned off: that one is wanted again.
    function test_thisComputerAgain() {
        const t = make([twoModels], {"jose.answersWith": "claude", "search.localModel.enabled": false}, [claude(true, "ready")]);
        tryVerify(() => row(t, "Claude").visible, 3000);
        verify(!pick(t, "This Computer").checked);
        row(t, "This Computer").radioPicked();
        compare(t.store.value("jose.answersWith"), "computer");
        compare(t.store.value("search.localModel.enabled"), true);
    }

    // Two services: each has its row and its account, and the one whose agent is not there has none.
    function test_services() {
        const t = make([twoModels], {}, [claude(false, "found").concat(codex(false, "absent")), claude(false, "found").concat(codex(false, "found")), claude(false, "found").concat(codex(true, "ready", "ChatGPT"))]);
        tryVerify(() => row(t, "Claude").visible, 3000);
        verify(!row(t, "Codex").visible);
        t.page.findServices();
        tryVerify(() => row(t, "Codex").visible, 3000);
        const says = row(t, "Codex").subtitle;
        for (const word of ["OpenAI", "Codex", "account", "version", "identifies this computer"])
            verify(says.indexOf(word) >= 0, word + ": " + says);
        row(t, "Codex").radioPicked();
        compare(last(t.store), {"jose.answersWith": "codex"});
        tryVerify(() => row(t, "Codex account").visible, 3000);
        compare(row(t, "Codex account").subtitle, "Signed in with ChatGPT");
        verify(!row(t, "Claude account").visible);
        verify(!pick(t, "Claude").checked && !pick(t, "This Computer").checked, "one of them answers");
        const key = make([twoModels], {"jose.answersWith": "codex"}, [codex(true, "ready", "API")]);
        tryVerify(() => row(key, "Codex account").visible, 3000);
        compare(row(key, "Codex account").subtitle, "Signed in with an API key");
    }

    // The shell has not read the choice yet: it is asked again.
    function test_serviceJustOn() {
        const t = make([twoModels], {"jose.answersWith": "claude"}, [claude(false, "found"), claude(true, "ready", "a@b.example")]);
        tryVerify(() => row(t, "Claude account").visible, 3000);
        compare(row(t, "Claude account").subtitle, "Signed in as a@b.example");
        compare(pick(t, "Claude account"), null, "the account is no choice of its own");
    }

    function test_serviceState_data() {
        return [
            {tag: "signed-out", state: "signed-out", line: "signed out"},
            {tag: "old", state: "old", line: "limited to a question"},
            {tag: "elsewhere", state: "elsewhere", line: "elsewhere than to Anthropic"},
            {tag: "error", state: "error", line: "doesn’t say"},
            {tag: "absent", state: "absent", line: "isn’t installed"},
            {tag: "shim", state: "shim", line: "installed with mise or asdf"},
            {tag: "ready", state: "ready", line: "Signed in"},
            {tag: "unknown", state: "new", line: ""}
        ];
    }

    function test_serviceState(data) {
        const t = make([twoModels], {"jose.answersWith": "claude"}, [claude(true, data.state)]);
        tryCompare(t.backend, "serviceAsked", 1);
        wait(0);
        wait(0);
        verify(row(t, "Claude").visible, "it is the one that was chosen: it stays in sight");
        compare(row(t, "Claude account").visible, data.line !== "");
        if (data.line !== "")
            verify(row(t, "Claude account").subtitle.indexOf(data.line) >= 0, row(t, "Claude account").subtitle);
    }

    // Installed with a version manager: the row says why Search can't use it, instead of nothing, and has no switch.
    function test_onlyThroughAVersionManager() {
        const t = make([twoModels], {}, [claude(false, "shim").concat(codex(false, "found"))]);
        tryCompare(t.backend, "serviceAsked", 1);
        tryVerify(() => row(t, "Claude").visible, 3000);
        verify(row(t, "Claude").subtitle.indexOf("Claude Code was installed with mise or asdf") === 0, row(t, "Claude").subtitle);
        compare(pick(t, "Claude"), null, "no choice that would do nothing");
        compare(row(t, "Claude account").visible, false, "said once");
        verify(pick(t, "Codex").visible);
        verify(row(t, "Codex").subtitle.indexOf("Sends your question, and what goes with it, to OpenAI") === 0);
    }

    // The page says all that a service gets, before one is chosen (docs/specs/ask-services.md section 2).
    function test_whatGoesToAService() {
        const t = make([twoModels], {}, [claude(false, "found")]);
        tryVerify(() => row(t, "Claude").visible, 3000);
        const said = find(t.page, i => String(i.captionDetail ?? "").indexOf("goes to a service on the internet before you choose it here") > 0)?.captionDetail ?? "";
        for (const part of ["everything you ask her then goes to it", "Over the internet", "earlier ones", "their answers", "the passages of a file", "shown them to you whole", "the list of what José can do"])
            verify(said.indexOf(part) > 0, part + " is in: " + said);
    }

    function test_noService_data() {
        return [
            {tag: "not installed", answer: claude(false, "absent")},
            {tag: "no shell", answer: null},
            {tag: "not an answer", answer: "refused"},
            {tag: "another service", answer: [{id: "other", on: false, state: "found"}, null]}
        ];
    }

    function test_noService(data) {
        const t = make([twoModels], {}, [data.answer]);
        tryCompare(t.backend, "serviceAsked", 1);
        wait(0);
        wait(0);
        verify(!row(t, "Claude").visible);
        verify(!row(t, "Claude account").visible);
    }

    function test_noModel_data() {
        return [
            {tag: "not installed", answer: {state: "absent", models: []}, line: "isn’t installed", remedy: "grassland install ollama"},
            {tag: "not running", answer: {state: "absent", models: []}, installed: true, line: "isn’t running", remedy: "systemctl enable --now ollama"},
            {tag: "another account's", answer: {state: "absent", models: [], other: true}, installed: true, line: "a container", remedy: ""},
            {tag: "no model", answer: {state: "present", models: [], sayWith: "good:4b"}, installed: true, line: "no model", remedy: "ollama pull good:4b"},
            {tag: "not a model", answer: {state: "present", models: [null, {name: 3, size: 1}, {name: "", size: 9}, {name: "a:1b"}], sayWith: "good:4b"}, installed: true, line: "no model", remedy: "ollama pull good:4b"},
            {tag: "no shell", answer: null, line: ""},
            {tag: "not an answer", answer: "refused", line: ""}
        ];
    }

    function test_noModel(data) {
        const t = make([data.answer]);
        t.backend.installed = data.installed === true;
        tryCompare(t.backend, "asked", 1);
        wait(0);
        wait(0);
        verify(!row(t, "Model").visible);
        const none = row(t, "No model found");
        compare(none.visible, data.line !== "");
        if (data.line === "")
            return;
        verify(none.subtitle.indexOf(data.line) > 0, none.subtitle);
        // The line to type is on the page and goes to the clipboard as it is.
        const copy = find(none, i => i.push === true && i.text !== undefined);
        compare(copy.visible, data.remedy !== "");
        verify(none.subtitle.indexOf("%1") < 0 && none.subtitle.endsWith(data.remedy), none.subtitle);
        if (data.remedy === "")
            return;
        copy.clicked();
        compare(copy.text, "Copied");
        pasted.clear();
        pasted.paste();
        compare(pasted.text, data.remedy);
    }

    TextEdit {
        id: pasted
        visible: false
    }

    // Ollama started, or a model that came, while the page is there: the page sees it without being asked.
    function test_modelComes() {
        const looking = {state: "looking", models: []};
        const t = make([{state: "absent", models: []}, looking, looking, looking, looking, looking, twoModels]);
        tryVerify(() => row(t, "No model found").visible);
        t.page.watchMs = 50;
        tryVerify(() => t.backend.asked >= 2);
        wait(0);
        verify(row(t, "No model found").visible, "what was found stays while the shell looks again");
        tryVerify(() => row(t, "Model").visible, 3000);
        verify(!row(t, "No model found").visible);
        const asked = t.backend.asked;
        wait(200);
        compare(t.backend.asked, asked, "found: asked no more");
    }

    // The person's own program that passes the questions on is named.
    function test_passedOn() {
        const t = make([Object.assign({by: "ssh"}, twoModels)]);
        tryVerify(() => row(t, "Model").visible);
        verify(row(t, "Model").subtitle.indexOf("ssh") > 0 && row(t, "Model").subtitle.indexOf("2.0 GB") > 0, row(t, "Model").subtitle);
    }

    function find(item, pred) {
        if (!item)
            return null;
        if (pred(item))
            return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            const hit = find(kids[i], pred);
            if (hit)
                return hit;
        }
        if (item.contentItem && item.contentItem !== item) {
            const hit = find(item.contentItem, pred);
            if (hit)
                return hit;
        }
        return null;
    }

    function named(root, name) {
        return find(root, i => i.accessibleName === name);
    }

    function last(store) {
        return store.writes[store.writes.length - 1];
    }
}
