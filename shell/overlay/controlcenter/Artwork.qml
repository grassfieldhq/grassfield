pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import QtQuick.Effects
import Grassfield.Ui

// The artwork of what plays (MPRIS), in Quick Settings' tile and in the menu bar's capsule: a square of its `width`, with the artwork's
// corner (radius.artwork): a real mask, so the corners are round (a clip on a Rectangle clips to its box).
Item {
    id: root

    height: root.width

    Item {
        anchors.fill: parent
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
            id: cover
            anchors.fill: parent
            // Never the player's URL: a PNG the shell made from its file or https resource (ThemeIcons.artSource).
            source: ThemeIcons.artSource(Media.artShown)
            sourceSize: Qt.size(root.width * 2, root.width * 2)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        // A track without a cover (a radio, a podcast, a page's video) wears the menu bar's note, never an empty square.
        Icon {
            objectName: "coverGlyph"
            followsText: false
            anchors.centerIn: parent
            size: parent.width / 2
            name: "music-note"
            color: Appearance.colors.textSecondary
            visible: String(cover.source) === "" || cover.status === Image.Error
        }
    }

    Rectangle {
        id: artMask
        anchors.fill: parent
        radius: Tokens.radiusArtwork
        visible: false
        layer.enabled: true
    }
}
