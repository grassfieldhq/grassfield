pragma ComponentBehavior: Bound
import qs.platform
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui

// The window of What's New (cahier des charges section 6.11; docs/specs/updates.md U40): one overlay layer on the main display
// while the notes are presented. It holds the keyboard (Exclusive) from the moment it shows, so Return and Esc reach the panel
// and a screen reader lands in it; a click outside the panel continues, as outside any Grassfield popup. The keyboard goes
// back to the window that had it (FocusReturn); the surface stays mapped a moment after (KeyboardRelease) and the panel fades
// out meanwhile. Built only while it is shown (WhatsNew.qml's loader).
// Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: win

    // WhatsNew.qml: `shown`, `view` ({version, items}) and continued().
    required property var controller
    readonly property bool shown: win.controller.shown
    // The last view the controller gave: Continue drops the notes at once, and the panel keeps its words while it fades out.
    property var lastView: null
    readonly property var currentView: win.controller.view
    onCurrentViewChanged: {
        if (win.currentView)
            win.lastView = win.currentView;
    }

    // The panel has faded out and the keyboard is given back: the loader may go.
    readonly property bool gone: !win.shown && !release.mapped && panel.opacity === 0
    // The alert has entered and settled (its Mist measured).
    readonly property bool settled: panel.settled

    visible: release.mapped || panel.opacity > 0
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: win.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "grassfield-whatsnew"
    // qmllint disable missing-type
    // Every click lands here while it is shown; none once it leaves (a click then belongs to the window under it).
    mask: win.shown ? null : passThrough
    // The blur from the middle of the alert's fade, in (its frame's) and out (the panel's; owner decision Q-47; UI audit of 2026-12-12, C3).
    BackgroundEffect.blurRegion: panel.surface.blurActive && Appearance.blurShown(panel.opacity * panel.frameItem.opacity) ? blur : null
    // qmllint enable missing-type

    // The alert as drawn (AlertFrame.drawn), as numbers: a Region that follows an item does not hear the item grow, and the blur
    // stayed as small as the alert was when it began to enter, with a clear rim round it (audit of January 2027, VQ-063).
    Region {
        id: blur
        readonly property rect box: panel.frameItem.drawn
        x: Math.round(panel.x + box.x)
        y: Math.round(panel.y + box.y)
        width: Math.round(box.width)
        height: Math.round(box.height)
        radius: panel.cornerRadius * panel.frameItem.scale
    }

    Region {
        id: passThrough
    }

    KeyboardRelease {
        id: release
        shown: win.shown
    }

    onShownChanged: {
        if (win.shown) {
            FocusReturn.opened("whatsnew");
            panel.forceActiveFocus();
        } else {
            FocusReturn.closed("whatsnew", true);
        }
    }

    Component.onCompleted: {
        if (win.currentView)
            win.lastView = win.currentView;
        if (win.shown) {
            FocusReturn.opened("whatsnew");
            panel.forceActiveFocus();
            // The next frame: the alert is created transparent and enters from there (AlertFrame: from motion.alertFrom).
            Qt.callLater(() => panel.shown = Qt.binding(() => win.shown));
        }
    }

    Component.onDestruction: {
        if (win.shown)
            FocusReturn.closed("whatsnew", true);
    }

    // A click outside the panel continues.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        enabled: win.shown
        onPressed: win.controller.continued()
    }

    WhatsNewPanel {
        id: panel
        anchors.centerIn: parent
        // The last view shown: Continue drops the notes at once, and the panel keeps its words while it fades out.
        version: win.lastView ? win.lastView.version : ""
        items: win.lastView ? win.lastView.items : []
        all: win.lastView ? win.lastView.all : []
        maxListHeight: win.height / 2
        onContinued: win.controller.continued()
        // The area under the panel (the legibility floor, Material.measureRect) is measured again once the entrance has settled.
        onSettledChanged: {
            if (panel.settled)
                panel.surface.measureRect();
        }

        // Clicks on the panel stay on it (the area behind continues).
        MouseArea {
            anchors.fill: parent
            z: -1
            acceptedButtons: Qt.AllButtons
        }
    }
}
