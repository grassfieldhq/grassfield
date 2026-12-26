import QtQuick

// One app's volume (docs/design-system.md section 12.4b; the bar's Sound menu, Quick Settings' Sound, Settings > Sound): its glyph, which
// mutes it, its name, and its level. `inset`: the room the glyph's column leaves on the left. The slider is the compact one, without a
// knob, as the levels above it. Up and Down belong to the list it is in.
Item {
    id: root

    property string name: ""
    // 0 to 1.
    property real volume: 0
    property bool muted: false
    property alias slider: level

    signal moved(real value)
    signal muteToggled

    implicitHeight: Math.max(Tokens.menuItemHeight, label.implicitHeight)
    Accessible.role: Accessible.Grouping
    Accessible.name: root.name

    ToolButton {
        id: glyph
        anchors.verticalCenter: parent.verticalCenter
        compact: true
        dimsWithWindow: false
        iconName: root.muted || root.volume <= 0 ? "volume-mute" : root.volume < 0.34 ? "volume-1" : root.volume < 0.67 ? "volume-2" : "volume-3"
        accessibleName: root.muted ? qsTr("Unmute %1", "an app").arg(root.name) : qsTr("Mute %1", "an app").arg(root.name)
        onClicked: root.muteToggled()
    }

    ElidedText {
        id: label
        anchors.left: glyph.right
        anchors.leftMargin: Tokens.spacingXs
        anchors.verticalCenter: parent.verticalCenter
        width: (parent.width - glyph.width) * Tokens.controlAppVolumeNameShare - Tokens.spacingSm
        textFormat: Text.PlainText
        text: root.name
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        font.weight: Tokens.typographyMenuWeight
        Accessible.ignored: true
    }

    Slider {
        id: level
        anchors.left: label.right
        anchors.leftMargin: Tokens.spacingSm
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        knobless: true
        verticalKeys: false
        trackHeight: Tokens.controlSliderTrackCompact
        accessibleName: qsTr("Volume of %1", "an app").arg(root.name)
        value: root.muted ? 0 : root.volume
        onMoved: v => root.moved(v)
    }
}
