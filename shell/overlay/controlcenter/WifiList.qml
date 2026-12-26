pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import qs.services
import qs.overlay.controlcenter
import "Model.js" as Model

// Expanded Wi-Fi section (CC1): scan results sorted by strength, connect to known/open networks, inline password for new
// WPA/WPA2/WPA3 personal networks (Quickshell connectWithPsk); a network that asks for an account (802.1X) opens Settings, which
// has its form. A click on the network in use shows its details, with Disconnect as a button of its own (U11). SSIDs are
// untrusted: plain text, elided.
Column {
    id: root

    // A row's height in whole device pixels (panel.ccRowHeight 34 is 42.5 at 1.25; PixelGrid, ADR-0073; UI audit of 2026-12-12, P9).
    readonly property real rowHeight: PixelGrid.snapUp(Tokens.panelCcRowHeight, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))

    // The network in use whose details show under the list, "" for none.
    property string detailsName: ""
    readonly property var detailsRow: root.detailsName === "" ? null : (Connectivity.networks.find(r => r.name === root.detailsName && r.connected) ?? null)

    // The network chosen in the menu bar's network menu (NetworkMenu.qml), joined as soon as the scan lists it, as a click on its row
    // would; "" for none.
    property string joinWanted: ""
    function joinChosen(): void {
        const row = root.joinWanted !== "" ? Connectivity.networks.find(r => r.name === root.joinWanted) : undefined;
        if (!row)
            return;
        root.joinWanted = "";
        root.activateRow(row);
    }
    onJoinWantedChanged: Qt.callLater(root.joinChosen)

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

    // Whether the list's height glides when it gains or loses rows (M6). Quick Settings turns it off while it swaps its content
    // (a detail opening or closing): then the panel's own height glides, one owner per change.
    property bool glide: true
    // The rows as shown: the scan's order (Connectivity.networks), held while the pointer or the keyboard is on the list, so a
    // network whose signal changes does not jump under the pointer (UI audit of 2026-12-12, M6; Model.holdOrder). Back to the
    // scan's order as soon as the list is let go.
    property var rows: Connectivity.networks
    readonly property bool held: listHover.hovered || list.activeFocus
    function refreshRows(): void {
        root.rows = root.held ? Model.holdOrder(root.rows, Connectivity.networks) : Connectivity.networks;
    }
    onHeldChanged: root.refreshRows()

    // Collapsing the section or closing the panel drops the typed password and the attempt.
    onVisibleChanged: if (!visible)
        root.reset()

    Component.onDestruction: password.clear()

    function reset(): void {
        password.clear();
        root.pendingName = "";
        root.watchName = "";
        root.failure = "";
        root.failedName = "";
        root.detailsName = "";
    }

    // "Strong signal · Secured": what the scan knows of a network.
    function factsOf(row: var): string {
        const signal = {strong: qsTr("Strong signal"), fair: qsTr("Fair signal"), weak: qsTr("Weak signal")}[Model.signalKey(row.strength)];
        return [qsTr("Connected"), signal, row.secured ? qsTr("Secured") : qsTr("Not secured")].join(" · ");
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
        password.clear();
        const action = Connectivity.activate(row);
        root.pendingName = action === "password" ? row.name : "";
        root.detailsName = action === "details" && root.detailsName !== row.name ? row.name : "";
        if (action === "password")
            password.forceActiveFocus();
        if (action === "signin") {
            Popups.close();
            SettingsApp.openSection("wifi");
        }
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
        password.clear();
    }

    // Join: the field hands its text over once and empties itself in the same step (PasswordField.submit), then join().
    function submit(): void {
        password.submit();
    }

    function join(secret: string): void {
        if (root.watchNet === null)
            return;
        const row = Connectivity.networks.find(r => r.name === root.pendingName);
        if (!row)
            return;
        root.watchName = root.pendingName;
        Connectivity.connectWithPassword(row, secret);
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
            root.refreshRows();
            root.joinChosen();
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
        // Stops at its ends, as every scrolling view of Grassfield (UI audit of 2026-12-12, M10: no bounce here alone).
        boundsBehavior: Flickable.StopAtBounds
        width: parent.width
        height: Math.min(contentHeight, Tokens.panelCcListMaxRows * root.rowHeight)
        clip: true
        interactive: contentHeight > height
        visible: Connectivity.wifiEnabled
        model: root.rows

        // A network found or lost: the list grows or shrinks over motion.normal on the standard curve, and Quick Settings follows
        // it frame by frame (M6). Under Reduce Motion it takes its height at once.
        Behavior on height {
            enabled: root.glide && !Appearance.reduceMotion
            NumberAnimation {
                duration: Appearance.duration(Tokens.motionNormal)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }

        HoverHandler {
            id: listHover
        }

        delegate: ListRow {
            id: row

            required property var modelData

            width: list.width
            text: modelData.name
            iconName: Model.signalIcon(modelData.strength)
            trailingIcon: modelData.secured ? "lock" : ""
            trailing: modelData.connecting ? qsTr("Connecting") : modelData.connected && Connectivity.signInNeeded ? qsTr("Sign-in needed") : ""
            selected: modelData.connected
            accessibleName: [modelData.name, modelData.secured ? qsTr("secured") : qsTr("open"), modelData.connected ? qsTr("connected") : ""].filter(t => t !== "").concat(trailing !== "" ? [trailing] : []).join(", ")
            onActivated: root.activateRow(modelData)
        }
    }

    ConnectedDetails {
        objectName: "wifiDetails"
        width: parent.width
        visible: root.detailsRow !== null
        name: root.detailsName
        facts: root.detailsRow !== null ? root.factsOf(root.detailsRow) : ""
        notice: Connectivity.signInNeeded ? qsTr("This network wants you to sign in before it gives you the internet.") : ""
        noticeAction: Connectivity.signInNeeded ? qsTr("Open the Sign-In Page…") : ""
        onNoticeRequested: {
            Popups.close();
            Connectivity.openSignIn();
        }
        onDisconnectRequested: {
            const row = root.detailsRow;
            root.detailsName = "";
            if (row !== null)
                Connectivity.disconnect(row);
        }
    }

    Row {
        width: parent.width
        spacing: Tokens.spacingSm
        visible: root.pendingName !== ""

        // The shared password field (PasswordField: the shared field's box, one height, control.fieldHeight, its focus ring;
        // Password echo, no prediction or learning by the input method, no copy; UI audit of 2026-12-12, K5: it was a field of
        // its own). Return joins; Escape empties it first, then gives up the password.
        PasswordField {
            id: password
            objectName: "wifiPassword"
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - join.width - parent.spacing
            height: Tokens.controlFieldHeight
            activeFocusOnTab: true
            placeholder: qsTr("Password for %1").arg(root.pendingName)
            accessibleName: qsTr("Password for %1").arg(root.pendingName)
            submitName: qsTr("Join network")
            onSubmitted: secret => root.join(secret)
            Keys.onEscapePressed: event => {
                root.cancelPassword();
                event.accepted = true;
            }
        }

        NavItem {
            id: join
            width: Tokens.panelCcJoinButton
            height: root.rowHeight
            accessibleName: qsTr("Join network")
            ringRadius: width / 2
            onActivated: root.submit()

            Rectangle {
                anchors.centerIn: parent
                width: Tokens.panelCcJoinButton
                height: width
                radius: width / 2
                color: !password.empty ? Appearance.colors.selection : Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)

                Icon {
                    anchors.centerIn: parent
                    size: Tokens.menuIconSize
                    name: "checkmark"
                    color: !password.empty ? Appearance.colors.selectionText : Appearance.colors.text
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
