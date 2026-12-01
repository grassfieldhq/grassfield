pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.platform

// The real Compositor singleton against the fake Hyprland of tests/shell/title_events.sh: a window's title changes many times
// (a terminal, a web app). The title reaches the shell's window list from the events alone; the request count is judged by
// the script from the fake's log. Prints "title-events: PASS <titles seen>" or the failure.
ShellRoot {
    id: root

    property bool done: false

    function finish(ok: bool, text: string): void {
        if (root.done)
            return;
        root.done = true;
        console.log("title-events: " + (ok ? "PASS " : "FAIL ") + text);
        Qt.exit(ok ? 0 : 1);
    }

    // Referencing Compositor creates it (its Hyprland event handler with it).
    Component.onCompleted: console.info("title-events: probe up, focused output '" + Compositor.focusedScreenName + "'")

    Timer {
        interval: 200
        repeat: true
        running: true
        property int ticks: 0
        property int seenAt: 0
        onTriggered: {
            ticks++;
            const titles = Compositor.knownWindows().map(w => w.title);
            if (seenAt === 0 && titles.indexOf("Title 20") >= 0)
                seenAt = ticks;
            // A second and a half more: a refresh a title event started has had time to reach the fake.
            if (seenAt > 0 && ticks >= seenAt + 8) {
                root.finish(true, JSON.stringify(titles));
                return;
            }
            if (ticks > 80)
                root.finish(false, "the window list never showed the last title: " + JSON.stringify(titles));
        }
    }
}
