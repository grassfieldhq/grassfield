pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Settings > José (owner decision Q-191, ADR-0126; docs/specs/settings.md, docs/specs/jose.md): everything about the system's AI in one place, her portrait at its head. The
// model of this computer that a question goes to, among those the shell finds, and what is missing before there is one; what she may look through (ADR-0123 D-11); the
// services on the internet (ADR-0094 D-2), each off until it is turned on here, with the account its agent says and what that agent adds; the answers read aloud. The keys are
// those the shell follows live (shell/jose/Jose.qml, shell/search/Search.qml); most kept the names they had in Settings > Search.
SettingsPage {
    id: root

    required property var store
    // Asks the shell for the models (backend.h askShellForModels); null in a test that does not need them.
    property var backend: null

    // The models Search can ask: {state, models: [{name, size, say}], sayWith, other, omarchy, by} as the shell says it (LocalModel.qml `summary`); state ""
    // while it has not answered, or when no shell can be asked.
    property var found: ({state: "", models: [], sayWith: "", other: false, by: ""})
    // Ollama's program is on this computer.
    property bool installed: false
    // What is missing before a question can be asked, "" for nothing: "program", "running", "model", or "other" (another account's Ollama).
    readonly property string missing: !root.askOn || root.model !== null ? "" : root.found.state === "present" ? "model" : root.found.state !== "absent" ? "" : root.found.other ? "other" : root.installed ? "running" : "program"
    // What to type in a terminal for it: one step at a time, the page sees when it is done and says the next. Grassfield installs no model (cahier 6.15).
    readonly property string remedy: ({program: "grassland install ollama", running: "systemctl enable --now ollama", model: "ollama pull " + root.found.sayWith})[root.missing] ?? ""
    // Between two looks while something is missing; a test shortens it.
    property int watchMs: Tokens.settingsModelWatchMs
    property bool copied: false
    onRemedyChanged: root.copied = false
    readonly property bool askOn: root.store.value("search.localModel.enabled") === true
    // The one a question goes to, chosen as the shell does (LocalModel.js `chooseModel`): the setting while it is installed, else the first that passed
    // Say's measure, else the first.
    readonly property var model: root.found.models.find(m => m.name === root.store.value("search.localModel.model")) ?? root.found.models.find(m => m.say === true) ?? root.found.models[0] ?? null
    property int asks: 0

    function findModels(): void {
        root.asks = 0;
        root.askAgain();
    }

    // The services of the shell (shell/search/AskService.js): `name` is the row's, `to` who receives the question, `agent` the program that puts it. Names of
    // others: never translated. `says` is what is sent and added, measured (docs/specs/ask-services.md section 2).
    readonly property var services: [
        {
            id: "claude", name: "Claude", to: "Anthropic", agent: "Claude Code",
            says: qsTr("Sends your question, and what goes with it, to Anthropic, with the Claude Code installed on this computer and the account you use there. Claude Code adds the date, the system’s name and version, the shell, the path of an empty folder and a number that identifies this computer.")
        },
        {
            id: "codex", name: "Codex", to: "OpenAI", agent: "Codex",
            says: qsTr("Sends your question, and what goes with it, to OpenAI, with the Codex installed on this computer and the account you use there. Codex adds the time, the system’s name and version, its own version, a description of its tools and a number that identifies this computer.")
        }
    ]
    // How each is, by its id, as the shell says it (AskService.qml `summary`): {on, state, account}; nothing while no shell has answered.
    property var told: ({})
    property int serviceAsks: 0
    // The switches that are on, for one signal when any changes.
    readonly property string servicesOn: root.services.filter(s => root.serviceOn(s.id)).map(s => s.id).join(" ")

    function serviceOn(id: string): bool {
        return root.store.value("search.askServices." + id) === true;
    }

    // There once the agent is on this computer, or while its switch is on.
    function serviceShown(id: string): bool {
        const state = root.told[id]?.state ?? "";
        return root.serviceOn(id) || state !== "" && state !== "looking" && state !== "absent";
    }

    function findServices(): void {
        root.serviceAsks = 0;
        root.askServicesAgain();
    }

    function askServicesAgain(): void {
        if (root.backend === null)
            return;
        root.serviceAsks++;
        root.backend.askShellForServices("jose.services");
    }

    // What the row says of the account, "" when there is nothing to say.
    function serviceWords(service: var): string {
        const now = root.told[service.id];
        if (!now)
            return "";
        const words = {
            ready: now.account !== "" ? qsTr("Signed in as %1", "%1: an account, as Claude Code says it").arg(now.account) : qsTr("Signed in"),
            absent: qsTr("%1 isn’t installed on this computer. The row appears in Search once it is, and signed in.", "%1: a program's name").arg(service.agent),
            shim: qsTr("%1 was installed with mise or asdf, and Search can’t start it that way. Installed with its maker’s installer or as a package, it can be asked.",
                "%1: a program's name").arg(service.agent),
            "signed-out": qsTr("%1 is signed out. The row appears in Search once you sign in to it.", "%1: a program's name").arg(service.agent),
            old: qsTr("This version of %1 can’t be limited to a question, so Search doesn’t use it.", "%1: a program's name").arg(service.agent),
            elsewhere: qsTr("%1 is set up to send elsewhere than to %2, so Search doesn’t use it.", "%1: a program's name; %2: a company's").arg(service.agent).arg(service.to),
            error: qsTr("%1 doesn’t say how it is, so Search doesn’t use it.", "%1: a program's name").arg(service.agent)
        };
        // Codex says how it is signed in, and not as whom.
        if (now.state === "ready" && service.id === "codex" && now.account !== "")
            return now.account === "API" ? qsTr("Signed in with an API key") : qsTr("Signed in with %1", "%1: a service's name, for example ChatGPT").arg(now.account);
        return words[now.state] ?? "";
    }

    function askAgain(): void {
        if (root.backend === null || !root.askOn)
            return;
        root.asks++;
        root.backend.askShellForModels("jose.models");
    }

    // Asked once when the pane is shown, then each time the switch is turned on.
    property bool shown: false
    Component.onCompleted: {
        root.shown = true;
        root.findModels();
        root.findServices();
        root.findVoice();
    }
    onServicesOnChanged: {
        if (root.shown)
            root.findServices();
    }
    onAskOnChanged: {
        if (root.shown)
            root.findModels();
    }

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag !== "jose.models" && tag !== "jose.services")
                return;
            let answer = null;
            try {
                answer = ok ? JSON.parse(output) : null;
            } catch (e) {}
            if (tag === "jose.services") {
                const told = {};
                for (const s of root.services) {
                    const one = Array.isArray(answer) ? answer.find(a => a?.id === s.id) : undefined;
                    if (one)
                        told[s.id] = {on: one.on === true, state: String(one.state ?? ""), account: String(one.account ?? "")};
                }
                root.told = told;
                // It is still looking, or has not read the switch yet.
                if (Object.keys(told).some(id => told[id].state === "looking" || told[id].on !== root.serviceOn(id)) && root.serviceAsks < Tokens.settingsModelRetryMax)
                    serviceTimer.restart();
                return;
            }
            // Still looking: what it found before stays on the page.
            if (answer?.state === "looking" && root.found.state !== "" && root.asks < Tokens.settingsModelRetryMax) {
                askTimer.restart();
                return;
            }
            const models = Array.isArray(answer?.models) ? answer.models.filter(m => typeof m?.name === "string" && m.name !== "" && m.size > 0) : [];
            root.installed = typeof root.backend.hasCommand === "function" && root.backend.hasCommand("ollama");
            root.found = {state: String(answer?.state ?? ""), models: models, sayWith: String(answer?.sayWith ?? ""), other: answer?.other === true, by: String(answer?.by ?? "")};
            // It is still looking, or has not read the switch yet.
            if ((root.found.state === "looking" || root.found.state === "off") && root.asks < Tokens.settingsModelRetryMax)
                askTimer.restart();
        }
    }

    Timer {
        id: askTimer
        interval: Tokens.settingsModelRetryMs
        onTriggered: root.askAgain()
    }

    // Nothing to show: looked for again, while the person is here, until there is.
    Timer {
        interval: root.watchMs
        repeat: true
        running: root.missing !== "" && root.visible && Application.state === Qt.ApplicationActive
        onTriggered: root.findModels()
    }

    // Never shown: the line goes to the clipboard through it.
    TextEdit {
        id: carrier
        visible: false
        textFormat: TextEdit.PlainText
        Accessible.ignored: true
    }

    function copyLine(line: string): void {
        carrier.text = line;
        carrier.selectAll();
        carrier.copy();
        carrier.text = "";
    }

    function copyRemedy(): void {
        root.copyLine(root.remedy);
        root.copied = true;
    }

    // The answers read aloud (ADR-0123 D-10, docs/specs/jose.md section 8): `spd-say` of speech-dispatcher, and a voice for it.
    readonly property bool aloudOn: root.store.value("jose.readAloud") === true
    readonly property string voiceLine: "grassland install speech-dispatcher espeak-ng"
    property bool voice: false
    property bool voiceCopied: false

    function findVoice(): void {
        root.voice = typeof root.backend?.hasCommand === "function" && root.backend.hasCommand("spd-say");
    }

    Timer {
        interval: root.watchMs
        repeat: true
        running: root.voiceCopied && !root.voice && root.visible && Application.state === Qt.ApplicationActive
        onTriggered: root.findVoice()
    }

    Timer {
        id: serviceTimer
        interval: Tokens.settingsModelRetryMs
        onTriggered: root.askServicesAgain()
    }

    title: qsTr("José", "the name of the system's AI")
    headingMark: Component {
        JosePortrait {
            objectName: "josePagePortrait"
            size: Tokens.josePortraitLargeSize
        }
    }
    headingDetail: qsTr("The assistant of this computer. Ask her a question, or say what to do: from her face in the menu bar, with her keyboard shortcut, or from Search.")

    // One of the person's own affairs that José may look through.
    component ThingsRow: SettingsRow {
        id: things

        property string key: ""

        Toggle {
            accessibleName: things.title
            checked: root.store.value(things.key) === true
            onToggled: c => root.store.set(things.key, c)
        }
    }

    SettingsGroup {
        caption: qsTr("With a Model of This Computer")
        captionDetail: qsTr("José answers with a model that Ollama runs. That model gets what you type, what was said before in the same conversation, and what you ask about: a selected text, a file, what Search shows you, or your own things if you allow it below. When you ask for something to be done, it also gets the list of what José can do, and the names in the menus of the app in front when that list is not enough. All of it stays on this computer, unless a program of yours takes it to another one: Search and José’s panel say where it goes.")

        SettingsRow {
            title: qsTr("Ask José from Search")

            Toggle {
                accessibleName: qsTr("Ask José from Search")
                checked: root.askOn
                onToggled: c => root.store.set("search.localModel.enabled", c)
            }
        }

        SettingsRow {
            visible: root.askOn && root.model !== null
            title: qsTr("Model")
            // Ollama loads the whole model to answer, and keeps it a few minutes.
            subtitle: root.model === null ? "" : (root.found.by === "?" ? qsTr("Your questions go through a program that can’t be named, and that may send them to another computer.") + " " : root.found.by !== "" ? qsTr("Your questions go through %1, a program that may send them to another computer.", "%1: a program's name").arg(root.found.by) + " " : "")
                + qsTr("Takes at least %1 of memory while it answers and for a few minutes after.").arg(Qt.locale().formattedDataSize(root.model.size, 1, Locale.DataSizeSIFormat))

            ComboBox {
                inline: true
                accessibleName: qsTr("Model")
                model: root.found.models.map(m => ({id: m.name, text: m.name}))
                value: root.model?.name ?? ""
                onPicked: id => root.store.set("search.localModel.model", id)
            }
        }

        // Say (ADR-0094 D-10): with a model that passed its measure (docs/specs/say.md section 3), or with a service that is on (Q-187).
        SettingsRow {
            visible: root.askOn && root.model !== null && root.found.sayWith !== "" || root.servicesOn !== ""
            title: qsTr("Say what you want done")
            subtitle: root.askOn && root.model?.say === true || root.servicesOn !== "" ? qsTr("Write it in Search, for example “dark mode and Files on the left”. You see the actions first, and nothing runs before you choose Run. They can be the wrong ones: read them.")
                : qsTr("Not with this model: it did not pass the test for this, or was not tested. %1 passed.", "%1: a model's name").arg(root.found.sayWith)
        }

        SettingsRow {
            visible: root.missing !== ""
            title: qsTr("No model found")
            subtitle: (({
                    program: qsTr("Ollama, a free program that runs models on this computer, isn’t installed. To install it, paste this line in a terminal: %1"),
                    running: qsTr("Ollama isn’t running. To start it, now and with the computer, paste this line in a terminal: %1"),
                    model: qsTr("Ollama has no model that runs on this computer. To get one, of a few gigabytes, paste this line in a terminal: %1"),
                    other: qsTr("Another account of this computer, or a container, runs Ollama. Search asks only one that you run, or the system’s.")
                })[root.missing] ?? "").replace("%1", root.remedy) + (root.found.omarchy === true ? " " + qsTr("The local models of Omarchy are running, but José can’t use them yet.") : "")

            Button {
                visible: root.remedy !== ""
                push: true
                text: root.copied ? qsTr("Copied") : qsTr("Copy")
                Accessible.name: root.copied ? qsTr("Copied the line for the terminal") : qsTr("Copy the line for the terminal")
                onClicked: root.copyRemedy()
            }
        }
    }

    // Her search through the person's own affairs (ADR-0123 D-11; docs/specs/jose.md section 9): a model of this computer alone.
    SettingsGroup {
        visible: root.askOn
        caption: qsTr("What José May Look Through")

        ThingsRow {
            place: "affairs"
            key: "jose.looksIn.memos"
            title: qsTr("Look Through My Memos")
            subtitle: qsTr("José reads them when you press Look Through My Things in her panel, and only then. What she finds goes to a model of this computer, never to a service on the internet.")
        }

        ThingsRow {
            key: "jose.looksIn.messages"
            title: qsTr("Look Through My Messages")
            subtitle: qsTr("Those of a phone whose messages you allowed in Connect: the end of the latest conversations.")
        }

        ThingsRow {
            key: "jose.looksIn.notifications"
            title: qsTr("Look Through My Notifications")
            subtitle: qsTr("Those that are still in the Feed. An app that never shows its text there is left out.")
        }
    }

    // The services on the internet (ADR-0094 D-2, docs/specs/ask-services.md): for each, its switch, then its account.
    SettingsGroup {
        visible: root.services.some(s => root.serviceShown(s.id))
        caption: qsTr("José With a Service on the Internet", "above the services, such as Claude, that can answer in the place of a model of this computer")
        captionDetail: qsTr("Nothing goes to a service before you choose it: by its row in Search, or by its name in José’s panel, where Return then sends what you type until you choose another. With your question go the earlier ones that went to it in the same conversation, with their answers; the text or the passages of a file you ask about, once José has shown them to you whole; and, when you ask for something to be done, the list of what José can do. José never goes from this computer to a service by herself.")

        Repeater {
            model: [].concat(...root.services.map(s => [{service: s, account: false}, {service: s, account: true}]))

            delegate: SettingsRow {
                id: serviceRow

                required property var modelData
                readonly property var service: modelData.service
                readonly property bool on: root.serviceOn(service.id)
                // Search can't start it as it is installed: the row says why, and what to do, instead of offering a switch that would do nothing.
                readonly property bool unusable: !on && root.told[service.id]?.state === "shim"

                visible: modelData.account ? on && subtitle !== "" : root.serviceShown(service.id)
                title: modelData.account ? qsTr("%1 account", "%1: a service's name, for example Claude").arg(service.name) : service.name
                subtitle: modelData.account || unusable ? root.serviceWords(service) : service.says

                Toggle {
                    visible: !serviceRow.modelData.account && !serviceRow.unusable
                    accessibleName: qsTr("Ask %1 from Search", "%1: a service's name, for example Claude").arg(serviceRow.service.name)
                    checked: serviceRow.on
                    onToggled: c => root.store.set("search.askServices." + serviceRow.service.id, c)
                }
            }
        }
    }

    SettingsGroup {
        SettingsRow {
            place: "aloud"
            visible: root.askOn || root.servicesOn !== ""
            title: qsTr("Read Answers Aloud")
            subtitle: !root.voice ? qsTr("This needs a voice, and none is installed. To install one, paste this line in a terminal: %1").arg(root.voiceLine)
                : root.store.value("accessibility.screenReader") === true ? qsTr("Not while the screen reader is on: it reads them already.")
                : qsTr("José reads each answer once it is whole, with a voice of this computer. Escape stops her.")

            Button {
                visible: !root.voice
                push: true
                text: root.voiceCopied ? qsTr("Copied") : qsTr("Copy")
                Accessible.name: root.voiceCopied ? qsTr("Copied the line for the terminal") : qsTr("Copy the line for the terminal")
                onClicked: {
                    root.copyLine(root.voiceLine);
                    root.voiceCopied = true;
                }
            }

            Toggle {
                visible: root.voice || root.aloudOn
                accessibleName: qsTr("Read Answers Aloud")
                checked: root.aloudOn
                onToggled: c => root.store.set("jose.readAloud", c)
            }
        }

        SettingsRow {
            title: qsTr("Show in Menu Bar")

            Toggle {
                accessibleName: qsTr("Show José in the menu bar")
                checked: root.store.value("menubar.showJose") === true
                onToggled: c => root.store.set("menubar.showJose", c)
            }
        }
    }

    // The dedication (Q-191).
    Text {
        objectName: "joseDedication"
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCalloutLineHeight
        text: qsTr("José bears the name of a mother.\nHer face is drawn in her memory.")
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCalloutSize
    }

    ActiveAgain {
        onReturned: {
            root.findModels();
            root.findServices();
        }
    }
}
