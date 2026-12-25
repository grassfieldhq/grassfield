pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Keyboard.js" as Keyboard

// Keyboard (docs/audits/settings-parity-2026-10-26.md § Keyboard): Key repeat rate and Delay until
// repeat side by side; how menus show shortcuts (keyboard.shortcutStyle) and Keyboard Shortcuts… (every shortcut with its keys,
// which the person can change: ShortcutTable, R-6.14.11); Modifier Keys; Text Input > Input Sources with Edit…; Accents, which says
// where the Compose key is (R-6.14.12). The repeat, the layouts and the modifier keys go to the Grassfield-owned keyboard.lua next to grassfield.json (Keyboard.js), which holds only what
// was chosen here: the session's values (Omarchy's 40 and 250, the layout of /etc/vconsole.conf) are shown until then. The shell has
// Hyprland read its configuration again when the file changes (ADR-0031 amendment), so a choice applies at once; the user's own
// input.lua still wins.
SettingsPage {
    id: root

    required property var backend
    required property var store

    // Main.qml opens the sheets; the Input Sources sheet hands its changes back (setSources). setupRequested: Dictation's
    // Omarchy commands in its terminal (TerminalSetupSheet, ADR-0045 OC-5).
    signal shortcutsRequested
    signal sourcesRequested(var sources, var layouts, string nextKeys)
    signal setupRequested(string id)

    title: qsTr("Keyboard")

    // Omarchy's voxtype is installed (looked for on PATH, nothing runs), again whenever Settings is active again.
    property bool voxtype: root.backend.hasCommand("voxtype")


    readonly property string path: root.backend.configFile.replace(/[^/]*$/, "keyboard.lua")
    property var choices: ({})
    property string writeError: ""

    ShortcutTable {
        id: shortcutTable
        backend: root.backend
        Component.onCompleted: shortcutTable.reload()
    }

    readonly property var layouts: Keyboard.parseLayouts(root.backend.readText("/usr/share/X11/xkb/rules/base.lst").text)
    readonly property var sources: root.choices.sources ?? Keyboard.sessionSources(root.backend.readText("/etc/vconsole.conf").text)
    // The xkb options Hyprland runs with, null until it has answered: the person's and Omarchy's, with the choices made here added
    // (config/hypr/grassfield/input.lua). An option of theirs that already gives a key a role wins, and its row says so.
    property var options: null
    // The modifier choices those options were made with: a new choice reaches them a little later (changeModifier), and until then what
    // the last one added is still in them.
    property var applied: ({})
    readonly property var modifiers: Keyboard.modifierOptions(Keyboard.withoutChoices(root.options ?? "", root.applied.caps, root.applied.superKey), root.choices.caps, root.choices.superKey)

    readonly property int rateIndex: Keyboard.nearestIndex(Keyboard.RATES, root.choices.rate ?? Keyboard.SESSION_RATE)
    readonly property int delayIndex: Keyboard.nearestIndex(Keyboard.DELAYS, root.choices.delay ?? Keyboard.SESSION_DELAY)

    function reload(): void {
        const file = root.backend.readText(root.path);
        root.choices = file.ok ? Keyboard.parse(file.text) : {};
        root.applied = root.choices;
    }

    function change(key: string, value: var): void {
        const next = Object.assign({}, root.choices);
        next[key] = value;
        const failure = root.backend.writeText(root.path, Keyboard.serialize(next));
        root.writeError = failure;
        if (failure === "")
            root.choices = next;
    }

    readonly property list<string> composeKeys: Keyboard.composeKeys(root.options ?? "")

    function composeName(key: string): string {
        const names = {
            "ralt": qsTr("Right Alt"), "lwin": qsTr("Left Super"), "rwin": qsTr("Right Super"), "menu": qsTr("Menu"),
            "lctrl": qsTr("Left Ctrl"), "rctrl": qsTr("Right Ctrl"), "caps": qsTr("Caps Lock"), "shift-caps": qsTr("Shift+Caps Lock"),
            "102": "<>", "paus": qsTr("Pause"), "ins": qsTr("Insert"), "prsc": qsTr("Print Screen"), "sclk": qsTr("Scroll Lock")
        };
        const name = names[key.replace(/-altgr$/, "")];
        return key.endsWith("-altgr") ? qsTr("AltGr+%1").arg(name) : name;
    }

    // The two choices reach Hyprland when the shell has it read its configuration again: its options are asked for until they have
    // changed, a few times at most (without the shell, nothing reads them).
    function changeModifier(key: string, value: string): void {
        root.change(key, value !== "" ? value : undefined);
        reloaded.left = 8;
        reloaded.restart();
    }

    function optionsRead(now: var): void {
        const waiting = reloaded.left > 0 && now !== null && now === root.options && now !== root.modifiers.options;
        if (!waiting) {
            reloaded.left = 0;
            root.applied = root.choices;
            root.options = now;
        } else if (--reloaded.left > 0) {
            reloaded.restart();
        }
    }

    function askOptions(): void {
        root.backend.readOnlyQuery(Keyboard.OPTIONS_QUERY, "keyboard.options");
    }

    Timer {
        id: reloaded
        property int left: 0
        interval: Tokens.settingsInputReloadMs * 3
        onTriggered: root.askOptions()
    }

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "keyboard.options")
                root.optionsRead(ok ? Keyboard.parseOptions(output) : null);
        }
    }

    // InputSourcesSheet's answer: the new list, the first is the one in use at login.
    function setSources(list: var): void {
        root.change("sources", list.slice(0, Keyboard.MAX_LAYOUTS));
    }

    Component.onCompleted: {
        root.reload();
        root.askOptions();
    }

    SettingsGroup {
        footnote: root.writeError !== "" ? qsTr("The change could not be saved: %1.").arg(root.writeError.replace(/[.\s]+$/, "")) : ""

        // Two slider rows of the one anatomy (SettingsRow.wide), their labels under the stops they name: the rate's Off under the
        // first stop and Slow under the second, its Fast at the end; the delay's Long and Short at its ends.
        Repeater {
            model: [
                {title: qsTr("Key repeat rate"), stops: Keyboard.RATES.length, index: root.rateIndex, key: "rate",
                    labels: [{text: qsTr("Off"), at: 0}, {text: qsTr("Slow"), at: 1 / (Keyboard.RATES.length - 1)}, {text: qsTr("Fast"), at: 1}]},
                {title: qsTr("Delay until repeat"), stops: Keyboard.DELAYS.length, index: root.delayIndex, key: "delay",
                    labels: [{text: qsTr("Long"), at: 0}, {text: qsTr("Short"), at: 1}]}
            ]

            delegate: SettingsRow {
                id: repeatRow

                required property var modelData

                title: repeatRow.modelData.title
                wide: true

                LabelledSlider {
                    width: parent.width
                    title: repeatRow.modelData.title
                    labels: repeatRow.modelData.labels
                    slider.from: 0
                    slider.to: repeatRow.modelData.stops - 1
                    slider.stops: repeatRow.modelData.stops
                    slider.value: repeatRow.modelData.index
                    onMoved: v => root.change(repeatRow.modelData.key, (repeatRow.modelData.key === "rate" ? Keyboard.RATES : Keyboard.DELAYS)[Math.round(v)])
                }
            }
        }
    }

    SettingsGroup {
        SettingsRow {
            title: qsTr("Shortcuts in menus")
            subtitle: qsTr("Automatic shows the symbols (⌘ for Super) when the computer or its keyboard has them on its keys, and the key names otherwise.")

            ComboBox {
                inline: true
                accessibleName: qsTr("Shortcuts in menus")
                model: [{id: "automatic", text: qsTr("Automatic")}, {id: "mac", text: qsTr("Symbols")}, {id: "pc", text: qsTr("Key Names")}]
                value: root.store.value("keyboard.shortcutStyle")
                onPicked: id => root.store.set("keyboard.shortcutStyle", id)
            }
        }

        SettingsRow {

            Button {
                push: true
                text: qsTr("Keyboard Shortcuts…")
                onClicked: root.shortcutsRequested()
            }
        }
    }

    // Modifier Keys (R-6.14.11, ADR-0079 section 6): what xkb can change, from a fixed list. Nothing here reads a key.
    SettingsGroup {
        id: modifierGroup

        // The options of the person's own that already have a key, whose control is disabled.
        readonly property list<string> takenBy: [root.modifiers.capsBy, root.modifiers.superBy].filter((o, i, all) => o !== "" && all.indexOf(o) === i)

        caption: qsTr("Modifier Keys")
        footnote: modifierGroup.takenBy.length > 0 ? qsTr("What is dimmed is already set by your Hyprland configuration: %1.").arg(modifierGroup.takenBy.join(", ")) : ""

        SettingsRow {
            title: qsTr("Caps Lock key")

            ComboBox {
                inline: true
                accessibleName: qsTr("Caps Lock key")
                enabled: root.modifiers.capsBy === ""
                model: [{id: "", text: qsTr("No Change")}, {id: "swap_ctrl", text: qsTr("Swap with Left Ctrl")}, {id: "ctrl", text: qsTr("Ctrl")}, {id: "escape", text: qsTr("Esc")}]
                value: root.modifiers.capsBy === "" ? (root.choices.caps ?? "") : ""
                onPicked: id => root.changeModifier("caps", id)
            }
        }

        SettingsRow {
            title: qsTr("Swap Alt and Super")
            subtitle: qsTr("The left Alt and Super keys change places.")

            Toggle {
                accessibleName: qsTr("Swap Alt and Super")
                enabled: root.modifiers.superBy === ""
                checked: root.modifiers.superBy === "" && root.choices.superKey === "swap_alt"
                onToggled: c => root.changeModifier("superKey", c ? "swap_alt" : "")
            }
        }
    }

    SettingsGroup {
        caption: qsTr("Text Input")

        SettingsRow {
            title: qsTr("Input Sources")

            ElidedText {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, Tokens.settingsGroupLabelWidth)
                text: root.sources.map(s => Keyboard.sourceName(s, root.layouts.names)).join(", ")
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }

            Button {
                push: true
                text: qsTr("Edit…")
                onClicked: root.sourcesRequested(root.sources, root.layouts, shortcutTable.texts("next_input_source").join(", "))
            }
        }

        SettingsRow {
            title: qsTr("Show Input menu in menu bar")
            subtitle: root.sources.length < 2 ? qsTr("The menu appears once there are two input sources.") : ""

            Toggle {
                accessibleName: qsTr("Show Input menu in menu bar")
                checked: root.store.value("keyboard.showInputMenu")
                onToggled: c => root.store.set("keyboard.showInputMenu", c)
            }
        }
    }

    // Accents (R-6.14.12): the Compose key the session has, which xkb and every app know already, and what it types. Not shown while
    // Hyprland has not said which one.
    SettingsGroup {
        visible: root.options !== null
        caption: qsTr("Accents")
        captionDetail: root.composeKeys.length > 0 ? qsTr("To type an accented letter or a symbol, press the Compose key and release it, then type the characters one after the other.") : ""

        SettingsRow {
            title: qsTr("Compose key")
            valueText: root.composeKeys.length > 0 ? root.composeKeys.map(root.composeName).join(", ") : qsTr("None")
            subtitle: root.composeKeys.length > 0 ? "" : qsTr("Your Hyprland configuration sets no Compose key.")
        }

        SettingsRow {
            visible: root.composeKeys.length > 0
            title: qsTr("Examples")
            wide: true

            Grid {
                id: examples
                columns: 2
                width: parent.width

                Repeater {
                    model: Keyboard.COMPOSE_EXAMPLES

                    delegate: Item {
                        id: example

                        required property var modelData

                        width: examples.width / examples.columns
                        height: Tokens.typographyBodyLineHeight
                        Accessible.role: Accessible.StaticText
                        Accessible.name: example.modelData.result + ": " + example.modelData.keys.join(" ")

                        Text {
                            textFormat: Text.PlainText
                            text: example.modelData.result
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                        }

                        Text {
                            textFormat: Text.PlainText
                            x: Tokens.spacingXl
                            text: example.modelData.keys.join(" ")
                            color: Appearance.windowSecondary
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                        }
                    }
                }
            }
        }
    }

    // Dictation (ADR-0045 OC-5), under Text Input: the switch, the shortcut (Ctrl-Super-X, Omarchy's, or the
    // person's own, which bindings.lua binds where voxtype is installed), the speech model and the removal. Recognition is local (Omarchy's
    // voxtype, a Whisper model): nothing leaves the computer. Without voxtype, Set Up… opens Omarchy's installer in its
    // terminal behind a sheet that says why (Main.qml: TerminalSetupSheet); voxtype is looked for again when Settings is active.
    SettingsGroup {
        caption: qsTr("Dictation")
        captionDetail: qsTr("Use dictation wherever you can type text. To start and stop dictating, use the shortcut. Speech is recognised on this computer.")

        SettingsRow {
            title: qsTr("Dictation")
            subtitle: root.voxtype ? "" : qsTr("Dictation needs Voxtype, which Omarchy installs with its speech model.")

            Row {
                spacing: Tokens.settingsAccessoryGap

                Button {
                    visible: !root.voxtype
                    anchors.verticalCenter: parent.verticalCenter
                    push: true
                    text: qsTr("Set Up…")
                    Accessible.name: qsTr("Set up dictation")
                    onClicked: root.setupRequested("dictation-setup")
                }

                Toggle {
                    anchors.verticalCenter: parent.verticalCenter
                    accessibleName: qsTr("Dictation")
                    enabled: root.voxtype
                    checked: root.voxtype && root.store.value("keyboard.dictation")
                    onToggled: c => root.store.set("keyboard.dictation", c)
                }
            }
        }

        SettingsRow {
            visible: root.voxtype
            title: qsTr("Shortcut")
            valueText: shortcutTable.texts("start_or_stop_dictation").join(", ")
        }

        SettingsRow {
            visible: root.voxtype
            title: qsTr("Speech model")

            Button {
                push: true
                text: qsTr("Speech Model…")
                onClicked: root.setupRequested("dictation-model")
            }
        }

        SettingsRow {
            visible: root.voxtype

            Button {
                push: true
                text: qsTr("Remove…")
                Accessible.name: qsTr("Remove dictation")
                onClicked: root.setupRequested("dictation-remove")
            }
        }
    }

    ActiveAgain {
        onReturned: {
            root.voxtype = root.backend.hasCommand("voxtype");
            root.askOptions();
        }
    }
}
