pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "CaptureDraw.js" as Draw

// The bar of Draw on Screen (spec docs/specs/capture-suite.md § 3.5), the frozen screen's bar in its plate and grammar
// (FrozenToolBar): Close, the four tools, the colours (the capture editor's row), Undo, and Freeze the Screen. One is on every
// display and only one of those windows has the keyboard: none of them dims for it. Its plate takes the Mist's opaque form: a blur
// behind this window would blur behind the strokes too.
Item {
    id: root

    property string tool: "pen"
    // A name of Tokens.colorSwatch.
    property string swatch: "red"
    property bool canUndo: false
    // The screen is frozen, or being frozen; whether it can be now (the capture helper is idle).
    property bool frozen: false
    property bool canFreeze: true
    readonly property var toolNames: ({
            pen: qsTr("Pen"),
            arrow: qsTr("Arrow"),
            rectangle: qsTr("Rectangle"),
            highlighter: qsTr("Highlighter")
        })
    readonly property var colourNames: ({
            red: qsTr("Red"),
            orange: qsTr("Orange"),
            yellow: qsTr("Yellow"),
            green: qsTr("Green"),
            blue: qsTr("Blue"),
            purple: qsTr("Purple"),
            graphite: qsTr("Graphite")
        })

    signal closed
    signal toolChosen(string tool)
    signal swatchChosen(string swatch)
    signal undone
    signal freezeToggled

    width: row.implicitWidth + 2 * Tokens.captureToolbarPadding
    height: Tokens.captureToolbarHeight
    Accessible.role: Accessible.ToolBar
    Accessible.name: qsTr("Draw on Screen")

    // Swallows presses on the bar itself (between its groups).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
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
            anchors.verticalCenter: parent.verticalCenter

            ToolButton {
                objectName: "close"
                capsule: true
                dimsWithWindow: false
                iconName: "close-glyph"
                accessibleName: qsTr("Close")
                tooltip: qsTr("Erase and Close (Esc)")
                onClicked: root.closed()
            }
        }

        ToolbarGroup {
            anchors.verticalCenter: parent.verticalCenter

            Repeater {
                model: Draw.TOOLS

                delegate: ToolButton {
                    required property string modelData

                    objectName: "tool_" + modelData
                    capsule: true
                    dimsWithWindow: false
                    radio: true
                    checkable: true
                    checked: root.tool === modelData
                    iconName: modelData
                    accessibleName: root.toolNames[modelData]
                    tooltip: qsTr("%1 (%2)").arg(root.toolNames[modelData]).arg(Draw.KEYS[modelData])
                    onClicked: root.toolChosen(modelData)
                }
            }
        }

        SwatchRow {
            objectName: "colours"
            anchors.verticalCenter: parent.verticalCenter
            exclusive: true
            captionShown: false
            swatchSize: Tokens.screenshotSwatchSize
            activeFocusOnTab: true
            accessibleName: qsTr("Color")
            model: Draw.COLOURS.map(name => ({
                        id: name,
                        color: Tokens.colorSwatch[name],
                        name: root.colourNames[name],
                        state: root.swatch === name ? 2 : 0
                    }))
            onChosen: index => root.swatchChosen(Draw.COLOURS[index])
        }

        ToolbarGroup {
            anchors.verticalCenter: parent.verticalCenter

            ToolButton {
                objectName: "undo"
                capsule: true
                dimsWithWindow: false
                enabled: root.canUndo
                iconName: "undo"
                accessibleName: qsTr("Undo")
                onClicked: root.undone()
            }

            ToolButton {
                objectName: "freeze"
                capsule: true
                dimsWithWindow: false
                checkable: true
                checked: root.frozen
                enabled: root.canFreeze || root.frozen
                iconName: "snowflake"
                accessibleName: qsTr("Freeze the Screen")
                onClicked: root.freezeToggled()
            }
        }
    }
}
