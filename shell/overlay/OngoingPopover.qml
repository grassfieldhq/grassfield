pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import qs.platform
import qs.services
import qs.overlay.controlcenter
import "../platform/Ongoing.js" as Ongoing

// An ongoing activity's popover (popup kind "ongoing", ADR-0052 D6), under its menu bar item: the publishing app's icon and
// name (the desktop entry the bridge verified, never anything the app drew), the title and subtitle it published (plain
// text), its progress bar or its time, and at most three buttons the shell draws with the app's labels. A button sends its
// action to the app and closes the popover. A phone's call (Grassfield Connect, CN-12) keeps it open to its end, with the controls of
// CallControls while its sound is here. Locked (the bar is not shown then; a defence in depth): "In Progress", the kind's
// symbol and the progress only. Closes when the activity ends. Drawn on the one popover form with its tail (Popover, below).
FocusScope {
    id: root

    // The activity it shows: read while it is open, and kept through its exit (Popups.open() for another kind replaces Popups.data).
    property string activityId: ""
    Binding on activityId {
        when: Popups.kind === "ongoing"
        value: Popups.data.id !== undefined ? String(Popups.data.id) : ""
        restoreMode: Binding.RestoreNone
    }
    readonly property var item: Ongoing.view(Ongoing.find(MenuBridge.ongoing, root.activityId), SessionState.locked)
    readonly property bool alive: root.item !== null
    readonly property bool redacted: root.alive && root.item.redacted
    readonly property var entry: root.alive && root.item.app !== "" ? Apps.lookup(root.item.app) : null
    readonly property string appName: root.alive && root.item.app !== "" ? Apps.nameFor(root.item.app) : ""
    readonly property bool phoneCall: root.alive && Ongoing.isPhoneCall(root.item)
    readonly property real pad: Tokens.quicksettingsPadding
    // It appears at once, as the menu bar's menus do, and leaves by a fade where it stands over motion.normal on the exit curve
    // (PanelMotion; docs/design-system.md section 8): the Overlay keeps it drawn through the fade, with no input, and sets
    // `panelMotion.shown`. Under Reduce Motion the fade is within motion.reducedMax.
    readonly property PanelMotion panelMotion: PanelMotion {
        enter: "none"
        fades: true
    }
    // A timer's time is the menu bar's own (one clock, MenuBridge.ongoingNow).
    readonly property var shown: root.alive ? Ongoing.compact(root.item, MenuBridge.ongoingNow) : ({kind: "none"})
    // The tail's tip: the centre of the bar item that opened the popover, in the window (the popover's middle when none was
    // given); the popover's own left edge in the window (the Overlay's holder places it, kept inside the screen's margin).
    readonly property real tipX: Popups.data.tipX !== undefined ? Number(Popups.data.tipX) : root.originX + root.width / 2
    readonly property real originX: (root.parent ? root.parent.x : 0) + root.x
    // The tail, for the Overlay's blur region (Popover: the host adds it beside the body).
    readonly property alias tail: popover.tail

    width: Tokens.ongoingPopoverWidth
    height: column.implicitHeight + 2 * root.pad
    opacity: root.panelMotion.opacity
    Accessible.role: Accessible.Window
    Accessible.name: root.redacted || !root.alive ? qsTr("In Progress") : root.item.title

    Keys.onEscapePressed: Popups.close()
    // Left/Right: the previous or next status menu, as Now Playing.
    Keys.onLeftPressed: Popups.stepMenu(-1)
    Keys.onRightPressed: Popups.stepMenu(1)
    Keys.onPressed: event => {
        if (controls.press(event.text))
            event.accepted = true;
    }
    onAliveChanged: {
        if (!root.alive && root.panelMotion.shown)
            Qt.callLater(Popups.close);
    }

    // The one popover form (Grassfield.Ui's Popover, docs/design-system.md section 12.10): the panel class at the menu's
    // elevation, the floating corner (radius.popover), and its tail on the top edge pointing at the bar item that opened it
    // (Popups.data.tipX, the item's centre in the window; the Overlay places the popover a tail's height under the bar). The
    // Overlay's blur region takes that corner (PopupKinds.blurCorner) and the tail (`tail`).
    Popover {
        id: popover
        anchors.fill: parent
        tailEdge: "top"
        tailAt: root.tipX - root.originX
    }

    Column {
        id: column
        x: root.pad
        y: root.pad
        width: root.width - 2 * root.pad
        spacing: Tokens.spacingSm

        Row {
            width: parent.width
            spacing: Tokens.spacingSm

            // The app's own icon (resolved by the shell from the verified desktop id); the kind's symbol when redacted.
            TintedIcon {
                visible: !root.redacted
                size: Tokens.ongoingAppIconSize
                anchors.verticalCenter: parent.verticalCenter
                source: root.redacted ? "" : ThemeIcons.appIcon(root.entry ? root.entry.icon : (root.alive ? root.item.app : ""), "application-x-executable")
                asynchronous: true
            }

            Icon {
                visible: root.redacted
                size: Tokens.ongoingAppIconSize
                anchors.verticalCenter: parent.verticalCenter
                color: Appearance.colors.text
                name: root.alive ? Ongoing.symbolOf(root.item.kind) : ""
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
            visible: root.alive && root.shown.kind !== "time" && !root.phoneCall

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
                        if (!root.phoneCall)
                            Popups.close();
                    }
                }
            }
        }
    }
}
