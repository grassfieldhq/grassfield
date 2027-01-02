pragma ComponentBehavior: Bound
import qs.platform
import qs.overlay.ongoing
import qs.services
import QtQuick
import Grassfield.Ui
import "../platform/Ongoing.js" as Ongoing

// An ongoing activity's popover (popup kind "ongoing", ADR-0052 D6), under its menu bar item: what OngoingDetails says and lets do, for
// the keyboard, for assistive technologies and for an item the bar had no room for; the pointer opens the capsule, which holds the same
// (ADR-0074 amendment 3). A button sends its action to the app and closes the popover. Closes when the activity ends. Drawn on the one
// popover form with its tail (Popover, below).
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
    // While it shows, a timer counts its seconds.
    readonly property bool watching: Popups.kind === "ongoing" && root.alive
    onWatchingChanged: MenuBridge.watchOngoing(root.watching)
    Component.onDestruction: {
        if (root.watching)
            MenuBridge.watchOngoing(false);
    }
    readonly property real pad: Tokens.quicksettingsPadding
    // It appears at once, as the menu bar's menus do, and leaves by a fade where it stands over motion.normal on the exit curve
    // (PanelMotion; docs/design-system.md section 8): the Overlay keeps it drawn through the fade, with no input, and sets
    // `panelMotion.shown`. Under Reduce Motion the fade is within motion.reducedMax.
    readonly property PanelMotion panelMotion: PanelMotion {
        enter: "none"
        fades: true
    }
    // The tail's tip: the centre of the bar item that opened the popover, in the window (the popover's middle when none was
    // given); the popover's own left edge in the window (the Overlay's holder places it, kept inside the screen's margin).
    readonly property real tipX: Popups.data.tipX !== undefined ? Number(Popups.data.tipX) : root.originX + root.width / 2
    readonly property real originX: (root.parent ? root.parent.x : 0) + root.x
    // The tail, for the Overlay's blur region (Popover: the host adds it beside the body).
    readonly property alias tailSteps: popover.tailSteps

    width: Tokens.ongoingPopoverWidth
    height: details.implicitHeight + 2 * root.pad
    opacity: root.panelMotion.opacity
    Accessible.role: Accessible.Window
    Accessible.name: root.redacted || !root.alive ? qsTr("In Progress") : root.item.title

    Keys.onEscapePressed: Popups.close()
    // Left/Right: the previous or next status menu, as Now Playing.
    Keys.onLeftPressed: Popups.stepMenu(-1)
    Keys.onRightPressed: Popups.stepMenu(1)
    Keys.onPressed: event => {
        if (details.press(event.text))
            event.accepted = true;
    }
    onAliveChanged: {
        if (!root.alive && root.panelMotion.shown)
            Qt.callLater(Popups.close);
    }

    // The one popover form (Grassfield.Ui's Popover, docs/design-system.md section 12.10): the panel class at the menu's
    // elevation, the floating corner (radius.popover), and its tail on the top edge pointing at the bar item that opened it
    // (Popups.data.tipX, the item's centre in the window; the Overlay places the popover a tail's height under the bar). The
    // Overlay's blur region takes that corner (PopupKinds.blurCorner) and the tail (`tailSteps`).
    Popover {
        id: popover
        anchors.fill: parent
        tailEdge: "top"
        tailAt: root.tipX - root.originX
    }

    OngoingDetails {
        id: details
        x: root.pad
        y: root.pad
        width: root.width - 2 * root.pad
        activityId: root.activityId
        inOverlay: true
        onFinished: Popups.close()
    }
}
