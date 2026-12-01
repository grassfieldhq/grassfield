import QtQuick
import Quickshell
import qs.lib

// Audit 2026-11-30, 2.4: the UI process builds its per-screen surfaces on qs.lib's Screens.list, which leaves out QtWayland's
// placeholder screen (no name, no size: what Quickshell.screens holds once every output is gone; measured on a headless
// compositor). The offscreen platform's own screen (800 x 800, no name) stays, so the headless tests keep their surfaces.
// tests/shell/screens_list.sh checks that every per-screen Variants and every list of output names reads it.
// Prints "screens-list: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    Variants {
        id: perScreen
        model: Screens.list

        QtObject {
            required property var modelData
        }
    }

    Timer {
        interval: 50
        running: true
        onTriggered: {
            root.check("the placeholder is not a screen", Screens.real({name: "", width: 0, height: 0}) === false);
            root.check("a named output is a screen", Screens.real({name: "DP-1", width: 1920, height: 1080}) === true);
            root.check("a named output not sized yet is a screen", Screens.real({name: "HDMI-A-1", width: 0, height: 0}) === true);
            root.check("the offscreen screen (no name, a size) is a screen", Screens.real({name: "", width: 800, height: 800}) === true);
            root.check("null is not a screen", Screens.real(null) === false);
            root.check("every real screen of this process is listed", Screens.list.length === Quickshell.screens.filter(s => s.name !== "" || s.width > 0).length && Screens.list.length > 0);
            root.check("the list holds Quickshell's own screen objects", Screens.list.every(s => Quickshell.screens.indexOf(s) >= 0));
            root.check("names follow the list", JSON.stringify(Screens.names) === JSON.stringify(Screens.list.map(s => s.name)));
            root.check("a Variants builds one instance per listed screen", perScreen.instances.length === Screens.list.length);
            if (root.failures.length === 0) {
                console.log("screens-list: PASS");
                Qt.exit(0);
            } else {
                console.log("screens-list: FAIL " + root.failures.join(", "));
                Qt.exit(1);
            }
        }
    }
}
