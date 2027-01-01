pragma ComponentBehavior: Bound
import qs.overlay.controlcenter
import qs.services
import QtQuick
import Grassfield.Ui
import "../../platform/Ongoing.js" as Ongoing

// The track that plays, in the open capsule of the menu bar (ADR-0074 amendment 3): its artwork, its title and its artist, where it stands
// on the horizon line, then previous, play or pause, next. A radio has no length, and no line.
Column {
    id: root

    // The click on the artwork opened the player: the capsule goes.
    signal finished

    spacing: Tokens.spacingSm

    function openApp(): void {
        Media.openPlayerApp(false);
        root.finished();
    }

    Item {
        width: parent.width
        height: art.height

        Artwork {
            id: art
            width: Tokens.ongoingArtSize
        }

        Column {
            x: art.width + Tokens.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x

            Label {
                width: parent.width
                text: Media.title !== "" ? Media.title : qsTr("Nothing playing")
                font.weight: Tokens.typographyTitleWeight
            }

            Caption {
                width: parent.width
                visible: text !== ""
                text: Media.artist
                font.pixelSize: Tokens.typographyCalloutSize
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: Media.available
            cursorShape: Qt.ArrowCursor
            Accessible.role: Accessible.Button  // button-ok: the artwork and title area, which opens the player
            Accessible.name: qsTr("Open the app that is playing")
            Accessible.onPressAction: root.openApp()
            onClicked: root.openApp()
        }
    }

    Item {
        width: parent.width
        height: at.height
        visible: Media.length > 0

        Caption {
            id: at
            text: Ongoing.duration(Media.position)
            font.features: {
                "tnum": 1
            }
        }

        HorizonProgress {
            anchors.verticalCenter: parent.verticalCenter
            x: whole.width + Tokens.spacingSm
            width: parent.width - 2 * x
            value: Media.length > 0 ? Media.position / Media.length : 0
            accessibleName: qsTr("Where the track stands")
        }

        Caption {
            id: whole
            anchors.right: parent.right
            text: Ongoing.duration(Media.length)
            font.features: {
                "tnum": 1
            }
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Tokens.spacingLg

        ToolButton {
            objectName: "capsulePrevious"
            iconName: "media-prev"
            dimsWithWindow: false
            enabled: Media.available
            accessibleName: qsTr("Previous track")
            onClicked: Media.previous()
        }

        ToolButton {
            objectName: "capsuleToggle"
            iconName: Media.playing ? "media-pause" : "media-play"
            dimsWithWindow: false
            enabled: Media.available
            accessibleName: Media.playing ? qsTr("Pause") : qsTr("Play")
            onClicked: Media.togglePlaying()
        }

        ToolButton {
            objectName: "capsuleNext"
            iconName: "media-next"
            dimsWithWindow: false
            enabled: Media.available
            accessibleName: qsTr("Next track")
            onClicked: Media.next()
        }
    }
}
