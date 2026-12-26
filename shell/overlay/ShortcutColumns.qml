pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui

// What the Shortcut Sheet shows (ADR-0079 section 6; docs/specs/menubar.md "Shortcut Sheet"): a search field over two lists side by
// side. `columns` is [{title, rows: [{group, text, keys}]}], the rows of a group together; typing keeps the rows whose name, keys or
// group hold every word. It only shows: choosing a row does nothing. Pure (no shell service), unit-tested in
// tests/unit/tst_shortcutsheet.qml.
FocusScope {
    id: root

    required property var columns
    property real listHeight: Tokens.panelShortcutSheetListHeight
    // The focus comes from the pointer's click that opened the sheet, not from a key (KeyFocus).
    property bool pointer: false

    readonly property list<string> words: root.folded(field.text).split(" ").filter(w => w !== "")
    // What is over the lists: they take the rest of the sheet's room.
    readonly property real headHeight: field.height + Tokens.spacingMd + Tokens.typographyBodyLineHeight + Tokens.spacingSm

    // Lower case, without the accents: "deplacer" finds "Déplacer".
    function folded(text: string): string {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }

    function found(rows: var): var {
        if (root.words.length === 0)
            return rows;
        return rows.filter(r => {
            const hay = root.folded(r.text + " " + r.keys + " " + r.group);
            return root.words.every(w => hay.includes(w));
        });
    }

    implicitHeight: body.implicitHeight

    Column {
        id: body
        width: parent.width
        spacing: Tokens.spacingMd

        SearchField {
            id: field
            objectName: "shortcutSearch"
            width: parent.width
            focus: true
            Keys.onDownPressed: (lists.children[0] as Well).enter()
        }

        Row {
            id: lists
            width: parent.width
            spacing: Tokens.spacingLg

            Repeater {
                model: root.columns

                Well {
                    required property var modelData
                    width: (lists.width - (root.columns.length - 1) * lists.spacing) / root.columns.length
                    title: modelData.title
                    rows: root.found(modelData.rows)
                }
            }
        }
    }

    component Well: Column {
        id: well

        property string title: ""
        property var rows: []

        function enter(): void {
            list.currentIndex = Math.max(0, list.currentIndex);
            list.forceActiveFocus();
        }

        SectionHeader {
            width: parent.width
            inset: Tokens.spacingSm
            text: well.title
        }

        Rectangle {
            width: parent.width
            height: root.listHeight
            radius: Tokens.radiusControl
            color: Appearance.dark ? Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity / 2) : Appearance.lightWellFill
            border.width: PixelGrid.hairline(PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
            border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)

            KeyFocus {
                id: listFocus
                target: list
                pointer: root.pointer
            }

            FocusRing {
                visible: listFocus.active
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 2 * Tokens.spacingLg
                visible: list.count === 0
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                text: qsTr("No shortcut found")
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }

            ListView {
                id: list
                objectName: "shortcutRows"
                anchors.fill: parent
                anchors.margins: Tokens.spacingXs
                clip: true
                activeFocusOnTab: list.count > 0
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: true
                highlightMoveDuration: 0
                currentIndex: 0
                model: well.rows
                ScrollBar.vertical: ScrollBar {}
                Accessible.role: Accessible.List
                Accessible.name: well.title

                section.property: "group"
                // A menu's title, nearer to its rows than to the ones above.
                section.delegate: Item {
                    id: group

                    required property string section

                    visible: group.section !== ""
                    width: ListView.view.width
                    height: group.visible ? Tokens.spacingSm + header.implicitHeight : 0

                    SectionHeader {
                        id: header
                        y: Tokens.spacingSm
                        width: parent.width
                        inset: Tokens.spacingSm
                        text: group.section
                    }
                }

                delegate: Item {
                    id: row

                    required property var modelData
                    readonly property bool current: ListView.isCurrentItem && list.activeFocus
                    readonly property real room: row.width - 2 * Tokens.spacingSm - Tokens.spacingLg

                    width: ListView.view.width
                    height: Math.max(Tokens.menuItemHeight, Math.max(name.implicitHeight, keys.implicitHeight) + 2 * Tokens.spacingXs)
                    Accessible.role: Accessible.ListItem
                    Accessible.name: row.modelData.text + ", " + row.modelData.keys
                    Accessible.selected: row.current

                    Rectangle {
                        anchors.fill: parent
                        // Concentric with the well around the list.
                        radius: Tokens.radiusControl - Tokens.spacingXs
                        color: Appearance.colors.selection
                        visible: row.current
                    }

                    ElidedText {
                        id: name
                        x: Tokens.spacingSm
                        anchors.verticalCenter: parent.verticalCenter
                        width: row.room - keys.width
                        text: row.modelData.text
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyBodyLineHeight
                        color: row.current ? Appearance.colors.selectionText : Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyMenuSize
                    }

                    Text {
                        id: keys
                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.spacingSm
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(Math.ceil(keysMetrics.advanceWidth), row.room / 2)
                        textFormat: Text.PlainText
                        text: row.modelData.keys
                        horizontalAlignment: Text.AlignRight
                        wrapMode: Text.Wrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyBodyLineHeight
                        color: row.current ? Appearance.colors.selectionText : Appearance.colors.textSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyMenuSize
                    }

                    TextMetrics {
                        id: keysMetrics
                        font: keys.font
                        text: row.modelData.keys
                    }
                }
            }
        }
    }
}
