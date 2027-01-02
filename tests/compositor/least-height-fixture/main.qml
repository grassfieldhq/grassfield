import QtQuick
import QtQuick.Window

// A window whose app says a larger least height after it opened (top_clamp.sh, case G).
Window {
    id: win

    title: "tc-grow"
    width: 700
    height: 400
    visible: true

    Timer {
        running: true
        interval: 2500
        onTriggered: win.minimumHeight = Screen.height - 32
    }
}
