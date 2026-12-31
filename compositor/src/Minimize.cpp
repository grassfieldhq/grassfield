#include "Minimize.hpp"

#include "CapturePrivacy.hpp"
#include "ClientChrome.hpp"
#include "DropDraw.hpp"
#include "Ipc.hpp"
#include "Outputs.hpp"
#include "Overview.hpp"
#include "Plugin.hpp"
#include "Sprout.hpp"
#include "Stages.hpp"
#include "core/Drop.hpp"
#include "core/Protocol.hpp"
#include "core/RunMode.hpp"
#include "core/Theme.hpp"

#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#include "HyprCompat.hpp"
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/devices/IKeyboard.hpp>
#include <hyprland/src/helpers/MiscFunctions.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/target/Target.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopTimer.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/render/Framebuffer.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/pass/TexPassElement.hpp>
#include <hyprland/src/state/MonitorState.hpp>
#include <hyprland/src/state/WorkspaceQuery.hpp>
#include <hyprland/src/state/WorkspaceState.hpp>

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <cstdlib>
#include <format>
#include <optional>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace mz = gf::minimize;

namespace {
    // The hidden state. Same name as the shell's fallback (shell/platform/Compositor.qml minimizedWorkspace).
    constexpr std::string_view MINIMIZED_WORKSPACE = "special:minimized";

    // Completes animations whose frames stopped (no monitor rendered): longer than any animation at normal speed (the
    // longest is the fold's minimize, motion.foldDuration + motion.foldTravel).
    constexpr auto WATCHDOG_DELAY = std::chrono::milliseconds(600);
    static_assert(mz::kFoldDurationMs + mz::kFoldTravelMs < static_cast<double>(WATCHDOG_DELAY.count()) &&
                  mz::kFoldRestoreMs < static_cast<double>(WATCHDOG_DELAY.count()) && mz::kMinimizeDurationMs < static_cast<double>(WATCHDOG_DELAY.count()));

    // Frame timing of an animation on its snapshot's monitor (the plugin's own measure, logged at the end): interval
    // between two frames of that monitor (render.preChecks) and the CPU time of each frame (render.preChecks to the
    // RENDER_POST stage).
    struct STiming {
        std::optional<Time::steady_tp> lastFrame;
        std::optional<Time::steady_tp> frameStart;
        int                            frames      = 0;
        double                         sumInterval = 0, maxInterval = 0; // ms
        int                            rendered    = 0;
        double                         sumRender = 0, maxRender = 0; // ms
    };

    struct SAnimation {
        mz::Kind                 kind   = mz::Kind::Minimize;
        mz::Effect               effect = mz::Effect::Fold;
        PHLWINDOWREF             window;
        uint64_t                 address = 0;
        SP<Render::IFramebuffer> snapshot;
        mz::SSnapshotGeometry    geometry; // visible box (titlebar + border + surface) in the snapshot
        mz::Box                  full;     // with every decoration extent (shadow): what gets damaged
        mz::Box                  from;     // Fold and Scale: the box at the start and at the end (the window, the Dock tile's)
        mz::Box                  to;
        Time::steady_tp          start;
        double                   timeScale = 1.0; // kSlowMotionFactor when Shift was held at the start
        mz::Frame                frame;
        mz::Box                  damaged;        // last damaged visual box (layout)
        uintptr_t                monitorKey = 0; // the snapshot's monitor (timing only: compared, never dereferenced)
        STiming                  timing;
        bool                     noScreenShare = false; // hidden from captures when it started (SEC-01): its snapshot too
        // Drop (core/Drop.hpp):
        mz::Box                    tile;
        double                     radius = 0; // the window's corners
        gf::drop::Shape            shape;      // this frame's
        SP<gf::dropper::CBackdrop> backdrop;
        gf::drop::LateFrames       late;
        bool                       hurry = false; // two frames in a row were late: at its end from the next one
        // The window closed: it goes to its icon alone (only as a drop). No window to look for, no state to tell.
        bool closing = false;
        bool faded   = false; // its window is shown again, for the day it maps once more (an app hidden to the tray)
    };

    // Where a window minimized by the plugin was (owner decision D-1): its display and frame, given back by restore().
    struct SWindowPlace {
        PHLWINDOWREF      window;
        mz::SavedPlace    place;
    };

    struct SMinimizeState {
        bool                             ready = false;
        std::vector<SWindowPlace>        places; // one per minimized window; dropped at its restore, close or move elsewhere
        std::vector<SAnimation>          animations;
        std::vector<gf::drop::Home>      homes; // where the windows go when they close (setHomes)
        std::vector<CHyprSignalListener> listeners;
        SP<CEventLoopTimer>              watchdog;
        // Settings windows.dockEffect (fade while Reduce Motion is on), pushed by the shell. The drop is the default (R-4.3.1).
        mz::Effect effect       = mz::Effect::Drop;
        uintptr_t  renderingKey = 0; // monitor of the latest render.preChecks (frame timing; compared, never dereferenced)
        // The Dock rectangle line of each minimize has a budget of its own (20 at once, then 2 per second; spec FR24):
        // tests read it, and the shared request budget is often spent by titlebar and Stages lines during a soak.
        gf::events::CLogLimiter targetLog{20, std::chrono::milliseconds(500)};
        // The timing line at the end of each animation (same budget, its own).
        gf::events::CLogLimiter timingLog{20, std::chrono::milliseconds(500)};
    };

    // Constructed on first use inside a guarded call (R13). Emptied by stop() before dlclose.
    SMinimizeState& st() {
        static SMinimizeState s;
        return s;
    }

    std::string hexAddress(uint64_t address) {
        return std::format("{:x}", address);
    }

    // minimized / restored: two values of one per-window state, coalesced under one key (spec FR24).
    void postState(mz::Kind kind, uint64_t address) {
        gf::ipc::postEvent(gf::events::Key{.channel = gf::events::Channel::MinimizeState, .id = address},
                           kind == mz::Kind::Minimize ? gf::gfc::minimizedJson(hexAddress(address)) : gf::gfc::restoredJson(hexAddress(address)));
    }

    mz::Box toBox(const CBox& b) {
        return mz::Box{b.x, b.y, b.w, b.h};
    }

    CBox toCBox(const mz::Box& b) {
        return CBox{b.x, b.y, b.w, b.h};
    }

    // The address is compared, never dereferenced.
    PHLWINDOW windowByAddress(uint64_t address) {
        if (!Desktop::windowState())
            return nullptr;
        for (const auto& w : Desktop::windowState()->windows()) {
            if (w && reinterpret_cast<uintptr_t>(w.get()) == address)
                return w;
        }
        return nullptr;
    }

    bool onMinimizedWorkspace(const PHLWINDOW& w) {
        return w->m_workspace && gf::compat::isSpecial(w->m_workspace) && gf::compat::workspaceName(w->m_workspace) == MINIMIZED_WORKSPACE;
    }

    // Surface box plus the reserved decoration extents (titlebar, border): what the user sees as the window.
    mz::Box visibleBox(const PHLWINDOW& w) {
        CBox box = w->getWindowMainSurfaceBox();
        box.addExtents(w->getWindowExtentsUnified(Desktop::View::RESERVED_EXTENTS));
        return toBox(box);
    }

    mz::Box fullBox(const PHLWINDOW& w) {
        CBox box = w->getWindowMainSurfaceBox();
        box.addExtents(w->getWindowExtentsUnified(Desktop::View::FULL_EXTENTS | Desktop::View::RESERVED_EXTENTS));
        return toBox(box.expand(2.0));
    }

    // Removes and returns the window's running animation (at most one per window).
    std::optional<SAnimation> takeAnimation(const PHLWINDOW& w) {
        auto&      all = st().animations;
        const auto it  = std::ranges::find_if(all, [&w](const SAnimation& a) { return !a.closing && a.window.lock() == w; });
        if (it == all.end())
            return std::nullopt;
        SAnimation a = std::move(*it);
        all.erase(it);
        return a;
    }

    // Snapshots are GL framebuffers: delete them with Hyprland's context current. Never called while a frame
    // is being built (only from Lua calls, render.preChecks, the watchdog and unload).
    void releaseSnapshot(SP<Render::IFramebuffer>& fb) {
        if (!fb)
            return;
        if (g_pHyprRenderer && g_pHyprRenderer->type() == Render::IHyprRenderer::RT_GL && Render::GL::g_pHyprOpenGL)
            Render::GL::g_pHyprOpenGL->makeEGLCurrent();
        fb.reset();
    }

    SP<Render::IFramebuffer> takeSnapshot(const PHLWINDOW& w) {
        if (!g_pHyprRenderer)
            return nullptr;
        // nullptr when Hyprland would not render the window now (hidden workspace, no monitor).
        auto fb = g_pHyprRenderer->makeSnapshotFB(w);
        if (!fb || !fb->getTexture())
            return nullptr;
        return fb;
    }

    const char* effectName(mz::Effect effect) {
        switch (effect) {
            case mz::Effect::Drop: return "drop";
            case mz::Effect::Fold: return "fold";
            case mz::Effect::Scale: return "shrink";
            case mz::Effect::Fade: return "fade";
        }
        return "?";
    }

    // Where the animation is drawn this frame (layout): the full box mapped as the visible box is onto the frame's box.
    mz::Box visualBox(const SAnimation& a) {
        if (a.effect == mz::Effect::Drop)
            return a.shape.bounds;
        return mz::mapBox(a.full, a.geometry.visible, a.frame.box);
    }

    void damage(SAnimation& a) {
        if (!g_pHyprRenderer)
            return;
        if (a.damaged.w > 0 && a.damaged.h > 0) // the previous frame's box
            g_pHyprRenderer->damageBox(toCBox(a.damaged));
        a.damaged = visualBox(a); // what complete() and cancelFor() repaint
        // Until the drop has its backdrop, its whole way is repainted: the copy is of a finished picture.
        if (a.effect == mz::Effect::Drop && a.backdrop && !a.backdrop->taken)
            a.damaged = gf::drop::pathBounds(a.geometry.visible, a.tile, a.full);
        g_pHyprRenderer->damageBox(toCBox(a.damaged));
    }

    // The window, transparent while its restore animation runs, becomes visible again.
    void showWindow(const PHLWINDOW& w) {
        auto& fadeIn = gf::compat::alpha(w, Desktop::View::WINDOW_ALPHA_MOVE_FROM_WORKSPACE);
        if (fadeIn)
            fadeIn->setValueAndWarp(1.F);
        if (g_pHyprRenderer)
            g_pHyprRenderer->damageWindow(w);
    }

    // The alpha that keeps Hyprland's closing fade out of sight, given back once that fade has started.
    void unfade(SAnimation& a) {
        if (!a.closing || std::exchange(a.faded, true))
            return;
        if (const auto w = a.window.lock(); w)
            if (auto& alpha = gf::compat::alpha(w, Desktop::View::WINDOW_ALPHA_MOVE_FROM_WORKSPACE); alpha)
                alpha->setValueAndWarp(1.F);
    }

    // One line per finished animation with its frame timing (tests and the soak read it; a log budget of its own).
    void logTiming(const SAnimation& a, double elapsedMs) {
        const auto& t = a.timing;
        if (t.frames == 0)
            return;
        const auto held = st().timingLog.admit(gf::events::Clock::now());
        if (!held)
            return;
        // The speed is stated on every line (tests separate slow-motion animations from normal ones by it, never by their
        // duration: a normal animation that stalled lasts as long as a slow one).
        gf::log(Log::INFO,
                "minimize {:x}: {} {} in {:.0f} ms, {} frames, frame interval avg {:.1f} max {:.1f} ms, frame cpu avg {:.2f} max {:.2f} ms, speed {}{}",
                a.address, effectName(a.effect), a.closing ? "close" : a.kind == mz::Kind::Minimize ? "minimize" : "restore", elapsedMs, t.frames,
                t.frames > 1 ? t.sumInterval / (t.frames - 1) : 0.0, t.maxInterval, t.rendered > 0 ? t.sumRender / t.rendered : 0.0, t.maxRender,
                a.timeScale > 1.0 ? "slow" : "normal", *held > 0 ? std::format(" ({} similar line(s) held back)", *held) : std::string{});
    }

    // Ends an animation: final state, snapshot dropped, optional event. `a` is erased by the caller.
    void complete(SAnimation& a, bool postEvent) {
        if (postEvent)
            logTiming(a, std::chrono::duration<double, std::milli>(Time::steadyNow() - a.start).count());
        if (g_pHyprRenderer && a.damaged.w > 0)
            g_pHyprRenderer->damageBox(toCBox(a.damaged));
        const auto w = a.window.lock();
        if (a.kind == mz::Kind::Restore && w)
            showWindow(w);
        unfade(a);
        releaseSnapshot(a.snapshot);
        if (postEvent && w && !a.closing)
            postState(a.kind, a.address);
    }

    void completeAll(bool postEvents) {
        auto animations = std::exchange(st().animations, {});
        for (auto& a : animations)
            complete(a, postEvents);
    }

    // The window closed (or unmapped) mid-animation: drop the visual, no event.
    void cancelFor(const PHLWINDOW& w) {
        auto& all = st().animations;
        for (auto it = all.begin(); it != all.end();) {
            const auto aw = it->window.lock();
            if (!it->closing && (!aw || aw == w)) {
                if (g_pHyprRenderer && it->damaged.w > 0)
                    g_pHyprRenderer->damageBox(toCBox(it->damaged));
                // A restore left it transparent (complete() never runs): the same window mapped again later (an app hidden
                // to the tray) must not come back invisible.
                if (it->kind == mz::Kind::Restore && aw)
                    showWindow(aw);
                releaseSnapshot(it->snapshot);
                it = all.erase(it);
            } else
                ++it;
        }
    }

    gf::drop::Way dropWay(mz::Kind kind) {
        return kind == mz::Kind::Minimize ? gf::drop::Way::In : gf::drop::Way::Out;
    }

    // What an animation interrupted by the opposite one (WM-06) hands over: its state on screen, for the new animation to
    // continue from (core foldElapsedFor, continueFrom, fadeElapsedFor) instead of starting over from the Dock tile or the
    // window, transparent again, for a whole duration.
    struct STakeover {
        mz::Effect effect   = mz::Effect::Scale;
        mz::Kind   kind     = mz::Kind::Minimize;
        double     progress = 0; // Drop and Fold: its place on the minimize's timeline (0 window .. 1 tile); Scale: its eased progress toward its end
        mz::Box    box;          // Scale: the box on screen
        float      alpha = 1.F;  // Fade: the alpha on screen
    };

    STakeover takeoverOf(const SAnimation& a) {
        const double elapsed = std::chrono::duration<double, std::milli>(Time::steadyNow() - a.start).count() / a.timeScale;
        const auto   place   = [&] {
            switch (a.effect) {
                case mz::Effect::Drop: return 1 - gf::drop::placeAt(dropWay(a.kind), elapsed);
                case mz::Effect::Fold: return mz::foldProgress(a.kind, elapsed);
                case mz::Effect::Scale:
                case mz::Effect::Fade: return mz::easedProgress(a.kind, elapsed);
            }
            return 0.0;
        };
        return STakeover{.effect   = a.effect,
                         .kind     = a.kind,
                         .progress = place(),
                         .box      = a.frame.box,
                         .alpha    = a.frame.alpha};
    }

    // The new animation `a` (the opposite kind) continues from `from`; returns where it starts in its own timing.
    double continueAfter(SAnimation& a, const STakeover& from) {
        const bool timeline = from.effect == mz::Effect::Drop || from.effect == mz::Effect::Fold; // `progress` is 0 at the window, 1 at the tile
        switch (a.effect) {
            case mz::Effect::Drop:
                if (from.effect == mz::Effect::Fade)
                    return 0.0;
                return gf::drop::elapsedFor(dropWay(a.kind), timeline || from.kind == mz::Kind::Minimize ? 1 - from.progress : from.progress);
            case mz::Effect::Fold:
                // The fold played back from its place on the timeline (R-4.3.1: the restore is the minimize backwards); a
                // shrink in flight hands over its share of the way; a fade, nothing (a fresh start).
                if (timeline)
                    return mz::foldElapsedFor(a.kind, from.progress);
                return from.effect == mz::Effect::Scale ? mz::foldElapsedAfterShrink(a.kind, from.progress) : 0.0;
            case mz::Effect::Scale: {
                if (timeline) // the place as a share of the shrink's way
                    return mz::shrinkElapsedAfterFold(a.kind, from.progress);
                if (from.effect == mz::Effect::Fade)
                    return 0.0;
                // From the box on screen, the share of the way the interrupted one had not covered being behind it now.
                const auto c = mz::continueFrom(a.kind, from.box, a.to, 1.0 - from.progress);
                a.from       = c.from;
                return c.elapsedMs;
            }
            case mz::Effect::Fade: return from.effect == mz::Effect::Fade ? mz::fadeElapsedFor(a.kind, from.alpha) : 0.0;
        }
        return 0.0;
    }

    // The frame of `a` after elapsedMs, for its effect. The fold and the shrink give the box the snapshot is drawn into.
    void step(SAnimation& a, double elapsedMs) {
        switch (a.effect) {
            case mz::Effect::Drop: {
                const auto way = dropWay(a.kind);
                a.shape        = gf::drop::shapeAt(a.geometry.visible, a.radius, a.tile, gf::drop::placeAt(way, elapsedMs), gf::dropper::style().neck,
                                                   a.full);
                a.frame        = mz::Frame{.box = a.shape.window.box, .alpha = 1.F, .done = a.hurry || !(elapsedMs < gf::drop::durationMs(way))};
                return;
            }
            case mz::Effect::Fold: a.frame = mz::foldFrameAt(a.kind, a.from, a.to, elapsedMs); return;
            case mz::Effect::Fade: a.frame = mz::fadeFrameAt(a.kind, a.geometry.visible, elapsedMs); return;
            case mz::Effect::Scale: a.frame = mz::frameAt(a.kind, a.from, a.to, elapsedMs); return;
        }
    }

    // Frame timing on the snapshot's monitor (render.preChecks of that monitor). Hyprland renders one monitor at a time:
    // the RENDER_POST stage that follows belongs to the monitor of the latest render.preChecks.
    void frameStarted(const PHLMONITOR& mon, Time::steady_tp now) {
        const auto key    = reinterpret_cast<uintptr_t>(mon.get());
        st().renderingKey = key;
        for (auto& a : st().animations) {
            if (a.monitorKey != key)
                continue;
            auto& t = a.timing;
            if (t.lastFrame) {
                const double interval = std::chrono::duration<double, std::milli>(now - *t.lastFrame).count();
                t.sumInterval += interval;
                t.maxInterval = std::max(t.maxInterval, interval);
                // Not in slow motion, which is there to be looked at.
                a.hurry = a.hurry || (a.effect == mz::Effect::Drop && a.timeScale <= 1.0 && a.late.late(interval));
            }
            t.lastFrame  = now;
            t.frameStart = now;
            ++t.frames;
        }
    }

    // RENDER_POST (the frame is rendered and submitted): the frame's CPU time since the render.preChecks of its monitor.
    void frameEnded() {
        auto& all = st().animations;
        if (all.empty())
            return;
        const auto key = std::exchange(st().renderingKey, 0);
        const auto now = Time::steadyNow();
        for (auto& a : all) {
            auto& t = a.timing;
            if (a.monitorKey != key || !t.frameStart)
                continue;
            const double ms = std::chrono::duration<double, std::milli>(now - *t.frameStart).count();
            t.frameStart.reset();
            t.sumRender += ms;
            t.maxRender = std::max(t.maxRender, ms);
            ++t.rendered;
        }
    }

    mz::Box boxOf(const PHLMONITOR& m) {
        return mz::Box{m->m_position.x, m->m_position.y, m->m_size.x, m->m_size.y};
    }

    // Whether the frame of `mon` steps `a`: one shared ticker per monitor (the design note on per-frame cost): an animation
    // is stepped by the frames of the monitors it is drawn on (its last damaged box touches them), not by every monitor's
    // frame (with two outputs every animation was stepped and damaged twice per frame cycle, and a monitor was made to
    // render at the other's cadence). One drawn on no enabled monitor is stepped by any. No allocation.
    bool stepsOn(const SAnimation& a, const PHLMONITOR& mon) {
        if (!mon || mz::intersects(a.damaged, boxOf(mon)))
            return true;
        // Another monitor draws it: its frames step it.
        return !gf::outputs::find([&a](const PHLMONITOR& m) { return mz::intersects(a.damaged, boxOf(m)); });
    }

    // One step of the animations drawn on `mon` (render.preChecks of that monitor, like Hyprland's
    // Animation::mgr()->frameTick()) or of every one (`mon` null: the watchdog, unload). Damages the old and new boxes,
    // which also schedules the next frame on the monitors they touch.
    void tick(const PHLMONITOR& mon) {
        auto& all = st().animations;
        if (all.empty())
            return;
        const auto now = Time::steadyNow();
        for (auto it = all.begin(); it != all.end();) {
            if (!stepsOn(*it, mon)) {
                ++it;
                continue;
            }
            const auto w = it->window.lock();
            unfade(*it);
            if (!it->closing && (!w || !gf::compat::mapped(w))) {
                if (g_pHyprRenderer && it->damaged.w > 0)
                    g_pHyprRenderer->damageBox(toCBox(it->damaged));
                if (it->kind == mz::Kind::Restore && w)
                    showWindow(w); // as cancelFor(): not left transparent for its next map
                releaseSnapshot(it->snapshot);
                it = all.erase(it);
                continue;
            }
            step(*it, std::chrono::duration<double, std::milli>(now - it->start).count() / it->timeScale);
            damage(*it);
            if (it->frame.done) {
                complete(*it, true);
                it = all.erase(it);
            } else
                ++it;
        }
    }

    void armWatchdog() {
        auto& s = st();
        if (!g_pEventLoopManager)
            return;
        if (!s.watchdog) {
            s.watchdog = makeShared<CEventLoopTimer>(
                std::nullopt,
                [](const SP<CEventLoopTimer>& /*self*/, void* /*data*/) {
                    gf::guarded("minimize watchdog", [] {
                        tick(nullptr);
                        if (!st().animations.empty() && st().watchdog)
                            st().watchdog->updateTimeout(WATCHDOG_DELAY);
                    });
                },
                nullptr);
            g_pEventLoopManager->addTimer(s.watchdog);
        }
        s.watchdog->updateTimeout(WATCHDOG_DELAY);
    }

    // Shift held on any keyboard in a development run (ADR-0019, core/RunMode.hpp): the minimize or restore plays in slow
    // motion (kSlowMotionFactor), to look at the fold frame by frame. Never in a Grassfield session: a Shift held by chance
    // turned a fold into five seconds (the UI audit of 2026-12-09, T5).
    bool shiftHeld() {
        static const bool dev = gf::runmode::dev(std::getenv("GRASSFIELD_DEV"), std::getenv("GRASSFIELD_SESSION"));
        return dev && (gf::compat::heldModifiers() & gf::compat::kModShift) != 0;
    }

    // `elapsedMs`: where the animation starts, in animation time (an interrupted fold continues from its place on the
    // timeline). Slow motion when Shift is held now.
    void startAnimation(SAnimation&& a, double elapsedMs = 0.0) {
        a.timeScale = shiftHeld() ? mz::kSlowMotionFactor : 1.0;
        a.start     = Time::steadyNow() - std::chrono::duration_cast<Time::steady_dur>(std::chrono::duration<double, std::milli>(elapsedMs * a.timeScale));
        step(a, elapsedMs);
        damage(a);
        st().animations.push_back(std::move(a));
        armWatchdog();
    }

    // Draws every animation that touches the monitor being rendered. RENDER_POST_WINDOWS: after the windows,
    // before the top layers (menu bar, Dock); not emitted while the session is locked (no window content on
    // the lock screen).
    void draw() {
        auto& all = st().animations;
        if (all.empty() || !g_pHyprRenderer)
            return;
        const auto mon = gf::compat::renderMonitor();
        if (!mon)
            return;
        const mz::Box monBox{mon->m_position.x, mon->m_position.y, mon->m_size.x, mon->m_size.y};
        for (const auto& a : all) {
            if (!a.snapshot || a.frame.alpha <= 0.F)
                continue;
            // SEC-01: a window hidden from captures is hidden, or transparent, while its snapshot moves, so Hyprland blacks
            // out nothing of it here: while this display is captured its animation is not drawn, on screen too
            // (core/CapturePrivacy.hpp). The window just goes, or comes back at the end.
            if (!gf::capturePrivacy::mayDrawContent(a.noScreenShare || gf::capturePrivacy::protectedWindow(a.window.lock()), mon))
                continue;
            const auto tex = a.snapshot->getTexture();
            if (!tex)
                continue;
            const mz::Box visual = visualBox(a);
            if (!mz::intersects(visual, monBox))
                continue;
            if (a.effect == mz::Effect::Drop) {
                const auto& g = a.geometry;
                gf::dropper::add(gf::dropper::SDrop{.shape         = a.shape,
                                                    .window        = g.visible,
                                                    .picture       = a.snapshot,
                                                    .pictureBox    = mz::Box{g.monitorX, g.monitorY, g.texW / g.monitorScale, g.texH / g.monitorScale},
                                                    .snapshot      = true,
                                                    .noScreenShare = a.noScreenShare,
                                                    .path          = gf::drop::pathBounds(g.visible, a.tile, a.full),
                                                    .backdrop      = a.backdrop});
                continue;
            }
            // The fold and the shrink alike: the whole snapshot drawn so that the window's visible box lands on the frame's
            // box (the fold's band squeezes it vertically), clipped to the window's mapped box.
            const mz::Box texBox = mz::textureBox(a.geometry, a.frame.box, mon->m_position.x, mon->m_position.y, mon->m_scale);

            CTexPassElement::SRenderData data;
            data.tex          = tex;
            data.box          = toCBox(texBox);
            data.a            = a.frame.alpha;
            gf::compat::markFramebufferTexture(data); // framebuffer texture, as Hyprland draws its fadeouts
            data.clipBox      = toCBox(visual).translate(-mon->m_position).scale(mon->m_scale).round();
            gf::compat::addPassElement(makeUnique<CTexPassElement>(std::move(data)));
        }
    }

    PHLWORKSPACE minimizedWorkspace() {
        // Created (not empty) on the focused monitor when it does not exist (no focus state: found, never created).
        const auto focus = Desktop::focusState();
        return gf::compat::findOrCreateWorkspace(std::string{MINIMIZED_WORKSPACE}, focus ? focus->monitor() : nullptr);
    }

    // Moves the window to special:minimized without following it. Hyprland fades a window out in place when it
    // leaves a visible workspace; the snapshot animation replaces that fade, so it is completed at once.
    bool hideOnMinimized(const PHLWINDOW& w) {
        const auto ws = minimizedWorkspace();
        if (!ws) {
            gf::log(Log::WARN, "minimize: cannot resolve {}", MINIMIZED_WORKSPACE);
            return false;
        }
        if (const auto result = Config::Actions::moveToWorkspace(ws, true, w); !result) {
            gf::log(Log::WARN, "minimize: move to {} failed: {}", MINIMIZED_WORKSPACE, result.error().message);
            return false;
        }
        if (auto& fadeOut = gf::compat::alpha(w, Desktop::View::WINDOW_ALPHA_MOVE_TO_WORKSPACE); fadeOut && fadeOut->isBeingAnimated())
            fadeOut->warp();
        return onMinimizedWorkspace(w);
    }

    std::vector<mz::Box> monitorBoxes() {
        std::vector<mz::Box> out; // not a disconnected monitor Hyprland still lists: no Dock tile there (Outputs.hpp)
        gf::outputs::forEach([&out](const PHLMONITOR& m) { out.push_back(mz::Box{m->m_position.x, m->m_position.y, m->m_size.x, m->m_size.y}); });
        return out;
    }

    mz::SSnapshotGeometry snapshotGeometry(const PHLWINDOW& w, const PHLMONITOR& mon) {
        return mz::SSnapshotGeometry{.visible      = visibleBox(w),
                                     .monitorX     = mon->m_position.x,
                                     .monitorY     = mon->m_position.y,
                                     .monitorScale = mon->m_scale,
                                     .texW         = mon->m_transformedSize.x,
                                     .texH         = mon->m_transformedSize.y};
    }

    // The effect an animation runs: the configured one (the fold, the shrink and the fade draw on any output). The drop needs the
    // plugin's own drawing on the window's display and on the tile's: the fold where it cannot be had.
    mz::Effect effectFor(const PHLMONITOR& mon, const mz::Box& tile) {
        if (st().effect != mz::Effect::Drop)
            return st().effect;
        const auto dock = gf::outputs::at(Vector2D{tile.x + (tile.w / 2.0), tile.y + (tile.h / 2.0)});
        return gf::dropper::usableOn(mon) && gf::dropper::usableOn(dock) ? mz::Effect::Drop : mz::Effect::Fold;
    }

    // ---- D-1: the display and frame a window is restored to ----

    // The display under the middle of `box` (layout). The plugin's own titlebar drags do not update a window's m_monitor
    // (Tiling.cpp): where the user sees the window is what counts.
    PHLMONITOR monitorUnder(const mz::Box& box) {
        return gf::outputs::at(Vector2D{box.x + (box.w / 2.0), box.y + (box.h / 2.0)});
    }

    // A floating window that is not full screen or zoomed: its frame is its own (what tiler::placeable checks too).
    bool keepsFrame(const PHLWINDOW& w) {
        if (!gf::compat::isFloating(w) || gf::compat::pinned(w) || !w->layoutTarget())
            return false;
        const auto& fs = Fullscreen::controller();
        return !fs || fs->getFullscreenModes(w).internal == Fullscreen::FSMODE_NONE;
    }

    // Where `w` is now: its display and, when it keeps a frame, its floating box (layout).
    std::optional<mz::SavedPlace> placeOf(const PHLWINDOW& w) {
        auto mon = monitorUnder(visibleBox(w));
        if (!mon)
            mon = w->m_monitor.lock();
        if (!mon)
            return std::nullopt;
        mz::SavedPlace place{.monitor = mon->m_name, .monitorBox = toBox(mon->logicalBox()), .frame = {}, .floating = keepsFrame(w)};
        if (place.floating)
            place.frame = toBox(w->layoutTarget()->position());
        return place;
    }

    void forgetPlace(const PHLWINDOW& w) {
        std::erase_if(st().places, [&w](const SWindowPlace& p) {
            const auto pw = p.window.lock();
            return !pw || pw == w;
        });
    }

    void rememberPlace(const PHLWINDOW& w, mz::SavedPlace&& place) {
        forgetPlace(w);
        st().places.push_back(SWindowPlace{.window = w, .place = std::move(place)});
    }

    // The window's recorded place, left in the list: restore() drops it once the window is back on a Desktop (ST-P12: taken
    // before the move, a restore that failed lost it, and the next one put the window on the focused display).
    std::optional<mz::SavedPlace> recordedPlace(const PHLWINDOW& w) {
        const auto& all = st().places;
        const auto  it  = std::ranges::find_if(all, [&w](const SWindowPlace& p) { return p.window.lock() == w; });
        if (it == all.end())
            return std::nullopt;
        return it->place;
    }

    struct SRestoreTarget {
        PHLMONITOR             monitor; // the display whose current Desktop takes the window
        std::optional<mz::Box> frame;   // the box it gets back (layout)
        bool                   moved = false;
    };

    // core planRestore over the enabled displays (each showing a Desktop); the focused display without a plan.
    // `band`: the titlebar above the window's surface (none for a window that draws its own chrome, ADR-0015).
    SRestoreTarget restoreTarget(const std::optional<mz::SavedPlace>& saved, double band) {
        const auto                    focusMon = Desktop::focusState() ? Desktop::focusState()->monitor() : nullptr;
        std::vector<PHLMONITOR>       mons;
        std::vector<mz::MonitorPlace> places;
        std::optional<size_t>         focused;
        if (State::monitorState()) {
            for (const auto& m : State::monitorState()->monitors()) {
                if (!m || !m->m_enabled || !m->m_activeWorkspace)
                    continue;
                if (m == focusMon)
                    focused = mons.size();
                mons.push_back(m);
                places.push_back(mz::MonitorPlace{.name = m->m_name, .box = toBox(m->logicalBox()), .usable = toBox(m->logicalBoxMinusReserved())});
            }
        }
        const auto     plan = mz::planRestore(saved, places, focused, band);
        SRestoreTarget out;
        out.monitor = plan.monitor && *plan.monitor < mons.size() ? mons[*plan.monitor] : focusMon;
        out.frame   = plan.frame;
        out.moved   = plan.moved;
        return out;
    }

    // A minimize (window -> tile) or restore (tile -> window) animation of `w` toward / from the Dock tile.
    SAnimation makeAnimation(mz::Kind kind, const PHLWINDOW& w, uint64_t address, SP<Render::IFramebuffer>&& snapshot, const mz::SSnapshotGeometry& geometry,
                             const mz::Box& full, const mz::Box& tile, const PHLMONITOR& mon) {
        SAnimation a;
        a.kind     = kind;
        a.window   = w;
        a.address  = address;
        a.snapshot = std::move(snapshot);
        a.geometry = geometry;
        a.full     = full;
        a.effect   = effectFor(mon, tile);
        if (a.effect == mz::Effect::Drop) {
            a.tile     = tile;
            a.radius   = gf::compat::rounding(w);
            a.backdrop = makeShared<gf::dropper::CBackdrop>();
        }
        // The fold runs between the window and the Dock tile (its band as tall as the tile, R-4.3.1), the shrink between the
        // window and its miniature in the tile (fitInside: never distorted).
        const mz::Box end = a.effect == mz::Effect::Fold ? tile : mz::fitInside(geometry.visible, tile);
        a.from            = kind == mz::Kind::Minimize ? geometry.visible : end;
        a.to              = kind == mz::Kind::Minimize ? end : geometry.visible;
        a.monitorKey      = reinterpret_cast<uintptr_t>(mon.get());
        a.noScreenShare   = gf::capturePrivacy::protectedWindow(w);
        return a;
    }

    bool fullscreen(const PHLWINDOW& w) {
        const auto& fs = Fullscreen::controller();
        return fs && fs->getFullscreenModes(w).internal == Fullscreen::FSMODE_FULLSCREEN;
    }

    // `w` closes: into its icon, when the shell gave one and the drop is the effect. Hyprland says so before it takes the picture its own
    // closing fade shows, from the window's opacity at that moment: made transparent now, that fade shows nothing.
    void closeToDock(const PHLWINDOW& w) {
        auto& s = st();
        if (!w || s.homes.empty())
            return;
        const auto address = reinterpret_cast<uintptr_t>(w.get());
        const auto home    = std::ranges::find(s.homes, address, &gf::drop::Home::address);
        if (home == s.homes.end())
            return;
        const auto tile = gf::minimizer::validTarget(home->tile);
        s.homes.erase(home);
        const auto mon = w->m_monitor.lock();
        // On its display as it is: not minimized, not another's dialog, not full screen, not moved by the Overview, by its own opening or in a stage strip.
        if (!tile || !mon || !gf::compat::mapped(w) || onMinimizedWorkspace(w) || gf::compat::parentOf(w) || fullscreen(w) || gf::overviewer::transforms(w) ||
            gf::sprouter::growing(w) || gf::stager::inStripStage(w) || effectFor(mon, *tile) != mz::Effect::Drop)
            return;
        auto snapshot = takeSnapshot(w); // none when Hyprland does not show it now
        if (!snapshot)
            return;
        auto a    = makeAnimation(mz::Kind::Minimize, w, address, std::move(snapshot), snapshotGeometry(w, mon), fullBox(w), *tile, mon);
        a.closing = true;
        if (auto& alpha = gf::compat::alpha(w, Desktop::View::WINDOW_ALPHA_MOVE_FROM_WORKSPACE); alpha)
            alpha->setValueAndWarp(0.F);
        startAnimation(std::move(a));
    }
} // namespace

namespace gf::minimizer {

    bool start() {
        auto& bus = Event::bus();
        if (!bus)
            return false;
        auto& ev = bus->m_events;
        auto& l  = st().listeners;
        l.push_back(ev.render.preChecks.listen([](const PHLMONITOR& monitor) {
            gf::guarded("minimize tick", [&] {
                if (monitor)
                    frameStarted(monitor, Time::steadyNow());
                tick(monitor);
            });
        }));
        l.push_back(gf::compat::onRenderStage([](eRenderStage stage, gf::compat::RenderContext* ctx) {
            if (stage == RENDER_POST_WINDOWS && ctx)
                gf::guarded("minimize draw", [] { draw(); });
            else if (stage == RENDER_POST)
                gf::guarded("minimize frame timing", [] { frameEnded(); });
        }));
        l.push_back(ev.window.close.listen([](const PHLWINDOW& w) {
            gf::guarded("minimize window.close", [&] {
                cancelFor(w);
                closeToDock(w);
                forgetPlace(w);
            });
        }));
        // A minimized window that leaves special:minimized by another way than restore() (a dispatch, the shell's fallback)
        // drops its recorded place: a later restore must not use a stale one.
        l.push_back(ev.window.moveToWorkspace.listen([](const PHLWINDOW& w, const PHLWORKSPACE& ws) {
            gf::guarded("minimize window.moveToWorkspace", [&] {
                if (w && !(ws && gf::compat::isSpecial(ws) && gf::compat::workspaceName(ws) == MINIMIZED_WORKSPACE))
                    forgetPlace(w);
            });
        }));
        // Monitor changes: positions and scales captured with the snapshots are stale; finish at once.
        l.push_back(ev.monitor.removed.listen([](const PHLMONITOR& /*monitor*/) { gf::guarded("minimize monitor.removed", [] { completeAll(true); }); }));
        l.push_back(ev.monitor.layoutChanged.listen([] { gf::guarded("minimize monitor.layoutChanged", [] { completeAll(true); }); }));
        // Places recorded before an unload survive it when the library stayed mapped (FR23): they hold no code of this
        // library. A window that left special:minimized meanwhile (no listener while unloaded) drops its place.
        std::erase_if(st().places, [](const SWindowPlace& p) {
            const auto w = p.window.lock();
            return !w || !onMinimizedWorkspace(w);
        });
        st().ready = true;
        return true;
    }

    void stop() {
        auto& s = st();
        s.ready = false;
        s.listeners.clear();
        completeAll(false); // the recorded places stay (plain data and Hyprland's weak references): see start()
        if (s.watchdog) {
            if (g_pEventLoopManager)
                g_pEventLoopManager->removeTimer(s.watchdog);
            s.watchdog.reset();
        }
    }

    bool ready() {
        return st().ready;
    }

    void setEffect(mz::Effect effect) {
        st().effect = effect;
    }

    mz::Effect effect() {
        return st().effect;
    }

    std::optional<mz::Box> validTarget(const mz::Box& rect) {
        const auto monitors = monitorBoxes();
        if (!mz::isValidTarget(rect, monitors))
            return std::nullopt;
        return rect;
    }

    void minimize(uint64_t address, std::optional<mz::Box> target) {
        const auto w = windowByAddress(address);
        if (!w || !gf::compat::mapped(w)) {
            gf::logRequest(Log::WARN, "minimize: no mapped window {:x}", address);
            return;
        }
        if (onMinimizedWorkspace(w)) {
            gf::logRequest(Log::DEBUG, "minimize: window {:x} is already minimized", address);
            return;
        }
        // The Dock tile the shell computed for this window (layout coordinates). Tests read it from Hyprland's log
        // (tests/compositor/minimize.sh, soak.sh: `hyprctl rollinglog -f`) to click that tile: keep the wording.
        if (target) {
            if (const auto held = st().targetLog.admit(gf::events::Clock::now()))
                gf::log(Log::INFO, "minimize {:x}: toward the Dock rectangle {:.0f},{:.0f} {:.0f}x{:.0f}{}", address, target->x, target->y, target->w, target->h,
                        *held > 0 ? std::format(" ({} similar line(s) held back)", *held) : std::string{});
        }

        // A restore still animating: the new animation continues from where that one is (its place on the fold's timeline,
        // its box or its alpha).
        std::optional<STakeover> takeover;
        if (auto running = takeAnimation(w)) {
            if (running->kind == mz::Kind::Restore)
                takeover = takeoverOf(*running);
            complete(*running, true);
        }

        SP<Render::IFramebuffer> snapshot;
        mz::SSnapshotGeometry    geometry;
        mz::Box                  full;
        const auto               mon = w->m_monitor.lock();
        if (target && mon) {
            snapshot = takeSnapshot(w);
            geometry = snapshotGeometry(w, mon);
            full     = fullBox(w);
        }
        auto place = placeOf(w); // before the move: the display and frame the restore gives back (D-1)

        if (!hideOnMinimized(w)) {
            releaseSnapshot(snapshot);
            return;
        }
        if (place)
            rememberPlace(w, std::move(*place));
        if (!snapshot || !target) { // no snapshot without a target: no animation
            releaseSnapshot(snapshot);
            postState(mz::Kind::Minimize, address);
            return;
        }
        auto         a       = makeAnimation(mz::Kind::Minimize, w, address, std::move(snapshot), geometry, full, *target, mon);
        const double elapsed = takeover ? continueAfter(a, *takeover) : 0.0;
        startAnimation(std::move(a), elapsed);
    }

    void setHomes(std::vector<gf::drop::Home> homes) {
        st().homes = std::move(homes);
    }

    std::vector<uint64_t> minimizedFrom(std::string_view monitor) {
        std::vector<uint64_t> out;
        const auto&           all = st().places;
        for (auto it = all.rbegin(); it != all.rend(); ++it) {
            const auto w = it->window.lock();
            if (w && gf::compat::mapped(w) && onMinimizedWorkspace(w) && it->place.monitor == monitor)
                out.push_back(reinterpret_cast<uintptr_t>(w.get()));
        }
        return out;
    }

    void restore(uint64_t address, std::optional<mz::Box> target) {
        const auto w = windowByAddress(address);
        if (!w || !gf::compat::mapped(w)) {
            gf::logRequest(Log::WARN, "restore: no mapped window {:x}", address);
            return;
        }
        // A minimize still animating: the restore continues from the state on screen (WM-06): a fold plays backwards from
        // its place on the timeline, a shrink from its box, already opaque past its fade, with the rest of its duration; a
        // fade from its alpha. Never from the Dock tile, transparent again.
        std::optional<STakeover> takeover;
        if (auto running = takeAnimation(w)) {
            if (running->kind == mz::Kind::Minimize)
                takeover = takeoverOf(*running);
            complete(*running, true);
        }
        if (!onMinimizedWorkspace(w)) {
            gf::logRequest(Log::DEBUG, "restore: window {:x} is not minimized", address);
            return;
        }

        // D-1: back on the display it was minimized from, on the Desktop that display shows now, at its frame; never
        // on the display of the Dock that was clicked (that click focused it).
        const auto saved = recordedPlace(w); // kept until the move succeeded (ST-P12)
        const auto place = restoreTarget(saved, gf::chrome::bandOf(w));
        const auto ws    = place.monitor ? place.monitor->m_activeWorkspace : nullptr;
        if (!ws) {
            gf::log(Log::WARN, "restore: no active workspace");
            return;
        }
        if (const auto result = Config::Actions::moveToWorkspace(ws, true, w); !result || onMinimizedWorkspace(w)) {
            gf::log(Log::WARN, "restore: move of {:x} to workspace {} failed", address, gf::compat::workspaceName(ws));
            return;
        }
        forgetPlace(w); // back on a Desktop: the place is used up (the window.moveToWorkspace listener dropped it already)
        if (place.frame && keepsFrame(w) && g_layoutManager)
            g_layoutManager->setTargetGeom(toCBox(*place.frame), w->layoutTarget());
        gf::logRequest(Log::INFO, "restore {:x}: on {} (Desktop {}){}", address, place.monitor->m_name, gf::compat::workspaceName(ws),
                       !saved ? ", no recorded place: the focused display" : place.moved ? ", its display is gone: the focused display" : "");

        // Hyprland fades a window in when it arrives on a visible workspace and may move it there with an
        // animation: settle both so the snapshot shows the window at its place, fully opaque.
        w->positionAnimation()->warp();
        w->sizeAnimation()->warp();
        auto& fadeIn = gf::compat::alpha(w, Desktop::View::WINDOW_ALPHA_MOVE_FROM_WORKSPACE);
        if (fadeIn && fadeIn->isBeingAnimated())
            fadeIn->warp();

        if (const auto focus = Desktop::focusState(); focus)
            focus->fullWindowFocus(w, Desktop::FOCUS_REASON_OTHER);
        if (const auto result = Config::Actions::alterZOrder("top", w); !result)
            gf::log(Log::WARN, "restore: raise failed: {}", result.error().message);

        const auto mon      = w->m_monitor.lock();
        auto       snapshot = target && mon ? takeSnapshot(w) : nullptr;
        if (!snapshot || !target) {
            releaseSnapshot(snapshot);
            postState(mz::Kind::Restore, address);
            return;
        }

        // Transparent until the snapshot has grown back to its place (showWindow in complete()).
        if (fadeIn)
            fadeIn->setValueAndWarp(0.F);
        if (g_pHyprRenderer)
            g_pHyprRenderer->damageWindow(w);

        auto         a       = makeAnimation(mz::Kind::Restore, w, address, std::move(snapshot), snapshotGeometry(w, mon), fullBox(w), *target, mon);
        const double elapsed = takeover ? continueAfter(a, *takeover) : 0.0;
        startAnimation(std::move(a), elapsed);
    }

} // namespace gf::minimizer
