#include "core/Theme.hpp"
#include "core/TitlebarLayout.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <limits>
#include <sstream>
#include <string>
#include <utility>

using namespace gf::titlebar;

// The capsule (cahier des charges R-4.1.3, R-4.1.6; docs/design-system.md, the Capsule component): the apps' WindowControls
// and the plugin's titlebar draw the same one, from the window.* tokens.
TEST(TitlebarLayout, DefaultMetricsAreTheCapsules) {
    const Metrics m;
    EXPECT_DOUBLE_EQ(m.height, 32.0);
    EXPECT_DOUBLE_EQ(m.capsuleHeight, 26.0);
    EXPECT_DOUBLE_EQ(m.button, 22.0);
    EXPECT_DOUBLE_EQ(m.padding, 2.0);
    EXPECT_DOUBLE_EQ(m.gap, 1.0);
    EXPECT_DOUBLE_EQ(m.inset, 4.0);
    EXPECT_FALSE(m.rightSide) << "left by default (R-4.1.5)";
}

TEST(TitlebarLayout, TheCapsuleIsCentredAndInsetOnItsSide) {
    const Rect c = capsuleRect(400);
    EXPECT_EQ(c, (Rect{4, 3, 72, 26}));
    EXPECT_DOUBLE_EQ(c.y + (c.h / 2.0), 16.0) << "centred in the 32 px bar";
    const Rect r = capsuleRect(400, Metrics{.rightSide = true});
    EXPECT_EQ(r, (Rect{400 - 4 - 72, 3, 72, 26})) << "as far from the right edge";
    // Concentric with the window's 17 px corner: its end stays inside it.
    EXPECT_LE(gf::theme::kCapsuleInset + gf::theme::kCapsuleRadius, 17.0);
}

TEST(TitlebarLayout, ButtonsAreInsideTheCapsuleCloseMinimizeZoom) {
    EXPECT_EQ(buttonRect(Button::Close, 400), (Rect{6, 5, 22, 22}));
    EXPECT_EQ(buttonRect(Button::Minimize, 400), (Rect{29, 5, 22, 22}));
    EXPECT_EQ(buttonRect(Button::Zoom, 400), (Rect{52, 5, 22, 22}));
    const Rect c = capsuleRect(400);
    for (const auto b : kButtonOrder) {
        const Rect r = buttonRect(b, 400);
        EXPECT_GE(r.x, c.x);
        EXPECT_LE(r.x + r.w, c.x + c.w);
        EXPECT_GE(r.y, c.y);
        EXPECT_LE(r.y + r.h, c.y + c.h);
    }
    // On the right side the order stays close, minimize, zoom from the capsule's left end.
    const Metrics right{.rightSide = true};
    EXPECT_LT(buttonRect(Button::Close, 400, right).x, buttonRect(Button::Zoom, 400, right).x);
    EXPECT_DOUBLE_EQ(buttonRect(Button::Zoom, 400, right).x + 22 + 2, 400 - 4);
}

TEST(TitlebarLayout, HitTestButtonSquares) {
    EXPECT_EQ(hitTest(17, 16, 400), HitTarget::Close);
    EXPECT_EQ(hitTest(40, 16, 400), HitTarget::Minimize);
    EXPECT_EQ(hitTest(63, 16, 400), HitTarget::Zoom);
    EXPECT_EQ(hitTest(6, 5, 400), HitTarget::Close) << "the square's corner";
    EXPECT_EQ(hitTest(28.5, 16, 400), HitTarget::DragArea) << "the 1 px between two buttons";
    EXPECT_EQ(hitTest(4.5, 16, 400), HitTarget::DragArea) << "the capsule's padding";
    EXPECT_EQ(hitTest(383, 16, 400, Metrics{.rightSide = true}), HitTarget::Zoom);
    EXPECT_EQ(hitTest(358, 16, 400, Metrics{.rightSide = true}), HitTarget::Minimize);
    EXPECT_EQ(hitTest(17, 16, 400, Metrics{.rightSide = true}), HitTarget::DragArea);
}

TEST(TitlebarLayout, HitTestRestOfBarIsDragArea) {
    EXPECT_EQ(hitTest(200, 16, 400), HitTarget::DragArea);
    EXPECT_EQ(hitTest(399.5, 31.5, 400), HitTarget::DragArea);
    EXPECT_EQ(hitTest(0, 0, 400), HitTarget::DragArea);
    EXPECT_EQ(hitTest(17, 2.5, 400), HitTarget::DragArea);  // above the capsule
    EXPECT_EQ(hitTest(17, 30.5, 400), HitTarget::DragArea); // below it
}

TEST(TitlebarLayout, HitTestOutsideIsNone) {
    EXPECT_EQ(hitTest(-1, 16, 400), HitTarget::None);
    EXPECT_EQ(hitTest(400, 16, 400), HitTarget::None);
    EXPECT_EQ(hitTest(200, 32, 400), HitTarget::None);
    EXPECT_EQ(hitTest(200, -0.1, 400), HitTarget::None);
    EXPECT_EQ(hitTest(16, 16, 0), HitTarget::None);
}

TEST(TitlebarLayout, ButtonForHit) {
    EXPECT_EQ(buttonForHit(HitTarget::Close), Button::Close);
    EXPECT_EQ(buttonForHit(HitTarget::Minimize), Button::Minimize);
    EXPECT_EQ(buttonForHit(HitTarget::Zoom), Button::Zoom);
    EXPECT_FALSE(buttonForHit(HitTarget::DragArea).has_value());
    EXPECT_FALSE(buttonForHit(HitTarget::None).has_value());
}

TEST(TitlebarLayout, TitleIsCenteredOnTheWholeBar) {
    const auto p = placeTitle(800, 100);
    ASSERT_TRUE(p.visible);
    EXPECT_DOUBLE_EQ(p.x, 350.0);
    EXPECT_DOUBLE_EQ(p.maxWidth, 800 - (2 * (76 + 8)));
    const auto q = placeTitle(800, 100, Metrics{.rightSide = true});
    EXPECT_DOUBLE_EQ(q.x, p.x) << "the same margin whichever side the capsule is on";
    EXPECT_DOUBLE_EQ(q.maxWidth, p.maxWidth);
}

TEST(TitlebarLayout, LongTitleIsClampedClearOfTheCapsule) {
    const auto p = placeTitle(300, 1000);
    ASSERT_TRUE(p.visible);
    EXPECT_DOUBLE_EQ(p.maxWidth, 300 - 168);
    EXPECT_DOUBLE_EQ(p.x, 84.0); // the capsule ends at 76, plus 8 px padding
}

TEST(TitlebarLayout, TitleHiddenWhenNoRoom) {
    EXPECT_FALSE(placeTitle(168, 10).visible);
    EXPECT_FALSE(placeTitle(100, 10).visible);
    EXPECT_FALSE(placeTitle(800, 0).visible);
    EXPECT_DOUBLE_EQ(maxTitleWidth(100), 0.0);
}

// ---- the capsule as the pointer sees it ----

TEST(ButtonGroup, IsTheCapsule) {
    EXPECT_EQ(buttonGroupRect(400), capsuleRect(400));
    for (const double x : {17.0, 28.5, 40.0, 51.5, 63.0, 4.5, 75.5})
        EXPECT_TRUE(overButtonGroup(x, 16, 400)) << x;
    // Every point that hits a button is over the capsule (half-pixel grid).
    for (int ix = 0; ix < 160; ++ix) {
        for (int iy = 0; iy < 64; ++iy) {
            const double x = ix / 2.0;
            const double y = iy / 2.0;
            if (buttonForHit(hitTest(x, y, 400))) {
                EXPECT_TRUE(overButtonGroup(x, y, 400)) << x << "," << y;
            }
        }
    }
}

TEST(ButtonGroup, ElsewhereOnTheBarIsNotOverTheCapsule) {
    EXPECT_FALSE(overButtonGroup(76.5, 16, 400)); // right of the capsule
    EXPECT_FALSE(overButtonGroup(17, 2, 400));    // above it
    EXPECT_FALSE(overButtonGroup(17, 30, 400));   // below it
    EXPECT_FALSE(overButtonGroup(200, 16, 400));
    EXPECT_FALSE(overButtonGroup(16, 16, 0)); // no bar
    EXPECT_FALSE(overButtonGroup(16, 16, 12)); // bar narrower than the pointer's x
    EXPECT_FALSE(overButtonGroup(-1, 16, 400));
}

TEST(GlyphSize, AboutTheRatioWithTheLightsParity) {
    // The ratio is window.capsuleGlyphSize / window.capsuleButtonSize = 10 / 22.
    EXPECT_EQ(glyphSizePx(22), 10); // scale 1: 10, (22 - 10) / 2 = 6 px each side
    EXPECT_EQ(glyphSizePx(28), 12); // scale 1.25 (27.5 -> 28) and 2 (a 14 pt button): 12.7 -> 12
    EXPECT_EQ(glyphSizePx(44), 20); // scale 2: 20
    EXPECT_EQ(glyphSizePx(14), 6);  // 6.4 -> 6: (14 - 6) / 2 = 4 px each side
    EXPECT_EQ(glyphSizePx(21), 9);  // scale 1.5 of a 14 pt button: 9.5 -> 9, odd like 21
    EXPECT_EQ(glyphSizePx(1), 1);
    EXPECT_EQ(glyphSizePx(0), 0);
    EXPECT_EQ(glyphSizePx(-4), 0);
    EXPECT_EQ(glyphSizePx(14, 0), 0);
    EXPECT_EQ(glyphSizePx(14, 1.5), 0);
    EXPECT_LE(glyphSizePx(10000), gf::theme::kMaxGlyphPx);
}

namespace {
    uint8_t at(const std::vector<uint8_t>& mask, int n, int x, int y) {
        return mask[(static_cast<size_t>(y) * static_cast<size_t>(n)) + static_cast<size_t>(x)];
    }
} // namespace

TEST(GlyphMask, CloseIsASymmetricCross) {
    const int  n    = 16;
    const auto mask = glyphMask(Button::Close, n, 0.12 * 28);
    ASSERT_EQ(mask.size(), static_cast<size_t>(n * n));
    for (int y = 0; y < n; ++y) {
        for (int x = 0; x < n; ++x) {
            EXPECT_EQ(at(mask, n, x, y), at(mask, n, y, x)) << "transpose " << x << "," << y;
            EXPECT_EQ(at(mask, n, x, y), at(mask, n, n - 1 - x, y)) << "mirror " << x << "," << y;
        }
    }
    EXPECT_EQ(at(mask, n, 7, 7), 255);  // the crossing
    EXPECT_GT(at(mask, n, 3, 3), 200);  // the arms run to window.capsuleCloseSpan of the box (7 of 10)
    EXPECT_EQ(at(mask, n, 0, 0), 0);    // and stop short of its corners (one optical size: the UI audit of 2026-12-09, 8.1)
    EXPECT_EQ(at(mask, n, 7, 0), 0);    // nothing in the middle of an edge
    EXPECT_EQ(at(mask, n, 0, 7), 0);
}

TEST(GlyphMask, AtOneTheBarIsOneCrispRow) {
    // At scale 1 the 1.4 stroke is one device pixel wide: the bar sits on a pixel's centre, one row whole, its neighbours empty
    // (drawn at its whole width, UI audit of 2026-12-12, P8: a 1.4 px stroke left them grey).
    const int  n    = 10;
    const auto mask = glyphMask(Button::Minimize, n, gf::theme::kGlyphStroke);
    ASSERT_EQ(mask.size(), static_cast<size_t>(n * n));
    for (int x = 2; x < n - 2; ++x) {
        EXPECT_EQ(at(mask, n, x, 5), 255) << x;
        EXPECT_EQ(at(mask, n, x, 4), 0) << x;
        EXPECT_EQ(at(mask, n, x, 6), 0) << x;
    }
    EXPECT_LT(at(mask, n, 0, 5), 255) << "the bar spans window.capsuleMinimizeSpan: only its round cap reaches the box's first pixel";
    EXPECT_EQ(at(mask, n, 5, 0), 0) << "nothing above it";
}

TEST(GlyphMask, MinimizeIsOneHorizontalBar) {
    const int  n    = 8;
    const auto mask = glyphMask(Button::Minimize, n, 0.12 * 14);
    ASSERT_EQ(mask.size(), static_cast<size_t>(n * n));
    for (int x = 1; x < n - 1; ++x) {
        EXPECT_GT(at(mask, n, x, 3), 200) << x; // the two middle rows
        EXPECT_GT(at(mask, n, x, 4), 200) << x;
        EXPECT_EQ(at(mask, n, x, 0), 0) << x;
        EXPECT_EQ(at(mask, n, x, n - 1), 0) << x;
    }
    for (int y = 0; y < n; ++y)
        EXPECT_EQ(at(mask, n, 0, y), at(mask, n, n - 1, y)) << y;
}

TEST(GlyphMask, ZoomIsASquare) {
    // The square's outline (R-4.1.7: told apart by its symbol), never a plus: its sides are drawn, its middle is empty. Its centre
    // line spans window.capsuleZoomSpan (7 of 10, here 8.4 of 12 put on the grid: 8), sides on pixel edges for a 2 px stroke,
    // a rounded corner (window.capsuleZoomRadius).
    const int  n    = 12;
    const auto mask = glyphMask(Button::Zoom, n, 1.6);
    ASSERT_EQ(mask.size(), static_cast<size_t>(n * n));
    EXPECT_EQ(at(mask, n, 6, 6), 0) << "an empty middle";
    EXPECT_GT(at(mask, n, 6, 1), 200) << "the top side";
    EXPECT_GT(at(mask, n, 6, 2), 200);
    EXPECT_GT(at(mask, n, 1, 6), 200) << "the left side";
    EXPECT_GT(at(mask, n, n - 2, 6), 200) << "the right side";
    EXPECT_GT(at(mask, n, 6, n - 2), 200) << "the bottom side";
    EXPECT_EQ(at(mask, n, 6, 0), 0) << "inside its box, not on its edge";
    EXPECT_LT(at(mask, n, 1, 1), at(mask, n, 6, 1)) << "a rounded corner";
    for (int y = 0; y < n; ++y) {
        for (int x = 0; x < n; ++x) {
            EXPECT_EQ(at(mask, n, x, y), at(mask, n, y, x)) << x << "," << y;
            EXPECT_EQ(at(mask, n, x, y), at(mask, n, n - 1 - x, y)) << x << "," << y;
        }
    }
}

TEST(GlyphMask, RefusesInvalidSizes) {
    EXPECT_TRUE(glyphMask(Button::Close, 0, 2).empty());
    EXPECT_TRUE(glyphMask(Button::Close, -3, 2).empty());
    EXPECT_TRUE(glyphMask(Button::Close, gf::theme::kMaxGlyphPx + 1, 2).empty());
    EXPECT_TRUE(glyphMask(Button::Close, 8, 0).empty());
    EXPECT_TRUE(glyphMask(Button::Close, 8, -1).empty());
    EXPECT_EQ(glyphMask(Button::Zoom, 1, 50).size(), 1U); // stroke wider than the square: clamped
}

TEST(GlyphMask, PremultipliedPixels) {
    const std::vector<uint8_t> mask{0, 255, 128};
    const auto px = premultipliedBgra(mask, gf::theme::Rgba{.r = 0.F, .g = 0.F, .b = 0.F, .a = 0.62F});
    ASSERT_EQ(px.size(), 12U);
    EXPECT_EQ(px[3], 0);   // transparent where the mask is empty
    EXPECT_EQ(px[7], 158); // 62 % opaque black under full coverage
    EXPECT_EQ(px[4], 0);
    EXPECT_EQ(px[11], 79); // half coverage
    const auto red = premultipliedBgra({255}, gf::theme::Rgba{.r = 1.F, .g = 0.F, .b = 0.F, .a = 0.5F});
    EXPECT_EQ(red[0], 0);   // B
    EXPECT_EQ(red[2], 128); // R premultiplied by alpha
    EXPECT_EQ(red[3], 128);
}

// ---- the capsule's look (R-4.1.2, R-4.1.3, R-4.1.7) ----

namespace {
    bool sameColor(const gf::theme::Rgba& a, const gf::theme::Rgba& b) {
        return a.r == b.r && a.g == b.g && a.b == b.b && a.a == b.a;
    }
    bool near(const gf::theme::Rgba& a, const gf::theme::Rgba& b) {
        return std::abs(a.r - b.r) < 1e-4F && std::abs(a.g - b.g) < 1e-4F && std::abs(a.b - b.b) < 1e-4F && std::abs(a.a - b.a) < 1e-4F;
    }
    gf::theme::Rgba mix(const gf::theme::Rgba& c, double alpha, const gf::theme::Rgba& bg) {
        const auto a = static_cast<float>(alpha);
        return gf::theme::Rgba{.r = (c.r * a) + (bg.r * (1 - a)), .g = (c.g * a) + (bg.g * (1 - a)), .b = (c.b * a) + (bg.b * (1 - a)), .a = 1.F};
    }
} // namespace

TEST(CapsuleLook, MonochromeAtRest) {
    using namespace gf::theme;
    namespace t       = tokens;
    const auto pal    = titlebarPalette(Appearance::Light);
    const auto look   = capsuleLook(CapsuleState{}, pal.background, pal.ink, AccentColors{}, Appearance::Light);
    EXPECT_TRUE(near(look.fill, mix(pal.ink, t::kWindowCapsuleFillOpacityLight, pal.background))) << "the ink, lightly";
    EXPECT_TRUE(near(look.edge, mix(pal.ink, t::kWindowCapsuleOutlineOpacity, pal.background)));
    for (size_t i = 0; i < 3; ++i) {
        EXPECT_FALSE(look.disc[i]) << "no colour at rest";
        EXPECT_TRUE(sameColor(look.glyph[i], pal.ink)) << "symbols always shown";
    }
    const auto dark = capsuleLook(CapsuleState{}, titlebarPalette(Appearance::Dark).background, titlebarPalette(Appearance::Dark).ink, AccentColors{}, Appearance::Dark);
    EXPECT_TRUE(near(dark.fill, mix(titlebarPalette(Appearance::Dark).ink, t::kWindowCapsuleFillOpacityDark, titlebarPalette(Appearance::Dark).background)));
}

TEST(CapsuleLook, AnInactiveWindowKeepsTheOutlineAndDimsTheSymbols) {
    using namespace gf::theme;
    const auto pal  = titlebarPalette(Appearance::Dark);
    const auto look = capsuleLook(CapsuleState{.windowActive = false}, pal.background, pal.ink, AccentColors{}, Appearance::Dark);
    EXPECT_TRUE(near(look.fill, pal.background)) << "no fill";
    for (size_t i = 0; i < 3; ++i)
        EXPECT_FLOAT_EQ(look.glyph[i].a, static_cast<float>(tokens::kWindowCapsuleInactiveGlyphOpacity));
}

TEST(CapsuleLook, ThePointerBringsTheAccentAndFillsTheButtonUnderIt) {
    using namespace gf::theme;
    const auto         pal = titlebarPalette(Appearance::Light);
    const AccentColors accent{.accent = fromHex(0x2A6CDF), .accentText = fromHex(0xFFFFFF), .accentLine = fromHex(0x2A6CDF)};
    auto look = capsuleLook(CapsuleState{.hovered = true, .under = Button::Close}, pal.background, pal.ink, accent, Appearance::Light);
    EXPECT_TRUE(near(look.fill, mix(accent.accent, tokens::kWindowCapsuleHoverTintOpacity, pal.background)));
    EXPECT_TRUE(near(look.edge, mix(accent.accent, tokens::kWindowCapsuleHoverOutlineOpacity, pal.background)));
    EXPECT_TRUE(look.disc[0]);
    EXPECT_TRUE(sameColor(look.discColor[0], kCloseColor)) << "close is Terre";
    EXPECT_TRUE(sameColor(look.glyph[0], kCloseGlyphColor)) << "with a white symbol";
    EXPECT_FALSE(look.disc[1]);
    look = capsuleLook(CapsuleState{.hovered = true, .under = Button::Zoom}, pal.background, pal.ink, accent, Appearance::Light);
    EXPECT_TRUE(look.disc[2]);
    EXPECT_TRUE(sameColor(look.discColor[2], accent.accent)) << "zoom takes the accent";
    EXPECT_TRUE(sameColor(look.glyph[2], accent.accentText));
    look = capsuleLook(CapsuleState{.hovered = true, .pressed = true}, pal.background, pal.ink, accent, Appearance::Light);
    EXPECT_TRUE(near(look.fill, mix(accent.accent, tokens::kWindowCapsulePressedOpacity, pal.background)));
}

TEST(CapsuleLook, AnUnavailableButtonHasNoDiscAndADimmedSymbol) {
    using namespace gf::theme;
    const auto pal  = titlebarPalette(Appearance::Light);
    const auto look = capsuleLook(CapsuleState{.hovered = true, .under = Button::Minimize, .available = {true, false, true}}, pal.background, pal.ink, AccentColors{},
                                  Appearance::Light);
    EXPECT_FALSE(look.disc[1]);
    EXPECT_FLOAT_EQ(look.glyph[1].a, static_cast<float>(tokens::kWindowCapsuleInactiveGlyphOpacity));
}

TEST(CapsuleLook, APressShowsOnTheButton) {
    // The disc of the pressed button darkens by window.capsulePressedShade (the UI audit of 2026-12-09, section 8.1).
    using namespace gf::theme;
    const auto pal     = titlebarPalette(Appearance::Light);
    const auto hovered = capsuleLook(CapsuleState{.hovered = true, .under = Button::Close}, pal.background, pal.ink, AccentColors{}, Appearance::Light);
    const auto pressed = capsuleLook(CapsuleState{.hovered = true, .pressed = true, .under = Button::Close}, pal.background, pal.ink, AccentColors{}, Appearance::Light);
    ASSERT_TRUE(hovered.disc[0] && pressed.disc[0]);
    EXPECT_TRUE(sameColor(hovered.discColor[0], kCloseColor));
    EXPECT_NEAR(pressed.discColor[0].r, kCloseColor.r * (1.0 - kPressedShade), 1e-4);
    EXPECT_NEAR(pressed.discColor[0].g, kCloseColor.g * (1.0 - kPressedShade), 1e-4);
    EXPECT_NEAR(pressed.discColor[0].b, kCloseColor.b * (1.0 - kPressedShade), 1e-4);
    EXPECT_TRUE(sameColor(pressed.discColor[1], hovered.discColor[1])) << "only the pressed button darkens";
}

TEST(CapsuleLook, TheWhiteSymbolHoldsOnTerre) {
    using namespace gf::theme;
    const auto lum = [](const Rgba& c) {
        const auto f = [](float v) { return v <= 0.04045F ? v / 12.92F : std::pow((v + 0.055F) / 1.055F, 2.4F); };
        return (0.2126F * f(c.r)) + (0.7152F * f(c.g)) + (0.0722F * f(c.b));
    };
    const float ratio = (lum(kCloseGlyphColor) + 0.05F) / (lum(kCloseColor) + 0.05F);
    EXPECT_GE(ratio, 4.5F) << "R-4.1.3: 6.1:1";
}

TEST(AccentColors, OnlyThreeLowerCaseHexColours) {
    using gf::theme::fromHex;
    const auto c = parseAccentColors("#27723f,#ffffff,#8fcb9b");
    ASSERT_TRUE(c.has_value());
    const AccentColors v = c.value_or(AccentColors{});
    EXPECT_TRUE(sameColor(v.accent, fromHex(0x27723F)));
    EXPECT_TRUE(sameColor(v.accentText, fromHex(0xFFFFFF)));
    EXPECT_TRUE(sameColor(v.accentLine, fromHex(0x8FCB9B)));
    for (const auto* bad : {"", "#27723f,#ffffff", "#27723F,#ffffff,#8fcb9b", "#27723f;#ffffff;#8fcb9b", "#27723g,#ffffff,#8fcb9b", "#27723f,#ffffff,#8fcb9b,"})
        EXPECT_FALSE(parseAccentColors(bad).has_value()) << bad;
}

// ---- content corners under the bar ----

TEST(ContentCornerPatch, SquaresUnderBothEndsOfTheBar) {
    const Rect bar{100, 50, 700, 32};
    const Rect texture{100, 82, 700, 500}; // the surface right below the bar
    const auto p = contentCornerPatch(bar, 26, texture);
    ASSERT_TRUE(p.valid);
    EXPECT_EQ(p.left, (Rect{100, 82, 26, 26}));
    EXPECT_EQ(p.right, (Rect{774, 82, 26, 26}));
}

TEST(ContentCornerPatch, TextureWithClientShadowMargins) {
    // A client-side-decorated surface: its texture extends 20 px beyond the window geometry on every side.
    const auto p = contentCornerPatch(Rect{100, 50, 700, 32}, 12, Rect{80, 62, 740, 540});
    ASSERT_TRUE(p.valid);
    EXPECT_EQ(p.left, (Rect{100, 82, 12, 12}));
}

TEST(ContentCornerPatch, InvalidWhenTheMappingWouldBeAGuess) {
    const Rect bar{100, 50, 700, 32};
    EXPECT_FALSE(contentCornerPatch(bar, 0, Rect{100, 82, 700, 500}).valid);   // no rounding
    EXPECT_FALSE(contentCornerPatch(bar, -3, Rect{100, 82, 700, 500}).valid);
    EXPECT_FALSE(contentCornerPatch(Rect{100, 50, 40, 32}, 26, Rect{100, 82, 40, 500}).valid); // narrower than two squares
    EXPECT_FALSE(contentCornerPatch(bar, 26, Rect{100, 82, 600, 500}).valid);  // surface narrower than the bar (resizing)
    EXPECT_FALSE(contentCornerPatch(bar, 26, Rect{100, 90, 700, 500}).valid);  // surface below the bar's bottom edge
    EXPECT_FALSE(contentCornerPatch(bar, 26, Rect{100, 82, 700, 10}).valid);   // shorter than the square
    EXPECT_FALSE(contentCornerPatch(bar, 26, Rect{100, 82, 0, 0}).valid);
    EXPECT_TRUE(contentCornerPatch(bar, 26, Rect{100.4, 82.4, 699.6, 500}).valid); // sub-pixel rounding tolerated
}

// ---- a clip box where the renderer draws (GF-RQ-300) ----

namespace {
    // Hyprland 0.57.2's canvas for a transformed window (ElementRenderer.cpp, drawTransformedWindow): the source box (logical,
    // monitor-local) grown by one device pixel, made whole device pixels (Render::pixelBoxForLogical); the window's pass is
    // drawn into it with a render modifier that translates by minus the canvas's origin, applied to each element's box
    // (drawRect, renderRect) and not to its clip box.
    Rect canvasFor(const Rect& sourceLogical, double scale) {
        const double pad = 1.0 / scale;
        const double x1  = std::floor((sourceLogical.x - pad) * scale);
        const double y1  = std::floor((sourceLogical.y - pad) * scale);
        const double x2  = std::ceil((sourceLogical.x + sourceLogical.w + pad) * scale);
        const double y2  = std::ceil((sourceLogical.y + sourceLogical.h + pad) * scale);
        return Rect{x1, y1, x2 - x1, y2 - y1};
    }
    Rect translated(const Rect& r, double dx, double dy) {
        return Rect{r.x + dx, r.y + dy, r.w, r.h};
    }
    Rect intersection(const Rect& a, const Rect& b) {
        const double x1 = std::max(a.x, b.x);
        const double y1 = std::max(a.y, b.y);
        const double x2 = std::min(a.x + a.w, b.x + b.w);
        const double y2 = std::min(a.y + a.h, b.y + b.h);
        return x2 > x1 && y2 > y1 ? Rect{x1, y1, x2 - x1, y2 - y1} : Rect{};
    }
    Rect devicePixels(const Rect& logical, double scale) {
        return Rect{std::round(logical.x * scale), std::round(logical.y * scale), std::round(logical.w * scale), std::round(logical.h * scale)};
    }
} // namespace

TEST(ClipWhereDrawn, UnchangedInAMonitorsPass) {
    // The normal view: the renderer draws the box where it was placed, so the clip is the one the titlebar gave, exactly.
    const Rect bg{500, 250, 750, 90};
    const Rect clip{500, 250, 750, 40};
    EXPECT_EQ(clipWhereDrawn(clip, bg, bg), clip);
    EXPECT_EQ(clipWhereDrawn(clip, Rect{}, Rect{3, 4, 0, 0}), clip) << "a box without area: nothing to map by";
}

TEST(ClipWhereDrawn, TheBarsBackgroundKeepsItsBandInTheOverviewsCanvas) {
    // GF-RQ-300 at 1.25: a window in the overview is drawn by its own pass into a canvas around it. The bar (32 pt) of a
    // window at (400, 200), 600 x 400 under it, rounding 22.1 pt (27 px): its background is a rect 2 x rounding taller than
    // the bar, clipped to the bar's band.
    const double scale = 1.25;
    const Rect   barLogical{400, 200, 600, 32};
    const Rect   windowLogical{400, 200, 600, 432}; // bar and surface (the canvas's source box, no shadow)
    const double rounding = 22.1;
    const Rect   bgLogical{barLogical.x, barLogical.y, barLogical.w, barLogical.h + (2 * rounding)};
    const Rect   bg       = devicePixels(bgLogical, scale);
    const Rect   clip     = devicePixels(barLogical, scale);

    const Rect canvas = canvasFor(windowLogical, scale);
    const Rect drawn  = translated(bg, -canvas.x, -canvas.y); // what the renderer does to the element's box
    const Rect bounds{0, 0, canvas.w, canvas.h};              // the canvas buffer
    const Rect band = translated(clip, -canvas.x, -canvas.y); // where the bar lies in the canvas

    // Before the fix: the clip box stayed at the window's place on the monitor; nothing of the background is drawn.
    EXPECT_EQ(intersection(intersection(drawn, clip), bounds), Rect{}) << "the defect this guards against";

    // The clip box goes where the box is drawn: the background covers the bar's whole band, inside the canvas, and nothing
    // below it.
    const Rect mapped = clipWhereDrawn(clip, bg, drawn);
    EXPECT_EQ(mapped, band);
    EXPECT_EQ(intersection(intersection(drawn, mapped), bounds), band);
    EXPECT_GT(band.y, 0.0);
    EXPECT_LE(band.y + band.h, canvas.h);
}

TEST(ClipWhereDrawn, TheContentsCornersFollowTheTextureIntoTheCanvas) {
    // The content's corners (contentCornerPatch): the surface's texture drawn whole, clipped to a square under each end of
    // the bar. At scale 1 in the overview's canvas the square lands on the same pixels of the texture as in the normal view.
    const Rect bar{300, 120, 700, 32};
    const Rect texture{300, 152, 700, 500};
    const auto patch = contentCornerPatch(bar, 26, texture);
    ASSERT_TRUE(patch.valid);
    const Rect canvas = canvasFor(Rect{300, 120, 700, 532}, 1.0);
    const Rect drawn  = translated(texture, -canvas.x, -canvas.y);
    for (const auto& square : {patch.left, patch.right}) {
        const Rect mapped = clipWhereDrawn(square, texture, drawn);
        EXPECT_EQ(mapped, translated(square, -canvas.x, -canvas.y));
        EXPECT_EQ(mapped.x - drawn.x, square.x - texture.x) << "the same texture pixels";
        EXPECT_EQ(mapped.y - drawn.y, square.y - texture.y);
    }
}

TEST(ClipWhereDrawn, ScaledWithTheBox) {
    // A render modifier that scales (RMOD_TYPE_SCALE): the clip is scaled with the box, about the same origin.
    EXPECT_EQ(clipWhereDrawn(Rect{110, 20, 100, 30}, Rect{100, 20, 200, 90}, Rect{50, 10, 100, 45}), (Rect{55, 10, 50, 15}));
}

TEST(ClippedBounds, WhereTheBarsBackgroundDrawsInLogicalPixels) {
    // The bar's background at 1.25: a rect 2 x 27 px taller than the 40 px band it is clipped to. The pass learns the band
    // only, rounded outward (a damage test may not miss a pixel it draws).
    const Rect bg{500, 250, 750, 94};
    const Rect band{500, 250, 750, 40};
    EXPECT_EQ(clippedBounds(bg, band, 1.25), (Rect{400, 200, 600, 32}));
    EXPECT_EQ(clippedBounds(Rect{501, 251, 10, 10}, Rect{}, 1.25), (Rect{400, 200, 9, 9})) << "no clip: the box, rounded outward";
    EXPECT_EQ(clippedBounds(bg, Rect{0, 0, 100, 100}, 1.25), Rect{}) << "the clip misses the box";
    EXPECT_EQ(clippedBounds(bg, band, 0), Rect{});
}

TEST(ClippedBounds, TheOpaqueBandLeavesTheCornersOut) {
    // Opaque: the band without the background's two 27 px top corners, rounded inward (claiming a pixel it does not cover
    // would let the pass skip what shows through there): the full-height band between the corners, and the full-width
    // band below them down to the clip.
    const Rect bg{500, 250, 750, 94};
    const Rect band{500, 250, 750, 40};
    const auto o = clippedOpaque(bg, band, 1.25, 27);
    EXPECT_EQ(o[0], (Rect{422, 200, 556, 32}));
    EXPECT_EQ(o[1], (Rect{400, 222, 600, 10}));
    for (const auto& r : o) {
        EXPECT_GE(r.y, 200.0) << "inside the bar (logical 400, 200, 600 x 32)";
        EXPECT_LE(r.y + r.h, 232.0);
    }
    // Hyprland's own CRectPassElement::opaqueRegion intersects its logical box with the device-pixel clip: at 1.25 that
    // would claim logical y 250-276, inside the content under the bar. No corner: one band, the whole bar.
    const auto square = clippedOpaque(bg, band, 1.25, 0);
    EXPECT_EQ(square[0], (Rect{400, 200, 600, 32}));
    EXPECT_EQ(square[1], (Rect{400, 200, 600, 32}));
    const auto none = clippedOpaque(bg, Rect{0, 0, 100, 100}, 1.25, 27);
    EXPECT_EQ(none[0], Rect{});
    EXPECT_EQ(none[1], Rect{});
    EXPECT_EQ(clippedOpaque(bg, band, 0, 27)[0], Rect{});
}

TEST(ClipWhereDrawn, EveryClippedElementOfTheTitlebarGoesThroughIt) {
    // The glue cannot run here: read Titlebar.cpp. Each clip box it gives a pass element is queued in a CClippedPass, which
    // places it where the renderer draws (a CRectPassElement or CTexPassElement queued with its clip box as is loses it in
    // the overview's canvas, GF-RQ-300); inside CClippedPass the mapped element is handed to the renderer (out.emplace_back).
    std::ifstream in(std::filesystem::path{GF_PLUGIN_SOURCE_DIR} / "Titlebar.cpp");
    ASSERT_TRUE(in.good());
    std::stringstream text;
    text << in.rdbuf();
    const std::string source = text.str();
    int               clips  = 0;
    for (size_t at = source.find("clipBox"); at != std::string::npos; at = source.find("clipBox", at + 1)) {
        const size_t eq = source.find_first_not_of(' ', at + 7);
        if (eq == std::string::npos || source.compare(eq, 2, "= ") != 0)
            continue; // not an assignment
        ++clips;
        const size_t queued  = source.find("addPassElement(", at);
        const size_t handed  = source.find("out.emplace_back(", at);
        const size_t next    = std::min(queued, handed);
        ASSERT_NE(next, std::string::npos) << "a clip box at offset " << at << " is never drawn";
        const std::string line = source.substr(next, source.find('\n', next) - next);
        EXPECT_TRUE(line.find("CClippedPass<") != std::string::npos || line.starts_with("out.emplace_back(makeUnique<Element>"))
            << "a clip box queued outside CClippedPass: " << line;
    }
    EXPECT_GE(clips, 3) << "the background, the content's corners and CClippedPass's own";
}

// ---- the window's corner in device pixels ----

TEST(WindowCornerPx, TheBarsCornerIsCutAsHyprlandCutsTheSurfaces) {
    // rounding 17 at power 2.6: CWindow::rounding() 22.1 pt (ADR-0024 C-1). Hyprland 0.56.2 draws 27 px at 1.25 (27.6 cut),
    // measured on GF-REF: the bar's top corners and the rim take the same 27, not 28.
    const float corner = 17.F * 2.6F / 2.F;
    EXPECT_EQ(windowCornerPx(corner, 1.25F), 27);
    EXPECT_EQ(windowCornerPx(corner, 1.F), 22);
    EXPECT_EQ(windowCornerPx(corner, 1.5F), 33);
    EXPECT_EQ(windowCornerPx(corner, 2.F), 44);
    // The former rounding 20 (26 pt): 32 px at 1.25 (32.5 cut), where the bar drew 33.
    EXPECT_EQ(windowCornerPx(20.F * 2.6F / 2.F, 1.25F), 32);
    // rounding 16 and 18 at 1.25, as measured: 26 and 29 px.
    EXPECT_EQ(windowCornerPx(16.F * 2.6F / 2.F, 1.25F), 26);
    EXPECT_EQ(windowCornerPx(18.F * 2.6F / 2.F, 1.25F), 29);
}

TEST(WindowCornerPx, NoRoundingIsASquareCorner) {
    EXPECT_EQ(windowCornerPx(0.F, 1.25F), 0);
    EXPECT_EQ(windowCornerPx(-4.F, 1.25F), 0);
    EXPECT_EQ(windowCornerPx(22.1F, 0.F), 0);
    EXPECT_EQ(windowCornerPx(std::numeric_limits<float>::quiet_NaN(), 1.F), 0);
    EXPECT_EQ(windowCornerPx(0.9F, 1.F), 0) << "under one device pixel: square, as Hyprland's int";
    EXPECT_GT(windowCornerPx(std::numeric_limits<float>::infinity(), 1.F), 0) << "bounded, never undefined";
}

TEST(ClickTracker, TwoQuickPressesAreADoubleClick) {
    CClickTracker t;
    EXPECT_FALSE(t.press(1000, 100, 10));
    EXPECT_TRUE(t.press(1000 + gf::theme::kDoubleClickMs, 102, 11));
}

TEST(ClickTracker, SlowSecondPressIsNotADoubleClick) {
    CClickTracker t(400, 4);
    EXPECT_FALSE(t.press(1000, 100, 10));
    EXPECT_FALSE(t.press(1401, 100, 10));
    // ...but it starts a new sequence
    EXPECT_TRUE(t.press(1500, 100, 10));
}

TEST(ClickTracker, MovedSecondPressIsNotADoubleClick) {
    CClickTracker t(400, 4);
    EXPECT_FALSE(t.press(1000, 100, 10));
    EXPECT_FALSE(t.press(1100, 105, 10));
}

TEST(ClickTracker, ThirdPressStartsANewSequence) {
    CClickTracker t(400, 4);
    EXPECT_FALSE(t.press(1000, 100, 10));
    EXPECT_TRUE(t.press(1100, 100, 10));
    EXPECT_FALSE(t.press(1200, 100, 10));
    EXPECT_TRUE(t.press(1300, 100, 10));
}

TEST(ClickTracker, HandlesTimestampWrapAround) {
    CClickTracker t(400, 4);
    EXPECT_FALSE(t.press(UINT32_MAX - 50, 100, 10));
    EXPECT_TRUE(t.press(100, 100, 10)); // 151 ms later across the wrap
}

TEST(ClickTracker, ResetForgetsThePreviousPress) {
    CClickTracker t(400, 4);
    EXPECT_FALSE(t.press(1000, 100, 10));
    t.reset();
    EXPECT_FALSE(t.press(1100, 100, 10));
}

TEST(DragThreshold, ClickJitterNeverMovesTheWindow) {
    // FR8 regression: the first click of a double-click on a maximized bar wrote the maximized box into
    // the floating geometry. A press that stays within the threshold is a click.
    EXPECT_FALSE(exceedsDragThreshold(0, 0));
    EXPECT_FALSE(exceedsDragThreshold(3, 0));
    EXPECT_FALSE(exceedsDragThreshold(0, -4));          // exactly the threshold: still a click
    EXPECT_FALSE(exceedsDragThreshold(2.8, 2.8));       // diagonal, distance 3.96
    // Any press-release that may still be the first half of a double-click stays a click.
    EXPECT_GE(gf::theme::kDragThreshold, gf::theme::kDoubleClickSlop);
}

TEST(DragThreshold, TravelBeyondTheThresholdIsADrag) {
    EXPECT_TRUE(exceedsDragThreshold(4.01, 0));
    EXPECT_TRUE(exceedsDragThreshold(-3, -3));          // distance 4.24
    EXPECT_TRUE(exceedsDragThreshold(0, 120));
    EXPECT_TRUE(exceedsDragThreshold(1, 1, 1.0));       // custom threshold
}

TEST(UnzoomedDragBox, KeepsThePointerOnTheTitlebarAtTheSameFraction) {
    // Maximized surface 1920x950 at (1440,53) (the titlebar is above it, 25..53); press on the bar at 25% of
    // the width, 14 px above the surface. Floating size 700x500.
    const Rect zoomed{1440, 53, 1920, 950};
    const Rect box = unzoomedDragBox(zoomed, 700, 500, 1440 + 480, 53 - 14, 2440, 400);
    EXPECT_DOUBLE_EQ(box.w, 700);
    EXPECT_DOUBLE_EQ(box.h, 500);
    EXPECT_DOUBLE_EQ(box.x, 2440 - (0.25 * 700)); // pointer still at 25% of the window width
    EXPECT_DOUBLE_EQ(box.y, 400 + 14);            // pointer still 14 px above the surface: on the titlebar
}

TEST(UnzoomedDragBox, ClampsDegenerateInput) {
    const Rect zoomed{0, 0, 1000, 800};
    // Press left of the box (should not happen): the fraction is clamped into the window.
    Rect box = unzoomedDragBox(zoomed, 400, 300, -50, -10, 100, 100);
    EXPECT_DOUBLE_EQ(box.x, 100);
    EXPECT_DOUBLE_EQ(box.y, 110);
    // Press below the restored height: the window never ends up above the pointer.
    box = unzoomedDragBox(zoomed, 400, 300, 5000, 2000, 100, 100);
    EXPECT_DOUBLE_EQ(box.x, 100 - 400);
    EXPECT_DOUBLE_EQ(box.y, 100 - 300);
    // Zero-width maximized box: centered under the pointer.
    box = unzoomedDragBox(Rect{0, 0, 0, 0}, 400, 300, 0, 0, 500, 500);
    EXPECT_DOUBLE_EQ(box.x, 300);
}

TEST(Theme, ColorsAreGrassfieldValues) {
    using namespace gf::theme;
    // Close under the pointer is Terre #9B4A35 with a white symbol (R-4.1.3, Q-10); the default accent is Vert Grassfield v2.
    EXPECT_FLOAT_EQ(kCloseColor.r, 0x9B / 255.F);
    EXPECT_FLOAT_EQ(kCloseColor.g, 0x4A / 255.F);
    EXPECT_FLOAT_EQ(kCloseColor.b, 0x35 / 255.F);
    EXPECT_FLOAT_EQ(kCloseGlyphColor.r, 1.F);
    EXPECT_FLOAT_EQ(kDefaultAccent.g, 0x72 / 255.F);
    // The window's own colours (ADR-0039 Q8, step 21), vegetal since palette v2 (cahier R-5.5.2, docs/design-system.md § 2.2):
    // #1F2722 and #FBFCFA (green above red and blue); before, the warm #2B2925 and #FDFCF9 (ADR-0040), and a band of its own
    // (#2A2824, #EFECE7).
    EXPECT_FLOAT_EQ(titlebarPalette(Appearance::Dark).background.r, 31 / 255.F);
    EXPECT_FLOAT_EQ(titlebarPalette(Appearance::Dark).background.g, 39 / 255.F);
    EXPECT_FLOAT_EQ(titlebarPalette(Appearance::Dark).background.b, 34 / 255.F);
    EXPECT_FLOAT_EQ(titlebarPalette(Appearance::Light).background.r, 251 / 255.F);
    EXPECT_FLOAT_EQ(titlebarPalette(Appearance::Light).background.g, 252 / 255.F);
    EXPECT_FLOAT_EQ(titlebarPalette(Appearance::Light).background.b, 250 / 255.F);
    EXPECT_FLOAT_EQ(titlebarPalette(Appearance::Light).background.a, 1.F);
}

// Audit UX-06 / D-8: both appearances come from the design tokens (ui/tokens/tokens.json "titlebar", ThemeTokens.hpp).
TEST(Theme, PaletteComesFromTheTokensForBothAppearances) {
    using namespace gf::theme;
    const auto same = [](const Rgba& a, const Rgba& b) { return a.r == b.r && a.g == b.g && a.b == b.b && a.a == b.a; };
    const auto dark  = titlebarPalette(Appearance::Dark);
    const auto light = titlebarPalette(Appearance::Light);
    EXPECT_TRUE(same(dark.background, fromHex(tokens::kTitlebarBackgroundDark)));
    EXPECT_TRUE(same(light.background, fromHex(tokens::kTitlebarBackgroundLight)));
    EXPECT_TRUE(same(dark.title, fromHex(tokens::kTitlebarTitleDark, static_cast<float>(tokens::kTitlebarTitleOpacity))));
    EXPECT_TRUE(same(light.title, fromHex(tokens::kTitlebarTitleLight, static_cast<float>(tokens::kTitlebarTitleOpacity))));
    EXPECT_TRUE(same(dark.ink, fromHex(tokens::kTitlebarTitleDark))) << "the capsule's ink: the title colour at full strength";
    EXPECT_TRUE(same(light.ink, fromHex(tokens::kTitlebarTitleLight)));
    EXPECT_TRUE(same(light.previewTint, fromHex(tokens::kTitlebarPreviewTintLight, static_cast<float>(tokens::kTitlebarPreviewTintAlpha))));
    EXPECT_TRUE(same(dark.previewRim, fromHex(tokens::kTitlebarPreviewRimDark, static_cast<float>(tokens::kTitlebarPreviewRimOpacity))));
    // The hairline under the bar: the apps' separator, black at 0.08 in the light appearance, white at 0.16 in the dark one
    // (ADR-0039 Q8, step 21), one point wide.
    EXPECT_TRUE(same(light.rule, fromHex(0x000000, 0.08F)));
    EXPECT_TRUE(same(dark.rule, fromHex(0xFFFFFF, 0.16F)));
    EXPECT_DOUBLE_EQ(kTitlebarRuleWidth, 1.0);
    // A light bar and dark text in the light appearance, the reverse in the dark one; the title readable on its bar.
    const auto luma = [](const Rgba& c) { return (0.2126F * c.r) + (0.7152F * c.g) + (0.0722F * c.b); };
    EXPECT_GT(luma(light.background), 0.8F);
    EXPECT_LT(luma(dark.background), 0.2F);
    EXPECT_GT(luma(light.background) - luma(light.title), 0.5F);
    EXPECT_GT(luma(dark.title) - luma(dark.background), 0.5F);
    // The preview is translucent (the blur behind it shows through) and has an edge of its own.
    EXPECT_GT(dark.previewTint.a, 0.F);
    EXPECT_LT(dark.previewTint.a, 1.F);
    EXPECT_GT(kTilePreviewRim, 0.0);
    EXPECT_EQ(kDefaultAppearance, Appearance::Dark) << "Grassfield's default until the shell pushes its appearance";
}

TEST(TitlebarLayout, AGrassfieldAppsZoomButtonSitsInItsRow) {
    // The plugin's titlebar row ("info" role): the plugin's own capsule.
    const Rect titlebar = appZoomButton(true, false, 400);
    EXPECT_EQ(titlebar, buttonRect(Button::Zoom, 400)) << "the titlebar row is the plugin's own";
    // The unified toolbar row: the capsule 13 px from the side, centred in 52 px (ui/Grassfield/Ui/WindowActions.js).
    const Rect unified = appZoomButton(false, false, 400);
    EXPECT_DOUBLE_EQ(unified.x, 13 + 2 + (2 * 23));
    EXPECT_DOUBLE_EQ(unified.y + unified.h / 2, 26);
    EXPECT_DOUBLE_EQ(unified.w, 22);
    // On the right side (R-4.1.5): from the surface's right edge.
    const Rect right = appZoomButton(false, true, 400);
    EXPECT_DOUBLE_EQ(right.x + right.w + 2 + 13, 400);
    EXPECT_DOUBLE_EQ(appZoomButton(true, true, 400).x, buttonRect(Button::Zoom, 400, Metrics{.rightSide = true}).x);
}
