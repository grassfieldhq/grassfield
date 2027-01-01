pragma ComponentBehavior: Bound
import qs.platform
import qs.notifications
import qs.overlay.controlcenter
import qs.services
import QtQuick
import Grassfield.Ui
import "../../platform/Ongoing.js" as Ongoing

// What an activity in progress says and lets do (ADR-0052 D6): in its popover (OngoingPopover) and in its open capsule
// (shell/menubar/OngoingCapsule.qml, ADR-0074 amendment 3), the same in both. The publishing app's icon and name (the desktop entry the
// bridge verified, never anything the app drew), the title and subtitle it published (plain text), its progress bar or its time, and at
// most three buttons the shell draws with the app's labels. A phone's call has the controls of CallControls while its sound is here. In a
// locked session: "In Progress", the kind's symbol and the progress only.
Column {
    id: root

    required property string activityId
    // A button that ends what is shown: the host goes away.
    signal finished
    // In the overlay's popover rather than in the menu bar's capsule.
    property bool inOverlay: false

    readonly property var item: Ongoing.view(Ongoing.find(MenuBridge.ongoing, root.activityId), SessionState.locked)
    readonly property bool alive: root.item !== null
    readonly property bool redacted: root.alive && root.item.redacted
    // The shell's own (a timer, a reminder, the agreement of an agent): its glyph stands where an app's icon would.
    readonly property bool own: root.alive && root.item.own === true
    readonly property var entry: root.alive && root.item.app !== "" ? Apps.lookup(root.item.app) : null
    readonly property string appName: root.alive && root.item.app !== "" ? Apps.nameFor(root.item.app) : ""
    readonly property bool phoneCall: root.alive && Ongoing.isPhoneCall(root.item)
    // A timer's time is the menu bar's own (one clock, MenuBridge.ongoingNow).
    readonly property var shown: root.alive ? Ongoing.compact(root.item, MenuBridge.ongoingNow) : ({kind: "none"})

    // A key typed on the keyboard, during a call. True when it did something.
    function press(text: string): bool {
        return controls.press(text);
    }

    spacing: Tokens.spacingSm

    Row {
        width: parent.width
        spacing: Tokens.spacingSm

        // The app's own icon (resolved by the shell from the verified desktop id); the kind's symbol when redacted.
        TintedIcon {
            visible: !root.redacted && !root.own
            size: Tokens.ongoingAppIconSize
            anchors.verticalCenter: parent.verticalCenter
            source: root.redacted ? "" : ThemeIcons.appIcon(root.entry ? root.entry.icon : (root.alive ? root.item.app : ""), "application-x-executable")
            asynchronous: true
            fallback: "app"
            fallbackLabel: root.appName
        }

        Icon {
            visible: root.redacted || root.own
            size: Tokens.ongoingAppIconSize
            anchors.verticalCenter: parent.verticalCenter
            color: Appearance.colors.text
            name: root.alive ? Ongoing.glyphOf(root.item) : ""
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - Tokens.ongoingAppIconSize - Tokens.spacingSm

            Caption {
                width: parent.width
                visible: text !== ""
                text: root.redacted ? "" : root.appName
            }

            Label {
                width: parent.width
                text: root.redacted || !root.alive ? qsTr("In Progress") : root.item.title
            }
        }
    }

    Caption {
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap
        maximumLineCount: 2
        text: root.redacted || !root.alive ? "" : root.item.subtitle
    }

    // A time (countdown or elapsed) in tabular digits, as the bar's item.
    Label {
        visible: root.shown.kind === "time"
        text: root.shown.kind === "time" ? root.shown.text : ""
        font.pixelSize: Tokens.typographyTitleSize
        font.features: {
            "tnum": 1
        }
    }

    // The progress: a bar with its fill, or the sweep while the app gives no amount (a timer has none).
    Row {
        width: parent.width
        spacing: Tokens.spacingSm
        visible: root.alive && !root.own && root.shown.kind !== "time" && !root.phoneCall

        ProgressBar {
            id: bar
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - (percent.visible ? percent.width + Tokens.spacingSm : 0)
            from: 0
            to: 1
            value: root.alive && root.item.progress !== null ? root.item.progress : 0
            indeterminate: root.alive && root.item.progress === null
            accessibleName: root.redacted || !root.alive ? qsTr("In Progress") : root.item.title
        }

        Caption {
            id: percent
            anchors.verticalCenter: parent.verticalCenter
            visible: root.shown.kind === "percent"
            text: root.shown.kind === "percent" ? qsTr("%1%").arg(root.shown.value) : ""
            font.features: {
                "tnum": 1
            }
        }
    }

    // An event: the minutes before it.
    Label {
        visible: root.alive && root.item.kind === "event" && text !== ""
        text: {
            const left = root.alive && root.item.kind === "event" ? Ongoing.barText(root.item, MenuBridge.ongoingNow) : {kind: "none"};
            return left.kind === "minutes" ? qsTr("In %1", "a number of minutes").arg(Countdowns.minutesText(left.value)) : "";
        }
        font.pixelSize: Tokens.typographyTitleSize
    }

    // The files held: what they are, to send, or to take back by a drag.
    HeldFilesRow {
        width: parent.width
        visible: root.alive && !root.redacted && root.item.kind === "files"
        inOverlay: root.inOverlay
        onOpened: root.finished()
    }

    CallControls {
        id: controls
        width: parent.width
        visible: root.phoneCall && root.item.phase === "active" && root.item.here === true
        activityId: root.activityId
        phone: root.phoneCall ? root.item.phone : ""
    }

    // The app's buttons (at most three), in the order it gave them, right-aligned like a dialog's buttons.
    Row {
        anchors.right: parent.right
        spacing: Tokens.spacingSm
        visible: root.alive && root.item.actions.length > 0

        Repeater {
            model: root.alive ? root.item.actions : []

            delegate: Button {
                required property var modelData

                objectName: "ongoingAction-" + modelData.id
                push: true
                primary: root.phoneCall && modelData.id === "answer"
                destructive: root.phoneCall && (modelData.id === "decline" || modelData.id === "hang-up")
                text: modelData.label
                onClicked: {
                    MenuBridge.ongoingAction(root.activityId, modelData.id);
                    // A call goes on to its end, a timer is paused where one can see it, files that do not leave say why.
                    if (!root.phoneCall && modelData.id !== "pause" && modelData.id !== "resume" && !(root.item?.kind === "files" && modelData.id === "send"))
                        root.finished();
                }
            }
        }
    }
}
