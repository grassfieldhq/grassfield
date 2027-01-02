pragma ComponentBehavior: Bound
import QtCore
import QtQuick
import QtQuick.Dialogs
import Grassfield.Ui
import "Backups.js" as Backups

// Backups > Add a Place… and Use Existing Backups… (ADR-0104 sections 3, 4 and 8): a folder or a disk, a shared folder, a WebDAV server, a
// cloud of the person's own rclone, online storage or a server; with
// `connect`, the recovery key or the recovery sheet too. A place that turns out to hold backups of another key asks for it here
// (needsKey). The keys typed live only in the fields and in the one request, which goes to the program's standard input: the fields
// are emptied when it goes, and on Cancel, Esc, success and the window closing (Main.qml endPrivateSheets). The recovery key alone, which is
// copied from a paper, can be shown as it is typed, and stays when it is refused, to be corrected. It is hidden at first: it may be another
// program's password, which the person chose.
Sheet {
    id: root

    required property var system
    // Use Existing Backups…: nothing is created, the place must hold backups.
    property bool connect: false
    readonly property string tag: "backup.setup.act"
    readonly property bool busy: root.system.busy(root.tag)
    readonly property Form form: root.bodyItem as Form
    // rclone is there: three kinds of places go through it.
    property bool hasRclone: false
    readonly property bool needsRclone: !root.hasRclone && Backups.THROUGH_RCLONE.indexOf(root.kind) >= 0
    property string kind: "folder"
    // The clouds of the person's own rclone, asked for when that kind is picked; null until they are there.
    property var clouds: null
    property string cloud: ""
    readonly property string cloudsTag: "backup.clouds"
    property string folderPath: ""
    property string sheetPath: ""
    // The request the fields make; null while one is missing.
    readonly property var request: root.form === null || root.needsRclone ? null : Backups.setupRequest(root.kind, {
        name: root.form.nameField.text, path: root.folderPath, bucket: root.form.bucketField.text, remote: root.cloud,
        endpoint: root.kind === "webdav" ? root.form.urlField.text : root.form.endpointField.text, password: root.form.passwordField.text,
        region: root.form.regionField.text, accessKey: root.form.accessKeyField.text, secretKey: root.form.secretKeyField.text,
        host: root.kind === "smb" ? root.form.shareField.text : root.form.hostField.text, port: root.form.portField.text, user: root.form.userField.text, folder: root.form.folderField.text,
        plain: root.form.plainSwitch.checked, key: root.form.keyField.text, sheet: root.sheetPath}, root.connect)

    // The place is there. `sheetSaved`: its key is already on a saved recovery sheet.
    signal added(bool sheetSaved)
    // Install rclone…: Main.qml opens the sheet that says how.
    signal setupRequested(string id)

    title: root.connect ? qsTr("Use existing backups") : qsTr("Add a place for the backups")
    message: root.connect ? qsTr("Choose where they are, then give their recovery key or their recovery sheet.")
        : qsTr("The first backup copies everything and can take hours. The next ones only add what changed.")
    confirmText: root.connect ? qsTr("Use These Backups") : qsTr("Add Place")
    confirmEnabled: !root.busy && root.request !== null
    holdInput: root.busy
    confirmHandler: () => {
        const started = root.system.backup("setup", [], root.request, root.tag);
        root.clearPasswords();
        if (!started)
            return root.system.dev ? qsTr("Not applied in a dev session.") : qsTr("The place cannot be added now.");
        return false;
    }

    function clearSecrets(): void {
        root.clearPasswords();
        if (root.form === null)
            return;
        root.form.keyField.text = "";
        root.form.showKeyBox.checked = false;
    }

    function clearPasswords(): void {
        if (root.form === null)
            return;
        root.form.secretKeyField.text = "";
        root.form.passwordField.text = "";
    }

    function pickKind(id: string): void {
        root.kind = id;
        root.errorText = "";
        if (id === "rclone" && root.hasRclone && root.clouds === null)
            root.system.backup("clouds", [], null, root.cloudsTag);
    }

    function openFor(connect: bool): void {
        root.connect = connect;
        root.kind = "folder";
        root.folderPath = "";
        root.sheetPath = "";
        root.clouds = null;
        root.cloud = "";
        root.form?.clear();
        root.open();
    }

    BackupWords {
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
            if (tag === root.cloudsTag) {
                const list = Backups.parseAnswer(ok, output);
                root.clouds = Backups.parseClouds(list);
                root.cloud = root.clouds[0]?.id ?? "";
                if (!list.ok && root.kind === "rclone")
                    root.errorText = words.reason(list.reason);
                return;
            }
            if (tag !== root.tag)
                return;
            const answer = Backups.parseAnswer(ok, output);
            if (answer.ok) {
                root.close();
                root.added(answer.sheet === true);
                return;
            }
            // The place holds backups already: the same sheet asks for their key.
            if (answer.reason === "needsKey")
                root.connect = true;
            root.errorText = words.reason(answer.reason);
        }
    }

    FolderDialog {
        id: folderDialog
        title: root.connect ? qsTr("Choose the folder or the disk of the backups") : qsTr("Choose a folder or a disk")
        onAccepted: {
            root.folderPath = Backups.pathOf(selectedFolder);
            root.errorText = "";
        }
    }

    FileDialog {
        id: sheetDialog
        title: qsTr("Choose the recovery sheet")
        nameFilters: [qsTr("Texts (%1)").arg("*.txt"), qsTr("All files (%1)").arg("*")]
        currentFolder: StandardPaths.standardLocations(StandardPaths.HomeLocation)[0]
        onAccepted: {
            root.sheetPath = Backups.pathOf(selectedFile);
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

    // A chosen path and the button that chooses it.
    component Chosen: Item {
        id: chosen
        property string path: ""
        property string none: ""
        property string buttonText: ""
        signal pressed

        width: parent.width
        height: Math.max(button.height, label.height)

        ElidedText {
            id: label
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            width: button.x - Tokens.spacingSm
            elide: Text.ElideMiddle
            text: chosen.path !== "" ? chosen.path : chosen.none
            color: chosen.path !== "" ? Appearance.colors.text : Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
        }

        Button {
            id: button
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            push: true
            text: chosen.buttonText
            onClicked: chosen.pressed()
        }
    }

    component Form: Column {
        id: form
        readonly property alias nameField: name
        readonly property alias endpointField: endpoint
        readonly property alias urlField: url
        readonly property alias shareField: share
        readonly property alias plainSwitch: plain
        readonly property alias passwordField: password
        readonly property alias bucketField: bucket
        readonly property alias regionField: region
        readonly property alias accessKeyField: accessKey
        readonly property alias secretKeyField: secretKey
        readonly property alias hostField: host
        readonly property alias portField: port
        readonly property alias userField: user
        readonly property alias folderField: folder
        readonly property alias keyField: key
        readonly property alias showKeyBox: showKey

        function clear(): void {
            for (const f of [name, endpoint, url, share, bucket, region, accessKey, secretKey, host, port, user, password, folder, key])
                f.text = "";
            plain.checked = false;
        }

        spacing: Tokens.spacingSm

        ComboBox {
            objectName: "backupKind"
            width: parent.width
            accessibleName: qsTr("Kind of place")
            model: [{id: "folder", text: qsTr("Folder or Disk")}, {id: "smb", text: qsTr("Shared Folder")}, {id: "webdav", text: qsTr("Nextcloud or WebDAV")},
                {id: "rclone", text: qsTr("Cloud")}, {id: "s3", text: qsTr("Online Storage")}, {id: "sftp", text: qsTr("Server")}]
            value: root.kind
            onPicked: id => root.pickKind(id)
        }

        StateMessage {
            objectName: "backupNeedsRclone"
            visible: root.needsRclone
            width: parent.width
            leading: true
            text: words.reason("rclone")
            actionText: qsTr("Install rclone…")
            onActionTriggered: {
                root.cancel();
                root.setupRequested("rclone-setup");
            }
        }

        StateMessage {
            objectName: "backupNoCloud"
            visible: root.kind === "rclone" && !root.needsRclone && root.clouds !== null && root.clouds.length === 0 && root.errorText === ""
            width: parent.width
            leading: true
            text: qsTr("No cloud is set up yet")
            detail: qsTr("Type “rclone config” in a terminal to connect Google Drive, OneDrive or another one, then open this sheet again.")
        }
        ComboBox {
            objectName: "backupCloud"
            visible: root.kind === "rclone" && (root.clouds?.length ?? 0) > 0
            width: parent.width
            accessibleName: qsTr("Cloud")
            model: root.clouds ?? []
            value: root.cloud
            onPicked: id => root.cloud = id
        }

        Chosen {
            visible: root.kind === "folder"
            path: root.folderPath
            none: qsTr("No folder chosen")
            buttonText: qsTr("Choose Folder…")
            onPressed: folderDialog.open()
        }
        Caption {
            visible: root.kind === "folder"
            text: root.connect ? qsTr("Choose the folder “Grassfield Backups”, or the one that holds it.")
                : qsTr("A folder “Grassfield Backups” is made there. Nothing else on the disk changes.")
        }

        Field {
            id: share
            visible: root.kind === "smb" && !root.needsRclone
            placeholderText: qsTr("Address (smb://server/folder)")
        }
        Field {
            id: url
            visible: root.kind === "webdav" && !root.needsRclone
            placeholderText: qsTr("Address (https://…)")
            onTextChanged: plain.checked = false // accepted once, for one address
        }
        Field {
            id: endpoint
            visible: root.kind === "s3"
            placeholderText: qsTr("Address (https://…)")
            onTextChanged: plain.checked = false
        }
        SettingsRow {
            visible: root.kind === "s3" && Backups.isPlain(endpoint.text) || root.kind === "webdav" && !root.needsRclone && Backups.isPlain(url.text)
            width: parent.width
            title: qsTr("Connect without encryption")
            subtitle: words.reason("plain")
            Switch {
                id: plain
                accessibleName: qsTr("Connect without encryption")
                onToggled: root.errorText = ""
            }
        }
        Field {
            id: bucket
            visible: root.kind === "s3"
            placeholderText: qsTr("Bucket")
        }
        Field {
            id: region
            visible: root.kind === "s3"
            placeholderText: qsTr("Region (optional)")
        }
        Field {
            id: accessKey
            visible: root.kind === "s3"
            placeholderText: qsTr("Access key")
        }
        SecretField {
            id: secretKey
            visible: root.kind === "s3"
            placeholderText: qsTr("Secret key")
        }

        Field {
            id: host
            visible: root.kind === "sftp"
            placeholderText: qsTr("Server name or address")
        }
        Field {
            id: port
            visible: root.kind === "sftp"
            placeholderText: qsTr("Port (22)")
            inputMethodHints: Qt.ImhDigitsOnly
            validator: RegularExpressionValidator {
                regularExpression: /[0-9]{0,5}/
            }
        }
        Field {
            id: user
            visible: root.kind === "sftp" || (root.kind === "smb" || root.kind === "webdav") && !root.needsRclone
            placeholderText: qsTr("User name")
        }
        SecretField {
            id: password
            visible: (root.kind === "smb" || root.kind === "webdav") && !root.needsRclone
            placeholderText: qsTr("Password")
        }
        Field {
            id: folder
            visible: root.kind !== "folder" && !root.needsRclone
            placeholderText: qsTr("Folder (optional)")
        }
        Caption {
            visible: root.kind !== "folder" && !root.needsRclone
            text: {
                switch (root.kind) {
                case "s3":
                    return qsTr("Any storage that speaks S3: your provider gives these. The keys are kept in the Vault.");
                case "smb":
                    return qsTr("A folder that a Windows computer or a network drive shares. The password is kept in the Vault.");
                case "webdav":
                    return qsTr("Nextcloud shows this address in the settings of its files. If your account asks for a code too, make an app password there. The password is kept in the Vault.");
                case "rclone":
                    return qsTr("The clouds set up in rclone on this computer. rclone keeps their accounts itself.");
                }
                return qsTr("This computer must already connect to this server with an SSH key, without a password.");
            }
        }

        Field {
            id: name
            visible: (!root.connect || root.kind !== "folder") && !root.needsRclone
            placeholderText: qsTr("Name in the list (optional)")
            inputMethodHints: Qt.ImhNone
        }

        MenuSeparator {
            visible: root.connect
            width: parent.width
        }
        Field {
            id: key
            echoMode: showKey.checked ? TextInput.Normal : TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            visible: root.connect
            enabled: root.sheetPath === ""
            placeholderText: qsTr("Recovery key")
        }
        CheckBox {
            id: showKey
            objectName: "showKey"
            visible: root.connect && root.sheetPath === ""
            text: qsTr("Show the key")
        }
        Chosen {
            visible: root.connect
            path: root.sheetPath
            none: qsTr("Or the recovery sheet")
            buttonText: qsTr("Choose Sheet…")
            onPressed: sheetDialog.open()
        }
    }

    bodyComponent: Component {
        Form {}
    }
}
