#pragma once

// Whether a drag still has to say where it is over the surface it entered (DragEnter.cpp). Pure, no Hyprland: compositor/tests/DragEnterTest.cpp.

namespace gf::dragenter {

    class COwed {
      public:
        // The drag entered a surface. True when its position has to be sent from the event loop. `touch`: a finger holds it, and the pointer's
        // position, which is all there is to send, is another one.
        bool onEnter(bool dragging, bool touch) {
            m_owed = dragging && !touch;
            return m_owed;
        }

        // From the event loop, or right before the button comes up. True once per enter, and only while the drag still runs.
        bool take(bool dragging) {
            const bool send = m_owed && dragging;
            m_owed          = false;
            return send;
        }

        void clear() {
            m_owed = false;
        }

      private:
        bool m_owed = false;
    };

} // namespace gf::dragenter
