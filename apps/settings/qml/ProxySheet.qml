pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "System.js" as System

// Network > Proxy (audit 2, A2a-10): none, a configuration file's address (an organisation's "PAC" file) or a server and its port, with
// what is reached without it. Backend.setProxy writes it where the apps look; the foot of the form says which follow at once.
Sheet {
    id: root

    required property var backend
    required property var system

    property string mode: "none"
    property bool working: false
    readonly property Form form: root.bodyItem as Form

    // The proxy was changed.
    signal applied

    title: qsTr("Proxy")
    message: qsTr("Some companies and schools ask that the internet be reached through a server of theirs. They give its address.")
    confirmText: qsTr("Apply")
    confirmEnabled: !root.working

    // `proxy` as System.parseProxy reads it (null: nothing set).
    function openFor(proxy: var): void {
        const p = proxy ?? {mode: "none", host: "", port: 0, script: "", exceptions: []};
        root.working = false;
        root.open();
        root.mode = p.mode;
        root.form.host.text = p.host;
        // GNOME's default port says nothing without a server.
        root.form.port.text = p.host !== "" && p.port > 0 ? String(p.port) : "";
        root.form.script.text = p.script;
        root.form.exceptions.text = p.exceptions.join(", ");
    }

    function problemText(problem: string): string {
        switch (problem) {
        case "host":
            return qsTr("Type the server’s name or address, for example proxy.example.org.");
        case "port":
            return qsTr("Type the port, a number from 1 to 65535.");
        case "script":
            return qsTr("Type the file’s whole address, for example http://proxy.example.org/proxy.pac.");
        }
        return qsTr("Type names or addresses with commas between them, for example localhost, *.example.org.");
    }

    confirmHandler: () => {
        const request = System.proxyRequest({mode: root.mode, host: root.form.host.text, port: root.form.port.text, script: root.form.script.text,
            exceptions: root.form.exceptions.text});
        if (request.proxy === null)
            return root.problemText(request.problem);
        const problem = root.backend.setProxy(request.proxy, "proxy.set");
        if (problem !== "")
            return qsTr("The proxy was not changed: %1").arg(problem);
        root.working = true;
        return false;
    }

    Connections {
        target: root.backend
        enabled: root.working
        ignoreUnknownSignals: true

        function onFailed(tag: string, reason: string): void {
            if (tag === "proxy.set")
                root.errorText = qsTr("The proxy was not changed: %1").arg(reason);
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag !== "proxy.set")
                return;
            root.working = false;
            if (ok) {
                root.close();
                root.applied();
            }
        }
    }

    // Return in a field applies (NetworkAddressSheet: the row around it would keep the key).
    component Form: Column {
        readonly property alias host: hostField
        readonly property alias port: portField
        readonly property alias script: scriptField
        readonly property alias exceptions: exceptionsField

        spacing: Tokens.spacingMd

        SettingsGroup {
            footnote: root.mode === "none" ? "" : qsTr("Firefox and many apps use it as soon as they are opened again. The others use it after you log out and back in. Updates of the computer do not go through it.")

            SettingsRow {
                title: qsTr("Proxy")
                ComboBox {
                    objectName: "proxyMode"
                    inline: true
                    accessibleName: qsTr("Proxy")
                    model: [{id: "none", text: qsTr("None", "no proxy")}, {id: "auto", text: qsTr("Configuration file")}, {id: "manual", text: qsTr("Server")}]
                    value: root.mode
                    onPicked: id => {
                        root.mode = id;
                        root.errorText = "";
                    }
                }
            }
            SettingsRow {
                visible: root.mode === "auto"
                title: qsTr("File’s address")
                wide: true
                TextField {
                    id: scriptField
                    objectName: "proxyScript"
                    width: parent.width
                    accessibleName: qsTr("File’s address")
                    placeholderText: "http://proxy.example.org/proxy.pac" // i18n-ignore: an example address
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhUrlCharactersOnly
                    onAccepted: root.confirm()
                    onTextChanged: root.errorText = ""
                }
            }
            SettingsRow {
                visible: root.mode === "manual"
                title: qsTr("Server", "a proxy server’s name")
                wide: true
                TextField {
                    id: hostField
                    objectName: "proxyHost"
                    width: parent.width
                    accessibleName: qsTr("Server", "a proxy server’s name")
                    placeholderText: "proxy.example.org" // i18n-ignore: an example name
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhUrlCharactersOnly
                    onAccepted: root.confirm()
                    onTextChanged: root.errorText = ""
                }
            }
            SettingsRow {
                visible: root.mode === "manual"
                title: qsTr("Port")
                wide: true
                TextField {
                    id: portField
                    objectName: "proxyPort"
                    width: parent.width
                    accessibleName: qsTr("Port")
                    placeholderText: "3128" // i18n-ignore: an example port
                    inputMethodHints: Qt.ImhDigitsOnly
                    onAccepted: root.confirm()
                    onTextChanged: root.errorText = ""
                }
            }
            SettingsRow {
                visible: root.mode === "manual"
                title: qsTr("Without the proxy")
                subtitle: qsTr("Sites reached directly")
                wide: true
                TextField {
                    id: exceptionsField
                    objectName: "proxyExceptions"
                    width: parent.width
                    accessibleName: qsTr("Sites reached without the proxy")
                    placeholderText: "localhost, *.example.org" // i18n-ignore: example names
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhUrlCharactersOnly
                    onAccepted: root.confirm()
                    onTextChanged: root.errorText = ""
                }
            }
        }
    }

    bodyComponent: Component {
        Form {}
    }
}
