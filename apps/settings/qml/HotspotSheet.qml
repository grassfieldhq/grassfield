pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "System.js" as System

// Sharing > Share the Connection: the name the other devices see and the password they type. Shown in clear: it is there to be read out
// to a guest. The first time a name and a password are offered; later the password is asked of NetworkManager, which keeps it.
Sheet {
    id: root

    required property var backend
    required property var system
    // Turn sharing on with the answer (the first use).
    property bool start: false
    readonly property Form form: root.bodyItem as Form

    signal answered(string name, string password, bool start)

    title: root.start ? qsTr("Share the Connection") : qsTr("Name and Password")
    message: qsTr("The other devices see this name in their list of Wi-Fi networks, and ask for this password.")
    confirmText: root.start ? qsTr("Share") : qsTr("Save")
    confirmHandler: () => {
        const name = root.form.nameField.text.trim(), password = root.form.passwordField.text;
        if (!System.hotspotNameOk(name))
            return qsTr("Give a name of 1 to 32 characters.");
        if (!System.hotspotPasswordOk(password))
            return qsTr("The password needs 8 to 63 letters, figures or signs, without accents.");
        root.clearSecrets();
        root.answered(name, password, root.start);
        return "";
    }

    function openFor(spot: var, start: bool, offer: string): void {
        root.start = start;
        root.errorText = "";
        root.open();
        root.form.nameField.text = spot.made ? spot.name : offer;
        root.form.passwordField.text = spot.made ? "" : root.backend.newPassword();
        if (spot.made)
            root.system.queryBus("hotspot.secret", "hotspot.secret");
        root.form.nameField.forceActiveFocus();
    }

    function clearSecrets(): void {
        if (root.form !== null)
            root.form.passwordField.text = "";
    }

    onCanceled: root.clearSecrets()

    Connections {
        target: root.backend
        enabled: root.shown

        function onFinished(tag: string, ok: bool, output: string): void {
            // Not over what the person began to type.
            if (tag !== "hotspot.secret" || !ok || root.form.passwordField.text !== "")
                return;
            try {
                const password = JSON.parse(output).password;
                root.form.passwordField.text = typeof password === "string" ? password : "";
            } catch (e) {
                root.form.passwordField.text = "";
            }
        }
    }

    component Form: Column {
        readonly property alias nameField: name
        readonly property alias passwordField: password

        spacing: Tokens.spacingSm

        TextField {
            id: name
            objectName: "hotspotName"
            width: parent.width
            placeholderText: qsTr("Name")
            accessibleName: qsTr("Name of the network")
        }

        TextField {
            id: password
            objectName: "hotspotPassword"
            width: parent.width
            placeholderText: qsTr("Password")
            accessibleName: qsTr("Password of the network")
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        }
    }

    bodyComponent: Component {
        Form {}
    }
}
