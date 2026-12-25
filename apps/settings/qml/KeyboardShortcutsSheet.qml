pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Keyboard > Keyboard Shortcuts…: the session's shortcuts from its bindings files, in the list the shell's sheet (Super+/) shows
// (Grassfield.Ui ShortcutList), with the person's own changes (ADR-0083). Change… opens ShortcutChangeSheet over this one; the
// changes go to shortcuts.lua beside keyboard.lua (Bindings.serializeChanges), which Hyprland reads again at once.
Sheet {
    id: root

    required property var backend
    // Bindings.entries of the two files.
    property var shortcuts: []
    property string file: ""
    property var changes: []
    readonly property var effective: Bindings.withChanges(root.shortcuts, root.changes)
    readonly property string path: root.backend.configFile.replace(/[^/]*$/, "shortcuts.lua")

    signal changeRequested(var shortcuts, var changes, var entry, string title)

    title: qsTr("Keyboard Shortcuts")
    message: root.shortcuts.length > 0 ? qsTr("Super+/ shows this list from anywhere.") : qsTr("The shortcuts file could not be read: %1").arg(root.file)
    confirmText: qsTr("Done")
    showCancel: false
    // Every shortcut back as Grassfield has it.
    extraButtons: root.changes.length > 0 ? [{id: "back", text: qsTr("Put All Back")}] : []
    onExtra: id => {
        if (id === "back")
            root.errorText = root.write([]);
    }

    function openWith(list: var, file: string): void {
        root.shortcuts = list;
        root.file = file;
        const own = root.backend.readText(root.path);
        root.changes = own.ok ? Bindings.parseChanges(own.text) : [];
        root.open();
    }

    // "" once written, else why not.
    function write(changes: var): string {
        const failure = root.backend.writeText(root.path, Bindings.serializeChanges(changes));
        if (failure !== "")
            return qsTr("The change could not be saved: %1.").arg(failure.replace(/[.\s]+$/, ""));
        root.changes = changes;
        return "";
    }

    // ShortcutChangeSheet's answer: the keys as the file writes them, "" for none.
    function change(entry: var, raw: string): string {
        return root.write(Bindings.change(root.shortcuts, root.changes, entry, raw));
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        ShortcutList {
            shortcuts: root.effective
            editing: true
            secondaryColor: Appearance.windowSecondary
            listHeight: Tokens.settingsPickerListHeight
            onChangeRequested: (entry, title) => root.changeRequested(root.shortcuts, root.changes, entry, title)
        }
    }
}
