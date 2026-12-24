pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Keyboard > Keyboard Shortcuts…: the session's shortcuts, read-only, from its bindings files, in the list the shell's sheet
// (Super+/) shows (Grassfield.Ui ShortcutList).
Sheet {
    id: root

    property var shortcuts: []
    property string file: ""

    title: qsTr("Keyboard Shortcuts")
    message: root.shortcuts.length > 0 ? qsTr("Super+/ shows this list from anywhere.") : qsTr("The shortcuts file could not be read: %1").arg(root.file)
    confirmText: qsTr("Done")
    showCancel: false

    function openWith(list: var, file: string): void {
        root.shortcuts = list;
        root.file = file;
        root.open();
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        ShortcutList {
            shortcuts: root.shortcuts
            secondaryColor: Appearance.windowSecondary
            listHeight: Tokens.settingsPickerListHeight
        }
    }
}
