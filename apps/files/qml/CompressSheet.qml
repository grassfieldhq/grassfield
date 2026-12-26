import QtQuick
import Grassfield.Ui

// Compress As… (docs/specs/files.md "Archives: formats and passwords"): the archive's name and format, and a password for a zip. The format stays for
// the next time in this window; a password never does.
Sheet {
    id: root
    required property var app
    property var urls: []
    property var folder: null
    // The name Files proposed: it follows the format until another one is typed.
    property string proposed: ""

    // `folder`: the listing that selects the archive.
    function ask(urls: var, folder: var, back: Item): void {
        if (urls.length === 0)
            return;
        root.urls = urls;
        root.folder = folder;
        root.focusBack = back;
        root.forget();
        root.propose();
        root.open();
        nameField.forceActiveFocus();
        nameField.selectAll();
    }

    function propose(): void {
        root.proposed = root.app.compressName(root.urls, format.value);
        nameField.text = root.proposed;
    }

    function forget(): void {
        password.text = "";
        again.text = "";
    }

    function nameOf(url: url): string {
        return DisplayName.text(decodeURIComponent(String(url).substring(String(url).lastIndexOf("/") + 1)));
    }

    readonly property bool takesPassword: format.value === "zip"

    title: root.urls.length === 1 ? qsTr("Compress “%1”").arg(root.nameOf(root.urls[0])) : qsTr("Compress %n Items", "", root.urls.length)
    confirmText: qsTr("Compress")
    confirmEnabled: nameField.text.trim() !== ""
    confirmHandler: () => {
        const secret = root.takesPassword ? password.text : "";
        if (secret !== (root.takesPassword ? again.text : "")) {
            again.forceActiveFocus();
            again.selectAll();
            return qsTr("The two passwords aren’t the same.");
        }
        return root.app.compressAs(root.urls, {name: nameField.text, format: format.value, password: secret}, root.folder);
    }
    onShownChanged: if (!root.shown)
        root.forget()

    Column {
        width: parent.width
        spacing: Tokens.spacingSm

        TextField {
            id: nameField
            objectName: "archiveName"
            width: parent.width
            placeholderText: qsTr("Name")
            accessibleName: qsTr("Name of the archive")
            onTextChanged: root.errorText = ""
        }

        ComboBox {
            id: format
            objectName: "archiveFormat"
            accessibleName: qsTr("Format")
            model: [
                {id: "zip", text: qsTr("Zip (%1)").arg(".zip")},
                {id: "7z", text: qsTr("7-Zip (%1)").arg(".7z")},
                {id: "tar.zst", text: qsTr("Tar, Zstandard (%1)").arg(".tar.zst")},
                {id: "tar.gz", text: qsTr("Tar, gzip (%1)").arg(".tar.gz")},
                {id: "tar.xz", text: qsTr("Tar, xz (%1)").arg(".tar.xz")}
            ]
            value: "zip"
            onPicked: id => {
                format.value = id;
                root.errorText = "";
                if (nameField.text === root.proposed)
                    root.propose();
            }
        }

        TextField {
            id: password
            objectName: "archivePassword"
            visible: root.takesPassword
            width: parent.width
            placeholderText: qsTr("Password (optional)")
            accessibleName: qsTr("Password (optional)")
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
            onTextChanged: root.errorText = ""
        }

        TextField {
            id: again
            objectName: "archivePasswordAgain"
            visible: root.takesPassword && password.text !== ""
            width: parent.width
            placeholderText: qsTr("The same password again")
            accessibleName: qsTr("The same password again")
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
            onTextChanged: root.errorText = ""
        }

        Text {
            objectName: "archiveNote"
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            text: !root.takesPassword ? qsTr("Not every computer opens this format.")
                : password.text === "" ? qsTr("Every computer opens this format.")
                : qsTr("The names of the files stay visible, their content doesn’t. Some computers need an application to open it. Files doesn’t keep the password.")
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }
    }
}
