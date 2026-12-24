pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui

// The keyboard shortcuts of the session, to look up: a search field over the list by group (Applications, Windows, Desktops…),
// each action with its keys in the device's style. The one list of the shell's sheet (Super+/, the Grassfield menu) and of
// Settings > Keyboard (docs/specs/menubar.md, Keyboard shortcuts). Read-only: `shortcuts` comes from Bindings.parse().
FocusScope {
    id: root

    // [{keys: "Super + Q", description}] (Bindings.parse).
    property var shortcuts: []
    // The surface behind the list, read by its texts: a material's secondary text in the shell, a window's in an app.
    property color secondaryColor: Appearance.colors.textSecondary
    property int listHeight: Tokens.panelShortcutsListHeight
    readonly property var rows: Bindings.rows(root.shortcuts, field.text, t => qsTranslate("Bindings", t), k => MenuShortcut.label(k, Appearance.shortcutStyle))
    readonly property alias query: field.text

    implicitHeight: column.implicitHeight

    Column {
        id: column
        width: parent.width
        spacing: Tokens.spacingMd

        SearchField {
            id: field
            width: parent.width
            focus: true
            placeholderText: qsTr("Search shortcuts")
            Accessible.name: qsTr("Search shortcuts")
            Keys.onDownPressed: list.flickBy(1)
            Keys.onUpPressed: list.flickBy(-1)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) {
                    list.flickBy(event.key === Qt.Key_PageDown ? list.pageRows : -list.pageRows);
                    event.accepted = true;
                }
            }
        }

        Item {
            width: parent.width
            height: root.listHeight

            StateMessage {
                anchors.fill: parent
                visible: root.rows.length === 0
                scene: "search"
                color: root.secondaryColor
                text: field.text === "" ? qsTr("The list of shortcuts could not be read.") : qsTr("No results for “%1”").arg(field.text)
            }

            ListView {
                id: list

                readonly property int pageRows: Math.max(1, Math.floor(height / Tokens.menuItemHeight) - 1)

                // The keys scroll by whole rows, the focus stays in the field.
                function flickBy(count: int): void {
                    const end = Math.max(originY, originY + contentHeight - height);
                    contentY = Math.max(originY, Math.min(end, contentY + count * Tokens.menuItemHeight));
                }

                anchors.fill: parent
                visible: root.rows.length > 0
                clip: true
                model: root.rows
                boundsBehavior: Flickable.StopAtBounds
                activeFocusOnTab: true
                Accessible.role: Accessible.List
                Accessible.name: qsTr("Keyboard shortcuts")
                Keys.onDownPressed: flickBy(1)
                Keys.onUpPressed: flickBy(-1)
                section.property: "modelData.group"
                section.delegate: Item {
                    id: head

                    required property string section

                    width: list.width - bar.width
                    height: title.implicitHeight + Tokens.spacingMd

                    SectionHeader {
                        id: title
                        width: parent.width
                        anchors.bottom: parent.bottom
                        text: head.section
                    }
                }

                KeyFocus {
                    id: listFocus
                    target: list
                }

                delegate: Item {
                    id: row

                    required property var modelData

                    width: list.width - bar.width
                    height: Math.max(Tokens.menuItemHeight, action.implicitHeight + Tokens.spacingXs)
                    Accessible.role: Accessible.ListItem
                    Accessible.name: row.modelData.title + ", " + row.modelData.keys.join(", ")

                    Text {
                        id: action
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - keys.width - Tokens.spacingLg
                        textFormat: Text.PlainText
                        text: row.modelData.title
                        wrapMode: Text.Wrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyBodyLineHeight
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                        Accessible.ignored: true
                    }

                    Text {
                        id: keys
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                        textFormat: Text.PlainText
                        text: row.modelData.keys.join("  ")
                        color: root.secondaryColor
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                        Accessible.ignored: true
                    }
                }
            }

            ScrollBar {
                id: bar
                flickable: list
                anchors.right: parent.right
                height: parent.height
            }

            FocusRing {
                visible: listFocus.active
            }
        }
    }
}
