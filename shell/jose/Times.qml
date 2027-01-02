pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import Grassfield.Ui

// How long each thing takes, as an answer gives it (docs/design-system.md section 12.30): the minutes as large as a clock's, what they are for under them, and a press starts the timer.
Rectangle {
    id: root

    // [{name, minutes}]
    property var rows: []
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    signal picked(int minutes, string name)

    implicitHeight: line.implicitHeight
    radius: Tokens.radiusGroup
    color: Appearance.chipFill
    border.width: Appearance.increaseContrast ? PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio) : 0
    border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)

    Row {
        id: line

        Repeater {
            model: root.rows

            T.AbstractButton {
                id: one

                required property var modelData
                required property int index

                objectName: "joseTime" + one.index
                width: root.width / Math.max(1, root.rows.length)
                // As tall as the tallest of them.
                height: Math.max(implicitHeight, line.implicitHeight)
                implicitHeight: words.implicitHeight + 2 * Tokens.spacingMd
                hoverEnabled: true
                focusPolicy: Qt.TabFocus
                Accessible.role: Accessible.Button // button-ok: a number as large as a clock's, over what it counts
                Accessible.name: (one.modelData.minutes === 1 ? qsTr("%1: start a timer of one minute", "what it is for, for example Soft") : qsTr("%1: start a timer of %n minutes", "what it is for, for example Soft", one.modelData.minutes)).arg(one.modelData.name)
                Accessible.onPressAction: if (one.enabled && one.visible)
                    one.clicked()
                onClicked: root.picked(one.modelData.minutes, one.modelData.name)
                Keys.onPressed: event => {
                    if (!ActivationKeys.activation(event.key))
                        return;
                    event.accepted = true;
                    if (one.enabled && one.visible && !event.isAutoRepeat)
                        one.clicked();
                }

                background: Rectangle {
                    radius: Tokens.radiusGroup
                    color: "transparent"

                    HoverInk {
                        radius: parent.radius
                        hovered: one.hovered
                        pressed: one.down
                    }

                    // Between two of them.
                    Rectangle {
                        visible: one.index > 0
                        y: Tokens.spacingMd
                        width: PixelGrid.hairline(root.pixelRatio)
                        height: parent.height - 2 * y
                        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                    }

                    FocusRing {
                        visible: one.visualFocus
                        shapeRadius: Tokens.radiusGroup
                    }
                }

                contentItem: Item {
                    implicitHeight: words.implicitHeight

                    Column {
                        id: words
                        y: Tokens.spacingMd
                        width: parent.width

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: Tokens.spacingXs

                            Heading {
                                id: number
                                role: "large"
                                text: String(one.modelData.minutes)
                                font.features: ({tnum: 1})
                                Accessible.ignored: true
                            }
                            Words {
                                anchors.baseline: number.baseline
                                quiet: true
                                text: qsTr("min", "minutes, after a number")
                                Accessible.ignored: true
                            }
                        }
                        Words {
                            width: parent.width
                            leftPadding: Tokens.spacingSm
                            rightPadding: Tokens.spacingSm
                            horizontalAlignment: Text.AlignHCenter
                            small: true
                            quiet: true
                            text: one.modelData.name
                            Accessible.ignored: true
                        }
                    }
                }
            }
        }
    }
}
