pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import Grassfield.Ui
import "Changes.js" as Changes
import "Jose.js" as Logic

// A corrected text, each change a button that puts the person's own words back (ADR-0127 D-7; docs/design-system.md section 12.30). What is new stands on the horizon line, in the weight of a title:
// never told by its colour alone. A long text shows its changes alone, with the words around them.
Flow {
    id: root

    property var parts: []
    property var back: []
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    signal pressed(int change)

    spacing: Tokens.spacingXs
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("The corrected text")

    Repeater {
        model: Changes.shown(root.parts)

        Loader {
            id: piece

            required property var modelData

            sourceComponent: piece.modelData.line === true ? end : piece.modelData.change !== undefined ? changed : word

            // As wide as the text: what follows starts a line.
            Component {
                id: end

                Item {
                    implicitWidth: root.width
                    implicitHeight: PixelGrid.hairline(root.pixelRatio)
                }
            }

            Component {
                id: word

                Words {
                    width: Math.min(implicitWidth, root.width)
                    text: piece.modelData.gap === true ? "…" : piece.modelData.word
                }
            }

            Component {
                id: changed

                T.AbstractButton {
                    id: button

                    readonly property bool mine: root.back.includes(piece.modelData.change)
                    readonly property string now: button.mine ? piece.modelData.before : piece.modelData.after
                    readonly property string was: button.mine ? piece.modelData.after : piece.modelData.before

                    objectName: "change" + piece.modelData.change
                    text: button.now
                    implicitWidth: Math.min(said.implicitWidth, root.width)
                    implicitHeight: said.implicitHeight
                    hoverEnabled: true
                    focusPolicy: Qt.TabFocus
                    Accessible.role: Accessible.Button // button-ok: words of the text itself, which put the ones they replace back
                    Accessible.name: Logic.fill(button.mine ? qsTr("%1, as you wrote it. Press to correct it: %2") : qsTr("%1, corrected. Press to put yours back: %2"), [button.now, button.was])
                    Accessible.onPressAction: if (button.enabled && button.visible)
                        button.clicked()
                    Keys.onPressed: event => {
                        if (!ActivationKeys.activation(event.key))
                            return;
                        event.accepted = true;
                        if (button.enabled && button.visible && !event.isAutoRepeat)
                            button.clicked();
                    }
                    onClicked: root.pressed(piece.modelData.change)

                    background: Item {
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -Tokens.spacingXs / 2
                            radius: Tokens.radiusControl
                            visible: button.hovered || button.down
                            color: Appearance.withAlpha(Appearance.colors.hover, button.down ? Tokens.materialHoverOpacity * Tokens.materialHoverActiveFactor : Tokens.materialHoverOpacity)
                        }

                        Rectangle {
                            objectName: "changeLine"
                            anchors.bottom: parent.bottom
                            width: parent.width
                            // Back to the person's own, it is thin: still a word to press.
                            height: button.mine ? PixelGrid.hairline(root.pixelRatio) : PixelGrid.stroke(Tokens.horizonThickness, root.pixelRatio)
                            radius: height / 2
                            color: button.mine ? Appearance.colors.textSecondary : Appearance.colors.accentLine
                        }

                        FocusRing {
                            visible: button.visualFocus
                            shapeRadius: Tokens.radiusControl
                        }
                    }

                    contentItem: Words {
                        id: said
                        text: button.now
                        quiet: button.mine
                        font.weight: button.mine ? Tokens.typographyMenuWeight : Tokens.typographyTitleWeight
                        Accessible.ignored: true
                    }

                    Tooltip {
                        id: tip
                        readonly property Item host: button.Window.contentItem ?? button
                        readonly property point place: tip.shown ? button.mapToItem(tip.host, button.width / 2, button.height + Tokens.spacingXs) : Qt.point(0, 0)
                        parent: tip.host
                        z: 1
                        x: Math.max(0, Math.min(tip.host.width - tip.width, tip.place.x - tip.width / 2))
                        y: tip.place.y
                        text: button.mine ? qsTr("Corrected: %1").arg(button.was) : qsTr("Yours: %1", "the words the person wrote, before the correction").arg(button.was)
                        shown: button.hovered && !button.down && button.visible
                    }
                }
            }
        }
    }
}
