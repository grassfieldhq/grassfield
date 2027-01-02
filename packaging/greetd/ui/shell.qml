pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.I18n
import Grassfield.Ui
import "Login.js" as Logic

// Grassfield's login screen (ADR-0071). greetd runs Hyprland as the `greeter` user with the greeter's own Lua config, which runs
// `quickshell --path /usr/share/grassfield/greeter/ui/shell.qml`. This file reads what the launcher exported, owns the
// conversation with greetd (Login.qml), the five fixed commands of the greeter and the names of the keyboard layouts, and draws
// one GreeterScreen per output.
//
// The environment (set by packaging/greetd/greeter, never trusted beyond display and one validated login name):
//   GRASSFIELD_GREETER_USER        the login name greetd authenticates;
//   GRASSFIELD_GREETER_NAME        the name drawn for it (GECOS), the login name when empty;
//   GRASSFIELD_GREETER_ACCOUNTS    the person accounts, "login:Full Name" lines (Logic.accounts validates them): two or more and
//                                  the screen starts with the account picker (owner decision Q-31, ADR-0071 A-14);
//   GRASSFIELD_GREETER_LANGUAGES   the language each account chose, "login:fr_FR" lines (Logic.languages): the screen changes to it
//                                  with the account; without one it speaks LANG;
//   GRASSFIELD_GREETER_XKBNAMES    the layouts' names in those languages (Logic.layoutTitles);
//   GRASSFIELD_GREETER_XKBLAYOUT   the keyboard layouts, a comma list in the order of Hyprland's kb_layout; the VARIANT list likewise;
//   GRASSFIELD_GREETER_OUTPUT      a test hook, read only in a dev run (GRASSFIELD_DEV=1 and GRASSFIELD_SESSION not 1, ADR-0019;
//                                  the greeter user has neither): the output name that carries the field (default: the first output).
// GREETD_SOCK (greetd) is read by Quickshell's Greetd service; LANG picks the language (Grassfield.I18n's catalog, system paths;
// its GRASSFIELD_TRANSLATIONS_DIR is honoured in a dev run only, by the same rule).
ShellRoot {
    id: root

    // Instantiates the Translator first: it installs the catalog for LANG from /usr/share/grassfield/translations.
    readonly property string language: Translator.language

    // A dev run (ADR-0019's one run-mode predicate): only then does a test hook count.
    readonly property bool devRun: Quickshell.env("GRASSFIELD_DEV") === "1" && Quickshell.env("GRASSFIELD_SESSION") !== "1"
    readonly property string user: Quickshell.env("GRASSFIELD_GREETER_USER") ?? ""
    readonly property string displayName: (Quickshell.env("GRASSFIELD_GREETER_NAME") ?? "") !== "" ? Quickshell.env("GRASSFIELD_GREETER_NAME") : root.user
    // The picker's accounts, validated; with fewer than two there is no picker and the launcher's account is the one, as before.
    readonly property var accountList: Logic.accounts(Quickshell.env("GRASSFIELD_GREETER_ACCOUNTS") ?? "")
    // The language of each account, and the one the screen started in: the account's once it is chosen, back to it at the picker.
    readonly property var languages: Logic.languages(Quickshell.env("GRASSFIELD_GREETER_LANGUAGES") ?? "")
    property string firstLanguage: ""
    readonly property var layoutTitles: Logic.layoutTitles(Quickshell.env("GRASSFIELD_GREETER_XKBNAMES") ?? "", root.language)
    readonly property var layoutEntries: Logic.layouts(Quickshell.env("GRASSFIELD_GREETER_XKBLAYOUT") ?? "", Quickshell.env("GRASSFIELD_GREETER_XKBVARIANT") ?? "")
    // The output that carries the account and the field: the first one the compositor lists, or, in a dev run only, the one named
    // here (the nested session has two outputs and the capture reads one; production never reads it).
    readonly property string formOutput: root.devRun ? (Quickshell.env("GRASSFIELD_GREETER_OUTPUT") ?? "") : ""
    // Hyprland starts on the first layout of its kb_layout list.
    property int layoutIndex: 0
    // XKB's own names of the layouts and variants ("us" -> "English (US)"), read once from the rules XKB ships (xkeyboard-config,
    // world-readable, installed with Hyprland's libxkbcommon); {} until read or when unreadable: the button then shows the code.
    property var layoutNames: ({})

    // The greeter has no settings file and no appearance: the dark palette and the Reduce Motion form, always (a greeter that
    // shook the field or slid a panel would do it for every person at every boot, with no way to say no).
    Component.onCompleted: {
        root.firstLanguage = Translator.language;
        Appearance.dark = true;
        Appearance.reduceMotion = true;
    }

    function cycleLayout(): void {
        root.layoutIndex = Logic.nextIndex(root.layoutIndex, root.layoutEntries.length);
        switchLayout.command = ["hyprctl", "switchxkblayout", "all", String(root.layoutIndex)];
        switchLayout.running = false;
        switchLayout.running = true;
    }

    // The greeter's processes, each one fixed argv that nothing typed or exported reaches. Hyprland's own layout switch: the index
    // is a number this file computes.
    Process {
        id: switchLayout
    }

    // Restart and Shut Down, at the foot of the login screen: logind decides (polkit's org.freedesktop.login1.reboot and power-off,
    // allowed to the active session's user, the greeter's on its seat). Never while somebody's session is open (ADR-0096: it would end
    // with its unsaved work, and nobody has said who they are here): 49-grassfield-login-screen.rules refuses it to the greeter, and the
    // two buttons are not offered (`power`). A refused one asks again whether they are.
    Process {
        id: reboot
        command: ["systemctl", "reboot"]
        // qmllint disable signal-handler-parameters
        onExited: root.askPower()
        // qmllint enable signal-handler-parameters
    }

    Process {
        id: powerOff
        command: ["systemctl", "poweroff"]
        // qmllint disable signal-handler-parameters
        onExited: root.askPower()
        // qmllint enable signal-handler-parameters
    }

    // Whether this screen may switch the computer off, in logind's own words: "" (not known yet: neither button), "no" (somebody's
    // session is open: the foot says so) or "yes" (any other answer, and none at all: logind still decides at the press). Asked at the
    // start and each time a session opens or ends.
    property string power: ""
    function askPower(): void {
        if (mayPowerOff.running)
            askAgain.restart();
        else
            mayPowerOff.running = true;
    }

    Process {
        id: mayPowerOff
        running: true
        command: ["busctl", "--system", "--timeout=5", "call", "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "CanPowerOff"]
        stdout: StdioCollector {
            onStreamFinished: root.power = Logic.powerAnswer(text)
        }
    }

    Timer {
        id: askAgain
        interval: Logic.POWER_ASK_MS
        onTriggered: root.askPower()
    }

    // logind's sessions, opening and ending (it dies with this process: setpriv).
    Process {
        id: sessions
        running: true
        command: ["setpriv", "--pdeathsig", "TERM", "--", "gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1", "--object-path", "/org/freedesktop/login1"]
        stdout: SplitParser {
            onRead: line => {
                if (Logic.sessionsChanged(line))
                    askAgain.restart();
            }
        }
    }

    // The layout names: read-only, one fixed path of xkeyboard-config.
    FileView {
        id: xkbRules
        path: "/usr/share/X11/xkb/rules/evdev.lst"
        printErrors: false
        onLoaded: root.layoutNames = Logic.xkbNames(xkbRules.text())
    }

    Login {
        id: conversation
        accounts: root.accountList
        leaveMs: Appearance.duration(Tokens.lockFadeOutMs)
        // Several accounts: none until the picker's choice (Login.choose); one: the launcher's.
        user: root.accountList.length > 1 ? "" : root.user
        shownName: root.accountList.length > 1 ? "" : root.displayName
        onUserChanged: {
            if (root.firstLanguage !== "")
                Translator.language = root.languages[conversation.user] ?? root.firstLanguage;
        }
    }

    Variants {
        model: Quickshell.screens

        GreeterScreen {
            required property var modelData
            screen: modelData
            login: conversation
            shownName: conversation.shownName
            defaultAccount: Logic.defaultIndex(root.accountList, root.user)
            primary: root.formOutput !== "" ? modelData.name === root.formOutput : Quickshell.screens.length > 0 && Quickshell.screens[0].name === modelData.name
            layoutEntries: root.layoutEntries
            layoutIndex: root.layoutIndex
            layoutNames: root.layoutNames
            layoutTitles: root.layoutTitles
            power: root.power
            onCycleLayout: root.cycleLayout()
            onRestart: reboot.running = true
            onShutDown: powerOff.running = true
        }
    }
}
