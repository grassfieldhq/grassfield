import QtQuick
import Quickshell
import qs.security.idle

// The real Idle (shell/security/idle/Idle.qml) against the fake Hyprland of tests/security/display_check.sh, scenario "early"
// (VQ-061): the displays off, then on, in the turn that starts it, when Hyprland's answer about its configuration has not come
// yet (Hyprland.usingLua is still false). The script reads what reached Hyprland. Prints "display-check: PASS" when it ran.
ShellRoot {
    id: root

    settings.watchFiles: false

    Idle {
        id: idle
    }

    Component.onCompleted: {
        idle.setDisplays(false);
        idle.setDisplays(true);
    }

    Timer {
        interval: 1500
        running: true
        onTriggered: {
            console.log("display-check: " + (idle.displayOff ? "FAIL the displays are off" : "PASS"));
            Qt.exit(0);
        }
    }
}
