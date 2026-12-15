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
        // One optical size (docs/design-system.md, the Capsule component): in the box the cross spans kCloseSpan, the bar
        // kMinimizeSpan, the square's centre line kZoomSpan with a kZoomRadius corner, all centred. The box is sizePx device px,
        // so every length scales by sizePx / kGlyphSize. A stroke that runs along a row or a column of pixels is centred on
        // the device grid: on a pixel's centre for an odd stroke width, on a pixel edge for an even one, so the bar and the
        // square's sides fall on whole pixels instead of greying two rows (the UI audit of 2026-12-09, section 8.1).
        const double n     = sizePx;
        const double unit  = n / theme::kGlyphSize;
        // The stroke is drawn at its width in whole device pixels (1 at 1, 2 at 1.25, 3 at 2 for the 1.4 chrome weight), the width
        // onGrid centres it for: a 1.4 px stroke on a pixel's centre left a grey row either side (UI audit of 2026-12-12, P8). The
        // apps' WindowGlyph draws the same width (PixelGrid.stroke, ADR-0073).
        const long   width = std::max(1L, std::lround(strokePx));
        const double half  = std::min(static_cast<double>(width), n) / 2.0;
        const double mid   = n / 2.0;
        const auto   onGrid = [width](double v) { return width % 2 == 1 ? std::floor(v) + 0.5 : std::round(v); };

        std::vector<uint8_t> mask(static_cast<size_t>(sizePx) * static_cast<size_t>(sizePx), 0);
        const auto put = [&mask, sizePx, half](int x, int y, double d) {
            const double coverage = std::clamp(half - d + 0.5, 0.0, 1.0); // one-pixel ramp across the stroke edge
            mask[(static_cast<size_t>(y) * static_cast<size_t>(sizePx)) + static_cast<size_t>(x)] = static_cast<uint8_t>(std::lround(coverage * 255.0));
        };
        switch (button) {
            case Button::Close: {
                const double  h = std::min(theme::kCloseSpan * unit, n - (2 * half)) / 2.0;
                const Segment a{mid - h, mid - h, mid + h, mid + h};
                const Segment b{mid - h, mid + h, mid + h, mid - h};
                for (int y = 0; y < sizePx; ++y)
                    for (int x = 0; x < sizePx; ++x)
                        put(x, y, std::min(distanceToSegment(x + 0.5, y + 0.5, a), distanceToSegment(x + 0.5, y + 0.5, b)));
                break;
            }
            case Button::Minimize: {
                const double  h  = std::min(theme::kMinimizeSpan * unit, n - (2 * half)) / 2.0;
                const double  cy = std::clamp(onGrid(mid), half, n - half);
                const Segment bar{mid - h, cy, mid + h, cy};
                for (int y = 0; y < sizePx; ++y)
                    for (int x = 0; x < sizePx; ++x)
                        put(x, y, distanceToSegment(x + 0.5, y + 0.5, bar));
                break;
            }
            case Button::Zoom: {
                // The outline of a rounded square: its sides on the grid, mirrored so that the square stays centred and symmetric.
                const double lo = std::clamp(onGrid(mid - (theme::kZoomSpan * unit / 2.0)), half, mid);
                const double a  = mid - lo; // half the side, on the centre line
                const double r  = std::min(theme::kZoomRadius * unit, a);
                for (int y = 0; y < sizePx; ++y) {
                    for (int x = 0; x < sizePx; ++x) {
                        const double qx = std::abs(x + 0.5 - mid) - (a - r);
                        const double qy = std::abs(y + 0.5 - mid) - (a - r);
                        const double outside = std::hypot(std::max(qx, 0.0), std::max(qy, 0.0));
                        const double sd = outside + std::min(std::max(qx, qy), 0.0) - r;
                        put(x, y, std::abs(sd));
                    }
                }
                break;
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
            // A press shows on the button itself: its disc darkens (window.capsulePressedShade).
            if (look.disc[i] && state.pressed) {
                const auto&  c     = look.discColor[i];
                const auto   keep  = static_cast<float>(1.0 - theme::kPressedShade);
                look.discColor[i]  = theme::Rgba{.r = c.r * keep, .g = c.g * keep, .b = c.b * keep, .a = c.a};
            }
            if (look.disc[i])
                look.glyph[i] = button == Button::Close ? theme::kCloseGlyphColor : accent.accentText;
            else
                look.glyph[i] = lit && available ? ink : withAlpha(ink, tk::kWindowCapsuleInactiveGlyphOpacity);
        }
        return look;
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

    Rect clipWhereDrawn(const Rect& clip, const Rect& box, const Rect& drawnBox) {
        if (drawnBox == box || !(box.w > 0) || !(box.h > 0))
            return clip; // also NaN
        const double sx = drawnBox.w / box.w;
        const double sy = drawnBox.h / box.h;
        return Rect{.x = drawnBox.x + ((clip.x - box.x) * sx), .y = drawnBox.y + ((clip.y - box.y) * sy), .w = clip.w * sx, .h = clip.h * sy};
    }

    namespace {
        // box and clip intersected (an empty clip clips nothing); all zero when they do not meet.
        Rect clippedArea(const Rect& box, const Rect& clip) {
            const bool   clips = clip.w > 0 && clip.h > 0;
            const double x1    = clips ? std::max(box.x, clip.x) : box.x;
            const double y1    = clips ? std::max(box.y, clip.y) : box.y;
            const double x2    = clips ? std::min(box.x + box.w, clip.x + clip.w) : box.x + box.w;
            const double y2    = clips ? std::min(box.y + box.h, clip.y + clip.h) : box.y + box.h;
            if (!(x2 > x1) || !(y2 > y1)) // also NaN
                return {};
            return Rect{.x = x1, .y = y1, .w = x2 - x1, .h = y2 - y1};
        }
    } // namespace

    Rect clippedBounds(const Rect& box, const Rect& clip, double scale) {
        const Rect a = clippedArea(box, clip);
        if (!(scale > 0) || !(a.w > 0))
            return {};
        const double x1 = std::floor(a.x / scale);
        const double y1 = std::floor(a.y / scale);
        const double x2 = std::ceil((a.x + a.w) / scale);
        const double y2 = std::ceil((a.y + a.h) / scale);
        return Rect{.x = x1, .y = y1, .w = x2 - x1, .h = y2 - y1};
    }

    std::array<Rect, 2> clippedOpaque(const Rect& box, const Rect& clip, double scale, double roundPx) {
        std::array<Rect, 2> out{};
        const double        r = std::max(0.0, roundPx);
        if (!(scale > 0))
            return out;
        const std::array<Rect, 2> parts = {Rect{.x = box.x + r, .y = box.y, .w = box.w - (2 * r), .h = box.h}, Rect{.x = box.x, .y = box.y + r, .w = box.w, .h = box.h - (2 * r)}};
        for (size_t i = 0; i < out.size(); ++i) {
            if (!(parts[i].w > 0) || !(parts[i].h > 0))
                continue;
            const Rect   a  = clippedArea(parts[i], clip);
            const double x1 = std::ceil(a.x / scale);
            const double y1 = std::ceil(a.y / scale);
            const double x2 = std::floor((a.x + a.w) / scale);
            const double y2 = std::floor((a.y + a.h) / scale);
            if (a.w > 0 && x2 > x1 && y2 > y1)
                out[i] = Rect{.x = x1, .y = y1, .w = x2 - x1, .h = y2 - y1};
        }
        return out;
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
