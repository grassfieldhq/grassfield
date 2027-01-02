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
    readonly property ShortcutList list: root.bodyItem as ShortcutList
    readonly property string path: root.backend.configFile.replace(/[^/]*$/, "shortcuts.lua")

    signal changeRequested(var shortcuts, var changes, var signs, var entry, string title)

    title: qsTr("Keyboard Shortcuts")
    // As the shell's: beside Change…, a French action was broken over seven lines in a sheet of the usual width (VQ-079).
    panelWidth: Tokens.panelShortcutsWidth
    message: root.shortcuts.length === 0 ? qsTr("The list of shortcuts could not be read.") : root.listKeys !== "" ? qsTr("%1 shows this list from anywhere.").arg(root.listKeys) : ""
    confirmText: qsTr("Done")
    showCancel: false
    // Every shortcut back as Grassfield has it; the button then takes that back, until another shortcut is changed or the sheet closes.
    property var undone: []
    extraButtons: root.changes.length > 0 ? [{id: "back", text: qsTr("Put All Back")}] : root.undone.length > 0 ? [{id: "undo", text: qsTr("Undo")}] : []
    onExtra: id => {
        if (!root.read()) {
            root.errorText = qsTr("The change could not be saved: %1.").arg(qsTr("the file of your shortcuts could not be read"));
            return;
        }
        const before = root.changes;
        const failure = root.write(id === "undo" && before.length === 0 ? root.undone : id === "back" ? [] : before);
        root.errorText = failure;
        if (failure === "")
            root.undone = id === "back" ? before : [];
        // The button that was pressed is gone: the keyboard goes to the list.
        root.bodyItem?.forceActiveFocus();
    }

    // The person's changes as the file has them now. False when there is a file that cannot be read.
    function read(): bool {
        const own = root.backend.readText(root.path);
        root.changes = own.ok ? OwnShortcuts.parse(own.text) : [];
        return own.ok || !own.exists;
    }

    // `binds`: the compositor's answer (`hyprctl binds -j`), "" when it gave none. `asked`: a command of Search (OwnShortcuts.commandAction, made
    // again here, as any program can ask), "" for none: the list shows it, and the box that takes its keys opens at once.
    function openWith(binds: string, signs: var, asked: string): void {
        const command = OwnShortcuts.commandAction(Bindings.commandOf(asked), Bindings.uiName(asked));
        root.signs = signs;
        root.undone = [];
        root.read();
        const known = OwnShortcuts.entries(binds, root.changes, signs);
        root.shortcuts = command !== "" ? OwnShortcuts.withCommand(known, command) : known;
        const entry = command !== "" ? root.effective.find(e => OwnShortcuts.sameAction(e.description, command)) : undefined;
        root.open();
        root.list?.search(entry !== undefined ? Bindings.uiName(entry.description) : "");
        // What is typed searches the list, as in the shell's.
        root.bodyItem?.forceActiveFocus();
        if (entry !== undefined)
            root.changeRequested(root.shortcuts, root.changes, root.signs, entry, Bindings.uiName(entry.description));
    }

    // "" once written, else why not.
    function write(changes: var): string {
        const failure = root.backend.writeText(root.path, OwnShortcuts.serialize(changes));
        if (failure !== "")
            return qsTr("The change could not be saved: %1.").arg(failure.replace(/[.\s]+$/, ""));
        root.changes = changes;
        return "";
    }

    // ShortcutChangeSheet's answer: the keys as the file writes them, "" for none. The file is read again first: the shell writes it too, when a
    // command of Search has another name or is gone.
    function change(entry: var, raw: string): string {
        if (!root.read())
            return qsTr("The change could not be saved: %1.").arg(qsTr("the file of your shortcuts could not be read"));
        const failure = root.write(OwnShortcuts.change(root.shortcuts, root.changes, entry, raw, root.signs));
        if (failure === "")
            root.undone = [];
        return failure;
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        ShortcutList {
            shortcuts: root.effective
            editing: true
            inWindow: true
            listHeight: Tokens.settingsPickerListHeight
            onChangeRequested: (entry, title) => root.changeRequested(root.shortcuts, root.changes, root.signs, entry, title)
        }
    }
}
