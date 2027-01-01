pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui
import "../services/PhoneCameraLogic.js" as Logic

// Use My Phone as a Camera, Scan with My Phone (docs/specs/phone-camera.md, "The panel"; ADR-0119): the code the phone reads with what it will
// say, then what the phone does. PhoneCamera runs the program and holds the state; closed before a phone came, this panel ends it.
Dialog {
    id: root

    readonly property var now: PhoneCamera.state
    readonly property bool scans: root.now.use === "documents"
    readonly property bool waiting: root.now.phase === "waiting"
    readonly property bool joined: root.now.phase === "joined"
    readonly property bool starting: root.now.phase === "starting"
    readonly property bool over: !root.waiting && !root.joined && !root.starting
    // The name the apps show, in their words.
    readonly property string cameraName: root.now.shown || root.now.camera

    title: root.scans ? qsTr("Scan with My Phone") : qsTr("Use My Phone as a Camera")
    message: root.waiting ? (root.scans ? qsTr("Any phone with a browser can do it, on the same network as this computer. Its photos and files come straight here.") : qsTr("Any phone with a browser can do it, on the same network as this computer. Its pictures come straight here.")) : ""
    sheet: true
    panelWidth: Tokens.panelPhoneCameraWidth

    readonly property string phoneName: {
        switch (root.now.phone) {
        case "iphone":
            return qsTr("Your iPhone is connected.");
        case "ipad":
            return qsTr("Your iPad is connected.");
        }
        return qsTr("Your phone is connected.");
    }

    // What a phone that is there does, or is asked to do.
    readonly property string doing: {
        if (root.now.live === "live")
            return root.now.everywhere ? qsTr("Its camera is on. In an app, choose “%1” among the cameras.").arg(root.now.shown) : qsTr("Its camera is on, as “%1”, for the apps that ask the system for a camera.").arg(root.now.shown);
        if (root.now.live === "paused")
            return qsTr("No picture comes from it. Keep its page open and its screen on.");
        if (root.now.live === "none")
            return qsTr("This computer has nowhere to show its camera now: another app may use “%1”. Close that app, then start the camera again on the phone.").arg(root.cameraName || qsTr("Phone Camera"));
        if (!root.scans)
            return qsTr("Choose Start Camera on the phone.");
        if (root.now.pages > 0)
            return qsTr("%n page(s) received", "", root.now.pages);
        return root.now.files.length > 0 ? "" : qsTr("Take photos of the pages on the phone, or choose files, then send them.");
    }

    readonly property string saved: {
        const files = root.now.files;
        if (files.length === 0)
            return "";
        return files.length === 1 ? qsTr("“%1” is in Downloads.").arg(Logic.nameOf(files[0])) : qsTr("%n files are in Downloads.", "", files.length);
    }

    // Why there is no code, and what to do about it.
    readonly property string reason: {
        if (root.now.phase === "closed")
            return qsTr("The firewall of this computer keeps the phone out. Turning on Connect opens it to the devices of your network: do it in Settings › Connect, then come back here.");
        switch (root.now.why) {
        case "late":
            return qsTr("No phone came, so the code no longer works.");
        case "silent":
            return qsTr("The phone went silent, so it was disconnected.");
        case "long":
            return qsTr("The phone was connected for twelve hours, so it was disconnected.");
        case "left":
            return qsTr("The phone was disconnected.");
        case "network":
            return qsTr("This computer is not on a home or office network. Connect it to the same network as your phone.");
        case "port":
            return qsTr("The ports that a phone can reach are all in use.");
        case "downloads":
            return qsTr("There is no Downloads folder on this computer to receive the pages.");
        case "sandbox":
            return qsTr("The kernel that runs is too old to do this safely.");
        }
        return root.now.phase === "ended" ? qsTr("It could not start: a part of Grassfield is missing or does not answer.") : "";
    }

    onRejected: Popups.close()

    component Words: Text {
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyBodyLineHeight
        Accessible.role: Accessible.StaticText
        Accessible.name: text
    }
    component Note: Words {
        color: Appearance.colors.textSecondary
        font.pixelSize: Tokens.typographyCalloutSize
        lineHeight: Tokens.typographyCalloutLineHeight
    }

    content: [
        Item {
            visible: root.starting
            width: parent.width
            height: visible ? spinner.height + 2 * Tokens.spacingLg : 0

            Spinner {
                id: spinner
                running: root.starting
                anchors.centerIn: parent
                Accessible.name: qsTr("Preparing the code…")
            }
        },
        Words {
            objectName: "reason"
            visible: root.over && text !== ""
            width: parent.width
            text: root.reason
            Accessible.role: Accessible.AlertMessage
        },
        Row {
            visible: root.waiting
            width: parent.width
            spacing: Tokens.spacingLg

            Column {
                id: codeColumn
                spacing: Tokens.spacingSm

                QrCode {
                    id: qr
                    objectName: "code"
                    code: PhoneCamera.code ? PhoneCamera.code.code : null
                    accessibleName: qsTr("A code that opens the page on your phone")
                }
                Button {
                    objectName: "another"
                    visible: root.now.codes.length > 1
                    width: qr.width
                    text: qsTr("Another Network")
                    onClicked: PhoneCamera.another()
                }
                Note {
                    visible: root.now.codes.length > 1
                    width: qr.width
                    text: PhoneCamera.code === null ? "" : PhoneCamera.code.wireless ? qsTr("Wi-Fi, %1").arg(Logic.hostOf(PhoneCamera.code.address)) : qsTr("Cable, %1").arg(Logic.hostOf(PhoneCamera.code.address))
                }
            }

            Column {
                width: parent.width - (qr.visible ? codeColumn.width + parent.spacing : 0)
                spacing: Tokens.spacingSm

                Repeater {
                    model: [
                        qr.visible ? qsTr("1. Read the code with the phone’s camera, and open its page.") : qsTr("1. Open this address in the phone’s browser:"),
                        qsTr("2. Your phone will say that it does not know this computer. That is expected: the page comes from here, not from the internet. On an iPhone, tap Show Details, then the link that visits the website. On Android, tap Advanced, then the link that continues."),
                        root.scans ? qsTr("3. Take photos of the pages, or choose files, then send them.") : qsTr("3. Tap Start Camera, and allow the camera.")
                    ]

                    delegate: Column {
                        id: step
                        required property int index
                        required property string modelData
                        width: parent.width
                        spacing: Tokens.spacingXs

                        Words {
                            width: parent.width
                            text: step.modelData
                        }
                        // Without qrencode: to be typed, or sent to a paired phone below.
                        TextEdit {
                            visible: step.index === 0 && !qr.visible
                            width: parent.width
                            text: visible && PhoneCamera.code ? PhoneCamera.code.address : ""
                            textFormat: TextEdit.PlainText
                            readOnly: true
                            selectByMouse: true
                            activeFocusOnTab: visible
                            wrapMode: TextEdit.WrapAnywhere
                            color: Appearance.colors.text
                            selectionColor: Appearance.colors.selection
                            selectedTextColor: Appearance.colors.selectionText
                            font.family: Tokens.typographyMonoFamily
                            font.pixelSize: Tokens.typographyBodySize
                            Accessible.role: Accessible.StaticText
                            Accessible.name: qsTr("The address of the page")
                        }
                    }
                }
                Flow {
                    visible: PhoneCamera.takers.length > 0
                    width: parent.width
                    spacing: Tokens.spacingSm

                    Repeater {
                        model: root.waiting ? PhoneCamera.takers : []

                        delegate: Button {
                            required property var modelData
                            text: PhoneCamera.sentTo === modelData.id ? qsTr("Sent to “%1”").arg(modelData.name) : qsTr("Open on “%1”").arg(modelData.name)
                            enabled: PhoneCamera.sentTo !== modelData.id
                            onClicked: PhoneCamera.send(modelData)
                        }
                    }
                }
                Note {
                    visible: PhoneCamera.sendFailed
                    width: parent.width
                    text: qsTr("The page was not sent. Read the code instead.")
                    Accessible.role: Accessible.AlertMessage
                }
            }
        },
        Column {
            visible: root.waiting && !root.scans
            width: parent.width
            spacing: Tokens.spacingSm

            Note {
                width: parent.width
                text: root.now.camera !== "" ? qsTr("Your apps will see it as “%1”, beside the camera of this computer.").arg(root.now.camera) : qsTr("On this computer, only the apps that ask the system for a camera will see it, and most browsers do not. For all apps, run this once in a terminal, then ask for a new code:")
            }
            Row {
                visible: root.now.camera === ""
                width: parent.width
                spacing: Tokens.spacingSm

                Note {
                    id: command
                    objectName: "setup"
                    width: parent.width - copy.width - parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    text: PhoneCamera.setup
                    color: Appearance.colors.text
                    font.family: Tokens.typographyMonoFamily
                }
                Button {
                    id: copy
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Copy")
                    Accessible.name: qsTr("Copy the Command")
                    onClicked: Quickshell.execDetached(Apps.helperScoped(["wl-copy", "--", PhoneCamera.setup], "Grassfield copy"))
                }
            }
            Note {
                width: parent.width
                text: qsTr("With Android 14 or later, a cable also works without this page: in the phone’s USB options, choose Webcam.")
            }
        },
        Note {
            visible: root.waiting
            width: parent.width
            text: (PhoneCamera.wallSays === "other" ? qsTr("This computer has a firewall of its own: it must let your network reach TCP port %1.").arg(root.now.port) + " " : "") + qsTr("Do this on a network you trust: on another one, somebody could pass for this computer. Its certificate begins with %1.").arg(PhoneCamera.code ? PhoneCamera.code.fingerprint : "")
        },
        Column {
            visible: root.joined
            width: parent.width
            spacing: Tokens.spacingSm

            Words {
                width: parent.width
                text: root.phoneName
                font.weight: Tokens.typographyTitleWeight
            }
            Words {
                objectName: "doing"
                visible: text !== ""
                width: parent.width
                text: root.doing
            }
        },
        Words {
            objectName: "saved"
            visible: text !== ""
            width: parent.width
            text: root.saved
        }
    ]

    buttons: [
        Button {
            objectName: "show"
            visible: root.now.files.length > 0
            text: qsTr("Show in Files")
            onClicked: {
                Popups.close();
                PhoneCamera.reveal(root.now.files);
            }
        },
        Button {
            objectName: "stop"
            visible: root.joined
            text: qsTr("Disconnect")
            onClicked: {
                PhoneCamera.stop();
                Popups.close();
            }
        },
        Button {
            objectName: "close"
            visible: !root.joined
            text: qsTr("Close")
            onClicked: Popups.close()
        },
        Button {
            objectName: "again"
            visible: root.now.phase === "ended" || (root.waiting && root.now.camera === "" && !root.scans)
            text: qsTr("New Code")
            primary: root.now.phase === "ended"
            onClicked: PhoneCamera.again()
        },
        Button {
            objectName: "connect"
            visible: root.now.phase === "closed"
            text: qsTr("Open Connect Settings")
            primary: true
            onClicked: {
                Popups.close();
                SettingsApp.openSection("connect", undefined);
            }
        },
        Button {
            objectName: "done"
            visible: root.joined
            text: qsTr("Done")
            primary: true
            onClicked: Popups.close()
        }
    ]
}
