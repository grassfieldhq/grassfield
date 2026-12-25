pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "System.js" as System

// Network > a connection > Change… (audit 2, A2a-10): the IPv4 address (the network's, or a fixed one with its mask and router) and the
// DNS servers (the network's, or one's own). Apply writes them into the connection through NetworkManager and tries them at once
// (net.configure, src/systembus.h): settings the network does not take are put back with the reason; when the connection is up but the
// internet no longer answers, the sheet asks whether to keep them (a network without internet is a good reason to).
Sheet {
    id: root

    required property var backend
    required property var system

    // The device of `net.state` (System.parseNetState), as it was when the sheet opened: what Put Back writes.
    property var device: null
    property string name: ""
    // "form", "working" (NetworkManager tries the settings) or "ask" (they work, without the internet).
    property string step: "form"
    property bool manual: false
    property bool ownDns: false
    readonly property Form form: root.bodyItem as Form
    // Put Back is running: its answer closes the sheet.
    property bool restoring: false

    title: root.step === "ask" ? qsTr("Keep these settings?") : qsTr("Address and DNS servers of “%1”").arg(root.name)
    message: root.step === "ask" ? qsTr("The computer is connected, but the internet does not answer with these settings. Keep them only if this network has no internet.")
        : root.step === "working" ? (root.restoring ? qsTr("Putting the previous settings back…") : qsTr("Trying these settings… The connection stops for a few seconds.")) : ""
    confirmText: root.step === "ask" ? qsTr("Keep") : qsTr("Apply")
    cancelText: root.step === "ask" ? qsTr("Put Back") : qsTr("Cancel")
    showCancel: root.step !== "working"
    confirmEnabled: root.step !== "working"
    returnCancels: root.step === "ask"
    // The form takes no key while the settings are tried: the keyboard waits in the sheet, not in the window behind it.
    keepsKeyboard: root.step !== "form"
    onStepChanged: Qt.callLater(root.reclaimKeyboard)

    function openFor(name: string, device: var): void {
        root.name = name;
        root.device = device;
        root.step = "form";
        root.restoring = false;
        root.open();
        const f = System.networkForm(device);
        root.manual = f.manual;
        root.ownDns = f.ownDns;
        root.form.address.text = f.address;
        root.form.mask.text = f.mask;
        root.form.router.text = f.router;
        root.form.dns.text = f.dns;
    }

    function problemText(problem: string): string {
        switch (problem) {
        case "address":
            return qsTr("Type the address as four numbers, for example 192.168.1.40.");
        case "mask":
            return qsTr("Type the mask as four numbers, for example 255.255.255.0.");
        case "router":
            return qsTr("Type the router’s address as four numbers, for example 192.168.1.1.");
        case "noDns":
            return qsTr("Type at least one DNS server: a fixed address does not get one from the network.");
        case "dns":
            return qsTr("Type the DNS servers as addresses, four at most, with commas between them.");
        }
        return qsTr("This connection is no longer there.");
    }

    function send(op: var): bool {
        if (op === null || !root.system.act("network addresses", op, "net.act")) {
            root.errorText = root.system.dev ? qsTr("Not applied in a dev session.") : qsTr("Another change is still in progress. Try again when it is done.");
            return false;
        }
        root.errorText = "";
        root.step = "working";
        return true;
    }

    confirmHandler: () => {
        if (root.step === "ask")
            return "";
        const request = System.networkConfigure(root.device.uuid, {manual: root.manual, ownDns: root.ownDns, address: root.form.address.text,
            mask: root.form.mask.text, router: root.form.router.text, dns: root.form.dns.text});
        if (request.op === null)
            return root.problemText(request.problem);
        root.send(request.op);
        return false;
    }

    // Put Back (and Escape while it is asked): the settings of before, written and tried the same way.
    onCanceled: {
        if (root.step !== "ask")
            return;
        root.restoring = true;
        root.open();
        if (!root.send(System.networkRestore(root.device)))
            root.step = "ask";
    }

    Connections {
        target: root.backend
        enabled: root.shown && root.step === "working"
        ignoreUnknownSignals: true

        function onFailed(tag: string, reason: string): void {
            if (tag === "net.act")
                root.errorText = root.restoring ? qsTr("The previous settings could not be put back: %1").arg(reason) : qsTr("The settings were not applied: %1").arg(reason);
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag !== "net.act")
                return;
            root.system.clearError("net.act");
            if (ok && (root.restoring || output !== "offline")) {
                root.close();
                return;
            }
            root.step = ok ? "ask" : "form";
            root.restoring = false;
        }
    }

    // Return in a field applies, as in every sheet: the row around the field would keep the key for itself (a button of the Qt
    // templates takes Return under the desktop's platform theme).
    component Form: Column {
        readonly property alias address: addressField
        readonly property alias mask: maskField
        readonly property alias router: routerField
        readonly property alias dns: dnsField

        visible: root.step !== "ask"
        enabled: root.step === "form"
        spacing: Tokens.spacingMd

        SettingsGroup {
            SettingsRow {
                title: qsTr("Address")
                ComboBox {
                    objectName: "addressMode"
                    inline: true
                    accessibleName: qsTr("Address")
                    model: [{id: "auto", text: qsTr("Automatic")}, {id: "manual", text: qsTr("Fixed")}]
                    value: root.manual ? "manual" : "auto"
                    onPicked: id => root.manual = id === "manual"
                }
            }
            SettingsRow {
                visible: root.manual
                title: qsTr("IP address")
                wide: true
                TextField {
                    id: addressField
                    objectName: "ownAddress"
                    width: parent.width
                    accessibleName: qsTr("IP address")
                    placeholderText: "192.168.1.40" // i18n-ignore: an example address
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhPreferNumbers
                    onAccepted: root.confirm()
                    onTextChanged: root.errorText = ""
                }
            }
            SettingsRow {
                visible: root.manual
                title: qsTr("Subnet mask")
                wide: true
                TextField {
                    id: maskField
                    objectName: "ownMask"
                    width: parent.width
                    accessibleName: qsTr("Subnet mask")
                    placeholderText: "255.255.255.0" // i18n-ignore: an example mask
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhPreferNumbers
                    onAccepted: root.confirm()
                    onTextChanged: root.errorText = ""
                }
            }
            SettingsRow {
                visible: root.manual
                title: qsTr("Router")
                wide: true
                TextField {
                    id: routerField
                    objectName: "ownRouter"
                    width: parent.width
                    accessibleName: qsTr("Router")
                    placeholderText: "192.168.1.1" // i18n-ignore: an example address
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhPreferNumbers
                    onAccepted: root.confirm()
                    onTextChanged: root.errorText = ""
                }
            }
        }

        SettingsGroup {
            footnote: root.manual || root.ownDns ? qsTr("A DNS server finds the address of a site from its name. Put a comma between two servers.") : ""

            // With a fixed address there is no other than one's own.
            SettingsRow {
                visible: !root.manual
                title: qsTr("DNS servers")
                ComboBox {
                    objectName: "dnsMode"
                    inline: true
                    accessibleName: qsTr("DNS servers")
                    model: [{id: "auto", text: qsTr("Automatic")}, {id: "own", text: qsTr("My own")}]
                    value: root.ownDns ? "own" : "auto"
                    onPicked: id => root.ownDns = id === "own"
                }
            }
            SettingsRow {
                visible: root.manual || root.ownDns
                title: root.manual ? qsTr("DNS servers") : qsTr("Servers")
                wide: true
                TextField {
                    id: dnsField
                    objectName: "ownDns"
                    width: parent.width
                    accessibleName: qsTr("DNS servers")
                    placeholderText: "9.9.9.9, 1.1.1.1" // i18n-ignore: example addresses
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    onAccepted: root.confirm()
                    onTextChanged: root.errorText = ""
                }
            }
        }

        Spinner {
            visible: root.step === "working"
        }
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        Form {}
    }
}
