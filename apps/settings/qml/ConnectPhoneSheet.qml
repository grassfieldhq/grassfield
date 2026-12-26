pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Connect > Add Phone… (ADR-0093 lot C5; docs/specs/connect.md CN-16): what to do on a phone that gives its notifications over
// Bluetooth by itself. While it is open this computer shows itself to the phones around, and the one that comes with its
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

    title: qsTr("Add a Phone")
    message: root.over ? qsTr("This computer no longer shows itself to the phones around.") : qsTr("This computer shows itself to the phones around as “%1”.").arg(root.here)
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
                model: [qsTr("1. On the phone, open the Bluetooth settings and choose “%1”. Pair only if both show the same code.").arg(root.here),
                    qsTr("2. In the same settings, open the details of “%1” and turn on the sharing of notifications. This choice can take a minute to appear.").arg(root.here)]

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

                SettingsRow {
                    visible: root.alerts === null || root.alerts.phones.length === 0
                    title: qsTr("Waiting for a phone")
                    Spinner {
                        visible: root.inviting
                    }
                }
            }
        }
    }
}
