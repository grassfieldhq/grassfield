pragma ComponentBehavior: Bound
import qs.platform
import qs.overview
import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui

// The Layout Editor's two surfaces on the display being edited (docs/specs/tiling.md TL37; docs/design-system.md section 12.24):
// - the ground: the display's wallpaper over the windows, so they leave without being moved; under the menu bar and the Dock (a
//   layer rule keeps it lowest on their layer), or over everything while a full-screen window hides them;
// - the editor: over the work area, the compositor's own (the surface takes no exclusive zone and respects the others), so each
//   zone lies where the plugin places a window.
// The editor holds the keyboard while it is open and gives it back as every full-attention surface does (KeyboardRelease).
Scope {
    id: root

    // LayoutEditorHost: open, screen, screenName, templates, begin(editor), save(layouts), close().
    required property var controller
    readonly property LayoutEditor editor: editorItem
    readonly property bool shown: root.controller.open

    // Both surfaces have left: the loader may go.
    signal gone

    // The display's own, kept while it leaves.
    property var screen: null
    readonly property string screenName: root.screen ? root.screen.name : ""

    // 0 to 1: the ground's fade, the editor's with it.
    property real progress: 0
    Behavior on progress {
        NumberAnimation {
            duration: Appearance.duration(Tokens.motionNormal)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }
    onProgressChanged: root.leave()

    function leave(): void {
        if (!root.shown && root.progress === 0 && !release.mapped)
            Qt.callLater(root.gone);
    }

    function enter(): void {
        root.screen = root.controller.screen;
        root.controller.begin(editorItem);
        root.progress = 1;
    }

    // Built open: the change to open while it is being built is that same opening, not a second one.
    property bool ready: false
    onShownChanged: {
        if (!root.ready)
            return;
        if (root.shown)
            root.enter();
        else
            root.progress = 0;
    }
    Component.onCompleted: {
        root.ready = true;
        if (root.shown)
            root.enter();
    }

    KeyboardRelease {
        id: release
        shown: root.shown
        onMappedChanged: root.leave()
    }

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: ground

        readonly property bool fullscreenHere: Compositor.fullscreenOn(root.screenName, Compositor.topologyRevision)

        screen: root.screen
        visible: root.screen !== null && (root.shown || root.progress > 0)
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: ground.fullscreenHere ? WlrLayer.Overlay : WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-layouts-ground"

        Item {
            anchors.fill: parent
            opacity: root.progress

            // Under the picture while it loads, or alone when the display never showed one.
            Rectangle {
                anchors.fill: parent
                color: Appearance.colors.windowBackground
            }

            MiniDesktop {
                anchors.fill: parent
                wallpaper: WallpaperState.lockBackdrop(root.screenName)
            }
        }

        // The windows under it take nothing meanwhile.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }
    }

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        screen: root.screen
        visible: root.screen !== null && (release.mapped || root.progress > 0)
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        // The work area: it reserves nothing and keeps off what the menu bar and the Dock reserve.
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 0
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-layouts"
        // qmllint disable missing-type
        // Every click lands here while it is open; none once it leaves.
        mask: root.shown ? null : passThrough
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && Appearance.blurShown(root.progress) ? blur : null
        // qmllint enable missing-type

        Region {
            id: passThrough
        }

        Region {
            id: blur
            item: editorItem.panelSurface
            radius: Tokens.radiusPanel
            regions: zoneRegions.instances

            Region {
                item: editorItem.menuSurface
                radius: Tokens.radiusMenu
            }

            // As numbers: a Region that follows an item does not hear it grow (VQ-063). The editor fills the window.
            Region {
                x: Math.round(editorItem.questionBox.x)
                y: Math.round(editorItem.questionBox.y)
                width: Math.round(editorItem.questionBox.width)
                height: Math.round(editorItem.questionBox.height)
                radius: Tokens.radiusAlert
            }
        }

        Variants {
            id: zoneRegions
            model: editorItem.plates

            Region {
                required property var modelData

                item: modelData
                radius: editorItem.zoneRadius
            }
        }

        LayoutEditor {
            id: editorItem

            anchors.fill: parent
            focus: true
            opacity: root.progress
            templates: root.controller.templates
            margin: Settings.windowsTilingMargins ? Tokens.tilingMargin : 0
            displayScale: Compositor.outputScale(root.screenName)
            onSaved: layouts => root.controller.save(layouts)
            onCancelled: root.controller.close()
        }
    }
}
