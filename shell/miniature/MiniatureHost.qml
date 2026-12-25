import QtQuick
import Quickshell
import qs.services

// The live miniatures on screen (docs/specs/window-tools.md § 2), one small surface each; none is built while there is none.
Scope {
    readonly property var windows: surfaces.instances

    Variants {
        id: surfaces
        model: Miniatures.items

        MiniatureWindow {}
    }
}
