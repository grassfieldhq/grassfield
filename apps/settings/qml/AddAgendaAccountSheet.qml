pragma ComponentBehavior: Bound
import QtCore
import QtQuick
import QtQuick.Dialogs
import Grassfield.Ui
import "Agenda.js" as Agenda

// Agenda > Add an Account…, and Enter the Password… or Enter the Address… of an account that is refused (`account`): the program tries it
// before it is kept (ADR-0113). What is typed lives only in the fields and in the one request, which goes to the program's standard input:
// the password and the secret address are emptied when it goes, and on Cancel, Esc, success and the window closing (Main.qml
// endPrivateSheets).
Sheet {
    id: root

    required property var system
    readonly property string tag: "agenda.add.act"
    readonly property bool busy: root.system.busy(root.tag)
    readonly property Form form: root.bodyItem as Form
    // The account that is given its secret again, null for a new one.
    property var account: null
    property string provider: "google"
    readonly property string kind: root.account?.kind ?? Agenda.PROVIDERS[root.provider].kind
    // The kind of what was asked for: the words of its refusal are about that, whatever is chosen since.
    property string askedKind: ""
    property string filePath: ""
    // The request the fields make; null while one is missing.
    readonly property var request: {
        if (root.form === null)
            return null;
        const fields = {name: root.form.nameField.text, address: root.form.addressField.text, user: root.form.userField.text, password: root.form.passwordField.text,
            secret: root.form.secretField.text, path: root.filePath};
        return root.account !== null ? Agenda.againRequest(root.account, fields) : Agenda.addRequest(root.provider, fields);
    }

    title: root.account === null ? qsTr("Add an account") : root.kind === "address" ? qsTr("Address of “%1”").arg(root.account.name) : qsTr("Password of “%1”").arg(root.account.name)
    message: root.account !== null ? words.owner(root.account) : qsTr("Grassfield reads its events and changes nothing there.")
    confirmText: root.account !== null ? qsTr("Save") : qsTr("Add")
    confirmEnabled: !root.busy && root.request !== null
    holdInput: root.busy
    confirmHandler: () => {
        root.askedKind = root.kind;
        const started = root.system.agenda("add", [], root.request, root.tag);
        root.clearSecrets();
        if (!started)
            return root.system.dev ? qsTr("Not applied in a dev session.") : words.reason("failed", root.kind);
        return false;
    }

    function clearSecrets(): void {
        if (root.form === null)
            return;
        root.form.passwordField.text = "";
        root.form.secretField.text = "";
    }

    function openFor(account: var): void {
        root.account = account;
        root.provider = "google";
        root.filePath = "";
        root.form?.clear();
        root.open();
    }

    AgendaWords {
        id: words
    }

    onCanceled: root.clearSecrets()
    onShownChanged: {
        if (!root.shown)
            root.clearSecrets();
    }

    Connections {
        target: root.system.backend
        enabled: root.shown

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag !== root.tag)
                return;
            const why = Agenda.whyNot(Agenda.parseAnswer(output));
            if (why !== "") {
                root.errorText = words.reason(why, root.askedKind);
                return;
            }
            root.close(); // the pane reads its accounts again by itself
        }
    }

    FileDialog {
        id: fileDialog
        title: qsTr("Choose a calendar")
        nameFilters: [qsTr("Calendars (%1)").arg("*.ics"), qsTr("All files (%1)").arg("*")]
        currentFolder: StandardPaths.standardLocations(StandardPaths.HomeLocation)[0]
        onAccepted: {
            root.filePath = Agenda.pathOf(selectedFile);
            root.errorText = "";
        }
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

    component Field: TextField {
        width: parent.width
        accessibleName: placeholderText
        inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
        onTextEdited: root.errorText = ""
    }

    component SecretField: Field {
        echoMode: TextInput.Password
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
    }

    component Form: Column {
        id: form
        readonly property alias addressField: address
        readonly property alias secretField: secret
        readonly property alias userField: user
        readonly property alias passwordField: password
        readonly property alias nameField: name
        readonly property bool again: root.account !== null

        function clear(): void {
            for (const f of [address, secret, user, password, name])
                f.text = "";
        }

        spacing: Tokens.spacingSm

        ComboBox {
            objectName: "agendaProvider"
            visible: !form.again
            width: parent.width
            accessibleName: qsTr("Where the calendar is")
            // The services keep their names, in every language (R-4.8.6).
            model: [{id: "google", text: "Google"}, {id: "icloud", text: "iCloud"}, {id: "nextcloud", text: "Nextcloud"}, {id: "outlook", text: "Outlook"}, // i18n-ignore: four names of services
                {id: "server", text: qsTr("Another Server")}, {id: "address", text: qsTr("Calendar Address")}, {id: "file", text: qsTr("File")}]
            value: root.provider
            onPicked: id => {
                root.provider = id;
                root.errorText = "";
            }
        }

        Caption {
            objectName: "agendaHelp"
            visible: !form.again
            text: words.help(root.provider)
        }

        Field {
            id: address
            visible: !form.again && root.kind === "caldav" && Agenda.PROVIDERS[root.provider].address === undefined
            placeholderText: qsTr("Address (https://…)")
        }
        SecretField {
            id: secret
            visible: root.kind === "address"
            placeholderText: root.provider === "google" && !form.again ? qsTr("Secret address") : qsTr("Address of the calendar")
        }
        Field {
            id: user
            visible: !form.again && root.kind === "caldav"
            placeholderText: root.provider === "icloud" ? qsTr("E-mail address") : qsTr("User name")
        }
        SecretField {
            id: password
            visible: root.kind === "caldav"
            placeholderText: root.provider === "server" || form.again ? qsTr("Password") : qsTr("App password")
        }

        // The chosen file and the button that chooses it.
        Item {
            visible: root.kind === "file"
            width: parent.width
            height: Math.max(choose.height, chosen.height)

            ElidedText {
                id: chosen
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                width: choose.x - Tokens.spacingSm
                elide: Text.ElideMiddle
                text: root.filePath !== "" ? root.filePath : qsTr("No file chosen")
                color: root.filePath !== "" ? Appearance.colors.text : Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }

            Button {
                id: choose
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                push: true
                text: qsTr("Choose File…")
                onClicked: fileDialog.open()
            }
        }

        Caption {
            visible: root.kind !== "file"
            text: root.kind === "address" ? qsTr("Whoever has this address can read the calendar: it is kept in the Vault.") : qsTr("The password is kept in the Vault.")
        }

        Field {
            id: name
            visible: !form.again
            placeholderText: qsTr("Name in the list (optional)")
            inputMethodHints: Qt.ImhNone
        }
    }

    bodyComponent: Component {
        Form {}
    }
}
