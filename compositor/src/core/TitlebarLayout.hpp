#pragma once

// Titlebar geometry: button layout, hit-testing, title placement and double-click detection.
// Plain C++ with no Hyprland includes, so it is unit-testable (compositor/tests/).
// All coordinates are logical pixels, relative to the titlebar's top-left corner.

#include "Theme.hpp"

#include <array>
#include <cstdint>
#include <optional>
#include <string_view>
#include <vector>

namespace gf::titlebar {

    enum class Button : uint8_t {
        Close,
        Minimize,
        Zoom,
    };

    // Left-to-right order of the buttons.
    inline constexpr std::array<Button, 3> kButtonOrder = {Button::Close, Button::Minimize, Button::Zoom};

    enum class HitTarget : uint8_t {
        None,     // outside the titlebar
        Close,
        Minimize,
        Zoom,
        DragArea, // anywhere else on the titlebar: drag to move, double-click to zoom
    };

    struct Rect {
        double x = 0;
        double y = 0;
        double w = 0;
        double h = 0;

        bool   contains(double px, double py) const {
            return px >= x && px < x + w && py >= y && py < y + h;
        }

        bool operator==(const Rect&) const = default;
    };

    struct Metrics {
        double height        = theme::kTitlebarHeight;
        double capsuleHeight = theme::kCapsuleHeight;
        double button        = theme::kCapsuleButton;
        double padding       = theme::kCapsulePadding;
        double gap           = theme::kCapsuleGap;
        double inset         = theme::kCapsuleInset;
        double titlePadding  = theme::kTitlePadding;
        // The capsule sits at the bar's right end (windows.controlsSide "right", cahier des charges R-4.1.5); left by default.
        bool   rightSide     = false;
    };

    // The capsule (cahier des charges R-4.1.3; docs/design-system.md, the Capsule component) of a bar `barWidth` wide: centred in
    // the bar's height, `inset` from the side the controls are on.
    Rect capsuleRect(double barWidth, const Metrics& m = {});

    // The square of a button, inside the capsule (Close, Minimize, Zoom from the capsule's left end).
    Rect buttonRect(Button button, double barWidth, const Metrics& m = {});

    // The zoom button a Grassfield app draws itself (ADR-0015 WindowControls, ui/Grassfield/Ui/WindowActions.js
    // capsuleGeometry), relative to its surface's top-left, for a surface `surfaceWidth` wide: in the 32 px titlebar row
    // (`titlebarRow`, the "info" role) as the plugin's own titlebar, else in the unified toolbar row (52 px, the capsule
    // `window.capsuleInsetUnified` from the side); on the right end when `rightSide`.
    Rect appZoomButton(bool titlebarRow, bool rightSide, double surfaceWidth);

    // What a pointer at (x, y) is over: a button's square, else the bar (the capsule's padding and gaps included).
    HitTarget hitTest(double x, double y, double barWidth, const Metrics& m = {});

    std::optional<Button> buttonForHit(HitTarget hit);

    // The capsule as the pointer sees it: over it, the capsule takes the accent.
    Rect buttonGroupRect(double barWidth, const Metrics& m = {});

    // The pointer at (x, y) is over the capsule of a bar barWidth wide (and on the bar).
    bool overButtonGroup(double x, double y, double barWidth, const Metrics& m = {});

    // Side in device px of the square a symbol is drawn in, for a button buttonPx device px across: about ratio x buttonPx,
    // with the parity of buttonPx so that the symbol is centred on whole pixels. 0 if invalid.
    int glyphSizePx(int buttonPx, double ratio = theme::kGlyphSize / theme::kCapsuleButton);

    // Coverage mask of a button's symbol (x close, - minimize, a square for zoom): sizePx x sizePx bytes, row-major, 0..255.
    // Strokes strokePx wide with round caps, inside the square, anti-aliased over one pixel. Empty if sizePx is outside
    // [1, kMaxGlyphPx] or strokePx is not positive. fullScreenArrows (zoom only, Alt held: ADR-0015 P6): the full-screen
    // arrows instead of the square, two filled triangles pointing at the bottom-left and top-right corners, the shape the
    // apps' WindowGlyph.qml draws ("arrows": legs of half the box along two edges).
    std::vector<uint8_t> glyphMask(Button button, int sizePx, double strokePx, bool fullScreenArrows = false);

    // The mask as premultiplied 32-bit pixels, bytes B, G, R, A (DRM_FORMAT_ARGB8888 on little-endian).
    std::vector<uint8_t> premultipliedBgra(const std::vector<uint8_t>& mask, const theme::Rgba& color);

    // ---- The capsule's look (cahier des charges R-4.1.2, R-4.1.3; docs/design-system.md, the Capsule component) ----

    // The accent of the appearance shown, as the shell pushes it (config "accentColors"): the hover tint, the minimize and zoom
    // discs and their symbol, the horizon line of the active window.
    struct AccentColors {
        theme::Rgba accent     = theme::kDefaultAccent;
        theme::Rgba accentText = theme::kCloseGlyphColor;
        theme::Rgba accentLine = theme::kDefaultAccent;
        bool        operator==(const AccentColors& o) const {
            const auto same = [](const theme::Rgba& a, const theme::Rgba& b) { return a.r == b.r && a.g == b.g && a.b == b.b && a.a == b.a; };
            return same(accent, o.accent) && same(accentText, o.accentText) && same(accentLine, o.accentLine);
        }
    };

    // "#rrggbb,#rrggbb,#rrggbb" (accent, its text, its line), lower case: the shell's value; nullopt for anything else.
    std::optional<AccentColors> parseAccentColors(std::string_view value);

    struct CapsuleState {
        bool                  windowActive = true;  // the window is the active one
        bool                  hovered      = false; // the pointer is over the capsule
        bool                  pressed      = false; // a button of it is pressed
        std::optional<Button> under{};              // the button under the pointer
        std::array<bool, 3>   available{true, true, true};
    };

    // Colours of the capsule over the bar's opaque background: `edge` the one-pixel outline, `fill` inside it (both opaque, the
    // translucent tints composited over `background`), and for each button its disc (shown when `disc`) and its symbol.
    struct CapsuleLook {
        theme::Rgba                edge;
        theme::Rgba                fill;
        std::array<bool, 3>        disc{};
        std::array<theme::Rgba, 3> discColor{};
        std::array<theme::Rgba, 3> glyph{};
    };

    // Rest: the ink at window.capsuleFillOpacity* inside, at window.capsuleOutlineOpacity round it, symbols in the ink. A window
    // that is not active: the outline only, symbols at window.capsuleInactiveGlyphOpacity. Over the capsule: the accent at
    // window.capsuleHoverTintOpacity (window.capsulePressedOpacity pressed), outline window.capsuleHoverOutlineOpacity; the button
    // under the pointer fills, Terre with a white symbol for close, the accent with its text colour for the others. An
    // unavailable button keeps a dimmed symbol and no disc.
    CapsuleLook capsuleLook(const CapsuleState& state, const theme::Rgba& background, const theme::Rgba& ink, const AccentColors& accent,
                            theme::Appearance appearance);

    // ---- Content corners under the bar ----
    // Hyprland 0.56.2 rounds all four corners of a window's surface with one radius, so a rounded window shows a curve
    // where its content meets the bar; they join square. The two squares below the bar's ends, `rounding` wide,
    // are redrawn from the surface's own texture, unrounded. All rectangles share one coordinate space.
    struct CornerPatch {
        bool valid = false;
        Rect left;  // square under the bar's left end
        Rect right; // square under the bar's right end
    };

    // `bar`: the titlebar; `texture`: where the surface's whole texture is drawn (its top-left corner at the surface's
    // origin). Invalid when there is no rounding, the bar is narrower than two squares, or a square is not fully inside
    // the texture (the mapping would be a guess).
    CornerPatch contentCornerPatch(const Rect& bar, double rounding, const Rect& texture);

    // ---- A clip box where the renderer draws (GF-RQ-300) ----
    // The bar's background and the content's corners are drawn clipped. Hyprland 0.57.2 moves an element's box by the render
    // modifiers of the pass it is drawn in, but never its clip box (IElementRenderer::drawRect and drawTex, OpenGL renderRect):
    // inside a transformed window's canvas (the overview, Stages; ElementRenderer drawTransformedWindow translates by minus
    // the canvas's origin) the clip stayed at the window's place on the monitor, outside the canvas, and everything clipped
    // was lost. `clip` and `box` are where the element was placed (device pixels), `drawnBox` where the renderer draws `box`;
    // the clip is moved and scaled with the box. Unchanged when the box is (a window's own pass: the normal view), or when
    // `box` has no area.
    Rect clipWhereDrawn(const Rect& clip, const Rect& box, const Rect& drawnBox);

    // What the renderer's pass simplification is told about such an element (Hyprland's boundingBox() and opaqueRegion(), in
    // monitor-local logical coordinates, before render modifiers, as its own rects report them). `box` and `clip` in device
    // pixels at `scale`; an empty clip clips nothing. Bounds: where it can draw (box and clip intersected), rounded outward.
    // Opaque: what an opaque rect with `roundPx` corners (device pixels) surely covers inside the clip: its box without the
    // corners, as two rects (the box narrowed by the corner, the box shortened by it), each intersected with the clip and
    // rounded inward. A rect with no area (all zero) is empty: nothing left, or a scale that is not positive.
    Rect                clippedBounds(const Rect& box, const Rect& clip, double scale);
    std::array<Rect, 2> clippedOpaque(const Rect& box, const Rect& clip, double scale, double roundPx);

    // ---- The window's corner in device pixels ----
    // Hyprland 0.56.2 hands its shaders the window's corner radius as an int: CWindow::rounding() (decoration.rounding x
    // rounding_power / 2, in points) times the output's scale, cut toward zero (the surface pass's `rounding` and the
    // border's `round` are ints). Measured on GF-REF at 1.25: rounding 16, 17, 18 and 20 give 26, 27, 29 and 32 px corners
    // (20.8 x 1.25 = 26, 22.1 x 1.25 = 27.6, 23.4 x 1.25 = 29.25, 26 x 1.25 = 32.5). Whatever the plugin draws on the
    // window's corner (the bar's top corners, the dark rim, the tiling preview) takes this same radius, so its arc lies on
    // the surface's and the border's: a radius rounded to the nearest pixel instead (33 for 32.5) gave the bar's corner a
    // radius one device pixel larger than the edge round it. `rounding` and `scale` are the floats Hyprland multiplies; 0
    // for no rounding, a negative product or NaN; at most 2^20.
    int windowCornerPx(float rounding, float scale);

    struct TitlePlacement {
        bool   visible  = false;
        double x        = 0; // left edge of the text
        double maxWidth = 0; // width available to the text (longer titles must be clipped/ellipsized)
    };

    // Width available to a centered title that never overlaps the capsule (the same margin on both sides, whichever side it is on).
    double maxTitleWidth(double barWidth, const Metrics& m = {});

    // Centers a title of width textWidth on the bar; keeps it clear of the capsule.
    TitlePlacement placeTitle(double barWidth, double textWidth, const Metrics& m = {});

    // True once a press on the drag area has travelled far enough (Euclidean distance strictly greater than
    // threshold) to move the window; until then it is a click.
    bool exceedsDragThreshold(double dx, double dy, double threshold = theme::kDragThreshold);

    // Dragging a maximized window un-zooms it under the pointer: the window gets back its floating
    // size (restoredW x restoredH) and is placed so that the pointer keeps its horizontal fraction of the
    // window and its vertical offset from the surface's top edge (negative on the titlebar, which sits above
    // the surface). `zoomed` is the maximized surface box (layout coordinates), (pressX, pressY) the press
    // point, (pointerX, pointerY) the pointer now. Returns the new surface box.
    Rect unzoomedDragBox(const Rect& zoomed, double restoredW, double restoredH, double pressX, double pressY, double pointerX, double pointerY);

    // Detects a double-click from consecutive presses on the drag area.
    class CClickTracker {
      public:
        explicit CClickTracker(uint32_t thresholdMs = theme::kDoubleClickMs, double slop = theme::kDoubleClickSlop);

        // Registers a press; returns true when it completes a double-click.
        // A completed double-click is consumed: a third press starts a new sequence.
        bool press(uint32_t timeMs, double x, double y);
        void reset();

      private:
        uint32_t m_thresholdMs;
        double   m_slop;
        bool     m_hasPrevious = false;
        uint32_t m_prevTimeMs  = 0;
        double   m_prevX       = 0;
        double   m_prevY       = 0;
    };

} // namespace gf::titlebar
