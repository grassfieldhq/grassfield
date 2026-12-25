pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import Quickshell.Io
import Grassfield.Ui
import qs.lib
import qs.platform
import qs.services

// Keyboard Shortcuts (Super+/, the Grassfield menu; docs/specs/shortcuts.md): every key of the session, by group, with a search
// field. The compositor gives the keys it really has, named as they are printed on the keyboard in use, so the sheet cannot name a key
// that does nothing or something else.
Dialog {
    id: root

    title: qsTr("Keyboard Shortcuts")
    message: qsTr("Super with a letter is the command of the app in front: Super+S saves, Super+F finds.")
    sheet: true
    panelWidth: Tokens.panelShortcutsWidth
    onRejected: Popups.close()

    // What the compositor answered (`hyprctl binds -j`), "" until then.
    property string binds: ""
    property bool answered: false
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
        const path = Hyprland.requestSocketPath || "";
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

    content: [
        ShortcutList {
            width: parent.width
            focus: true
            waiting: !root.answered
            shortcuts: Bindings.fromBinds(root.binds, Bindings.signs(signsFile.text(), [root.layout])[root.layout] ?? null)
        }
    ]

    buttons: [
        Button {
            text: qsTr("Done")
            primary: true
            onClicked: Popups.close()
        }
    ]
}
