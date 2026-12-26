pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui
import "Nav.js" as Nav

// View Options (files.md, "View Options"; FP-47, FP-86; cahier R-6.13.10): how the shown folder looks, in one popover under the view
// switcher: its order and groups, the icons' size or the list's columns, then "Use as Default" for the folders without
// options of their own and "Follow the Default" to drop this one's. It is not modal: it says what the shown tab and view have, and
// follows them. The window shows it, places it and gives the keyboard back (BrowserWindow.toggleViewOptions).
FocusScope {
    id: root

    // The shown BrowserTab.
    required property var tab
    required property var app
    // The view switcher, in this item's coordinates ({x, y, w, h}): the tail points at its middle and the panel grows from it (Sprout,
    // docs/design-system.md section 8; under Reduce Motion a short fade).
    property var source: null
    readonly property real tipX: root.source ? root.source.x + root.source.w / 2 : root.width / 2

    transform: SproutScale {
        id: sprout
        box: Qt.rect(0, 0, root.width, root.height)
        source: root.source
    }
    opacity: sprout.ink
    Component.onCompleted: sprout.play()

    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    signal closed

    width: Tokens.filesViewOptionsWidth
    // As tall as its rows, never taller than its room (a short window): they scroll then.
    property real room: Infinity
    height: Math.min(root.room, rows.height + 2 * Tokens.spacingMd)
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("View Options")

    Keys.onEscapePressed: root.closed()

    // Whether the folder has options of its own (F-3), read again when they change.
    property int changes: 0
    readonly property bool own: {
        void root.changes;
        return root.visible && root.tab !== null && Object.keys(root.app.folderView(root.tab.url)).length > 0;
    }

    Connections {
        target: root.app
        ignoreUnknownSignals: true
        function onFolderViewChanged(): void {
            root.changes++;
        }
    }

    // A menu's choices as a pop-up button's, by the number after their prefix ("sort:3").
    function choices(menu: var, prefix: string): var {
        return menu.submenu.filter(i => i.id !== undefined && i.id.startsWith(prefix)).map(i => ({id: i.id.slice(prefix.length), text: i.text}));
    }

    // The keyboard starts on the first control.
    function takeKeys(reason: int): void {
        sortBox.forceActiveFocus(reason);
    }

    // The rows' names, right-aligned beside their controls as the card's (CardRow.qml).
    component RowLabel: ElidedText {
        width: Tokens.filesInfoLabelMaxWidth
        horizontalAlignment: Text.AlignRight
        textFormat: Text.PlainText
        color: Appearance.colors.windowTextSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
    }

    Popover {
        objectName: "viewOptionsPopover"
        anchors.fill: parent
        paper: true
        tailEdge: "top"
        tailAt: root.tipX
    }

    // A press on the panel is the panel's, not the files' under it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = true
    }

    // The control that takes the keyboard comes into view.
    readonly property Item keyItem: root.Window.activeFocusItem
    onKeyItemChanged: {
        if (!root.activeFocus || root.keyItem === null || root.keyItem === root)
            return;
        const y = root.keyItem.mapToItem(rows, 0, 0).y + rows.y;
        const most = Math.max(0, flick.contentHeight - flick.height);
        flick.contentY = Math.max(0, Math.min(most, Math.max(y + root.keyItem.height + Tokens.spacingMd - flick.height, Math.min(y - Tokens.spacingMd, flick.contentY))));
    }

    Flickable {
        id: flick
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        contentHeight: rows.height + 2 * Tokens.spacingMd
        boundsBehavior: Flickable.StopAtBounds
        clip: flick.contentHeight > flick.height

        Column {
            id: rows
            x: Tokens.spacingMd
            y: Tokens.spacingMd
            width: flick.width - 2 * Tokens.spacingMd
            spacing: Tokens.spacingSm

            readonly property real controlX: Tokens.filesInfoLabelMaxWidth + Tokens.spacingSm
            readonly property real controlWidth: rows.width - rows.controlX

            // Which folder this is about, and whether it has options of its own.
            ElidedText {
                width: parent.width
                textFormat: Text.PlainText
                text: root.tab ? root.tab.title : ""
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyTitleWeight
            }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
                textFormat: Text.PlainText
                text: root.own ? qsTr("Has its own options.") : qsTr("Follows the default options.")
                color: Appearance.colors.windowTextSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }

            Row {
                spacing: Tokens.spacingSm
                RowLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Sort By")
                }
                ComboBox {
                    id: sortBox
                    objectName: "optionsSort"
                    focus: true
                    width: rows.controlWidth
                    accessibleName: qsTr("Sort By")
                    model: root.tab ? root.choices(root.tab.sortSubmenu(), "sort:") : []
                    value: root.tab ? String(root.tab.sortKey) : ""
                    onPicked: id => root.tab.sortBy(Number(id), false)
                }
            }
            CheckBox {
                objectName: "optionsDescending"
                x: rows.controlX
                width: Math.min(implicitWidth, rows.controlWidth)
                text: qsTr("Descending")
                accessibleName: text
                checked: root.tab !== null && root.tab.sortDescending
                onToggled: root.tab.setSortDescending(checked)
            }

            // The column view and the gallery show no groups.
            Row {
                visible: root.tab !== null && root.tab.groupsShown
                spacing: Tokens.spacingSm
                RowLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Group By")
                }
                ComboBox {
                    objectName: "optionsGroup"
                    width: rows.controlWidth
                    accessibleName: qsTr("Group By")
                    model: root.tab ? root.choices(root.tab.groupSubmenu(), "group:") : []
                    value: root.tab ? String(root.tab.groupBy) : ""
                    onPicked: id => root.tab.setGroupBy(Number(id))
                }
            }

            // The icons' size: a stop for each size.
            Row {
                visible: root.tab !== null && root.tab.iconsShown
                spacing: Tokens.spacingSm
                RowLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Icon Size")
                }
                Slider {
                    objectName: "optionsSize"
                    width: rows.controlWidth
                    anchors.verticalCenter: parent.verticalCenter
                    accessibleName: qsTr("Icon Size")
                    from: 0
                    to: Tokens.filesIconSizes.length - 1
                    stops: Tokens.filesIconSizes.length
                    value: root.tab ? Nav.iconStep(Tokens.filesIconSizes, root.tab.iconSize) : 0
                    onMoved: value => root.tab.setIconSize(Tokens.filesIconSizes[Math.round(value)])
                }
            }

            // The list's columns, in the order they are offered.
            Row {
                visible: root.tab !== null && root.tab.listShown
                spacing: Tokens.spacingSm
                RowLabel {
                    height: Tokens.controlButtonHeight
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("Columns")
                }
                Column {
                    spacing: Tokens.spacingXs
                    Repeater {
                        model: root.tab ? root.tab.listColumnChoices : []
                        CheckBox {
                            id: columnBox
                            required property var modelData
                            objectName: "optionsColumn-" + columnBox.modelData.id
                            width: Math.min(implicitWidth, rows.controlWidth)
                            text: columnBox.modelData.text
                            accessibleName: text
                            checked: root.tab !== null && root.tab.hasListColumn(columnBox.modelData.id)
                            onToggled: root.tab.toggleListColumn(columnBox.modelData.id)
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: root.hairline
                color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
            }

            // One under the other: "Follow the Default" is long in French.
            Column {
                width: parent.width
                spacing: Tokens.spacingSm
                Button {
                    objectName: "optionsDefault"
                    width: parent.width
                    text: qsTr("Use as Default")
                    enabled: root.tab !== null && root.tab.canBeDefault && !root.tab.isDefault
                    onClicked: root.tab.useAsDefault()
                }
                Button {
                    objectName: "optionsFollow"
                    width: parent.width
                    text: qsTr("Follow the Default")
                    enabled: root.own
                    onClicked: root.tab.followDefault()
                }
            }
        }
    }
}
