pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.overlay.controlcenter
import qs.services

// The network and the device in use, in Quick Settings (usage audit of 2026-12-24, U8 and U11), on the real lists and services
// (scripts/dev/test.sh: `qs -p tests/shell/network_details`, offscreen, a dev session with the visual fixtures: one Wi-Fi
// network, joined; the dev guard answers instead of the radios):
//  - a click on the network in use shows its details, and cuts nothing; a second click puts them away;
//  - Disconnect is a button of the details, and the only thing that asks for it;
//  - the same for a Bluetooth device; one that is not connected still connects on a click;
//  - closing the section puts the details away.
// Prints "network-details: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    // What the services were asked to change (the dev guard's words).
    property var asked: []

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    function childNamed(item: var, name: string): var {
        for (let i = 0; i < item.children.length; i++) {
            if (item.children[i].objectName === name)
                return item.children[i];
            const found = childNamed(item.children[i], name);
            if (found)
                return found;
        }
        return null;
    }

    Connections {
        target: Connectivity
        function onDevSuppressed(what: string): void {
            root.asked = root.asked.concat([what]);
        }
    }

    Connections {
        target: BluetoothState
        function onDevSuppressed(what: string): void {
            root.asked = root.asked.concat([what]);
        }
    }

    Window {
        visible: true
        width: 360
        height: 700

        Column {
            width: parent.width

            WifiList {
                id: wifi
                width: parent.width
            }

            BluetoothList {
                id: bluetooth
                width: parent.width
            }

            ConnectedDetails {
                id: signIn
                width: parent.width
                name: "Café"
                notice: "This network wants you to sign in before it gives you the internet."
                noticeAction: "Ouvrir la page de connexion du réseau…"
                property int asked: 0
                onNoticeRequested: signIn.asked++
            }
        }
    }

    Timer {
        interval: 400
        running: true
        onTriggered: {
            Connectivity.setScanning(true);
            const row = Connectivity.networks[0];
            root.check("the fixture network is joined", row !== undefined && row.connected);
            const details = root.childNamed(wifi, "wifiDetails");
            root.check("no details at first", details !== null && !details.visible);
            wifi.activateRow(row);
            root.check("a click shows the details", details.visible && details.name === row.name);
            root.check("the facts are words", details.facts.indexOf("Strong signal") > 0 && details.facts.indexOf("Secured") > 0);
            root.check("a click cuts nothing", root.asked.length === 0);
            root.check("no sign-in is asked for", root.childNamed(details, "detailsNotice").visible === false);
            wifi.activateRow(row);
            root.check("a second click puts them away", !details.visible);
            wifi.activateRow(row);
            root.childNamed(details, "detailsDisconnect").clicked();
            root.check("Disconnect asks for it", root.asked.join() === "wifi disconnect");
            root.check("the details go", !details.visible);
            wifi.activateRow(row);
            wifi.visible = false;
            root.check("a closed section puts the details away", wifi.detailsName === "");

            root.asked = [];
            const headphones = {name: "Headphones", paired: true, connected: true, battery: 0.8, dev: {address: "AA:BB:CC:DD:EE:FF"}};
            bluetooth.activateRow(headphones);
            root.check("a connected device is not cut", root.asked.length === 0 && bluetooth.detailsAddress === "AA:BB:CC:DD:EE:FF");
            bluetooth.activateRow(headphones);
            root.check("a second click puts its details away", bluetooth.detailsAddress === "");
            bluetooth.activateRow(Object.assign({}, headphones, {connected: false}));
            root.check("a device that is not connected connects", root.asked.join() === "bluetooth connect");

            root.asked = [];
            Connectivity.openSignIn();
            root.check("the sign-in page goes through the dev guard", root.asked.join() === "network sign-in page");
            root.check("a plain http address, or no portal could answer it", Connectivity.signInPage.startsWith("http://"));
            root.check("no sign-in needed with the fixture", !Connectivity.signInNeeded);
            root.childNamed(signIn, "detailsNotice").clicked();
            root.check("the notice has its button", signIn.asked === 1);
            // Two buttons with French words, in two lines rather than out of the panel.
            const notice = root.childNamed(signIn, "detailsNotice"), cut = root.childNamed(signIn, "detailsDisconnect");
            root.check("the buttons stay in the panel", notice.x + notice.width <= signIn.width && cut.x + cut.width <= signIn.width);
            console.log(root.failures.length === 0 ? "network-details: PASS" : "network-details: FAIL " + root.failures.join("; "));
            Qt.exit(root.failures.length === 0 ? 0 : 1);
        }
    }
}
