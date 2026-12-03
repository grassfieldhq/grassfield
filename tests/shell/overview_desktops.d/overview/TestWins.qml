pragma Singleton
import QtQuick
import Quickshell

// The windows of the active workspace and the desktops of the output for the harness tests/shell/overview_desktops.d (staged in
// place of the compositor's lists).
Singleton {
    property var list: []
    property var spaces: []
}
