pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "InputOverride.js" as InputOverride
import "Keyboard.js" as Keyboard

// Keyboard (docs/audits/settings-parity-2026-10-26.md § Keyboard): Key repeat rate and Delay until
// repeat side by side; how menus show shortcuts (keyboard.shortcutStyle) and Keyboard Shortcuts… (the Grassfield shortcuts
// and the person's changes to them, in a sheet); Text Input > Input Sources with Edit…. The repeat and the layouts go to the Grassfield-owned
// keyboard.lua next to grassfield.json (Keyboard.js), which holds only what was chosen here: the session's values (Omarchy's
// 40 and 250, the layout of /etc/vconsole.conf) are shown until then. The shell has Hyprland read its configuration again when
// the file changes (ADR-0031 amendment), so a choice applies at once; the user's own input.lua still wins, and OverrideNote says so when it does.
SettingsPage {
    id: root

    required property var backend
    required property var store

    // Main.qml opens the sheets; the Input Sources sheet hands its changes back (setSources). setupRequested: Dictation's
    // Omarchy commands in its terminal (TerminalSetupSheet, ADR-0045 OC-5).
    // `binds`: the compositor's answer, "" for none; `signs`: what each key of the keyboard types (OwnShortcuts), null when not known.
    signal shortcutsRequested(string binds, var signs)
    signal sourcesRequested(var sources, var layouts)
    signal setupRequested(string id)

    title: qsTr("Keyboard")

    // Omarchy's voxtype is installed (looked for on PATH, nothing runs), again whenever Settings is active again.
    property bool voxtype: root.backend.hasCommand("voxtype")


    readonly property string path: root.backend.configFile.replace(/[^/]*$/, "keyboard.lua")
    property var choices: ({})
    property string writeError: ""

    // Keyboard Shortcuts…: the keys the session really has, as the compositor gives them (`hyprctl binds -j`), asked when the button is
    // pressed, so a choice made here is in them; with what each key of the first input source types (keysigns.lua, beside the session's own
    // files), so they are named as they are printed.
    function signs(): var {
        const layout = Bindings.layoutName(root.sources[0]);
        const file = root.backend.readText(root.backend.bindingsFile.replace(/bindings\.lua$/, "keysigns.lua"));
        return Bindings.signs(file.ok ? file.text : "", [layout])[layout] ?? null;
    }

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "keyboard.binds")
                root.shortcutsRequested(ok ? output : "", root.signs());
        }
    }

    readonly property var layouts: Keyboard.parseLayouts(root.backend.readText("/usr/share/X11/xkb/rules/base.lst").text,
        typeof root.backend.layoutNames === "function" ? root.backend.layoutNames() : {})
    readonly property var sources: root.choices.sources ?? Keyboard.sessionSources(root.backend.readText("/etc/vconsole.conf").text)
    readonly property int rateIndex: Keyboard.nearestIndex(Keyboard.RATES, root.choices.rate ?? Keyboard.SESSION_RATE)
    readonly property int delayIndex: Keyboard.nearestIndex(Keyboard.DELAYS, root.choices.delay ?? Keyboard.SESSION_DELAY)

    function reload(): void {
        const file = root.backend.readText(root.path);
        root.choices = file.ok ? Keyboard.parse(file.text) : {};
    }

    function change(key: string, value: var): void {
        const next = Object.assign({}, root.choices);
        next[key] = value;
        const failure = root.backend.writeText(root.path, Keyboard.serialize(next));
        root.writeError = failure;
        if (failure === "")
            root.choices = next;
    }

    // The last word to this page or to the person's input.lua. The values shown are written with it: a file that holds none of them would
    // give the page nothing to put first.
    function setWins(wins: bool): void {
        const next = Object.assign({}, root.choices, {wins: wins ? true : undefined});
        if (wins)
            Object.assign(next, {rate: root.choices.rate ?? Keyboard.SESSION_RATE, delay: root.choices.delay ?? Keyboard.SESSION_DELAY, sources: root.sources});
        const failure = root.backend.writeText(root.path, Keyboard.serialize(next));
        root.writeError = failure;
        if (failure === "")
            root.choices = next;
    }

    // InputSourcesSheet's answer: the new list, the first is the one in use at login.
    function setSources(list: var): void {
        root.change("sources", list.slice(0, Keyboard.MAX_LAYOUTS));
    }

    Component.onCompleted: root.reload()

    OverrideNote {
        backend: root.backend
        tag: "keyboard.options"
        wins: root.choices.wins === true
        shown: InputOverride.keyboard(root.choices.rate ?? Keyboard.SESSION_RATE, root.choices.delay ?? Keyboard.SESSION_DELAY, Keyboard.latinFirst(root.sources))
        onPicked: wins => root.setWins(wins)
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
            title: qsTr("Open Apps with the Super key")
            // With Sticky Keys, Super let go holds for the next key (input.lua, super_alone).
            subtitle: root.choices.stickyKeys === true ? qsTr("Not while Sticky Keys is on: Super then waits for the next key.") : qsTr("Press Super alone and let go.")

            Toggle {
                accessibleName: qsTr("Open Apps with the Super key")
                enabled: root.choices.stickyKeys !== true
                checked: root.choices.superAlone !== "off" && root.choices.stickyKeys !== true
                onToggled: c => root.change("superAlone", c ? undefined : "off")
            }
        }

        // Off by default: these keys take the place of Super's commands in the apps, which Ctrl keeps (bindings.lua, windows_keys).
        SettingsRow {
            title: qsTr("Shortcuts as on Windows")
            subtitle: qsTr("Super+L locks the screen, Super+D shows the desktop, Super+E opens Files, Super+V shows what you copied, and Super with an arrow places the window. In the apps, use Ctrl instead of Super.")

            Toggle {
                accessibleName: qsTr("Shortcuts as on Windows")
                checked: root.choices.windowsKeys === true
                onToggled: c => root.change("windowsKeys", c ? true : undefined)
            }
        }

        // Off by default: these keys move by word and open tabs and views in the apps (ADR-0078). bindings.lua reads the choice.
        SettingsRow {
            title: qsTr("Change Desktop with Ctrl")
            subtitle: root.choices.desktopKeys === "control"
                ? qsTr("Ctrl+Left, Ctrl+Right and Ctrl+1 to 9 change Desktop. In the apps, use Alt+Left and Alt+Right to move by word.")
                : qsTr("Off: Ctrl+Left and Ctrl+Right move by word in the apps. To change Desktop, use Super+Alt+Left and Super+Alt+Right.")

            Toggle {
                accessibleName: qsTr("Change Desktop with Ctrl")
                checked: root.choices.desktopKeys === "control"
                onToggled: c => root.change("desktopKeys", c ? "control" : undefined)
            }
        }

        SettingsRow {

            Button {
                push: true
                text: qsTr("Keyboard Shortcuts…")
                onClicked: root.backend.query(["hyprctl", "binds", "-j"], "keyboard.binds", 5000, true)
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
                onClicked: root.sourcesRequested(root.sources, root.layouts)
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

    // Dictation (ADR-0045 OC-5), under Text Input: the switch, the shortcut (Ctrl-Super-X, Omarchy's,
    // which bindings.lua binds where voxtype is installed), the speech model and the removal. Recognition is local (Omarchy's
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
            valueText: MenuShortcut.label(qsTr("Ctrl+Super+X"), Appearance.shortcutStyle)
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
        onReturned: root.voxtype = root.backend.hasCommand("voxtype")
    }
}
