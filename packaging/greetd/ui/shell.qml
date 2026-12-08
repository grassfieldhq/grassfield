pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.I18n
import Grassfield.Ui
import "Login.js" as Logic

// Grassfield's login screen (ADR-0071). greetd runs Hyprland as the `greeter` user with the greeter's own Lua config, which runs
// `quickshell --path /usr/share/grassfield/greeter/ui/shell.qml`. This file reads what the launcher exported, owns the
// conversation with greetd (Login.qml) and draws one GreeterScreen per output.
//
// The environment (set by packaging/greetd/greeter, never trusted beyond display and one validated login name):
//   GRASSFIELD_GREETER_USER        the login name greetd authenticates;
//   GRASSFIELD_GREETER_NAME        the name drawn for it (GECOS), the login name when empty;
//   GRASSFIELD_GREETER_XKBLAYOUT   the keyboard layouts, a comma list in the order of Hyprland's kb_layout; the VARIANT list likewise;
//   GRASSFIELD_GREETER_OUTPUT      optional, tests only: the output name that carries the field (default: the first output).
// GREETD_SOCK (greetd) is read by Quickshell's Greetd service; LANG picks the language (Grassfield.I18n's catalog, system paths).
ShellRoot {
    id: root

    // Instantiates the Translator first: it installs the catalog for LANG from /usr/share/grassfield/translations.
    readonly property string language: Translator.language

    readonly property string user: Quickshell.env("GRASSFIELD_GREETER_USER") ?? ""
    readonly property string displayName: (Quickshell.env("GRASSFIELD_GREETER_NAME") ?? "") !== "" ? Quickshell.env("GRASSFIELD_GREETER_NAME") : root.user
    readonly property var layoutEntries: Logic.layouts(Quickshell.env("GRASSFIELD_GREETER_XKBLAYOUT") ?? "", Quickshell.env("GRASSFIELD_GREETER_XKBVARIANT") ?? "")
    // The output that carries the account and the field: the first one the compositor lists, or the one named here (a test hook:
    // the nested session has two outputs and the capture reads one; production leaves it unset).
    readonly property string formOutput: Quickshell.env("GRASSFIELD_GREETER_OUTPUT") ?? ""
    // Hyprland starts on the first layout of its kb_layout list.
    property int layoutIndex: 0

    // The greeter has no settings file and no appearance: the dark palette and the Reduce Motion form, always (a greeter that
    // shook the field or slid a panel would do it for every person at every boot, with no way to say no).
    Component.onCompleted: {
        Appearance.dark = true;
        Appearance.reduceMotion = true;
    }

    function cycleLayout(): void {
        root.layoutIndex = Logic.nextIndex(root.layoutIndex, root.layoutEntries.length);
        switchLayout.command = ["hyprctl", "switchxkblayout", "all", String(root.layoutIndex)];
        switchLayout.running = false;
        switchLayout.running = true;
    }

    // The one process of the greeter: Hyprland's own layout switch. The index is a number this file computes, not text from anywhere.
    Process {
        id: switchLayout
    }

    Login {
        id: conversation
        user: root.user
    }

    Variants {
        model: Quickshell.screens

        GreeterScreen {
            required property var modelData
            screen: modelData
            login: conversation
            shownName: root.displayName
            primary: root.formOutput !== "" ? modelData.name === root.formOutput : Quickshell.screens.length > 0 && Quickshell.screens[0].name === modelData.name
            layoutEntries: root.layoutEntries
            layoutIndex: root.layoutIndex
            onCycleLayout: root.cycleLayout()
        }
    }
}
