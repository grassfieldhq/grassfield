#pragma once

// Where the picture of a drag and drop stands from the pointer (DragIcon.cpp). Pure, no Hyprland: compositor/tests/DragIconTest.cpp.

namespace gf::dragicon {

    // The sum of the moves a client asked for its drag picture (wl_surface.offset, or wl_surface.attach's x and y): each one is
    // relative to the buffer before it (wayland.xml), so the picture stands at their sum from the pointer.
    class COffset {
      public:
        struct SPoint {
            double x = 0, y = 0;
        };

        // A commit: `moved` when it carried an offset, `by` that offset. Returns where the picture stands now.
        SPoint commit(bool moved, SPoint by) {
            if (moved) {
                m_at.x += by.x;
                m_at.y += by.y;
            }
            return m_at;
        }

      private:
        SPoint m_at;
    };

} // namespace gf::dragicon
