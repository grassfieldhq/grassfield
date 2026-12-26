pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// VPN > Sign-in…: the name and the password an OpenVPN configuration signs in with (asked when its file is added, then from its
// (…) menu). NetworkManager keeps them with the VPN, as it keeps a Wi-Fi network's; the password lives in the field alone here: emptied
// on Save, Cancel and Escape.
Sheet {
    id: root

    property var vpn: null
    readonly property Form form: root.bodyItem as Form

    signal answered(string uuid, string user, string password)

    title: root.vpn ? qsTr("Sign in to “%1”").arg(root.vpn.name) : ""
    message: qsTr("This VPN asks for a name and a password. This computer keeps them, and uses them each time you turn the VPN on.")
    confirmText: qsTr("Save")
    confirmEnabled: root.form !== null && root.form.userField.text.trim() !== "" && root.form.passwordField.text !== ""
    confirmHandler: () => {
        const user = root.form.userField.text.trim(), password = root.form.passwordField.text;
        root.clearSecrets();
        root.answered(root.vpn.uuid, user, password);
        return "";
    }

    function openFor(vpn: var): void {
        root.vpn = vpn;
        root.open();
        root.form.userField.text = vpn.user;
        root.form.passwordField.text = "";
        (vpn.user === "" ? root.form.userField : root.form.passwordField).forceActiveFocus();
    }

    function clearSecrets(): void {
        if (root.form !== null)
            root.form.passwordField.text = "";
    }

    onCanceled: root.clearSecrets()

    component Form: Column {
        readonly property alias userField: user
        readonly property alias passwordField: password

        spacing: Tokens.spacingSm

        TextField {
            id: user
            objectName: "vpnUser"
            width: parent.width
            placeholderText: qsTr("Name")
            accessibleName: qsTr("Name")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
        }

        TextField {
            id: password
            objectName: "vpnPassword"
            width: parent.width
            placeholderText: qsTr("Password")
            accessibleName: qsTr("Password")
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        }
    }

    bodyComponent: Component {
        Form {}
    }
}
