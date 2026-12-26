pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Settings > Search (docs/audits/settings-parity-2026-10-26.md § Search): the header
// card, Search History with Delete Search History… (historyDeleteRequested: Main asks first, then writes
// search.historyResetAt), Search Results: the kinds of results Search shows, each with its switch (search.show*), and the
// clipboard history (ADR-0034 step 3, docs/specs/clipboard.md CB-13): Results from Clipboard, how long the history is
// available, Keep clipboard history after logging out, and Clear Clipboard History… (clipboardClearRequested: Main asks, then
// writes search.clipboard.clearedAt, and pinnedClearedAt too when the pinned items go). Ask (ADR-0094 slice 1.3): its switch and the
// model a question goes to, among those the shell finds on this computer. The shell follows the keys live
// (shell/search/Search.qml, shell/services/Clipboard.qml).
SettingsPage {
    id: root

    required property var store
    // Asks the shell for the models (backend.h askShellForModels); null in a test that does not need them.
    property var backend: null

    // The models Search can ask: {state, models: [{name, size, say}], sayWith} as the shell says it (LocalModel.qml `summary`); state "" while
    // it has not answered, or when no shell can be asked.
    property var found: ({state: "", models: [], sayWith: ""})
    readonly property bool askOn: root.store.value("search.localModel.enabled") === true
    // The one a question goes to, chosen as the shell does: the setting while it is installed, else the first.
    readonly property var model: root.found.models.find(m => m.name === root.store.value("search.localModel.model")) ?? root.found.models[0] ?? null
    property int asks: 0

    function findModels(): void {
        root.asks = 0;
        root.askAgain();
    }

    function askAgain(): void {
        if (root.backend === null || !root.askOn)
            return;
        root.asks++;
        root.backend.askShellForModels("search.models");
    }

    // Asked once when the pane is shown, then each time the switch is turned on.
    property bool shown: false
    Component.onCompleted: {
        root.shown = true;
        root.findModels();
    }
    onAskOnChanged: {
        if (root.shown)
            root.findModels();
    }

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag !== "search.models")
                return;
            let answer = null;
            try {
                answer = ok ? JSON.parse(output) : null;
            } catch (e) {}
            const models = Array.isArray(answer?.models) ? answer.models.filter(m => typeof m?.name === "string" && m.name !== "" && m.size > 0) : [];
            root.found = {state: String(answer?.state ?? ""), models: models, sayWith: String(answer?.sayWith ?? "")};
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

    readonly property bool clipboardOn: root.store.value("search.clipboard.enabled") === true

    signal historyDeleteRequested
    signal clipboardClearRequested

    // Clear Clipboard History… once confirmed (Main's sheet): one write; the shell deletes the items not pinned, and with
    // alsoPinned the pinned ones too.
    function clearClipboard(alsoPinned: bool): void {
        const now = Date.now();
        const entries = {
            "search.clipboard.clearedAt": now
        };
        if (alsoPinned)
            entries["search.clipboard.pinnedClearedAt"] = now;
        root.store.setMany(entries);
    }

    title: qsTr("Search")
    // What the pane holds, under its heading (the one pane header form; UI audit of 2026-12-09, 5.10).
    headingDetail: qsTr("Search finds apps, documents, settings and answers on this computer, and runs system commands. What you type never leaves this computer.")

    // One kind of result: its symbol, its name and its switch (a row of the one anatomy, SettingsRow).
    component ResultRow: SettingsRow {
        id: result

        property string key: ""

        Toggle {
            accessibleName: qsTr("Show %1 in Search").arg(result.title)
            checked: root.store.value(result.key) === true
            onToggled: c => root.store.set(result.key, c)
        }
    }

    SettingsGroup {
        SettingsRow {
            title: qsTr("Search History")
            Button {
                push: true
                text: qsTr("Delete Search History…")
                onClicked: root.historyDeleteRequested()
            }
        }
    }

    SettingsGroup {
        caption: qsTr("Search Results")
        captionDetail: qsTr("Allows these results to appear in Search.")

        ResultRow {
            key: "search.showApps"
            title: qsTr("Applications")
            symbol: "apps"
        }

        ResultRow {
            key: "search.showCalculator"
            title: qsTr("Calculator")
            symbol: "calculator"
        }

        ResultRow {
            key: "search.showConversions"
            title: qsTr("Conversions")
            symbol: "convert"
        }

        ResultRow {
            key: "search.showDocuments"
            title: qsTr("Documents")
            symbol: "document"
        }

        ResultRow {
            key: "search.showRecents"
            title: qsTr("Recent Documents")
            symbol: "clock"
        }

        ResultRow {
            key: "search.showSettings"
            title: qsTr("Settings")
            symbol: "gear"
        }

        ResultRow {
            key: "search.showCommands"
            title: qsTr("System Commands")
            symbol: "power"
        }
    }

    SettingsGroup {
        caption: qsTr("Ask", "the results' group whose row asks a model")
        captionDetail: qsTr("When you choose it, Search puts what you typed, or what it shows you, to a model that runs on this computer with Ollama. Nothing else is sent, and it stays on this computer.")

        SettingsRow {
            title: qsTr("Ask a model from Search")

            Toggle {
                accessibleName: qsTr("Ask a model from Search")
                checked: root.askOn
                onToggled: c => root.store.set("search.localModel.enabled", c)
            }
        }

        SettingsRow {
            visible: root.askOn && root.model !== null
            title: qsTr("Model")
            // Ollama loads the whole model to answer, and keeps it a few minutes.
            subtitle: root.model === null ? "" : qsTr("Takes at least %1 of memory while it answers and for a few minutes after.").arg(Qt.locale().formattedDataSize(root.model.size, 1, Locale.DataSizeSIFormat))

            ComboBox {
                inline: true
                accessibleName: qsTr("Model")
                model: root.found.models.map(m => ({id: m.name, text: m.name}))
                value: root.model?.name ?? ""
                onPicked: id => root.store.set("search.localModel.model", id)
            }
        }

        // Say (ADR-0094 D-10): only with a model that passed its measure (docs/specs/say.md section 3).
        SettingsRow {
            visible: root.askOn && root.model !== null && root.found.sayWith !== ""
            title: qsTr("Say what you want done")
            subtitle: root.model?.say === true ? qsTr("Write it in Search, for example “dark mode and Files on the left”. You see the actions first, and nothing runs before you choose Run.")
                : qsTr("Not with this model: it did not pass the test for this, or was not tested. %1 passed.", "%1: a model's name").arg(root.found.sayWith)
        }

        SettingsRow {
            visible: root.askOn && root.model === null && (root.found.state === "absent" || root.found.state === "present")
            title: qsTr("No model found")
            subtitle: root.found.state === "present" ? qsTr("Ollama has no model that runs on this computer. The row appears in Search once it has one.") : qsTr("Ollama isn’t running on this computer. The row appears in Search once it is.")
        }
    }

    ActiveAgain {
        onReturned: root.findModels()
    }

    // The clipboard group comes last (W-39), under its own caption since Ask came before it: the switch "Results from Clipboard"
    // and a history of 30 minutes, 8 hours or 7 days (M-9). The pinned items stay while the history is off, so Clear stays
    // available.
    SettingsGroup {
        caption: qsTr("Clipboard")

        SettingsRow {
            title: qsTr("Results from Clipboard")
            subtitle: qsTr("Allows Search to find and show items you copied. Personal and sensitive information may appear in the results. Turning it off deletes the items you did not pin.")

            Toggle {
                accessibleName: qsTr("Results from Clipboard")
                checked: root.clipboardOn
                onToggled: c => root.store.set("search.clipboard.enabled", c)
            }
        }

        SettingsRow {
            title: qsTr("Clipboard history is available in Search for")

            ComboBox {
                inline: true
                enabled: root.clipboardOn
                accessibleName: qsTr("Clipboard history is available in Search for")
                model: [{id: "30m", text: qsTr("30 minutes")}, {id: "8h", text: qsTr("8 hours")}, {id: "7d", text: qsTr("7 days")}]
                value: String(root.store.value("search.clipboard.retention"))
                onPicked: id => root.store.set("search.clipboard.retention", id)
            }
        }

        SettingsRow {
            title: qsTr("Keep clipboard history after logging out")
            subtitle: qsTr("The items you did not pin are kept on this computer, readable only by you, until they are no longer available.")

            Toggle {
                enabled: root.clipboardOn
                accessibleName: qsTr("Keep clipboard history after logging out")
                checked: root.store.value("search.clipboard.keepOnDisk") === true
                onToggled: c => root.store.set("search.clipboard.keepOnDisk", c)
            }
        }

        SettingsRow {
            title: qsTr("Clipboard History")

            Button {
                push: true
                text: qsTr("Clear Clipboard History…")
                onClicked: root.clipboardClearRequested()
            }
        }
    }
}
