// grassfield-compositor: Hyprland plugin entry points (master-prompt §5.6, R13).
//
// Load ONLY into the nested dev instance (scripts/dev/nested-up.sh). On a Hyprland/plugin ABI
// mismatch the plugin refuses to hook anything and notifies once; the shell then falls back to
// its degraded mode because no `grassfield` capabilities event is ever posted.

#include "AppmenuServer.hpp"
#include "CapturePrivacy.hpp"
#include "ClientChrome.hpp"
#include "CapturePointer.hpp"
#include "CursorRefresh.hpp"
#include "DragEnter.hpp"
#include "DragIcon.hpp"
#include "KeepOnTop.hpp"
#include "DesktopFocus.hpp"
#include "FrameProbe.hpp"
#include "Ipc.hpp"
#include "LayerPointer.hpp"
#include "Minimize.hpp"
#include "MonitorPresented.hpp"
#include "StickyKeys.hpp"
#include "MonitorReapply.hpp"
#include "Overview.hpp"
#include "OverviewFocus.hpp"
#include "Plugin.hpp"
#include "DropDraw.hpp"
#include "Sprout.hpp"
#include "PresentationPointer.hpp"
#include "Stages.hpp"
#include "Tiling.hpp"
#include "Titlebar.hpp"
#include "TopClamp.hpp"
#include "ToplevelDrag.hpp"
#include "WindowRim.hpp"
#include "WindowShadow.hpp"
#include "core/Instances.hpp"
#include "core/Notices.hpp"

#include <hyprland/src/desktop/state/WindowState.hpp>
#include "HyprCompat.hpp"
#include <hyprland/src/devices/IKeyboard.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/helpers/Color.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/plugins/PluginSystem.hpp>
#include <hyprland/src/render/decorations/DecorationPositioner.hpp>

#include <dlfcn.h>

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <optional>
#include <string>
#include <vector>

namespace gf {
    SPluginState& state() {
        static SPluginState s;
        return s;
    }

    void forgetRegisteredDecoration(IHyprWindowDecoration* deco) noexcept {
        guarded("forgetRegisteredDecoration", [deco] {
            if (!g_pPluginSystem || !state().handle)
                return;
            if (auto* plugin = g_pPluginSystem->getPluginByHandle(state().handle))
                std::erase(plugin->m_registeredDecorations, deco);
        });
    }
} // namespace gf

namespace {
    using gf::state;

    CGrassfieldTitlebar* titlebarFor(const PHLWINDOW& w) {
        if (!w)
            return nullptr;
        for (auto* deco : state().titlebars) {
            if (deco->window() == w)
                return deco;
        }
        return nullptr;
    }

    bool hasRim(const PHLWINDOW& w) {
        return w && std::ranges::any_of(state().rims, [&w](const CGrassfieldRim* deco) { return deco->window() == w; });
    }

    bool hasShadow(const PHLWINDOW& w) {
        return w && std::ranges::any_of(state().shadows, [&w](const CGrassfieldShadow* deco) { return deco->window() == w; });
    }

    // Every mapped window gets the plugin's titlebar (shown or not, CGrassfieldTitlebar::shouldShow), its rim (drawn in
    // the dark appearance only, core/WindowRim.hpp) and its shadow (the key window's or the reduced one, ADR-0076).
    void decorate(const PHLWINDOW& w) {
        if (!w || !gf::compat::mapped(w))
            return;
        if (!titlebarFor(w) && !HyprlandAPI::addWindowDecoration(state().handle, w, gf::compat::makeDecoration<CGrassfieldTitlebar>(w)))
            gf::log(Log::WARN, "addWindowDecoration failed for window {:x}", reinterpret_cast<uintptr_t>(w.get()));
        if (!hasRim(w) && !HyprlandAPI::addWindowDecoration(state().handle, w, gf::compat::makeDecoration<CGrassfieldRim>(w)))
            gf::log(Log::WARN, "addWindowDecoration (rim) failed for window {:x}", reinterpret_cast<uintptr_t>(w.get()));
        if (!hasShadow(w) && !HyprlandAPI::addWindowDecoration(state().handle, w, gf::compat::makeDecoration<CGrassfieldShadow>(w)))
            gf::log(Log::WARN, "addWindowDecoration (shadow) failed for window {:x}", reinterpret_cast<uintptr_t>(w.get()));
    }

    void refreshFor(const PHLWINDOW& w) {
        if (auto* deco = titlebarFor(w))
            deco->refresh();
    }

    void registerListeners() {
        auto& bus = Event::bus();
        if (!bus)
            throw std::runtime_error("event bus unavailable");

        auto& ev = bus->m_events;
        auto& l  = state().listeners;

        l.push_back(ev.window.open.listen([](const PHLWINDOW& w) { gf::guarded("window.open", [&] { decorate(w); }); }));
        l.push_back(ev.window.floating.listen([](const PHLWINDOW& w) { gf::guarded("window.floating", [&] { refreshFor(w); }); }));
        l.push_back(ev.window.fullscreen.listen([](const PHLWINDOW& w) { gf::guarded("window.fullscreen", [&] { refreshFor(w); }); }));
        l.push_back(ev.window.updateRules.listen([](const PHLWINDOW& w) { gf::guarded("window.updateRules", [&] { refreshFor(w); }); }));
        l.push_back(ev.window.active.listen([](const PHLWINDOW& w, Desktop::eFocusReason /*reason*/) {
            CGrassfieldTitlebar::onActiveWindowChanged(w);
            CGrassfieldRim::onActiveWindowChanged(w);
            CGrassfieldShadow::onActiveWindowChanged(w);
        }));
        l.push_back(ev.window.title.listen([](const PHLWINDOW& w) {
            gf::guarded("window.title", [&] {
                if (auto* deco = titlebarFor(w))
                    deco->onTitleChanged();
            });
        }));
        l.push_back(ev.input.mouse.move.listen([](Vector2D /*pos*/, Event::SCallbackInfo& /*info*/) {
            // The first motion of one of Hyprland's drags: the window's box before it moved (FR56).
            gf::guarded("top clamp motion", [] { gf::topClamp::beforePointerMotion(); });
            // One of Hyprland's resizes of a tiled window keeps its record (Resizing); one of its moves shows the tiling preview
            // and takes a tiled window out of its tile at its size from before (tiling.md TL10, TL16).
            gf::guarded("tiling motion", [] { gf::tiler::beforePointerMotion(); });
            // A drag of a shared edge's handle holds the pointer (TL30): no titlebar hover or press tracking meanwhile (the
            // press was the plugin's, so Hyprland counts no held button).
            if (!gf::tiler::edgeOwnsPointer())
                CGrassfieldTitlebar::onGlobalMouseMove();
            // Whether the pointer is being shaken, for the shell's Find Pointer (only while it asked: core/PointerShake.hpp).
            gf::guarded("presentation motion", [] { gf::presentation::beforePointerMotion(); });
        }));
        // The zoom light's hover starts over across the session lock (tiling.md TL22, D24; integrator nested rerun of 25e757c).
        if (g_pSessionLockManager) {
            l.push_back(g_pSessionLockManager->m_events.lock.listen([] { CGrassfieldTitlebar::onSessionLock(true); }));
            l.push_back(g_pSessionLockManager->m_events.unlock.listen([] { CGrassfieldTitlebar::onSessionLock(false); }));
        }
        // Button events are observed, never cancelled (FR13): Hyprland must process every release to keep
        // its held-button state, which pins pointer focus while a button is down. Stages first: a pointer focus
        // left on a strip window (input blocked, no motion since) moves to the surface under the cursor before
        // anything else sees the press (R13 review of 46b3e9b). Two exceptions: a press on the revealed titlebar of a
        // full-screen window and the release of that press are cancelled together (ADR-0015 P6), and so are a press on a
        // shared edge's handle and its release (tiling.md TL30): Hyprland returns before its held-button state for a
        // cancelled event, so the pair leaves it unchanged.
        // Whether the person is typing (core/Typing.hpp): asked by the session's Lua when an application wants the front
        // (hl.plugin.grassfield.typing; config/hypr/grassfield/attention.lua). Only the moment and the kind of the latest keys are kept.
        l.push_back(ev.input.keyboard.key.listen([](IKeyboard::SKeyEvent e, Event::SCallbackInfo& info) {
            gf::keyPath("typing", [](const IKeyboard::SKeyEvent& key, Event::SCallbackInfo& /*info*/) {
                constexpr auto kCommand = gf::compat::kModSuper | gf::compat::kModCtrl | gf::compat::kModAlt;
                if (key.state == WL_KEYBOARD_KEY_STATE_PRESSED)
                    state().typing.key(key.keycode, (gf::compat::heldModifiers() & kCommand) != 0, gf::monotonicMs());
            }, e, info);
        }));
        l.push_back(ev.input.touch.down.listen([](const ITouch::SDownEvent& /*e*/, Event::SCallbackInfo& /*info*/) { state().typing.click(); }));
        l.push_back(ev.input.mouse.button.listen([](IPointer::SButtonEvent e, Event::SCallbackInfo& info) {
            if (e.state == WL_POINTER_BUTTON_STATE_PRESSED)
                state().typing.click();
            // A shell layer mapped or took the keyboard under the resting pointer and its pointer focus is not refreshed yet
            // (a button was held, no pointer device, or the press came in the same event loop pass): a press is delivered
            // at the right place, a release schedules the refresh after Hyprland handled it (FR51).
            gf::guarded("layer pointer press", [&] { gf::layerPointer::beforePointerButton(e.state == WL_POINTER_BUTTON_STATE_PRESSED); });
            // A drag let go as it enters a window is dropped where the pointer is, not at the window's middle.
            gf::guarded("drag enter release", [&] { gf::dragEnter::beforePointerButton(e.state == WL_POINTER_BUTTON_STATE_PRESSED); });
            // Where a press happened, for the shell's Show Clicks (only while it asked: core/PointerClicks.hpp).
            gf::guarded("presentation press", [&] { gf::presentation::beforePointerButton(e.state == WL_POINTER_BUTTON_STATE_PRESSED); });
            gf::guarded("stages pointer guard", [&] { gf::stager::beforePointerButton(e.state == WL_POINTER_BUTTON_STATE_PRESSED); });
            // A press after an overview focus request wins over the target the shell named (recorded only).
            gf::guarded("overview focus press", [&] { gf::overviewFocus::beforePointerButton(e.state == WL_POINTER_BUTTON_STATE_PRESSED); });
            // A press on a zoomed window that draws its own chrome, recorded while it is still zoomed: the app's move request
            // that may follow takes it out of the zoom under the pointer (ADR-0015 P4).
            gf::guarded("client chrome press", [&] { gf::chrome::beforePointerButton(e.state == WL_POINTER_BUTTON_STATE_PRESSED); });
            // The release that ends one of Hyprland's own moves or resizes (an app's move request, a mouse binding): the
            // window's titlebar is held below the menu bar once Hyprland ended the drag.
            gf::guarded("top clamp release", [&] { gf::topClamp::beforePointerButton(e.state == WL_POINTER_BUTTON_STATE_PRESSED); });
            // After the top clamp's (its callback runs first): a resize of a tiled window ends with the box it left; a move
            // released over the place shown tiles there (the top clamp skipped); a double-click on a resize border extends the
            // window's sides (tiling.md TL16, TL20). The second exception to FR13: a plain left press on a shared edge's
            // handle and the release of that press are the plugin's drag (TL30), cancelled together like P6's.
            bool edge = false;
            gf::guarded("tiling button", [&] { edge = gf::tiler::beforePointerButton(e.button, e.state == WL_POINTER_BUTTON_STATE_PRESSED, e.timeMs); });
            if (edge) {
                info.cancelled = true;
                return;
            }
            CGrassfieldTitlebar::onGlobalMouseButton(e);
            if (CGrassfieldTitlebar::onRevealedBarButton(e))
                info.cancelled = true;
        }));
        // A finger on a titlebar (CIO-06): Hyprland offers touches to no decoration, so a down on a shown bar, and that finger's
        // motion, up and cancel, are the titlebar's and cancelled (no client saw the down).
        l.push_back(ev.input.touch.down.listen([](const ITouch::SDownEvent& e, Event::SCallbackInfo& info) {
            if (CGrassfieldTitlebar::onTouchDown(e))
                info.cancelled = true;
        }));
        l.push_back(ev.input.touch.motion.listen([](ITouch::SMotionEvent e, Event::SCallbackInfo& info) {
            if (CGrassfieldTitlebar::onTouchMotion(e))
                info.cancelled = true;
        }));
        l.push_back(ev.input.touch.up.listen([](ITouch::SUpEvent e, Event::SCallbackInfo& info) {
            if (CGrassfieldTitlebar::onTouchUp(e))
                info.cancelled = true;
        }));
        l.push_back(ev.input.touch.cancel.listen([](ITouch::SCancelEvent e, Event::SCallbackInfo& info) {
            if (CGrassfieldTitlebar::onTouchCancel(e))
                info.cancelled = true;
        }));
        // The revealed titlebar of a full-screen window: Hyprland draws no decoration in full screen (P6).
        l.push_back(gf::compat::onRenderStage([](eRenderStage stage, gf::compat::RenderContext* ctx) {
            gf::compat::noteWindowRender(stage, ctx);
            if (stage == RENDER_POST_WINDOWS && ctx)
                CGrassfieldTitlebar::drawRevealed();
        }));
        // Keys are observed: Alt changes the zoom glyph of the hovered lights (ADR-0015 P6) and the place of a drag, Shift shows the
        // zones (tiling.md TL17, TL18, TL39). One is cancelled: the Esc that sends the Layout Strip back up during a drag (TL40).
        l.push_back(ev.input.keyboard.key.listen([](IKeyboard::SKeyEvent e, Event::SCallbackInfo& info) {
            gf::keyPath("titlebar key", [](const IKeyboard::SKeyEvent& /*e*/, Event::SCallbackInfo& /*info*/) { CGrassfieldTitlebar::onKey(); }, e, info);
            gf::keyPath("tiling key", [](const IKeyboard::SKeyEvent& key, Event::SCallbackInfo& callback) {
                if (gf::tiler::onKey(key.keycode, key.state == WL_KEYBOARD_KEY_STATE_PRESSED))
                    callback.cancelled = true;
            }, e, info);
        }));
    }

    // The window whose m_windowDecorations owns `deco` (normally its own window, `hint`; scanned as a fallback).
    PHLWINDOW ownerOf(const IHyprWindowDecoration* deco, const PHLWINDOW& hint) {
        const auto owns = [deco](const PHLWINDOW& w) {
            return w && gf::compat::ownsDecoration(w, deco);
        };
        if (owns(hint))
            return hint;
        for (const auto& w : Desktop::windowState()->windows()) {
            if (owns(w))
                return w;
        }
        return nullptr;
    }

    // Destroys one of the plugin's decorations (a titlebar or a rim) now, whatever its window's state (HyprCompat.hpp
    // destroyDecorationNow: HyprlandAPI::removeWindowDecoration only queues the removal in 0.56).
    bool destroyNow(IHyprWindowDecoration* deco, const PHLWINDOW& hint) {
        const auto w = ownerOf(deco, hint);
        return w && gf::compat::destroyDecorationNow(w, deco);
    }

    // Removes every decoration of one kind (`live`: state().titlebars or state().rims, which each decoration leaves in its
    // destructor).
    template <typename Deco>
    void removeAll(const std::vector<Deco*>& live, const char* what) {
        // Visible windows: Hyprland's own removal path, which also lays the window out again without the
        // decoration. It destroys the decoration synchronously for a mapped, visible window.
        for (auto* deco : std::vector(live)) { // copy: removal destroys entries
            const auto w = deco->window();
            if (w && gf::compat::mapped(w) && !w->isHidden())
                HyprlandAPI::removeWindowDecoration(state().handle, deco);
        }

        // Everything left (unmapped or hidden windows): destroy directly, so that no object of this library
        // outlives dlclose.
        size_t direct = 0;
        for (auto* deco : std::vector(live)) {
            if (destroyNow(deco, deco->window()))
                ++direct;
            else
                gf::log(Log::ERR, "{} {:x} has no owning window; cannot destroy it before unload", what, reinterpret_cast<uintptr_t>(deco));
        }
        if (direct > 0)
            gf::log(Log::INFO, "destroyed {} {}(s) of unmapped or hidden windows directly", direct, what);
    }

    void removeAllTitlebars() {
        CGrassfieldTitlebar::cancelPointerGrab();
        removeAll(state().titlebars, "titlebar");
    }

    // The rims go with the plugin (gate C2): where each was is drawn again first, so that none stays on screen.
    void removeAllRims() {
        for (auto* deco : state().rims)
            deco->damageEntire();
        removeAll(state().rims, "rim");
    }

    // The shadows go with the plugin (gate C2): each gives the window back to Hyprland's own drop shadow (its no_shadow at the
    // set-prop priority cleared) and damages where it was drawn, before it is removed.
    void removeAllShadows() {
        for (auto* deco : state().shadows)
            deco->release();
        removeAll(state().shadows, "shadow");
    }

    void teardown() {
        auto& s = state();
        // Each step on its own: a failure in one must not skip the others (a Lua function registered
        // after unload would point into the unloaded library).
        const auto step = [](const char* what, auto&& fn) {
            try {
                fn();
            } catch (const std::exception& e) {
                gf::log(Log::ERR, "teardown: {} failed: {}", what, e.what());
            } catch (...) {
                gf::log(Log::ERR, "teardown: {} failed with an unknown exception", what);
            }
        };
        step("listeners", [&] { s.listeners.clear(); });
        step("top clamp", [] { gf::topClamp::stop(); });     // the clamp scheduled after a drag removed (its callback is in this library)
        step("client chrome", [] { gf::chrome::stop(); });   // per-window toplevel listeners removed
        step("frame probe", [] { gf::frameProbe::stop(); }); // presentation listeners removed
        step("capture privacy", [] { gf::capturePrivacy::stop(); }); // render.pre and screen-share listeners and the 1 s end-check timer removed
        step("desktop focus", [] { gf::desktopFocus::stop(); }); // no press or commit may reach the policy any more
        step("minimizer", [] { gf::minimizer::stop(); }); // before the Lua entry points go: animations complete, snapshots dropped
        step("overview", [] { gf::overviewer::stop(); });   // every window back to normal rendering, transformers detached
        step("stages", [] { gf::stager::stop(); });          // strip windows shown normally, input unblocked, transformers detached
        step("sprout", [] { gf::sprouter::stop(); });        // growing windows shown normally, transformers detached
        step("drop", [] { gf::dropper::stop(); });           // after both that draw drops: no element queued, the GL objects gone
        step("overview focus", [] { gf::overviewFocus::stop(); }); // a waiting request ends "unavailable"; watches and timer removed
        step("toplevel drag", [] { gf::toplevelDrag::stop(); });   // before tiling: its preview goes; logger, listeners and global removed
        step("tiling", [] { gf::tiler::stop(); });                 // records forgotten, its callback removed, "unavailable" posted
        step("keep on top", [] { gf::keepOnTop::stop(); });       // no order kept any more; frame listener and callback removed
        step("cursor refresh", [] { gf::cursorRefresh::stop(); }); // trailing-refresh timer removed (its callback is in this library)
        step("drag picture", [] { gf::dragIcon::stop(); });         // surface listeners removed (their callbacks are in this library)
        step("drag enter", [] { gf::dragEnter::stop(); });         // seat listener and event-loop callback removed
        step("layer pointer", [] { gf::layerPointer::stop(); });   // layer listener and event-loop callback removed
        step("presentation pointer", [] { gf::presentation::stop(); }); // every report off
        step("monitors reapply", [] { gf::monitorReapply::stop(); }); // a reapply still scheduled dropped (its callback is in this library)
        step("capture pointer", [] { gf::capturePointer::stop(); }); // the camera pointer gone, the layer listener removed
        step("monitor presented", [] { gf::monitorPresented::stop(); }); // per-monitor present, DPMS and mode listeners removed
        step("sticky keys", [] { gf::stickyKeys::stop(); }); // key listener and event-loop callback removed
        step("appmenu", [] { gf::appmenuServer::stop(); }); // no wl_resource may point into this library after dlclose
        step("events", [] { gf::ipc::stopEvents(); });      // after the appmenu clears: waiting events posted, timer removed
        step("ipc", [] { gf::ipc::unregisterAll(); });
        step("rims", [] { removeAllRims(); }); // before the titlebars: a rim's frame (its damage) still has the bar's band
        step("shadows", [] { removeAllShadows(); }); // before the titlebars too, for the same reason
        step("titlebars", [] { removeAllTitlebars(); });
        // Hyprland keeps an unloaded plugin's library mapped ("this library stays in memory"): a reload finds these
        // statics as they were. The appearance (and whether the shell has said it) and the rims' globals start over, so a
        // reload in a session turned light draws no dark rim before the shell's push (FR57, gate C2).
        step("appearance", [&s] { s.appearance.reset(); });
        step("capsule", [&s] {
            s.controlsRight = false;
            s.accent        = gf::titlebar::AccentColors{};
        });
        step("rim globals", [] { CGrassfieldRim::resetGlobals(); });
        step("withdraw", [] { gf::ipc::postWithdrawn(); }); // last: the shell drops every feature and uses its fallbacks
        s.active = false;
    }

    void notify(const std::string& text, const CHyprColor& color, float timeMs = 8000.F) {
        if (state().handle)
            HyprlandAPI::addNotification(state().handle, text, color, timeMs);
    }

    // A notice in the session's language (GF-067: core/Notices.hpp, French or English in gettext's order).
    void notify(gf::notices::Notice notice, const CHyprColor& color, float timeMs = 8000.F) {
        // NOLINTNEXTLINE(concurrency-mt-unsafe): read once on Hyprland's main thread, nothing in the plugin sets the environment
        const auto lang =
            gf::notices::languageFrom(std::getenv("LANGUAGE"), std::getenv("LC_ALL"), std::getenv("LC_MESSAGES"), std::getenv("LANG"));
        notify(std::string{gf::notices::text(notice, lang)}, color, timeMs);
    }

    // The path of another active instance of this plugin in Hyprland's list (core/Instances.hpp), or nullopt. Each library
    // is asked through its own exported grassfield_compositor_active (dlsym on its handle finds that library's definition, not
    // this one's); a build without it is judged by its description.
    std::optional<std::string> otherActiveInstance(HANDLE self) {
        if (!g_pPluginSystem)
            return std::nullopt;
        const auto                           plugins = g_pPluginSystem->getAllPlugins();
        std::vector<gf::instances::SLoaded> loaded;
        loaded.reserve(plugins.size());
        for (const auto* p : plugins) {
            gf::instances::SLoaded entry{.name = p ? std::string_view{p->m_name} : std::string_view{}, .description = p ? std::string_view{p->m_description} : std::string_view{},
                                         .self = !p || p->m_handle == self, .active = std::nullopt};
            if (!entry.self && entry.name == gf::kPluginName && p->m_handle) {
                using FActive = int (*)();
                if (auto* fn = reinterpret_cast<FActive>(dlsym(p->m_handle, gf::instances::kActiveSymbol)))
                    entry.active = fn() != 0;
            }
            loaded.push_back(entry);
        }
        const auto i = gf::instances::otherActive(loaded, gf::kPluginName);
        if (!i)
            return std::nullopt;
        return plugins[*i]->m_path;
    }
} // namespace

// Asked by another copy of this plugin at its PLUGIN_INIT (core/Instances.hpp kActiveSymbol): 1 while this one is active.
APICALL EXPORT int grassfield_compositor_active() {
    return gf::state().active ? 1 : 0;
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    auto& s  = state();
    s.handle = handle;

    PLUGIN_DESCRIPTION_INFO info{.name = gf::kPluginName, .description = "Grassfield titlebars, minimize, appmenu, overview, overview focus, desktop focus, Stages, cursor refresh, layer pointer focus and shell IPC (gfc/1)", .author = "Grassfield", .version = gf::kPluginVersion};

    const std::string serverHash = __hyprland_api_get_hash();
    const std::string clientHash = __hyprland_api_get_client_hash();
    if (serverHash != clientHash) {
        // Refuse cleanly: nothing is hooked, so the session keeps Hyprland's defaults (C2).
        gf::log(Log::ERR, "ABI mismatch: Hyprland {} vs plugin built for {}; plugin inactive", serverHash, clientHash);
        // The degraded-mode notice (audit GF-033): what is off and how to get it back. The session normally never loads a
        // build stamped for another Hyprland (ADR-0009 "Amendment 2026-10-23", config/hypr/grassfield/compositor.lua);
        // this shows when one is loaded anyway (by hand, or a stamp that lies).
        notify(gf::notices::Notice::AbiMismatch, CHyprColor{1.F, 0.35F, 0.3F, 1.F}, 30000.F);
        info.description += " [inactive: Hyprland version mismatch]";
        return info;
    }

    // One instance per Hyprland (audit 2026-11-30, G5): a second copy at another path refuses itself before anything is hooked
    // (core/Instances.hpp). After the ABI check: Hyprland's plugin list is read through its headers.
    std::optional<std::string> other;
    gf::guarded("PLUGIN_INIT instance check", [&] { other = otherActiveInstance(handle); });
    if (other) {
        gf::log(Log::ERR, "another instance of {} is active in this Hyprland (loaded from {}): this copy stays inactive", gf::kPluginName, *other);
        notify(gf::notices::Notice::Duplicate, CHyprColor{1.F, 0.35F, 0.3F, 1.F}, 15000.F);
        info.description += " [inactive: already loaded]";
        return info;
    }

    const bool ok = gf::guarded("PLUGIN_INIT", [&] {
        gf::ipc::startEvents(); // before anything can post (spec FR24)
        registerListeners();
        // SEC-01, before anything draws a window's pixels: without its listeners the content of a window hidden from captures
        // is never drawn outside Hyprland's black box (core/CapturePrivacy.hpp). Not a capability: nothing to advertise.
        bool capturePrivacyOk = false;
        gf::guarded("capture privacy start", [&] { capturePrivacyOk = gf::capturePrivacy::start(); });
        if (!capturePrivacyOk)
            gf::log(Log::WARN, "capture privacy listeners failed to register; protected windows' content stays inside their box");
        if (!gf::minimizer::start())
            gf::log(Log::WARN, "minimize render hooks failed to register; minimize not advertised");
        // Optional feature: a failure here only drops overview from the capabilities (the shell keeps thumbnails).
        bool overviewOk = false;
        gf::guarded("overview start", [&] { overviewOk = gf::overviewer::start(); });
        if (!overviewOk) {
            gf::guarded("overview rollback", [] { gf::overviewer::stop(); });
            gf::log(Log::WARN, "overview hooks failed to register; overview not advertised");
        }
        // Optional feature: a failure here only drops appmenu from the capabilities (the shell keeps T0 menus).
        bool appmenuOk = false;
        gf::guarded("appmenu start", [&] { appmenuOk = gf::appmenuServer::start(); });
        if (!appmenuOk) {
            gf::guarded("appmenu rollback", [] { gf::appmenuServer::stop(); });
            gf::log(Log::WARN, "appmenu global failed to start; appmenu not advertised");
        }
        // Optional feature: without it the shell keeps its own desktop focus workarounds and no file-changing desktop keys.
        bool desktopFocusOk = false;
        gf::guarded("desktop focus start", [&] { desktopFocusOk = gf::desktopFocus::start(); });
        if (!desktopFocusOk) {
            gf::guarded("desktop focus rollback", [] { gf::desktopFocus::stop(); });
            gf::log(Log::WARN, "desktop focus listeners failed to register; desktop-focus not advertised");
        }
        // Optional feature behind a flag (off at load; the shell pushes Settings windows.stages): without it the shell sends
        // no Stages flag and no Stages operation.
        bool stagesOk = false;
        gf::guarded("stages start", [&] { stagesOk = gf::stager::start(); });
        if (!stagesOk) {
            gf::guarded("stages rollback", [] { gf::stager::stop(); });
            gf::log(Log::WARN, "stages listeners failed to register; stages-available not advertised");
        }
        // Optional feature: without it the shell restores the focus after the Overview itself (checks and retries).
        bool overviewFocusOk = false;
        gf::guarded("overview focus start", [&] { overviewFocusOk = gf::overviewFocus::start(); });
        if (!overviewFocusOk) {
            gf::guarded("overview focus rollback", [] { gf::overviewFocus::stop(); });
            gf::log(Log::WARN, "overview focus listeners failed to register; overview-focus not advertised");
        }
        // Optional feature: without it the shell sends no refresh and a new pointer size shows at the next shape change.
        bool keepOnTopOk = false;
        gf::guarded("keep on top start", [&] { keepOnTopOk = gf::keepOnTop::start(); });
        if (!keepOnTopOk) {
            gf::guarded("keep on top rollback", [] { gf::keepOnTop::stop(); });
            gf::log(Log::WARN, "no frame events for Keep on Top; keep-on-top not advertised");
        }

        bool cursorRefreshOk = false;
        gf::guarded("cursor refresh start", [&] { cursorRefreshOk = gf::cursorRefresh::start(); });
        if (!cursorRefreshOk) {
            gf::guarded("cursor refresh rollback", [] { gf::cursorRefresh::stop(); });
            gf::log(Log::WARN, "no renderer for the cursor refresh; cursor-refresh not advertised");
        }
        // Without it the picture of a drag is drawn beside the pointer, as Hyprland does. Not a capability: nothing to advertise.
        bool dragIconOk = false;
        gf::guarded("drag picture start", [&] { dragIconOk = gf::dragIcon::start(); });
        if (!dragIconOk)
            gf::log(Log::WARN, "drag picture listener failed to register; drag pictures are drawn as Hyprland does");
        // Without it a drag that enters a window is at its middle until the pointer moves, as Hyprland says. Not a capability either.
        bool dragEnterOk = false;
        gf::guarded("drag enter start", [&] { dragEnterOk = gf::dragEnter::start(); });
        if (!dragEnterOk)
            gf::log(Log::WARN, "drag enter listener failed to register; a drag enters a window at its middle, as Hyprland says");
        // Optional feature: without it a click without motion after a shell layer mapped may miss it (Hyprland 0.56.2, FR51).
        bool layerPointerOk = false;
        gf::guarded("layer pointer start", [&] { layerPointerOk = gf::layerPointer::start(); });
        if (!layerPointerOk) {
            gf::guarded("layer pointer rollback", [] { gf::layerPointer::stop(); });
            gf::log(Log::WARN, "layer pointer listener failed to register; layer-pointer not advertised");
        }
        // Optional feature: without it windows that draw their own chrome still get no titlebar (P1 needs no listener), but
        // their minimize light and zoomed drag are not bridged and client-chrome is not advertised (the shell's Overview
        // then keeps the titlebar band above them).
        bool clientChromeOk = false;
        gf::guarded("client chrome start", [&] { clientChromeOk = gf::chrome::start(); });
        if (!clientChromeOk) {
            gf::guarded("client chrome rollback", [] { gf::chrome::stop(); });
            gf::log(Log::WARN, "client chrome listeners failed to register; client-chrome not advertised");
        }
        // Optional feature (ADR-0006 P3): presented-frame timestamps; without it frame-times is not advertised.
        bool frameProbeOk = false;
        gf::guarded("frame probe start", [&] { frameProbeOk = gf::frameProbe::start(); });
        if (!frameProbeOk) {
            gf::guarded("frame probe rollback", [] { gf::frameProbe::stop(); });
            gf::log(Log::WARN, "frame probe listeners failed to register; frame-times not advertised");
        }
        // The titlebar never goes under the menu bar: the plugin's own titlebar drags and the end of Hyprland's drags.
        gf::guarded("top clamp start", [] { gf::topClamp::start(); });
        // Optional feature: without its listeners the tile records only follow the windows' boxes and tiling-arrange is not
        // advertised (tile and the titlebar drag still tile). Before registerAll: arrange registers only when this is ready.
        bool tilingOk = false;
        gf::guarded("tiling start", [&] { tilingOk = gf::tiler::start(); });
        if (!tilingOk) {
            gf::guarded("tiling rollback", [] { gf::tiler::stop(); });
            gf::log(Log::WARN, "tiling listeners failed to register; tiling-arrange not advertised");
        }
        // Optional feature (ADR-0036 amendment 2026-11-08, URR-030): without it no xdg_toplevel_drag_manager_v1 is advertised and a
        // browser tab torn off stays where it came off, as before.
        bool toplevelDragOk = false;
        gf::guarded("toplevel drag start", [&] { toplevelDragOk = gf::toplevelDrag::start(); });
        if (!toplevelDragOk) {
            gf::guarded("toplevel drag rollback", [] { gf::toplevelDrag::stop(); });
            gf::log(Log::WARN, "toplevel drag global failed to start; toplevel-drag not advertised");
        }
        // Optional feature (audit 2026-11-30, 2.1-2.3): without it monitor-reapply is not advertised and the shell recovers a
        // black output with Hyprland's own commands. Before registerAll: the verb registers only when this is ready.
        bool monitorReapplyOk = false;
        gf::guarded("monitors reapply start", [&] { monitorReapplyOk = gf::monitorReapply::start(); });
        if (!monitorReapplyOk)
            gf::guarded("monitors reapply rollback", [] { gf::monitorReapply::stop(); });
        // Optional (docs/specs/capture-suite.md C2b): without it the window pick shows the crosshair. Before registerAll: the
        // verb registers only when this is ready.
        bool capturePointerOk = false;
        gf::guarded("capture pointer start", [&] { capturePointerOk = gf::capturePointer::start(); });
        if (!capturePointerOk)
            gf::guarded("capture pointer rollback", [] { gf::capturePointer::stop(); });
        // Optional feature (audit 2026-11-30, 2.1): without it monitor-presented is not advertised and the security process's
        // display check cannot tell a display listed on but black. Before registerAll: the command registers only when this is
        // ready.
        bool monitorPresentedOk = false;
        gf::guarded("monitor presented start", [&] { monitorPresentedOk = gf::monitorPresented::start(); });
        if (!monitorPresentedOk) {
            gf::guarded("monitor presented rollback", [] { gf::monitorPresented::stop(); });
            gf::log(Log::WARN, "monitor presented listeners failed to register; monitor-presented not advertised");
        }
        // Optional: without it the bar does not show which key Sticky Keys holds; the keys hold all the same (xkb).
        gf::guarded("sticky keys start", [] {
            if (!gf::stickyKeys::start())
                gf::log(Log::WARN, "sticky keys listener failed to register; the bar shows no held key");
        });
        // Optional feature: without it a window launched from the Dock fades in at its size (Hyprland's windowsIn).
        bool sproutOk = false;
        gf::guarded("sprout start", [&] { sproutOk = gf::sprouter::start(); });
        if (!sproutOk) {
            gf::guarded("sprout rollback", [] { gf::sprouter::stop(); });
            gf::log(Log::WARN, "sprout listeners failed to register; sprout not advertised");
        }
        if (!gf::ipc::registerAll())
            gf::log(Log::WARN, "some IPC entry points failed to register");
        // ADR-0036 D78: window-tiling is known now; client-chrome windows' own maximize becomes the plugin's Zoom (Fill).
        gf::guarded("client chrome maximize", [] { gf::chrome::syncMaximizeAll(); });

        for (const auto& w : Desktop::windowState()->windows())
            decorate(w);

        s.active = true;

        const auto version = HyprlandAPI::getHyprlandVersion(handle);
        gf::log(Log::INFO, "{} {} initialised on Hyprland {} (commit {}), ABI hash match", gf::kPluginName, gf::kPluginVersion, version.tag, version.hash);

        gf::ipc::postCapabilities();
    });

    if (!ok) {
        gf::guarded("PLUGIN_INIT rollback", [] { teardown(); });
        notify(gf::notices::Notice::InitFailed, CHyprColor{1.F, 0.35F, 0.3F, 1.F});
        info.description += " [inactive: init failed]";
    }

    return info;
}

APICALL EXPORT void PLUGIN_EXIT() {
    gf::guarded("PLUGIN_EXIT", [] {
        if (state().active)
            teardown();
        gf::log(Log::INFO, "{} unloaded", gf::kPluginName);
    });
}
