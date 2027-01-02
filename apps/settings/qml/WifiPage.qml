pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "System.js" as System

// Wi-Fi (docs/audits/settings-parity-2026-10-26.md § Wi-Fi): a header group (the switch, then the
// current network with Details…), Known Network (the saved networks in range, the current one checked) and Other Networks
// (with a spinner while it scans). NetworkManager over D-Bus: read as one JSON state (`wifi.state`; `net.state` once, when
// Details… is asked for), acted on only through SystemService, so never in a dev session. A click joins a network: a known one with its
// profile, an open one at once, a secured one after its password (WifiPasswordSheet, through Main.qml), one that asks for an account
// (802.1X) after its form, as a network that hides its name (Join Another Network…: JoinNetworkSheet); on the network in use it opens
// its details, whose Disconnect is a button (U11). The (…) menu has Connect or Disconnect, Details… and Forget This Network….
// A network with a sign-in page of its own (a captive portal) says so, with a button that opens the page (U8). A failed action shows its reason under the lists (ErrorNote); a
// NetworkManager that does not answer shows the footnote. A join that failed says why under the network that was clicked, a form
// (joinOther) opens again filled in (joinFailed).
SettingsPage {
    id: root

    required property var backend
    required property var system

    // Main.qml opens the sheets and hands the answers back (join, forget).
    signal passwordRequested(var net)
    signal forgetRequested(var net)
    signal detailsRequested(var net, var device)
    // A network that asks for an account (`net`), or one that hides its name (null).
    signal accountRequested(var net)
    // A join by the form failed: `net` as `joinOther` got it, and why.
    signal joinFailed(var net, string reason)

    title: qsTr("Wi-Fi")
    headingDetail: qsTr("Connect this computer to the internet without a cable. Turn on Wi-Fi, then choose a network to join.")

    // null: unknown or NetworkManager not answering.
    property var radio: null
    property bool answered: false
    // A reading is on its way (the timer does not ask again meanwhile: a slow service would stack readings until the
    // Backend's queue refuses those of every other pane), and how many readings in a row brought no answer: the first keeps
    // what was read (one timeout must not empty the pane), the second says the service is not there.
    property bool asking: false
    // The system bus said something changed while a reading was on its way: read once more after it.
    property bool stale: false
    property int misses: 0
    property var networks: []
    // SSID hex -> UUID of the first saved profile with that SSID.
    property var known: ({})
    property var device: null
    // The network whose Details… were asked for, until `net.state` answers.
    property var detailsNet: null
    // Key of the network being joined, until the action ends; the form's network, when the form asked for it.
    property string pending: ""
    property var pendingForm: null
    property string lastReason: ""
    // The last join that failed: {key, at (ms)}, null once a network is joined or something else is tried.
    property var failure: null
    // A scan was asked for a moment ago (the spinner beside Other Networks).
    property bool scanning: false
    // The network answers with its sign-in page (a captive portal): no internet until the person signed in there.
    property bool signIn: false
    // Why a click did nothing (a WEP network, a name that is not text).
    property string notice: ""

    readonly property var current: root.networks.find(n => n.active) ?? null
    // NetworkManager has the network up; before that the access point it tries is only being joined.
    readonly property bool connected: root.device !== null && root.device.connected === true
    // The reason of the failed join, said under its network while that row is there.
    readonly property string failureText: root.failure !== null && root.system.errors["wifi.act"] !== undefined && root.system.errors["wifi.act"] !== root.system.busyMark
        ? (root.system.errors["wifi.act"] === "-" ? qsTr("Not joined") : qsTr("Not joined: %1").arg(root.system.errors["wifi.act"])) : ""
    readonly property bool failureOnRow: root.failureText !== "" && root.networks.some(n => n.key === root.failure.key) && (root.system.details["wifi.act"] ?? "") === ""
    readonly property bool available: root.radio !== null
    readonly property bool listsShown: root.available && root.radio === true && root.device !== null

    // The rows of the two lists, keyed by SSID + security: a refresh updates, inserts and removes rows in place.
    ListModel {
        id: knownModel
    }
    ListModel {
        id: otherModel
    }

    function setNetworks(list: var): void {
        root.networks = list;
        const sections = System.wifiSections(list, root.known);
        System.syncModel(knownModel, sections.known, "key");
        System.syncModel(otherModel, sections.other, "key");
    }

    function setState(state: var): void {
        root.radio = state ? state.radio : null;
        root.device = state ? state.device : null;
        root.known = state ? state.known : {};
        root.signIn = state ? state.signIn : false;
        root.setNetworks(state ? state.networks : []);
        root.answered = true;
        // A network is joined, however it was: the note of the join that failed goes (audit 2, A2a-06), once there was time to read it
        // when it is another network (NetworkManager goes back to a known one by itself within seconds).
        if (root.connected && root.failure !== null && !root.system.busy("wifi.act")
                && ((root.current !== null && root.current.key === root.failure.key) || Date.now() - root.failure.at > Tokens.settingsWifiRescanMs)) {
            root.failure = null;
            root.system.clearError("wifi.act");
        }
    }

    // The row's fields as the plain network object the helpers take.
    function netOf(row: var): var {
        return {key: row.key, hex: row.hex, ssid: row.ssid, label: row.label, strength: row.strength, security: row.security, secured: row.secured,
            enterprise: row.enterprise, active: row.active, valid: row.valid};
    }

    function refresh(): void {
        root.asking = true;
        root.system.queryBus("wifi.state", "wifi.state");
    }

    // Details…: the addresses, band and link rate are read then (`net.state`), and the sheet opens with them.
    function showDetails(net: var): void {
        root.detailsNet = net;
        root.system.queryBus("net.state", "wifi.details");
    }

    function scan(): void {
        // NetworkManager scans on its own too; never in a dev session. Best effort and silent.
        if (root.system.dev || root.radio !== true)
            return;
        if (root.system.act("wifi scan", System.wifiScan(), "wifi.scan")) {
            root.scanning = true;
            scanDone.restart();
        }
    }

    // True when the join started.
    function startJoin(net: var, spec: var): bool {
        root.notice = "";
        // Refused while another join still runs (one privileged change at a time): that join keeps its "Connecting…".
        const running = root.pending;
        root.pending = net.key;
        if (!root.system.act("wifi join", spec, "wifi.act")) {
            root.pending = running;
            return false;
        }
        root.failure = null;
        return true;
    }

    // A click on a row: join it; the network in use shows its details, and stays joined.
    function activate(net: var): void {
        root.notice = "";
        switch (System.wifiClickKind(net, root.known)) {
        case "current":
            root.showDetails(net);
            break;
        case "known":
            root.startJoin(net, System.wifiConnectKnown(root.known[net.hex]));
            break;
        case "open":
            root.startJoin(net, net.valid ? System.wifiConnectOpen(net.ssid) : null);
            break;
        case "password":
            if (net.valid)
                root.passwordRequested(net);
            else
                root.notice = qsTr("“%1” cannot be joined from here: its name is not plain text.").arg(net.label);
            break;
        case "account":
            if (net.valid)
                root.accountRequested(net);
            else
                root.notice = qsTr("“%1” cannot be joined from here: its name is not plain text.").arg(net.label);
            break;
        case "unsupported":
            root.notice = qsTr("“%1” uses WEP, which is not secure: Grassfield does not join it.").arg(net.label);
            break;
        }
    }

    // WifiPasswordSheet's answer.
    function join(net: var, psk: string): void {
        root.startJoin(net, System.wifiConnectSecure(net.ssid, psk));
    }

    // JoinNetworkSheet's answer: a network that hides its name, or one with an account.
    function joinOther(net: var, spec: var): void {
        if (root.startJoin(net, spec))
            root.pendingForm = net;
    }

    // The network's sign-in page: any plain http address leads there (the shell opens the same, Connectivity.signInPage).
    function openSignIn(): void {
        root.backend.act(qsTr("Open a link"), ["xdg-open", "http://ping.archlinux.org/nm-check.txt"], "wifi.signIn");
    }

    function disconnect(): void {
        root.system.act("wifi disconnect", System.wifiDisconnect(root.device ? root.device.name : ""), "wifi.act");
    }

    // ForgetNetworkSheet's answer: the saved profile of that network goes.
    function forget(net: var): void {
        root.system.act("wifi forget", System.wifiForget(root.known[net.hex]), "wifi.act");
    }

    // The (…) menu of a row.
    function menuFor(net: var): var {
        const items = [];
        if (net.active) {
            items.push({id: "disconnect", text: qsTr("Disconnect")});
            items.push({id: "details", text: qsTr("Details…")});
        } else {
            const kind = System.wifiClickKind(net, root.known);
            items.push({id: "connect", text: qsTr("Connect"), enabled: kind === "known" || kind === "open" || kind === "password" || kind === "account"});
        }
        if (root.known[net.hex] !== undefined) {
            items.push({separator: true});
            items.push({id: "forget", text: qsTr("Forget This Network…")});
        }
        return items;
    }

    function menuChosen(net: var, id: string): void {
        if (id === "connect")
            root.activate(net);
        else if (id === "disconnect")
            root.disconnect();
        else if (id === "details")
            root.showDetails(net);
        else if (id === "forget")
            root.forgetRequested(net);
    }

    // What assistive technology says after a network's name.
    function subtitleOf(net: var): string {
        if (root.pending === net.key)
            return qsTr("Connecting…");
        if (net.active)
            return root.connected ? qsTr("Connected") : qsTr("Connecting…");
        if (root.failureOnRow && root.failure.key === net.key)
            return root.failureText;
        switch (System.wifiClickKind(net, root.known)) {
        case "known":
            return qsTr("Known network");
        case "account":
            return qsTr("Asks for an account");
        case "unsupported":
            return qsTr("WEP, not joined");
        }
        return "";
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        // A change on the system bus (Backend.busChanged, coalesced there): read again; a reading on its way reads once more after.
        function onBusChanged(what: string): void {
            if (what === "nm") {
                if (!root.asking)
                    root.refresh();
                else
                    root.stale = true;
            }
        }

        // Just before finished: the written reason, for the form that asks again.
        function onFailed(tag: string, reason: string): void {
            if (tag === "wifi.act")
                root.lastReason = reason;
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            switch (tag) {
            case "wifi.state":
                root.asking = false;
                if (root.stale) {
                    root.stale = false;
                    root.refresh();
                }
                if (!ok && root.answered && root.misses < 1) {
                    root.misses++;
                    break;
                }
                root.misses = ok ? 0 : root.misses;
                root.setState(ok ? System.parseWifiState(output) : null);
                break;
            case "wifi.details":
                if (root.detailsNet !== null) {
                    // Without an answer the sheet still shows the network and its security.
                    const st = ok ? System.parseNetState(output) : null;
                    const net = root.detailsNet;
                    root.detailsNet = null;
                    root.detailsRequested(net, st ? (st.devices.find(d => d.type === "wifi") ?? null) : null);
                }
                break;
            case "wifi.act":
                // The switch or Disconnect answered while a join still runs: that join keeps its "Connecting…".
                if (!root.system.busy("wifi.act")) {
                    const form = root.pendingForm;
                    const key = root.pending;
                    root.pending = "";
                    root.pendingForm = null;
                    // Only a join has a network waiting: a switch or Disconnect that failed is the note's.
                    root.failure = !ok && (key !== "" || form !== null) ? {key: key, at: Date.now()} : null;
                    if (!ok && form !== null)
                        root.joinFailed(form, root.lastReason);
                }
                root.refresh();
                break;
            }
        }
    }

    // A poll only while the system bus's change signals are not followed (Backend.followBus: no bus, a test's backend).
    Timer {
        interval: Tokens.settingsSystemRefreshMs
        running: root.backend.busSignals !== true
        repeat: true
        onTriggered: {
            if (!root.asking)
                root.refresh();
        }
    }

    // Scanning goes on while the pane is open, so the list stays current.
    Timer {
        interval: Tokens.settingsWifiRescanMs
        running: root.listsShown
        repeat: true
        onTriggered: root.scan()
    }

    Timer {
        id: scanDone
        interval: Tokens.settingsWifiScanMs
        onTriggered: root.scanning = false
    }

    Component.onCompleted: {
        if (typeof root.backend.followBus === "function")
            root.backend.followBus("nm");
        root.refresh();
        // Ask for a fresh scan when the pane opens (the radio is not known yet: NetworkManager ignores a scan with the radio off).
        if (!root.system.dev && root.system.act("wifi scan", System.wifiScan(), "wifi.scan")) {
            root.scanning = true;
            scanDone.restart();
        }
    }

    ServiceNote {
        visible: root.answered && (!root.available || root.device === null)
        text: root.available ? qsTr("No Wi-Fi hardware was found.") : qsTr("Wi-Fi is not available: the network service does not answer.")
    }

    SettingsGroup {
        SettingsRow {
            title: qsTr("Wi-Fi")
            symbol: "wifi-3"
            Toggle {
                // Without a card the radio's state means nothing: off and off limits, as Bluetooth's without an adapter.
                accessibleName: qsTr("Wi-Fi")
                enabled: root.available && root.device !== null
                checked: root.radio === true && root.device !== null
                onToggled: c => root.system.act("wifi " + (c ? "on" : "off"), System.wifiRadio(c), "wifi.act")
            }
        }

        CurrentNetworkRow {
            visible: root.listsShown && root.current !== null
            name: root.current ? root.current.label : ""
            status: !root.connected ? qsTr("Connecting…") : root.signIn ? qsTr("This network wants you to sign in. No internet until then.") : qsTr("Connected")
            joining: !root.connected
            signIn: root.connected && root.signIn
            onSignInRequested: root.openSignIn()
            secured: root.current ? root.current.secured : false
            strength: root.current ? root.current.strength : 0
            onDetailsRequested: root.showDetails(root.current)
        }
    }

    SettingsGroup {
        visible: root.listsShown && knownModel.count > 0
        caption: knownModel.count === 1 ? qsTr("Known Network") : qsTr("Known Networks")

        Repeater {
            model: knownModel

            delegate: NetworkRow {
                id: knownRow

                required property string key
                required property string hex
                required property string ssid
                required property string label
                required property int strength
                required property string security
                required secured
                required property bool enterprise
                required property bool active
                required property bool valid

                readonly property var net: root.netOf(knownRow)

                title: knownRow.label
                accessibleDetail: root.subtitleOf(knownRow.net)
                failure: root.failureOnRow && root.failure.key === knownRow.key ? root.failureText : ""
                signalGlyph: System.wifiGlyph(knownRow.strength)
                checked: knownRow.active && root.connected
                busy: root.pending === knownRow.key || (knownRow.active && !root.connected)
                menuItems: root.menuFor(knownRow.net)
                onActivated: root.activate(knownRow.net)
                onMenuChosen: id => root.menuChosen(knownRow.net, id)
            }
        }
    }

    SettingsGroup {
        visible: root.listsShown
        caption: qsTr("Other Networks")
        busy: root.scanning
        footnote: root.notice

        Repeater {
            model: otherModel

            delegate: NetworkRow {
                id: otherRow

                required property string key
                required property string hex
                required property string ssid
                required property string label
                required property int strength
                required property string security
                required secured
                required property bool enterprise
                required property bool active
                required property bool valid

                readonly property var net: root.netOf(otherRow)

                title: otherRow.label
                accessibleDetail: root.subtitleOf(otherRow.net)
                failure: root.failureOnRow && root.failure.key === otherRow.key ? root.failureText : ""
                signalGlyph: System.wifiGlyph(otherRow.strength)
                busy: root.pending === otherRow.key
                menuItems: root.menuFor(otherRow.net)
                onActivated: root.activate(otherRow.net)
                onMenuChosen: id => root.menuChosen(otherRow.net, id)
            }
        }

        EmptyListRow {
            visible: otherModel.count === 0
            text: root.scanning ? qsTr("Looking for networks…") : qsTr("No other networks found")
        }

        SettingsRow {
            objectName: "joinAnother"
            title: qsTr("Join Another Network…")
            subtitle: qsTr("For a network that does not show its name")
            activatable: true
            onClicked: root.accountRequested(null)
        }
    }

    ErrorNote {
        system: root.system
        tag: "wifi.act"
        what: qsTr("The Wi-Fi change could not be made")
        elsewhere: root.failureOnRow
    }

    DevNote {
        system: root.system
    }
}
