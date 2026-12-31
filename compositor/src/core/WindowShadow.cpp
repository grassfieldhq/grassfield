#include "WindowShadow.hpp"

#include "ThemeTokens.hpp"

#include <algorithm>
#include <cmath>
#include <numbers>

namespace gf::shadow {

    namespace tokens = gf::theme::tokens;

    Elevation elevation(bool active) {
        if (active)
            return Elevation{.blur = static_cast<double>(tokens::kWindowShadowActiveBlur), .offsetY = static_cast<double>(tokens::kWindowShadowActiveOffsetY)};
        return Elevation{.blur = static_cast<double>(tokens::kWindowShadowInactiveBlur), .offsetY = static_cast<double>(tokens::kWindowShadowInactiveOffsetY)};
    }

    double profile(double d, double blur) {
        if (!(blur > 0.0))
            return d <= 0.0 ? kShare : 0.0;
        const double t = std::clamp((d + (kInset * blur)) / (kRange * blur), 0.0, 1.0);
        return kShare * std::pow(1.0 - t, kPower);
    }

    namespace {
        // How far the falloff reaches outside the shadow's box.
        double reach(const Elevation& elevation) {
            return (kRange - kInset) * elevation.blur;
        }
    } // namespace

    Fade Fade::at(double weight) {
        const double w = std::clamp(weight, 0.0, 1.0);
        return Fade{.from = w, .to = w, .startMs = 0};
    }

    double Fade::weight(double nowMs) const {
        const double way = std::abs(to - from);
        if (way <= 0.0)
            return to;
        const double duration = kFadeMs * way;
        const double s        = std::clamp((nowMs - startMs) / duration, 0.0, 1.0);
        return from + ((to - from) * s);
    }

    bool Fade::running(double nowMs) const {
        const double way = std::abs(to - from);
        return way > 0.0 && nowMs - startMs < kFadeMs * way;
    }

    Fade Fade::retarget(double target, double nowMs) const {
        const double t = std::clamp(target, 0.0, 1.0);
        if (t == to)
            return *this;
        return Fade{.from = weight(nowMs), .to = t, .startMs = nowMs};
    }

    double cornerRadius(double rounding, int borderSize, double roundingPower) {
        if (!(rounding > 0.0))
            return 0.0;
        const double border     = static_cast<double>(std::max(0, borderSize));
        const double correction = border * (std::numbers::sqrt2 - 1.0) * std::max(2.0 - roundingPower, 0.0);
        return (rounding + border) - correction;
    }

    Draw draw(const Box& frame, const Elevation& elevation, double corner, float scale) {
        Draw d;
        if (!(scale > 0.F) || !std::isfinite(frame.x) || !std::isfinite(frame.y) || !std::isfinite(frame.w) || !std::isfinite(frame.h))
            return d;
        const double s = static_cast<double>(scale);
        const double out = reach(elevation);
        const Box    full{.x = frame.x - out, .y = frame.y - out + elevation.offsetY, .w = frame.w + (2.0 * out), .h = frame.h + (2.0 * out)};
        // Hyprland returns before drawing a shadow whose logical box is under one pixel.
        if (full.w < 1.0 || full.h < 1.0)
            return d;
        d.box     = gf::rim::snap(full, s);
        // The falloff starts inside the frame. A window narrower than twice the inset keeps a falloff that meets in its middle.
        d.rangePx = static_cast<int>(std::min<double>(std::round(kRange * elevation.blur * s), std::floor(std::min(d.box.w, d.box.h) / 2.0)));
        d.roundPx = static_cast<int>(std::max(0.0, corner) * s);
        d.valid   = d.box.w >= 1.0 && d.box.h >= 1.0;
        return d;
    }

    Extents extents() {
        const Elevation a = elevation(true);
        const Elevation i = elevation(false);
        constexpr double kSlack = 2.0; // Hyprland's drop shadow reports 2 px more on every side
        const double     ar     = reach(a);
        const double     ir     = reach(i);
        return Extents{.left   = std::max(ar, ir) + kSlack,
                       .top    = std::max(ar - a.offsetY, ir - i.offsetY) + kSlack,
                       .right  = std::max(ar, ir) + kSlack,
                       .bottom = std::max(ar + a.offsetY, ir + i.offsetY) + kSlack};
    }

    Extents surfaceExtents(double titlebarHeight) {
        Extents e = extents();
        e.top += std::max(0.0, titlebarHeight);
        return e;
    }

    Box damageBox(const Box& frame) {
        const Extents e = extents();
        return Box{.x = frame.x - e.left, .y = frame.y - e.top, .w = frame.w + e.left + e.right, .h = frame.h + e.top + e.bottom};
    }

    bool draws(const WindowState& state) {
        return state.enabled && state.mapped && state.edged && !state.ownNoShadow && !state.fullscreen;
    }

} // namespace gf::shadow
