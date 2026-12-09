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
    // The views in toolbar order (Nav.viewModes), with the switcher's names.
    readonly property var viewModes: [
        {mode: "icons", name: qsTr("as Icons")},
        {mode: "list", name: qsTr("as List")},
        {mode: "columns", name: qsTr("as Columns")},
        {mode: "gallery", name: qsTr("as Gallery")}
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
                accessibleName: segment.modelData.name
                onClicked: root.tab.setViewMode(segment.modelData.mode)

                ViewGlyph {
                    anchors.centerIn: parent
                    kind: segment.modelData.mode
                }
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

                // In the slot of the icon glyph (15 wide); the wider glyphs keep its centre.
                ViewGlyph {
                    x: Tokens.filesViewPopupInset
                    anchors.verticalCenter: parent.verticalCenter
                    size: 2 * Tokens.filesViewIconsSquare + Tokens.filesViewIconsGap
                    kind: root.tab !== null ? root.tab.viewMode : "icons"
                    color: viewPopup.glyphColor
                }

                Repeater {
                    model: [-1, 1]

                    Icon {
                        required property int modelData
                        x: Tokens.filesViewPopupInset + 2 * Tokens.filesViewIconsSquare + Tokens.filesViewIconsGap + Tokens.filesViewPopupChevronGap
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: modelData * Tokens.filesViewPopupChevronOffset
                        name: "chevron-down"
                        rotation: modelData < 0 ? 180 : 0
                        size: Tokens.filesViewPopupChevronSize
                        color: viewPopup.glyphColor
                    }
                }
            }
        }
    }
}
