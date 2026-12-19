#include "Sprout.hpp"

#include "ThemeTokens.hpp"

#include <algorithm>
#include <cmath>

namespace gf::sprout {

    namespace {
        bool sameId(std::string_view a, std::string_view b) {
            const auto lower = [](char c) { return c >= 'A' && c <= 'Z' ? static_cast<char>(c - 'A' + 'a') : c; };
            return a.size() == b.size() && std::ranges::equal(a, b, {}, lower, lower);
        }
    } // namespace

    bool isValidAppId(std::string_view appId) {
        if (appId.empty() || appId.size() > 255)
            return false;
        return std::ranges::all_of(appId, [](char c) {
            return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-';
        });
    }

    bool announce(std::vector<Launch>& pending, std::string_view appId, const Box& tile, std::span<const Box> monitors, int64_t nowMs) {
        if (!isValidAppId(appId) || !gf::minimize::isValidTarget(tile, monitors))
            return false;
        std::erase_if(pending, [&](const Launch& l) { return sameId(l.appId, appId) || nowMs - l.atMs > kLaunchWindowMs; });
        if (pending.size() >= kMaxPending)
            pending.erase(pending.begin(), pending.begin() + static_cast<std::ptrdiff_t>(pending.size() - kMaxPending + 1));
        pending.push_back(Launch{std::string(appId), tile, nowMs});
        return true;
    }

    std::optional<Launch> take(std::vector<Launch>& pending, std::string_view appId, int64_t nowMs) {
        std::erase_if(pending, [&](const Launch& l) { return nowMs - l.atMs > kLaunchWindowMs || nowMs < l.atMs; });
        const auto it = std::ranges::find_if(pending, [&](const Launch& l) { return sameId(l.appId, appId); });
        if (it == pending.end())
            return std::nullopt;
        Launch out = *it;
        std::erase_if(pending, [&](const Launch& l) { return l.atMs == out.atMs && l.tile == out.tile; });
        return out;
    }

    Point origin(const Box& tile, const Box& window) {
        const double cx = tile.x + tile.w / 2 - window.x;
        const double cy = tile.y + tile.h / 2 - window.y;
        return Point{std::clamp(cx, 0.0, std::max(0.0, window.w)), std::clamp(cy, 0.0, std::max(0.0, window.h))};
    }

    Box boxAt(const Box& window, const Point& o, double scale) {
        return Box{window.x + o.x * (1 - scale), window.y + o.y * (1 - scale), window.w * scale, window.h * scale};
    }

    double scaleAt(double t) {
        namespace tk = gf::theme::tokens;
        static constexpr gf::minimize::CCubicBezier curve{tk::kMotionCurveSprout[0], tk::kMotionCurveSprout[1], tk::kMotionCurveSprout[2],
                                                          tk::kMotionCurveSprout[3]};
        const double from = tk::kMotionSproutFrom;
        return from + (1 - from) * curve(std::clamp(t, 0.0, 1.0));
    }

} // namespace gf::sprout
