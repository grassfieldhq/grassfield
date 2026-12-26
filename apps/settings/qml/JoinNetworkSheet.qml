pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs
import Grassfield.Ui
import "System.js" as System

// Wi-Fi > a network that asks for an account (802.1X, a company's or a university's), and Join Another Network…, for one that
// hides its name (usage audit of 2026-12-24, U8). One form: the name and the security when they are not known, then the
// password, or the account and how the server is checked before the password goes to it. Join is offered once the form holds
// what NetworkManager needs (System.wifiJoinOther); the page joins (join), and the new network is kept only once it is up. The
// passwords live in the fields alone: emptied on Join, Cancel and Escape. A network that signs in with a certificate of the person's
// own (EAP-TLS) has more than this form asks: the sheet says where that is done.
Sheet {
    id: root

    // The network clicked, null for Join Another Network….
    property var net: null
    readonly property Form form: root.bodyItem as Form
    // The choices of the form: its security (none, personal, enterprise; enterprise for a network clicked), the sign-in method and
    // how the server is checked.
    property string security: "personal"
    property string method: "peap-mschapv2"
    property string check: "system"
    readonly property bool enterprise: root.net !== null || root.security === "enterprise"
    readonly property bool personal: !root.enterprise && root.security === "personal"
    // The certificate file chosen, "" for none.
    property string certificate: ""
    // The request the form makes, null while something is missing or wrong.
    readonly property var request: root.form === null ? null : System.wifiJoinOther({
        ssid: root.net !== null ? root.net.ssid : root.form.nameField.text,
        hidden: root.net === null,
        security: root.enterprise ? "enterprise" : root.security,
        psk: root.form.passwordField.text,
        method: root.method,
        identity: root.form.accountField.text,
        anonymous: root.form.outerField.text,
        password: root.form.passwordField.text,
        check: root.check,
        domain: root.form.serverField.text.trim(),
        certificate: root.certificate
    })

    signal join(var net, var spec)

    title: root.net !== null ? qsTr("Sign in to “%1”").arg(root.net.label) : qsTr("Join another network")
    message: root.net !== null ? qsTr("This network asks for an account. Its administrator gives you the name, the password and how to check the server.")
                               : qsTr("For a network that does not show its name. Type it exactly, capitals included.")
    confirmText: qsTr("Join")
    confirmEnabled: root.request !== null
    confirmHandler: () => {
        const spec = root.request;
        if (spec === null)
            return false;
        // The page's own mark for a network that is not in its lists.
        const net = root.net !== null ? root.net : {key: "", hex: spec.hex, ssid: root.form.nameField.text, label: root.form.nameField.text};
        root.clearSecrets();
        root.join(net, spec);
        return "";
    }

    function clearSecrets(): void {
        if (root.form !== null)
            root.form.passwordField.text = "";
    }

    // The same form again after a join that failed, as it was filled in, with why under it; only the password is typed again (it
    // stays nowhere). `net` is what `join` gave.
    function reopen(net: var, reason: string): void {
        if (root.form === null || (root.net !== null && root.net.hex !== net.hex))
            return;
        root.open();
        root.errorText = qsTr("“%1” was not joined: %2").arg(net.label).arg(reason);
        (root.form.passwordField.visible ? root.form.passwordField : root.form.nameField).forceActiveFocus();
    }

    function openFor(net: var): void {
        root.net = net;
        root.certificate = "";
        if (root.form !== null) {
            for (const f of [root.form.nameField, root.form.accountField, root.form.outerField, root.form.serverField, root.form.passwordField])
                f.text = "";
            root.form.more = false;
            root.form.shown = false;
        }
        root.security = "personal";
        root.method = "peap-mschapv2";
        root.check = "system";
        root.open();
        (root.net === null ? root.form?.nameField : root.form?.accountField)?.forceActiveFocus();
    }

    onCanceled: root.clearSecrets()
    onShownChanged: {
        if (!root.shown)
            root.clearSecrets();
    }

    component Caption: Text {
        textFormat: Text.PlainText
        width: parent.width
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCaptionLineHeight
        color: Appearance.colors.textSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
    }

    // A choice with its name before it, one under the other when both do not fit.
    component Choice: Flow {
        id: choice
        property string text: ""
        default property alias box: holder.data

        width: parent.width
        spacing: Tokens.spacingSm

        Text {
            height: Tokens.controlFieldHeight
            verticalAlignment: Text.AlignVCenter
            textFormat: Text.PlainText
            text: choice.text
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
        }

        Item {
            id: holder
            implicitWidth: childrenRect.width
            implicitHeight: Tokens.controlFieldHeight
        }
    }

    component Form: Column {
        id: form

        readonly property alias nameField: networkName
        readonly property alias accountField: account
        readonly property alias outerField: outer
        readonly property alias passwordField: password
        readonly property alias serverField: server
        // "More options": the outer name and the method, which few networks change.
        property bool more: false
        // "Show password".
        property bool shown: false

        spacing: Tokens.spacingSm

        TextField {
            id: networkName
            objectName: "joinName"
            width: parent.width
            visible: root.net === null
            placeholderText: qsTr("Network name")
            accessibleName: qsTr("Network name")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
        }

        Choice {
            visible: root.net === null
            text: qsTr("Security")

            ComboBox {
                objectName: "joinSecurity"
                anchors.verticalCenter: parent.verticalCenter
                accessibleName: qsTr("Security")
                model: [{id: "none", text: qsTr("None")}, {id: "personal", text: qsTr("Password (WPA2 or WPA3)")}, {id: "enterprise", text: qsTr("Account (802.1X)")}]
                value: root.security
                onPicked: id => root.security = id
            }
        }

        TextField {
            id: account
            objectName: "joinAccount"
            width: parent.width
            visible: root.enterprise
            placeholderText: qsTr("Account name")
            accessibleName: qsTr("Account name")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
        }

        TextField {
            id: password
            objectName: "joinPassword"
            width: parent.width
            visible: root.enterprise || root.personal
            placeholderText: qsTr("Password")
            accessibleName: qsTr("Password")
            echoMode: form.shown ? TextInput.Normal : TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        }

        CheckBox {
            id: show
            visible: password.visible
            text: qsTr("Show password")
            onToggled: form.shown = show.checked

            Binding {
                target: show
                property: "checked"
                value: form.shown
            }
        }

        Caption {
            visible: root.personal && password.text !== "" && !System.validPassphrase(password.text)
            text: qsTr("A Wi-Fi password has 8 to 63 characters (letters, digits and symbols), or 64 hexadecimal digits.")
        }

        Choice {
            visible: root.enterprise
            text: qsTr("Check the server with")

            ComboBox {
                objectName: "joinCheck"
                anchors.verticalCenter: parent.verticalCenter
                accessibleName: qsTr("Check the server with")
                model: [{id: "system", text: qsTr("Its name")}, {id: "file", text: qsTr("A certificate file")}, {id: "none", text: qsTr("Nothing (not safe)")}]
                value: root.check
                onPicked: id => root.check = id
            }
        }

        Row {
            width: parent.width
            visible: root.enterprise && root.check === "file"
            spacing: Tokens.spacingSm

            Button {
                id: choose
                anchors.verticalCenter: parent.verticalCenter
                push: true
                text: qsTr("Choose File…")
                onClicked: files.open()
            }

            ElidedText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - choose.width - parent.spacing
                textFormat: Text.PlainText
                text: root.certificate !== "" ? root.certificate.split("/").pop() : qsTr("No file chosen")
                color: root.certificate !== "" ? Appearance.colors.text : Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }
        }

        TextField {
            id: server
            objectName: "joinServer"
            width: parent.width
            visible: root.enterprise && root.check !== "none"
            placeholderText: root.check === "system" ? qsTr("Server name, for example radius.example.org") : qsTr("Server name (optional)")
            accessibleName: qsTr("Server name")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhUrlCharactersOnly
        }

        Caption {
            visible: root.enterprise
            text: root.check === "none" ? qsTr("Anyone nearby can make a network with this name and receive your password. Use it only if the administrator says there is no other way.")
                : root.check === "file" && server.text.trim() === "" ? qsTr("The certificate the administrator gives, a .pem, .crt or .cer file. Keep it where it is. Give the server’s name too: without it, your password can go to any server with a certificate of the same authority.")
                : root.check === "file" ? qsTr("The certificate the administrator gives, a .pem, .crt or .cer file. Keep it where it is: this computer reads it each time it joins.")
                : qsTr("Your password is sent only to a server of this name that this computer’s certificates vouch for.")
        }

        LinkText {
            objectName: "joinMore"
            visible: root.enterprise && !form.more
            text: qsTr("More options")
            onActivated: form.more = true
        }

        Choice {
            visible: root.enterprise && form.more
            text: qsTr("Sign-in method")

            ComboBox {
                objectName: "joinMethod"
                anchors.verticalCenter: parent.verticalCenter
                accessibleName: qsTr("Sign-in method")
                // Protocol names, the same in every language.
                model: [{id: "peap-mschapv2", text: "PEAP, MSCHAPv2"}, {id: "ttls-pap", text: "TTLS, PAP"}, {id: "ttls-mschapv2", text: "TTLS, MSCHAPv2"}] // i18n-ignore: protocol names
                value: root.method
                onPicked: id => root.method = id
            }
        }

        TextField {
            id: outer
            objectName: "joinOuter"
            width: parent.width
            visible: root.enterprise && form.more
            placeholderText: qsTr("Name shown before the sign-in (optional)")
            accessibleName: qsTr("Name shown before the sign-in")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
        }

        Caption {
            visible: root.enterprise && form.more
            text: qsTr("A network that signs in with a certificate of your own (EAP-TLS) is not set up here: install nm-connection-editor from the Store, then add the network in it. It shows here once it is saved.")
        }
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        Form {}
    }

    FileDialog {
        id: files
        title: qsTr("Choose the certificate")
        nameFilters: [qsTr("Certificates (*.pem *.crt *.cer *.der)")]
        onAccepted: root.certificate = System.localPath(files.selectedFile)
    }
}
