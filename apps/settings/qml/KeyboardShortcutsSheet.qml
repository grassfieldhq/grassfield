pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Keyboard > Keyboard Shortcuts…: the session's shortcuts as the compositor has them, in the list the shell's sheet (Super+/) shows
// (Grassfield.Ui ShortcutList), each with Change… (ADR-0097: ShortcutChangeSheet, over this one). The person's changes go to
// shortcuts.lua beside keyboard.lua (OwnShortcuts.serialize), which Hyprland reads again at once.
Sheet {
    id: root

    required property var backend
    // The shortcuts as Grassfield has them (OwnShortcuts.entries), the person's changes, and what the keys of the keyboard type.
    property var shortcuts: []
    property var changes: []
    property var signs: null
    readonly property var effective: OwnShortcuts.withChanges(root.shortcuts, root.changes, root.signs)
    // The keys of the shell's own list now, as printed on this keyboard and with the person's change; "" when it has none.
    readonly property string listKeys: {
        const list = root.effective.find(e => e.description === "Keyboard shortcuts" && e.keys !== "");
        return list ? MenuShortcut.label(Bindings.translateKeys(list.keys, t => qsTranslate("Bindings", t)).split(" + ").join("+"), Appearance.shortcutStyle) : "";
    }
    readonly property string path: root.backend.configFile.replace(/[^/]*$/, "shortcuts.lua")

    signal changeRequested(var shortcuts, var changes, var signs, var entry, string title)

    title: qsTr("Keyboard Shortcuts")
    message: root.shortcuts.length === 0 ? qsTr("The list of shortcuts could not be read.") : root.listKeys !== "" ? qsTr("%1 shows this list from anywhere.").arg(root.listKeys) : ""
    confirmText: qsTr("Done")
    showCancel: false
    // Every shortcut back as Grassfield has it.
    extraButtons: root.changes.length > 0 ? [{id: "back", text: qsTr("Put All Back")}] : []
    onExtra: id => {
        if (id === "back") {
            root.errorText = root.write([]);
            // The button that was pressed is gone: the keyboard goes to the list.
            root.bodyItem?.forceActiveFocus();
        }
    }

    // `binds`: the compositor's answer (`hyprctl binds -j`), "" when it gave none.
    function openWith(binds: string, signs: var): void {
        const own = root.backend.readText(root.path);
        root.signs = signs;
        root.changes = own.ok ? OwnShortcuts.parse(own.text) : [];
        root.shortcuts = OwnShortcuts.entries(binds, root.changes, signs);
        root.open();
        // What is typed searches the list, as in the shell's.
        root.bodyItem?.forceActiveFocus();
    }

    // "" once written, else why not.
    function write(changes: var): string {
        const failure = root.backend.writeText(root.path, OwnShortcuts.serialize(changes));
        if (failure !== "")
            return qsTr("The change could not be saved: %1.").arg(failure.replace(/[.\s]+$/, ""));
        root.changes = changes;
        return "";
    }

    // ShortcutChangeSheet's answer: the keys as the file writes them, "" for none.
    function change(entry: var, raw: string): string {
        return root.write(OwnShortcuts.change(root.shortcuts, root.changes, entry, raw, root.signs));
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        ShortcutList {
            shortcuts: root.effective
            editing: true
            secondaryColor: Appearance.windowSecondary
            listHeight: Tokens.settingsPickerListHeight
            onChangeRequested: (entry, title) => root.changeRequested(root.shortcuts, root.changes, root.signs, entry, title)
        }
    }
}
