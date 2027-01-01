#include "WindowShadow.hpp"

#include "Plugin.hpp"
#include "Titlebar.hpp"
#include "core/ThemeTokens.hpp"
#include "core/WindowRim.hpp"
#include "core/WindowShadow.hpp"

#include "HyprCompat.hpp"
#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprland/src/config/shared/complex/ComplexDataTypes.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/render/Renderer.hpp>

#include <algorithm>
#include <chrono>
#include <utility>

// Written against Hyprland 0.56.2 and 0.57.2 as the rim (WindowRim.cpp) and the titlebar use them, and against the drop
// shadow's sources at those tags (CHyprDropShadowDecoration.cpp, ADR-0076). Not compiled in the change that brings it: the
// owner's `just check` builds it against the installed Hyprland.

namespace shadow = gf::shadow;
namespace rim    = gf::rim;

namespace {
    double nowMs() {
        return static_cast<double>(std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count());
    }

    bool isKey(const PHLWINDOW& w) {
        return w && Desktop::focusState() && Desktop::focusState()->window() == w;
    }

    // Hyprland draws this window's edges: decorations allowed, not an X11 window that wants no border (as the rim reads it).
    bool edged(const PHLWINDOW& w) {
        if (gf::compat::x11Borderless(w))
            return false;
        return !w->m_ruleApplicator || w->m_ruleApplicator->decorate().valueOrDefault();
    }

    shadow::WindowState stateOf(const PHLWINDOW& w) {
        // Bound once (Hyprland's own idiom, Titlebar.cpp animateWindowDragging): the value follows reloads.
        static const CConfigValue<Config::INTEGER> enabled("decoration:shadow:enabled");
        const auto&                                fs = Fullscreen::controller();
        return shadow::WindowState{.enabled     = enabled.good() && *enabled == 1,
                                   .mapped      = gf::compat::mapped(w) && !w->isHidden(),
                                   .edged       = edged(w),
                                   .ownNoShadow = gf::compat::ownNoShadow(w),
                                   .fullscreen  = fs && fs->getFullscreenModes(w).internal == Fullscreen::FSMODE_FULLSCREEN};
    }

    // The colour and opacity of an elevation: Hyprland's decoration.shadow.color (the key window) and color_inactive, which the
    // shell pushes for the appearance shown (UI audit of 2026-12-12, O1). Null when Hyprland has none.
    const Config::CGradientValueData* colourOf(bool active) {
        static const CConfigValue<Config::IComplexConfigValue> key("decoration:shadow:color");
        static const CConfigValue<Config::IComplexConfigValue> other("decoration:shadow:color_inactive");
        const auto& value = active ? key : other;
        if (!value.good())
            return nullptr;
        return static_cast<const Config::CGradientValueData*>(value.ptr());
    }

    // One elevation's shadow, drawn when the pass runs.
    class CShadowPass : public gf::compat::CCustomPassElement {
      public:
        struct SData {
            CBox                           box;
            int                            round         = 0;
            float                          roundingPower = 2.F;
            int                            range         = 0;
            Config::CGradientValueData     colour;
            float                          alpha = 1.F;
            gf::compat::WindowPresentation presentation;
        };

        explicit CShadowPass(SData data) : m_data(std::move(data)) {}

        void drawGf() override {
            gf::guarded("shadow pass", [this] {
                if (!g_pHyprRenderer || m_data.box.w < 1 || m_data.box.h < 1)
                    return;
                gf::compat::drawShadow(m_data.box, m_data.round, m_data.roundingPower, m_data.range, m_data.colour, m_data.alpha, m_data.presentation);
            });
        }

        const char* passName() override {
            return "CGrassfieldShadowPass";
        }

      private:
        SData m_data;
    };
} // namespace

CGrassfieldShadow::CGrassfieldShadow(const PHLWINDOW& window) : CDecorationBase(window), m_owner(window), m_fade(shadow::Fade::at(isKey(window) ? 1.0 : 0.0)) {
    gf::state().shadows.push_back(this);
    // Hyprland's own drop shadow off on this window while the plugin draws it (ADR-0076, decision 1).
    gf::compat::setPluginNoShadow(window, true);
    // Not damageEntire(): a constructor must not call a virtual. The first frame draws it; damage the place now.
    if (const auto frame = frameBox(); frame && g_pHyprRenderer) {
        const auto d = shadow::damageBox(rim::Box{.x = frame->x, .y = frame->y, .w = frame->w, .h = frame->h});
        g_pHyprRenderer->damageBox(CBox{d.x, d.y, d.w, d.h});
    }
}

CGrassfieldShadow::~CGrassfieldShadow() {
    std::erase(gf::state().shadows, this);
    gf::forgetRegisteredDecoration(this);
    if (!m_released) {
        // A shadow removed with its window still there (not the unload, which releases first): Hyprland's own comes back.
        gf::guarded("shadow destroy", [this] { gf::compat::setPluginNoShadow(m_owner.lock(), false); });
    }
}

PHLWINDOW CGrassfieldShadow::window() const {
    return m_owner.lock();
}

SDecorationPositioningInfo CGrassfieldShadow::getPositioningInfo() {
    // Outside the window on every side, as Hyprland's drop shadow (its extents are the larger of the two elevations); nothing
    // reserved, so the layout ignores it. The titlebar's height always: it comes and goes without this being asked again, and a
    // window without one is repainted a little higher than needed.
    const auto                 e = shadow::surfaceExtents(gf::theme::kTitlebarHeight);
    SDecorationPositioningInfo info;
    info.policy         = DECORATION_POSITION_ABSOLUTE;
    info.desiredExtents = SBoxExtents{.topLeft = {e.left, e.top}, .bottomRight = {e.right, e.bottom}};
    // Hyprland's edge enum is uint8_t-based: each value is promoted to int, so it is made unsigned before the bitwise or.
    info.edges          = static_cast<uint32_t>(DECORATION_EDGE_BOTTOM) | static_cast<uint32_t>(DECORATION_EDGE_LEFT) |
        static_cast<uint32_t>(DECORATION_EDGE_RIGHT) | static_cast<uint32_t>(DECORATION_EDGE_TOP);
    info.reserved       = false;
    return info;
}

void CGrassfieldShadow::onPositioningReply(const SDecorationPositioningReply& /*reply*/) {
    // The frame is read from the window and its titlebar when drawing.
}

eDecorationType CGrassfieldShadow::getDecorationType() {
    return DECORATION_CUSTOM;
}

void CGrassfieldShadow::updateWindow(PHLWINDOW /*window*/) {
    // Drawn from the window's state each frame; Hyprland damages the window (with its extents) when it moves or resizes.
}

eDecorationLayer CGrassfieldShadow::getDecorationLayer() {
    // Under the window, as Hyprland's drop shadow.
    return DECORATION_LAYER_BOTTOM;
}

uint64_t CGrassfieldShadow::getDecorationFlags() {
    return DECORATION_NON_SOLID; // no input; the window under it shows through
}

std::string CGrassfieldShadow::getDisplayName() {
    return "grassfield-shadow";
}

std::optional<CBox> CGrassfieldShadow::frameBox() const {
    const auto w = window();
    if (!w)
        return std::nullopt;
    const CBox surface = w->getWindowMainSurfaceBox();
    const auto frame   = rim::frameOf(rim::Box{.x = surface.x, .y = surface.y, .w = surface.w, .h = surface.h}, CGrassfieldTitlebar::shownBarHeight(w));
    Vector2D   offset  = gf::compat::floatingOffset(w);
    if (w->m_workspace && !gf::compat::pinned(w))
        offset = offset + w->m_workspace->m_renderOffset->value();
    CBox box{frame.x, frame.y, frame.w, frame.h};
    box.translate(offset);
    return box;
}

void CGrassfieldShadow::drawGf(PHLMONITOR monitor, float alpha) {
    gf::guarded("shadow draw", [&] {
        const auto w = window();
        if (m_released || !w || !monitor || !g_pHyprRenderer)
            return;
        if (!shadow::draws(stateOf(w)))
            return;
        auto frame = frameBox();
        if (!frame)
            return;
        frame->translate(-monitor->m_position);
        const float  scale  = monitor->m_scale;
        const float  power  = gf::compat::roundingPower(w);
        const double corner = shadow::cornerRadius(gf::compat::rounding(w), gf::compat::borderSize(w), power);
        const double now    = nowMs();
        const double weight = m_fade.weight(now);
        // The reduced elevation under the key window's; both only during a crossfade.
        for (const bool active : {false, true}) {
            const double share = active ? weight : 1.0 - weight;
            if (share <= 0.0)
                continue;
            const auto* colour = colourOf(active);
            if (!colour)
                continue;
            const auto d = shadow::draw(rim::Box{.x = frame->x, .y = frame->y, .w = frame->w, .h = frame->h}, shadow::elevation(active), corner, scale);
            if (!d.valid)
                continue;
            gf::compat::addPassElement(makeUnique<CShadowPass>(CShadowPass::SData{.box           = CBox{d.box.x, d.box.y, d.box.w, d.box.h},
                                                                                  .round         = d.roundPx,
                                                                                  .roundingPower = power,
                                                                                  .range         = d.rangePx,
                                                                                  .colour        = *colour,
                                                                                  .alpha         = static_cast<float>(alpha * share * shadow::kShare),
                                                                                  .presentation  = drawPresentation()}));
        }
        // The crossfade's next frame.
        if (m_fade.running(now))
            damageEntire();
    });
}

void CGrassfieldShadow::damageEntire() {
    gf::guarded("shadow damage", [this] {
        if (!g_pHyprRenderer)
            return;
        const auto frame = frameBox();
        if (!frame || frame->w <= 0 || frame->h <= 0)
            return;
        const auto d = shadow::damageBox(rim::Box{.x = frame->x, .y = frame->y, .w = frame->w, .h = frame->h});
        g_pHyprRenderer->damageBox(CBox{d.x, d.y, d.w, d.h});
    });
}

void CGrassfieldShadow::retarget(bool active) {
    const auto next = m_fade.retarget(active ? 1.0 : 0.0, nowMs());
    if (next.startMs == m_fade.startMs && next.to == m_fade.to)
        return;
    m_fade = next;
    damageEntire();
}

void CGrassfieldShadow::release() {
    gf::guarded("shadow release", [this] {
        damageEntire();
        m_released = true;
        gf::compat::setPluginNoShadow(window(), false);
    });
}

void CGrassfieldShadow::onActiveWindowChanged(const PHLWINDOW& window) {
    gf::guarded("shadow onActiveWindowChanged", [&] {
        for (auto* deco : gf::state().shadows)
            deco->retarget(window && deco->window() == window);
    });
}
