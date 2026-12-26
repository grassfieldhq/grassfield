pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Setups.js" as Setups
import "System.js" as System

// Sharing > Share the Connection (audit 2, A11-41): a phone, a tablet or another computer reaches the internet through this one, over
// Wi-Fi. NetworkManager does it (its "shared" access point) with a profile of this account's own: the switch, the name with the password
// (HotspotSheet, which the first use opens), who is joined when `iw` can tell, and, with Omarchy's firewall, the way for the devices to go
// through it, opened and taken away here. It never starts by itself: the switch is off again at the next start.
SettingsGroup {
    id: root

    required property var backend
    required property var system
    // System.parseHotspot, null until it was read or when NetworkManager does not answer.
    property var spot: null
    property bool answered: false
    property bool firewallOn: false
    // What our rules let through the firewall now, as ufw's own file says (Setups.sharedWays), and the way this sharing needs.
    property var ways: []
    readonly property var way: root.spot !== null && root.spot.iface !== "" && root.spot.out !== "" && root.spot.out !== root.spot.iface ? {card: root.spot.iface, out: root.spot.out} : null
    readonly property bool open: root.way !== null && root.ways.some(w => w.whole && w.card === root.way.card && w.out === root.way.out)
    // How many devices are joined, -1 when it cannot be known.
    property int guests: -1
    busy: root.system?.busy("hotspot.act") ?? false
    readonly property bool on: root.spot !== null && root.spot.state !== "disconnected"

    signal setupRequested(string id)
    // TerminalSetupSheet.openForShared.
    signal firewallRequested(string id, var shared)
    // The name and the password: `spot` as it is now, `start`: to turn sharing on once they are given.
    signal nameRequested(var spot, bool start)

    function read(): void {
        root.system.queryBus("hotspot.state", "hotspot.state");
    }

    // While a change runs the switch keeps the keyboard's focus (one that is disabled hands it on) and does nothing more.
    function turn(on: bool): void {
        if (root.busy)
            return;
        if (!on)
            root.system.act("stop sharing", System.hotspotOn(false), "hotspot.act");
        else if (!root.backend.hasCommand("dnsmasq"))
            root.setupRequested("hotspot-setup");
        else if (!root.spot.made)
            root.nameRequested(root.spot, true);
        else
            root.system.act("share the connection", System.hotspotOn(true), "hotspot.act");
    }

    // HotspotSheet's answer.
    function save(name: string, password: string, start: bool): void {
        root.system.act("share the connection", System.hotspotSet(name, password, start || root.on), "hotspot.act");
    }

    readonly property string statusText: {
        const s = root.spot;
        if (!root.answered)
            return "";
        if (s === null)
            return qsTr("The network service does not answer.");
        if (!s.available)
            return qsTr("This computer has no Wi-Fi card that can share its connection.");
        if (root.busy || s.state === "connecting")
            return qsTr("Changing…");
        if (root.on)
            return s.source === "" ? qsTr("On, but this computer has no internet to share now.")
                : root.guests > 1 ? qsTr("On. %n devices are joined.", "", root.guests) : root.guests === 1 ? qsTr("On. 1 device is joined.") : qsTr("On. Choose “%1” on the other device.").arg(s.name);
        // One card cannot be joined to a network and share it on every computer: said before, not found out after.
        if (s.sameCard)
            return qsTr("This computer reaches the internet by Wi-Fi and leaves “%1” when it shares. Plug in a cable or a phone first.").arg(s.source);
        return qsTr("Other devices use the internet of this computer by Wi-Fi.");
    }

    readonly property string waysText: root.ways.map(w => w.out !== "" ? qsTr("%1 to %2").arg(w.card).arg(w.out) : w.card).join(", ")

    caption: qsTr("Share the Connection")

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "hotspot.state") {
                root.answered = true;
                root.spot = ok ? System.parseHotspot(output) : null;
                root.firewallOn = root.spot !== null && root.spot.ufw && System.ufwEnabled(root.backend.readText("/etc/ufw/ufw.conf").text) === true;
                root.ways = Setups.sharedWays(root.backend.readText(Setups.FILES.ufwRules).text);
                const query = root.spot !== null && root.on && root.backend.hasCommand("iw") ? System.stationQuery(root.spot.iface) : null;
                if (query !== null)
                    root.backend.readOnlyQuery(query, "hotspot.guests");
                else
                    root.guests = -1;
            } else if (tag === "hotspot.guests") {
                root.guests = ok ? System.stationCount(output) : -1;
            } else if (tag === "hotspot.act") {
                root.read();
            }
        }
    }

    // Who joins and leaves is told by no signal: read again while it is on and the pane is there.
    Timer {
        interval: Tokens.settingsSystemRefreshMs
        repeat: true
        running: root.on && root.Window.active
        onTriggered: root.read()
    }

    ActiveAgain {
        onReturned: root.read()
    }

    Component.onCompleted: root.read()

    SettingsRow {
        place: "hotspot"
        title: qsTr("Wi-Fi access point")
        subtitle: root.statusText
        symbol: "wifi-3"

        Toggle {
            accessibleName: qsTr("Share the connection")
            visible: root.spot === null || root.spot.available
            enabled: root.spot !== null
            checked: root.on
            onToggled: c => root.turn(c)
        }
    }

    SettingsRow {
        visible: root.spot !== null && root.spot.available && root.spot.made
        title: qsTr("Name and password")
        valueText: root.spot?.name ?? ""

        Button {
            push: true
            enabled: !root.busy
            text: qsTr("Show or Change…")
            Accessible.name: qsTr("Show or change the name and the password")
            onClicked: root.nameRequested(root.spot, false)
        }
    }

    SettingsRow {
        visible: root.on && root.firewallOn && root.way !== null && !root.open
        title: qsTr("The devices join but have no internet?")
        subtitle: qsTr("The firewall stops them. You can let them through to “%1”.").arg(root.spot?.source ?? "")

        Button {
            push: true
            text: qsTr("Let Them Through…")
            onClicked: root.firewallRequested("hotspot-firewall", {away: root.ways, way: root.way, source: root.spot.source})
        }
    }

    // Also with sharing off, and the firewall off: the rules are there until an administrator takes them away, so the page says so.
    SettingsRow {
        visible: root.ways.length > 0
        title: qsTr("The firewall lets the shared connection through")
        subtitle: root.on ? qsTr("From %1. It stays so until you take it away.").arg(root.waysText) : qsTr("From %1, though sharing is off. Take it away if you no longer share.").arg(root.waysText)

        Button {
            push: true
            text: qsTr("Take Away…")
            Accessible.name: qsTr("Take away the way through the firewall")
            onClicked: root.firewallRequested("hotspot-firewall-off", {away: root.ways, way: null, source: ""})
        }
    }
}
