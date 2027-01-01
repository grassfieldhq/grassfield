#include "Drop.hpp"

#include "ThemeTokens.hpp"
#include "Within.hpp"

#include <algorithm>
#include <array>
#include <charconv>
#include <cmath>
#include <system_error>

namespace gf::drop {

    namespace tk = gf::theme::tokens;

    namespace {
        constexpr double mix(double a, double b, double t) {
            return a + ((b - a) * t);
        }

        // 0 until `from`, 1 from `to`, smooth between.
        double ramp(double from, double to, double x) {
            const double t = std::clamp((x - from) / (to - from), 0.0, 1.0);
            return t * t * (3 - (2 * t));
        }

        template <std::size_t N>
        double curve(const double (&c)[N], double t) {
            return gf::minimize::CCubicBezier{c[0], c[1], c[2], c[3]}(t);
        }

        Point centre(const Box& b) {
            return Point{b.x + (b.w / 2), b.y + (b.h / 2)};
        }

        Box around(const Point& c, double w, double h) {
            return Box{c.x - (w / 2), c.y - (h / 2), w, h};
        }

        double outside(double low, double size, double at) {
            return std::max({low - at, at - (low + size), 0.0});
        }

        // Where the neck's foot of radius `r` stands in `box`: the point nearest to `to`, close to the edge the neck leaves by. Along that edge
        // it is far enough from the ends for the melt not to swell the sides past the Mist's `margin`; past a corner, the more so as the neck
        // leaves by the other edge. A drop over `to` has no such edge.
        Point footIn(const Box& box, const Point& to, double r, double margin) {
            const double near = r * 0.6, far = r + kMelt - margin;
            const double x = outside(box.x, box.w, to.x), y = outside(box.y, box.h, to.y), sum = x + y;
            const double held = sum > 0 ? ramp(0, std::max(r, 1.0), sum) / sum : 0.0;
            const double ix = std::min(mix(near, far, held * y), box.w / 2), iy = std::min(mix(near, far, held * x), box.h / 2);
            return Point{within(to.x, box.x + ix, box.x + box.w - ix), within(to.y, box.y + iy, box.y + box.h - iy)};
        }

        void grow(Box& all, const Point& c, double r) {
            const double x0 = std::min(all.x, c.x - r), y0 = std::min(all.y, c.y - r);
            const double x1 = std::max(all.x + all.w, c.x + r), y1 = std::max(all.y + all.h, c.y + r);
            all = Box{x0, y0, x1 - x0, y1 - y0};
        }

        void hold(Box& all, const Box& b) {
            if (!(b.w > 0) || !(b.h > 0))
                return;
            const double x0 = std::min(all.x, b.x), y0 = std::min(all.y, b.y);
            all = Box{x0, y0, std::max(all.x + all.w, b.x + b.w) - x0, std::max(all.y + all.h, b.y + b.h) - y0};
        }

        // The path, in shares of it (docs/design-system.md section 8, Drop). The drop swells behind the icon, comes away on a neck that
        // thins as it goes, and lets go once most of the window is there.
        constexpr double kSeed         = 0.62; // the drop's size at the tile, a share of the tile's
        constexpr double kTileIn       = 0.10; // the Mist behind the icon is whole from here
        constexpr double kTileOut      = 0.62; // and leaves from here
        constexpr double kTileGone     = 0.92;
        constexpr double kThinFrom     = 0.12; // the neck thins from here
        constexpr double kLetGo        = 0.58; // to here, where it breaks
        constexpr double kNeckGone     = 0.86; // its two ends are back in the drop and in the tile
        constexpr double kThread       = 1.2;  // half the neck's width when it breaks
        constexpr double kPictureFrom  = 0.06; // the window's picture comes in
        constexpr double kPictureWhole = 0.34;
        constexpr double kRoundUntil   = 0.80; // the drop has the window's corners from this share of its width
        constexpr double kMargin       = 7.0;  // the Mist around the window on its way
        constexpr double kSettle       = 0.82; // the Mist goes and the window's own shadow comes
        constexpr double kNeckMost     = 58.0; // the neck's widest foot on the drop
    } // namespace

    double durationMs(Way way) {
        return way == Way::Out ? tk::kMotionDropOut : tk::kMotionDropIn;
    }

    double placeAt(Way way, double elapsedMs) {
        if (!std::isfinite(elapsedMs))
            return way == Way::Out ? 1 : 0;
        const double t = std::clamp(elapsedMs / durationMs(way), 0.0, 1.0);
        return way == Way::Out ? t : 1 - curve(tk::kMotionCurveDropIn, t);
    }

    double elapsedFor(Way way, double place) {
        const double p = std::isfinite(place) ? std::clamp(place, 0.0, 1.0) : (way == Way::Out ? 1.0 : 0.0);
        if (way == Way::Out)
            return p * durationMs(way);
        // The way in is monotone: found by halving, to well under a millisecond.
        double lo = 0, hi = 1;
        for (int i = 0; i < 24; ++i) {
            const double mid = (lo + hi) / 2;
            (1 - curve(tk::kMotionCurveDropIn, mid) > p ? lo : hi) = mid;
        }
        return (lo + hi) / 2 * durationMs(way);
    }

    Shape shapeAt(const Box& window, double radius, const Box& tile, double place, bool neck, const Box& whole) {
        Shape s;
        if (!(place < 1)) { // the window, and nothing else
            s.window = Body{window, std::min(radius, std::min(window.w, window.h) / 2)};
            s.bounds = window;
            hold(s.bounds, whole);
            return s;
        }
        const double p    = std::max(place, 0.0);
        const Point  from = centre(tile), to = centre(window);
        const double seed = std::min(tile.w, tile.h) * kSeed;
        // It rises before it widens: the way first, then the size.
        const double rise = curve(tk::kMotionCurveDropRise, p);
        const double size = curve(tk::kMotionCurveDropGrow, p);
        const double w = std::max(1.0, mix(seed, window.w, size)), h = std::max(1.0, mix(seed, window.h, size));
        const Box    box   = around(Point{mix(from.x, to.x, rise), mix(from.y, to.y, rise)}, w, h);
        const double wide  = window.w > seed ? std::clamp((w - seed) / (window.w - seed), 0.0, 1.0) : 1.0;
        const double round = std::min(w, h) / 2;
        s.window           = Body{box, std::min(round, mix(round, radius, ramp(0, kRoundUntil, wide)))};
        s.margin           = kMargin * (1 - ramp(kSettle, 1, p));
        s.picture          = static_cast<float>(ramp(kPictureFrom, kPictureWhole, p));
        s.mist             = static_cast<float>(1 - ramp(kSettle, 1, p));
        s.outside          = static_cast<float>(ramp(kSettle, 1, p));

        const double swell = ramp(0, kTileIn, p) * (1 - ramp(kTileOut, kTileGone, p));
        const double half  = std::min(tile.w, tile.h) / 2;
        if (swell > 0)
            s.tile = Body{around(from, tile.w * swell, tile.h * swell), half * 0.72 * swell};

        // The neck, from the icon to the nearest point of the drop. None where the window covers the tile.
        const double foot  = std::min(kNeckMost, half * 0.55 + w * 0.10);
        const double thin  = ramp(kThinFrom, kLetGo, p);
        const double cut   = ramp(kLetGo, kNeckGone, p);
        const double ra    = mix(half * 0.78, half * 0.42, thin);
        const double rb    = std::min(mix(foot, foot * 0.5, thin), std::min(w, h) / 2);
        const Point  b     = footIn(box, from, rb, s.margin);
        const double reach = std::hypot(b.x - from.x, b.y - from.y);
        if (neck && reach > 1 && swell > 0 && cut < 1) {
            if (cut <= 0) {
                const double middle = (ra + rb) / 2;
                s.necks[0]          = Neck{from, b, ra, rb, std::max(0.0, middle - kThread) * mix(0.15, 1, thin)};
                s.neckCount         = 1;
            } else {
                const double k = (1 - cut) / 2, q = 1 - (cut * cut * 0.7);
                const Point  m1{mix(from.x, b.x, k), mix(from.y, b.y, k)}, m2{mix(b.x, from.x, k), mix(b.y, from.y, k)};
                s.necks[0]  = Neck{from, m1, ra * q, kThread * (1 - cut), ra * q * 0.25};
                s.necks[1]  = Neck{b, m2, rb * q, kThread * (1 - cut), rb * q * 0.25};
                s.neckCount = 2;
            }
        }

        Box all{box.x - s.margin, box.y - s.margin, box.w + (2 * s.margin), box.h + (2 * s.margin)};
        if (swell > 0)
            grow(all, from, std::max(s.tile.box.w, s.tile.box.h) / 2);
        for (std::size_t i = 0; i < s.neckCount; ++i) {
            grow(all, s.necks[i].a, s.necks[i].ra);
            grow(all, s.necks[i].b, s.necks[i].rb);
        }
        // Two parts that melt together swell past both by a quarter of the melt at most.
        const double more = kShadow + (kMelt / 4);
        s.bounds          = Box{all.x - more, all.y - more, all.w + (2 * more), all.h + (2 * more)};
        if (s.outside > 0 && window.w > 0 && window.h > 0) { // where the picture has it, at the picture's size
            const Box    picture = pictureBox(window, s.window);
            const double k = picture.w / window.w, l = picture.h / window.h;
            hold(s.bounds, Box{picture.x + ((whole.x - window.x) * k), picture.y + ((whole.y - window.y) * l), whole.w * k, whole.h * l});
        }
        return s;
    }

    Box pathBounds(const Box& window, const Box& tile, const Box& whole) {
        // The window passes its size by a little before it settles.
        const double past = std::max(window.w, window.h) * 0.02, more = kShadow + kMelt + kMargin + past;
        const double x0 = std::min(window.x, tile.x) - more, y0 = std::min(window.y, tile.y) - more;
        const double x1 = std::max(window.x + window.w, tile.x + tile.w) + more, y1 = std::max(window.y + window.h, tile.y + tile.h) + more;
        Box          all{x0, y0, x1 - x0, y1 - y0};
        if (whole.w > 0 && whole.h > 0)
            hold(all, Box{whole.x - past, whole.y - past, whole.w + (2 * past), whole.h + (2 * past)});
        return all;
    }

    Box pictureBox(const Box& window, const Body& body) {
        if (window.w <= 0 || window.h <= 0)
            return body.box;
        const double k = std::max(body.box.w / window.w, body.box.h / window.h);
        return Box{body.box.x + ((body.box.w - (window.w * k)) / 2), body.box.y, window.w * k, window.h * k};
    }

    std::optional<Style> styleWith(Style style, std::string_view key, std::string_view value) {
        const bool on = value == "true";
        if (!on && value != "false")
            return std::nullopt;
        if (key == kConfigNeck)
            style.neck = on;
        else if (key == kConfigPlain)
            style.plain = on;
        else
            return std::nullopt;
        return style;
    }

    std::vector<Home> parseHomes(std::string_view text) {
        std::vector<Home> homes;
        while (!text.empty() && homes.size() < kMaxHomes) {
            const auto       end   = text.find(';');
            std::string_view entry = text.substr(0, end);
            text                   = end == std::string_view::npos ? std::string_view{} : text.substr(end + 1);
            const auto space       = entry.find(' ');
            const auto address     = space == std::string_view::npos ? std::nullopt : gf::minimize::parseAddress(entry.substr(0, space));
            if (!address)
                continue;
            entry.remove_prefix(space);
            std::array<int, 4> n{};
            bool               ok = true;
            for (int& value : n) {
                if (!entry.starts_with(' ')) {
                    ok = false;
                    break;
                }
                entry.remove_prefix(1);
                const auto [rest, error] = std::from_chars(entry.data(), entry.data() + entry.size(), value);
                if (error != std::errc{}) {
                    ok = false;
                    break;
                }
                entry.remove_prefix(static_cast<std::size_t>(rest - entry.data()));
            }
            if (ok && entry.empty() && n[2] > 0 && n[3] > 0)
                homes.push_back(Home{.address = *address, .tile = Box{static_cast<double>(n[0]), static_cast<double>(n[1]), static_cast<double>(n[2]), static_cast<double>(n[3])}});
        }
        return homes;
    }

    bool LateFrames::late(double intervalMs) {
        m_row = intervalMs >= kLateMs ? m_row + 1 : 0;
        return m_row >= 2;
    }

} // namespace gf::drop
