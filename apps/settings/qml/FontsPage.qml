pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs
import Grassfield.Ui
import "Fonts.js" as Fonts
import "System.js" as System

// General > Fonts (audit 2, A11-41): the font of the terminal and of code (Omarchy's own list and command, so both sessions agree), the
// fonts the person added (files of ~/.local/share/fonts, theirs only: no administrator), and every font there is. Add a Font… and a font
// opened from Files show it first (FontSheet); Remove moves the file to the Trash.
SettingsPage {
    id: root

    required property var backend
    required property var system

    // A font file to show, with the question whether to install it.
    signal fontRequested(string path)
    signal allFontsRequested

    property var mono: []
    property string monoNow: ""
    property var own: []
    property bool ownRead: false
    // What the last removal said: done (the file is in the Trash), or why not.
    property string note: ""
    property bool noteAlert: false

    title: qsTr("Fonts")

    function readOwn(): void {
        root.backend.readFonts("", "fonts.own");
    }

    function readMono(): void {
        if (!root.backend.hasCommand("omarchy-font-set"))
            return;
        root.backend.readOnlyQuery(Fonts.MONO_LIST, "fonts.mono");
        root.backend.readOnlyQuery(Fonts.MONO_CURRENT, "fonts.monoNow");
    }

    function remove(font: var): void {
        const problem = root.backend.removeFont(font.path);
        root.noteAlert = problem !== "";
        root.note = problem === "" ? qsTr("“%1” is in the Trash. Apps that are open keep it until you open them again.").arg(font.name)
            : qsTr("“%1” could not be removed: %2.").arg(font.name).arg(problem);
        root.readOwn();
    }

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "fonts.own") {
                root.own = Fonts.parseFiles(output);
                root.ownRead = true;
            } else if (tag === "fonts.mono") {
                root.mono = ok ? Fonts.parseFamilies(output) : [];
            } else if (tag === "fonts.monoNow") {
                root.monoNow = ok ? Fonts.parseFamilies(output)[0] ?? "" : "";
            } else if (tag === "fonts.act") {
                root.readMono();
            }
        }
    }

    ActiveAgain {
        onReturned: root.readOwn()
    }

    Component.onCompleted: {
        root.readOwn();
        root.readMono();
    }

    SettingsGroup {
        visible: root.mono.length > 0
        footnote: qsTr("Every letter of these fonts has the same width. Windows of the terminal that are open change once you open them again.")

        SettingsRow {
            place: "mono"
            title: qsTr("Terminal and code")

            ComboBox {
                inline: true
                accessibleName: qsTr("Font of the terminal and of code")
                enabled: !root.system.busy("fonts.act")
                model: (root.mono.indexOf(root.monoNow) < 0 && root.monoNow !== "" ? [root.monoNow] : []).concat(root.mono).map(f => ({id: f, text: f}))
                value: root.monoNow
                onPicked: id => root.system.act("set the terminal's font", Fonts.setMono(id), "fonts.act")
            }
        }
    }

    ErrorNote {
        system: root.system
        tag: "fonts.act"
        what: qsTr("The font could not be changed")
    }

    SettingsGroup {
        caption: qsTr("Your fonts")
        footnote: qsTr("A font you add is for your account only. A font that belongs to an app or to the system is not in this list.")

        Repeater {
            model: root.own
            delegate: SettingsRow {
                id: ownFont
                required property var modelData
                title: ownFont.modelData.name
                subtitle: ownFont.modelData.file

                Button {
                    push: true
                    text: qsTr("Remove")
                    Accessible.name: qsTr("Remove %1").arg(ownFont.modelData.name)
                    onClicked: root.remove(ownFont.modelData)
                }
            }
        }

        EmptyListRow {
            visible: root.own.length === 0
            text: root.ownRead ? qsTr("You have not added any font") : qsTr("Reading your fonts…")
        }

        SettingsRow {
            place: "add"
            title: qsTr("Add a font")
            subtitle: qsTr("A .ttf or .otf file. You see it before it is installed.")

            Button {
                push: true
                text: qsTr("Choose a File…")
                Accessible.name: qsTr("Choose a font file")
                onClicked: files.open()
            }
        }
    }

    StateMessage {
        visible: root.note !== ""
        x: Tokens.spacingMd
        width: parent ? parent.width - 2 * Tokens.spacingMd : implicitWidth
        leading: true
        alert: root.noteAlert
        text: root.note
    }

    SettingsGroup {
        SettingsRow {
            navigation: true
            title: qsTr("All fonts on this computer")
            onClicked: root.allFontsRequested()
        }
    }

    FileDialog {
        id: files
        title: qsTr("Choose a font file")
        nameFilters: [qsTr("Fonts (*.ttf *.otf *.ttc *.otc)")]
        onAccepted: root.fontRequested(System.localPath(files.selectedFile))
    }

    DevNote {
        system: root.system
    }
}
