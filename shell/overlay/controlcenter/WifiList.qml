pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import qs.services
import qs.overlay.controlcenter
import "Model.js" as Model

// Expanded Wi-Fi section (CC1): scan results sorted by strength, connect to known/open networks,
// inline password for new WPA/WPA2/WPA3 personal networks (Quickshell connectWithPsk), and
// nm-connection-editor for 802.1X. SSIDs are untrusted: plain text, elided.
Column {
    id: root

    // The network waiting for a password (name; the row objects are rebuilt on every scan update).
    property string pendingName: ""
    // The network of the last join attempt: kept after submit so a late failure still reaches us.
    property string watchName: ""
    property string failure: ""
    readonly property var watchNet: {
        const name = root.watchName !== "" ? root.watchName : root.pendingName;
        for (let i = 0; i < Connectivity.networks.length; i++) {
            if (Connectivity.networks[i].name === name)
                return Connectivity.networks[i].net;
        }
        return null;
    }

    width: parent ? parent.width : implicitWidth
    spacing: Tokens.spacingXs

    // Collapsing the section or closing the panel drops the typed password and the attempt.
    onVisibleChanged: if (!visible)
        root.reset()

    Component.onDestruction: password.text = ""

    function reset(): void {
        password.text = "";
        root.pendingName = "";
        root.watchName = "";
        root.failure = "";
        root.failedName = "";
    }

    // One written sentence per kind of failure (the detail line under "Could not join …"; never NetworkManager's own code).
    function failureText(reason: int): string {
        switch (Model.failReasonKey(reason)) {
        case "noSecrets":
            return qsTr("The network needs a password.");
        case "disconnected":
            return qsTr("The connection was dropped.");
        case "failed":
            return qsTr("The password is wrong, or the network refused the connection.");
        case "timeout":
            return qsTr("The network did not answer in time.");
        case "lost":
            return qsTr("The network is out of range.");
        default:
            return qsTr("The network could not be joined.");
        }
    }

    // The network of the failed join, named in the failure's sentence.
    property string failedName: ""

    Connections {
        target: root.watchNet
        function onConnectionFailed(reason) {
            console.warn("quick settings: joining a Wi-Fi network failed (NetworkManager reason " + reason + ")");
            root.failedName = root.watchName !== "" ? root.watchName : root.pendingName;
            root.failure = root.failureText(reason);
        }
    }

    function activateRow(row: var): void {
        root.failure = "";
        root.watchName = "";
        password.text = "";
        const action = Connectivity.activate(row);
        root.pendingName = action === "password" ? row.name : "";
        if (action === "password")
            password.forceActiveFocus();
    }

    // Hands keyboard focus back to the previous item (the network row) so the hidden field does
    // not keep it (a single Esc then closes the panel).
    function releaseFocus(): void {
        const prev = password.nextItemInFocusChain(false);
        if (prev && prev !== password)
            prev.forceActiveFocus();
        else
            password.focus = false;
    }

    function cancelPassword(): void {
        root.releaseFocus();
        root.pendingName = "";
        password.text = "";
    }

    function submit(): void {
        if (password.text === "" || root.watchNet === null)
            return;
        const row = Connectivity.networks.find(r => r.name === root.pendingName);
        if (!row)
            return;
        root.watchName = root.pendingName;
        Connectivity.connectWithPassword(row, password.text);
        password.text = "";
        root.releaseFocus();
        root.pendingName = "";
    }

    // The scan found nothing in quicksettings.wifiScanTimeoutMs: the list says so instead of searching for ever (UI audit
    // 2026-12-09, section 10.6). A network that appears, or Wi-Fi turned off and on, starts the wait again.
    property bool scanTimedOut: false
    readonly property bool scanning: Connectivity.wifiDevice !== null && Connectivity.wifiEnabled && Connectivity.networks.length === 0 && !root.scanTimedOut

    Timer {
        interval: Tokens.quicksettingsWifiScanTimeoutMs
        running: root.visible && root.scanning
        onTriggered: root.scanTimedOut = true
    }

    Connections {
        target: Connectivity
        function onWifiEnabledChanged() {
            root.scanTimedOut = false;
        }
        function onNetworksChanged() {
            if (Connectivity.networks.length > 0)
                root.scanTimedOut = false;
        }
    }

    // The list's state in the shared form (StateMessage): the Spinner while it searches, then "No networks found".
    StateMessage {
        objectName: "wifiState"
        width: parent.width
        leading: true
        visible: !Connectivity.wifiEnabled || Connectivity.wifiDevice === null || Connectivity.networks.length === 0
        busy: root.scanning
        text: Connectivity.wifiDevice === null ? qsTr("Wi-Fi is not available")
            : !Connectivity.wifiEnabled ? qsTr("Wi-Fi is off") : root.scanning ? qsTr("Searching for networks…") : qsTr("No networks found")
    }

    ListView {
        id: list
        width: parent.width
        height: Math.min(contentHeight, Tokens.panelCcListMaxRows * Tokens.panelCcRowHeight)
        clip: true
        interactive: contentHeight > height
        visible: Connectivity.wifiEnabled
        model: Connectivity.networks

        delegate: ListRow {
            id: row

            required property var modelData

            width: list.width
            text: modelData.name
            iconName: modelData.strength < 0.34 ? "wifi-1" : (modelData.strength < 0.67 ? "wifi-2" : "wifi-3")
            trailingIcon: modelData.secured ? "lock" : ""
            trailing: modelData.connecting ? qsTr("Connecting") : ""
            selected: modelData.connected
            accessibleName: [modelData.name, modelData.secured ? qsTr("secured") : qsTr("open"), modelData.connected ? qsTr("connected") : ""].join(", ")
            onActivated: root.activateRow(modelData)
        }
    }

    Row {
        width: parent.width
        spacing: Tokens.spacingSm
        visible: root.pendingName !== ""

        Rectangle {
            width: parent.width - join.width - parent.spacing
            height: Tokens.panelCcRowHeight
            radius: Tokens.radiusControl
            color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)

            // A text field's ring shows while it has the focus, outside the field (the shared ring; ADR-0039 step 7).
            FocusRing {
                visible: password.activeFocus
            }

            TextInput {
                id: password
                TextCursor {}
                anchors.fill: parent
                anchors.leftMargin: Tokens.spacingSm
                anchors.rightMargin: Tokens.spacingSm
                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.Password
                // A secret (GF-118, as the lock and polkit fields, Grassfield.Ui's PasswordField.qml): no prediction, no
                // learning by the input method, no capitalisation.
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhHiddenText
                clip: true
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                activeFocusOnTab: true
                Accessible.name: qsTr("Password for %1").arg(root.pendingName)
                Accessible.role: Accessible.EditableText
                onAccepted: root.submit()
                Keys.onEscapePressed: event => {
                    root.cancelPassword();
                    event.accepted = true;
                }
            }

            Caption {
                anchors.fill: parent
                anchors.leftMargin: Tokens.spacingSm
                verticalAlignment: Text.AlignVCenter
                visible: password.text === ""
                text: qsTr("Password for %1").arg(root.pendingName)
            }
        }

        NavItem {
            id: join
            width: Tokens.panelCcJoinButton
            height: Tokens.panelCcRowHeight
            accessibleName: qsTr("Join network")
            ringRadius: width / 2
            onActivated: root.submit()

            Rectangle {
                anchors.centerIn: parent
                width: Tokens.panelCcJoinButton
                height: width
                radius: width / 2
                color: password.text !== "" ? Appearance.colors.selection : Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)

                Icon {
                    anchors.centerIn: parent
                    size: Tokens.menuIconSize
                    name: "checkmark"
                    color: password.text !== "" ? Appearance.colors.selectionText : Appearance.colors.text
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.ArrowCursor
                onClicked: root.submit()
            }
        }
    }

    // A failed join, said in the shared form: whole sentences that wrap (never a cut fragment).
    StateMessage {
        objectName: "wifiFailure"
        width: parent.width
        leading: true
        alert: true
        visible: root.failure !== ""
        text: root.failedName !== "" ? qsTr("Could not join “%1”.").arg(root.failedName) : qsTr("Could not join the network.")
        detail: root.failure
    }

    SettingsRow {
        section: "wifi"
        text: qsTr("Wi-Fi Settings…")
    }
}
