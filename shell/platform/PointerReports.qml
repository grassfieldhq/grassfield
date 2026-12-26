pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "Minimized.js" as Minimized
import "PointerReports.js" as Reports

// What is known of the pointer beyond the shell's own surfaces (docs/specs/capture-suite.md § 3.4): the plugin's reports, where each press of
// a pointer button is (gfc/1 "pointer-clicks") and that the pointer is being shaken ("pointer-shake"), each while it is asked for; and
// where the pointer is now, which Hyprland answers itself. Places only: never a key, nor which button or window. services/PointerMarks
// says when.
Singleton {
    id: root

    readonly property bool canClicks: Capabilities.has("pointer-clicks")
    readonly property bool canShake: Capabilities.has("pointer-shake")
    property bool clicks: false
    property bool shake: false

    // A pointer button was pressed there; the pointer was shaken there (layout coordinates).
    signal clicked(real x, real y)
    signal shaken(real x, real y)

    onClicksChanged: root.pushClicks()
    onShakeChanged: root.pushShake()

    // The plugin is told each time it announces itself (it starts with everything off, and a shell that died may have left it on) and
    // each time the answer changes.
    Connections {
        target: Capabilities

        function onFeaturesChanged(): void {
            root.pushClicks();
            root.pushShake();
        }
    }

    function pushClicks(): void {
        if (root.canClicks)
            Compositor.dispatchRequest(Minimized.configCall("pointerClicks", String(root.clicks)));
    }

    function pushShake(): void {
        if (root.canShake)
            Compositor.dispatchRequest(Minimized.configCall("pointerShake", String(root.shake)));
    }

    Connections {
        target: Hyprland
        enabled: root.clicks || root.shake

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name !== "grassfield")
                return;
            const click = root.clicks ? Reports.click(event.data) : null;
            const shake = root.shake ? Reports.shake(event.data) : null;
            if (click)
                root.clicked(click.x, click.y);
            else if (shake)
                root.shaken(shake.x, shake.y);
        }
    }

    // Hyprland's request socket (tests stand in for it).
    property string socketPath: Hyprland.requestSocketPath || ""

    // Where the pointer is now: then({x, y}), or then(null) when Hyprland does not say.
    function ask(then: var): void {
        if (root.socketPath === "") {
            Qt.callLater(() => then(null));
            return;
        }
        cursorQuery.createObject(root, {path: root.socketPath, then: then});
    }

    Component {
        id: cursorQuery
        HyprQuery {
            property var then: null

            line: "j/cursorpos"
            onAnswered: (text, ok) => then(ok ? Reports.position(text) : null)
        }
    }
}
