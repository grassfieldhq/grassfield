#include "DragIcon.hpp"

#include "Plugin.hpp"
#include "core/DragIcon.hpp"

#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/protocols/types/SurfaceRole.hpp>

#include <cstdint>
#include <map>

namespace gf::dragIcon {

    namespace {
        // A surface that is new, until a commit says what it is, and a drag's picture until it is destroyed.
        struct SWatch {
            WP<CWLSurfaceResource> surface;
            CHyprSignalListener    commit;
            dragicon::COffset      offset;
            bool                   picture = false;
            bool                   done    = false; // another surface, or gone: dropped at the next new surface, never inside its own signal
        };

        struct SState {
            CHyprSignalListener         newSurface;
            std::map<uint64_t, SWatch>  watches;
            uint64_t                    next = 0;
        };

        // Constructed on first use inside a guarded call (R13).
        SState& st() {
            static SState s;
            return s;
        }

        // Hyprland marks the next commit of a surface given to wl_data_device.start_drag (0.57); a Hyprland without the mark (0.56)
        // is left as it is.
        template <typename State>
        bool marksPicture(const State& state) {
            if constexpr (requires { state.updated.bits.dndIcon; })
                return state.updated.bits.dndIcon;
            else
                return false;
        }

        void onCommit(uint64_t id) {
            const auto it = st().watches.find(id);
            if (it == st().watches.end() || it->second.done)
                return;
            auto&      w       = it->second;
            const auto surface = w.surface.lock();
            if (!surface) {
                w.done = true;
                return;
            }
            auto& state = surface->m_current;
            w.picture   = w.picture || marksPicture(state);
            // Qt commits the picture once before it starts the drag: a surface without a role yet can still be one.
            if (!w.picture && (!surface->m_role || surface->m_role->role() != SURFACE_ROLE_UNASSIGNED)) {
                w.done = true;
                return;
            }
            const auto at = w.offset.commit(state.updated.bits.offset, {state.offset.x, state.offset.y});
            if (w.picture)
                state.offset = Vector2D{at.x, at.y};
        }

        void onNewSurface(const SP<CWLSurfaceResource>& surface) {
            auto& s = st();
            std::erase_if(s.watches, [](const auto& entry) { return entry.second.done || entry.second.surface.expired(); });
            if (!surface)
                return;
            const uint64_t id = ++s.next;
            auto&          w  = s.watches[id];
            w.surface         = surface;
            w.commit          = surface->m_events.commit.listen([id] { guarded("drag picture commit", [id] { onCommit(id); }); });
        }
    } // namespace

    bool start() {
        if (!PROTO::compositor)
            return false;
        st().newSurface = PROTO::compositor->m_events.newSurface.listen([](SP<CWLSurfaceResource> surface) {
            guarded("drag picture surface", [&] { onNewSurface(surface); });
        });
        return true;
    }

    void stop() {
        auto& s = st();
        s.newSurface.reset();
        s.watches.clear();
    }

} // namespace gf::dragIcon
