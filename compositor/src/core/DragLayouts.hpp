#pragma once

// The layouts during a drag (docs/specs/tiling.md TL39, TL40; ADR-0079 section 2.4), pure logic, no Hyprland include: which zones
// of the active layout a drag with Shift takes, the active layouts the shell sends, and the Layout Strip: when it comes down, the
// boxes of the miniatures the shell drew, the zone of one under the pointer and the event that tells the shell. The
// glue (Tiling.cpp) reads the pointer, draws the zones and places the window.

#include "Tiling.hpp"

#include <cstddef>
#include <cstdint>
#include <expected>
#include <optional>
#include <span>
#include <string>
#include <string_view>
#include <vector>

namespace gf::tiling {

    // ---- Shift during a move (TL39) ----

    // The zones of `layout` a drag takes with the pointer at (x, y) over the work area `area`, as a set (bit i: zone i): the one
    // under the pointer (the nearest one outside the area: the menu bar, the Dock), with those on the other side of the
    // boundaries within `band` logical px of it when their union is a rectangle, else with the nearest of them that makes one.
    // 0 for an empty area or layout.
    inline constexpr double kZoneSpanBand = theme::tokens::kTilingZoneSpanBand;
    uint8_t zonesAt(double x, double y, const Layout& layout, const Rect& area, double band = kZoneSpanBand);

    // hl.plugin.grassfield.active_layouts(json): the active layout of the Desktop each output shows (TL38), the whole set each
    // time: {"outputs":[{"name":"<output>","layout":"<id>"},…]}. The shell resolves it (the Desktop's own choice, else its
    // display's). Untrusted: at most kMaxActiveBytes and kMaxActiveOutputs outputs, each once, their names as outputNameOk,
    // an id of at most kMaxLayoutId characters of [a-z0-9-]; an id no layout has yet is kept (the `layouts` may come after).
    inline constexpr size_t kMaxActiveBytes   = 4096;
    inline constexpr size_t kMaxActiveOutputs = 16;
    inline constexpr size_t kMaxLayoutId      = 32;
    struct ActiveLayout {
        std::string output;
        std::string layout;

        bool        operator==(const ActiveLayout&) const = default;
    };
    std::expected<std::vector<ActiveLayout>, std::string> parseActiveLayouts(std::string_view json);
    // The active layout of `output`: the one of `active`, else (none, or one that does not exist) the first of its class.
    const Layout& activeLayoutOf(std::span<const ActiveLayout> active, std::string_view output, OutputClass outputClass);

    // ---- the Layout Strip (TL40) ----

    // The strip comes down once the pointer of a drag has rested for kPreviewDelay in the band kStripBand under the menu bar
    // (never on a plain move across it), and stays while the pointer is in that band or on the strip. Esc sends it back up
    // until the pointer has left the band.
    inline constexpr double kStripBand = theme::tokens::kTilingStripBand;
    // The pointer at `y` is where a drag calls the strip on an output whose menu bar ends at `menuBarBottom`. `place`: the edge,
    // corner or menu bar place under it (placeForPointer), which wins.
    bool inStripBand(double y, double menuBarBottom, std::optional<Place> place);
    class CStripDwell {
      public:
        // The drag's pointer is over `output` ("": none) at `nowMs`, in the band or on the strip. True while the strip is down.
        bool update(std::string_view output, bool inBand, bool onStrip, uint64_t nowMs);
        // Milliseconds until it comes down if the pointer stays; nullopt when there is nothing to wait for.
        std::optional<uint64_t> remaining(uint64_t nowMs) const;
        void                    dismiss(); // Esc
        bool                    open() const;
        const std::string&      output() const; // of the strip, or of the band the pointer rests in
        void                    reset();

      private:
        std::string m_output;
        uint64_t    m_since     = 0;
        bool        m_inBand    = false;
        bool        m_open      = false;
        bool        m_dismissed = false;
    };

    // hl.plugin.grassfield.layout_strip(json): where the shell drew the strip it was asked for (layout coordinates):
    // {"output":"<output>","box":[x,y,w,h],"layouts":[{"layout":"<id>","box":[x,y,w,h]},…]}, each miniature's box the one its zones
    // fill, so the zone under the pointer is that zone's share of it. Untrusted: at most kMaxStripBytes and kMaxStripLayouts
    // miniatures, each layout once and known, finite boxes of at least 1 px and at most kMaxStripCoord, each miniature inside
    // the strip.
    inline constexpr size_t kMaxStripBytes   = 4096;
    inline constexpr size_t kMaxStripLayouts = 32;
    inline constexpr double kMaxStripCoord   = 100000.0;
    struct StripLayout {
        std::string layout;
        Rect        box;

        bool        operator==(const StripLayout&) const = default;
    };
    struct Strip {
        std::string              output;
        Rect                     box;
        std::vector<StripLayout> layouts;

        bool                     operator==(const Strip&) const = default;
    };
    std::expected<Strip, std::string> parseStrip(std::string_view json);
    // The zone of a miniature under (x, y); nullopt between two miniatures and off the strip.
    std::optional<Placement> stripZoneAt(const Strip& strip, double x, double y);

    // The `layout-strip` event (gfc/1): the shell shows the strip on `output` for the drag of `address`, or takes it away:
    // {"v":"gfc/1","type":"layout-strip","state":"open","address":"<hex>","output":"<output>","layout":"<id>","zone":1,"unfitZones":[…]}.
    // `layout` and `zone`: the zone under the pointer that takes the window ("" and -1: none); `unfitZones` as in tile-hover: the
    // catalogue's zones the window does not fit. {"state":"closed"} carries nothing else. Under kMaxEventBytes.
    enum class StripState : uint8_t {
        Open,
        Closed,
    };
    std::string_view stripStateName(StripState state); // its "state" in the event
    std::string      layoutStripJson(StripState state, uint64_t address = 0, std::string_view output = {}, const std::optional<Placement>& zone = std::nullopt,
                                     std::span<const std::string> unfitZones = {});

} // namespace gf::tiling
