import QtQuick
import Quickshell.Io
import Grassfield.Ui
import qs.lib

// The session's shortcuts, asked once from the compositor: the keys it really has, named as they are printed on the keyboard in use
// (docs/specs/shortcuts.md KS12). The Keyboard Shortcuts and Help sheets show them, and an application's menu for its Back and Forward
// (BridgeMenu.qml), so none can name a key that does nothing.
Item {
    id: root

    visible: false

    // [{keys: "Super + Shift + Q", description}] (Bindings.fromBinds), empty until `answered`, and without Hyprland.
    readonly property var list: Bindings.fromBinds(root.binds, Bindings.signs(signsFile.text(), [root.layout])[root.layout] ?? null)
    property bool answered: false

    // What the compositor answered (`hyprctl binds -j`), "" until then.
    property string binds: ""
    // The input source in use, else the first one.
    readonly property string layout: Bindings.layoutName(InputSource.sources[Math.max(0, InputSource.activeIndex)])

    // The installed session keeps hypr/ beside shell/ (/usr/share/grassfield), the repository under config/.
    FileView {
        id: signsFile
        path: Mode.shellDir + (Mode.dev ? "/../config/hypr/grassfield/" : "/../hypr/grassfield/") + "keysigns.lua"
        blockLoading: true
        printErrors: false
    }

    Component {
        id: hyprQuery
        HyprQuery {}
    }

    Component.onCompleted: {
        const path = Compositor.requestPath;
        if (path === "") {
            root.answered = true;
            return;
        }
        const query = hyprQuery.createObject(root, {path: path, line: "j/binds"}) as HyprQuery;
        query.answered.connect(reply => {
            root.binds = reply;
            root.answered = true;
        });
    }
}
