import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Live check 1 of docs/testing/ui-audit-2026-12-12.md section 8 (finding C2), the shell side: a layer surface like the shell's
// prints the screen's ratio (ShellScreen and the Screen attached property), the ratio its window is drawn at and Hyprland's
// output scale, then quits. Run it on the nested output only (never on a real session):
//     WAYLAND_DISPLAY=$(cat .dev/nested.wayland) HYPRLAND_INSTANCE_SIGNATURE=$(cat .dev/nested.instance) qs -p tests/visual/probes/pixel-ratio-layer.qml
// ADR-0073 takes the window's ratio when it equals the output scale, and Compositor.outputScale otherwise. Not a test of its
// own: the owner reads the line.
ShellRoot {
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: layer

        WlrLayershell.namespace: "grassfield-probe"
        anchors.top: true
        implicitWidth: 160
        implicitHeight: 40
        color: "transparent"

        Item {
            id: inside
            anchors.fill: parent
        }

        Timer {
            interval: 800
            running: true
            onTriggered: {
                const mon = Hyprland.monitorFor(layer.screen);
                console.log("layer screen=" + layer.screen.name + " ShellScreen.devicePixelRatio=" + layer.screen.devicePixelRatio
                    + " Screen.devicePixelRatio=" + inside.Screen.devicePixelRatio
                    + " Window.devicePixelRatio=" + (inside.Window.window ? inside.Window.window.devicePixelRatio : -1)
                    + " Hyprland scale=" + (mon ? mon.scale : -1));
                Qt.quit();
            }
        }
    }
}
