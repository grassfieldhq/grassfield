pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "../platform/WindowTiling.js" as WindowTiling

// The tab of a joined group (docs/specs/tiling.md TL44; docs/design-system.md section 12.24): a small plate of Highland Mist with a grip that
// moves the whole group, Save…, its layout and Minimize. The layout button turns the plate into the layouts a group can take; the plate keeps
// its width meanwhile, so it never slips from under the pointer.
Item {
    id: root

    // How many windows the group has, and how it is set out now ("columns", "main", "grid", "" for none of them).
    property int count: 2
    property string form: ""
    property bool canSave: true
    property bool choosing: false

    signal moved
    signal saved
    signal minimized
    signal formed(string form)

    readonly property var forms: [
        {id: "columns", name: qsTr("Columns")},
        {id: "main", name: qsTr("Main Window and Column")},
        {id: "grid", name: qsTr("Grid")}
    ].filter(f => WindowTiling.joinForms(root.count).indexOf(f.id) >= 0)
    // The wider of its two rows: the plate's width whichever it shows.
    readonly property real mostWidth: Math.max(actions.width, choices.width) + 2 * Tokens.spacingXs
    // The room its shadow takes on every side.
    readonly property int shadowRoom: mist.shadowMargin

    implicitWidth: root.mostWidth
    implicitHeight: Tokens.controlToolButtonCompactSize + 2 * Tokens.spacingXs
    width: implicitWidth
    height: implicitHeight
    Accessible.role: Accessible.ToolBar
    Accessible.name: qsTr("Joined windows")

    Material {
        id: mist
        anchors.fill: parent
        mistClass: "menu"
        radius: Tokens.radiusMenu
    }

    HoverHandler {
        id: over
        onHoveredChanged: {
            if (!over.hovered)
                root.choosing = false;
        }
    }

    Item {
        anchors.fill: parent
        anchors.margins: Tokens.spacingXs
        clip: true

        Row {
            id: actions
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Tokens.spacingXs
            visible: !root.choosing

            ToolButton {
                id: grip
                compact: true
                dimsWithWindow: false
                accessibleName: qsTr("Move the Group")
                tooltip: ""
                // The compositor's plugin moves the group from the press until the button goes up.
                onPressed: root.moved()

                HoverHandler {
                    cursorShape: grip.down ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                }

                Grid {
                    anchors.centerIn: parent
                    columns: 2
                    spacing: Tokens.spacingXs

                    Repeater {
                        model: 6

                        Rectangle {
                            width: Tokens.tilingGripDot
                            height: Tokens.tilingGripDot
                            radius: Tokens.tilingGripDot / 2
                            color: grip.glyphColor
                        }
                    }
                }
            }

            ToolButton {
                compact: true
                dimsWithWindow: false
                text: qsTr("Save…")
                accessibleName: qsTr("Save Mise en Place…")
                enabled: root.canSave
                onClicked: root.saved()
            }

            ToolButton {
                id: layoutButton
                compact: true
                dimsWithWindow: false
                menuButton: true
                accessibleName: qsTr("Group Layout")
                onClicked: root.choosing = true

                TileGlyph {
                    anchors.centerIn: parent
                    width: Tokens.controlToolIconSize
                    zones: WindowTiling.formZones(root.form || "columns", root.count)
                    own: -1
                    color: layoutButton.glyphColor
                }
            }

            ToolButton {
                compact: true
                dimsWithWindow: false
                iconName: "minimize-glyph"
                accessibleName: qsTr("Minimize the Group")
                onClicked: root.minimized()
            }
        }

        Row {
            id: choices
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Tokens.spacingXs
            visible: root.choosing

            Repeater {
                model: root.forms

                ToolButton {
                    id: choice

                    required property var modelData

                    compact: true
                    dimsWithWindow: false
                    checkable: true
                    radio: true
                    checked: root.form === choice.modelData.id
                    accessibleName: choice.modelData.name
                    onClicked: {
                        root.choosing = false;
                        root.formed(choice.modelData.id);
                    }

                    TileGlyph {
                        anchors.centerIn: parent
                        width: Tokens.controlToolIconSize
                        zones: WindowTiling.formZones(choice.modelData.id, root.count)
                        own: -1
                        color: choice.glyphColor
                    }
                }
            }
        }
    }
}
