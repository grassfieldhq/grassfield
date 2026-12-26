pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Connect > Add iPhone… (ADR-0093 lots C5 and C7; docs/specs/connect.md CN-16, CN-21): what to do on an iPhone, which gives its
// notifications and its messages over Bluetooth by itself. While it is open this computer shows itself to the phones around, and the one that comes with its
// notifications is added; the service stops by itself after a few minutes.
Sheet {
    id: root

    // The pane: its reading of the phones, live.
    property ConnectPage page: null

    readonly property var alerts: root.page ? root.page.alerts : null
    readonly property string here: root.alerts && root.alerts.name !== "" ? root.alerts.name : qsTr("this computer")
    readonly property bool inviting: root.alerts !== null && root.alerts.inviting
    // It showed itself, and no longer does.
    property bool over: false

    title: qsTr("Add an iPhone")
    message: root.over ? qsTr("This computer no longer shows itself to the iPhones around.") : qsTr("This computer shows itself to the iPhones around as “%1”.").arg(root.here)
    confirmText: qsTr("Done")
    showCancel: false
    extraButtons: root.over ? [{id: "again", text: qsTr("Try Again")}] : []

    function show(on: bool): void {
        root.over = false;
        if (root.page)
            root.page.invite(on);
    }

    onShownChanged: root.show(root.shown)
    onInvitingChanged: root.over = root.shown && !root.inviting
    onExtra: id => {
        if (id === "again")
            root.show(true);
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        Column {
            spacing: Tokens.spacingMd

            Repeater {
                model: [qsTr("1. On the iPhone, open Settings › Bluetooth and choose “%1”. Pair only if both show the same code.").arg(root.here),
                    qsTr("2. In the same list, tap the “i” next to “%1” and turn on “Share System Notifications”. It can take a minute to appear.").arg(root.here),
                    qsTr("3. To read and answer its messages here, turn them on below, then allow messages and contacts in the same place on the iPhone.")]

                delegate: Text {
                    id: step

                    required property string modelData

                    textFormat: Text.PlainText
                    width: parent ? parent.width : 0
                    text: step.modelData
                    wrapMode: Text.Wrap
                    color: Appearance.colors.text
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyBodyLineHeight
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                    Accessible.role: Accessible.StaticText
                    Accessible.name: step.text
                }
            }

            SettingsGroup {
                Repeater {
                    model: root.page ? root.page.alertsModel : null

                    delegate: ConnectAlertRow {
                        id: phone
                        onTurned: on => root.page.setAlerts(phone.address, on)
                    }
                }

                Repeater {
                    model: root.page ? root.page.alertsModel : null

                    delegate: ConnectMessagesRow {
                        id: messenger
                        here: root.here
                        onTurned: on => root.page.setTexts(messenger.address, on)
                    }
                }

                SettingsRow {
                    visible: root.alerts === null || root.alerts.phones.length === 0
                    title: qsTr("Waiting for an iPhone")
                    Spinner {
                        visible: root.inviting
                    }
                }
            }
        }
    }
}
