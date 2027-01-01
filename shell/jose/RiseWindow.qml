import qs.platform
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui

// The surface of José by the Dock (Rise.qml, ADR-0127 D-9): at the foot of the display in use, over the windows and the Dock. It has the keyboard while she listens, for the dictation tool to write in
// her words; once she has answered the window has it again. Only her words take the pointer.
// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: win

    screen: Screens.list.find(s => s.name === Jose.risen) ?? null
    visible: win.screen !== null && rise.present
    anchors.bottom: true
    implicitWidth: rise.implicitWidth
    implicitHeight: rise.implicitHeight
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: Jose.rises && !Jose.riseDone ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "grassfield-jose"
    // qmllint disable missing-type
    mask: Region {
        item: Jose.rises ? rise.plate : null
    }
    BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && win.visible && rise.blurred ? blur : null
    // qmllint enable missing-type

    Region {
        id: blur
        x: rise.drawn.x
        y: rise.drawn.y
        width: rise.drawn.width
        height: rise.drawn.height
        radius: Tokens.radiusPopover
    }

    RepaintOnResize {}

    Rise {
        id: rise
        anchors.fill: parent
        focus: true
        // Over the Dock, whether it hides or not; over a full screen there is none.
        base: Compositor.fullscreenOn(Jose.risen, Compositor.topologyRevision) ? 0 : Settings.dockFootprintFor(Jose.risen, true).bottom
    }
}
