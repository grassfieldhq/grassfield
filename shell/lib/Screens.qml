pragma Singleton
import QtQuick
import Quickshell

// The outputs the shell builds its surfaces on (audit 2026-11-30, 2.4): Quickshell.screens without Qt's placeholder screen.
// When every output goes away (all displays unplugged, a dock disconnected, the compositor reconfiguring), QtWayland adds a
// placeholder screen ("There are no outputs - creating placeholder screen") that has no name, no size and no output behind
// it; the surfaces built on it had no screen to show on (the menu bar read `screen.name` of a null screen). Every per-screen
// Variants of the UI process and every list of output names reads this list, never Quickshell.screens
// (tests/shell/screens_list.sh), so the surfaces of a display come and go with the display alone. The placeholder is told by
// its empty name AND its empty size (measured on a headless compositor: {name: "", width: 0, height: 0}); a Wayland output
// always has both, and the offscreen platform of the tests has a 800 x 800 screen without a name, which stays. The security
// process does not use this list (its modules import no qs.lib; the session lock's surfaces are Quickshell's own).
Singleton {
    id: root

    // The screens of real outputs, in Quickshell's order. Same objects as Quickshell.screens: a Variants keeps the instance of
    // every screen that stays when this list changes.
    readonly property var list: Quickshell.screens.filter(s => root.real(s))
    // Their names, in the same order.
    readonly property var names: root.list.map(s => s.name)

    // Not Qt's placeholder screen.
    function real(s: var): bool {
        return s !== null && s !== undefined && (s.name !== "" || (s.width > 0 && s.height > 0));
    }
}
