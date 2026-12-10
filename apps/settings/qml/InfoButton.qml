import QtQuick
import Grassfield.Ui

// The (i) button at the end of a list row (Bluetooth's devices, Wi-Fi's networks): a ringed "i" in the secondary colour at the
// row buttons' one glyph size, in a hit target of density.minHit (R-5.4.3; UI audit of 2026-12-09, 5.10: it was 20); Space,
// Return or a click asks for the row's details (clicked).
Item {
    id: root

    property string accessibleName: ""
    // The ring shows for the keyboard's focus only, as a control's visualFocus: a click focuses the button without it.
    property bool clickFocused: false
    readonly property bool visualFocus: root.activeFocus && !root.clickFocused

    signal clicked

    implicitWidth: Tokens.densityMinHit
    implicitHeight: Tokens.densityMinHit
    activeFocusOnTab: true
    onActiveFocusChanged: if (!root.activeFocus)
        root.clickFocused = false
    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName
    Accessible.focusable: true
    Accessible.onPressAction: root.clicked()

    Keys.onPressed: event => {
        if (ActivationKeys.activation(event.key)) {
            root.clicked();
            event.accepted = true;
        }
    }

    // ToolButton's states behind the glyph: the hover fill under the pointer, the pressed fill while pressed (ADR-0039 step 15).
    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Appearance.withAlpha(Appearance.colors.hover, mouse.pressed ? Tokens.controlPressedOpacity : Tokens.materialHoverOpacity)
        visible: mouse.pressed || mouse.containsMouse
    }

    Icon {
        anchors.centerIn: parent
        name: "info"
        size: Tokens.settingsInfoSize
        color: mouse.pressed ? Appearance.colors.text : Appearance.windowSecondary
    }

    FocusRing {
        shapeRadius: root.width / 2
        visible: root.visualFocus
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            root.clickFocused = true;
            root.forceActiveFocus();
            root.clicked();
        }
    }
}
