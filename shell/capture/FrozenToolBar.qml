pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "FrozenPixels.js" as Pixels

// The bar of the frozen screen's tools (spec docs/specs/capture-suite.md § 3.1), the capture toolbar's plate and grammar: Close,
// the two tools (Pick Color, Ruler: they work on the same picture, so either is one press away) and, for Pick Color, the form the
// colour is copied in. Tab reaches its buttons.
//
// One is on every display and only one of those windows has the keyboard: none of them dims for it. Its plate takes the Mist's opaque form: the picture behind it is in the same window, where the compositor blurs nothing.
Item {
    id: root

    property string tool: "color"
    property string format: "hex"
    readonly property bool hovered: hover.hovered
    readonly property var formatNames: ({
            hex: qsTr("Hex"),
            rgb: qsTr("RGB"),
            hsl: qsTr("HSL"),
            oklch: qsTr("OKLCH")
        })

    signal closed
    signal toolChosen(string tool)
    signal formatChosen(string format)

    width: row.implicitWidth + 2 * Tokens.captureToolbarPadding
    height: Tokens.captureToolbarHeight
    Accessible.role: Accessible.ToolBar
    Accessible.name: root.tool === "ruler" ? qsTr("Ruler") : qsTr("Pick Color")

    HoverHandler {
        id: hover
    }

    // Swallows presses on the bar itself (between its groups).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Material {
        mistClass: "panel"
        anchors.fill: parent
        radius: Tokens.captureToolbarRadius
        transparency: 0
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: Tokens.captureToolbarGroupGap

        ToolbarGroup {
            ToolButton {
                capsule: true
                dimsWithWindow: false
                iconName: "close-glyph"
                accessibleName: qsTr("Close")
                onClicked: root.closed()
            }
        }

        ToolbarGroup {
            ToolButton {
                objectName: "tool_color"
                capsule: true
                dimsWithWindow: false
                radio: true
                checkable: true
                checked: root.tool === "color"
                iconName: "eyedropper"
                accessibleName: qsTr("Pick Color")
                onClicked: root.toolChosen("color")
            }

            ToolButton {
                objectName: "tool_ruler"
                capsule: true
                dimsWithWindow: false
                radio: true
                checkable: true
                checked: root.tool === "ruler"
                iconName: "ruler"
                accessibleName: qsTr("Ruler")
                onClicked: root.toolChosen("ruler")
            }
        }

        ToolbarGroup {
            visible: root.tool === "color"

            Repeater {
                model: Pixels.FORMATS

                delegate: ToolButton {
                    required property string modelData

                    objectName: "format_" + modelData
                    capsule: true
                dimsWithWindow: false
                    radio: true
                    checkable: true
                    checked: root.format === modelData
                    text: root.formatNames[modelData]
                    onClicked: root.formatChosen(modelData)
                }
            }
        }
    }
}
