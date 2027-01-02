pragma Singleton
import qs.lib
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Grassfield.Ui
import "Airplane.js" as Airplane
import "../overlay/controlcenter/Model.js" as Model // layering-exception: GF-087

// Connectivity summary for the menu bar (NetworkManager through Quickshell.Networking).
Singleton {
    id: root

    // Visual-test fixture (GRASSFIELD_DEV and GRASSFIELD_VISUAL_FIXTURES): one fake Wi-Fi network, Wi-Fi on.
    readonly property bool fixture: VisualFixtures.active
    readonly property var fixtureNet: ({name: VisualFixtures.network, signalStrength: 0.9, connected: true})

    readonly property bool available: fixture || Networking.backend === NetworkBackendType.NetworkManager
    readonly property var devices: Networking.devices ? Networking.devices.values : []

    // NetworkManager says the network is fully usable (connectivity Full), or says nothing because its connectivity check is
    // off (Unknown) while a link is up, or there is no NetworkManager backend to ask: then there is nothing to wait for and
    // a user of the network just tries (online wallpaper, ADR-0016 step 2). Portal, Limited and None are not usable.
    readonly property bool fullyConnected: {
        if (fixture || !available)
            return true;
        const c = Networking.connectivity;
        return c === NetworkConnectivity.Full || (c === NetworkConnectivity.Unknown && (wiredConnected || wifiConnected !== null));
    }
    readonly property bool wifiEnabled: fixture || Networking.wifiEnabled

    function deviceOfType(type: int): var {
        for (let i = 0; i < devices.length; i++) {
            if (devices[i].type === type)
                return devices[i];
        }
        return null;
    }

    readonly property var wifiDevice: fixture ? ({scannerEnabled: false, networks: null}) : deviceOfType(DeviceType.Wifi)
    readonly property var wiredDevice: fixture ? null : deviceOfType(DeviceType.Wired)
    readonly property bool wiredConnected: wiredDevice !== null && wiredDevice.connected

    // The Wi-Fi network this machine is connected to, or null.
    readonly property var wifiConnected: {
        if (fixture)
            return fixtureNet;
        const nets = wifiDevice && wifiDevice.networks ? wifiDevice.networks.values : [];
        for (let i = 0; i < nets.length; i++) {
            if (nets[i].connected)
                return nets[i];
        }
        return null;
    }

    // The network's glyph (the menu bar's item): the cable's while it carries the connection, else the Wi-Fi's.
    readonly property string iconName: wiredConnected ? "network-wired" : wifiIconName
    // The Wi-Fi's own glyph (its tile): the state of the radio alone, whatever the cable does (A4-21).
    readonly property string wifiIconName: {
        if (!wifiEnabled || wifiDevice === null)
            return "wifi-off";
        if (wifiConnected === null)
            return "wifi-off";
        const s = wifiConnected.signalStrength;
        return s < 0.34 ? "wifi-1" : (s < 0.67 ? "wifi-2" : "wifi-3");
    }

    // The network has a page of its own between this computer and the internet (a café, a hotel, a station): NetworkManager's
    // check got that page instead of its answer. Said in the menu, in Quick Settings and, once per network joined, by a notification
    // whose click opens the page.
    readonly property bool signInNeeded: !fixture && available && Networking.connectivity === NetworkConnectivity.Portal
    readonly property string networkName: wifiConnected && !wiredConnected ? wifiConnected.name : ""
    // The page itself is not known: the network answers any plain http address with it. This one is the address Arch's
    // NetworkManager asks for its check (its 20-connectivity.conf), so opening it asks nobody new. Settings opens the same.
    readonly property string signInPage: "http://ping.archlinux.org/nm-check.txt"
    function openSignIn(): void {
        if (!guarded("network sign-in page"))
            Apps.openDetached(["xdg-open", root.signInPage]);
    }

    // The check answers Portal for a moment on some networks while they come up: said once it holds.
    Timer {
        interval: Tokens.quicksettingsSignInSettleMs
        running: root.signInNeeded
        onTriggered: {
            if (root.guarded("sign-in notification"))
                return;
            const title = root.networkName !== "" ? qsTr("“%1” needs you to sign in").arg(root.networkName) : qsTr("This network needs you to sign in");
            signInNotice.command = Model.signInNotice(title, qsTr("You have no internet until then. Click to open the network’s page."), qsTranslate("Connectivity", "Open"));
            signInNotice.running = true;
        }
    }

    // The notification, as any app sends one (libnotify, the session helpers' own): it waits in the Feed, and says which of its
    // actions was taken. Signed in, or gone to another network, it goes.
    Process {
        id: signInNotice
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.signInNeeded && text.trim() === "default")
                    root.openSignIn();
            }
        }
    }
    // SIGINT: notify-send closes what it sent, then ends.
    onSignInNeededChanged: {
        if (!root.signInNeeded && signInNotice.running)
            signInNotice.signal(2);
    }

    readonly property string description: {
        if (signInNeeded)
            return qsTr("Sign-in needed");
        if (wiredConnected)
            return qsTr("Wired connection");
        if (!wifiEnabled)
            return qsTr("Wi-Fi is off");
        if (wifiConnected)
            return qsTr("Connected to %1").arg(wifiConnected.name);
        return qsTranslate("Connectivity", "Not connected");
    }

    // Every radio change goes through the dev guard, whoever calls it (menu bar, Control Center).
    function setWifiEnabled(on: bool): void {
        if (guarded("wifi " + (on ? "on" : "off")))
            return;
        Networking.wifiEnabled = on;
    }

    // A GRASSFIELD_DEV session runs on the owner's machine: radio and connection changes are
    // never executed there (the Control Center shows a "dev: not applied" note instead).
    readonly property bool devSession: Mode.dev
    signal devSuppressed(string what)

    function guarded(what: string): bool {
        if (!devSession)
            return false;
        console.info("dev guard: " + what + " suppressed");
        devSuppressed(what);
        return true;
    }

    // The Control Center's Wi-Fi list is on screen (setScanning): the rows below are built only then. A binding is evaluated
    // whether or not anything reads it, and the rows read every scanned network's signal strength: without this, every
    // strength change of any network around rebuilt and sorted them all day for no reader (audit fluidity note).
    property bool listing: false
    readonly property var noNetworks: []

    // Scan results as rows for the Control Center (sorted, deduplicated; see Model.sortNetworks); [] while no list is shown.
    readonly property var networks: {
        if (!root.listing)
            return root.noNetworks;
        if (fixture)
            return [{name: fixtureNet.name, strength: fixtureNet.signalStrength, secured: true, enterprise: false, connected: true, known: true, connecting: false, net: null}];
        const nets = wifiDevice && wifiDevice.networks ? wifiDevice.networks.values : [];
        const rows = [];
        for (let i = 0; i < nets.length; i++) {
            const n = nets[i];
            const sec = n.security;
            rows.push({
                name: n.name,
                strength: n.signalStrength,
                secured: sec !== WifiSecurityType.Open && sec !== WifiSecurityType.Owe,
                enterprise: sec === WifiSecurityType.Wpa2Eap || sec === WifiSecurityType.WpaEap,
                connected: n.connected,
                known: n.known,
                connecting: n.state === ConnectionState.Connecting,
                net: n
            });
        }
        return Model.sortNetworks(rows);
    }

    // scannerEnabled lives on the shared WifiDevice: the Control Center sets it while Wi-Fi is expanded.
    function setScanning(on: bool): void {
        root.listing = on;
        if (wifiDevice)
            wifiDevice.scannerEnabled = on;
    }

    function toggleWifi(on: bool): void {
        setWifiEnabled(on);
    }

    // row: an entry of `networks`. Returns the action (see Model.networkAction); "details", "password" and "signin" are left to
    // the UI.
    function activate(row: var): string {
        const action = Model.networkAction(row);
        if (action === "connect" && !guarded("wifi connect"))
            row.net.connect();
        return action;
    }

    // The Disconnect button of the network in use.
    function disconnect(row: var): void {
        if (!guarded("wifi disconnect"))
            row.net.disconnect();
    }

    // Airplane mode (REQ-QS-CC3): an rfkill soft block of Wi-Fi, Bluetooth and cellular (Rfkill.qml; no root, /dev/rfkill is
    // opened through the session's uaccess ACL). NetworkManager and BlueZ follow the block. When rfkill is not usable
    // (no /dev/rfkill, not writable, no rfkill tool) the state is derived from the services' power switches and
    // switching them is the fallback; `airplaneNote` then says why (shown once per use, and logged).
    // Airplane Mode is its own state: `airplaneState` {on, restore} is set by setAirplane, persisted in
    // $stateDir/airplane.json and read back at start. On remembers the radios that were on, off restores exactly those; Wi-Fi
    // off alone is not Airplane Mode (Airplane.js).
    property var airplaneState: Airplane.end()
    readonly property bool rfkillMode: Rfkill.known
    readonly property var radiosNow: rfkillMode ? Airplane.radiosFromRfkill(Rfkill.devices) : Airplane.radiosFromServices(wifiDevice !== null ? wifiEnabled : null, BluetoothState.available ? BluetoothState.enabled : null)
    readonly property bool airplane: Airplane.reconcile(airplaneState, radiosNow).on
    readonly property bool airplaneAvailable: rfkillMode || wifiDevice !== null || BluetoothState.available
    readonly property string airplaneFile: stateDir + "/airplane.json"
    readonly property string stateDir: Mode.stateDir

    // Written 0600 in a 0700 directory (the repo convention for state files).
    function saveAirplane(state: var): void {
        airplaneState = state;
        const argv = ["sh", Quickshell.shellPath("services/write-private.sh"), stateDir, airplaneFile, Airplane.serialize(state)];
        // A write still running is left to end (starting it again would do nothing): this one follows it, the last state winning.
        if (airplaneWriter.running) {
            airplaneWriter.next = argv;
            return;
        }
        airplaneWriter.command = argv;
        airplaneWriter.running = true;
    }

    // A persisted "on" that no longer matches the radios is erased, not just hidden: it is checked at start (after the radios were
    // read) and whenever a radio changes, except for a moment after Airplane Mode was just switched on or at start (the
    // radios have not followed yet), and again when that moment ends (a failed block leaves nothing behind).
    property bool airplaneSettling: true
    function settleAirplane(): void {
        if (!airplaneSettling && Airplane.shouldClear(airplaneState, radiosNow))
            saveAirplane(Airplane.end());
    }
    onRadiosNowChanged: settleAirplane()

    Timer {
        id: airplaneSettle
        running: true
        interval: Tokens.quicksettingsAirplaneSettleMs
        onTriggered: {
            root.airplaneSettling = false;
            root.settleAirplane();
        }
    }

    FileView {
        id: airplaneReader
        path: root.airplaneFile
        printErrors: false
        onLoaded: {
            root.airplaneState = Airplane.parse(text());
            root.settleAirplane();
        }
    }

    Process {
        id: airplaneWriter
        // The write asked while one was running (null: none), started when that one is gone.
        property var next: null
        onRunningChanged: {
            if (!running && next !== null) {
                command = next;
                next = null;
                running = true;
            }
        }
    }
    // What the panel says while the soft block is not used, "" while it is (or while the probe has not finished): plain words;
    // the reason itself (rfkill's) goes to the journal (UI audit 2026-12-09, section 10.6).
    readonly property string airplaneNote: Rfkill.probed && !Rfkill.usable ? qsTr("Airplane Mode turns Wi-Fi and Bluetooth off one at a time on this computer.") : ""
    signal airplaneFallback(string why)

    // Settings › Network › Airplane Mode (apps/settings, Backend::askShellAirplane) and Quick Settings' tile are one switch.
    IpcHandler {
        target: "network"

        function airplane(state: string): string {
            if (state !== "on" && state !== "off")
                return "invalid";
            if (!root.airplaneAvailable)
                return "unavailable";
            root.setAirplane(state === "on");
            return "ok";
        }
    }

    function setAirplane(on: bool): void {
        if (guarded("airplane mode " + (on ? "on" : "off") + (rfkillMode ? " (rfkill)" : "")))
            return;
        // Turning it on remembers the radios that are on now; turning it off brings back exactly those.
        const radios = radiosNow;
        const restore = on ? [] : Airplane.typesToRestore(airplaneState, radios);
        saveAirplane(on ? Airplane.begin(radios) : Airplane.end());
        airplaneSettling = true;
        airplaneSettle.restart();
        if (rfkillMode) {
            Rfkill.setBlocked(on, restore);
            return;
        }
        if (airplaneNote !== "") {
            console.info("airplane mode: rfkill soft block not used (" + Rfkill.reasonText + "); using the Wi-Fi and Bluetooth power switches");
            airplaneFallback(airplaneNote);
        }
        if (on) {
            if ("wlan" in radios)
                toggleWifi(false);
            if ("bluetooth" in radios)
                BluetoothState.setEnabled(false);
        } else {
            if (restore.indexOf("wlan") >= 0)
                toggleWifi(true);
            if (restore.indexOf("bluetooth") >= 0)
                BluetoothState.setEnabled(true);
        }
    }

    function connectWithPassword(row: var, psk: string): void {
        if (!guarded("wifi connect (password)"))
            row.net.connectWithPsk(psk);
    }
}
