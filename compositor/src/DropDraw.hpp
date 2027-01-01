#pragma once

// The drop's drawing in Hyprland (ADR-0126): core/Drop.hpp gives the shape, src/DropProgram.cpp draws it, and this gives it the
// window's picture, what is behind and the frame's projection. Used by src/Sprout.cpp (a window that opens: through its transformer)
// and src/Minimize.cpp (one that is minimized, restored or closed: a snapshot, in a pass element). Compositor thread only.

#include "HyprCompat.hpp"
#include "WindowTransform.hpp"
#include "core/Drop.hpp"

#include <hyprland/src/desktop/DesktopTypes.hpp>
#include <hyprland/src/helpers/memory/Memory.hpp>
#include <hyprland/src/render/Framebuffer.hpp>

#include <GLES3/gl32.h>

#include <cstdint>
#include <string_view>

namespace gf::dropper {

    // What is behind a drop, small and softened: taken at its first frame, the same for all of them. Freed with the GL context current.
    class CBackdrop {
      public:
        CBackdrop() = default;
        ~CBackdrop();
        CBackdrop(const CBackdrop&)            = delete;
        CBackdrop& operator=(const CBackdrop&) = delete;
        CBackdrop(CBackdrop&&)                 = delete;
        CBackdrop& operator=(CBackdrop&&)      = delete;

        bool       taken = false; // asked for once, had or not
        GLuint     texture = 0;
        drop::Box  box;           // layout
    };

    // The drop can be drawn on `mon`: a GL renderer that took the program, and a display whose colours Hyprland does not convert.
    bool usableOn(const PHLMONITOR& mon);

    // How the shell asks for it (core/Drop.hpp Style): Low Power Mode and Reduce Transparency.
    drop::Style style();
    void        setStyle(drop::Style style);

    // Nothing is drawn as a drop any more until the plugin is loaded again (one line in the log).
    void disable(std::string_view why);

    // One drop, one frame.
    struct SDrop {
        drop::Shape              shape;
        drop::Box                window;  // its visible box at its place (layout, with the render offset)
        SP<Render::IFramebuffer> picture; // the window as Hyprland rendered it
        drop::Box                pictureBox; // what `picture` covers (layout)
        bool                     snapshot      = false; // `picture` is one of makeSnapshotFB (0.56: upside down)
        bool                     noScreenShare = false; // SEC-01: only the Mist while the display is captured
        drop::Box                path;          // what the backdrop is taken of
        SP<CBackdrop>            backdrop;
        bool                     bridge = false; // between two windows that are being joined (core/Join.hpp): Mist alone, without a shadow
    };

    // Draws into the buffer of a transformer (`in`: its input).
    transform::Output drawTransformed(const SDrop& drop, const transform::Input& in, bool& warnedNoBuffer, uint64_t address);

    // Queues the drop in the pass being built, on the monitor being rendered.
    void add(SDrop&& drop);

    // Unload: the GL objects go while the context can be made current, and no element of ours stays queued.
    void stop();

} // namespace gf::dropper
