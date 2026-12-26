pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Users.js" as Users

// Users > Add Account… (ADR-0077): the full name, the account name (proposed from the full name until it is typed, Users.loginFor),
// the password twice and the kind (Standard, the default, or Administrator). Create Account acts once every field holds a
// usable value (Users.loginProblem, fullNameProblem, passwordsReady); AccountsService then asks for an administrator's password. The
// new account starts in the language chosen here, the session's by default (AccountsService keeps it, and the account's first session
// takes it: packaging/bin/grassfield-language-seed).
// The Backend refuses a name the system already has and a password libpwquality finds too easy, and removes the new account
// again when its password cannot be set (nothing is left half made). The passwords live only in the two fields and the one
// request: the fields are emptied when the request goes, and on Cancel, Esc, success and the window closing (Main.qml
// endPrivateSheets). A refusal keeps the sheet open with the reason and the cursor in the first password's field; while the account
// is made (it can take a minute) the sheet says so.
Sheet {
    id: root

    required property var system
    property var accountsState: null

    readonly property string tag: "accounts.act"
    readonly property bool busy: root.system.busy(root.tag)
    readonly property Form form: root.bodyItem as Form
    // The account name follows the full name until it is typed in.
    property bool loginTyped: false
    // The locales this computer has (Users.accountLanguages), read when the sheet opens, and the one chosen ("" until then).
    property var languages: []
    property string language: ""
    // The system's rule for a password's length.
    property int minPassword: 8

    // The account was made: its full name, for the page to say.
    signal created(string name)

    readonly property string loginProblem: root.form !== null ? Users.loginProblem(root.form.loginField.text, root.accountsState) : "invalid"
    readonly property string fullNameProblem: root.form !== null ? Users.fullNameProblem(root.form.fullNameField.text) : "empty"

    title: qsTr("Add an account")
    message: qsTr("The new account gets its own home folder, settings and password.")
    confirmText: qsTr("Create Account")
    confirmEnabled: !root.busy && root.form !== null && root.loginProblem === "" && root.fullNameProblem === ""
        && Users.passwordsReady(root.form.passwordField.text, root.form.verifyField.text)
    holdInput: root.busy
    // The fields take nothing while the answer is awaited: what is typed then (for the administrator's prompt, before it is there)
    // never lands in one of them. The keyboard waits in the sheet.
    keepsKeyboard: root.busy
    onBusyChanged: Qt.callLater(root.reclaimKeyboard)
    confirmHandler: () => {
        const form = root.form;
        if (form === null)
            return false;
        // Known before asking anybody: nothing typed is lost.
        if (form.passwordField.text.length < root.minPassword)
            return qsTr("The password is too short: use at least %n characters.", "", root.minPassword);
        // The refusal of the first try goes when the second one starts (audit 2, A2a-25).
        root.errorText = "";
        const started = root.system.act("add account", {op: "account.create", name: form.loginField.text, fullName: form.fullNameField.text.trim(),
            password: form.passwordField.text, admin: form.adminChoice.checked, language: root.language}, root.tag);
        root.clearPasswords();
        if (!started)
            return root.system.dev ? qsTr("Not applied in a dev session.") : qsTr("The account cannot be created now.");
        return false;
    }

    function clearPasswords(): void {
        if (root.form === null)
            return;
        root.form.passwordField.text = "";
        root.form.verifyField.text = "";
    }

    function openSheet(): void {
        root.loginTyped = false;
        root.errorText = "";
        if (root.form !== null) {
            root.form.fullNameField.text = "";
            root.form.loginField.text = "";
            root.form.standardChoice.checked = true;
        }
        root.clearPasswords();
        root.minPassword = Users.minPassword(root.system.backend.readText("/etc/security/pwquality.conf").text);
        root.system.query(["locale", "-a"], "accounts.languages");
        root.open();
        root.form?.fullNameField.forceActiveFocus();
    }

    onCanceled: root.clearPasswords()
    onShownChanged: {
        if (!root.shown)
            root.clearPasswords();
    }

    Connections {
        target: root.system.backend
        enabled: root.shown

        function onFailed(tag: string, reason: string): void {
            if (tag === root.tag)
                root.errorText = reason !== "" ? qsTr("The account was not created: %1.").arg(reason) : qsTr("The account was not created.");
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "accounts.languages") {
                root.languages = Users.accountLanguages(ok ? output : "", Qt.uiLanguage || Qt.locale().name);
                root.language = root.languages.length > 0 ? root.languages[0] : "";
            }
            if (tag !== root.tag)
                return;
            // The sheet says why: the page behind it does not say it again.
            root.system.clearError(root.tag);
            if (ok) {
                root.created(root.form.fullNameField.text.trim());
                root.close();
            } else {
                // The first field that was emptied.
                root.form?.passwordField.forceActiveFocus();
            }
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

    component Form: Column {
        readonly property alias fullNameField: fullName
        readonly property alias loginField: login
        readonly property alias passwordField: password
        readonly property alias verifyField: verify
        readonly property alias standardChoice: standard
        readonly property alias adminChoice: admin

        spacing: Tokens.spacingSm

        TextField {
            id: fullName
            width: parent.width
            placeholderText: qsTr("Full name")
            accessibleName: qsTr("Full name")
            onTextChanged: {
                root.errorText = "";
                if (!root.loginTyped)
                    login.text = Users.loginFor(fullName.text, root.accountsState);
            }
        }

        TextField {
            id: login
            width: parent.width
            placeholderText: qsTr("Account name")
            accessibleName: qsTr("Account name")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhLowercaseOnly
            onTextEdited: root.loginTyped = true
        }

        Caption {
            text: login.text !== "" && root.loginProblem === "taken" ? qsTr("An account already has this name.")
                : login.text !== "" && root.loginProblem === "invalid" ? qsTr("Use lower-case letters, digits, “-” and “_”, starting with a letter; at most 32.")
                : root.fullNameProblem === "characters" ? qsTr("A full name cannot hold a comma or a colon.")
                : qsTr("The account name is the name of the home folder. It cannot be changed later.")
        }

        TextField {
            id: password
            width: parent.width
            placeholderText: qsTr("Password")
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
            accessibleName: qsTr("Password")
            onTextChanged: if (password.text !== "")
                root.errorText = ""
        }

        Caption {
            text: qsTr("At least %n characters. Avoid a name, a common word or a series such as 12345678.", "", root.minPassword)
        }

        TextField {
            id: verify
            width: parent.width
            placeholderText: qsTr("Verify")
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
            accessibleName: qsTr("Verify the password")
        }

        Caption {
            visible: verify.text !== "" && password.text !== verify.text
            text: qsTr("The passwords do not match.")
        }

        Column {
            width: parent.width
            spacing: Tokens.spacingXs

            RadioButton {
                id: standard
                checked: true
                text: qsTr("Standard")
            }

            RadioButton {
                id: admin
                text: qsTr("Administrator")
            }
        }

        Row {
            visible: root.languages.length > 0
            spacing: Tokens.spacingSm

            Text {
                height: Tokens.controlFieldHeight
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                text: qsTr("Language")
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }

            ComboBox {
                objectName: "accountLanguage"
                anchors.verticalCenter: parent.verticalCenter
                accessibleName: qsTr("Language")
                model: root.languages.map(l => {
                    const locale = Qt.locale(l.split(".")[0]);
                    const name = locale.nativeLanguageName;
                    return {id: l, text: name.charAt(0).toLocaleUpperCase() + name.slice(1) + (root.languages.filter(o => o.slice(0, 2) === l.slice(0, 2)).length > 1 ? " (" + locale.nativeTerritoryName + ")" : "")};
                })
                value: root.language
                onPicked: id => root.language = id
            }
        }

        Row {
            objectName: "accountWorking"
            visible: root.busy
            spacing: Tokens.spacingSm

            Spinner {
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: qsTr("Creating the account… This can take a minute.")
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }

        Caption {
            text: admin.checked ? qsTr("An administrator can install apps, change system settings and manage these accounts.")
                : qsTr("A standard account uses the computer and its own files. An administrator’s password is asked for anything more.")
        }
    }

    bodyComponent: Component {
        Form {
            enabled: !root.busy
        }
    }
}
