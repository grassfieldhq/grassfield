pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "CodeText.js" as CodeText

// A one-time code to add (docs/specs/passwords.md section "One-time codes"): its key, typed, pasted or read in a picture; then the code it makes, to compare or to
// type on the site, and the names of an account whose password is not here. Nothing is kept before Add. The key is typed as a password is.
Sheet {
    id: root

    required property var backend
    readonly property var codes: root.backend.codes
    // For an account whose password is not here.
    property bool alone: false
    // Its key was read (codes.h).
    readonly property bool read: root.codes.draft.form !== undefined
    property bool saving: false
    readonly property Form form: root.bodyItem as Form

    // The file dialog is the window's.
    signal pictureAsked

    title: root.alone ? qsTr("New One-Time Code") : qsTr("One-Time Code of “%1”").arg((root.backend.entry.title ?? "").slice(0, 100))
    message: root.read ? qsTr("Type this code on the site if it asks for one, then add it here. Keep the recovery codes of the site in another place: the key is only in the Vault of this computer, and in its backups.")
        : qsTr("When you turn on sign-in with a code, the site shows a QR code and a key. Type the key, or choose a picture of the code.")
            + (root.alone ? " " + qsTr("If the password of the site is here, choose it in the list first, and add the code there.") : "")
            + " " + qsTr("The export code of Google Authenticator works too.")
    confirmText: root.read ? qsTr("Add") : qsTr("Continue")
    confirmEnabled: !root.saving && !root.codes.reading
    extraButtons: root.read ? [{id: "back", text: qsTr("Back")}] : []
    confirmHandler: () => {
        if (root.read) {
            // added() or failed() answers.
            root.saving = true;
            root.codes.add(root.form.issuer.text, root.form.account.text);
        } else {
            root.form.key.submit();
        }
        return false;
    }
    onExtra: root.back()
    onCanceled: root.drop()

    function openFor(alone: bool): void {
        root.alone = alone;
        root.codes.begin(alone);
        root.open();
        root.saving = false;
        root.form.show.checked = false;
        root.form.key.clear();
        root.form.key.forceActiveFocus();
    }

    // (a closed sheet has no field any more)
    function drop(): void {
        root.saving = false;
        root.codes.drop();
        if (root.form !== null)
            root.form.key.clear();
    }

    function back(): void {
        root.errorText = "";
        root.drop();
        root.form.key.forceActiveFocus();
    }

    // Its names, as the site gave them; the person may change them.
    function show(): void {
        root.errorText = "";
        root.form.key.clear();
        root.form.issuer.text = root.codes.draft.issuer;
        root.form.account.text = root.codes.draft.account;
        (root.alone ? root.form.issuer : root.form.copy).forceActiveFocus();
    }

    Connections {
        target: root.codes
        enabled: root.shown

        function onDrafted(): void {
            root.show();
        }
        function onRefused(message: string): void {
            root.errorText = message;
        }
        function onFailed(message: string): void {
            root.saving = false;
            root.errorText = message;
        }
        // (the window shows them all, as an import)
        function onSeveral(): void {
            root.drop();
            root.close();
        }
        function onAdded(): void {
            root.drop();
            root.close();
        }
    }

    component Words: Text {
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCaptionLineHeight
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographySmallWeight
    }

    component Form: Column {
        readonly property alias key: key
        readonly property alias show: show
        readonly property alias issuer: issuer
        readonly property alias account: account
        readonly property alias copy: copy

        spacing: Tokens.spacingSm

        PasswordField {
            id: key
            objectName: "key"
            visible: !root.read
            width: parent.width
            placeholderColor: Appearance.fieldPlaceholder
            placeholder: qsTr("Key of the site")
            accessibleName: qsTr("Key of the site")
            submitOnReturn: false
            allowEmpty: true
            copyable: false
            // Dots again as soon as another window has the keyboard.
            reveal: show.checked && root.Window.active
            onEdited: root.errorText = ""
            // (Return goes on to the sheet: confirmed here too, it would answer the next step with the same press)
            onSubmitted: secret => {
                const problem = root.codes.consider(secret);
                if (problem === "") {
                    if (root.read)
                        root.show();
                } else {
                    key.type(secret);
                    root.errorText = problem;
                }
            }
        }
        CheckBox {
            id: show
            objectName: "showKey"
            visible: !root.read
            width: Math.min(implicitWidth, parent.width)
            text: qsTr("Show the key")
        }
        Flow {
            visible: !root.read
            width: parent.width
            spacing: Tokens.spacingSm

            Button {
                objectName: "choosePicture"
                push: true
                enabled: !root.codes.reading
                text: qsTr("Choose a Picture…")
                onClicked: root.pictureAsked()
            }
            Button {
                objectName: "pastePicture"
                push: true
                enabled: !root.codes.reading
                text: root.codes.reading ? qsTr("Reading the Picture…") : qsTr("Paste a Picture")
                onClicked: {
                    root.errorText = "";
                    root.codes.considerClipboard();
                }
            }
        }
        Words {
            objectName: "pastedStays"
            visible: !root.read
            width: parent.width
            text: qsTr("A picture that you paste stays in the clipboard and in its history: delete it there afterwards, it holds the key.")
        }

        TextField {
            id: issuer
            objectName: "issuer"
            visible: root.read && root.alone
            width: parent.width
            placeholderText: qsTr("Name of the site")
            accessibleName: qsTr("Name of the site")
            onTextEdited: root.errorText = ""
        }
        TextField {
            id: account
            objectName: "account"
            visible: root.read && root.alone
            width: parent.width
            placeholderText: qsTr("Account, such as an email address")
            accessibleName: qsTr("Account")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
            onTextEdited: root.errorText = ""
        }
        Item {
            visible: root.read
            width: parent.width
            height: Math.max(digits.height, copy.height)

            Text {
                id: digits
                objectName: "draftDigits"
                anchors.verticalCenter: parent.verticalCenter
                // (dots while another window has the keyboard, as many for every code)
                text: root.codes.draftDigits !== "" ? CodeText.grouped(root.codes.draftDigits) : "●●● ●●●"
                textFormat: Text.PlainText
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyHeadingSmall
                font.weight: Tokens.typographyTitleWeight
                font.variableAxes: Appearance.axes(Tokens.typographyHeadingSmall)
                font.features: ({"tnum": 1})
                Accessible.role: Accessible.StaticText
                Accessible.name: qsTr("Current code: %1").arg(root.codes.draftDigits !== "" ? CodeText.spelled(root.codes.draftDigits) : qsTr("hidden"))
            }
            TimeLeft {
                anchors.verticalCenter: parent.verticalCenter
                x: digits.width + Tokens.spacingMd
                visible: root.codes.draftDigits !== ""
                remaining: root.codes.left
                period: root.codes.period
            }
            Button {
                id: copy
                objectName: "copyDraft"
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                push: true
                text: qsTr("Copy")
                Accessible.name: qsTr("Copy the code")
                onClicked: root.codes.copyDraft()
            }
        }
        Words {
            objectName: "draftForm"
            visible: root.read && text !== ""
            width: parent.width
            text: root.codes.draft.form ?? ""
        }
        Words {
            visible: root.read
            width: parent.width
            text: qsTr("If the site refuses the code, look at the date and the time of this computer: the code is made with them.")
        }
    }

    bodyComponent: Component {
        Form {}
    }
}
