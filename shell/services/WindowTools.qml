pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.platform

// The window tools of the Window menu and of the capsule's menu (cahier R-6.14.9, ADR-0079 section 4; docs/specs/window-tools.md): what the
// rows show for a window, and what they do. The rows themselves are AppMenuModel.windowToolRows.
Singleton {
    id: root

    // What the rows say about `toplevel` (null: none): {canKeep, kept, miniature: "" none, "whole",
    // "part"}.
    function menuOf(toplevel: var): var {
        const miniature = toplevel ? Miniatures.entryOf(toplevel) : null;
        return {
            canKeep: Compositor.canKeepOnTop,
            kept: toplevel ? Compositor.isKept(toplevel) : false,
            miniature: miniature === null ? "" : miniature.part === null ? "whole" : "part"
        };
    }

    // Performs a row of those menus for the window `toplevel`; false for a row that is not one of them.
    function runMenu(item: var, toplevel: var): bool {
        switch (item.id) {
        case "keepOnTop":
            Compositor.keepOnTop(toplevel, !Compositor.isKept(toplevel));
            return true;
        case "miniatureWhole":
            Miniatures.show(toplevel, null);
            return true;
        case "miniaturePart":
            Miniatures.choosePart(toplevel);
            return true;
        case "miniatureClose":
            Miniatures.close(Miniatures.entryOf(toplevel));
            return true;
        }
        return false;
    }
}
