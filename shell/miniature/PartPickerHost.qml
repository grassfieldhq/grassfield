pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import qs.lib
import qs.platform
import qs.services

// The part picker's surface (docs/specs/window-tools.md WT16; PartPicker.qml), over the display that holds the window while a part of
// it is chosen, then gone. A full-attention surface: another one or the lock closes it (shell.qml, ExclusiveSurfaces).
Scope {
    id: root

    // The window a part is chosen of, null while none is.
    property var toplevel: null
    property string screenName: ""
    readonly property bool open: root.toplevel !== null
    readonly property var window: loader.item

    readonly property bool locked: SessionState.locked
    onLockedChanged: {
        if (root.locked)
            root.hide();
    }
    onOpenChanged: {
        if (root.open)
            FocusReturn.opened("miniature-part");
        else
            FocusReturn.closed("miniature-part", true);
    }

    function show(toplevel: var): void {
        if (SessionState.refuses("miniature") || SessionState.securityKeyboard || !toplevel)
            return;
        const top = Compositor.hyprlandToplevel(toplevel);
        const box = top ? root.boxOf(top.address) : null;
        // Not in view (another desktop, minimized): the whole of it can be shown, not a part drawn over it.
        if (!box)
            return;
        Popups.close();
        root.screenName = box.screenName;
        root.bounds = box.bounds;
        root.toplevel = toplevel;
    }

    function hide(): void {
        root.toplevel = null;
    }

    property var bounds: ({x: 0, y: 0, w: 0, h: 0})
    // The window's box on the display it shows on, {screenName, bounds}; null when it is not in view.
    function boxOf(address: string): var {
        for (const name of Screens.names) {
            const w = Compositor.windowsOn(name, 0).find(w => w.address === address);
            if (w)
                return {screenName: name, bounds: {x: w.x, y: w.y, w: w.w, h: w.h}};
        }
        return null;
    }

    Connections {
        target: Miniatures

        function onPartRequested(toplevel: var): void {
            root.show(toplevel);
        }
    }
    // Its window closed, or its display went away.
    Connections {
        target: Compositor.toplevels

        function onValuesChanged(): void {
            if (root.open && !Miniatures.stillThere(root.toplevel))
                root.hide();
        }
    }
    Connections {
        target: Screens

        function onListChanged(): void {
            if (Screens.names.indexOf(root.screenName) < 0)
                root.hide();
        }
    }

    KeyboardRelease {
        id: release
        shown: root.open
    }

    LazyLoader {
        id: loader
        active: release.mapped

        // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: win

            readonly property PartPicker picker: editor

            screen: Screens.list.find(s => s.name === root.screenName) ?? null
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            WlrLayershell.namespace: "grassfield-miniature-part"
            // qmllint disable missing-type
            mask: root.open ? null : passThrough
            BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && root.open ? blur : null
            // qmllint enable missing-type

            Region {
                id: passThrough
            }
            Region {
                id: blur
                item: editor.hintPlate
                radius: Tokens.radiusMenu
            }

            PartPicker {
                id: editor
                anchors.fill: parent
                visible: root.open
                bounds: root.bounds
                onChosen: part => {
                    const toplevel = root.toplevel;
                    root.hide();
                    Miniatures.show(toplevel, part);
                }
                onCancelled: root.hide()
            }
        }
    }
}
