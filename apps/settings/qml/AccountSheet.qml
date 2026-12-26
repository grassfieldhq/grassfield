pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs
import Grassfield.Ui
import "Users.js" as Users

// Users > an account (ADR-0077): its picture (Change Picture…, the system's file chooser, then AccountsService's own copy), its
// full name (Change…), its login name (read-only), the administrator right (a check row; giving it acts at once, removing it is
// asked first: RevokeAdmin in Main.qml), its password (Change Password…) and Remove Account… (asked first, RemoveAccountSheet).
// A step that opens another sheet closes this one (one sheet at a time). The account shown is the page's current state for
// its uid: a change made here or elsewhere shows at once, and an account removed elsewhere closes the sheet. The only
// administrator cannot lose the right, and neither the account in use nor a logged-in one can be removed: the control is
// dimmed and a line says why (the Backend refuses them again, accounts.h).
Sheet {
    id: root

    required property var system
    // The page's accounts.state (Users.parseState) and its answer count (Users.pictureUrl).
    property var accountsState: null
    property int generation: 0
    property real uid: -1
    readonly property var account: Users.accountOf(root.accountsState, root.uid)
    readonly property string tag: "accounts.act"
    readonly property bool busy: root.system.busy(root.tag)
    readonly property string removal: Users.removalBlock(root.accountsState, root.account)
    readonly property string demotion: Users.demotionBlock(root.accountsState, root.account)

    signal renameRequested(var account)
    signal passwordRequested(var account)
    signal removeRequested(var account)
    signal revokeRequested(var account)

    title: root.account ? Users.shownName(root.account) : ""
    confirmText: qsTr("Done")
    showCancel: false

    function openFor(uid: real): void {
        root.uid = uid;
        root.errorText = "";
        root.open();
    }

    // Leaves for another sheet.
    function handOver(signalFn: var): void {
        const a = root.account;
        root.close();
        signalFn(a);
    }

    onAccountChanged: {
        if (root.shown && root.account === null && root.accountsState !== null)
            root.close();
    }

    Connections {
        target: root.system.backend
        enabled: root.shown

        function onFailed(tag: string, reason: string): void {
            if (tag === root.tag)
                root.errorText = reason !== "" ? qsTr("The change was not made: %1.").arg(reason) : qsTr("The change was not made.");
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === root.tag && ok)
                root.errorText = "";
        }
    }

    // The system's file chooser (the desktop portal's Open panel in the session, ADR-0054); Esc changes nothing.
    FileDialog {
        id: pictureDialog
        title: qsTr("Choose a picture")
        nameFilters: [qsTr("Pictures (%1)").arg("*.png *.jpg *.jpeg")]
        onAccepted: {
            const url = String(selectedFile);
            const path = url.indexOf("file://") === 0 ? decodeURIComponent(url.substring(7)) : "";
            if (path === "" || root.account === null)
                return;
            if (!root.system.act("change picture", {op: "account.setPicture", uid: root.account.uid, file: path}, root.tag) && root.system.dev)
                root.errorText = qsTr("Not applied in a dev session.");
        }
    }

    bodyComponent: Component {
        Column {
            spacing: Tokens.spacingMd

            // The picture, as the lock and login screens draw it, and the login name under the full name.
            Row {
                spacing: Tokens.spacingMd

                AccountPicture {
                    name: root.account ? root.account.fullName : ""
                    loginName: root.account ? root.account.name : ""
                    source: Users.pictureUrl(root.account, root.generation)
                    textColor: Appearance.colors.text
                    fillColor: Appearance.chipFill
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.spacingXs

                    Text {
                        textFormat: Text.PlainText
                        text: root.account ? root.account.name : ""
                        color: Appearance.colors.textSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                        Accessible.role: Accessible.StaticText
                        Accessible.name: qsTr("Account name: %1").arg(text)
                    }

                    Button {
                        push: true
                        enabled: !root.busy && root.account !== null
                        text: qsTr("Change Picture…")
                        Accessible.name: qsTr("Change the picture of %1").arg(root.title)
                        onClicked: pictureDialog.open()
                    }
                }
            }

            SettingsGroup {
                SettingsRow {
                    title: qsTr("Full name")
                    valueText: root.account && root.account.fullName !== "" ? root.account.fullName : qsTr("None")

                    Button {
                        push: true
                        enabled: !root.busy && root.account !== null
                        text: qsTr("Change…")
                        Accessible.name: qsTr("Change the full name")
                        onClicked: root.handOver(a => root.renameRequested(a))
                    }
                }

                SettingsRow {
                    check: true
                    title: qsTr("Administrator")
                    subtitle: root.demotion === "lastAdmin" ? qsTr("This is the only administrator account. Make another account an administrator first.")
                        : qsTr("Can install apps, change system settings and manage these accounts.")
                    checkedState: root.account !== null && root.account.admin
                    checkEnabled: !root.busy && root.account !== null && root.demotion === ""
                    onCheckToggled: on => {
                        if (root.account === null)
                            return;
                        if (on) {
                            if (!root.system.act("make administrator", {op: "account.setAdmin", uid: root.account.uid, admin: true}, root.tag) && root.system.dev)
                                root.errorText = qsTr("Not applied in a dev session.");
                        } else {
                            root.handOver(a => root.revokeRequested(a));
                        }
                    }
                }

                SettingsRow {
                    title: qsTr("Password")

                    Button {
                        push: true
                        enabled: !root.busy && root.account !== null
                        text: qsTr("Change Password…")
                        Accessible.name: qsTr("Change the password of %1").arg(root.title)
                        onClicked: root.handOver(a => root.passwordRequested(a))
                    }
                }
            }

            SettingsGroup {
                SettingsRow {
                    title: qsTr("Remove this account")
                    subtitle: root.removal === "self" ? qsTr("This is the account you are using.")
                        : root.removal === "signedIn" ? qsTr("This person is logged in. They must log out first.")
                        : root.removal === "unknown" ? qsTr("Can’t tell whether this person is logged in.")
                        : root.removal === "lastAdmin" ? qsTr("This is the only administrator account.")
                        : ""

                    Button {
                        push: true
                        enabled: !root.busy && root.removal === ""
                        text: qsTr("Remove Account…")
                        onClicked: root.handOver(a => root.removeRequested(a))
                    }
                }
            }
        }
    }
}
