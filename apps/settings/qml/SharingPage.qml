pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Setups.js" as Setups

// General > Sharing (docs/specs/settings.md, the parity inventory: the look of the other panes),
// with two services: sharing this computer's internet connection by Wi-Fi (HotspotGroup, audit 2, A11-41) and Remote Login (ADR-0045 OC-7, OC-0.7, superseding the owner decision "no Sharing pane" for exactly that):
// its switch is systemd's sshd.service, enabled and started or stopped and disabled over D-Bus (systembus.h ssh.enable; systemd
// asks polkit, Grassfield's polkit sheet asks the password). The first time, Omarchy's own setup runs instead, in its
// terminal behind a sheet that says why (TerminalSetupSheet.qml): it installs OpenSSH, opens the firewall's SSH port (Omarchy's
// firewall denies incoming connections), authorizes a key and turns password logins off; its marker file says it ran
// (Setups.FILES.sshdHardening). The state is the unit file's, read from the disk (sharing.state), and read again when
// Settings is active again. When on: "To log in to this computer remotely, type “ssh user@host”." (Omarchy's own line).
SettingsPage {
    id: root

    required property var backend
    required property var system

    // Main.qml opens the terminal sheet (TerminalSetupSheet) for Omarchy's first setup.
    signal setupRequested(string id)
    signal firewallRequested(string id, var shared)

    // The name and the password of the shared connection (HotspotSheet); `offer`: the name offered the first time, this computer's.
    signal hotspotRequested(var spot, bool start, string offer)

    function saveHotspot(name: string, password: string, start: bool): void {
        hotspot.save(name, password, start);
    }

    title: qsTr("Sharing")

    property var sharing: null
    property bool answered: false
    property string host: ""
    property bool hardened: false
    // Just switched on: systemd says "activating" for a moment, and the state read then would read as broken (audit 2, A2a-26). It is
    // read again until the server runs, or for as long as a start takes; the row says "Starting…" meanwhile.
    property bool starting: false
    property int reads: 0
    readonly property int maxReads: 10
    // The switch's action under way.
    readonly property bool busy: (root.backend.pendingActions ?? {})["sharing.act"] !== undefined
    // On when sshd starts with the computer or runs now (Setups.remoteLoginOn).
    readonly property bool on: Setups.remoteLoginOn(root.sharing)
    readonly property string sshLine: Setups.sshCommand(root.backend.userName, root.host)

    function refresh(): void {
        root.hardened = root.backend.readText(Setups.FILES.sshdHardening).exists === true;
        root.system.queryBus("sharing.state", "sharing.state");
        root.system.queryBus("host.state", "sharing.host");
    }

    Timer {
        id: again
        interval: Tokens.settingsSharingRereadMs
        onTriggered: root.system.queryBus("sharing.state", "sharing.state")
    }

    function setRemoteLogin(on: bool): void {
        const route = Setups.remoteLoginRoute(root.sharing, root.hardened, on);
        if (route === "terminal")
            root.setupRequested("sshd-setup");
        else if (route === "native") {
            root.starting = root.system.act("remote login", {op: "ssh.enable", on: on}, "sharing.act") && on;
            root.reads = 0;
        }
    }

    Component.onCompleted: root.refresh()


    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "sharing.state") {
                root.answered = true;
                root.sharing = ok ? Setups.parseSharing(output) : null;
                if (root.starting && !root.busy) {
                    root.reads++;
                    if (root.sharing === null || root.sharing.active || root.reads >= root.maxReads)
                        root.starting = false;
                    else
                        again.restart();
                }
            } else if (tag === "sharing.host") {
                if (!ok)
                    return;
                try {
                    const h = JSON.parse(output);
                    root.host = typeof h.hostname === "string" ? h.hostname : "";
                } catch (e) {
                    root.host = "";
                }
            } else if (tag === "sharing.act") {
                if (!ok)
                    root.starting = false;
                root.refresh();
            }
        }
    }

    SettingsGroup {
        footnote: !root.answered ? ""
            : root.sharing === null ? qsTr("The state of Remote Login cannot be read.")
            : root.on && root.sshLine !== "" ? qsTr("To log in to this computer remotely, type:\n%1").arg(root.sshLine)
            : qsTr("Remote Login lets people log in to this computer over SSH with a key you authorized. The first time, Omarchy sets it up in a Terminal window.")

        SettingsRow {
            title: qsTr("Remote Login")
            symbol: "remote-desktop"
            subtitle: !root.on ? "" : root.starting ? qsTr("Starting…") : !root.sharing.active ? qsTr("On, but the SSH server is not running.")
                : !root.sharing.enabled ? qsTr("Running, but not started with the computer.") : ""

            Toggle {
                accessibleName: qsTr("Remote Login")
                enabled: root.sharing !== null && !root.busy
                checked: root.on
                onToggled: c => root.setRemoteLogin(c)
            }
        }
    }

    ErrorNote {
        system: root.system
        tag: "sharing.act"
        what: qsTr("Remote Login could not be switched")
    }

    HotspotGroup {
        id: hotspot
        backend: root.backend
        system: root.system
        onSetupRequested: id => root.setupRequested(id)
        onFirewallRequested: (id, shared) => root.firewallRequested(id, shared)
        onNameRequested: (spot, start) => root.hotspotRequested(spot, start, root.host)
    }

    ErrorNote {
        system: root.system
        tag: "hotspot.act"
        what: qsTr("The connection could not be shared")
    }

    // What is not there yet, said where one looks for it (audit 2, A11-41), with what one can do meanwhile.
    SettingsGroup {
        caption: qsTr("Not Available Yet")

        HelperAppRow {
            place: "remote-desktop"
            backend: root.backend
            system: root.system
            app: "remote"
            appName: "Remmina"
            title: qsTr("This computer’s screen from another one")
            installedText: missingText
            missingText: qsTr("Nobody can see or use this screen from elsewhere yet. The other way round, Remmina, a free app, shows the screen of a Windows computer or of a server here.")
        }
        SettingsRow {
            place: "phone"
            title: qsTr("Your phone’s messages and notices")
            subtitle: qsTr("Grassfield does not show them yet. For files, LocalSend sends them between a phone and this computer.")
        }
    }

    DevNote {
        system: root.system
    }

    // The terminal closed (or the polkit sheet answered): Settings is active again.
    ActiveAgain {
        onReturned: root.refresh()
    }
}
