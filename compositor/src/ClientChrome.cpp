#include "ClientChrome.hpp"

#include "Ipc.hpp"
#include "Plugin.hpp"
#include "Tiling.hpp"
#include "core/ClientChrome.hpp"
#include "core/TopClamp.hpp"

#include "HyprCompat.hpp"
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/supplementary/DragController.hpp>
#include <hyprland/src/layout/target/Target.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/protocols/ServerDecorationKDE.hpp>
#include <hyprland/src/protocols/XDGDecoration.hpp>
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>

#include "Titlebar.hpp"

#include <algorithm>
#include <array>
#include <chrono>
#include <cstdint>
#include <optional>
#include <set>
#include <string>
#include <string_view>
#include <unordered_map>
#include <utility>
#include <vector>

#include <unistd.h>

// P9: Hyprland 0.56.2 keeps both decoration protocols' objects in private containers (CXDGDecorationProtocol::m_decorations,
// keyed by the xdg_toplevel resource; CServerDecorationKDEProtocol::m_decos) and offers no per-window decoration signal; what
// each client asked for is public in those objects (CXDGDecoration::mostRecentlyRequested, CServerDecorationKDE::
// m_mostRecentlyRequested and m_surf). An explicit instantiation may name a private member ([temp.spec.general]/6), so the two
// containers are reached through member pointers whose types the compiler checks against the installed headers; they are
// only read, on the compositor thread, never kept. A Hyprland that renames or retypes them fails this file's build; one that
// keeps their types but changes their meaning (another key, entries kept elsewhere) makes the lookups miss, which reads as
// "no object for this window", and core drawsOwnTitlebar then tags only a client that holds no decoration object at all
// (libwayland's public resource list): every other window keeps the plugin's titlebar (ADR-0015, amendment 2026-11-07).
namespace {
    template <typename Tag, typename Tag::type Member>
    struct SExpose {
        friend typename Tag::type memberOf(Tag /*tag*/) {
            return Member;
        }
    };
    struct SXdgDecorations {
        using type = std::unordered_map<wl_resource*, UP<CXDGDecoration>> CXDGDecorationProtocol::*;
        friend type memberOf(SXdgDecorations /*tag*/);
    };
    struct SKdeDecorations {
        using type = std::vector<UP<CServerDecorationKDE>> CServerDecorationKDEProtocol::*;
        friend type memberOf(SKdeDecorations /*tag*/);
    };
    template struct SExpose<SXdgDecorations, &CXDGDecorationProtocol::m_decorations>;
    template struct SExpose<SKdeDecorations, &CServerDecorationKDEProtocol::m_decos>;
} // namespace

namespace gf::chrome {

    namespace {
        // The listeners of one window's xdg toplevel and surface. Destroying them disconnects them. `caps`: what the window was
        // told (P8); its close and the unload tell it Hyprland's own capabilities again. `key`: the window's address when it was
        // watched; the listeners hold it and find their entry by it (watchOfKey), never a pointer to the window or the toplevel
        // (see watch()). Two entries never share a key: watch() first drops every entry whose window or toplevel is gone.
        struct SWatch {
            uint64_t                 key = 0;
            PHLWINDOWREF             window;
            WP<CXDGToplevelResource> toplevel;
            CHyprSignalListener      stateChanged;
            CHyprSignalListener      requestMove;
            CHyprSignalListener      commit; // P9: the xdg surface's commits (one of a new size or window geometry reads the decoration again)
            CHyprSignalListener      ack;    // the configures it acknowledged (tellNormal waits for one)
            CapabilityTell           caps;
            bool                     asksFrame     = false;    // to be told so once it acknowledged that it is maximized (core asksForFrame)
            bool                     toldNormal    = false;    // told that it is at its own size (tellNormal); Hyprland's word is "maximized"
            uint32_t                 normalSerial  = 0;        // the configure that said it
            bool                     normalHeard   = false;    // it acknowledged it
            std::optional<CBox>      beforeNormal;             // its box then, put back once its frame is gone again (core grewForFrame)
            uint8_t                  normalCommits = 0;        // its commits since it acknowledged that one (core kNormalCommitsMax)
            bool                     suppressAdded    = false; // D78: the plugin set SUPPRESS_MAXIMIZE on it (only that is cleared)
            bool                     wasFullscreen    = false; // in Hyprland's full screen at the last window.fullscreen
            uint64_t                 leftFullscreenMs = 0;     // when it last left full screen (core maximizeEcho), 0: never
            // P9: the xdg_toplevel resource, found once (the key of Hyprland's xdg-decoration map; only compared, never read),
            // what the client negotiated last, and whether the plugin added the client-chrome tag (only that is removed).
            wl_resource*             toplevelResource = nullptr;
            bool                     managerBound     = false; // at its map, its client bound a decoration manager (core DecorationRequest)
            bool                     clientHasObject  = false; // and held a decoration object of either protocol
            bool                     chromium         = false; // its program is of Chromium's engine (chromiumEngine), at its map
            std::optional<bool>      drawsOwn;
            bool                     tagAdded = false;
            // P9 (R7-REQ-01): whether the window draws its own frame, from its commits' frame reads (core CFrameEvidence: the
            // read at the map, then two consecutive contrary reads to change). The surface size and window geometry of the last
            // decoration read: the negotiation is read again only when either changed (or the frame answer did).
            CFrameEvidence           frame;
            Vector2D                 lastCommitSize = {-1.0, -1.0};
            CBox                     lastGeometry;
            double                   leastHeight = 0; // the least height its app announced last (FR56, core leastHeightGrew)
            double                   height      = 0; // its height at its app's last commit (FR56, core grewToLeast)
        };

        struct SState {
            std::vector<CHyprSignalListener> listeners; // window open / close
            std::vector<SWatch>              watches;
            std::set<std::string>            framedApps; // app ids of windows seen with a frame of their own in this session (kFramedAppsMax at most)
            std::optional<ZoomedPress>       press; // P4: the last press on a zoomed client-chrome window
            bool                             ready = false;
        };

        // Constructed on first use inside a guarded call (R13).
        SState& st() {
            static SState s;
            return s;
        }

        uint64_t addressOf(const PHLWINDOW& w) {
            return reinterpret_cast<uintptr_t>(w.get());
        }

        uint64_t nowMs() {
            return static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count());
        }

        Fullscreen::eFullscreenMode modeOf(const PHLWINDOW& w) {
            const auto& fs = Fullscreen::controller();
            return fs ? fs->getFullscreenModes(w).internal : Fullscreen::FSMODE_NONE;
        }

        SP<CXDGToplevelResource> toplevelOf(const PHLWINDOW& w) {
            if (!w)
                return nullptr;
            const auto xdg = gf::compat::xdgSurface(w); // null for an X11 window
            return xdg ? xdg->m_toplevel.lock() : nullptr;
        }

        SWatch* watchOf(const PHLWINDOW& w) {
            for (auto& e : st().watches) {
                if (e.window.lock() == w)
                    return &e;
            }
            return nullptr;
        }

        // The entry a listener belongs to (SWatch::key); null once it was dropped.
        SWatch* watchOfKey(uint64_t key) {
            for (auto& e : st().watches) {
                if (e.key == key)
                    return &e;
            }
            return nullptr;
        }

        // ADR-0036 D78, ADR-0015 Q4 amended: while the plugin owns a client-chrome window's maximize requests (core
        // ownsMaximize: window-tiling advertised), Hyprland ignores them (SUPPRESS_MAXIMIZE, set here only when it was not set,
        // and cleared only if set here: a session rule's own suppression is never touched). Called at open, on every rule
        // change (the tag may come or go; a rule evaluation may rewrite the window's suppressed events), once the IPC is
        // registered (window-tiling known) and at unload (cleared: C2, Hyprland's own maximize again).
        void syncMaximize(SWatch& e, bool own) {
            const auto w = e.window.lock();
            if (!w)
                return;
            const bool suppressed = gf::compat::maximizeSuppressed(w);
            if (own && !suppressed) {
                gf::compat::setMaximizeSuppressed(w, true);
                e.suppressAdded = true;
                logRequest(Log::DEBUG, "client chrome: {:x} maximize requests are the plugin's zoom (D78)", addressOf(w));
            } else if (!own && e.suppressAdded) {
                if (suppressed)
                    gf::compat::setMaximizeSuppressed(w, false);
                e.suppressAdded = false;
                logRequest(Log::DEBUG, "client chrome: {:x} maximize requests are Hyprland's again", addressOf(w));
            }
        }

        bool ownsMaximizeOf(const PHLWINDOW& w) {
            return ownsMaximize(st().ready, ipc::tilingAvailable(), isClientChrome(w));
        }

        void tellNormal(SWatch& e); // below, with the frames it asks for
        void tellMaximizedAgain(SWatch& e);
        bool chromiumFrame(const SWatch& e, const PHLWINDOW& w);

        // D78: the app's own maximize request (its green light, its toolbar double-click; Qt sends unset_maximized, which Hyprland
        // toggles whatever its value) is Grassfield's Zoom, as the plugin's own light: Fill and back (gf::tiler::zoom). Only
        // while the plugin suppressed it for Hyprland; in full screen nothing (its lights are away; Hyprland's would have left
        // full screen for the maximized mode); the echo a client may send right after leaving full screen is swallowed, as
        // Hyprland does (core maximizeEcho).
        // P9: a window the plugin tagged for its negotiation is usually suppressed by the session rule already (gf-no-maximize-event:
        // every app id but the per-app list), so the plugin did not set the flag itself; its zoom light is still the window's only
        // one: the request is the plugin's whenever the plugin owns this window's maximize and Hyprland ignores it.
        void onMaximizeRequest(const PHLWINDOW& w) {
            SWatch* e = watchOf(w);
            if (!e || !ownsMaximizeOf(w) || !gf::compat::maximizeSuppressed(w))
                return; // Hyprland handled it as before
            if (maximizeEcho(e->leftFullscreenMs, nowMs())) {
                e->leftFullscreenMs = 0;
                logRequest(Log::DEBUG, "client chrome: {:x} maximize request right after full screen: its echo, ignored", addressOf(w));
                return;
            }
            if (modeOf(w) == Fullscreen::FSMODE_FULLSCREEN) {
                logRequest(Log::DEBUG, "client chrome: {:x} maximize request in full screen: ignored", addressOf(w));
                return;
            }
            logRequest(Log::DEBUG, "client chrome: {:x} asks to zoom: {}", addressOf(w), tiling::nameOf(gf::tiler::zoom(w, true)));
            // Chromium sent unset_maximized (it was told it is maximized) and sends nothing more before it sees the answer: its button
            // worked once (audit of 2026-12-25, A3-36). Pressed again before it was told the other word, it sends set_maximized: the
            // answer is Hyprland's word, which it has to hear all the same.
            if (const auto top = e->toplevel.lock(); top && chromiumFrame(*e, w)) {
                if (top->m_state.requestsMaximize.value_or(true))
                    tellMaximizedAgain(*e);
                else
                    tellNormal(*e);
            }
        }

        // The full-screen state of a watched window, for the echo above.
        void onFullscreen(const PHLWINDOW& w) {
            SWatch* e = watchOf(w);
            if (!e)
                return;
            const bool now = modeOf(w) == Fullscreen::FSMODE_FULLSCREEN;
            if (e->wasFullscreen && !now)
                e->leftFullscreenMs = nowMs();
            e->wasFullscreen = now;
        }

        // P5: the app asked to be minimized (xdg_toplevel.set_minimized; Hyprland does nothing with it on its own, spike
        // step 5): the minimize path of the titlebar's own light. D78: its maximize request is the plugin's zoom.
        void onStateChanged(const PHLWINDOWREF& ref, const WP<CXDGToplevelResource>& weakTop) {
            const auto w   = ref.lock();
            const auto top = weakTop.lock();
            if (!w || !top || !gf::compat::mapped(w) || !isClientChrome(w))
                return;
            if (top->m_state.requestsMaximize.has_value())
                onMaximizeRequest(w);
            if (!top->m_state.requestsMinimize.value_or(false))
                return;
            if (w->m_workspace && gf::compat::isSpecial(w->m_workspace))
                return; // already parked (special:minimized or a scratchpad): nothing to do
            logRequest(Log::DEBUG, "client chrome: {:x} asks to be minimized", addressOf(w));
            ipc::postMinimizeRequest(addressOf(w));
        }

        // P4: the app started Hyprland's interactive move from its toolbar. On a zoomed window (the press recorded before
        // Hyprland handled it) the window leaves the zoom at its floating size, under the pointer at the same place in its
        // toolbar row, and the move restarts from there. Hyprland's own handler may already have left the zoom
        // (it centres the window on the pointer, spike step 3): the move it started is ended and begun again from the
        // place computed here, so the pointer keeps its grip on the row.
        void onRequestMove(const PHLWINDOWREF& ref) {
            auto&      s = st();
            const auto w = ref.lock();
            if (!w || !gf::compat::mapped(w) || !isClientChrome(w) || !g_pInputManager || !g_layoutManager)
                return;
            if (!s.press || !moveAnswersPress(s.press, addressOf(w), g_pInputManager->hasHeldButtons(), nowMs()))
                return;
            const ZoomedPress press = *s.press;
            s.press.reset();
            const auto target = w->layoutTarget();
            if (!target)
                return;
            if (modeOf(w) == Fullscreen::FSMODE_MAXIMIZED) {
                if (const auto& fs = Fullscreen::controller())
                    fs->setFullscreenMode(w, Fullscreen::FSMODE_NONE, Fullscreen::FSMODE_NONE, false);
            }
            if (modeOf(w) != Fullscreen::FSMODE_NONE)
                return; // still not floating normally: leave Hyprland's move alone
            const CBox     restored = target->position();
            const Vector2D pointer  = g_pInputManager->getMouseCoordsInternal();
            const auto     box      = unzoomedBox(press, restored.w, restored.h, pointer.x, pointer.y);
            if (const auto& drag = g_layoutManager->dragController(); drag && drag->mode() != MBIND_INVALID)
                g_layoutManager->endDragTarget();
            g_layoutManager->setTargetGeom(CBox{box.x, box.y, box.w, box.h}, target);
            g_layoutManager->beginDragTarget(target, MBIND_MOVE);
            logRequest(Log::DEBUG, "client chrome: {:x} dragged out of its zoom: {:.0f}x{:.0f} at {:.0f},{:.0f}", addressOf(w), box.w, box.h, box.x, box.y);
        }

        // Whether the client's program is Chromium or built on it: the engine's resource file lies beside it (core enginePakPath). Two
        // looks at the file system, once per window at its map.
        bool chromiumEngine(pid_t pid) {
            std::array<char, 4096> exe{};
            const auto             link = "/proc/" + std::to_string(pid) + "/exe";
            const ssize_t          n    = pid > 0 ? readlink(link.c_str(), exe.data(), exe.size() - 1) : -1;
            const auto             pak  = n > 0 ? enginePakPath(std::string_view{exe.data(), static_cast<size_t>(n)}, pid) : std::string{};
            return !pak.empty() && access(pak.c_str(), F_OK) == 0;
        }

        // P8: the xdg_toplevel wl_resource of `top`: Hyprland keeps it private, so it is found among its client's resources
        // (libwayland's own list) by its interface and CXDGToplevelResource::fromResource. Only a capabilityCandidate is
        // handed to fromResource (v5 or later, user data still set): nullptr for a toplevel older than v5 or being destroyed.
        // P9 (`anyVersion`): the key of Hyprland's xdg-decoration map, a toplevel of any version (core toplevelCandidate).
        wl_resource* toplevelResource(const SP<CXDGToplevelResource>& top, bool anyVersion = false) {
            const auto xdg     = top ? top->m_owner.lock() : nullptr;
            const auto surface = xdg ? xdg->m_surface.lock() : nullptr;
            wl_client* client  = surface ? surface->client() : nullptr;
            if (!client)
                return nullptr;
            struct SFind {
                CXDGToplevelResource* wanted     = nullptr;
                bool                  anyVersion = false;
                wl_resource*          found      = nullptr;
            } find{.wanted = top.get(), .anyVersion = anyVersion};
            wl_client_for_each_resource(
                client,
                [](wl_resource* resource, void* data) -> wl_iterator_result {
                    auto*       f        = static_cast<SFind*>(data);
                    const char* cls      = resource ? wl_resource_get_class(resource) : nullptr;
                    const bool  userData = resource && wl_resource_get_user_data(resource) != nullptr;
                    if (!cls || !(f->anyVersion ? toplevelCandidate(cls, userData) : capabilityCandidate(cls, wl_resource_get_version(resource), userData)))
                        return WL_ITERATOR_CONTINUE;
                    if (CXDGToplevelResource::fromResource(resource).get() != f->wanted)
                        return WL_ITERATOR_CONTINUE;
                    f->found = resource;
                    return WL_ITERATOR_STOP;
                },
                &find);
            return find.found;
        }

        // P9: whether the client of `w` bound a decoration manager and whether it holds any decoration object (core
        // decorationInterface): a client that knows the compositor offers server-side decorations and made no decoration object
        // at all decorates itself (Qt's frameless window). Read from libwayland's own list of the client's resources, by
        // interface name only (nothing is dereferenced), once per window at its map: xdg-decoration objects must exist before
        // the toplevel's first buffer. Public API, so it holds whatever Hyprland keeps in its private containers.
        struct SDecorationGlobals {
            bool kdeManager = false;
            bool xdgManager = false;
            bool object     = false;
        };
        SDecorationGlobals decorationGlobalsOf(const PHLWINDOW& w) {
            SDecorationGlobals found;
            const auto         surface = w ? w->resource() : nullptr;
            wl_client*         client  = surface ? surface->client() : nullptr;
            if (!client)
                return found;
            wl_client_for_each_resource(
                client,
                [](wl_resource* resource, void* data) -> wl_iterator_result {
                    const char* cls = resource ? wl_resource_get_class(resource) : nullptr;
                    if (!cls)
                        return WL_ITERATOR_CONTINUE;
                    auto* globals = static_cast<SDecorationGlobals*>(data);
                    switch (decorationInterface(cls)) {
                        case DecorationInterface::KdeManager: globals->kdeManager = true; break;
                        case DecorationInterface::XdgManager: globals->xdgManager = true; break;
                        case DecorationInterface::Object: globals->object = true; break;
                        case DecorationInterface::Other: break;
                    }
                    return globals->kdeManager && globals->xdgManager && globals->object ? WL_ITERATOR_STOP : WL_ITERATOR_CONTINUE;
                },
                &found);
            return found;
        }

        // P8: tells the window its capabilities again (core wmCapabilities) when they change, then a configure, as
        // xdg-shell asks ("when the capabilities change, compositors must send this event again and then send an
        // xdg_surface.configure event"). Nothing for a client older than xdg_toplevel v5 (it never had the event); a
        // window whose resource is not found is remembered as unreachable and never walked again.
        // The configure is Hyprland's own full one (setSize with the size it already asked for: an xdg_toplevel.configure
        // with its current states, then the xdg_surface.configure; read from the 0.56.2 binary, no early return): a bare
        // xdg_surface.configure made GTK4 apply an empty state set (no longer activated or tiled: it drew its shadow
        // margins and looked inactive). `configure` false (a window that is being unmapped): the event only; its next map
        // starts a new configure sequence, which carries it.
        void tellCapabilities(SWatch& e, bool clientChrome, bool bridged, bool configure = true) {
            const bool withMinimize = clientChrome && bridged;
            if (!needsTell(e.caps, withMinimize))
                return;
            const auto   top = e.toplevel.lock();
            wl_resource* res = toplevelResource(top);
            if (!res || !top->m_owner.lock()) {
                e.caps.unreachable = true;
                logRequest(Log::DEBUG, "client chrome: {:x} cannot be told its capabilities (xdg_toplevel older than v5, or going)", addressOf(e.window.lock()));
                return;
            }
            const auto caps = wmCapabilities(clientChrome, bridged);
            wl_array   array;
            wl_array_init(&array);
            for (const uint32_t cap : caps) {
                auto* slot = static_cast<uint32_t*>(wl_array_add(&array, sizeof(uint32_t)));
                if (!slot) {
                    wl_array_release(&array);
                    return;
                }
                *slot = cap;
            }
            wl_resource_post_event(res, 3 /* xdg_toplevel.wm_capabilities */, &array);
            wl_array_release(&array);
            if (configure)
                top->setSize(top->m_pendingApply.size);
            e.caps.minimizeTold = withMinimize;
            logRequest(Log::DEBUG, "client chrome: {:x} told {} capabilities{}", addressOf(e.window.lock()), caps.size(), withMinimize ? " (minimize)" : "");
        }

        // The capabilities of a watched window after an open or a rule change (the tag may come or go), and who owns its
        // maximize requests (D78).
        void syncCapabilities(const PHLWINDOW& w) {
            for (auto& e : st().watches) {
                if (e.window.lock() == w) {
                    tellCapabilities(e, isClientChrome(w), st().ready);
                    syncMaximize(e, ownsMaximizeOf(w));
                }
            }
        }

        // P9 (R7-REQ-01): what the window's current state shows of its frame (core frameRead): its xdg window geometry (public,
        // CXDGSurfaceResource::m_current.geometry) against its surface's size (CWLSurfaceResource::m_current.size), both in
        // layout px.
        FrameRead frameReadOf(const PHLWINDOW& w) {
            const auto xdg     = w ? gf::compat::xdgSurface(w) : nullptr;
            const auto surface = w ? w->resource() : nullptr;
            if (!xdg || !surface)
                return FrameRead::Unknown;
            const CBox& g = xdg->m_current.geometry;
            return frameRead(titlebar::Rect{g.x, g.y, g.w, g.h}, surface->m_current.size.x, surface->m_current.size.y);
        }

        // P9: what the window's client negotiated, read from Hyprland's two decoration protocols (their containers through the
        // member pointers at the top of this file). xdg-decoration: the entry keyed by the window's xdg_toplevel resource (the
        // key is compared, never dereferenced). KDE: the object whose surface is the window's.
        DecorationRequest requestOf(const SWatch& e, const PHLWINDOW& w) {
            DecorationRequest r;
            r.managerBound    = e.managerBound;
            r.clientHasObject = e.clientHasObject;
            r.framed          = e.frame.framed();
            // P9c: the session rule gf-csd-chrome (Chromium, Google Chrome) says the xdg request alone tells which frame it draws;
            // so does a window without an app id of the same client as a marked window (Chromium's Picture in picture, core
            // csdChrome). The other windows are compared by their surface's client only, nothing is dereferenced past it.
            const bool marked  = w->m_ruleApplicator && hasTag(w->m_ruleApplicator->m_tagKeeper.getTags(), kCsdTag);
            const bool noAppId = gf::compat::appClass(w).empty();
            bool       sibling = false;
            if (!marked && noAppId && Desktop::windowState()) {
                const auto surface = w->resource();
                wl_client* client  = surface ? surface->client() : nullptr;
                for (const auto& other : Desktop::windowState()->windows()) {
                    if (!client || !other || other == w || !gf::compat::mapped(other) || !other->m_ruleApplicator)
                        continue;
                    const auto otherSurface = other->resource();
                    if (otherSurface && otherSurface->client() == client && hasTag(other->m_ruleApplicator->m_tagKeeper.getTags(), kCsdTag)) {
                        sibling = true;
                        break;
                    }
                }
            }
            r.csdChrome = csdChrome(marked, noAppId, sibling);
            r.chromium  = e.chromium && !isWebApp(gf::compat::appClass(w));
            r.fixedSize = gf::tiler::fixedSize(w);
            if (PROTO::xdgDecoration && e.toplevelResource) {
                const auto& all = (*PROTO::xdgDecoration).*memberOf(SXdgDecorations{});
                if (const auto it = all.find(e.toplevelResource); it != all.end() && it->second) {
                    r.xdgObject    = true;
                    r.xdgRequested = it->second->mostRecentlyRequested;
                }
            }
            const auto surface = w->resource();
            if (PROTO::serverDecorationKDE && surface) {
                for (const auto& deco : (*PROTO::serverDecorationKDE).*memberOf(SKdeDecorations{})) {
                    if (deco && deco->m_surf == surface) {
                        r.kdeObject    = true;
                        r.kdeRequested = deco->m_mostRecentlyRequested;
                        break;
                    }
                }
            }
            return r;
        }

        // P9: a window whose client provably draws its own title bar (core drawsOwnTitlebar: a KDE client request, or a decoration
        // manager bound and no decoration object in the client) carries the client-chrome tag, so that the plugin's titlebar steps aside
        // (P1) and the shell's Overview and Stages leave no band above it, whatever its app id; an app whose request proves nothing
        // (an Electron app's xdg client_side) is the per-app session rule's (S1b). P9c: a window the session rule gf-csd-chrome
        // marks (Chromium, Google Chrome) is tagged exactly while its xdg request is client_side: its own frame, or the plugin's
        // capsule over its system title bar. The tag the plugin adds is static (a rule evaluation keeps it) and is the only one it
        // ever removes: when the client's request no longer proves a bar, when the window closes and at the unload. X11 windows
        // are left to their own hints (titlebarAllowed reads _MOTIF_WM_HINTS through Hyprland).
        // `bridged`: the minimize bridge runs (true from watch(), which start() calls before it is ready).
        void syncDecoration(SWatch& e, bool bridged) {
            const auto w   = e.window.lock();
            const auto top = e.toplevel.lock();
            if (!w || !top || !gf::compat::mapped(w) || gf::compat::isX11(w) || !w->m_ruleApplicator)
                return;
            const auto request = requestOf(e, w);
            const bool drawsOwn = drawsOwnTitlebar(request);
            auto&      tags     = w->m_ruleApplicator->m_tagKeeper;
            const bool tagged   = hasClientChromeTag(tags.getTags());
            e.tagAdded          = e.tagAdded && tagged; // a tag someone else removed is not the plugin's any more
            const auto change   = tagChange(drawsOwn, tagged, e.tagAdded);
            const bool changed  = !e.drawsOwn || *e.drawsOwn != drawsOwn;
            e.drawsOwn          = drawsOwn;
            if (changed)
                logRequest(Log::DEBUG, "client chrome: {:x} negotiated xdg {} {} kde {} {}, manager {}, client {}, frame {}{}: {}", addressOf(w),
                           request.xdgObject ? "object" : "none", request.xdgRequested, request.kdeObject ? "object" : "none", request.kdeRequested,
                           request.managerBound ? "bound" : "not bound", request.clientHasObject ? "has objects" : "has no object",
                           request.framed ? "its own" : "none", request.csdChrome ? ", csd rule" : "",
                           drawsOwn ? "draws its own title bar" : "the plugin's titlebar");
            if (change == TagChange::None)
                return;
            if (change == TagChange::Add) {
                tags.applyTag("+" + std::string{kTag}, false);
                e.tagAdded = hasClientChromeTag(tags.getTags());
            } else {
                tags.applyTag("-" + std::string{kTag}, false);
                e.tagAdded = false;
            }
            CGrassfieldTitlebar::refreshWindow(w); // P1: the bar steps aside, or comes back
            tellCapabilities(e, isClientChrome(w), bridged);
            syncMaximize(e, ownsMaximizeOf(w));
        }

        // An application whose window was seen with a frame of its own: its next window may open without it (core CFrameEvidence::atMap).
        void rememberFramed(const PHLWINDOW& w) {
            constexpr size_t kFramedAppsMax = 64;
            auto&            apps           = st().framedApps;
            const auto&      app            = gf::compat::appClass(w);
            if (!app.empty() && apps.size() < kFramedAppsMax)
                apps.insert(app);
        }

        // Hyprland tells every window that it is maximized, floating or not (H21), which makes a client drop the shadow round its own
        // frame; Hyprland draws a surface whole, so a window told the truth showed that margin inside its box and lost as much on its right.
        // Two clients need the other word for a moment (core kNormalCommitsMax): Chromium, to its unset_maximized, and a GTK 4
        // window that may draw its own bar (core asksForFrame), whose shadow is the proof. The window is told again that it is maximized at
        // the first commit that shows its answer (onNormalCommit). CXDGToplevelResource::setMaximized is the call Hyprland itself makes at
        // the map; it schedules one configure with the size the window has.
        void tellNormal(SWatch& e) {
            const auto w   = e.window.lock();
            const auto top = e.toplevel.lock();
            if (!w || !top || !top->m_owner.lock() || !gf::compat::mapped(w) || gf::compat::isX11(w) || modeOf(w) != Fullscreen::FSMODE_NONE)
                return;
            e.toldNormal    = true;
            e.normalHeard   = false;
            e.normalCommits = 0;
            e.beforeNormal  = w->getWindowMainSurfaceBox();
            e.normalSerial  = top->setMaximized(false);
            logRequest(Log::DEBUG, "client chrome: {:x} told it is at its own size", addressOf(w));
        }

        void tellMaximizedAgain(SWatch& e) {
            e.toldNormal = false;
            if (const auto top = e.toplevel.lock(); top && top->m_owner.lock())
                top->setMaximized(true);
            logRequest(Log::DEBUG, "client chrome: {:x} told it is maximized again, frame {}", e.key, e.frame.framed() ? "seen" : "none");
        }

        // A commit of a window told that it is at its own size; counted once it acknowledged the configure that says it (an application that
        // fades in commits many times before it reads it). Returns whether it proved a frame of its own.
        bool onNormalCommit(SWatch& e, const PHLWINDOW& w, FrameRead read) {
            const bool framed = read == FrameRead::Inside;
            if (!framed && (!e.normalHeard || ++e.normalCommits < kNormalCommitsMax))
                return false;
            if (framed) {
                e.frame.prove();
                rememberFramed(w);
            }
            tellMaximizedAgain(e);
            return framed;
        }

        // Told again that it is maximized, the window has dropped its frame: Hyprland had counted the frame's margin in the window's least size
        // and made a small window larger by it.
        void dropGrowth(SWatch& e, const PHLWINDOW& w, FrameRead read) {
            if (e.toldNormal || !e.beforeNormal || read != FrameRead::Whole)
                return;
            const CBox before = *e.beforeNormal;
            e.beforeNormal.reset();
            const CBox now    = w->getWindowMainSurfaceBox();
            const auto target = w->layoutTarget();
            if (target && g_layoutManager && gf::compat::isFloating(w) && modeOf(w) == Fullscreen::FSMODE_NONE &&
                grewForFrame(titlebar::Rect{before.x, before.y, before.w, before.h}, titlebar::Rect{now.x, now.y, now.w, now.h}))
                g_layoutManager->setTargetGeom(CBox{now.x + ((now.w - before.w) / 2.0), now.y + ((now.h - before.h) / 2.0), before.w, before.h}, target);
        }

        // The window acknowledged a configure. The first one after its map says that it is maximized: only then is a GTK 4 window told the
        // contrary, since it computes its shadow again when that state changes, not when it is told twice the same (the two were one
        // configure, sent at the map, and it never drew its shadow).
        void onAck(uint64_t key, uint32_t serial) {
            SWatch* e = watchOfKey(key);
            if (!e)
                return;
            if (e->toldNormal && static_cast<int32_t>(serial - e->normalSerial) >= 0)
                e->normalHeard = true;
            if (std::exchange(e->asksFrame, false))
                tellNormal(*e);
        }

        // The window's frame is Chromium's own (P9c, or its engine): its xdg request alone tells which one it draws.
        bool chromiumFrame(const SWatch& e, const PHLWINDOW& w) {
            const auto request = requestOf(e, w);
            return (request.csdChrome || request.chromium) && request.xdgObject;
        }

        // FR56: the app's least height grew (at the map, or later: GTK 4 says it after its first size), or Hyprland made the window that
        // tall again. It does so round the window's middle, in this same commit and before this listener, so the tiler holds the
        // titlebar below the menu bar once the event is handled.
        void onLeastHeight(SWatch& e, const PHLWINDOW& w) {
            const auto top = e.toplevel.lock();
            if (!top)
                return;
            const double least  = top->layoutMinSize().y;
            const double height = w->geometricBox(Desktop::View::IGeometric::GEOMETRIC_GOAL).h;
            const bool   grew   = topclamp::leastHeightGrew(std::exchange(e.leastHeight, least), least);
            const bool   again  = topclamp::grewToLeast(std::exchange(e.height, height), height, least);
            if (grew || again)
                gf::tiler::holdGrown(w);
        }

        // P9: a commit of the window's xdg surface. Every commit costs the entry's lookup (a scan of the watched windows), the
        // window's and its surfaces' weak-pointer locks, the frame read (a few comparisons) and the size and geometry
        // comparisons; the decoration is read again only when the frame answer changed (core CFrameEvidence) or the surface's
        // size or the window geometry changed since the last read (a client that switches its decorations).
        void onCommit(uint64_t key) {
            SWatch* e = watchOfKey(key);
            if (!e)
                return;
            const auto w       = e->window.lock();
            const auto surface = w ? w->resource() : nullptr;
            const auto xdg     = w ? gf::compat::xdgSurface(w) : nullptr;
            if (!surface || !xdg)
                return;
            onLeastHeight(*e, w);
            const CBox& geometry = xdg->m_current.geometry;
            const auto  read     = frameRead(titlebar::Rect{geometry.x, geometry.y, geometry.w, geometry.h}, surface->m_current.size.x, surface->m_current.size.y);
            // Zoomed or in full screen: a Whole read is a dropped shadow, not evidence against a frame (only asked when it matters).
            const bool sized   = read == FrameRead::Whole && e->frame.framed() && modeOf(w) != Fullscreen::FSMODE_NONE;
            const bool proved  = e->toldNormal && onNormalCommit(*e, w, read);
            const bool flipped = e->frame.onCommit(read, sized) || proved;
            dropGrowth(*e, w, read);
            if (flipped && e->frame.framed())
                rememberFramed(w);
            if (!flipped && surface->m_current.size == e->lastCommitSize && geometry == e->lastGeometry)
                return;
            e->lastCommitSize = surface->m_current.size;
            e->lastGeometry   = geometry;
            syncDecoration(*e, st().ready);
        }

        // The listeners hold the entry's key only and copy what they need from the entry when they run. A closure holding a
        // weak pointer of the window or its toplevel released that copy here, at the end of each listen() statement, while
        // `w` and `top` were still used: clang-analyzer-cplusplus.NewDelete (clang-tidy 23, rc7 Q1) followed that release
        // into a use after free. It was none (`w`, the caller's shared pointer, and `top` keep both objects alive for the
        // whole call, so the release never reached zero), but a closure without a counted pointer leaves nothing to follow.
        // The price is the entry's lookup, a scan of the watched windows, at every commit (onCommit).
        void watch(const PHLWINDOW& w, bool firstBuffer) {
            auto& s = st();
            std::erase_if(s.watches, [](const SWatch& e) { return e.window.expired() || e.toplevel.expired(); });
            const auto top = toplevelOf(w);
            if (!top || std::ranges::any_of(s.watches, [&w](const SWatch& e) { return e.window.lock() == w; }))
                return;
            const uint64_t key = addressOf(w);
            SWatch         e;
            e.key           = key;
            e.window        = w;
            e.toplevel      = top;
            e.wasFullscreen = modeOf(w) == Fullscreen::FSMODE_FULLSCREEN;
            // P9: the xdg_toplevel resource (the key of Hyprland's xdg-decoration map) and the client's decoration globals, read
            // once at the map: xdg-decoration objects exist before the first buffer, and the GTK 3 header bar's KDE request is
            // there at map (decorations.sh D7).
            e.toplevelResource = toplevelResource(top, true);
            const auto globals = decorationGlobalsOf(w);
            e.managerBound     = globals.kdeManager || globals.xdgManager;
            e.clientHasObject  = globals.object;
            e.chromium         = globals.xdgManager && chromiumEngine(gf::compat::pidOf(w));
            // P9 (R7-REQ-01): the frame read at the map decides at once, and a frame of the first buffer (window.open, not the
            // plugin's start over windows already mapped) is kept for the window's life (core CFrameEvidence).
            const auto mapped = frameReadOf(w);
            e.frame.atMap(mapped, firstBuffer, st().framedApps.contains(gf::compat::appClass(w)));
            if (mapped == FrameRead::Inside)
                rememberFramed(w);
            // P9: the decoration is read again when the window's frame answer changes or its surface commits a new size or window
            // geometry, not at every commit (review of 3ca47a4b: the request was read at every commit of every window; onCommit
            // says what an unchanged commit still costs); a client that switches later is read at that commit, or at
            // window.updateRules. The xdg surface's own commit event: it comes once the xdg surface took the commit's state (its
            // window geometry), which the surface's event may precede.
            if (const auto xdg = gf::compat::xdgSurface(w)) {
                e.commit = xdg->m_events.commit.listen([key] { guarded("client chrome commit", [key] { onCommit(key); }); });
                e.ack    = xdg->m_events.ack.listen([key](uint32_t serial) {
                    guarded("client chrome ack", [key, serial] { onAck(key, serial); });
                });
            }
            e.stateChanged = top->m_events.stateChanged.listen([key] {
                guarded("client chrome stateChanged", [key] {
                    if (const SWatch* mine = watchOfKey(key)) {
                        const PHLWINDOWREF             ref     = mine->window;
                        const WP<CXDGToplevelResource> weakTop = mine->toplevel;
                        onStateChanged(ref, weakTop);
                    }
                });
            });
            e.requestMove = top->m_events.requestMove.listen([key](const SXDGToplevelMoveRequest& /*request*/) {
                guarded("client chrome requestMove", [key] {
                    if (const SWatch* mine = watchOfKey(key)) {
                        const PHLWINDOWREF ref = mine->window;
                        onRequestMove(ref);
                    }
                });
            });
            s.watches.push_back(std::move(e));
            if (SWatch* mine = watchOfKey(key))
                syncDecoration(*mine, true);
            if (SWatch* mine = watchOfKey(key)) {
                onLeastHeight(*mine, w);
                tellCapabilities(*mine, isClientChrome(w), true);
                syncMaximize(*mine, ownsMaximizeOf(w));
                mine->asksFrame = firstBuffer && asksForFrame(globals.kdeManager, globals.xdgManager, globals.object, mine->frame.framed(), mapped);
            }
        }

        // window.close comes with the unmap. A toolkit that hides a window may keep its xdg_toplevel and map it again
        // later: one told minimize is told Hyprland's own capabilities first (the event only, see tellCapabilities), so
        // that an unload while it is hidden cannot leave it a minimize button nothing answers. Its next map watches it
        // again and tells it minimize again while the plugin runs. A toplevel already destroyed is not found: nothing sent
        // (Evince, Nautilus, Chromium and Obsidian destroy theirs before window.close: nested 2026-10-25).
        // P9: the client-chrome tag the plugin added goes (a window closing, the unload); a session rule's stays.
        void dropTag(SWatch& e) {
            const auto w = e.window.lock();
            if (!std::exchange(e.tagAdded, false) || !w || !w->m_ruleApplicator)
                return;
            w->m_ruleApplicator->m_tagKeeper.applyTag("-" + std::string{kTag}, false);
        }

        void forget(const PHLWINDOW& w) {
            for (auto& e : st().watches) {
                if (e.caps.minimizeTold && e.window.lock() == w)
                    tellCapabilities(e, false, false, false);
                if (e.window.lock() == w) {
                    syncMaximize(e, false); // a toolkit that maps the window again starts from Hyprland's own state
                    dropTag(e);             // and from its own negotiation (P9)
                }
            }
            std::erase_if(st().watches, [&w](const SWatch& e) {
                const auto mine = e.window.lock();
                return !mine || mine == w || e.toplevel.expired();
            });
        }

        // The topmost mapped window on a visible workspace whose surface box contains `pos` (the stacking order Hyprland
        // keeps); null when the pointer is on no window.
        PHLWINDOW windowUnder(const Vector2D& pos) {
            if (!Desktop::windowState())
                return nullptr;
            const auto& windows = Desktop::windowState()->windows();
            for (auto it = windows.rbegin(); it != windows.rend(); ++it) {
                const auto& w = *it;
                if (!w || !gf::compat::mapped(w) || w->isHidden() || !w->m_workspace || !gf::compat::workspaceVisible(w->m_workspace))
                    continue;
                if (w->getWindowMainSurfaceBox().containsPoint(pos))
                    return w;
            }
            return nullptr;
        }
    } // namespace

    bool isClientChrome(const PHLWINDOW& w) {
        return w && w->m_ruleApplicator && hasClientChromeTag(w->m_ruleApplicator->m_tagKeeper.getTags());
    }

    double bandOf(const PHLWINDOW& w) {
        return band(isClientChrome(w), gf::tiler::inSplit(w)); // a Split View member's bar is away (TL33, step 6e)
    }

    bool start() {
        auto& s = st();
        if (s.ready)
            return true;
        auto& bus = Event::bus();
        if (!bus)
            return false;
        auto& ev = bus->m_events.window;
        s.listeners.push_back(ev.open.listen([](const PHLWINDOW& w) { guarded("client chrome window.open", [&] { watch(w, true); }); }));
        s.listeners.push_back(ev.close.listen([](const PHLWINDOW& w) { guarded("client chrome window.close", [&] { forget(w); }); }));
        // The tag is a dynamic effect of the session rules: a rule change can make a window client chrome or not (P8).
        s.listeners.push_back(ev.updateRules.listen([](const PHLWINDOW& w) {
            guarded("client chrome window.updateRules", [&] {
                if (auto* e = watchOf(w))
                    syncDecoration(*e, st().ready); // P9: a rule change may have taken the session rule's tag away
                syncCapabilities(w);
            });
        }));
        s.listeners.push_back(ev.fullscreen.listen([](const PHLWINDOW& w) { guarded("client chrome window.fullscreen", [&] { onFullscreen(w); }); }));
        if (Desktop::windowState()) {
            for (const auto& w : Desktop::windowState()->windows()) {
                if (w && gf::compat::mapped(w))
                    watch(w, false); // already mapped: not its first buffer
            }
        }
        s.ready = true;
        return true;
    }

    void stop() {
        auto& s = st();
        // P8: every window told minimize is told Hyprland's own capabilities again before the bridge goes (C2: without the
        // plugin a client sees what Hyprland offers, and its minimize button greys again).
        for (auto& e : s.watches) {
            if (e.caps.minimizeTold)
                guarded("client chrome capabilities on stop", [&] { tellCapabilities(e, false, false); });
            guarded("client chrome maximize on stop", [&] { syncMaximize(e, false); }); // D78: Hyprland's own maximize again (C2)
            guarded("client chrome state on stop", [&] {
                if (const auto top = e.toplevel.lock(); top && top->m_owner.lock() && e.toldNormal)
                    top->setMaximized(true); // and its own word (C2)
            });
            guarded("client chrome tag on stop", [&] { dropTag(e); });                 // P9: only a session rule's tag stays (C2)
        }
        s.watches.clear();
        s.framedApps.clear();
        s.listeners.clear();
        s.press.reset();
        s.ready = false;
    }

    bool ready() {
        return st().ready;
    }

    void syncMaximizeAll() {
        for (auto& e : st().watches) {
            if (const auto w = e.window.lock())
                syncMaximize(e, ownsMaximizeOf(w));
        }
    }

    void beforePointerButton(bool pressed) {
        auto& s = st();
        if (!s.ready)
            return;
        if (!pressed) {
            s.press.reset();
            return;
        }
        s.press.reset();
        if (!g_pInputManager)
            return;
        const Vector2D pos = g_pInputManager->getMouseCoordsInternal();
        const auto     w   = windowUnder(pos);
        if (!w || !isClientChrome(w) || modeOf(w) != Fullscreen::FSMODE_MAXIMIZED)
            return;
        const CBox zoomed = w->geometricBox(Desktop::View::IGeometric::GEOMETRIC_GOAL);
        s.press           = ZoomedPress{.window = addressOf(w), .zoomed = titlebar::Rect{zoomed.x, zoomed.y, zoomed.w, zoomed.h}, .x = pos.x, .y = pos.y, .timeMs = nowMs()};
    }

} // namespace gf::chrome
