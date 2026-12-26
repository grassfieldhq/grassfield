import QtQuick
import QtQuick.Window
import Grassfield.Ui
import "Store.js" as Store

// An app's button (spec SR13, SR17-SR19): "Install", "Open", "Update" or "Installed", Grassfield's push button in its Store
// variant (the shared Button: the control's corner and height, the secondary fill, the label in the accent ink at the title
// weight; docs/design-system.md section 12.7);
// while the app's operation runs or waits in the queue, a progress ring in its place (a square in
// it while it can still leave the queue, or stop: a Flatpak install that runs, SD26, or a repository app's while it only
// downloads), and on the app's page (`large`) what it is doing in words beside it (SR18). Get asks the window for the confirmation sheet (Main.qml requestGet), Open starts
// the app (launchApp). A button that cannot act says why in its tooltip (the pointer is read by the item around it: a
// disabled control gets no hover). The backend is the window's (Main.qml): a button in a window without one shows its
// app's state, disabled.
Item {
    id: root

    property var app: null
    property bool large: false
    // On the page, the room for the ring and its words.
    property real availableWidth: Infinity
    readonly property var host: root.Window.window
    readonly property var backend: root.host && root.host.backend !== undefined ? root.host.backend : null
    readonly property string appId: (root.app && root.app.id) || ""
    // What the button may do now (StoreBackend::actions), read again with every new snapshot.
    readonly property var actions: root.backend && root.appId !== "" && root.backend.revision >= 0 ? root.backend.actions(root.appId) : null
    readonly property var operation: root.backend ? (root.backend.operations || []).find(o => o.app === root.appId) || null : null
    readonly property string state_: Store.buttonState(root.app, root.actions, root.operation)
    readonly property string appName: (root.app && root.app.name) || ""
    readonly property string blockText: {
        if (!root.backend)
            return qsTr("Installing and opening apps work in the Store’s window.");
        if (root.state_ === "get")
            return Store.getBlockText(root.actions ? root.actions.get : "source", root.app ? root.app.kind : "");
        if (root.state_ === "installed")
            return qsTr("This app has no window of its own.");
        if (root.state_ === "update")
            return Store.getBlockText(root.actions ? root.actions.update : "source", "flatpak");
        return "";
    }
    readonly property bool canAct: root.backend !== null && !!root.host
                                   && (((root.state_ === "get" || root.state_ === "update") && root.blockText === "") || root.state_ === "open")

    readonly property bool told: root.large && root.state_ === "progress"

    implicitWidth: root.told ? Math.min(root.availableWidth, ring.implicitWidth + Tokens.storeProductButtonRowGap + words.implicitWidth)
        : root.state_ === "progress" ? ring.implicitWidth : button.implicitWidth
    implicitHeight: button.implicitHeight

    // The shared push button (Button), in its Store variant: the label in the accent ink at the title weight on the secondary
    // fill; as tall as a push button, or as an alert's capsule when `large` (the product page). Disabled, the whole button dims,
    // as every Button does (UI audit of 2026-12-12, K3: the label alone dimmed here).
    Button {
        id: button
        anchors.fill: parent
        visible: root.state_ !== "progress"
        text: Store.buttonText(root.state_)
        enabled: root.canAct
        labelColor: Appearance.colors.accentInk
        labelWeight: Tokens.typographyTitleWeight
        implicitHeight: PixelGrid.snap(root.large ? Tokens.storeButtonLargeHeight : Tokens.storeButtonHeight, button.pixelRatio)
        implicitWidth: PixelGrid.snapUp(Math.max(root.large ? Tokens.storeButtonLargeMinWidth : Tokens.storeButtonMinWidth,
                                                 button.contentItem.implicitWidth + 2 * Tokens.storeButtonPadding), button.pixelRatio)
        Accessible.name: root.state_ === "open" ? qsTr("Open %1").arg(root.appName)
                       : root.state_ === "installed" ? qsTr("%1 is installed").arg(root.appName)
                       : root.state_ === "update" ? qsTr("Update %1").arg(root.appName) : qsTr("Install %1").arg(root.appName)
        Accessible.description: root.blockText

        onClicked: {
            if (root.state_ === "get")
                root.host.requestGet(root.app);
            else if (root.state_ === "update")
                root.host.requestUpdate(root.app);
            else if (root.state_ === "open")
                root.host.launchApp(root.app);
        }
    }

    // The operation's ring: its count from pacman's log (flatpak's lines) once there is one, else turning; a square while it
    // waits in the queue, which takes it out (SR18), or while a Flatpak install or update runs, which stops it (SD26, SU-09). Read once a
    // second at most by assistive technologies (the text changes with it).
    ProgressRing {
        id: ring
        anchors.verticalCenter: parent.verticalCenter
        x: root.told ? 0 : Math.round((parent.width - width) / 2)
        visible: root.state_ === "progress"
        readonly property var op: root.operation
        readonly property real progress: Store.operationProgress(op)
        indeterminate: progress < 0
        value: Math.max(0, progress)
        readonly property bool waiting: !!op && op.state === "waiting"
        stop: ring.waiting || (!!op && op.stoppable === true)
        activeFocusOnTab: visible && stop
        Accessible.role: stop ? Accessible.Button : Accessible.ProgressBar  // button-ok: the shared ProgressRing while it can stop the operation
        Accessible.name: ring.waiting ? qsTr("Remove %1 from the queue").arg(root.appName)
                       : ring.stop ? (ring.op && ring.op.kind === "update" ? qsTr("Stop updating %1").arg(root.appName) : qsTr("Stop installing %1").arg(root.appName))
                       : root.appName
        Accessible.description: Store.operationText(op)
        Accessible.onPressAction: ring.remove()

        function remove(): void {
            if (!ring.stop || !root.backend)
                return;
            if (ring.waiting)
                root.backend.removeWaiting(ring.op.id);
            else
                root.backend.stopOperation(ring.op.id);
        }

        Keys.onPressed: event => {
            if (ActivationKeys.activation(event.key)) {
                ring.remove();
                event.accepted = true;
            }
        }

        TapHandler {
            enabled: ring.stop
            onTapped: ring.remove()
        }

        // The ring for keyboard focus only (ADR-0039 step 24, G7).
        FocusRing {
            shapeRadius: ring.width / 2
            visible: ringFocus.active
        }

        KeyFocus {
            id: ringFocus
        }
    }

    // Beside the ring on the app's page: "Downloading: 45 MB of 312 MB". Said to assistive technologies by the ring.
    ElidedText {
        id: words
        objectName: "operationWords"
        anchors.verticalCenter: parent.verticalCenter
        x: ring.width + Tokens.storeProductButtonRowGap
        width: Math.max(0, root.width - x)
        visible: root.told
        textFormat: Text.PlainText
        text: Store.operationText(root.operation)
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.storeBadgeSize
        font.features: ({"tnum": 1}) // the amounts change every second: the words after them stay in place
        Accessible.ignored: true
    }

    HoverHandler {
        id: hover
    }

    // Over the window's content, as a ToolButton's (what comes after the button on the page would be drawn over it otherwise:
    // audit 2, A6-21), centred under the button and kept inside the window.
    Tooltip {
        id: tip
        objectName: "storeButtonTip"
        readonly property Item over: root.Window.contentItem ? root.Window.contentItem : root
        readonly property point place: tip.shown ? root.mapToItem(tip.over, root.width / 2, root.height + Tokens.spacingXs) : Qt.point(0, 0)
        parent: tip.over
        z: Number.MAX_SAFE_INTEGER
        maxWidth: Math.max(0, tip.over.width - 2 * Tokens.spacingSm)
        x: Math.max(Tokens.spacingSm, Math.min(tip.over.width - tip.width - Tokens.spacingSm, tip.place.x - tip.width / 2))
        y: tip.place.y
        text: root.state_ === "progress" ? Store.operationText(root.operation) : root.blockText
        shown: hover.hovered && root.visible && text !== "" && !root.told && (root.state_ === "progress" || !button.enabled)
    }
}
