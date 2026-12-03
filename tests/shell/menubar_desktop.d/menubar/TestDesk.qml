pragma Singleton
import QtQuick
import Quickshell

// The label of the desktop the display shows, for the harness tests/shell/menubar_desktop.d (staged in place of Desktops.shownLabelOn).
Singleton {
    property string label: ""
}
