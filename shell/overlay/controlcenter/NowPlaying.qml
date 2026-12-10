pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui
import qs.services
import qs.overlay.controlcenter

// Now Playing (CC7; docs/design-system.md section 12.12): one strip across the panel, a 4x1 tile: the artwork, the title and the
// artist on two lines, then previous / play-pause / next of the active MPRIS player. Quick Settings shows it only while something
// plays or a track is paused (StatusLogic.nowPlayingShown, the bar item's rule); it still reads "Not playing" with its controls
// disabled if the player goes while it is shown. The Now Playing status item's popover shows the same tile on a Mist of its own
// (NowPlayingPopover.qml).
Tile {
    id: root

    readonly property real pad: Tokens.quicksettingsPadding

    cols: 4
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Now Playing")

    // The artwork's corner (radius.artwork): a real mask, so the corners are round (a clip on a Rectangle clips to its box).
    Item {
        id: art
        x: root.pad
        anchors.verticalCenter: parent.verticalCenter
        width: Tokens.panelCcArtSize
        height: width
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: artMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        Rectangle {
            anchors.fill: parent
            color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
        }

        Image {
            anchors.fill: parent
            // Never the player's URL: a PNG the shell made from its file or https resource (ThemeIcons.artSource).
            source: ThemeIcons.artSource(Media.artShown)
            sourceSize: Qt.size(Tokens.panelCcArtSize * 2, Tokens.panelCcArtSize * 2)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    Rectangle {
        id: artMask
        width: art.width
        height: art.height
        radius: Tokens.radiusArtwork
        visible: false
        layer.enabled: true
    }

    // The artwork and the title open the app that plays; the panel closes.
    function openApp(): void {
        Popups.close();
        Media.openPlayerApp(true);
    }

    MouseArea {
        x: art.x
        y: art.y
        width: titles.x + titles.width - art.x
        height: art.height
        enabled: Media.available
        cursorShape: Qt.ArrowCursor
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Open the app that is playing")
        Accessible.onPressAction: root.openApp()
        onClicked: root.openApp()
    }

    Column {
        id: titles
        x: art.x + art.width + Tokens.spacingSm
        anchors.verticalCenter: parent.verticalCenter
        width: transport.x - x - Tokens.spacingSm

        Label {
            width: parent.width
            text: Media.title !== "" ? Media.title : qsTr("Not playing")
            font.weight: Tokens.typographyTitleWeight
        }

        Caption {
            width: parent.width
            visible: text !== ""
            text: Media.artist
            font.pixelSize: Tokens.typographyCalloutSize
        }
    }

    Row {
        id: transport
        x: root.width - width - root.pad
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.spacingXs

        Repeater {
            model: [
                {icon: "media-prev", name: qsTr("Previous track"), action: "previous"},
                {icon: Media.playing ? "media-pause" : "media-play", name: Media.playing ? qsTr("Pause") : qsTr("Play"), action: "toggle"},
                {icon: "media-next", name: qsTr("Next track"), action: "next"}
            ]

            delegate: NavItem {
                id: button

                required property var modelData

                // Idle ("Not playing"): the tile stays, its controls do nothing.
                enabled: Media.available
                opacity: enabled ? 1 : Tokens.materialDisabledOpacity
                width: Tokens.panelCcTransportButton
                height: width
                accessibleName: modelData.name
                ringRadius: width / 2
                onActivated: {
                    if (modelData.action === "toggle")
                        Media.togglePlaying();
                    else if (modelData.action === "next")
                        Media.next();
                    else
                        Media.previous();
                }

                // Pressed: the shared pressed fill on a disk behind the glyph.
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: Appearance.withAlpha(Appearance.colors.hover, Tokens.controlPressedOpacity)
                    visible: press.pressed
                }

                Icon {
                    anchors.centerIn: parent
                    size: Tokens.menuIconSize
                    name: button.modelData.icon
                }

                MouseArea {
                    id: press
                    anchors.fill: parent
                    cursorShape: Qt.ArrowCursor
                    onClicked: {
                        button.forceActiveFocus();
                        button.activated();
                    }
                }
            }
        }
    }
}
