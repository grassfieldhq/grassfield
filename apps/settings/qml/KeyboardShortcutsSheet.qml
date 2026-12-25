pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Keyboard > Keyboard Shortcuts…: the session's shortcuts, read-only, as the compositor gives them, in the list the shell's sheet
// (Super+/) shows (Grassfield.Ui ShortcutList).
Sheet {
    id: root

    property var shortcuts: []

    title: qsTr("Keyboard Shortcuts")
    message: root.shortcuts.length > 0 ? qsTr("Super+/ shows this list from anywhere.") : qsTr("The list of shortcuts could not be read.")
    confirmText: qsTr("Done")
    showCancel: false

    function openWith(list: var): void {
        root.shortcuts = list;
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
