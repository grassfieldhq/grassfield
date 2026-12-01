import QtQuick
import Quickshell
import qs.security.idle

// Stability audit of 2026-11-30, G5: the REAL SleepInhibitor (shell/security/idle/SleepInhibitor.qml, with the REAL Lock
// singleton) whose PrepareForSleep watcher sees the sleep request and never the resume (tests/security/sleep_resume.sh gives it
// a gdbus stub that prints PrepareForSleep(true) and then nothing, and a busctl stub that answers logind's PreparingForSleep).
// Runs for SLEEP_RESUME_SECONDS, then prints "sleep-resume: done sleeping <bool> resumed <count>" and exits. A dev session:
// the inhibitor itself is never taken (it would delay the machine's real suspend), the resume path is what is watched.
ShellRoot {
    id: root

    settings.watchFiles: false
    property int resumedCount: 0

    SleepInhibitor {
        id: inhibitor
        onSleepingChanged: console.log("sleep-resume: sleeping " + inhibitor.sleeping)
        onResumed: {
            root.resumedCount += 1;
            console.log("sleep-resume: resumed");
        }
    }

    Timer {
        interval: Number(Quickshell.env("SLEEP_RESUME_SECONDS") || "20") * 1000
        running: true
        onTriggered: {
            console.log("sleep-resume: done sleeping " + inhibitor.sleeping + " resumed " + root.resumedCount);
            Qt.exit(0);
        }
    }
}
