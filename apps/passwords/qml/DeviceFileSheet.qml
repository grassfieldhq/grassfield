pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The password of the file that goes between the devices: typed twice for a new file, once for one that exists. The person is asked to confirm after it.
Sheet {
    id: root

    required property var backend
    readonly property var devices: root.backend.devices
    property url file
    property bool making: false
    property bool turning: false
    readonly property Form form: root.bodyItem as Form
    readonly property string fileName: decodeURIComponent(root.file.toString().split("/").pop()).slice(0, 100)

    title: root.making ? qsTr("Create “%1”").arg(root.fileName) : qsTr("Use “%1”").arg(root.fileName)
    message: root.making ? qsTr("Choose the password of the file. You type it once on each device. Without it nobody can open the file, not you either. The Vault keeps it on this computer.")
        : qsTr("Type the password of the file. The passwords of its websites come here, and yours go to it.")
    confirmText: root.turning ? qsTr("Turning On…") : qsTr("Turn On")
    confirmEnabled: !root.turning
    confirmHandler: () => {
        const password = root.form.held(root.form.password);
        if (password === "")
            return qsTr("Type the password of the file.");
        if (root.making && password !== root.form.held(root.form.again))
            return qsTr("The two passwords are not the same.");
        // turnedOn(), refused() or failed() answers.
        root.turning = true;
        if (root.making)
            root.devices.create(root.file, password);
        else
            root.devices.join(root.file, password);
        return false;
    }
    onCanceled: root.drop()

    function openFor(file: url, making: bool): void {
        root.file = file;
        root.making = making;
        root.open();
        root.drop();
        root.form.show.checked = false;
        root.form.password.forceActiveFocus();
    }

    // (a closed sheet has no field any more)
    function drop(): void {
        root.turning = false;
        if (root.form === null)
            return;
        root.form.password.clear();
        root.form.again.clear();
        root.form.strength = "";
    }

    Connections {
        target: root.devices
        enabled: root.shown

        function onTurnedOn(): void {
            root.drop();
        }
        function onRefused(message: string): void {
            root.turning = false;
            root.errorText = message;
        }
    }
    Connections {
        target: root.backend
        enabled: root.shown && root.turning

        // The confirmation was closed or refused.
        function onFailed(message: string): void {
            root.turning = false;
            root.errorText = message;
        }
    }

    component Form: Column {
        id: fields

        readonly property alias password: password
        readonly property alias again: again
        readonly property alias show: show
        // "easy", "good" or "strong", once the first field is left.
        property string strength: ""
        property string taken: ""

        // The field hands its text over once, and has it back: it is the only way to read it.
        function held(field: PasswordField): string {
            fields.taken = "";
            field.submit();
            const text = fields.taken;
            fields.taken = "";
            field.type(text);
            return text;
        }

        spacing: Tokens.spacingSm

        PasswordField {
            id: password
            objectName: "filePassword"
            width: parent.width
            placeholderColor: Appearance.fieldPlaceholder
            placeholder: qsTr("Password of the file")
            accessibleName: qsTr("Password of the file")
            submitOnReturn: false
            allowEmpty: true
            copyable: false
            // Dots again as soon as another window has the keyboard.
            reveal: show.checked && root.Window.active
            onEdited: {
                root.errorText = "";
                fields.strength = "";
            }
            onReturnPressed: root.making && again.empty ? again.forceActiveFocus(Qt.TabFocusReason) : root.confirm()
            onSubmitted: secret => fields.taken = secret
            onActiveFocusChanged: if (!activeFocus && root.making && root.shown)
                fields.strength = root.devices.strength(fields.held(password))
        }
        PasswordField {
            id: again
            objectName: "filePasswordAgain"
            visible: root.making
            width: parent.width
            placeholderColor: Appearance.fieldPlaceholder
            placeholder: qsTr("The same password again")
            accessibleName: qsTr("The same password again")
            submitOnReturn: false
            allowEmpty: true
            copyable: false
            reveal: password.reveal
            onEdited: root.errorText = ""
            onReturnPressed: root.confirm()
            onSubmitted: secret => fields.taken = secret
        }
        Text {
            objectName: "strength"
            visible: root.making && text !== ""
            width: parent.width
            text: fields.strength === "easy" ? qsTr("Easy to guess: make it longer.") : fields.strength === "good" ? qsTr("Good password.") : fields.strength === "strong" ? qsTr("Strong password.") : ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            font.weight: Tokens.typographySmallWeight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
        Flow {
            width: parent.width
            spacing: Tokens.spacingSm

            CheckBox {
                id: show
                objectName: "showFilePassword"
                text: qsTr("Show the password")
            }
            Button {
                objectName: "proposeFilePassword"
                visible: root.making
                push: true
                text: qsTr("Suggest One")
                Accessible.name: qsTr("Suggest a password for the file")
                onClicked: {
                    const secret = root.devices.propose();
                    for (const field of [password, again]) {
                        field.clear();
                        field.type(secret);
                    }
                    show.checked = true;
                    root.errorText = "";
                    fields.strength = root.devices.strength(secret);
                }
            }
        }
    }

    bodyComponent: Component {
        Form {}
    }
}
