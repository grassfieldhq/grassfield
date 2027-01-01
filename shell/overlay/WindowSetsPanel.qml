pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import Grassfield.Ui

// Mise en place (docs/specs/window-tools.md § 3, WT22): the person's sets. Return or a double click opens one, F2 renames it, Delete asks
// before it goes; Save Windows… makes a new one from what is on the desktops.
Dialog {
    id: root

    readonly property var sets: WindowSets.sets
    readonly property var current: well.list.currentIndex >= 0 && well.list.currentIndex < root.sets.length ? root.sets[well.list.currentIndex] : null

    title: qsTr("Mise en Place")
    message: root.sets.length > 0 ? qsTr("Opens a set of apps, each window at its place.") : qsTr("A set of apps, each window at its place. Arrange your windows, then save them.")
    sheet: true
    panelWidth: Tokens.windowSetWidth

    function openCurrent(): void {
        if (!root.current)
            return;
        const id = root.current.id;
        Popups.close();
        WindowSets.open(id);
    }

    function save(): void {
        Popups.openCentered("windowsetsave", {}, Popups.screenName);
    }

    function rename(): void {
        if (root.current)
            Popups.openCentered("windowsetsave", {id: root.current.id}, Popups.screenName);
    }

    function remove(): void {
        if (root.current)
            Popups.confirm(qsTr("Remove “%1”?").arg(root.current.name), qsTr("Its windows are not closed."), qsTranslate("WindowSetsPanel", "Remove"), "removewindowset", {id: root.current.id}, true, Popups.screenName);
    }

    onRejected: Popups.close()
    Component.onCompleted: {
        if (root.sets.length > 0)
            well.list.forceActiveFocus();
        else
            saveButton.forceActiveFocus();
    }

    content: [
        ListWell {
            id: well
            visible: root.sets.length > 0
            width: parent.width
            rows: Math.min(Tokens.windowSetRows, root.sets.length)
            rowHeight: Tokens.windowSetRowHeight
            accessibleName: root.title
            model: root.sets
            list.currentIndex: 0
            list.Keys.onUpPressed: list.decrementCurrentIndex()
            list.Keys.onDownPressed: list.incrementCurrentIndex()
            list.Keys.onReturnPressed: root.openCurrent()
            list.Keys.onEnterPressed: root.openCurrent()
            list.Keys.onDeletePressed: root.remove()
            list.Keys.onPressed: event => {
                if (event.key !== Qt.Key_F2)
                    return;
                event.accepted = true;
                root.rename();
            }

            delegate: Item {
                id: row

                required property var modelData
                required property int index
                readonly property bool current: ListView.isCurrentItem
                readonly property string apps: WindowSets.appsOf(row.modelData)

                objectName: "windowSetRow"
                width: ListView.view.width
                height: Tokens.windowSetRowHeight
                Accessible.role: Accessible.ListItem
                Accessible.name: row.modelData.name
                Accessible.description: row.apps
                Accessible.selected: row.current
                Accessible.focused: row.current && ListView.view.activeFocus

                // Concentric with the well (its corner less the list's margin; ADR-0039 step 13, G5).
                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusControl - Tokens.spacingXs
                    color: Appearance.colors.selection
                    visible: row.current
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Tokens.spacingSm
                    width: parent.width - 2 * Tokens.spacingSm

                    ElidedText {
                        width: parent.width
                        text: row.modelData.name
                        textFormat: Text.PlainText
                        color: row.current ? Appearance.colors.selectionText : Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                        font.weight: Tokens.typographyTitleWeight
                    }

                    ElidedText {
                        width: parent.width
                        text: row.apps
                        textFormat: Text.PlainText
                        color: row.current ? Appearance.colors.selectionText : Appearance.colors.textSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        well.list.currentIndex = row.index;
                        well.list.forceActiveFocus();
                    }
                    onDoubleClicked: root.openCurrent()
                }
            }
        },
        Row {
            spacing: Tokens.controlAlertButtonGap

            Button {
                id: saveButton
                text: qsTr("Save Windows…")
                enabled: WindowSets.canAdd
                onClicked: root.save()
            }
            Button {
                text: qsTr("Rename…")
                visible: root.sets.length > 0
                enabled: root.current !== null
                onClicked: root.rename()
            }
            Button {
                text: qsTr("Remove…")
                visible: root.sets.length > 0
                enabled: root.current !== null
                onClicked: root.remove()
            }
        }
    ]

    buttons: [
        Button {
            text: qsTr("Cancel")
            onClicked: Popups.close()
        },
        Button {
            text: qsTr("Open")
            primary: true
            visible: root.sets.length > 0
            enabled: root.current !== null
            onClicked: root.openCurrent()
        }
    ]
}
