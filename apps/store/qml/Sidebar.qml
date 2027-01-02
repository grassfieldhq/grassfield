pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The Store's sidebar (spec SR1): edge to edge in Mist, the capsule over it, the search field under them, then Discover and the
// catalog's sections; the categories under their header; Updates and Installed under theirs, On This Computer (the selected row on the
// one sidebar row, SidebarRow, the headers SidebarHeader: docs/design-system.md section 12.9, ADR-0107). There is no account: Installed is a row like the others (the UI audit of 2026-12-09,
// 5.12: the user's picture and name at the bottom were another store's form).
FocusScope {
    id: root

    required property var win
    // The window looks key: the selected row takes the accent, else the inactive selection (SidebarRow; UI audit of 2026-12-12,
    // K1: it was a neutral of the Store's own).
    readonly property bool keyLook: Appearance.looksKey(root.Window.window, root.Window.active)
    // [{key, title, icon, group, count}]: group "" (no header), "categories" or "computer"; the items of a group follow each other.
    property var items: []
    property string selectedKey: ""
    readonly property alias search: search
    readonly property alias list: list

    signal picked(string key)
    signal queryEdited(string text)
    signal queryAccepted

    // As wide as its longest name asks (SidebarPanel.fittedWidth): the French names and a larger Text Size are not cut.
    width: panel.fittedWidth

    function groupTitle(group: string): string {
        return group === "categories" ? qsTr("Categories") : group === "computer" ? qsTr("On This Computer") : "";
    }

    function step(direction: int): void {
        let index = root.items.findIndex(i => i.key === root.selectedKey);
        index = Math.max(0, Math.min(root.items.length - 1, index + direction));
        if (root.items.length > 0)
            root.picked(root.items[index].key);
    }

    // Edge to edge in Mist, a step under the page (cahier des charges § 6.3, docs/design-system.md section 12.9: SidebarPanel).
    SidebarPanel {
        id: panel
        anchors.fill: parent
        baseWidth: Tokens.storeSidebarWidth
        labels: root.items.map(i => i.title)
        labelRoom: Tokens.windowSidebarPanelInset + Tokens.storeSidebarLabelX + Tokens.spacingSm + Tokens.storeSidebarInset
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
    // 29-pt slot of the sidebar. Return searches (and asks the AUR, SR7), Down moves to the list, Escape clears
    // the field and, once it is empty, leaves it for the list (SR6: the field lets that Escape through to its host here).
    Item {
        x: Tokens.windowSidebarPanelInset + Tokens.storeSidebarInset
        y: Tokens.storeSidebarSearchTop
        width: parent.width - x - Tokens.storeSidebarInset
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
        // Room for the focus ring outside the rows, on every side (the list clips).
        readonly property real ringRoom: PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
        x: Tokens.windowSidebarPanelInset + Tokens.storeSidebarInset - list.ringRoom
        y: Tokens.storeSidebarListTop - list.ringRoom
        width: parent.width - list.x - Tokens.storeSidebarInset + list.ringRoom
        height: parent.height - y - Tokens.spacingSm
        topMargin: list.ringRoom
        bottomMargin: list.ringRoom
        leftMargin: list.ringRoom
        rightMargin: list.ringRoom
        model: root.items
        spacing: 0
        clip: true
        interactive: contentHeight + topMargin + bottomMargin > height
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        activeFocusOnTab: true
        // The selected row holds the list's focus: a screen reader says it, and each one the arrows reach (R-8.2).
        currentIndex: root.items.findIndex(i => i.key === root.selectedKey)
        highlightFollowsCurrentItem: false
        // In a low window the list scrolls: the selected row stays in sight, whatever chose it, and when the items are read again.
        onCurrentIndexChanged: Qt.callLater(list.showCurrent)
        onModelChanged: Qt.callLater(list.showCurrent)
        onHeightChanged: Qt.callLater(list.showCurrent)
        function showCurrent(): void {
            if (list.currentIndex >= 0 && list.currentIndex < list.count)
                list.positionViewAtIndex(list.currentIndex, ListView.Contain);
        }
        Accessible.role: Accessible.List
        Accessible.name: qsTr("Sidebar")

        // The ring is for the keyboard (CLAUDE.md §4): it shows with the first key that moves the selection and goes with the focus.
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

            // The first row of a group has the group's header over it.
            readonly property string header: row.index === 0 || (root.items[row.index - 1] || {}).group !== row.modelData.group
                                             ? root.groupTitle(row.modelData.group || "") : ""

            width: ListView.view.width - 2 * list.ringRoom
            height: Tokens.storeSidebarRowHeight + (row.header !== "" ? Tokens.storeSidebarHeaderHeight : 0)
            Accessible.role: Accessible.ListItem
            Accessible.name: row.count > 0 ? qsTr("%1, %2").arg(row.modelData.title).arg(row.count) : row.modelData.title
            Accessible.selectable: true
            Accessible.selected: row.selected
            Accessible.onPressAction: root.picked(row.modelData.key)

            SidebarHeader {
                objectName: "storeSidebarHeader"
                visible: row.header !== ""
                width: parent.width
                height: Tokens.storeSidebarHeaderHeight
                text: row.header
            }

            // The one sidebar row (SidebarRow): the accent while the window is key, the inactive selection while it is not, the
            // hover ink under the pointer, the keyboard's focus ring outside the row.
            SidebarRow {
                id: plate
                objectName: "storeSidebarRow"
                anchors.bottom: parent.bottom
                width: parent.width
                height: Tokens.storeSidebarRowHeight
                selected: row.selected
                hovered: hover.hovered
                keyLook: root.keyLook
                keyboardFocus: row.selected && list.activeFocus && list.keyboardRing

                HoverHandler {
                    id: hover
                }

                TapHandler {
                    longPressThreshold: 0
                    onTapped: {
                        list.keyboardRing = false;
                        list.forceActiveFocus(Qt.MouseFocusReason);
                        root.picked(row.modelData.key);
                    }
                }
            }

            Icon {
                id: glyph
                x: Math.round(Tokens.storeSidebarIconCentre - Tokens.storeSidebarInset - width / 2)
                anchors.verticalCenter: plate.verticalCenter
                name: row.modelData.icon
                size: Tokens.storeSidebarIconSize
                // Monochrome in the window's secondary ink, the selection's text colour on the accent (docs/design-system.md
                // section 12.9).
                color: plate.symbolColor
            }

            ElidedText {
                x: Tokens.storeSidebarLabelX - Tokens.storeSidebarInset
                anchors.verticalCenter: plate.verticalCenter
                width: (count.visible ? count.x - Tokens.spacingSm : parent.width - Tokens.spacingSm) - x
                textFormat: Text.PlainText
                text: row.modelData.title
                color: plate.textColor
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.storeSidebarLabelSize
                // Regular when selected too, as Files and Settings (UI audit 2026-11-05, LOW): the pill marks it.
                font.weight: Tokens.typographyMenuWeight
                font.variableAxes: Appearance.axes(Tokens.storeSidebarLabelSize)
            }

            Text {
                id: count
                anchors.right: parent.right
                anchors.rightMargin: Tokens.spacingSm
                anchors.verticalCenter: plate.verticalCenter
                visible: row.count > 0
                textFormat: Text.PlainText
                text: row.count
                color: plate.secondaryColor
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.storeSidebarLabelSize
                font.variableAxes: Appearance.axes(Tokens.storeSidebarLabelSize)
                font.features: {"tnum": 1}
            }

        }
    }
}
