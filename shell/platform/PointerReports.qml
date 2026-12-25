pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "Minimized.js" as Minimized
import "PointerReports.js" as Reports

// The plugin's reports of the pointer (gfc/1 feature "pointer-clicks"; docs/specs/capture-suite.md § 3.4): where each press of a pointer
// button is, while `clicks` asks for it. Places only: never a key, nor which button or window. services/PointerMarks says when.
Singleton {
    id: root

    readonly property bool canClicks: Capabilities.has("pointer-clicks")
    property bool clicks: false

    // A pointer button was pressed there (layout coordinates).
    signal clicked(real x, real y)

    onClicksChanged: root.push()

    // The plugin is told each time it announces itself (it starts with everything off, and a shell that died may have left it on) and
    // each time the answer changes.
    Connections {
        target: Capabilities

        function onFeaturesChanged(): void {
            root.push();
        }
    }

    function push(): void {
        if (root.canClicks)
            Compositor.dispatchRequest(Minimized.configCall("pointerClicks", String(root.clicks)));
    }

    Connections {
        target: Hyprland
        enabled: root.clicks

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name !== "grassfield")
                return;
            const at = Reports.click(event.data);
            if (at)
                root.clicked(at.x, at.y);
        }
    }
}
