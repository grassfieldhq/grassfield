pragma Singleton
import QtQuick
import Quickshell

// The label of the desktop the display shows, for the harnesses tests/shell/menubar_desktop.d and menubar_keyboard.d (staged in place of Desktops.shownLabelOn).
Singleton {
    property string label: ""
}
