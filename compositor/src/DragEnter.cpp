#include "DragEnter.hpp"

#include "DeferredFocus.hpp"
#include "Plugin.hpp"
#include "core/DragEnter.hpp"

#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/protocols/core/DataDevice.hpp>

namespace gf::dragEnter {

    namespace {
        struct SState {
            CHyprSignalListener   focus;
            deferredFocus::CLater later; // its callback is code of this library: cancelled in stop()
            dragenter::COwed      owed;
        };

        // Constructed on first use inside a guarded call (R13).
        SState& st() {
            static SState s;
            return s;
        }

        bool dragging() {
            return PROTO::data && PROTO::data->dndActive();
        }

        void send() {
            if (g_pInputManager && st().owed.take(dragging()))
                g_pInputManager->simulateMouseMovement();
        }

        // Hyprland's own listener says the enter in the same emission, before or after this one: the motion waits for the event loop.
        void onFocus() {
            auto& s = st();
            if (g_pInputManager && s.owed.onEnter(dragging(), g_pInputManager->m_lastInputTouch))
                s.later.schedule([] { guarded("drag enter position", [] { send(); }); });
        }
    } // namespace

    bool start() {
        if (!g_pSeatManager)
            return false;
        auto& s = st();
        s.owed.clear();
        s.later.clear(); // a previous stop() cancelled it (the library may have stayed mapped, FR23)
        s.focus = g_pSeatManager->m_events.dndPointerFocusChange.listen([] { guarded("drag enter", [] { onFocus(); }); });
        return true;
    }

    void stop() {
        auto& s = st();
        s.focus.reset();
        s.later.cancel();
        s.owed.clear();
    }

    void beforePointerButton(bool pressed) {
        if (!pressed)
            send();
    }

} // namespace gf::dragEnter
