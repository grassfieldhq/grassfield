#include "Sprout.hpp"

#include "CapturePrivacy.hpp"
#include "DropDraw.hpp"
#include "Minimize.hpp"
#include "Outputs.hpp"
#include "Overview.hpp"
#include "Plugin.hpp"
#include "Stages.hpp"
#include "WindowTransform.hpp"
#include "core/Drop.hpp"
#include "core/Overview.hpp"
#include "core/Sprout.hpp"
#include "core/ThemeTokens.hpp"

#include "HyprCompat.hpp"
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/transformer/Transformer.hpp>

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <vector>

namespace sp = gf::sprout;
namespace tf = gf::transform;
namespace dp = gf::drop;

namespace {
    class CSproutTransformer final : public gf::compat::CTransformerBase {
      public:
        gf::compat::STransformOutput transformGf(const gf::compat::STransformInput& in) override;
        CBox                         extentsGf(const CBox& currentBox) const override;
    };

    // A window growing from its tile.
    struct SGrowing {
        PHLWINDOWREF        window;
        uint64_t            address     = 0;
        CSproutTransformer* transformer = nullptr; // owned by the window's transformers; compared, never freed here
        sp::Box             tile;
        int64_t             startMs     = 0;
        sp::Box             rect;    // where its surface box is drawn this frame (layout)
        sp::Box             damaged; // last damaged visual box (layout, with every decoration)
        // As a drop (ADR-0126), when it can be drawn on its display and the tile's; no backdrop: the sprout of ADR-0078.
        SP<gf::dropper::CBackdrop> backdrop;
        dp::Shape                  shape;
        dp::LateFrames             late;
        int64_t                    lastMs = 0;
    };

    struct SState {
        bool                             ready = false;
        std::vector<CHyprSignalListener> listeners;
        std::vector<sp::Launch>          pending;
        std::vector<SGrowing>            growing;
        bool                             warnedNoBuffer = false;
    };

    // Constructed on first use inside a guarded call (R13). Emptied by stop() before dlclose.
    SState& S() {
        static SState s;
        return s;
    }

    int64_t nowMs() {
        return std::chrono::duration_cast<std::chrono::milliseconds>(Time::steadyNow().time_since_epoch()).count();
    }

    uint64_t addressOf(const PHLWINDOW& w) {
        return reinterpret_cast<uintptr_t>(w.get());
    }

    std::vector<sp::Box> monitorBoxes() {
        std::vector<sp::Box> out;
        gf::outputs::forEach([&out](const PHLMONITOR& m) { out.push_back(sp::Box{m->m_position.x, m->m_position.y, m->m_size.x, m->m_size.y}); });
        return out;
    }

    // The share of motion.sproutDuration gone at `now`.
    double progress(const SGrowing& g, int64_t now) {
        return static_cast<double>(now - g.startMs) / gf::theme::tokens::kMotionSproutDuration;
    }

    // Where the window's surface box is drawn at `t`: grown about the point of its box nearest the tile.
    sp::Box rectAt(const SGrowing& g, const PHLWINDOW& w, double t) {
        const sp::Box surface = tf::surfaceBox(w);
        return sp::boxAt(surface, sp::origin(g.tile, surface), sp::scaleAt(t));
    }

    // The window with these extents, where it is drawn.
    sp::Box boxOf(const PHLWINDOW& w, uint64_t extents) {
        CBox box = w->getWindowMainSurfaceBox();
        box.addExtents(w->getWindowExtentsUnified(extents));
        const auto off = tf::renderOffset(w);
        return sp::Box{box.x + off.x, box.y + off.y, box.w, box.h};
    }

    // What the person sees as the window (surface and titlebar).
    sp::Box frameOf(const PHLWINDOW& w) {
        return boxOf(w, Desktop::View::RESERVED_EXTENTS);
    }

    // That frame with everything the window draws around it (its shadow).
    sp::Box wholeOf(const PHLWINDOW& w) {
        return boxOf(w, Desktop::View::FULL_EXTENTS | Desktop::View::RESERVED_EXTENTS);
    }

    // One step: the drop's shape or the sprout's box. True at its end.
    bool step(SGrowing& g, const PHLWINDOW& w, int64_t now) {
        if (!g.backdrop) {
            const double t = progress(g, now);
            g.rect         = rectAt(g, w, t);
            return t >= 1;
        }
        // The drop brings the window's picture in itself: Hyprland's fade, which it starts after the opening is told, would make the drop
        // itself transparent.
        if (auto& fade = gf::compat::alpha(w, Desktop::View::WINDOW_ALPHA_FADE); fade && fade->value() < 1.F)
            fade->setValueAndWarp(1.F);
        const auto elapsed = static_cast<double>(now - g.startMs);
        const bool hurry   = g.lastMs > 0 && g.late.late(static_cast<double>(now - g.lastMs));
        g.lastMs           = now;
        g.shape            = dp::shapeAt(frameOf(w), gf::compat::rounding(w), g.tile, dp::placeAt(dp::Way::Out, elapsed), gf::dropper::style().neck, wholeOf(w));
        return hurry || elapsed >= dp::durationMs(dp::Way::Out);
    }

    void damage(SGrowing& g, const PHLWINDOW& w) {
        if (!g_pHyprRenderer)
            return;
        // Until the drop has its backdrop, its whole way is repainted: the copy is of a finished picture.
        const sp::Box box = !g.backdrop ? tf::visualBox(w, g.rect) : g.backdrop->taken ? g.shape.bounds : dp::pathBounds(frameOf(w), g.tile, wholeOf(w));
        for (const auto& b : gf::overview::damageStep(g.damaged, box))
            g_pHyprRenderer->damageBox(tf::toCBox(b));
        g.damaged = box;
    }

    // Back to normal rendering (a destroyed window took its transformer along).
    void detach(SGrowing& g) {
        if (g_pHyprRenderer && tf::hasArea(g.damaged))
            g_pHyprRenderer->damageBox(tf::toCBox(g.damaged));
        const auto w = g.window.lock();
        if (w && g.transformer) {
            gf::compat::detachTransformer(w, g.transformer);
            if (g_pHyprRenderer)
                g_pHyprRenderer->damageWindow(w);
        }
        g.transformer = nullptr;
        g.damaged     = {};
    }

    void releaseIfIdle() {
        if (S().growing.empty())
            tf::release(tf::EUser::Sprout);
    }

    // A new window: the first of a launched app grows from its tile.
    void onOpen(const PHLWINDOW& w) {
        auto& s = S();
        if (!w || s.pending.empty())
            return;
        const int64_t now    = nowMs();
        auto          launch = sp::take(s.pending, gf::compat::appClass(w), now);
        if (!launch)
            return;
        // A window that opens full screen or in a stage strip is drawn by its own path, not grown.
        const auto& fullscreen = Fullscreen::controller();
        if ((fullscreen && fullscreen->getFullscreenModes(w).internal != Fullscreen::FSMODE_NONE) || gf::stager::inStripStage(w))
            return;
        // Hyprland's own popin would scale it a second time: settled; its fade runs as usual.
        w->positionAnimation()->warp();
        w->sizeAnimation()->warp();
        tf::use(tf::EUser::Sprout); // its output buffers (WindowTransform.cpp)
        auto*    raw = gf::compat::attachTransformer<CSproutTransformer>(w);
        SGrowing g{.window = w, .address = addressOf(w), .transformer = raw, .tile = launch->tile, .startMs = now, .rect = {}, .damaged = {}, .backdrop = {}, .shape = {}, .late = {}};
        const auto dock = gf::outputs::at(Vector2D{g.tile.x + (g.tile.w / 2), g.tile.y + (g.tile.h / 2)});
        if (gf::minimizer::effect() == gf::minimize::Effect::Drop && gf::dropper::usableOn(w->m_monitor.lock()) && gf::dropper::usableOn(dock))
            g.backdrop = makeShared<gf::dropper::CBackdrop>();
        (void)step(g, w, now);
        damage(g, w);
        gf::logRequest(Log::INFO, "{} {:x}: from the tile at ({:.0f}, {:.0f})", g.backdrop ? "drop" : "sprout", g.address, g.tile.x, g.tile.y);
        s.growing.push_back(std::move(g));
    }

    void onClose(const PHLWINDOW& w) {
        auto& s = S();
        std::erase_if(s.growing, [&](SGrowing& g) {
            if (g.window.lock() != w)
                return false;
            detach(g);
            return true;
        });
        releaseIfIdle();
    }

    // Each frame: the growing windows step along the curve; a finished one is drawn normally again.
    void tick() {
        auto& s = S();
        if (s.growing.empty())
            return;
        const int64_t now = nowMs();
        std::erase_if(s.growing, [&](SGrowing& g) {
            const auto w = g.window.lock();
            if (!w) {
                g.transformer = nullptr;
                return true;
            }
            if (step(g, w, now)) {
                detach(g);
                return true;
            }
            damage(g, w);
            return false;
        });
        releaseIfIdle();
    }

    gf::compat::STransformOutput draw(const CSproutTransformer* self, const gf::compat::STransformInput& in) {
        gf::compat::STransformOutput same{.fb = in.fb, .box = in.box};
        if (!in.fb || !tf::monitorFrame())
            return same;
        auto&       all = S().growing;
        const auto  it  = std::ranges::find_if(all, [self](const SGrowing& g) { return g.transformer == self; });
        if (it == all.end())
            return same;
        const auto w = it->window.lock();
        if (!w || !in.monitor || gf::overviewer::transforms(w))
            return same;
        if (it->backdrop) {
            if (!gf::dropper::usableOn(in.monitor)) { // refused since it started: the window as it is
                it->backdrop.reset();
                return same;
            }
            const auto&  m     = in.monitor;
            const double scale = m->m_scale;
            return gf::dropper::drawTransformed(
                gf::dropper::SDrop{.shape         = it->shape,
                                   .window        = frameOf(w),
                                   .picture       = in.fb,
                                   .pictureBox    = sp::Box{m->m_position.x + (in.box.x / scale), m->m_position.y + (in.box.y / scale), in.fb->m_size.x / scale, in.fb->m_size.y / scale},
                                   .snapshot      = false,
                                   .noScreenShare = gf::capturePrivacy::protectedWindow(w),
                                   .path          = dp::pathBounds(frameOf(w), it->tile, wholeOf(w)),
                                   .backdrop      = it->backdrop},
                in, S().warnedNoBuffer, it->address);
        }
        if (!tf::hasArea(it->rect))
            return same;
        return tf::drawFitted(w, it->rect, in, S().warnedNoBuffer, it->address);
    }

    gf::compat::STransformOutput CSproutTransformer::transformGf(const gf::compat::STransformInput& in) {
        gf::compat::STransformOutput out{.fb = in.fb, .box = in.box};
        gf::guarded("sprout transform", [&] { out = draw(this, in); });
        return out;
    }

    CBox CSproutTransformer::extentsGf(const CBox& currentBox) const {
        CBox out = currentBox;
        gf::guarded("sprout transform extents", [&] {
            const auto& all = S().growing;
            const auto  it  = std::ranges::find_if(all, [this](const SGrowing& g) { return g.transformer == this; });
            if (it == all.end())
                return;
            const auto w = it->window.lock();
            if (w && !gf::overviewer::transforms(w) && it->backdrop) {
                if (const auto mon = w->m_monitor.lock(); mon) {
                    const auto& b = it->shape.bounds;
                    out           = CBox{b.x - mon->m_position.x, b.y - mon->m_position.y, b.w, b.h}.expand(1.0);
                }
            } else if (w && !gf::overviewer::transforms(w) && tf::hasArea(it->rect))
                out = tf::fittedExtents(w, it->rect, w->m_monitor.lock(), currentBox);
        });
        return out;
    }
} // namespace

namespace gf::sprouter {

    bool start() {
        auto& bus = Event::bus();
        if (!bus)
            return false;
        auto& ev = bus->m_events;
        auto& l  = S().listeners;
        l.push_back(ev.window.open.listen([](const PHLWINDOW& w) { gf::guarded("sprout window.open", [&] { onOpen(w); }); }));
        l.push_back(ev.window.close.listen([](const PHLWINDOW& w) { gf::guarded("sprout window.close", [&] { onClose(w); }); }));
        l.push_back(ev.render.preChecks.listen([](const PHLMONITOR& /*monitor*/) { gf::guarded("sprout tick", [] { tick(); }); }));
        S().ready = true;
        return true;
    }

    void stop() {
        auto& s = S();
        s.ready = false;
        s.listeners.clear();
        for (auto& g : s.growing)
            detach(g);
        s.growing.clear();
        s.pending.clear();
        tf::release(tf::EUser::Sprout);
    }

    bool ready() {
        return S().ready;
    }

    bool growing(const PHLWINDOW& w) {
        return std::ranges::any_of(S().growing, [&w](const SGrowing& g) { return g.window.lock() == w; });
    }

    bool announce(std::span<const std::string_view> appIds, const gf::minimize::Box& tile) {
        auto&         s        = S();
        const auto    monitors = monitorBoxes();
        const int64_t now      = nowMs();
        bool          any      = false;
        for (const auto id : appIds)
            any = sp::announce(s.pending, id, tile, monitors, now) || any;
        return any;
    }

} // namespace gf::sprouter
