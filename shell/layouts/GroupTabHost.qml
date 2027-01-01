pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "../platform/Minimized.js" as Minimized
import "../platform/WindowTiling.js" as WindowTiling

// The tab of the joined group in use (docs/specs/tiling.md TL44): drawn over the group of the active window, or under it when there is no
// room, on its display. It is away while the group moves or comes back from the Dock, under the Overview, over the lock and in full
// screen, and it never takes the keyboard: the Window menu has the same commands. A window of a group brought forward brings the others
// with it.
Scope {
    id: root

    readonly property string address: Minimized.normalizeAddress(Compositor.addressOf(Compositor.focusedToplevel))
    readonly property var group: Compositor.canJoin && root.address !== "" ? WindowTiling.joinedOf(TilingLink.joined, root.address) : null
    readonly property var box: WindowTiling.joinedBox(root.group)
    readonly property var screen: root.group ? Screens.list.find(s => s.name === root.group.output) ?? null : null
    // The Overview, the Apps panel or Search is open: they own the display.
    property bool covered: false
    // Its grip was pressed: away until the plugin says where the group is now.
    property bool moving: false
    readonly property bool shown: root.box !== null && root.screen !== null && !root.moving && !Compositor.joinReturning && !SessionState.locked && !root.covered && Compositor.focusedToplevel !== null && !Compositor.focusedToplevel.fullscreen

    // Joined windows come forward together, whichever of them is taken into use (unless "Bring tile groups forward together" is off).
    onAddressChanged: Qt.callLater(root.forward) // `group` follows the address, after this
    function forward(): void {
        if (root.group)
            Compositor.groupForward(root.address);
    }

    function save(): void {
        if (root.screen)
            Popups.openCentered("windowsetsave", {only: root.group.members.map(m => m.address)}, root.screen.name);
    }

    Connections {
        target: TilingLink

        function onPlacesRead(): void {
            root.moving = false;
        }
    }
    Connections {
        target: Compositor

        // Refused: the places are not read again.
        function onTilingNotice(notice: var): void {
            if (WindowTiling.refused(notice.reason))
                root.moving = false;
        }
    }

    // The place it had stays while it fades.
    property var place: ({x: 0, y: 0, side: "above"})
    property var on: null
    function settle(): void {
        if (!root.shown || !root.group) // `shown` may still say the group that has just gone
            return;
        root.on = root.screen;
        root.place = WindowTiling.tabPlace(root.box, {w: root.tabSize.width, h: root.tabSize.height}, root.group.area, Tokens.spacingXs);
    }
    onShownChanged: root.settle()
    onBoxChanged: root.settle()

    // The room its plate may take (GroupTab.mostWidth, written once it is built).
    property size tabSize: Qt.size(0, 0)
    onTabSizeChanged: root.settle()

    property bool built: false
    Binding {
        target: root
        property: "built"
        value: true
        when: root.shown
        restoreMode: Binding.RestoreNone
    }

    // Its surface, null while no group is in use.
    readonly property var window: loader.item

    LazyLoader {
        id: loader
        active: root.built

        // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: win

            property real progress: root.shown ? 1 : 0
            Behavior on progress {
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionFast)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curveEnter
                    onRunningChanged: {
                        if (!running && !root.shown)
                            Qt.callLater(root.leave);
                    }
                }
            }

            screen: root.on
            anchors {
                top: true
                left: true
            }
            // qmllint disable unqualified unresolved-type
            margins.left: root.place.x - (root.on ? root.on.x : 0) - plate.shadowRoom
            margins.top: root.place.y - (root.on ? root.on.y : 0) - plate.shadowRoom
            // qmllint enable unqualified unresolved-type
            implicitWidth: plate.mostWidth + 2 * plate.shadowRoom
            implicitHeight: plate.implicitHeight + 2 * plate.shadowRoom
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "grassfield-group-tab"
            // qmllint disable missing-type
            mask: Region {
                item: root.shown || root.moving ? plate : null
            }
            BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && Appearance.blurShown(plate.opacity) ? blur : null
            // qmllint enable missing-type

            Region {
                id: blur
                item: plate
                radius: Tokens.radiusMenu
            }

            Binding {
                target: root
                property: "tabSize"
                value: Qt.size(plate.mostWidth, plate.implicitHeight)
            }

            GroupTab {
                id: plate
                anchors.centerIn: parent
                opacity: win.progress
                count: root.group ? root.group.members.length : 2
                form: WindowTiling.joinedForm(root.group)
                canSave: WindowSets.canAdd
                onMoved: {
                    if (Compositor.groupMove(root.address))
                        root.moving = true;
                }
                onSaved: root.save()
                onMinimized: Compositor.minimize(Compositor.focusedToplevel)
                onFormed: form => Compositor.groupForm(root.address, form)
            }
        }
    }

    function leave(): void {
        if (!root.shown && !root.moving)
            root.built = false;
    }
}
