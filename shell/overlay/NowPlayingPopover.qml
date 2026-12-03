import QtQuick
import Grassfield.Ui
import qs.services
import qs.overlay.controlcenter

// The Now Playing status item's popover (popup kind "nowplaying"): the Quick Settings tile (artwork, title, artist, previous /
// play-pause / next of the active player, Media service) on a Mist of its own, the panel class with the tile's corner
// (docs/design-system.md sections 4.3 and 12.12; the Overlay's blur region takes that corner, PopupKinds.blurCorner).
FocusScope {
    id: root

    // The player went away (or its track ended and it has no session left) while the popover was open.
    readonly property bool alive: Media.available

    width: tile.width
    height: tile.height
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

    Material {
        mistClass: "panel"
        elevation: "menu"
        anchors.fill: parent
        radius: Tokens.quicksettingsRadiusTile
    }

    NowPlaying {
        id: tile
        plateShown: false
    }
}
