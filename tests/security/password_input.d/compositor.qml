// A small Wayland compositor with the text input protocol the session's compositor speaks (text-input-v3), for password_input.sh: it
// shows the client's window and gives it the keyboard. What the client sends is read in the client's own trace (WAYLAND_DEBUG).
import QtQuick
import QtQuick.Window
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell

// Qt declares XdgShell and TextInputManagerV3 through C++ templates that its own type files leave out.
// qmllint disable import unresolved-type
WaylandCompositor {
    id: compositor

    socketName: "gf-password-input"

    WaylandOutput {
        sizeFollowsWindow: true
        window: Window {
            width: 400
            height: 400
            visible: true

            Repeater {
                model: surfaces

                ShellSurfaceItem {
                    required property var toplevelSurface
                    shellSurface: toplevelSurface
                    Component.onCompleted: {
                        forceActiveFocus();
                        takeFocus();
                    }
                }
            }
        }
    }

    ListModel {
        id: surfaces
    }

    XdgShell {
        onToplevelCreated: (toplevel, xdgSurface) => surfaces.append({
                toplevelSurface: xdgSurface
            })
    }

    TextInputManagerV3 {}
}
