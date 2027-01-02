pragma ComponentBehavior: Bound
import qs.overlay.controlcenter
import qs.services
import QtQuick
import Grassfield.Ui

// Appearance (Light/Dark) and Material (transparency, Reduce Transparency, Reduce Motion), CC8.
// Every change is applied live and persisted to grassfield.json through Settings.
Column {
    id: root

    component SwitchRow: Item {
        id: sw
        property string text: ""
        property alias checked: toggle.checked
        signal toggled(bool checked)
        width: parent.width
        height: Math.max(Tokens.menuItemHeight, label.implicitHeight + Tokens.spacingXs)

        // Wraps to a second line instead of ending in an ellipsis (GF-097).
        Label {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - toggle.width - Tokens.spacingSm
            text: sw.text
            wrapMode: Text.WordWrap
            maximumLineCount: 2
        }

        Toggle {
            id: toggle
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            accessibleName: sw.text
            onToggled: value => sw.toggled(value)
        }
    }

    width: parent ? parent.width : implicitWidth
    spacing: Tokens.spacingSm

    Row {
        width: parent.width
        spacing: Tokens.spacingSm

        Repeater {
            model: [
                {id: "light", text: qsTranslate("AppearanceSection", "Light"), icons: ["sun"]},
                {id: "dark", text: qsTr("Dark"), icons: ["moon"]},
                // Auto: light by day, dark at night (docs/specs/controlcenter.md, CC8); drawn as both glyphs.
                {id: "auto", text: qsTranslate("AppearanceSection", "Auto"), icons: ["appearance"]}
            ]

            delegate: Item {
                id: choice

                required property var modelData
                readonly property bool selected: Settings.appearance === modelData.id

                width: (parent.width - 2 * Tokens.spacingSm) / 3
                height: Tokens.panelTileHeight
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.text
                Accessible.checked: selected
                Accessible.onPressAction: Settings.setAppearance(modelData.id)
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return) {
                        Settings.setAppearance(modelData.id);
                        event.accepted = true;
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusControl
                    color: choice.selected ? Appearance.colors.selection : Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
                }

                HoverInk {
                    radius: Tokens.radiusControl
                    hovered: choiceArea.containsMouse
                    pressed: choiceArea.pressed
                }

                // The shared ring outside the tile, after a key only (ADR-0039 step 7).
                KeyFocus {
                    id: choiceFocus
                }

                FocusRing {
                    visible: choiceFocus.active
                }

                Column {
                    anchors.centerIn: parent
                    spacing: Tokens.spacingXs

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Tokens.spacingXs

                        Repeater {
                            model: choice.modelData.icons

                            delegate: Icon {
                                required property string modelData
                                size: Tokens.panelAppearanceGlyphSize
                                name: modelData
                                color: choice.selected ? Appearance.colors.selectionText : Appearance.colors.text
                            }
                        }
                    }

                    // As wide as the tile allows, inside its padding: a longer word (French, +30 %) ends in an ellipsis; the tile's
                    // accessible name keeps it whole.
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(implicitWidth, choice.width - 2 * Tokens.spacingSm)
                        horizontalAlignment: Text.AlignHCenter
                        text: choice.modelData.text
                        color: choice.selected ? Appearance.colors.selectionText : Appearance.colors.text
                    }
                }

                MouseArea {
                    id: choiceArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.ArrowCursor
                    onClicked: Settings.setAppearance(choice.modelData.id)
                }
            }
        }
    }

    Row {
        width: parent.width
        spacing: Tokens.spacingSm

        // At most half of what the percentage leaves, so the slider keeps the other half; a longer word ends in an ellipsis and
        // the slider's accessible name says it.
        Label {
            id: transparencyLabel
            width: Math.min(implicitWidth, (parent.width - percent.width - 2 * parent.spacing) / 2)
            text: qsTr("Transparency")
            anchors.verticalCenter: parent.verticalCenter
        }

        Slider {
            knobless: true
            trackHeight: Tokens.controlSliderTrackCompact
            width: parent.width - transparencyLabel.width - percent.width - 2 * parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            accessibleName: qsTr("Transparency")
            value: Settings.transparency
            stepSize: 0.05
            onMoved: v => Settings.setTransparency(v)
        }

        Label {
            id: percent
            width: Tokens.panelPercentWidth
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: qsTr("%1%").arg(Math.round(Settings.transparency * 100))
            // Tabular figures: a changing number keeps its width and does not move what stands beside it (UI audit of 2026-12-12, T4).
            font.features: {"tnum": 1}
        }
    }

    SwitchRow {
        text: qsTr("Reduce Transparency")
        checked: Settings.reduceTransparency
        onToggled: value => Settings.setReduceTransparency(value)
    }

    SwitchRow {
        text: qsTr("Reduce Motion")
        checked: Settings.reduceMotion
        onToggled: value => Settings.setReduceMotion(value)
    }
}
