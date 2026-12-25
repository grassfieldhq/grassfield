pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import qs.lib
import qs.platform
import qs.services
import "../platform/WindowTiling.js" as WindowTiling

// The Layout Strip during a drag (docs/specs/tiling.md TL40): the plugin asks for it when a dragged window rests near the top of a
// display (Compositor.layoutStrip) and takes it away; the shell draws it under that display's menu bar (LayoutStrip.qml), tells the
// plugin where its miniatures are, and lights the zone the plugin says is under the pointer. The surface takes no input and no
// keyboard. Never over the lock; built for the drag and gone once it has faded.
Scope {
    id: root

    // The plugin's last word: {address, output, layout, zone, fit}, null while no strip is asked for. The rest stays on screen while it fades.
    property var strip: null
    readonly property bool open: root.strip !== null
    property var screen: null

    readonly property var fit: root.strip ? WindowTiling.bothFits(root.strip.fit, Compositor.fitOf(Compositor.toplevelByAddress(root.strip.address))) : WindowTiling.noFit()
    readonly property var layouts: root.screen ? Layouts.layoutsOn(root.screen.name).map(l => ({
        id: l.id,
        name: l.name,
        zones: l.zones,
        disabledZones: l.zones.map((z, i) => WindowTiling.zoneFits(root.fit, z) ? -1 : i).filter(i => i >= 0)
    })) : []

    readonly property bool locked: SessionState.locked
    onLockedChanged: {
        if (root.locked)
            root.strip = null;
    }

    function show(strip: var): void {
        if (SessionState.refuses("layout strip"))
            return;
        if (!strip.open) {
            // Released on a zone, the suggestions of its layout follow (TL28); the plugin has none after anything else.
            if (root.strip)
                Compositor.askSuggestion(root.strip.address);
            root.strip = null;
            return;
        }
        const screen = Screens.list.find(s => s.name === strip.output);
        if (!screen) {
            root.strip = null;
            return;
        }
        // The zones of the person's own layouts the window does not fit are in the plugin's reply only.
        if (!root.open && Layouts.own.length > 0)
            TilingLink.refresh();
        root.screen = screen;
        root.strip = strip;
        // Asked while the strip is open too: after a quick release, the notice of the placement comes before the strip's last event.
        Compositor.askSuggestion(strip.address);
    }

    Connections {
        target: Compositor

        function onLayoutStrip(strip: var): void {
            root.show(strip);
        }

        // The plugin went away during the drag.
        function onCanDragLayoutsChanged(): void {
            if (!Compositor.canDragLayouts)
                root.strip = null;
        }
    }

    // The window stays until the strip has faded.
    property bool built: false
    Binding {
        target: root
        property: "built"
        value: true
        when: root.open
        restoreMode: Binding.RestoreNone
    }

    // Its surface, null while no strip is in view.
    readonly property var window: loader.item

    LazyLoader {
        id: loader
        active: root.built

        // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: win

            readonly property bool open: root.open
            readonly property LayoutStrip strip: plate
            // 0 to 1: the strip's way down.
            property real progress: 0

            Component.onCompleted: win.turn()
            onOpenChanged: win.turn()

            function turn(): void {
                enter.stop();
                leave.stop();
                if (win.open)
                    enter.start();
                else
                    leave.start();
            }

            screen: root.screen
            anchors {
                top: true
                left: true
                right: true
            }
            implicitHeight: plate.restY + plate.height + Tokens.spacingXl
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "grassfield-layout-strip"
            // qmllint disable missing-type
            // Empty input region: the drag goes on under it.
            mask: Region {}
            BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && Appearance.blurShown(plate.opacity) ? blur : null
            // qmllint enable missing-type

            Region {
                id: blur
                item: plate
                radius: Tokens.radiusPanel
            }

            NumberAnimation {
                id: enter
                target: win
                property: "progress"
                to: 1
                duration: Appearance.duration(Tokens.motionNormal)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curveEnter
            }

            NumberAnimation {
                id: leave
                target: win
                property: "progress"
                to: 0
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curveExit
                onFinished: {
                    if (!win.open)
                        root.built = false;
                }
            }

            LayoutStrip {
                id: plate

                // Under the menu bar, never touching it: on its way it moves within the gap (Reduce Motion: a fade in place).
                readonly property real restY: Tokens.menubarHeight + Tokens.spacingSm

                x: Math.round((parent.width - width) / 2)
                y: plate.restY - (Appearance.reduceMotion ? 0 : Math.round((1 - win.progress) * Tokens.spacingSm))
                opacity: win.progress
                room: win.width - 2 * Tokens.spacingSm
                layouts: root.layouts
                activeId: root.screen ? Layouts.activeOn(root.screen.name, Layouts.desktopOf(root.screen.name)) : ""
                layoutId: root.strip ? root.strip.layout : ""
                zone: root.strip ? root.strip.zone : -1
            }

            // Where its miniatures rest, told to the plugin as soon as they are laid out: a zone is a target before the strip has
            // come all the way down.
            readonly property string published: root.open && root.screen && win.width > 0 && plate.shown.length > 0
                ? [root.screen.name, root.screen.x + plate.x, root.screen.y + plate.restY, plate.width, plate.shown.map(l => l.id).join(" ")].join("|") : ""
            onPublishedChanged: Qt.callLater(win.publish)

            function publish(): void {
                if (win.published === "")
                    return;
                const json = plate.payload(root.screen.name, root.screen.x + plate.x, root.screen.y + plate.restY);
                if (json !== "")
                    Compositor.publishLayoutStrip(json);
            }
        }
    }
}
