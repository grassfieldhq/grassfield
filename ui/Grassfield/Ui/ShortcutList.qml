pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui

// The keyboard shortcuts of the session, to look up: a search field over the list by group (Applications, Windows, Desktops…),
// each action with its keys in the device's style. The one list of the shell's sheet (Super+/, the Grassfield menu) and of
// Settings > Keyboard (docs/specs/shortcuts.md). `shortcuts` comes from Bindings.fromBinds(). With `editing` (Settings, ADR-0097: then
// from OwnShortcuts.withChanges()) a shortcut that can be changed has a Change… button. With `appRows` (the shell's sheet, ADR-0079
// section 6) the shortcuts of the app in front have a list of their own beside the session's, under the same field. Each list lies in a well,
// as every list of a sheet: cut in mid-air, the row that goes on looked broken (VQ-078).
FocusScope {
    id: root

    // [{keys: "Super + Q", description}] (Bindings.fromBinds).
    property var shortcuts: []
    // The host is still asking for them: no message meanwhile.
    property bool waiting: false
    property bool editing: false
    // The app in front's own, from its menus: [{group, title, keys: ["Ctrl+N"]}], and its name; [] for one list.
    property var appRows: []
    property string appName: ""
    readonly property bool paired: root.appRows.length > 0
    readonly property var foundAppRows: Bindings.matching(root.appRows.map(r => ({group: r.group, title: r.title, keys: r.keys.map(k => MenuShortcut.label(k, Appearance.shortcutStyle))})), field.text)

    // Change… on the shortcut of a row (OwnShortcuts.rows `entry`), with the action's name as shown.
    signal changeRequested(var entry, string title)
    // The surface behind the list, for its texts and its well: a window's sheet (Settings), else the shell's material.
    property bool inWindow: false
    readonly property color secondaryColor: root.inWindow ? Appearance.windowSecondary : Appearance.colors.textSecondary
    property int listHeight: Tokens.panelShortcutsListHeight
    readonly property var rows: {
        const tr = t => qsTranslate("Bindings", t);
        const label = k => MenuShortcut.label(k, Appearance.shortcutStyle);
        return root.editing ? OwnShortcuts.rows(root.shortcuts, field.text, tr, label) : Bindings.rows(root.shortcuts, field.text, tr, label);
    }
    readonly property alias query: field.text
    // The list shows what `text` finds, all of it for "".
    function search(text: string): void {
        field.text = text;
    }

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
        own.list.forceLayout();
        own.list.contentY = asked.y;
        const i = root.rows.findIndex(r => r.entry?.raw === asked.raw && r.entry?.description === asked.description);
        if (i >= 0)
            own.list.positionViewAtIndex(i, ListView.Contain);
        own.list.forceLayout();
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
            // Both lists.
            function scroll(count: int): void {
                own.list.flickBy(count);
                (app.item as AppColumn)?.list.flickBy(count);
            }

            Keys.onDownPressed: scroll(1)
            Keys.onUpPressed: scroll(-1)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) {
                    scroll(event.key === Qt.Key_PageDown ? own.list.pageRows : -own.list.pageRows);
                    event.accepted = true;
                }
            }
        }

        Row {
            width: parent.width
            spacing: Tokens.spacingLg

            Loader {
                id: app
                active: root.paired
                visible: app.active
                width: (parent.width - parent.spacing) / 2
                sourceComponent: AppColumn {}
            }

            Column {
                width: root.paired ? (parent.width - parent.spacing) / 2 : parent.width
                spacing: Tokens.spacingSm

                Title {
                    visible: root.paired
                    text: qsTr("Grassfield")
                }

                Rows {
                    id: own
                    width: parent.width
                    rows: root.rows
                    listName: qsTr("Keyboard shortcuts")
                    changing: root.editing
                }
            }
        }
    }

    // The app in front: its name over its list.
    component AppColumn: Column {
        property alias list: appRows.list

        spacing: Tokens.spacingSm

        Title {
            text: root.appName
        }

        Rows {
            id: appRows
            objectName: "appShortcuts"
            width: parent.width
            rows: root.foundAppRows
            listName: root.appName
        }
    }

    // Whose shortcuts a list has.
    component Title: Text {
        width: parent?.width ?? 0
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        font.weight: Font.DemiBold
        Accessible.role: Accessible.Heading
        Accessible.name: text
    }

    // The rows of one list, by group.
    component Rows: Rectangle {
        id: well

        property alias list: list
        property var rows: []
        property string listName: ""
        // Change… on the rows that have one.
        property bool changing: false

        height: root.listHeight
        radius: root.inWindow ? Tokens.radiusGroup : Tokens.radiusControl
        color: root.inWindow ? Appearance.colors.groupFill : Appearance.dark ? Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity / 2) : Appearance.lightWellFill
        border.width: root.inWindow ? 0 : PixelGrid.hairline(PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
        border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)

        StateMessage {
            anchors.fill: parent
            visible: well.rows.length === 0 && !root.waiting
            scene: "search"
            color: root.secondaryColor
            text: root.shortcuts.length === 0 ? qsTr("The list of shortcuts could not be read.") : qsTr("No results for “%1”").arg(field.text)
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
            anchors.margins: Tokens.spacingXs
            visible: well.rows.length > 0
            clip: true
            model: well.rows
            boundsBehavior: Flickable.StopAtBounds
            activeFocusOnTab: true
            Accessible.role: Accessible.List
            Accessible.name: well.listName
            Keys.onDownPressed: flickBy(1)
            Keys.onUpPressed: flickBy(-1)

            KeyFocus {
                id: listFocus
                target: list
            }

            // The Change… of a row, which Tab goes to.
            FocusInView {
                view: list
            }

            // The first row of a group carries its heading (ListView's sections do not read a field of a JavaScript array's
            // entries: no heading showed).
            delegate: Item {
                id: row

                required property var modelData
                required property int index
                // "—" says no key; the word is what a screen reader hears.
                readonly property string shownKeys: row.modelData.keys.length > 0 ? row.modelData.keys.join("  ") : qsTr("No shortcut")
                readonly property bool changeable: well.changing && row.modelData.entry !== null
                readonly property bool headed: row.index === 0 || well.rows[row.index - 1]?.group !== row.modelData.group

                // The list places its rows at its own edge: the inset is inside them.
                width: list.width
                height: line.y + line.height
                Accessible.role: Accessible.ListItem
                Accessible.name: row.modelData.title + ", " + row.shownKeys

                SectionHeader {
                    id: heading
                    objectName: "shortcutHeading"
                    visible: row.headed
                    x: Tokens.spacingSm
                    y: row.index === 0 ? 0 : Tokens.spacingMd
                    width: line.width
                    text: row.modelData.group
                }

                Item {
                    id: line
                    x: Tokens.spacingSm
                    y: row.headed ? heading.y + heading.height : 0
                    width: parent.width - x - bar.width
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
                        // The action's line, so that both stand on one baseline.
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyBodyLineHeight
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
            anchors.right: list.right
            anchors.top: list.top
            height: list.height
        }

        FocusRing {
            shapeRadius: well.radius
            visible: listFocus.active
        }
    }
}
