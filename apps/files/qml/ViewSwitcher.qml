pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The view switcher of a Files toolbar: the four views in one capsule, folded into one pop-up button while the toolbar has no
// room for it (the browser window's and the Open and Save panels', FilePanel.qml).
Item {
    id: root
    // The BrowserTab it switches (null: nothing to switch).
    required property var tab
    // The folded form: the current view's glyph and chevrons; it opens View As.
    property bool compact: false
    // The window's menu layer (View As of the folded form).
    required property var menuLayer
    // The views in toolbar order (Nav.viewModes), with their symbols (Grassfield Glyphs; the grid and the list are the Apps panel's)
    // and the switcher's names.
    readonly property var viewModes: [
        {mode: "icons", symbol: "grid", name: qsTr("as Icons")},
        {mode: "list", symbol: "list", name: qsTr("as List")},
        {mode: "columns", symbol: "columns", name: qsTr("as Columns")},
        {mode: "gallery", symbol: "gallery", name: qsTr("as Gallery")}
    ]
    // The unfolded switcher's width (the window decides when to fold by it).
    readonly property real fullWidth: root.viewModes.length * Tokens.toolbarGroupButtonWidth

    width: root.compact ? Tokens.filesViewPopupWidth : root.fullWidth
    height: Tokens.toolbarCapsule

    // The four views: one toolbar group of choices, the selected view its pill, a divider between two views that are not
    // selected (ToolbarGroup; docs/design-system.md section 12.9).
    ToolbarGroup {
        visible: !root.compact
        Accessible.role: Accessible.Grouping
        Accessible.name: qsTr("View")

        Repeater {
            model: root.viewModes

            ToolButton {
                id: segment
                required property var modelData
                capsule: true
                checkable: true
                radio: true
                checked: root.tab !== null && root.tab.viewMode === segment.modelData.mode
                iconName: segment.modelData.symbol
                accessibleName: segment.modelData.name
                onClicked: root.tab.setViewMode(segment.modelData.mode)
            }
        }
    }

    // The switcher folded into one pop-up button while the search field is open or the title has no room
    // (Finder-Search): the current view's glyph and up and down chevrons; it opens View As.
    RimmedCapsule {
        visible: root.compact
        width: Tokens.filesViewPopupWidth
        height: Tokens.toolbarCapsule
        fillOpacity: Tokens.toolbarCapsuleFillOpacity

        ToolButton {
            id: viewPopup
            anchors.fill: parent
            capsule: true
            buttonSize: Tokens.toolbarCapsule
            plateInset: Tokens.toolbarButtonInset
            enabled: root.tab !== null
            accessibleName: qsTr("View")
            onClicked: {
                const p = viewPopup.mapToItem(null, 0, viewPopup.height + Tokens.spacingXs);
                root.menuLayer.open(root.tab.viewSubmenu().submenu, p.x, p.y, id => root.tab.runAction(id, root.tab.activeFolder), root.tab.view, false);
            }

            Item {
                width: viewPopup.width
                height: viewPopup.height

                Icon {
                    followsText: false
                    x: Tokens.filesViewPopupInset
                    anchors.verticalCenter: parent.verticalCenter
                    size: Tokens.filesToolbarIconSize
                    name: (root.viewModes.find(v => root.tab !== null && v.mode === root.tab.viewMode) ?? root.viewModes[0]).symbol
                    color: viewPopup.glyphColor
                }

                // One drawing for "up or down" (chevron-up-down), not two turned chevrons (UI audit of 2026-12-12, T2).
                Icon {
                    followsText: false
                    x: Tokens.filesViewPopupInset + Tokens.filesToolbarIconSize + Tokens.filesViewPopupChevronGap
                    anchors.verticalCenter: parent.verticalCenter
                    name: "chevron-up-down"
                    size: Tokens.filesViewPopupChevronSize
                    color: viewPopup.glyphColor
                }
            }
        }
    }
}
