pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui

// Keeps the windows on the desktops as a set of Mise en place, or renames a set (payload `id`): docs/specs/window-tools.md § 3 (WT21,
// WT22). The windows of the desktops shown are checked at first, or with the payload `only` (addresses: a joined group, tiling.md TL44) those
// alone; what is kept of each is its app and its place.
Dialog {
    id: root

    readonly property string setId: Popups.data && Popups.data.id ? Popups.data.id : ""
    readonly property var only: Popups.data && Array.isArray(Popups.data.only) ? Popups.data.only : null
    readonly property bool renames: root.setId !== ""
    // The windows that can be kept, the front one first, and the ones the person changed ({key: checked}).
    readonly property var windows: root.renames ? [] : WindowSets.windowsNow().reverse()
    property var changed: ({})
    readonly property var kept: root.windows.filter(w => root.isKept(w)).reverse()
    readonly property bool canSave: field.text.trim() !== "" && (root.renames || (root.kept.length > 0 && WindowSets.canAdd))

    function isKept(window: var): bool {
        return root.changed[window.key] ?? (root.only ? root.only.indexOf(window.key) >= 0 : window.shown);
    }

    function toggle(window: var): void {
        root.changed = Object.assign({}, root.changed, {[window.key]: !root.isKept(window)});
    }

    function commit(): void {
        if (!root.canSave)
            return;
        if (root.renames)
            WindowSets.rename(root.setId, field.text);
        else
            WindowSets.save(field.text, root.kept);
        Popups.close();
    }

    title: root.renames ? qsTr("Rename Mise en Place") : qsTr("Save Mise en Place")
    message: root.renames ? "" : !WindowSets.canAdd ? qsTr("There is no room for another one: remove one first.") : root.windows.length > 0 ? qsTr("Keeps the apps and the places of their windows, never a title, a document or an address.") : qsTr("There is no window to keep. Open some, then come back.")
    sheet: true
    panelWidth: Tokens.windowSetWidth

    onRejected: Popups.close()
    Component.onCompleted: {
        if (!root.renames)
            WindowSets.refresh();
        const set = WindowSets.sets.find(s => s.id === root.setId);
        field.text = set ? set.name : WindowSets.suggestedName();
        field.selectAll();
        field.forceActiveFocus();
    }

    content: [
        TextField {
            id: field
            objectName: "windowSetName"
            width: parent.width
            accessibleName: qsTr("Name")
            maximumLength: Tokens.overviewDesktopNameMax
            Keys.onReturnPressed: root.commit()
            Keys.onEnterPressed: root.commit()
        },
        ListWell {
            id: well
            visible: root.windows.length > 0
            width: parent.width
            rows: Math.min(Tokens.windowSetRows, root.windows.length)
            accessibleName: qsTr("Windows to keep")
            model: ScriptModel {
                values: root.windows
                objectProp: "key"
            }
            list.Keys.onUpPressed: list.decrementCurrentIndex()
            list.Keys.onDownPressed: list.incrementCurrentIndex()
            list.Keys.onReturnPressed: root.commit()
            list.Keys.onSpacePressed: {
                if (list.currentIndex >= 0 && list.currentIndex < root.windows.length)
                    root.toggle(root.windows[list.currentIndex]);
            }

            delegate: Item {
                id: row

                required property var modelData
                required property int index
                readonly property bool lit: ListView.isCurrentItem && well.list.activeFocus

                objectName: "windowRow"
                width: ListView.view.width
                height: Tokens.menuItemHeight
                Accessible.role: Accessible.CheckBox
                Accessible.name: row.modelData.name
                Accessible.description: row.modelData.where
                Accessible.checkable: true
                Accessible.checked: check.checked
                Accessible.onPressAction: root.toggle(row.modelData)
                Accessible.onToggleAction: root.toggle(row.modelData)

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusControl - Tokens.spacingXs
                    color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialSelectionOpacity)
                    visible: row.lit
                }

                CheckBox {
                    id: check
                    anchors.verticalCenter: parent.verticalCenter
                    x: Tokens.spacingSm
                    focusPolicy: Qt.NoFocus
                    checked: root.isKept(row.modelData)
                    Accessible.ignored: true
                }

                TintedIcon {
                    id: icon
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: check.right
                    size: Tokens.panelForceQuitIconSize
                    source: {
                        const e = Apps.lookup(row.modelData.app);
                        return ThemeIcons.appIcon(e ? e.icon : row.modelData.app, "application-x-executable");
                    }
                    asynchronous: true
                }

                ElidedText {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: icon.right
                    anchors.leftMargin: Tokens.spacingSm
                    anchors.right: where.left
                    anchors.rightMargin: Tokens.spacingSm
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyMenuSize
                }

                ElidedText {
                    id: where
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.spacingSm
                    width: Math.min(implicitWidth, row.width / 2)
                    text: row.modelData.where
                    textFormat: Text.PlainText
                    color: Appearance.colors.textSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        well.list.currentIndex = row.index;
                        root.toggle(row.modelData);
                    }
                }
            }
        }
    ]

    buttons: [
        Button {
            text: qsTr("Cancel")
            onClicked: Popups.close()
        },
        Button {
            text: root.renames ? qsTr("Rename") : qsTr("Save")
            primary: true
            enabled: root.canSave
            onClicked: root.commit()
        }
    ]
}
