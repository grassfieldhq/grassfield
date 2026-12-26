pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Keyboard.js" as Keyboard

// Input Sources > +: choose an xkb layout or variant (Keyboard.parseLayouts of base.lst, by name); the field filters them. Add (or
// Return, or a double-click) hands the choice back (`chosen`); the ones already in use are left out.
// The input methods Omarchy has for Japanese, Chinese and Korean come first (`methods`): a keyboard layout named "Japanese" writes no
// kanji, and their row says what they are for.
Sheet {
    id: root

    property var layouts: ({names: {}, all: []})
    property var used: []
    // [{method: "mozc", name, english, also}] (InputSourcesSheet.offered).
    property var methods: []
    property int chosen: -1
    readonly property string filter: root.fieldText.trim().toLowerCase()
    // The best answers first: Return takes the first one (Keyboard.searchLayouts).
    readonly property var matches: Keyboard.searchLayouts(root.methods.concat(root.layouts.all.filter(l => !root.used.some(u => u.layout === l.layout && u.variant === l.variant))), root.filter)

    signal picked(var source)

    title: qsTr("Add an Input Source")
    message: root.methods.length > 0 ? qsTr("Choose a keyboard layout, or an input method to write Japanese, Chinese or Korean.") : qsTr("Choose a keyboard layout.")
    confirmText: qsTr("Add")
    withField: true
    placeholder: qsTr("Search")

    function openWith(layouts: var, used: var, methods: var): void {
        root.layouts = layouts;
        root.methods = methods ?? [];
        root.used = used;
        root.chosen = -1;
        root.setField("");
        root.open();
    }

    // Typing chooses the best answer at once, so Return adds what is highlighted.
    onFilterChanged: root.chosen = root.filter !== "" && root.matches.length > 0 ? 0 : -1

    // The arrows move the choice while the field keeps the keyboard.
    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Up && event.key !== Qt.Key_Down)
            return;
        const next = Math.max(0, Math.min(root.matches.length - 1, root.chosen < 0 ? 0 : root.chosen + (event.key === Qt.Key_Down ? 1 : -1)));
        if (root.matches.length > 0)
            root.chosen = next;
        event.accepted = true;
    }

    confirmHandler: text => {
        const l = root.chosen >= 0 ? root.matches[root.chosen] : (root.matches.length === 1 ? root.matches[0] : null);
        if (!l)
            return qsTr("Choose a keyboard layout.");
        // Closed first: an input method opens Omarchy's sheet, which keeps the keyboard only if nothing closes after it.
        root.close();
        root.picked(l.method !== undefined ? {method: l.method} : {layout: l.layout, variant: l.variant});
        return false;
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        Column {
            spacing: Tokens.spacingMd

            Rectangle {
                width: parent.width
                height: Tokens.settingsPickerListHeight
                radius: Tokens.radiusGroup
                color: Appearance.colors.groupFill
                clip: true

                ListView {
                    id: list
                    anchors.fill: parent
                    anchors.margins: Tokens.spacingXs
                    model: root.matches
                    boundsBehavior: Flickable.StopAtBounds
                    Accessible.role: Accessible.List
                    Accessible.name: qsTr("Keyboard layouts")

                    // The choice stays in view (the arrows move it while the field keeps the keyboard).
                    Connections {
                        target: root
                        function onChosenChanged(): void {
                            if (root.chosen >= 0)
                                list.positionViewAtIndex(root.chosen, ListView.Contain);
                        }
                    }

                    delegate: Item {
                        id: entry
                        required property var modelData
                        required property int index
                        readonly property bool isChosen: entry.index === root.chosen
                        width: ListView.view.width
                        height: Tokens.settingsRowHeight
                        Accessible.role: Accessible.ListItem
                        Accessible.name: entry.modelData.method !== undefined ? entry.modelData.name + ", " + kind.text : entry.modelData.name
                        Accessible.selected: entry.isChosen
                        // The keyboard stays in the search field: a screen reader says the row the arrows reach from this (R-8.2).
                        Accessible.focused: entry.isChosen

                        // The one row rule (SidebarRow, docs/design-system.md section 12.9; UI audit of 2026-12-12, K1): the
                        // accent while the window is key, the inactive selection while it is not.
                        SidebarRow {
                            id: plate
                            anchors.fill: parent
                            selected: entry.isChosen
                        }

                        Text {
                            id: kind
                            visible: entry.modelData.method !== undefined
                            anchors.right: parent.right
                            anchors.rightMargin: Tokens.settingsRowInset
                            anchors.verticalCenter: parent.verticalCenter
                            textFormat: Text.PlainText
                            text: qsTr("Input method")
                            color: plate.selected ? plate.textColor : Appearance.windowSecondary
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                        }

                        ElidedText {
                            textFormat: Text.PlainText
                            x: Tokens.settingsRowInset
                            width: parent.width - 2 * Tokens.settingsRowInset - (kind.visible ? kind.width + Tokens.spacingMd : 0)
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.modelData.name
                            color: plate.textColor
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.chosen = entry.index
                            onDoubleClicked: {
                                root.chosen = entry.index;
                                root.confirm();
                            }
                        }
                    }

                    // The shared StateMessage (UI audit of 2026-12-12, K8).
                    StateMessage {
                        anchors.fill: parent
                        visible: list.count === 0
                        text: qsTr("No layouts")
                    }
                }
            }
        }
    }
}
