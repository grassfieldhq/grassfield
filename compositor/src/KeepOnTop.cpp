#include "KeepOnTop.hpp"

#include "DeferredFocus.hpp"
#include "HyprCompat.hpp"
#include "Ipc.hpp"
#include "Plugin.hpp"
#include "Stages.hpp"
#include "core/EventThrottle.hpp"
#include "core/KeepOnTop.hpp"
#include "core/Minimize.hpp"

#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/Window.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>

#include <algorithm>
#include <cstdint>
#include <optional>
#include <vector>

namespace gf::keepOnTop {

    namespace {
        constexpr events::Key kKeptEvent{.channel = events::Channel::Kept, .id = 0};
        // How far up a window's parents are followed (a client may chain them).
        constexpr int kMaxParents = 8;

        struct SState {
            std::vector<PHLWINDOWREF>        kept; // the first kept first
            std::vector<CHyprSignalListener> listeners;
            std::optional<uint64_t>          pointerLater; // doLater sequence of a pending pointer refresh (code of this library)
            bool                             running = false;
        };

        // Constructed on first use inside a guarded call (R13).
        SState& st() {
            static SState s;
            return s;
        }

        uint64_t idOf(const PHLWINDOW& w) {
            return reinterpret_cast<uintptr_t>(w.get());
        }

        bool isKept(const PHLWINDOW& w) {
            return std::ranges::any_of(st().kept, [&w](const PHLWINDOWREF& k) { return k.lock() == w; });
        }

        // Kept, or a dialog of a kept window.
        bool keptWithParents(PHLWINDOW w) {
            for (int i = 0; w && i < kMaxParents; ++i) {
                if (isKept(w))
                    return true;
                w = gf::compat::parentOf(w);
            }
            return false;
        }

        Fullscreen::eFullscreenMode modeOf(const PHLWINDOW& w) {
            const auto& fs = Fullscreen::controller();
            return fs ? fs->getFullscreenModes(w).internal : Fullscreen::FSMODE_NONE;
        }

        // The window under the cursor may have changed without a pointer motion: Hyprland's own focus logic runs again, out of the
        // frame (what Stages does after it blocks a window).
        void refreshPointerLater() {
            auto& s = st();
            if (s.pointerLater || !g_pEventLoopManager)
                return;
            s.pointerLater = g_pEventLoopManager->doLater([] {
                gf::guarded("keep on top pointer refresh", [] {
                    st().pointerLater.reset();
                    if (!g_pInputManager || !g_pSeatManager)
                        return;
                    g_pInputManager->simulateMouseMovement();
                    g_pSeatManager->sendPointerFrame();
                });
            });
        }

        // The windows of `ws`, bottom to top, as core raises() reads them. A pinned window is drawn above the others by Hyprland; one
        // that Stages draws in a strip, a hidden one and a zoomed one (it fills the work area) are nobody's to keep above. An X11
        // menu or tooltip (override-redirect) counts as a dialog even when its app names no parent: a kept window never covers it.
        std::vector<keep::Stacked> stackOf(const PHLWORKSPACE& ws) {
            std::vector<keep::Stacked> stack;
            for (const auto& w : Desktop::windowState()->windows()) {
                if (!w || w->m_workspace != ws || !gf::compat::mapped(w) || w->isHidden() || !gf::compat::isFloating(w) || gf::compat::pinned(w) || gf::stager::inStripStage(w))
                    continue;
                const bool kept = modeOf(w) == Fullscreen::FSMODE_NONE && keptWithParents(w);
                stack.push_back(keep::Stacked{.id = idOf(w), .kept = kept, .child = gf::compat::parentOf(w) || gf::compat::x11OverrideRedirect(w)});
            }
            return stack;
        }

        PHLWINDOW windowIn(const PHLWORKSPACE& ws, uint64_t id) {
            for (const auto& w : Desktop::windowState()->windows()) {
                if (w && w->m_workspace == ws && idOf(w) == id)
                    return w;
            }
            return nullptr;
        }

        // Puts the order of one workspace right. True when something was raised.
        bool settle(const PHLWORKSPACE& ws) {
            const auto& fs   = Fullscreen::controller();
            const auto  mode = fs ? fs->getFullscreenModes(ws).internal : Fullscreen::FSMODE_NONE;
            if (mode == Fullscreen::FSMODE_FULLSCREEN)
                return false; // never above a full-screen window
            const auto stack = stackOf(ws);
            auto       ids   = keep::raises(stack);
            // Over a zoomed window Hyprland draws only the windows it allows there, in a pass of their own: a zoom made since took that
            // from the kept ones, which were in their place already (a raise of the top window does nothing: lowered first).
            const bool hiddenByZoom = mode != Fullscreen::FSMODE_NONE && ids.empty() && std::ranges::any_of(stack, [&ws](const keep::Stacked& e) {
                                          const auto w = e.kept ? windowIn(ws, e.id) : nullptr;
                                          return w && !gf::compat::allowedOverFullscreen(w);
                                      });
            if (hiddenByZoom) {
                for (const auto& e : stack) {
                    if (e.kept)
                        ids.push_back(e.id);
                }
            }
            for (const auto id : ids) {
                const auto w = windowIn(ws, id);
                if (!w)
                    continue;
                if (hiddenByZoom)
                    Desktop::windowState()->lower(w);
                Desktop::windowState()->raise(w);
            }
            return !ids.empty();
        }

        void beforeFrame() {
            auto& s = st();
            if (s.kept.empty() || !Desktop::windowState())
                return;
            std::vector<PHLWORKSPACE> spaces;
            for (const auto& k : s.kept) {
                const auto w = k.lock();
                if (w && w->m_workspace && !gf::compat::isSpecial(w->m_workspace) && std::ranges::find(spaces, w->m_workspace) == spaces.end())
                    spaces.push_back(w->m_workspace);
            }
            bool raised = false;
            for (const auto& ws : spaces)
                raised = settle(ws) || raised;
            if (raised)
                refreshPointerLater();
        }

        void post() {
            std::vector<uint64_t> ids;
            for (const auto& k : st().kept) {
                if (const auto w = k.lock())
                    ids.push_back(idOf(w));
            }
            gf::ipc::postEvent(kKeptEvent, keep::keptJson(ids));
        }

        // A kept window went: closed, or unmapped by an app that hides to the tray (it comes back an ordinary one).
        void onGone(const PHLWINDOW& w) {
            if (std::erase_if(st().kept, [&w](const PHLWINDOWREF& k) { return k.expired() || k.lock() == w; }) > 0)
                post();
        }

        PHLWINDOW windowById(uint64_t id) {
            if (id == 0 || !Desktop::windowState())
                return nullptr;
            for (const auto& w : Desktop::windowState()->windows()) {
                if (w && idOf(w) == id && gf::compat::mapped(w))
                    return w;
            }
            return nullptr;
        }
    } // namespace

    bool start() {
        auto& s   = st();
        auto& bus = Event::bus();
        if (s.running)
            return true;
        if (!bus)
            return false;
        auto& ev = bus->m_events;
        s.listeners.push_back(ev.render.preChecks.listen([](const PHLMONITOR& /*m*/) { gf::guarded("keep on top frame", [] { beforeFrame(); }); }));
        s.listeners.push_back(ev.window.close.listen([](const PHLWINDOW& w) { gf::guarded("keep on top window.close", [&] { onGone(w); }); }));
        s.running = true;
        return true;
    }

    void stop() {
        auto& s   = st();
        s.running = false;
        s.listeners.clear();
        if (s.pointerLater) {
            if (g_pEventLoopManager)
                g_pEventLoopManager->removeDoLater(*s.pointerLater);
            s.pointerLater.reset();
        }
        s.kept.clear();
    }

    bool ready() {
        return st().running;
    }

    void request(std::string_view address, std::string_view what) {
        auto&      s   = st();
        const auto req = keep::parseRequest(what);
        if (!s.running || !req) {
            logRequest(Log::WARN, "keep: rejected: invalid arguments");
            return;
        }
        if (*req == keep::Request::State) {
            post();
            return;
        }
        if (gf::deferredFocus::sessionLocked()) {
            logRequest(Log::INFO, "keep: refused: the session is locked");
            return;
        }
        const auto w = windowById(minimize::parseAddress(address).value_or(0));
        if (!w || gf::compat::x11OverrideRedirect(w)) {
            logRequest(Log::WARN, "keep: rejected: not a live window");
            post(); // the shell's row follows what is
            return;
        }
        const bool was = isKept(w);
        const bool on  = *req == keep::Request::Toggle ? !was : *req == keep::Request::On;
        if (on == was) {
            post();
            return;
        }
        if (on && s.kept.size() >= keep::kMaxKept) {
            logRequest(Log::WARN, "keep: refused: {} windows are kept already", s.kept.size());
            post();
            return;
        }
        if (on)
            s.kept.emplace_back(w);
        else
            std::erase_if(s.kept, [&w](const PHLWINDOWREF& k) { return k.expired() || k.lock() == w; });
        logRequest(Log::INFO, "keep: {:x} {}", idOf(w), on ? "stays on top" : "is an ordinary window again");
        if (on && w->m_workspace && !gf::compat::isSpecial(w->m_workspace) && settle(w->m_workspace))
            refreshPointerLater();
        post();
    }

} // namespace gf::keepOnTop
