import QtQuick
import Grassfield.Ui

// A category chip of the Apps panel: a capsule, accent-filled when it is the selected category, with a
// focus ring while it holds the keyboard focus. Its label is running text's size, body (UI audit 2026-12-09, 5.7: the chips
// were larger than the text around them).
Item {
    id: root

    required property string label
    property bool active: false
    property bool focused: false

    signal clicked

    implicitWidth: text.implicitWidth + 2 * Tokens.launcherChipPadding
    implicitHeight: Tokens.launcherChipHeight
    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.checked: active
    Accessible.focused: focused
    // An assistive technology's press (AT-SPI) acts only like the pointer and the keys would: never hidden or disabled (R12).
    Accessible.onPressAction: if (root.visible && root.enabled)
        root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.active ? Appearance.colors.selection : Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        visible: area.containsMouse && !root.active
        color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
    }

    // The shared keyboard focus ring, 3 px outside the chip (R-8.3, ADR-0039 step 7): the chips are reached by keys only (Tab,
    // Shift+Tab, Up from the grid), so `focused` is keyboard focus.
    FocusRing {
        shapeRadius: root.height / 2
        visible: root.focused
    }

    Text {
        id: text
        anchors.centerIn: parent
        text: root.label
        textFormat: Text.PlainText
        color: root.active ? Appearance.colors.selectionText : Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        font.weight: Tokens.typographyMenuWeight
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        onClicked: root.clicked()
    }
}
