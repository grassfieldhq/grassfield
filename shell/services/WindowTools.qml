pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.platform

// The window tools of the Window menu and of the capsule's menu (cahier R-6.14.9, ADR-0079 section 4; docs/specs/window-tools.md): what the
// rows show for a window, and what they do. The rows themselves are AppMenuModel.windowToolRows.
Singleton {
    id: root

    // What the rows say about `toplevel` (null: none): {canKeep, kept}.
    function menuOf(toplevel: var): var {
        return {
            canKeep: Compositor.canKeepOnTop,
            kept: toplevel ? Compositor.isKept(toplevel) : false
        };
    }

    // Performs a row of those menus for the window `toplevel`; false for a row that is not one of them.
    function runMenu(item: var, toplevel: var): bool {
        switch (item.id) {
        case "keepOnTop":
            Compositor.keepOnTop(toplevel, !Compositor.isKept(toplevel));
            return true;
        }
        return false;
    }
}
