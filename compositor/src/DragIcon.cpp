#include "DragIcon.hpp"

#include "Plugin.hpp"
#include "core/DragIcon.hpp"

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/protocols/types/SurfaceRole.hpp>

#include <wayland-server-core.h>

#include <cstdint>
#include <cstring>
#include <map>
#include <optional>

namespace gf::dragIcon {

    namespace {
        // A surface that is new, until a commit says what it is, and a drag's picture until it is destroyed.
        struct SWatch {
            WP<CWLSurfaceResource> surface;
            wl_resource*           resource = nullptr; // compared only, never read
            CHyprSignalListener    commit;
            dragicon::COffset      offset;
            std::optional<dragicon::COffset::SPoint> asked; // wl_surface.offset since the last commit
            bool                   picture = false;
            bool                   done    = false; // another surface, or gone: dropped at the next new surface, never inside its own signal
        };

        struct SState {
            CHyprSignalListener         newSurface;
            std::map<uint64_t, SWatch>  watches;
            uint64_t                    next   = 0;
            wl_protocol_logger*         logger = nullptr;
        };

        // Constructed on first use inside a guarded call (R13).
        SState& st() {
            static SState s;
            return s;
        }

        // wl_surface.offset (wayland.xml): its place among the requests of wl_surface.
        constexpr int kSurfaceOffset = 10;

        // Every message of every client comes by here: all but wl_surface.offset leave at the first comparison. Records only.
        void onProtocolMessage(void* /*data*/, wl_protocol_logger_type direction, const wl_protocol_logger_message* message) {
            if (direction != WL_PROTOCOL_LOGGER_REQUEST || !message || message->message_opcode != kSurfaceOffset || message->arguments_count != 2)
                return;
            guarded("drag picture offset", [&] {
                const char* cls = message->resource ? wl_resource_get_class(message->resource) : nullptr;
                if (!cls || std::strcmp(cls, "wl_surface") != 0 || !message->arguments)
                    return;
                for (auto& [id, w] : st().watches) {
                    if (!w.done && w.resource == message->resource && !w.surface.expired())
                        w.asked = dragicon::COffset::SPoint{static_cast<double>(message->arguments[0].i), static_cast<double>(message->arguments[1].i)};
                }
            });
        }

        // Hyprland marks the next commit of a surface given to wl_data_device.start_drag (0.57); a Hyprland without the mark (0.56)
        // is left as it is.
        template <typename Bits>
        bool marksPicture(const Bits& bits) {
            if constexpr (requires { bits.dndIcon; })
                return bits.dndIcon;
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
            // Of the surface's state, only what changed and the offset: never the whole of it, which holds its pixels (SEC-01).
            const auto& bits   = surface->m_current.updated.bits;
            auto&       offset = surface->m_current.offset;
            w.picture          = w.picture || marksPicture(bits);
            // Qt commits the picture once before it starts the drag: a surface without a role yet can still be one.
            if (!w.picture && (!surface->m_role || surface->m_role->role() != SURFACE_ROLE_UNASSIGNED)) {
                w.done = true;
                return;
            }
            // Hyprland's own handler of wl_surface.attach writes its x and y, (0, 0) since version 5 of wl_surface, over the offset asked just
            // before it: what the client asked is read from its request.
            const bool moved = w.asked.has_value() || bits.offset;
            const auto by    = w.asked.value_or(dragicon::COffset::SPoint{offset.x, offset.y});
            w.asked.reset();
            const auto at = w.offset.commit(moved, by);
            if (w.picture)
                offset = Vector2D{at.x, at.y};
        }

        void onNewSurface(const SP<CWLSurfaceResource>& surface) {
            auto& s = st();
            std::erase_if(s.watches, [](const auto& entry) { return entry.second.done || entry.second.surface.expired(); });
            if (!surface)
                return;
            const uint64_t id = ++s.next;
            auto&          w  = s.watches[id];
            w.surface         = surface;
            w.resource        = surface->getResource() ? surface->getResource()->resource() : nullptr;
            w.commit          = surface->m_events.commit.listen([id] { guarded("drag picture commit", [id] { onCommit(id); }); });
        }
    } // namespace

    bool start() {
        if (!PROTO::compositor || !g_pCompositor || !g_pCompositor->m_wlDisplay)
            return false;
        st().logger = wl_display_add_protocol_logger(g_pCompositor->m_wlDisplay, onProtocolMessage, nullptr);
        if (!st().logger)
            return false;
        st().newSurface = PROTO::compositor->m_events.newSurface.listen([](SP<CWLSurfaceResource> surface) {
            guarded("drag picture surface", [&] { onNewSurface(surface); });
        });
        return true;
    }

    void stop() {
        auto& s = st();
        if (s.logger)
            wl_protocol_logger_destroy(s.logger);
        s.logger = nullptr;
        s.newSurface.reset();
        s.watches.clear();
    }

} // namespace gf::dragIcon
