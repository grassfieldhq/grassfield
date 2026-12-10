import QtQuick
import Grassfield.Ui
import qs.platform
import qs.services
import qs.overlay.controlcenter

// The Now Playing status item's popover (popup kind "nowplaying"): the Quick Settings tile (artwork, title, artist, previous /
// play-pause / next of the active player, Media service) on the one popover form (Popover: the panel class, the floating
// corner; docs/design-system.md sections 4.3, 12.10 and 12.12; the Overlay's blur region takes that corner,
// PopupKinds.blurCorner). No tail: it hangs under the bar like the other status popups, the bar's own item marks what opened it.
FocusScope {
    id: root

    // The player went away (or its track ended and it has no session left) while the popover was open.
    readonly property bool alive: Media.available
    // It appears at once, as the menu bar's menus do, and leaves by a fade where it stands over motion.normal on the exit curve
    // (PanelMotion; docs/design-system.md section 8): the Overlay keeps it drawn through the fade, with no input, and sets
    // `panelMotion.shown`. Under Reduce Motion the fade is within motion.reducedMax.
    readonly property PanelMotion panelMotion: PanelMotion {
        enter: "none"
        fades: true
    }

    width: tile.width
    height: tile.height
    opacity: root.panelMotion.opacity
    Accessible.role: Accessible.Window
    Accessible.name: qsTr("Now Playing")

    Keys.onEscapePressed: Popups.close()
    // Left/Right (a control that has no use for them): the previous or next status menu.
    Keys.onLeftPressed: Popups.stepMenu(-1)
    Keys.onRightPressed: Popups.stepMenu(1)
    onAliveChanged: {
        if (!root.alive)
            Qt.callLater(Popups.close);
    }

    Popover {
        anchors.fill: parent
    }

    NowPlaying {
        id: tile
        plateShown: false
    }
}
