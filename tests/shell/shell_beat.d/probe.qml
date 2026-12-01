import QtQuick
import Quickshell
import qs.services

// The shell's liveness beat (ADR-0041 step 6a as amended on 2026-12-01; audit 4.4): the REAL ShellHealth singleton, on its
// own, for SHELL_BEAT_SECONDS; tests/shell/shell_beat.sh reads the beat file it leaves. Prints "shell-beat: <pid> <path>" at
// start and "shell-beat: done <beats>" at the end.
ShellRoot {
    Component.onCompleted: console.log("shell-beat: " + Quickshell.processId + " " + (ShellHealth.beatPath || "none"))

    Timer {
        interval: Number(Quickshell.env("SHELL_BEAT_SECONDS") || "8") * 1000
        running: true
        onTriggered: {
            console.log("shell-beat: done " + ShellHealth.beats);
            Qt.exit(0);
        }
    }
}
