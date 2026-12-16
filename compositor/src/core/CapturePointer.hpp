#pragma once

// The capture toolbar's window pick shows the camera pointer (docs/specs/capture-suite.md C2b). Plain C++ with no Hyprland
// includes, so it is unit-testable (compositor/tests/CapturePointerTest.cpp); the glue is src/CapturePointer.cpp.
//
// Why the plugin: a Wayland client asks for its pointer from a fixed list of shapes (wp_cursor_shape_v1, or Qt's own
// list), and none is a camera. The compositor draws any shape of its theme by name: Hyprland's shape override
// (Pointer::Cursor::overrideController) names "grassfield-camera" of Grassfield's cursor theme (branding/cursors), drawn
// in the person's pointer colours and size. A theme without it (a custom-colour theme built before) gives Hyprland's
// default arrow.
//
// The shell arms it (hl.plugin.grassfield.capture_pointer(true)) while the pointer is over a display in the window pick and
// disarms it otherwise. The camera shows only while it is armed AND a toolbar surface (layer namespace
// "grassfield-capture") is mapped: the close of that surface disarms it, so a shell that quits or crashes with the camera
// armed never leaves it on.

#include <cstdint>
#include <string_view>

namespace gf::capturepointer {

    inline constexpr std::string_view kShape     = "grassfield-camera";  // the theme's shape (branding/cursors/cursors.tsv)
    inline constexpr std::string_view kNamespace = "grassfield-capture"; // the toolbar's layer (shell/capture/CaptureToolbar.qml)

    enum class Change : uint8_t {
        None, // the pointer stays as it is
        Show, // set the override to kShape
        Hide, // unset the override: the client's or Hyprland's own pointer comes back
    };

    // The change from `shown` (the override is set now) for the shell's wish `armed` and whether a toolbar surface is mapped.
    Change next(bool shown, bool armed, bool toolbarMapped);

} // namespace gf::capturepointer
