pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui

// The safe-mode notice's window (ADR-0041 step 1, S4): one small layer surface the size of the alert (SafeModeCard.qml) and
// its shadow, no dim and nothing full screen. With no anchor the compositor centres it on the output it puts it on, the one
// with the focus (wlr-layer-shell: no output given). Created by SafeMode.qml only while the notice is on screen (a LazyLoader
// by source: the security process keeps no window the rest of the time, and a window that fails to load costs the notice,
// never the lock); destroyed as soon as the session locks or a polkit or secret sheet of this process opens, so it never
// covers the lock or takes a key meant for a sheet. Overlay, so a full-screen window cannot hide it; the keyboard on demand,
// as an app's alert: it has the keys when it appears and gives them up when the user clicks a window to save their work.
Scope {
    id: root

    // Bound by SafeMode.qml once this object exists.
    property string running: ""
    property string failure: ""
    property bool offerOther: false
    property bool otherChosen: false

    signal tryAgain
    signal logOut
    signal openOther

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        // Room for the alert's shadow (its Material's shadowMargin: the alert elevation of docs/design-system.md section 7)
        // around it.
        readonly property int margin: card.shadowMargin
        // A little above the middle, as every alert (panel.dialogRaise of the output's height, the UI audit of 2026-12-09,
        // section 10.5): the compositor centres the window, so it holds twice that room, transparent, under the alert. The mask
        // keeps that room out of the input region and the blur region is the alert's, so it covers and takes nothing. Before
        // the window knows its output (a height of 0) the alert sits in the middle.
        readonly property int raise: Math.round(Tokens.panelDialogRaise * card.Screen.height)

        implicitWidth: card.width + 2 * win.margin
        implicitHeight: card.height + 2 * win.margin + 2 * win.raise
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "grassfield-safe-mode"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        // qmllint disable missing-type
        // The blur from the middle of the alert's fade (owner decision Q-47), as the two password prompts: no frosted rectangle before it.
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && Appearance.blurShown(card.frameItem.opacity) ? blurRegion : null
        mask: Region {
            item: card
        }
        // qmllint enable missing-type

        // The alert as drawn: it grows as it enters (AlertFrame.drawn), and a Region that follows an item ignores the item's scale.
        Region {
            id: blurRegion
            readonly property rect box: card.frameItem.drawn
            x: Math.round(card.x + box.x)
            y: Math.round(card.y + box.y)
            width: Math.round(box.width)
            height: Math.round(box.height)
            radius: Tokens.radiusAlert * card.frameItem.scale
        }

        SafeModeCard {
            id: card
            x: win.margin
            y: win.margin
            focus: true
            running: root.running
            failure: root.failure
            offerOther: root.offerOther
            otherChosen: root.otherChosen
            onTryAgain: root.tryAgain()
            onLogOut: root.logOut()
            onOpenOther: root.openOther()
            Component.onCompleted: card.takeFocus()
        }
    }
}
