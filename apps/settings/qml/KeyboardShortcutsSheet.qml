pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Keyboard.js" as Keyboard

// Keyboard > Keyboard Shortcuts…: every shortcut of the session with its keys (cahier des charges R-6.14.11, ADR-0079 section 6;
// docs/specs/settings.md "Shortcuts"). The person gives one new keys by pressing them (ChordField); keys already taken are refused and
// the row says by what. The keys that protect the person (Lock, Stop an App, stopping a recording) keep theirs and take a second
// chord. The keys that are part of what a shortcut does, and the ones forwarded to the apps, are listed after the others.
Sheet {
    id: root

    required property var backend
    // What the last change of a row was answered (a refusal), under its title.
    property string noteId: ""
    property string note: ""

    readonly property var rows: table.list.filter(s => s.mode !== "fixed").map(s => ({shortcut: s, group: ""}))
        .concat(table.list.filter(s => s.mode === "fixed").map(s => ({shortcut: s, group: qsTr("Keys that do not change")})))

    title: qsTr("Keyboard Shortcuts")
    message: root.rows.length === 0 ? qsTr("The shortcuts could not be read.")
        : table.broken ? qsTr("Your own shortcuts could not be read, so every shortcut has its default keys. A change here replaces them.")
        : qsTr("Click the keys of a shortcut, then press the new ones.")
    confirmText: qsTr("Done")
    showCancel: false
    extraButtons: table.changed || table.broken ? [{id: "reset", text: qsTr("Reset All")}] : []
    onExtra: root.answer("", table.resetAll())

    // The session's first layout, as input.lua puts it: Hyprland looks for a letter there (ChordField).
    property var source: null

    function openShortcuts(): void {
        table.reload();
        const file = root.backend.readText(root.backend.configFile.replace(/[^/]*$/, "keyboard.lua"));
        const own = file.ok ? Keyboard.parse(file.text).sources : undefined;
        root.source = Keyboard.latinFirst(own ?? Keyboard.sessionSources(root.backend.readText("/etc/vconsole.conf").text))[0];
        root.answer("", "");
        root.open();
    }

    function answer(id: string, text: string): void {
        root.noteId = id;
        root.note = text;
        // Without a row to say it on (Reset All), the sheet does.
        root.errorText = id === "" ? text : "";
        if (text !== "")
            root.Accessible.announce(text);
    }

    ShortcutTable {
        id: table
        backend: root.backend
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        Rectangle {
            visible: root.rows.length > 0
            height: Tokens.settingsPickerListHeight
            radius: Tokens.radiusGroup
            color: Appearance.colors.groupFill
            clip: true

            ListView {
                id: list
                objectName: "shortcutList"
                anchors.fill: parent
                model: root.rows
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                Accessible.role: Accessible.List
                Accessible.name: root.title
                section.property: "group"
                section.delegate: SectionHeader {
                    required property string section
                    visible: section !== ""
                    width: list.width
                    height: visible ? implicitHeight : 0
                    inset: Tokens.settingsRowInset
                    text: section
                }

                delegate: SettingsRow {
                    id: row

                    required property var modelData
                    readonly property var shortcut: row.modelData.shortcut
                    readonly property string name: table.name(row.shortcut.description)
                    readonly property bool own: table.chords[row.shortcut.id] !== undefined
                    readonly property bool holds: table.accepted[row.shortcut.id] !== undefined
                    // The keys it has whatever the person chooses, and, for a shortcut that keeps its own, the one added.
                    readonly property var keys: Chords.texts(row.shortcut, table.accepted, k => qsTranslate("Bindings", k)).map(t => MenuShortcut.label(t, Appearance.shortcutStyle))
                    readonly property bool kept: row.shortcut.mode === "keep"

                    width: ListView.view.width
                    title: row.name
                    subtitle: root.noteId === row.shortcut.id && root.note !== "" ? root.note
                        : row.own && !row.holds ? qsTr("The keys you chose are now taken, so it has its default keys.") : ""
                    valueText: row.shortcut.mode === "fixed" ? row.keys.join(", ") : row.kept ? row.keys[row.keys.length - 1] : ""

                    ToolButton {
                        visible: row.own
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "rotate-left"
                        accessibleName: qsTr("Reset %1").arg(row.name)
                        tooltip: qsTr("Reset to default")
                        onClicked: root.answer(row.shortcut.id, table.reset(row.shortcut.id))
                    }

                    ChordField {
                        visible: row.shortcut.mode !== "fixed"
                        anchors.verticalCenter: parent.verticalCenter
                        backend: table.backend
                        source: root.source
                        text: !row.kept ? row.keys.join(", ") : row.holds ? row.keys[0] : qsTr("Add…")
                        accessibleName: qsTr("Keys of %1: %2").arg(row.name).arg(row.keys.join(", "))
                        onRecorded: (chord, code) => root.answer(row.shortcut.id, table.set(row.shortcut.id, chord, code))
                        onUnusable: root.answer(row.shortcut.id, qsTr("A shortcut can’t use this key."))
                    }
                }
            }
        }
    }
}
