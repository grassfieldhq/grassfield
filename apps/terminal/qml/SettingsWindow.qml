pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs
import Grassfield.Ui
import "Commands.js" as Commands

// The Terminal's settings (docs/specs/terminal.md TM26): one page, written to terminal.json as they are chosen and in force at once in
// every window. What has a long list of choices (fonts, themes, commands) is chosen in the Picker, by typing.
Window {
    id: root

    // Main.qml.
    required property var manager
    property string gfChromeRole: "terminal-settings"

    readonly property var backend: root.manager.backend
    readonly property var file: root.backend.settings
    readonly property var settings: root.file.values
    // The last change was not written: the control shows the file's value again.
    property bool failed: false
    // Where the file that could not be read went, once the settings started again without it.
    property string putAside: ""

    title: qsTr("Terminal Settings")
    width: Tokens.terminalSettingsWidth
    height: Tokens.terminalSettingsHeight
    minimumWidth: Tokens.terminalSettingsWidth
    maximumWidth: Tokens.terminalSettingsWidth
    minimumHeight: Tokens.terminalWindowMinHeight
    color: Appearance.colors.windowBackground
    Component.onCompleted: root.height = WindowActions.initialExtent(root.height, root.minimumHeight, Screen.desktopAvailableHeight, Tokens.placementReservedHeight)
    onClosing: root.manager.settingsClosed()

    function change(name: string, value: var): void {
        root.failed = !root.file.set(name, value);
        root.putAside = "";
    }

    // The keys of an action (src/keys.h); the others go where the keyboard is.
    function act(action: string): bool {
        const field = root.activeFocusItem as TextInput;
        if (field && Commands.inField(field, action))
            return true;
        if (action === "close-pane")
            root.close();
        else if (action === "new-window")
            root.manager.newWindow("");
        else if (action === "quit")
            root.manager.quit(root);
        else
            return action === "settings";
        return true;
    }

    function pick(what: string, rows: var, value: string, placeholder: string, noneText: string): void {
        picker.what = what;
        picker.rows = rows;
        picker.value = value;
        picker.placeholder = placeholder;
        picker.noneText = noneText;
        picker.focusBack = root.activeFocusItem;
        picker.open();
    }

    function pickTheme(name: string): void {
        root.pick(name, [{id: "", name: qsTr("Grassfield")}].concat(root.backend.themes().map(t => ({id: t.file, name: DisplayName.text(t.name)}))),
                  root.settings[name], qsTr("Type the name of a theme"), qsTr("No such theme"));
    }

    function themeName(file: string): string {
        if (file === "")
            return qsTr("Grassfield");
        const name = DisplayName.text(file.slice(file.lastIndexOf("/") + 1));
        return root.backend.isTheme(file) ? name : qsTr("%1 (missing)").arg(name);
    }

    Shortcut {
        sequences: ["Ctrl+W", "Esc"]
        enabled: root.backend.focusWindow === root && !picker.shown && !keysSheet.shown
        onActivated: root.close()
    }

    UnifiedToolbar {
        id: toolbar
        width: parent.width
        window: root
        style: "titlebar"
        title: root.title
        doubleClickAction: root.backend.appearance.titlebarDoubleClick
        canMinimize: root.backend.appearance.canMinimize
    }

    Flickable {
        id: page
        anchors {
            top: toolbar.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        contentHeight: content.implicitHeight + 2 * Tokens.spacingXl
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ScrollBar {
            windowCorner: true
        }

        FocusInView {
            view: page
            margin: Tokens.spacingXl
        }

        Column {
            id: content
            x: Tokens.spacingXl
            y: Tokens.spacingXl
            width: parent.width - 2 * x
            spacing: Tokens.spacingXl

            // The reason first: while there is one, no setting can be saved.
            Note {
                objectName: "problem"
                visible: text !== ""
                text: root.file.problem === "newer" ? qsTr("These settings belong to a newer version of Terminal. They are left as they are, and none can be changed here.")
                    : root.file.problem === "unreadable" ? qsTr("The settings file can’t be read: %1. It is left as it is, and no setting can be changed.").arg(DisplayName.text(root.backend.shownPath(root.file.path)))
                    : root.failed ? qsTr("This setting couldn’t be saved.")
                    : root.putAside !== "" ? qsTr("The original settings are back. The former file is kept: %1").arg(DisplayName.text(root.backend.shownPath(root.putAside))) : ""
            }
            Button {
                objectName: "startAgain"
                visible: root.file.problem === "unreadable"
                text: qsTr("Restore Original Settings")
                onClicked: {
                    root.putAside = root.file.startAgain();
                    root.failed = root.putAside === "";
                }
            }

            Group {
                title: qsTr("Text")

                Setting {
                    title: qsTr("Font")

                    Choice {
                        text: root.settings["text.family"] || qsTr("Grassfield’s")
                        Accessible.name: qsTr("Font: %1").arg(text)
                        onClicked: root.pick("text.family", [{id: "", name: qsTr("Grassfield’s"), note: Tokens.typographyMonoFamily}].concat(root.backend.fixedFamilies().map(f => ({id: f, name: f}))),
                                             root.settings["text.family"], qsTr("Type the name of a font"), qsTr("No such font"))
                    }
                }
                Setting {
                    title: qsTr("Size")

                    SpinBox {
                        from: root.file.range("text.size").minimum
                        to: root.file.range("text.size").maximum
                        value: root.settings["text.size"] || Tokens.terminalTextSize
                        accessibleName: qsTr("Size of the text")
                        onValueModified: root.change("text.size", value === Tokens.terminalTextSize ? 0 : value)
                    }
                }
                Setting {
                    title: qsTr("Height of a line")

                    SpinBox {
                        readonly property int own: Math.round(Tokens.terminalLineHeight * 100)

                        from: 100
                        to: 200
                        stepSize: 5
                        value: Math.round(root.settings["text.lineHeight"] * 100) || own
                        textFromValue: v => qsTr("%1%").arg(v)
                        valueFromText: text => parseInt(text) || own
                        accessibleName: qsTr("Height of a line")
                        onValueModified: root.change("text.lineHeight", value === own ? 0 : value / 100)
                    }
                }
                Switched {
                    title: qsTr("Ligatures")
                    detail: qsTr("Signs such as -> and != are drawn as one, when the font has them.")
                    name: "text.ligatures"
                }
            }

            Group {
                title: qsTr("Colours")

                Setting {
                    title: qsTr("In the light appearance")

                    Choice {
                        text: root.themeName(root.settings["colors.light"])
                        Accessible.name: qsTr("Theme in the light appearance: %1").arg(text)
                        onClicked: root.pickTheme("colors.light")
                    }
                }
                Setting {
                    title: qsTr("In the dark appearance")

                    Choice {
                        text: root.themeName(root.settings["colors.dark"])
                        Accessible.name: qsTr("Theme in the dark appearance: %1").arg(text)
                        onClicked: root.pickTheme("colors.dark")
                    }
                }
                // The sixteen colours in use now.
                Row {
                    spacing: Tokens.spacingXs

                    Repeater {
                        model: 16

                        Rectangle {
                            required property int index
                            width: Tokens.terminalSwatchSize
                            height: Tokens.terminalSwatchSize
                            radius: Tokens.radiusSmall
                            color: root.manager.colors.ansi[index] ?? "transparent"
                            border.width: Tokens.appsBorderWidth
                            border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                        }
                    }
                }
            }

            Group {
                title: qsTr("Cursor")

                Setting {
                    title: qsTr("Shape")

                    SegmentedControl {
                        model: [{id: "block", text: qsTr("Block")}, {id: "bar", text: qsTr("Bar")}, {id: "underline", text: qsTr("Underline")}]
                        value: root.settings["cursor.shape"]
                        accessibleName: qsTr("Shape of the cursor")
                        onPicked: id => root.change("cursor.shape", id)
                    }
                }
                Switched {
                    title: qsTr("Blinking")
                    detail: qsTr("It rests ten seconds after the last key, and never blinks under Reduce Motion.")
                    name: "cursor.blinks"
                }
            }

            Group {
                title: qsTr("History")

                Setting {
                    title: qsTr("Lines kept in a pane")

                    SpinBox {
                        from: root.file.range("history.lines").minimum
                        to: root.file.range("history.lines").maximum
                        stepSize: 1000
                        value: root.settings["history.lines"]
                        accessibleName: qsTr("Lines kept in a pane")
                        onValueModified: root.change("history.lines", value)
                    }
                }
                Switched {
                    title: qsTr("Bring back the text too")
                    detail: qsTr("When windows come back in a new session, so does their text. It is then kept in a file of your home folder.")
                    name: "history.bringBackText"
                }
            }

            Group {
                title: qsTr("Behaviour")

                Switched {
                    title: qsTr("Say when a long command ends")
                    detail: qsTr("A notification, for a command of more than ten seconds in a pane you are not looking at.")
                    name: "commands.notify"
                }
                Switched {
                    title: qsTr("Ask before closing a program that runs")
                    name: "close.asks"
                }
                Switched {
                    title: qsTr("Bell sound")
                    detail: qsTr("A tab that rings always shows it, with or without the sound.")
                    name: "bell.sound"
                }
                Switched {
                    title: qsTr("Programs may ask to read the clipboard")
                    detail: qsTr("Terminal asks you each time. While this is off, they get no answer.")
                    name: "clipboard.readAsks"
                }
            }

            Group {
                title: qsTr("Drop-down terminal")

                Setting {
                    title: qsTr("Height")
                    detail: qsTr("Part of the screen, the next time it is opened.")

                    SpinBox {
                        from: root.file.range("dropDown.height").minimum
                        to: root.file.range("dropDown.height").maximum
                        stepSize: 5
                        value: root.settings["dropDown.height"]
                        textFromValue: v => qsTr("%1%").arg(v)
                        valueFromText: text => parseInt(text) || root.settings["dropDown.height"]
                        accessibleName: qsTr("Height of the drop-down terminal")
                        onValueModified: root.change("dropDown.height", value)
                    }
                }
                Switched {
                    title: qsTr("Hide when another window is used")
                    name: "dropDown.hides"
                }
            }

            Group {
                title: qsTr("Shader")

                Setting {
                    title: root.settings["shader.file"] === "" ? qsTr("None") : DisplayName.text(root.settings["shader.file"].slice(root.settings["shader.file"].lastIndexOf("/") + 1))
                    detail: root.backend.shader.problem !== "" ? root.backend.shader.problem
                        : root.manager.shaderUrl !== "" && page.GraphicsInfo.api === GraphicsInfo.Software ? qsTr("Shaders need the graphics card, and Terminal draws without it here.")
                        : qsTr("A file that changes how the panes are drawn, in the form of shadertoy.com.")

                    Button {
                        push: true
                        visible: root.settings["shader.file"] !== ""
                        text: qsTr("Remove")
                        Accessible.name: qsTr("Remove the shader")
                        onClicked: root.change("shader.file", "")
                    }
                    Button {
                        push: true
                        text: qsTr("Choose…")
                        Accessible.name: qsTr("Choose a shader…")
                        onClicked: shaderDialog.open()
                    }
                }
            }

            Group {
                title: qsTr("Keys")

                Setting {
                    readonly property int others: Object.keys(root.settings.keys).length

                    title: qsTr("Keys of the commands")
                    detail: others === 0 ? qsTr("Every command can have other keys, or none.") : others === 1 ? qsTr("1 command has other keys.") : qsTr("%n commands have other keys.", "", others)

                    Button {
                        push: true
                        visible: Object.keys(root.settings.keys).length > 0
                        text: qsTr("Restore All")
                        Accessible.name: qsTr("Give every command its first keys back")
                        onClicked: root.change("keys", {})
                    }
                    Button {
                        push: true
                        text: qsTr("Change…")
                        Accessible.name: qsTr("Change the keys of a command…")
                        onClicked: root.pick("keys", Commands.all.map(c => ({id: c.id, name: root.manager.nameOf(c.id), note: root.manager.keysOf(c.id)})), "", qsTr("Type a command"), qsTr("No such command"))
                    }
                }
            }
        }
    }

    Picker {
        id: picker

        // The setting that is chosen.
        property string what: ""

        y: toolbar.height
        height: parent.height - y
        accessibleName: picker.placeholder
        onPicked: id => {
            if (picker.what === "keys")
                keysSheet.ask(id);
            else
                root.change(picker.what, id);
        }
    }

    FileDialog {
        id: shaderDialog
        title: qsTr("Choose a shader")
        nameFilters: [qsTr("Shaders (%1)").arg("*.glsl *.frag"), qsTr("All files (%1)").arg("*")]
        onAccepted: root.change("shader.file", root.backend.localPath(selectedFile))
    }

    // New keys for a command: they are pressed, not written. Keys another command has are taken from it at the second press.
    Sheet {
        id: keysSheet

        property string command: ""
        property string pressed: ""

        function ask(id: string): void {
            keysSheet.command = id;
            keysSheet.pressed = "";
            keysSheet.open();
        }

        function give(keys: var): void {
            root.change("keys", Commands.given(root.settings.keys, keysSheet.command, keys));
            keysSheet.close();
        }

        focusBack: picker.focusBack
        title: keysSheet.command === "" ? "" : qsTr("Keys of “%1”").arg(root.manager.nameOf(keysSheet.command))
        message: {
            if (keysSheet.command === "")
                return "";
            const others = keysSheet.pressed === "" ? [] : Commands.usedBy(root.manager.bindings, keysSheet.pressed, keysSheet.command);
            if (others.length > 0)
                return qsTr("%1 is for “%2”. Press it again to use it here instead.").arg(root.manager.shownKeys(keysSheet.pressed)).arg(root.manager.nameOf(others[0]));
            const now = root.manager.bindings[keysSheet.command].map(k => root.manager.shownKeys(k));
            return (now.length > 0 ? qsTr("Now %1.").arg(Qt.locale(Qt.uiLanguage || Qt.locale().name).createSeparatedList(now)) + " " : "") + qsTr("Press the new keys, with Ctrl, Alt or Super.");
        }
        confirmText: qsTr("Restore")
        confirmEnabled: root.settings.keys[keysSheet.command] !== undefined
        extraButtons: [{id: "none", text: qsTr("No Keys")}]
        onAccepted: keysSheet.give(Commands.find(keysSheet.command).keys)
        onExtra: keysSheet.give([])

        Binding {
            target: root.backend.keys
            property: "recording"
            value: keysSheet.shown && root.active
        }
        Connections {
            target: root.backend.keys

            function onRecorded(keys: string): void {
                const others = Commands.usedBy(root.manager.bindings, keys, keysSheet.command);
                if (others.length > 0 && keysSheet.pressed !== keys)
                    keysSheet.pressed = keys;
                else
                    keysSheet.give([keys]);
            }
        }
    }

    // A group of settings under its caption (docs/design-system.md section 12.21).
    component Group: Column {
        id: group

        property string title: ""

        width: parent ? parent.width : 0
        spacing: Tokens.spacingSm

        SectionHeader {
            width: group.width
            text: group.title
        }
    }

    component Note: Text {
        width: parent ? parent.width : 0
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCalloutSize
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCalloutLineHeight
    }

    // A setting: its name, a sentence where the name is not enough, and its control at the end of the row.
    component Setting: Item {
        id: line

        property string title: ""
        property string detail: ""
        default property alias controls: place.data

        width: parent ? parent.width : 0
        implicitHeight: Math.max(texts.implicitHeight, place.implicitHeight)

        Column {
            id: texts
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, place.x - Tokens.spacingMd)

            Text {
                width: parent.width
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                text: line.title
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
            }
            Note {
                visible: line.detail !== ""
                text: line.detail
            }
        }
        Row {
            id: place
            x: parent.width - width
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spacingSm
        }
    }

    // What was chosen in the picker, on the button that opens it.
    component Choice: Button {
        push: true
        width: Math.min(implicitWidth, Tokens.terminalSettingsControlWidth)
    }

    component Switched: Setting {
        id: switched

        property string name: ""

        Toggle {
            checked: root.settings[switched.name]
            accessibleName: switched.title
            onToggled: on => root.change(switched.name, on)
        }
    }
}
