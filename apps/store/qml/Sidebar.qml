pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The Store's sidebar (spec SR1): edge to edge in Mist, the capsule over it, the search field under them, then Discover, the
// catalog's sections, Categories, Updates and Installed (the glyph in the accent colour, the selected row on the row plate of
// docs/design-system.md section 6.1). There is no account: Installed is a row like the others (the UI audit of 2026-12-09,
// 5.12: the user's picture and name at the bottom were another store's form).
FocusScope {
    id: root

    required property var win
    // The selected row's fill: the measured neutral while the window is key, the inactive selection while it is not (ADR-0039
    // step 24, as Settings' sidebar in step 17).
    readonly property color selectionFill: Appearance.looksKey(root.Window.window, root.Window.active) ? Appearance.withAlpha(Appearance.colors.text, Tokens.storeSidebarSelectionOpacity)
                                                              : Appearance.withAlpha(Appearance.colors.hover, Appearance.inactiveSelectionOpacity)
    // [{key, title, icon}]
    property var items: []
    property string selectedKey: ""
    readonly property alias search: search
    readonly property alias list: list

    signal picked(string key)
    signal queryEdited(string text)
    signal queryAccepted

    width: Tokens.storeSidebarWidth

    function step(direction: int): void {
        let index = root.items.findIndex(i => i.key === root.selectedKey);
        index = Math.max(0, Math.min(root.items.length - 1, index + direction));
        if (root.items.length > 0)
            root.picked(root.items[index].key);
    }

    // Edge to edge in Mist, a step under the page (cahier des charges § 6.3, docs/design-system.md section 12.9: SidebarPanel).
    SidebarPanel {
        anchors.fill: parent
    }

    UnifiedToolbar {
        id: toolbar
        width: parent.width
        edges: "left"
        window: root.win
        showTitle: false
        canMinimize: root.win.backend.canMinimize
        doubleClickAction: root.win.backend.titlebarDoubleClick
    }

    // The shared search field (ADR-0039 step 24: the rimmed 28-pt capsule with a clear button, Settings' field), centred in the
    // 29-pt slot measured on macOS 27 Discover. Return searches (and asks the AUR, SR7), Down moves to the list, Escape clears
    // the field and, once it is empty, leaves it for the list (SR6: the field lets that Escape through to its host here).
    Item {
        x: Tokens.storeSidebarInset
        y: Tokens.storeSidebarSearchTop
        width: parent.width - 2 * Tokens.storeSidebarInset
        height: Tokens.storeSidebarSearchHeight
        Keys.onEscapePressed: event => {
            list.forceActiveFocus();
            event.accepted = true;
        }

        SearchField {
            id: search
            width: parent.width
            anchors.verticalCenter: parent.verticalCenter
            activeFocusOnTab: true
            persistentSelection: true
            maximumLength: Tokens.storeSearchMaxLength
            accessibleName: qsTr("Search apps")
            onTextEdited: root.queryEdited(text)
            onCleared: root.queryEdited("")
            Keys.onReturnPressed: event => {
                root.queryAccepted();
                event.accepted = true;
            }
            Keys.onEnterPressed: event => {
                root.queryAccepted();
                event.accepted = true;
            }
            Keys.onDownPressed: event => {
                list.keyboardRing = true;
                list.forceActiveFocus();
                event.accepted = true;
            }
        }
    }

    ListView {
        id: list
        x: Tokens.storeSidebarInset
        y: Tokens.storeSidebarListTop
        width: parent.width - 2 * Tokens.storeSidebarInset
        height: parent.height - y - Tokens.spacingSm
        model: root.items
        spacing: 0
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        activeFocusOnTab: true
        Accessible.role: Accessible.List
        Accessible.name: qsTr("Sidebar")

        // The ring is for the keyboard (macOS): it shows with the first key that moves the selection and goes with the focus.
        property bool keyboardRing: false
        onActiveFocusChanged: if (!activeFocus)
            keyboardRing = false

        Keys.onPressed: event => {
            keyboardRing = true;
            if (event.key === Qt.Key_Up) {
                root.step(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                root.step(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Home && root.items.length > 0) {
                root.picked(root.items[0].key);
                event.accepted = true;
            } else if (event.key === Qt.Key_End && root.items.length > 0) {
                root.picked(root.items[root.items.length - 1].key);
                event.accepted = true;
            }
        }

        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool selected: row.modelData.key === root.selectedKey

            // The number of apps with an update, on the Updates row (SR25: the Store's only count; no Dock badge, ST8).
            readonly property int count: row.modelData.count || 0

            width: ListView.view.width
            height: Tokens.storeSidebarRowHeight
            Accessible.role: Accessible.ListItem
            Accessible.name: row.count > 0 ? qsTr("%1, %2").arg(row.modelData.title).arg(row.count) : row.modelData.title
            Accessible.selectable: true
            Accessible.selected: row.selected
            Accessible.onPressAction: root.picked(row.modelData.key)

            Rectangle {
                anchors.fill: parent
                radius: Tokens.storeSidebarRowRadius
                // A window that is not key draws its selection lighter, as Settings' (ADR-0039 steps 17 and 24).
                color: row.selected ? root.selectionFill
                     : (hover.hovered ? Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity) : "transparent")
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: -Tokens.controlFocusOutline
                radius: Tokens.storeSidebarRowRadius + Tokens.controlFocusOutline
                visible: row.selected && list.activeFocus && list.keyboardRing
                color: "transparent"
                border.width: Tokens.controlFocusOutline
                border.color: Appearance.focusRingColor
            }

            Icon {
                id: glyph
                x: Math.round(Tokens.storeSidebarIconCentre - Tokens.storeSidebarInset - width / 2)
                anchors.verticalCenter: parent.verticalCenter
                name: row.modelData.icon
                size: Tokens.storeSidebarIconSize
                color: Appearance.colors.accentInk
            }

            Text {
                x: Tokens.storeSidebarLabelX - Tokens.storeSidebarInset
                anchors.verticalCenter: parent.verticalCenter
                width: (count.visible ? count.x - Tokens.spacingSm : parent.width - Tokens.spacingSm) - x
                textFormat: Text.PlainText
                text: row.modelData.title
                elide: Text.ElideRight
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.storeSidebarLabelSize
                // Regular when selected too, as Files and Settings (UI audit 2026-11-05, LOW): the pill marks it.
                font.weight: Tokens.typographyMenuWeight
                font.letterSpacing: Appearance.tracking(Tokens.storeSidebarLabelSize)
            }

            Text {
                id: count
                anchors.right: parent.right
                anchors.rightMargin: Tokens.spacingSm
                anchors.verticalCenter: parent.verticalCenter
                visible: row.count > 0
                textFormat: Text.PlainText
                text: row.count
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.storeSidebarLabelSize
                font.letterSpacing: Appearance.tracking(Tokens.storeSidebarLabelSize)
                font.features: {"tnum": 1}
            }

            HoverHandler {
                id: hover
            }

            TapHandler {
                onTapped: {
                    list.keyboardRing = false;
                    list.forceActiveFocus(Qt.MouseFocusReason);
                    root.picked(row.modelData.key);
                }
            }
        }
    }
}
