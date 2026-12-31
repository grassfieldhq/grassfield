pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The passwords between the person's devices (docs/specs/passwords.md, "Between devices"): off, what it is and the two ways to begin; on, the file, when both
// sides were last the same, what stands in the way, and the question when passwords are gone from one side.
Sheet {
    id: root

    // Main.qml.
    required property var win
    readonly property var devices: root.win.backend.devices

    // The file dialogs and the sheet that turns it off are the window's.
    signal createAsked
    signal useAsked
    signal againAsked
    signal offAsked

    title: qsTr("Passwords Between Devices")
    message: root.devices.on ? "" : qsTr("Grassfield keeps the passwords of your websites in a KeePass file too, encrypted with a password of its own. Put it in a folder that Nextcloud, Syncthing or a drive already carries between your devices. Another computer with Grassfield reads it, and so do KeePassXC, KeePassDX, KeePassium and Strongbox, on a phone too.")
    panelWidth: Tokens.passwordsPlanWidth
    confirmText: qsTr("Done")
    showCancel: false
    onAccepted: root.devices.conceal()
    onCanceled: root.devices.conceal()

    component Words: Text {
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyBodyLineHeight
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
    }

    // Something to look at, with its sign.
    component Notice: Item {
        id: notice
        property alias text: words.text

        visible: words.text !== ""
        width: parent.width
        height: Math.max(sign.height, words.implicitHeight)
        Accessible.role: Accessible.AlertMessage
        Accessible.name: words.text

        Icon {
            id: sign
            name: "exclamationmark-triangle"
            size: Tokens.menuIconSize
            color: Appearance.colors.text
        }
        Words {
            id: words
            x: sign.width + Tokens.spacingSm
            width: parent.width - x
            Accessible.ignored: true
        }
    }

    component Off: Column {
        spacing: Tokens.spacingMd

        Words {
            objectName: "devicesLimits"
            width: parent.width
            text: qsTr("Your network places, your passkeys and your one-time codes are not in the file. Grassfield has no server and sends nothing itself.")
            color: Appearance.windowSecondary
        }
        Flow {
            width: parent.width
            spacing: Tokens.spacingSm

            Button {
                objectName: "createFile"
                push: true
                enabled: !root.devices.busy
                text: qsTr("Create a File…")
                onClicked: root.createAsked()
            }
            Button {
                objectName: "useFile"
                push: true
                enabled: !root.devices.busy
                text: qsTr("Use a File From Another Device…")
                onClicked: root.useAsked()
            }
        }
    }

    component On: Column {
        id: on
        readonly property string question: root.devices.goneFrom
        readonly property bool one: root.devices.gone === 1
        spacing: Tokens.spacingMd

        Rectangle {
            width: parent.width
            height: facts.height
            radius: Tokens.radiusGroup
            color: Appearance.colors.groupFill
            border.width: Appearance.increaseContrast ? Tokens.controlBorderWidth : 0
            border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)

            Column {
                id: facts
                width: parent.width

                Fact {
                    objectName: "devicesFile"
                    label: qsTr("File")
                    value: qsTr("%1, in %2", "the name of a file, and its folder").arg(root.devices.file).arg(root.devices.folder)
                }
                Fact {
                    objectName: "devicesLast"
                    //: When the passwords here and in the file were last the same.
                    label: qsTr("Last synced")
                    value: root.devices.last !== "" ? root.devices.last : qsTr("Not yet")

                    Button {
                        objectName: "devicesNow"
                        push: true
                        enabled: !root.devices.running && !root.devices.busy
                        text: root.devices.running ? qsTr("Syncing…") : qsTr("Sync Now")
                        onClicked: root.devices.now()
                    }
                }
                Fact {
                    objectName: "devicesPassword"
                    label: qsTr("Its password")
                    // As many dots for every password (DetailPane.qml).
                    value: root.devices.shown !== "" ? root.devices.shown : "●●●●●●●●"
                    spoken: root.devices.shown !== "" ? root.devices.shown : qsTr("hidden")
                    last: true

                    Button {
                        objectName: "devicesShow"
                        push: true
                        enabled: !root.win.backend.waiting
                        text: root.devices.shown !== "" ? qsTr("Hide") : qsTr("Show")
                        Accessible.name: root.devices.shown !== "" ? qsTr("Hide the password of the file") : qsTr("Show the password of the file")
                        onClicked: root.devices.shown !== "" ? root.devices.conceal() : root.devices.reveal()
                    }
                    Button {
                        objectName: "devicesCopy"
                        push: true
                        enabled: !root.win.backend.waiting
                        text: qsTr("Copy")
                        Accessible.name: qsTr("Copy the password of the file")
                        onClicked: root.devices.copy()
                    }
                }
            }
        }

        // (whoever loses this computer loses them: it is said where one could believe the contrary)
        Words {
            objectName: "devicesCodes"
            visible: root.win.backend.codes.count > 0
            width: parent.width
            text: qsTr("Your one-time codes are not in the file. They are only in the Vault of this computer, and in its backups.")
            color: Appearance.windowSecondary
        }
        Notice {
            objectName: "devicesTrouble"
            text: on.question === "file" ? (on.one ? qsTr("1 password is no longer in the file. Nothing was deleted here: was it you, on another device?")
                    : qsTr("%n passwords are no longer in the file. Nothing was deleted here: was it you, on another device?", "", root.devices.gone))
                : on.question === "vault" ? (on.one ? qsTr("1 password of the file is no longer in the Vault of this computer. Nothing was deleted in the file: was it you?")
                    : qsTr("%n passwords of the file are no longer in the Vault of this computer. Nothing was deleted in the file: was it you?", "", root.devices.gone))
                : root.devices.trouble
        }
        Notice {
            objectName: "devicesUnfit"
            text: root.devices.unfit === 0 ? "" : root.devices.unfit === 1 ? qsTr("1 password holds “%1” or starts with a space. The Vault of this computer has no password of its own and would change it, so it stays in the file: what is here may be missing, older or changed.").arg("\\")
                : qsTr("%n passwords hold “%1” or start with a space. The Vault of this computer has no password of its own and would change them, so they stay in the file: what is here may be missing, older or changed.", "", root.devices.unfit).arg("\\")
        }
        Notice {
            objectName: "devicesEasy"
            text: root.devices.easy ? qsTr("The password of this file is easy to guess, and whoever has the file can try for as long as they like. Give the file a longer one in the app that made it, then type it here.") : ""
        }
        Flow {
            visible: on.question !== ""
            width: parent.width
            spacing: Tokens.spacingSm

            Button {
                objectName: "devicesRestore"
                push: true
                enabled: !root.devices.running
                text: on.question === "file" ? (on.one ? qsTr("Put It Back in the File") : qsTr("Put Them Back in the File")) : on.one ? qsTr("Bring It Back Here") : qsTr("Bring Them Back Here")
                onClicked: root.devices.answer(false)
            }
            Button {
                objectName: "devicesDelete"
                push: true
                destructive: true
                enabled: !root.devices.running
                text: on.question === "file" ? (on.one ? qsTr("Delete It Here Too") : qsTr("Delete Them Here Too")) : on.one ? qsTr("Delete It in the File Too") : qsTr("Delete Them in the File Too")
                onClicked: root.devices.answer(true)
            }
        }
        Flow {
            width: parent.width
            spacing: Tokens.spacingSm

            Button {
                objectName: "devicesAgain"
                visible: root.devices.otherPassword
                push: true
                enabled: !root.devices.busy
                text: qsTr("Type Its New Password…")
                onClicked: root.againAsked()
            }
            Button {
                objectName: "devicesOff"
                push: true
                enabled: !root.devices.busy
                text: qsTr("Turn Off…")
                onClicked: root.offAsked()
            }
        }
    }

    bodyComponent: Component {
        Loader {
            width: parent ? parent.width : 0
            sourceComponent: root.devices.on ? onBody : offBody
        }
    }
    Component {
        id: offBody
        Off {}
    }
    Component {
        id: onBody
        On {}
    }
}
