pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui

// The keyboard shortcuts of the session, to look up: a search field over the list by group (Applications, Windows, Desktops…),
// each action with its keys in the device's style. The one list of the shell's sheet (Super+/, the Grassfield menu) and of
// Settings > Keyboard (docs/specs/menubar.md, Keyboard shortcuts). `shortcuts` comes from Bindings.fromBinds(). With `editing` (Settings, ADR-0097: then from OwnShortcuts.withChanges()) a shortcut that can
// be changed has a Change… button.
FocusScope {
    id: root

    // [{keys: "Super + Q", description}] (Bindings.fromBinds).
    property var shortcuts: []
    // The host is still asking for them: no message meanwhile.
    property bool waiting: false
    property bool editing: false

    // Change… on the shortcut of a row (OwnShortcuts.rows `entry`), with the action's name as shown.
    signal changeRequested(var entry, string title)
    // The surface behind the list, read by its texts: a material's secondary text in the shell, a window's in an app.
    property color secondaryColor: Appearance.colors.textSecondary
    property int listHeight: Tokens.panelShortcutsListHeight
    readonly property var rows: {
        const tr = t => qsTranslate("Bindings", t);
        const label = k => MenuShortcut.label(k, Appearance.shortcutStyle);
        return root.editing ? OwnShortcuts.rows(root.shortcuts, field.text, tr, label) : Bindings.rows(root.shortcuts, field.text, tr, label);
    }
    readonly property alias query: field.text
    // The row whose Change… was pressed, and the place of the list: a change makes every row anew, so the keyboard goes back there.
    property var asked: null
    // The Change… button of that row takes the keyboard.
    signal buttonWanted(int index)

    onRowsChanged: if (root.asked !== null)
        Qt.callLater(root.returnToRow)

    function returnToRow(): void {
        const asked = root.asked;
        root.asked = null;
        if (asked === null || root.activeFocus)
            return;
        list.forceLayout();
        list.contentY = asked.y;
        const i = root.rows.findIndex(r => r.entry?.raw === asked.raw && r.entry?.description === asked.description);
        if (i >= 0)
            list.positionViewAtIndex(i, ListView.Contain);
        list.forceLayout();
        field.forceActiveFocus();
        root.buttonWanted(i);
    }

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
                visible: root.rows.length === 0 && !root.waiting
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

                KeyFocus {
                    id: listFocus
                    target: list
                }

                // The first row of a group carries its heading (ListView's sections do not read a field of a JavaScript array's
                // entries: no heading showed).
                delegate: Item {
                    id: row

                    required property var modelData
                    required property int index
                    // "—" says no key; the word is what a screen reader hears.
                    readonly property string shownKeys: row.modelData.keys.length > 0 ? row.modelData.keys.join("  ") : qsTr("No shortcut")
                    readonly property bool changeable: root.editing && row.modelData.entry !== null
                    readonly property bool headed: row.index === 0 || root.rows[row.index - 1]?.group !== row.modelData.group

                    width: list.width - bar.width
                    height: line.y + line.height
                    Accessible.role: Accessible.ListItem
                    Accessible.name: row.modelData.title + ", " + row.shownKeys

                    SectionHeader {
                        id: heading
                        objectName: "shortcutHeading"
                        visible: row.headed
                        y: row.index === 0 ? 0 : Tokens.spacingMd
                        width: parent.width
                        text: row.modelData.group
                    }

                    Item {
                        id: line
                        y: row.headed ? heading.y + heading.height : 0
                        width: parent.width
                        height: Math.max(row.changeable ? Tokens.controlButtonHeight + Tokens.spacingXs : Tokens.menuItemHeight, action.implicitHeight + Tokens.spacingXs)

                        Text {
                            id: action
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - keys.width - Tokens.spacingLg - (row.changeable ? changeButton.width + Tokens.spacingMd : 0)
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
                            anchors.rightMargin: row.changeable ? changeButton.width + Tokens.spacingMd : 0
                            textFormat: Text.PlainText
                            text: row.shownKeys
                            color: root.secondaryColor
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                            // One of the person's own.
                            font.weight: row.modelData.entry?.changed === true ? Font.DemiBold : Font.Normal
                            Accessible.ignored: true
                        }

                        Loader {
                            id: changeButton
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            active: row.changeable
                            sourceComponent: Button {
                                id: change
                                objectName: "changeShortcut"
                                text: qsTr("Change…")
                                Accessible.name: qsTr("Change the shortcut of %1").arg(row.modelData.title)
                                onClicked: {
                                    root.asked = {raw: row.modelData.entry.raw, description: row.modelData.entry.description, y: list.contentY};
                                    root.changeRequested(row.modelData.entry, row.modelData.title);
                                }
                                Connections {
                                    target: root
                                    function onButtonWanted(index: int): void {
                                        if (index === row.index)
                                            change.forceActiveFocus();
                                    }
                                }
                            }
                        }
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
