import QtQuick
import Grassfield.Ui
import "Keyboard.js" as Keyboard

// Accessibility > Keyboard: Sticky Keys (ADR-0083: Grassfield's own xkb option, sticky_keys in keyboard.lua, applied as the
// Keyboard pane's choices are), then what else helps typing here, one row each to where it is set (key repeat and the delay before it,
// on the Keyboard pane; Zoom's keys), then what cannot be done yet: Slow Keys needs a filter Hyprland does not have, said in a line
// and not as a switch that would do nothing.
SettingsPage {
    id: root

    required property var backend

    // Opens a pane by its section id (Main.qml).
    signal open(string id)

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
            subtitle: qsTr("Ignoring keys pressed too briefly needs support from the compositor, which Hyprland does not have yet.")
        }
    }
}
