import QtQuick
import QtQuick.Templates as T
import Grassfield.Ui

// A line of the welcome of José's panel that can be pressed: a symbol and a sentence, on the hover ink of a row.
T.AbstractButton {
    id: root

    property string iconName: ""
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    implicitHeight: Tokens.joseIdeaHeight
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    opacity: Appearance.dimsDisabled(root) ? Tokens.materialDisabledOpacity : 1
    Accessible.role: Accessible.Button // button-ok: a row of the welcome, a symbol and a sentence, as tall as a finger
    Accessible.name: root.text
    Accessible.onPressAction: if (root.enabled && root.visible)
        root.clicked()
    Keys.onPressed: event => {
        if (!ActivationKeys.activation(event.key))
            return;
        event.accepted = true;
        if (root.enabled && root.visible && !event.isAutoRepeat)
            root.clicked();
    }

    background: Rectangle {
        radius: Tokens.radiusGroup
        color: Appearance.withAlpha(Appearance.colors.hover, root.down ? Tokens.materialHoverOpacity * Tokens.materialHoverActiveFactor : Tokens.materialHoverOpacity)
        opacity: root.hovered || root.down ? 1 : 0
        Behavior on opacity {
            enabled: !root.hovered && !Appearance.reduceMotion
            NumberAnimation {
                duration: Tokens.motionFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
        FocusRing {
            visible: root.visualFocus
            shapeRadius: Tokens.radiusGroup
        }
    }

    contentItem: Item {
        Icon {
            id: glyph
            x: Tokens.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.controlToolIconSize
            name: root.iconName
        }
        Words {
            x: glyph.x + glyph.width + Tokens.spacingMd
            width: parent.width - x - Tokens.spacingSm
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            maximumLineCount: 1
            elide: Text.ElideRight
            Accessible.ignored: true
        }
    }
}
