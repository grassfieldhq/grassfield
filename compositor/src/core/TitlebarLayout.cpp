#include "TitlebarLayout.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <limits>

namespace gf::titlebar {

    namespace {
        size_t indexOf(Button button) {
            for (size_t i = 0; i < kButtonOrder.size(); ++i) {
                if (kButtonOrder[i] == button)
                    return i;
            }
            return 0;
        }

        HitTarget hitFor(Button button) {
            switch (button) {
                case Button::Close: return HitTarget::Close;
                case Button::Minimize: return HitTarget::Minimize;
                case Button::Zoom: return HitTarget::Zoom;
            }
            return HitTarget::None;
        }
    } // namespace

    Rect capsuleRect(double barWidth, const Metrics& m) {
        const double width = (2.0 * m.padding) + (3.0 * m.button) + (2.0 * m.gap);
        return Rect{
            .x = m.rightSide ? barWidth - m.inset - width : m.inset,
            .y = (m.height - m.capsuleHeight) / 2.0,
            .w = width,
            .h = m.capsuleHeight,
        };
    }

    Rect buttonRect(Button button, double barWidth, const Metrics& m) {
        const Rect   capsule = capsuleRect(barWidth, m);
        const double i       = static_cast<double>(indexOf(button));
        return Rect{
            .x = capsule.x + m.padding + (i * (m.button + m.gap)),
            .y = capsule.y + m.padding,
            .w = m.button,
            .h = m.button,
        };
    }

    Rect appZoomButton(bool titlebarRow, bool rightSide, double surfaceWidth) {
        if (titlebarRow)
            return buttonRect(Button::Zoom, surfaceWidth, Metrics{.height = theme::tokens::kWindowTitlebarHeight, .inset = theme::tokens::kWindowCapsuleInsetTitlebar, .rightSide = rightSide});
        return buttonRect(Button::Zoom, surfaceWidth, Metrics{.height = theme::tokens::kWindowUnifiedHeight, .inset = theme::tokens::kWindowCapsuleInsetUnified, .rightSide = rightSide});
    }

    HitTarget hitTest(double x, double y, double barWidth, const Metrics& m) {
        if (barWidth <= 0 || x < 0 || y < 0 || x >= barWidth || y >= m.height)
            return HitTarget::None;
        for (const Button button : kButtonOrder) {
            if (buttonRect(button, barWidth, m).contains(x, y))
                return hitFor(button);
        }
        return HitTarget::DragArea;
    }

    std::optional<Button> buttonForHit(HitTarget hit) {
        switch (hit) {
            case HitTarget::Close: return Button::Close;
            case HitTarget::Minimize: return Button::Minimize;
            case HitTarget::Zoom: return Button::Zoom;
            case HitTarget::None:
            case HitTarget::DragArea: return std::nullopt;
        }
        return std::nullopt;
    }

    Rect buttonGroupRect(double barWidth, const Metrics& m) {
        return capsuleRect(barWidth, m);
    }

    bool overButtonGroup(double x, double y, double barWidth, const Metrics& m) {
        if (barWidth <= 0 || x < 0 || y < 0 || x >= barWidth || y >= m.height)
            return false;
        return buttonGroupRect(barWidth, m).contains(x, y);
    }

    int glyphSizePx(int buttonPx, double ratio) {
        if (buttonPx <= 0 || !(ratio > 0) || ratio > 1)
            return 0;
        // Of the two whole sizes around the target, the one with the light's parity: (buttonPx - size) / 2 is whole.
        const int lower = static_cast<int>(std::floor(buttonPx * ratio));
        const int size  = ((buttonPx - lower) % 2 == 0) ? lower : lower + 1;
        return std::clamp(size, 1, std::min(buttonPx, theme::kMaxGlyphPx));
    }

    namespace {
        struct Segment {
            double x0, y0, x1, y1;
        };

        double distanceToSegment(double px, double py, const Segment& s) {
            const double dx  = s.x1 - s.x0;
            const double dy  = s.y1 - s.y0;
            const double len = (dx * dx) + (dy * dy);
            const double t   = len > 0 ? std::clamp((((px - s.x0) * dx) + ((py - s.y0) * dy)) / len, 0.0, 1.0) : 0.0;
            return std::hypot(px - (s.x0 + (t * dx)), py - (s.y0 + (t * dy)));
        }

        struct Point {
            double x, y;
        };

        // Signed distance from (px, py) to the triangle's boundary: positive inside, negative outside (the nearest edge
        // line's distance, exact enough for a one-pixel anti-aliasing ramp).
        double insideTriangle(double px, double py, const std::array<Point, 3>& t) {
            double inside = std::numeric_limits<double>::infinity();
            for (size_t i = 0; i < 3; ++i) {
                const Point& a     = t[i];
                const Point& b     = t[(i + 1) % 3];
                const Point& c     = t[(i + 2) % 3];
                const double ex    = b.x - a.x;
                const double ey    = b.y - a.y;
                const double len   = std::hypot(ex, ey);
                const double side  = (ex * (c.y - a.y)) - (ey * (c.x - a.x)); // the third corner is on the inner side
                const double cross = (ex * (py - a.y)) - (ey * (px - a.x));
                if (len <= 0)
                    return -1.0;
                inside = std::min(inside, (side >= 0 ? cross : -cross) / len);
            }
            return inside;
        }

        std::vector<uint8_t> arrowsMask(int sizePx) {
            const double                   n = sizePx;
            const std::array<Point, 3>     bottomLeft{Point{0, n}, Point{0, 0.5 * n}, Point{0.5 * n, n}};
            const std::array<Point, 3>     topRight{Point{n, 0}, Point{n, 0.5 * n}, Point{0.5 * n, 0}};
            std::vector<uint8_t>           mask(static_cast<size_t>(sizePx) * static_cast<size_t>(sizePx), 0);
            for (int y = 0; y < sizePx; ++y) {
                for (int x = 0; x < sizePx; ++x) {
                    const double d        = std::max(insideTriangle(x + 0.5, y + 0.5, bottomLeft), insideTriangle(x + 0.5, y + 0.5, topRight));
                    const double coverage = std::clamp(d + 0.5, 0.0, 1.0);
                    mask[(static_cast<size_t>(y) * static_cast<size_t>(sizePx)) + static_cast<size_t>(x)] = static_cast<uint8_t>(std::lround(coverage * 255.0));
                }
            }
            return mask;
        }
    } // namespace

    std::vector<uint8_t> glyphMask(Button button, int sizePx, double strokePx, bool fullScreenArrows) {
        if (sizePx < 1 || sizePx > theme::kMaxGlyphPx || !(strokePx > 0))
            return {};
        if (button == Button::Zoom && fullScreenArrows)
            return arrowsMask(sizePx);
        const double n    = sizePx;
        const double half = std::min(strokePx, n) / 2.0;
        // Ends inset by half a stroke: the round caps stay inside the square.
        const double lo  = half;
        const double hi  = n - half;
        const double mid = n / 2.0;

        std::array<Segment, 4> segments{};
        size_t                 count = 0;
        switch (button) {
            case Button::Close:
                segments[count++] = Segment{lo, lo, hi, hi};
                segments[count++] = Segment{lo, hi, hi, lo};
                break;
            case Button::Minimize: segments[count++] = Segment{lo, mid, hi, mid}; break;
            case Button::Zoom:
                // The square: its four sides (the round caps meet at the corners).
                segments[count++] = Segment{lo, lo, hi, lo};
                segments[count++] = Segment{hi, lo, hi, hi};
                segments[count++] = Segment{hi, hi, lo, hi};
                segments[count++] = Segment{lo, hi, lo, lo};
                break;
        }

        std::vector<uint8_t> mask(static_cast<size_t>(sizePx) * static_cast<size_t>(sizePx), 0);
        for (int y = 0; y < sizePx; ++y) {
            for (int x = 0; x < sizePx; ++x) {
                double d = n; // farther than any stroke
                for (size_t i = 0; i < count; ++i)
                    d = std::min(d, distanceToSegment(x + 0.5, y + 0.5, segments[i]));
                const double coverage = std::clamp(half - d + 0.5, 0.0, 1.0); // one-pixel ramp across the stroke edge
                mask[(static_cast<size_t>(y) * static_cast<size_t>(sizePx)) + static_cast<size_t>(x)] = static_cast<uint8_t>(std::lround(coverage * 255.0));
            }
        }
        return mask;
    }

    std::vector<uint8_t> premultipliedBgra(const std::vector<uint8_t>& mask, const theme::Rgba& color) {
        const auto channel = [](float v) { return std::clamp(static_cast<double>(v), 0.0, 1.0); };
        const double r = channel(color.r);
        const double g = channel(color.g);
        const double b = channel(color.b);
        const double a = channel(color.a);
        std::vector<uint8_t> out(mask.size() * 4);
        for (size_t i = 0; i < mask.size(); ++i) {
            const double alpha = a * (mask[i] / 255.0);
            out[(i * 4) + 0]   = static_cast<uint8_t>(std::lround(b * alpha * 255.0));
            out[(i * 4) + 1]   = static_cast<uint8_t>(std::lround(g * alpha * 255.0));
            out[(i * 4) + 2]   = static_cast<uint8_t>(std::lround(r * alpha * 255.0));
            out[(i * 4) + 3]   = static_cast<uint8_t>(std::lround(alpha * 255.0));
        }
        return out;
    }

    std::optional<AccentColors> parseAccentColors(std::string_view value) {
        // Three "#rrggbb", lower case, joined by commas: 23 characters.
        if (value.size() != 23 || value[7] != ',' || value[15] != ',')
            return std::nullopt;
        const auto hex = [&](size_t at) -> std::optional<theme::Rgba> {
            if (value[at] != '#')
                return std::nullopt;
            uint32_t rgb = 0;
            for (size_t i = at + 1; i < at + 7; ++i) {
                const char c = value[i];
                const int  v = c >= '0' && c <= '9' ? c - '0' : (c >= 'a' && c <= 'f' ? c - 'a' + 10 : -1);
                if (v < 0)
                    return std::nullopt;
                rgb = (rgb << 4U) | static_cast<uint32_t>(v);
            }
            return theme::fromHex(rgb);
        };
        const auto accent = hex(0);
        const auto text   = hex(8);
        const auto line   = hex(16);
        if (!accent || !text || !line)
            return std::nullopt;
        return AccentColors{.accent = *accent, .accentText = *text, .accentLine = *line};
    }

    namespace {
        // `color` at `alpha` over the opaque `background`: opaque.
        theme::Rgba over(const theme::Rgba& color, double alpha, const theme::Rgba& background) {
            const auto a   = static_cast<float>(std::clamp(alpha, 0.0, 1.0));
            const auto mix = [a](float fg, float bg) { return (fg * a) + (bg * (1.F - a)); };
            return theme::Rgba{.r = mix(color.r, background.r), .g = mix(color.g, background.g), .b = mix(color.b, background.b), .a = 1.F};
        }

        theme::Rgba withAlpha(theme::Rgba color, double alpha) {
            color.a = static_cast<float>(std::clamp(alpha, 0.0, 1.0));
            return color;
        }
    } // namespace

    CapsuleLook capsuleLook(const CapsuleState& state, const theme::Rgba& background, const theme::Rgba& ink, const AccentColors& accent,
                            theme::Appearance appearance) {
        namespace tk = theme::tokens;
        CapsuleLook look;
        const bool  tinted  = state.hovered || state.pressed;
        const auto& tone    = tinted ? accent.accent : ink;
        const double fill   = state.pressed ? tk::kWindowCapsulePressedOpacity
                            : state.hovered ? tk::kWindowCapsuleHoverTintOpacity
                            : state.windowActive ? (appearance == theme::Appearance::Dark ? tk::kWindowCapsuleFillOpacityDark : tk::kWindowCapsuleFillOpacityLight)
                                                 : 0.0;
        const double outline = tinted ? tk::kWindowCapsuleHoverOutlineOpacity : tk::kWindowCapsuleOutlineOpacity;
        look.edge            = over(tone, outline, background);
        look.fill            = over(tone, fill, background);
        const bool lit       = state.windowActive || tinted;
        for (const Button button : kButtonOrder) {
            const size_t i         = indexOf(button);
            const bool   available = state.available[i];
            look.disc[i]           = available && state.under == button;
            look.discColor[i]      = button == Button::Close ? theme::kCloseColor : accent.accent;
            if (look.disc[i])
                look.glyph[i] = button == Button::Close ? theme::kCloseGlyphColor : accent.accentText;
            else
                look.glyph[i] = lit && available ? ink : withAlpha(ink, tk::kWindowCapsuleInactiveGlyphOpacity);
        }
        return look;
    }

    double horizonLineInset(double rounding, double lineHeight) {
        if (!(rounding > 0) || !(lineHeight > 0))
            return 0.0;
        const double h = std::min(lineHeight, rounding);
        // The corner's circle (centre at `rounding` from both edges) crosses the line's bottom edge at this distance from the side.
        return rounding - std::sqrt((rounding * rounding) - ((rounding - h) * (rounding - h)));
    }

    CornerPatch contentCornerPatch(const Rect& bar, double rounding, const Rect& texture) {
        constexpr double TOL = 0.5; // half a logical pixel: surface sizes and positions are whole in practice
        if (!(rounding > 0) || !(bar.w >= 2 * rounding) || !(texture.w > 0) || !(texture.h > 0))
            return {};
        const Rect left{.x = bar.x, .y = bar.y + bar.h, .w = rounding, .h = rounding};
        const Rect right{.x = bar.x + bar.w - rounding, .y = bar.y + bar.h, .w = rounding, .h = rounding};
        const auto inside = [&texture](const Rect& r) {
            return r.x >= texture.x - TOL && r.y >= texture.y - TOL && r.x + r.w <= texture.x + texture.w + TOL && r.y + r.h <= texture.y + texture.h + TOL;
        };
        if (!inside(left) || !inside(right))
            return {};
        return CornerPatch{.valid = true, .left = left, .right = right};
    }

    int windowCornerPx(float rounding, float scale) {
        // Hyprland's float product, then the int conversion it does (toward zero); bounded so the conversion is defined.
        constexpr float MAX_PX = 1048576.F; // 2^20 device pixels, far past any output
        const float     px     = rounding * scale;
        if (!(px > 0.F)) // also NaN
            return 0;
        return static_cast<int>(std::min(px, MAX_PX));
    }

    double maxTitleWidth(double barWidth, const Metrics& m) {
        // Symmetric margins keep the title centred on the whole bar, whichever side the capsule is on.
        const Rect   capsule = capsuleRect(barWidth, Metrics{.height = m.height, .capsuleHeight = m.capsuleHeight, .button = m.button, .padding = m.padding, .gap = m.gap, .inset = m.inset, .titlePadding = m.titlePadding, .rightSide = false});
        const double margin  = capsule.x + capsule.w + m.titlePadding;
        return std::max(0.0, barWidth - (2.0 * margin));
    }

    TitlePlacement placeTitle(double barWidth, double textWidth, const Metrics& m) {
        const double available = maxTitleWidth(barWidth, m);
        if (available <= 0 || textWidth <= 0)
            return TitlePlacement{};

        const double width = std::min(textWidth, available);
        return TitlePlacement{
            .visible  = true,
            .x        = (barWidth - width) / 2.0,
            .maxWidth = available,
        };
    }

    CClickTracker::CClickTracker(uint32_t thresholdMs, double slop) : m_thresholdMs(thresholdMs), m_slop(slop) {}

    bool exceedsDragThreshold(double dx, double dy, double threshold) {
        return std::hypot(dx, dy) > threshold;
    }

    Rect unzoomedDragBox(const Rect& zoomed, double restoredW, double restoredH, double pressX, double pressY, double pointerX, double pointerY) {
        const double fraction = zoomed.w > 0 ? std::clamp((pressX - zoomed.x) / zoomed.w, 0.0, 1.0) : 0.5;
        const double offsetY  = std::min(pressY - zoomed.y, std::max(0.0, restoredH)); // never below the restored window
        return Rect{pointerX - (fraction * restoredW), pointerY - offsetY, restoredW, restoredH};
    }

    bool CClickTracker::press(uint32_t timeMs, double x, double y) {
        if (m_hasPrevious) {
            const uint32_t elapsed = timeMs - m_prevTimeMs; // unsigned: correct across 32-bit wrap-around
            if (elapsed <= m_thresholdMs && std::hypot(x - m_prevX, y - m_prevY) <= m_slop) {
                reset();
                return true;
            }
        }

        m_hasPrevious = true;
        m_prevTimeMs  = timeMs;
        m_prevX       = x;
        m_prevY       = y;
        return false;
    }

    void CClickTracker::reset() {
        m_hasPrevious = false;
    }

} // namespace gf::titlebar
