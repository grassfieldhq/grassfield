import qs.platform
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui

// The surface of José by the Dock (Rise.qml, ADR-0127 D-9): over the display in use, its windows and its Dock; she is at its foot. It has the keyboard while she listens, for the dictation tool to write in
// her words, and as long a press anywhere sends her away; once she has answered and the tool has ended, the window has the keyboard again, and only her words take the pointer.
// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: win

    screen: Screens.list.find(s => s.name === Jose.risen) ?? null
    visible: win.screen !== null && rise.present
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: Jose.riseHolds ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "grassfield-jose"
    // qmllint disable missing-type
    mask: Region {
        item: Jose.rises && Jose.riseDone ? rise.plate : Jose.riseHolds ? all : null
    }
    BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && win.visible && rise.blurred ? blur : null
    // qmllint enable missing-type

    Region {
        id: blur
        x: rise.x + rise.drawn.x
        y: rise.y + rise.drawn.y
        width: rise.drawn.width
        height: rise.drawn.height
        radius: Tokens.radiusPopover
    }

    RepaintOnResize {}

    Item {
        id: all
        anchors.fill: parent

        Rise {
            id: rise
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            width: implicitWidth
            height: implicitHeight
            focus: true
            // Over the Dock, whether it hides or not; over a full screen there is none.
            base: Compositor.fullscreenOn(Jose.risen, Compositor.topologyRevision) ? 0 : Settings.dockFootprintFor(Jose.risen, true).bottom
        }
    }
}
