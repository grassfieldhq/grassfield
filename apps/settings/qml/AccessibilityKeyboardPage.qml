import QtQuick
import Grassfield.Ui
import "Keyboard.js" as Keyboard

// Accessibility > Keyboard: Sticky Keys (ADR-0097: Grassfield's own xkb option, sticky_keys in keyboard.lua, applied as the
// Keyboard pane's choices are), then what else helps typing here, one row each to where it is set (key repeat and the delay before it,
// on the Keyboard pane; Zoom's keys), then what cannot be done yet: Slow Keys needs a filter Hyprland does not have, said in a line
// and not as a switch that would do nothing.
SettingsPage {
    id: root

    required property var backend
    required property var store

    // Opens a pane by its section id (Main.qml).
    signal open(string id)
    // What the on-screen keyboard needs, installed by Omarchy behind the usual sheet (Setups.js).
    signal setupRequested(string id)

    // squeekboard is there (looked for again when Settings is active again: the terminal closed).
    property bool hasScreenKeyboard: root.backend.hasCommand("squeekboard")

    title: qsTr("Keyboard")

    readonly property string path: root.backend.configFile.replace(/[^/]*$/, "keyboard.lua")
    // The option's definition, which the package installs: without it a switch would do nothing.
    readonly property bool available: root.backend.readText("/usr/share/xkeyboard-config.d/grassfield/compat/grassfield").ok
    property bool sticky: false
    property string writeError: ""

    function choices(): var {
        const file = root.backend.readText(root.path);
        return file.ok ? Keyboard.parse(file.text) : {};
    }

    function setSticky(on: bool): void {
        // Read again: the Keyboard pane writes the same file.
        const next = root.choices();
        next.stickyKeys = on;
        root.writeError = root.backend.writeText(root.path, Keyboard.serialize(next));
        if (root.writeError === "")
            root.sticky = on;
    }

    Component.onCompleted: root.sticky = root.choices().stickyKeys === true

    SettingsGroup {
        visible: root.available
        caption: qsTr("One key at a time")
        footnote: root.writeError !== "" ? qsTr("The change could not be saved: %1.").arg(root.writeError.replace(/[.\s]+$/, ""))
            : root.sticky ? qsTr("Press Shift, let it go, then press a letter: it is a capital. Press Shift twice and it stays, until you press it again. The menu bar shows which key is held.") : ""

        SettingsRow {
            title: qsTr("Sticky Keys")
            subtitle: qsTr("Press Shift, Ctrl, Alt, AltGr or Super first, then the other key, instead of holding them together.")

            Toggle {
                objectName: "stickyKeys"
                accessibleName: qsTr("Sticky Keys")
                checked: root.sticky
                onToggled: c => root.setSticky(c)
            }
        }
    }

    // The keyboard on the screen (audit 2, A11-41; shell/services/OnScreenKeyboard.qml runs it).
    SettingsGroup {
        caption: qsTr("Without a keyboard")
        footnote: root.hasScreenKeyboard ? qsTr("Quick Settings shows it and puts it away too. It does not come up by itself, and it is not on the lock and login screens: keep a keyboard at hand for your password.") : ""

        SettingsRow {
            place: "on-screen"
            title: qsTr("On-screen keyboard")
            subtitle: qsTr("A keyboard at the foot of the screen, to type with the pointer or a finger, in your own layout.")

            Toggle {
                objectName: "onScreenKeyboard"
                visible: root.hasScreenKeyboard
                accessibleName: qsTr("On-screen keyboard")
                checked: root.store.value("accessibility.onScreenKeyboard") === true
                onToggled: c => root.store.set("accessibility.onScreenKeyboard", c)
            }
            Button {
                visible: !root.hasScreenKeyboard
                push: true
                text: qsTr("Install…")
                Accessible.name: qsTr("Install the on-screen keyboard")
                onClicked: root.setupRequested("osk-setup")
            }
        }
    }

    ActiveAgain {
        onReturned: root.hasScreenKeyboard = root.backend.hasCommand("squeekboard")
    }

    SettingsGroup {
        caption: qsTr("Typing")

        SettingsRow {
            navigation: true
            title: qsTr("Key repeat and delay")
            subtitle: qsTr("Slow the repeat down, turn it off, or wait longer before it starts.")
            symbol: "keyboard"
            onClicked: root.open("keyboard")
        }
        SettingsRow {
            navigation: true
            title: qsTr("Zoom from the keyboard")
            subtitle: qsTr("Make the picture larger without the pointer.")
            symbol: "zoom-in"
            onClicked: root.open("accessibility-zoom")
        }
    }

    SettingsGroup {
        caption: qsTr("Not available yet")

        SettingsRow {
            title: qsTr("Slow Keys")
            subtitle: qsTr("Grassfield cannot ignore keys that are pressed too briefly yet.")
        }
    }
}
