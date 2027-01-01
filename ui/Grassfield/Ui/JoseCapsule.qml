pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T

// José beside a text (ADR-0127 D-7, docs/design-system.md section 12.30): her portrait and what she offers to do with it, in one line. The same line stands in an application, over the selection
// (JoseSelection), and in the shell, where the answer comes under it. It draws no ground: its host does (Popover).
Item {
    id: root

    // [{id, text}]
    property var actions: []
    // The one whose answer is there or awaited, "" for none.
    property string current: ""
    property string scarf: ""
    // What goes on, as for the portrait: "waiting" or "".
    property string doing: ""
    // The keys reach its buttons. In an application they do not: her key does (docs/specs/jose.md section 13).
    property bool keys: true
    readonly property real inset: Tokens.spacingXs + Tokens.horizonThickness / 2
    readonly property alias buttons: choices
    readonly property alias portrait: face

    signal pressed(string id)

    implicitWidth: line.x + line.implicitWidth + root.inset
    implicitHeight: Tokens.joseBesideButtonHeight + 2 * root.inset
    Accessible.role: Accessible.ToolBar
    Accessible.name: qsTr("José", "the name of the system's AI")

    JosePortrait {
        id: face
        objectName: "capsulePortrait"
        x: root.inset + Tokens.horizonThickness / 2
        anchors.verticalCenter: parent.verticalCenter
        size: Tokens.joseTileSize
        scarf: root.scarf
        doing: root.doing
    }

    Row {
        id: line
        x: face.x + face.width + Tokens.spacingXs
        y: root.inset

        Repeater {
            id: choices
            model: root.actions

            T.AbstractButton {
                id: choice

                required property var modelData
                readonly property bool chosen: choice.modelData.id === root.current

                objectName: "capsule_" + choice.modelData.id
                text: choice.modelData.text
                implicitWidth: label.implicitWidth + 2 * Tokens.spacingMd
                implicitHeight: Tokens.joseBesideButtonHeight
                hoverEnabled: true
                focusPolicy: root.keys ? Qt.TabFocus : Qt.NoFocus
                opacity: Appearance.dimsDisabled(choice) ? Tokens.materialDisabledOpacity : 1
                Accessible.role: Accessible.Button // button-ok: one of a few words in a line beside the selection, as tall as the portrait
                Accessible.name: choice.text
                Accessible.checked: choice.chosen
                Accessible.onPressAction: if (choice.enabled && choice.visible)
                    choice.clicked()
                Keys.onPressed: event => {
                    if (!ActivationKeys.activation(event.key))
                        return;
                    event.accepted = true;
                    if (choice.enabled && choice.visible && !event.isAutoRepeat)
                        choice.clicked();
                }
                onClicked: root.pressed(choice.modelData.id)

                background: Rectangle {
                    radius: Tokens.radiusGroup
                    color: Appearance.withAlpha(Appearance.colors.hover, choice.down ? Tokens.materialHoverOpacity * Tokens.materialHoverActiveFactor : Tokens.materialHoverOpacity)
                    opacity: choice.hovered || choice.down || choice.chosen ? 1 : 0

                    Behavior on opacity {
                        enabled: !choice.hovered && !Appearance.reduceMotion
                        NumberAnimation {
                            duration: Tokens.motionFast
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }

                    FocusRing {
                        visible: choice.visualFocus
                        shapeRadius: Tokens.radiusGroup
                    }
                }

                contentItem: Text {
                    id: label
                    textFormat: Text.PlainText
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: choice.text
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.joseTextSize
                    font.variableAxes: Appearance.axes(Tokens.joseTextSize)
                    font.weight: choice.chosen ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
                    Accessible.ignored: true
                }
            }
        }
    }
}
