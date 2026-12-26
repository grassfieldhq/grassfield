pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Connect.js" as Connect

// Connect > a paired device (docs/specs/connect.md): its state, Make It Ring, what it may do (R-6.14.4: one switch per permission,
// written at once and kept by the service; what this computer may do with it, then what it may do here; only the permissions this device can use, and under them what it has not, R-6.14.6) and Unpair…. Live: it reads the pane's device,
// so a switch shows what the service recorded.
Sheet {
    id: root

    property ConnectPage page: null
    property string deviceId: ""
    readonly property var device: root.page ? root.page.deviceOf(root.deviceId) : null

    readonly property var switches: Connect.switches(root.device)

    signal unpairRequested(string id, string name)

    title: root.device ? root.device.name : ""
    confirmText: qsTr("Done")
    showCancel: false

    function openFor(id: string): void {
        root.deviceId = id;
        root.open();
    }

    function titleOf(permission: string): string {
        return permission === "notifications" ? qsTr("Show its notifications here") : permission === "calls" ? qsTr("Say who is calling") : permission === "files" ? qsTr("Send files and links here")
            : permission === "clipboard" ? qsTr("Share the clipboard")
            : permission === "session" ? qsTr("Ask what is open here")
            : permission === "control" ? qsTr("Move the pointer and type here")
            : permission === "messages" ? qsTr("Read and send its text messages") : permission === "browse" ? qsTr("Open its files")
            : permission === "input" ? qsTr("Use this mouse and keyboard on it")
            : permission === "media" ? qsTr("Control what is playing") : permission === "volume" ? qsTr("Change this computer’s volume") : qsTr("Receive this computer’s notifications");
    }

    function lineOf(permission: string): string {
        return permission === "calls" ? qsTr("The name or the number of who is calling comes here. To answer here, connect the phone in Bluetooth.")
            : permission === "files" ? qsTr("Files go to Downloads, links open in the browser, text goes to the clipboard.")
            : permission === "clipboard" ? (root.handheld ? qsTr("What you copy here can be pasted there, except passwords. What you copy there is sent from its KDE Connect app.")
                                                          : qsTr("What you copy on one can be pasted on the other, except passwords."))
            : permission === "session" ? qsTr("To resume this session there: the names of your desktops, apps and documents, and the documents that are chosen. Only while this computer is unlocked.")
            : permission === "control" ? qsTr("As if it were this computer’s own mouse and keyboard. Only while this computer is unlocked.")
            : permission === "messages" ? qsTr("In the Messages app. The names of its contacts are kept here while this is on.")
            : permission === "browse" ? qsTr("In the sidebar of Files. Its app says which folders it shows.")
            : permission === "input" ? qsTr("Push the pointer past the edge of the screen to go there. That computer must allow it in its own Settings.")
            : permission === "media" ? qsTr("Each of the two controls the other’s music and videos.")
            : permission === "mirror" ? qsTr("Their whole text is sent to the device.") : "";
    }

    // A phone's system lets no app read its clipboard in the background: its copies need a tap there.
    readonly property bool handheld: root.device !== null && (root.device.kind === "phone" || root.device.kind === "tablet")

    function shortOf(permission: string): string {
        return permission === "notifications" ? qsTr("its notifications") : permission === "calls" ? qsTr("who is calling") : permission === "files" ? qsTr("files and links") : permission === "clipboard" ? qsTr("the clipboard")
            : permission === "messages" ? qsTr("its text messages") : permission === "browse" ? qsTr("its files") : permission === "control" ? qsTr("its pointer and keyboard")
            : permission === "media" ? qsTr("what is playing") : permission === "volume" ? qsTr("this computer’s volume") : qsTr("this computer’s notifications");
    }

    // Unpaired from the other side meanwhile.
    onDeviceChanged: {
        if (root.shown && (root.device === null || root.device.pairing !== "paired"))
            root.close();
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        Column {
            spacing: Tokens.spacingMd

            SettingsGroup {
                SettingsRow {
                    title: qsTr("Status")
                    valueText: !root.device ? "" : root.device.reachable ? qsTr("Connected") : qsTr("Not Connected")
                }
                SettingsRow {
                    visible: root.device !== null && !root.device.reachable && root.device.lastSeen > 0
                    title: qsTr("Last seen")
                    valueText: visible ? root.page.when(root.device.lastSeen) : ""
                }
                SettingsRow {
                    visible: root.device !== null && root.device.reachable && root.device.battery >= 0
                    title: qsTr("Battery")
                    valueText: !visible ? "" : root.device.charging ? qsTr("%1 %, charging").arg(root.device.battery) : qsTr("%1 %").arg(root.device.battery)
                }
            }

            SettingsGroup {
                visible: root.switches[1].length > 0
                caption: qsTr("This computer may")

                Repeater {
                    model: root.switches[1]
                    delegate: permission
                }

                SettingsRow {
                    id: edge
                    visible: root.device !== null && root.device.allowed.input && root.switches[1].indexOf("input") >= 0
                    title: qsTr("Where it is")
                    subtitle: qsTr("Super+Shift+Esc brings the pointer back.")
                    ComboBox {
                        objectName: "edge"
                        inline: true
                        accessibleName: edge.title
                        model: [{id: "left", text: qsTr("To the Left")}, {id: "right", text: qsTr("To the Right")}, {id: "above", text: qsTr("Above")}, {id: "below", text: qsTr("Below")}]
                        value: root.device ? root.device.edge : ""
                        onPicked: id => root.page.edge(root.deviceId, id)
                    }
                }
            }

            SettingsGroup {
                visible: root.switches[0].length > 0
                caption: qsTr("This device may")

                Repeater {
                    // The names only: a switch that changes does not rebuild the rows.
                    model: root.switches[0]
                    delegate: permission
                }
            }

            Component {
                id: permission

                SettingsRow {
                    id: row

                    required property string modelData

                    title: root.titleOf(row.modelData)
                    subtitle: root.lineOf(row.modelData)
                    Toggle {
                        accessibleName: row.title
                        checked: root.device !== null && root.device.allowed[row.modelData] === true
                        onToggled: c => root.page.allow(root.deviceId, row.modelData, c)
                    }
                }
            }

            Text {
                readonly property var missing: Connect.missing(root.device)

                textFormat: Text.PlainText
                visible: root.device !== null && (root.device.usable.length === 0 || missing.length > 0)
                width: parent.width
                height: visible ? implicitHeight : 0
                text: missing.length > 0 ? qsTr("Its app does not offer: %1.").arg(missing.map(p => root.shortOf(p)).join(qsTr(", ", "between the items of a list")))
                    : qsTr("What this device may do is shown once it is connected.")
                wrapMode: Text.Wrap
                color: Appearance.windowSecondary
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }

            Row {
                spacing: Tokens.spacingSm

                Button {
                    push: true
                    enabled: root.device !== null && root.device.reachable && root.device.canRing
                    text: qsTr("Make It Ring")
                    onClicked: root.page.ring(root.deviceId)
                }

                Button {
                    push: true
                    text: qsTr("Unpair…")
                    onClicked: {
                        const name = root.device ? root.device.name : "";
                        root.close();
                        root.unpairRequested(root.deviceId, name);
                    }
                }
            }
        }
    }
}
