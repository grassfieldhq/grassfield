#include "DragLayouts.hpp"

#include "Json.hpp"
#include "Protocol.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <format>
#include <utility>

namespace gf::tiling {

    namespace {
        using Error = std::unexpected<std::string>;

        constexpr size_t kMaxStringBytes = 64;
        constexpr int    kMaxDepth       = 4;

        // How far (x, y) is from `box`, 0 inside it (the larger of the two axes: a band along a boundary, square at its corners).
        double distanceTo(const Rect& box, double x, double y) {
            const double dx = std::max({box.x - x, x - (box.x + box.w), 0.0});
            const double dy = std::max({box.y - y, y - (box.y + box.h), 0.0});
            return std::max(dx, dy);
        }

        bool layoutIdOk(std::string_view id) {
            return !id.empty() && id.size() <= kMaxLayoutId &&
                std::ranges::all_of(id, [](char c) { return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-'; });
        }

        // [x,y,w,h], finite, at least 1 px on both axes, within kMaxStripCoord.
        std::optional<Rect> readBox(gf::json::CReader& in) {
            std::array<double, 4> v{};
            if (!in.take('['))
                return std::nullopt;
            for (size_t i = 0; i < v.size(); ++i) {
                const auto n = i > 0 && !in.take(',') ? std::nullopt : in.number();
                if (!n || std::abs(*n) > kMaxStripCoord)
                    return std::nullopt;
                v.at(i) = *n;
            }
            if (!in.take(']') || v[2] < 1 || v[3] < 1)
                return std::nullopt;
            return Rect{v[0], v[1], v[2], v[3]};
        }

        bool inside(const Rect& in, const Rect& out) {
            return in.x >= out.x && in.y >= out.y && in.x + in.w <= out.x + out.w && in.y + in.h <= out.y + out.h;
        }

        // An object of two members, both required and given once: a name read by `first`, a value by `second`; others are skipped.
        template <typename First, typename Second>
        std::expected<void, std::string> readPair(gf::json::CReader& in, std::string_view a, const First& first, std::string_view b, const Second& second) {
            bool haveA = false, haveB = false;
            if (!in.take('{'))
                return Error{"an entry is not an object"};
            do {
                const auto key = in.string();
                if (!key || !in.take(':'))
                    return Error{"malformed member of an entry"};
                if (*key == a) {
                    if (std::exchange(haveA, true) || !first())
                        return Error{std::format("malformed {}", a)};
                } else if (*key == b) {
                    if (std::exchange(haveB, true) || !second())
                        return Error{std::format("malformed {}", b)};
                } else if (!in.skipValue())
                    return Error{std::format("malformed value of {}", *key)};
            } while (in.take(','));
            if (!in.take('}'))
                return Error{"malformed entry"};
            if (!haveA || !haveB)
                return Error{std::format("an entry needs {} and {}", a, b)};
            return {};
        }
    } // namespace

    uint8_t zonesAt(double x, double y, const Layout& layout, const Rect& area, double band) {
        const size_t count = std::min(layout.zones.size(), kMaxZones);
        if (count == 0 || area.w <= 0 || area.h <= 0)
            return 0;
        // The last pixel belongs to the zone at the far edge: a pointer beyond the area counts at its edge.
        const double px = std::clamp(x, area.x, area.x + area.w);
        const double py = std::clamp(y, area.y, area.y + area.h);
        struct Near {
            size_t index    = 0;
            double distance = 0;
        };
        std::vector<Near> near;
        near.reserve(count);
        for (size_t i = 0; i < count; ++i) {
            const auto& z = layout.zones[i];
            const Rect  box{area.x + (area.w * z.x / kZoneGrid), area.y + (area.h * z.y / kZoneGrid), area.w * z.w / kZoneGrid, area.h * z.h / kZoneGrid};
            near.push_back(Near{.index = i, .distance = distanceTo(box, px, py)});
        }
        // On a boundary two zones are at 0: the first in zone order is the one under the pointer.
        std::ranges::stable_sort(near, {}, &Near::distance);
        const auto bit  = [](size_t index) { return static_cast<uint8_t>(1U << index); };
        const auto main = bit(near.front().index);
        if (band <= 0)
            return main;
        uint8_t all = main;
        for (const auto& n : near) {
            if (n.distance <= band)
                all = static_cast<uint8_t>(all | bit(n.index));
        }
        if (zoneUnion(layout, all))
            return all;
        for (size_t i = 1; i < near.size() && near[i].distance <= band; ++i) {
            const auto two = static_cast<uint8_t>(main | bit(near[i].index));
            if (zoneUnion(layout, two))
                return two;
        }
        return main;
    }

    std::expected<std::vector<ActiveLayout>, std::string> parseActiveLayouts(std::string_view json) {
        if (json.size() > kMaxActiveBytes)
            return Error{std::format("payload larger than {} bytes", kMaxActiveBytes)};
        gf::json::CReader         in{json, kMaxStringBytes, kMaxDepth};
        std::vector<ActiveLayout> out;
        bool                      have = false;
        if (!in.take('{'))
            return Error{"not a JSON object"};
        do {
            const auto key = in.string();
            if (!key || !in.take(':'))
                return Error{"malformed member"};
            if (*key != "outputs") {
                if (!in.skipValue())
                    return Error{std::format("malformed value of {}", *key)};
                continue;
            }
            if (std::exchange(have, true) || !in.take('['))
                return Error{"outputs is not one array"};
            if (in.take(']'))
                continue;
            do {
                if (out.size() >= kMaxActiveOutputs)
                    return Error{std::format("more than {} outputs", kMaxActiveOutputs)};
                ActiveLayout entry;
                const auto   read = readPair(
                    in, "name",
                    [&] {
                        entry.output = in.string().value_or("");
                        return outputNameOk(entry.output);
                    },
                    "layout",
                    [&] {
                        entry.layout = in.string().value_or("");
                        return layoutIdOk(entry.layout);
                    });
                if (!read)
                    return Error{read.error()};
                if (std::ranges::find(out, entry.output, &ActiveLayout::output) != out.end())
                    return Error{std::format("{} is given twice", entry.output)};
                out.push_back(std::move(entry));
            } while (in.take(','));
            if (!in.take(']'))
                return Error{"malformed outputs array"};
        } while (in.take(','));
        if (!in.take('}') || !in.atEnd())
            return Error{"malformed object"};
        if (!have)
            return Error{"outputs is required"};
        return out;
    }

    const Layout& activeLayoutOf(std::span<const ActiveLayout> active, std::string_view output, OutputClass outputClass) {
        const auto it = std::ranges::find(active, output, &ActiveLayout::output);
        if (const auto* chosen = it != active.end() ? layoutById(it->layout) : nullptr)
            return *chosen;
        const auto  offered = layoutsFor(outputClass);
        const auto* first   = offered.empty() ? nullptr : layoutById(offered.front());
        return first ? *first : catalogue().front(); // every class offers a layout of the catalogue (TilingTest.cpp)
    }

    bool inStripBand(double y, double menuBarBottom, std::optional<Place> place) {
        return !place && y < menuBarBottom + kStripBand;
    }

    bool CStripDwell::update(std::string_view output, bool inBand, bool onStrip, uint64_t nowMs) {
        if (output != m_output) {
            reset();
            m_output = output;
        }
        if (m_output.empty())
            return false;
        if (m_open) {
            m_open = inBand || onStrip;
            if (!m_open)
                m_inBand = false;
            return m_open;
        }
        if (!inBand) {
            m_inBand    = false;
            m_dismissed = false; // left since Esc: resting there again calls the strip again
            return false;
        }
        if (!std::exchange(m_inBand, true))
            m_since = nowMs;
        m_open = !m_dismissed && nowMs - m_since >= kPreviewDelay;
        return m_open;
    }

    std::optional<uint64_t> CStripDwell::remaining(uint64_t nowMs) const {
        if (!m_inBand || m_open || m_dismissed)
            return std::nullopt;
        const uint64_t waited = nowMs - m_since;
        return waited >= kPreviewDelay ? 0 : kPreviewDelay - waited;
    }

    void CStripDwell::dismiss() {
        m_open      = false;
        m_dismissed = true;
    }

    bool CStripDwell::open() const {
        return m_open;
    }

    const std::string& CStripDwell::output() const {
        return m_output;
    }

    void CStripDwell::reset() {
        *this = CStripDwell{};
    }

    std::expected<Strip, std::string> parseStrip(std::string_view json) {
        if (json.size() > kMaxStripBytes)
            return Error{std::format("payload larger than {} bytes", kMaxStripBytes)};
        gf::json::CReader in{json, kMaxStringBytes, kMaxDepth};
        Strip             out;
        bool              haveOutput = false, haveBox = false, haveLayouts = false;
        if (!in.take('{'))
            return Error{"not a JSON object"};
        do {
            const auto key = in.string();
            if (!key || !in.take(':'))
                return Error{"malformed member"};
            if (*key == "output") {
                out.output = in.string().value_or("");
                if (std::exchange(haveOutput, true) || !outputNameOk(out.output))
                    return Error{"output is not one output name"};
            } else if (*key == "box") {
                const auto box = readBox(in);
                if (std::exchange(haveBox, true) || !box)
                    return Error{"box is not one box"};
                out.box = *box;
            } else if (*key == "layouts") {
                if (std::exchange(haveLayouts, true) || !in.take('['))
                    return Error{"layouts is not one array"};
                do {
                    if (out.layouts.size() >= kMaxStripLayouts)
                        return Error{std::format("more than {} layouts", kMaxStripLayouts)};
                    StripLayout entry;
                    const auto  read = readPair(
                        in, "layout",
                        [&] {
                            entry.layout = in.string().value_or("");
                            return layoutById(entry.layout) != nullptr;
                        },
                        "box",
                        [&] {
                            const auto box = readBox(in);
                            entry.box      = box.value_or(Rect{});
                            return box.has_value();
                        });
                    if (!read)
                        return Error{read.error()};
                    if (std::ranges::find(out.layouts, entry.layout, &StripLayout::layout) != out.layouts.end())
                        return Error{std::format("{} is given twice", entry.layout)};
                    out.layouts.push_back(std::move(entry));
                } while (in.take(','));
                if (!in.take(']'))
                    return Error{"malformed layouts array"};
            } else if (!in.skipValue())
                return Error{std::format("malformed value of {}", *key)};
        } while (in.take(','));
        if (!in.take('}') || !in.atEnd())
            return Error{"malformed object"};
        if (!haveOutput || !haveBox || !haveLayouts)
            return Error{"output, box and layouts are required"};
        if (!std::ranges::all_of(out.layouts, [&out](const StripLayout& l) { return inside(l.box, out.box); }))
            return Error{"a miniature lies outside the strip"};
        return out;
    }

    std::optional<Placement> stripZoneAt(const Strip& strip, double x, double y) {
        for (const auto& l : strip.layouts) {
            if (x < l.box.x || y < l.box.y || x >= l.box.x + l.box.w || y >= l.box.y + l.box.h)
                continue;
            const auto* layout = layoutById(l.layout);
            const auto  set    = layout ? zonesAt(x, y, *layout, l.box, 0) : uint8_t{0}; // one zone: a miniature is too small for a boundary's band
            return set == 0 ? std::nullopt : std::optional{placementOf(l.layout, set)};
        }
        return std::nullopt;
    }

    std::string_view stripStateName(StripState state) {
        switch (state) {
            case StripState::Open: return "open";
            case StripState::Closed: return "closed";
        }
        return "closed";
    }

    std::string layoutStripJson(StripState state, uint64_t address, std::string_view output, const std::optional<Placement>& zone, std::span<const std::string> unfitZones) {
        std::string out{R"({"v":")"};
        out += gf::gfc::jsonEscape(gf::gfc::kVersion);
        out += std::format(R"(","type":"layout-strip","state":"{}")", stripStateName(state));
        if (state == StripState::Open) {
            out += std::format(R"(,"address":"{:x}","output":")", address);
            out += gf::gfc::jsonEscape(output.substr(0, kMaxOutputName));
            out += R"(","layout":")";
            out += gf::gfc::jsonEscape(zone ? std::string_view{zone->layout} : std::string_view{});
            out += std::format(R"(","zone":{},"unfitZones":[)", zone ? zone->zone : -1);
            for (size_t i = 0; i < unfitZones.size(); ++i)
                out += std::format(R"({}"{}")", i == 0 ? "" : ",", gf::gfc::jsonEscape(unfitZones[i]));
            out += ']';
        }
        out += '}';
        return out;
    }

} // namespace gf::tiling
