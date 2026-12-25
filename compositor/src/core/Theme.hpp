#pragma once

// Grassfield titlebar constants (S2 / M1 decorations).
//
// Single source of the plugin's visual values. The colours of the chrome come from the design tokens
// (ui/tokens/tokens.json groups "titlebar" and "window", generated into ThemeTokens.hpp, ADR-0003); the metrics below are
// still plain literals (tests/compositor/titlebar_geometry.sh reads them) and must equal the "window" tokens the apps
// draw their own lights with (ADR-0015 P7): checked at compile time below and in compositor/tests/ClientChromeTest.cpp.
// Grassfield's own values, not Apple's. No Hyprland includes: this header is used by the unit tests.

#include "ThemeTokens.hpp"

#include <cstdint>

namespace gf::theme {

    // Straight (non-premultiplied) RGBA, each channel in [0, 1].
    struct Rgba {
        float r = 0.F;
        float g = 0.F;
        float b = 0.F;
        float a = 1.F;
    };

    constexpr Rgba fromRgb8(uint8_t r, uint8_t g, uint8_t b, float a = 1.F) {
        return Rgba{static_cast<float>(r) / 255.F, static_cast<float>(g) / 255.F, static_cast<float>(b) / 255.F, a};
    }

    constexpr Rgba fromHex(uint32_t rgb, float a = 1.F) {
        return fromRgb8(static_cast<uint8_t>((rgb >> 16) & 0xFF), static_cast<uint8_t>((rgb >> 8) & 0xFF), static_cast<uint8_t>(rgb & 0xFF), a);
    }

    // ---- Metrics (logical pixels at scale 1) ----
    // The capsule (cahier des charges R-4.1.3, R-4.1.6; docs/design-system.md, the Capsule component): the plugin's titlebar
    // draws the capsule the apps draw (ui/Grassfield/Ui/WindowControls.qml), from the same window.* tokens: one capsule 26 high
    // in the 32 px bar, three 22 px buttons inside it (2 px padding, 1 px apart), 4 px from the window's side (concentric with
    // its 17 px corner). Plain literals: tests/compositor/titlebar_geometry.sh reads them from this file.
    // Overview and Stages draw the same band: ui/tokens/tokens.json overview.windowTitlebarHeight follows
    // kTitlebarHeight, and core/Stages.hpp uses it directly.
    inline constexpr double kTitlebarHeight  = 32.0;
    inline constexpr double kCapsuleHeight   = 26.0;
    inline constexpr double kCapsuleButton   = 22.0;
    inline constexpr double kCapsulePadding  = 2.0;
    inline constexpr double kCapsuleGap      = 1.0;
    inline constexpr double kCapsuleInset    = 4.0; // the window's side -> the capsule's end
    inline constexpr double kCapsuleRadius   = kCapsuleHeight / 2.0;
    inline constexpr double kTitlePadding    = 8.0; // min gap between the capsule and the title

    // ---- Symbols: x (close), - (minimize), a square (zoom), always shown (R-4.1.7) ----
    // One optical size for the three (docs/design-system.md, the Capsule component; the UI audit of 2026-12-09, section 8.1): in a
    // kGlyphSize box the cross spans kCloseSpan, the bar kMinimizeSpan, the square's centre line kZoomSpan with a kZoomRadius corner,
    // all centred, one kGlyphStroke. The apps' WindowGlyph.qml draws the same.
    inline constexpr double kGlyphSize    = 10.0; // the symbol's box
    inline constexpr double kGlyphStroke  = 1.4;  // its stroke
    inline constexpr double kCloseSpan    = 7.0;
    inline constexpr double kMinimizeSpan = 8.0;
    inline constexpr double kZoomSpan     = 7.0;
    inline constexpr double kZoomRadius   = 1.25;
    inline constexpr double kPressedShade = 0.12; // black over the disc of a pressed button
    inline constexpr int    kMaxGlyphPx  = 256;  // larger glyph textures are refused (device px)

    // ---- Title text ----
    // The size is passed to Hyprland's renderText as it was written: whether it counts points or pixels there decides if 13 is
    // window.titleSize's 15 px (UI audit of 2026-12-12, T9: not verified, Hyprland's headers are needed to read it).
    inline constexpr int         kTitleFontSizePt = 13;
    inline constexpr int         kTitleFontWeight = 600; // semibold, typography.titleWeight
    // The title's family is the interface's (typography.family), not Hyprland's default font family (misc.font_family), so a
    // third-party window's title is set in the face of the Grassfield apps' titles (T9).
    inline constexpr const char* kTitleFontFamily = "Inter";

    // ---- Interaction ----
    inline constexpr uint32_t kDoubleClickMs   = 400; // max delay between the two presses
    inline constexpr double   kDoubleClickSlop = 4.0; // max pointer travel between the two presses
    // Pointer travel from the press point before a titlebar press moves the window. Below it the press is
    // a click: the window geometry is never touched (a maximized window's box must not become its
    // floating geometry, which the zoom toggle restores).
    inline constexpr double kDragThreshold = 4.0;

    // ---- Colors (design tokens "window": the apps' capsule is the same) ----
    // Close under the pointer: Terre with a white symbol (R-4.1.3, Q-10). Minimize and zoom take the accent, which is the
    // user's: the shell pushes it (config "accentColors"); until then the default accent of the tokens.
    inline constexpr Rgba kCloseColor      = fromHex(tokens::kWindowCloseColor);
    inline constexpr Rgba kCloseGlyphColor = fromHex(tokens::kWindowCapsuleCloseGlyph);
    inline constexpr Rgba kDefaultAccent   = fromHex(tokens::kWindowZoomColor);

    // ADR-0015 P7, R-4.1.6: the capsule the plugin draws is the one the apps draw. The metrics stay literals for
    // titlebar_geometry.sh; a token change that leaves them behind does not build.
    static_assert(kTitlebarHeight == tokens::kWindowTitlebarHeight, "kTitlebarHeight must equal window.titlebarHeight");
    static_assert(kCapsuleHeight == tokens::kWindowCapsuleHeight, "kCapsuleHeight must equal window.capsuleHeight");
    static_assert(kCapsuleButton == tokens::kWindowCapsuleButtonSize, "kCapsuleButton must equal window.capsuleButtonSize");
    static_assert(kCapsulePadding == tokens::kWindowCapsulePadding, "kCapsulePadding must equal window.capsulePadding");
    static_assert(kCapsuleGap == tokens::kWindowCapsuleGap, "kCapsuleGap must equal window.capsuleGap");
    static_assert(kCapsuleInset == tokens::kWindowCapsuleInsetTitlebar, "kCapsuleInset must equal window.capsuleInsetTitlebar");
    static_assert(kCapsuleRadius == tokens::kWindowCapsuleRadius, "kCapsuleRadius must equal window.capsuleRadius");
    static_assert(kTitlePadding == tokens::kWindowTitleGap, "kTitlePadding must equal window.titleGap");
    static_assert(kGlyphSize == tokens::kWindowCapsuleGlyphSize, "kGlyphSize must equal window.capsuleGlyphSize");
    static_assert(kGlyphStroke == tokens::kWindowCapsuleGlyphStroke, "kGlyphStroke must equal window.capsuleGlyphStroke");
    static_assert(kCloseSpan == tokens::kWindowCapsuleCloseSpan, "kCloseSpan must equal window.capsuleCloseSpan");
    static_assert(kMinimizeSpan == tokens::kWindowCapsuleMinimizeSpan, "kMinimizeSpan must equal window.capsuleMinimizeSpan");
    static_assert(kZoomSpan == tokens::kWindowCapsuleZoomSpan, "kZoomSpan must equal window.capsuleZoomSpan");
    static_assert(kZoomRadius == tokens::kWindowCapsuleZoomRadius, "kZoomRadius must equal window.capsuleZoomRadius");
    static_assert(kPressedShade == tokens::kWindowCapsulePressedShade, "kPressedShade must equal window.capsulePressedShade");
    static_assert(kCloseSpan <= kGlyphSize && kMinimizeSpan <= kGlyphSize && kZoomSpan + kGlyphStroke <= kGlyphSize, "the symbols fit their box");
    static_assert(kCapsuleButton + (2 * kCapsulePadding) == kCapsuleHeight, "the buttons fill the capsule's height");

    enum class Appearance : uint8_t {
        Dark,
        Light,
    };

    // The colours of the compositor-drawn chrome, per appearance: design tokens (ui/tokens/tokens.json group "titlebar",
    // generated into ThemeTokens.hpp by ui/tools/gen-tokens.py).
    struct TitlebarPalette {
        Rgba background;
        Rgba title;
        // The capsule's ink (its symbols, fill and outline): the title colour at full strength (the apps' text colour).
        Rgba ink;
        // Window-tiling preview (core/Tiling.hpp, FR48; owner decision D-8): the frame of the place a titlebar drag would
        // tile into, drawn under the dragged window as the blurred material (Hyprland's blur of what is behind it, under
        // this tint), and its edge.
        Rgba previewTint;
        Rgba previewRim;
        // The hairline under the bar (ADR-0039 Q8, step 21): the apps' toolbar rule, the bar itself the window's own colour.
        Rgba rule;
    };

    constexpr TitlebarPalette titlebarPalette(Appearance appearance) {
        constexpr auto titleAlpha = static_cast<float>(tokens::kTitlebarTitleOpacity);
        constexpr auto tintAlpha  = static_cast<float>(tokens::kTitlebarPreviewTintAlpha);
        constexpr auto rimAlpha   = static_cast<float>(tokens::kTitlebarPreviewRimOpacity);
        switch (appearance) {
            case Appearance::Light:
                return TitlebarPalette{.background    = fromHex(tokens::kTitlebarBackgroundLight),
                                       .title         = fromHex(tokens::kTitlebarTitleLight, titleAlpha),
                                       .ink           = fromHex(tokens::kTitlebarTitleLight),
                                       .previewTint   = fromHex(tokens::kTitlebarPreviewTintLight, tintAlpha),
                                       .previewRim    = fromHex(tokens::kTitlebarPreviewRimLight, rimAlpha),
                                       .rule          = fromHex(tokens::kTitlebarRuleLight, static_cast<float>(tokens::kTitlebarRuleOpacityLight))};
            case Appearance::Dark:
            default:
                return TitlebarPalette{.background    = fromHex(tokens::kTitlebarBackgroundDark),
                                       .title         = fromHex(tokens::kTitlebarTitleDark, titleAlpha),
                                       .ink           = fromHex(tokens::kTitlebarTitleDark),
                                       .previewTint   = fromHex(tokens::kTitlebarPreviewTintDark, tintAlpha),
                                       .previewRim    = fromHex(tokens::kTitlebarPreviewRimDark, rimAlpha),
                                       .rule          = fromHex(tokens::kTitlebarRuleDark, static_cast<float>(tokens::kTitlebarRuleOpacityDark))};
        }
    }

    // The appearance until the shell says otherwise (hl.plugin.grassfield.config("appearance", "dark" | "light"), feature
    // "appearance"; Grassfield's default appearance is dark).
    inline constexpr Appearance kDefaultAppearance = Appearance::Dark;

    // The appearance the shell pushed, and whether it pushed one since this load (the dark rim waits for it, WindowRim.hpp).
    // Reset at unload: Hyprland 0.56.2 keeps an unloaded plugin's library mapped ("this library stays in memory"), so a
    // reload would otherwise find the previous load's appearance, and a session turned light meanwhile would get a dark rim
    // until the shell's next push.
    struct PushedAppearance {
        Appearance current = kDefaultAppearance;
        bool       known   = false;

        // The shell's push: true when the chrome must be drawn again (another value, or the first push since the load).
        bool push(Appearance pushed) {
            const bool changed = pushed != current || !known;
            current            = pushed;
            known              = true;
            return changed;
        }

        // Unload: as on a fresh load.
        void reset() {
            *this = PushedAppearance{};
        }
    };

    // The width of the hairline under the bar (one point, ADR-0039 D5).
    inline constexpr double kTitlebarRuleWidth = tokens::kTitlebarRuleWidth;

    // The width of the tiling preview's edge (logical px).
    inline constexpr double kTilePreviewRim = tokens::kTitlebarPreviewRimWidth;

    // The zones a drag with Shift shows (docs/specs/tiling.md TL39): the drop ring round the ones the window takes, and the size of
    // a zone's number, the Layout Editor's (typography.titleSize; the weight of the title).
    inline constexpr double kZoneRing       = tokens::kDropRingWidth;
    inline constexpr double kZoneRingGap    = tokens::kDropRingGap;
    inline constexpr int    kZoneNumberSize = tokens::kTypographyTitleSize;

} // namespace gf::theme
