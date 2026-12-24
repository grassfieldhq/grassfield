import QtQuick
import Grassfield.Ui

// Accessibility > Keyboard: what helps typing here, one row each to where it is set (key repeat and the delay before it, on the
// Keyboard pane; Zoom's keys), then what the compositor cannot do: Sticky Keys and Slow Keys have no filter on Wayland here (no
// Hyprland option, no xkb equivalent outside X11), said in a line and not as switches that would do nothing.
SettingsPage {
    id: root

    // Opens a pane by its section id (Main.qml).
    signal open(string id)

    title: qsTr("Keyboard")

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
            title: qsTr("Sticky Keys and Slow Keys")
            subtitle: qsTr("They need support from the compositor, which Hyprland does not have yet.")
        }
    }
}
