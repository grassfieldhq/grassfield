pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Displays.js" as Displays

// The band at the top of Displays (docs/audits/settings-parity-2026-10-26.md § Displays): across the whole pane from its
// top, white darkening a little to a separator; each display's picture (a laptop for a built-in panel, else a display) and name,
// centred. With several displays a click, or Space or Return on a focused one, chooses the display the groups below set; its
// name is bold, the others' secondary. The first item of the page's column: the band is drawn out to the pane's top and sides.
Item {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    property var monitors: []
    property string selected: ""
    // The main display's output name (ADR-0044): with several displays, "Main display" under its name.
    property string mainName: ""
    // The pane's width (the band spans it, not just the column).
    property real paneWidth: width

    signal picked(string name)

    readonly property real columnX: parent ? parent.x : 0
    readonly property bool several: root.monitors.length > 1

    // Two displays of one model add their connectors (Displays.nameFor).
    function nameOf(m: var): string {
        return Displays.nameFor(m, root.monitors, qsTr("Built-in Display"), qsTr("%1 (%2)", "a display's model (its connector)"));
    }

    width: parent ? parent.width : implicitWidth
    // The first group comes settingsDisplayFirstGroupY below the pane's top; the column adds its gap after this item.
    implicitHeight: Tokens.settingsDisplayFirstGroupY - Tokens.settingsContentTop - Tokens.settingsGroupGap
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Displays")

    Rectangle {
        x: -root.columnX
        y: -Tokens.settingsContentTop
        width: root.paneWidth
        height: Tokens.settingsDisplaySeparatorY
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Appearance.withAlpha(Appearance.colors.text, 0)
            }
            GradientStop {
                position: 1
                color: Appearance.withAlpha(Appearance.colors.text, Tokens.settingsDisplayBandOpacity)
            }
        }
    }

    Rectangle {
        x: -root.columnX
        y: Tokens.settingsDisplaySeparatorY - Tokens.settingsContentTop
        width: root.paneWidth
        height: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Tokens.settingsDisplayPictureTop - Tokens.settingsContentTop
        spacing: Tokens.settingsDisplayPictureGap

        Repeater {
            model: root.monitors

            delegate: Item {
                id: entry

                required property var modelData
                readonly property bool isSelected: entry.modelData.name === root.selected

                width: Math.max(Tokens.settingsDisplayPictureWidth, label.implicitWidth, roleLine.visible ? roleLine.implicitWidth : 0)
                height: Tokens.settingsDisplayNameBaseline - Tokens.settingsDisplayPictureTop + label.height - label.baselineOffset
                activeFocusOnTab: root.several
                Accessible.role: Accessible.RadioButton
                Accessible.name: roleLine.visible ? label.text + ", " + roleLine.text : label.text
                Accessible.checkable: true
                Accessible.checked: entry.isSelected
                Accessible.focusable: root.several
                Accessible.onPressAction: root.picked(entry.modelData.name)

                Keys.onPressed: event => {
                    if (ActivationKeys.activation(event.key)) {
                        root.picked(entry.modelData.name);
                        event.accepted = true;
                    }
                }

                DevicePicture {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Tokens.settingsDisplayPictureWidth
                    height: Tokens.settingsDisplayPictureHeight
                    kind: Displays.isBuiltIn(entry.modelData) ? "laptop" : "desktop"
                }

                Text {
                    id: label
                    textFormat: Text.PlainText
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Tokens.settingsDisplayNameBaseline - Tokens.settingsDisplayPictureTop - baselineOffset
                    text: root.nameOf(entry.modelData)
                    color: entry.isSelected || !root.several ? Appearance.colors.text : Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                    font.weight: entry.isSelected || !root.several ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
                }

                // Which display is the main one, at a glance (the owner's rc6 report: the role could not be found).
                Text {
                    id: roleLine
                    visible: root.several && entry.modelData.name === root.mainName
                    textFormat: Text.PlainText
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Tokens.settingsDisplayRoleBaseline - Tokens.settingsDisplayPictureTop - baselineOffset
                    text: qsTr("Main display")
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                }

                // The keyboard's ring: a click on a display draws none (docs/design-system.md section 11).
                KeyFocus {
                    id: entryFocus
                }

                FocusRing {
                    visible: entryFocus.active
                    shapeRadius: Tokens.radiusGroup
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: root.several
                    onClicked: root.picked(entry.modelData.name)
                }
            }
        }
    }
}
