import QtQuick
import QtQuick.Window

// A window whose app needs more than the room under the menu bar, and says so before it opens (top_clamp.sh, case H).
Window {
    title: "tc-tall"
    width: 700
    height: Screen.height - 32
    minimumHeight: Screen.height - 32
    visible: true
}
