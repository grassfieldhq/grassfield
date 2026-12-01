import QtQuick

// Whether an on-demand surface of shell.qml (Search, Overview, Apps, the OSD window, the app switcher's window) is wanted
// built: from its first use until it has been out of use for `lingerMs` (stability audit 2026-11-30, 4.3: built at the start
// and kept for good, they held 130 MB on one output, Apps 87 MB more after its first opening). A LazyLoader binds its
// activeAsync to `wanted`: the surface is built on first use and destroyed, windows and content, `lingerMs` after its last
// use, so a surface used again within that time opens as fast as before.
//   - `inUse`: the surface is open (or animating, or holding the keyboard), bound by the owner;
//   - want(): a request reached it (a key, IPC, a button) while it may not exist: it is built, and lingers from now if the
//     request leaves it closed.
// Pure logic: no window, no service (tests/shell/surface_demand).
QtObject {
    id: demand

    property bool inUse: false
    property int lingerMs: 30000
    // The surface is wanted built (a LazyLoader's activeAsync).
    property bool wanted: false

    function want(): void {
        demand.wanted = true;
        if (!demand.inUse)
            linger.restart();
    }

    onInUseChanged: {
        if (demand.inUse) {
            demand.wanted = true;
            linger.stop();
        } else if (demand.wanted) {
            linger.restart();
        }
    }

    property Timer linger: Timer {
        interval: demand.lingerMs
        onTriggered: {
            if (!demand.inUse)
                demand.wanted = false;
        }
    }
}
