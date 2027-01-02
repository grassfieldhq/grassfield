pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// A new password, or another user name and another password for the one chosen (after the confirmation). The password there is is not shown here: an empty
// field keeps it. The field is the one of the session's sheets: hidden, never copied while it shows, emptied when it is handed over.
Sheet {
    id: root

    required property var backend
    property bool adding: false
    // What was handed over, until the Vault answers: a refusal puts it back in the field, which would else read as "unchanged".
    property string pending: ""
    property bool saving: false
    readonly property Form form: root.bodyItem as Form

    title: root.adding ? qsTr("New Password") : qsTr("Edit the Password")
    message: root.adding ? qsTr("Sanaga fills it on this site.") : qsTr("Change it on the site too: this only changes what is kept here.")
    confirmText: root.adding ? qsTr("Add") : qsTr("Save")
    confirmEnabled: !root.saving
    confirmHandler: () => {
        const problem = root.adding ? root.backend.problem(root.form.site.text, root.form.user.text) : "";
        if (problem !== "")
            return problem;
        if (root.adding && root.form.password.empty)
            return qsTr("Type a password, or generate one.");
        // The Vault answers later: kept() or failed().
        root.saving = true;
        root.form.password.submit();
        return false;
    }

    function openFor(adding: bool): void {
        root.adding = adding;
        root.open();
        root.form.site.text = "";
        root.form.user.text = adding ? "" : root.backend.entry.user;
        root.drop();
        root.form.show.checked = false;
        (adding ? root.form.site : root.form.user).forceActiveFocus();
    }

    // (a closed sheet has no field any more)
    function drop(): void {
        root.pending = "";
        root.saving = false;
        if (root.form !== null)
            root.form.password.clear();
    }

    onCanceled: {
        root.drop();
        root.backend.leaveEdit();
    }

    Connections {
        target: root.backend
        enabled: root.shown

        function onKept(): void {
            root.drop();
            root.close();
        }
        function onFailed(message: string): void {
            const secret = root.pending;
            root.drop();
            root.form.password.type(secret);
            root.errorText = message;
        }
    }

    component Form: Column {
        id: fields

        readonly property alias site: site
        readonly property alias user: user
        readonly property alias password: password
        readonly property alias show: show

        spacing: Tokens.spacingSm

        TextField {
            id: site
            objectName: "site"
            height: password.height
            visible: root.adding
            width: parent.width
            placeholderText: qsTr("Site, such as example.com")
            accessibleName: qsTr("Site")
            inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
            onTextEdited: root.errorText = ""
            onAccepted: root.confirm()
        }
        TextField {
            id: user
            objectName: "user"
            height: password.height
            width: parent.width
            placeholderText: qsTr("User name or email address")
            accessibleName: qsTr("User name")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
            onTextEdited: root.errorText = ""
            onAccepted: root.confirm()
        }
        PasswordField {
            id: password
            objectName: "newPassword"
            width: parent.width
            placeholderColor: Appearance.fieldPlaceholder
            placeholder: root.adding ? qsTr("Password") : qsTr("New password (empty: unchanged)")
            accessibleName: root.adding ? qsTr("Password") : qsTr("New password, empty to leave it unchanged")
            submitOnReturn: false
            allowEmpty: true
            copyable: false
            // Dots again as soon as another window has the keyboard.
            reveal: show.checked && root.Window.active
            onEdited: root.errorText = ""
            onReturnPressed: root.confirm()
            onSubmitted: secret => {
                root.pending = secret;
                if (root.adding)
                    root.backend.add(site.text, user.text, secret);
                else
                    root.backend.save(user.text, secret);
            }
        }
        CheckBox {
            id: show
            objectName: "showNew"
            width: Math.min(implicitWidth, parent.width)
            text: qsTr("Show the password")
        }
        Flow {
            width: parent.width
            spacing: Tokens.spacingSm

            Button {
                objectName: "generate"
                push: true
                text: qsTr("Generate")
                Accessible.name: qsTr("Generate a password")
                onClicked: {
                    password.clear();
                    password.type(root.backend.generate(length.value, symbols.checked));
                    show.checked = true;
                    root.errorText = "";
                }
            }
            Row {
                spacing: Tokens.spacingXs

                Text {
                    anchors.verticalCenter: length.verticalCenter
                    //: The number of characters of a generated password.
                    text: qsTr("Length:")
                    textFormat: Text.PlainText
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                    Accessible.ignored: true
                }
                SpinBox {
                    id: length
                    objectName: "length"
                    // (kMinLength in passwordlogic.h: a shorter one is easy to guess)
                    from: 12
                    to: 64
                    value: 20
                    accessibleName: qsTr("Length of the password")
                }
            }
            CheckBox {
                id: symbols
                objectName: "symbols"
                checked: true
                text: qsTr("Symbols")
            }
        }
    }

    bodyComponent: Component {
        Form {}
    }
}
