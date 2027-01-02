#include "Join.hpp"

#include "Within.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>

namespace gf::tiling {

    namespace {
        // One axis of a box: `at` its start, `len` its length.
        struct Span {
            double at  = 0;
            double len = 0;

            double end() const {
                return at + len;
            }
        };
        bool sideways(JoinSide side) {
            return side == JoinSide::Left || side == JoinSide::Right;
        }
        // Along the axis the two windows follow each other on, and across it.
        Span along(const Rect& r, bool horizontal) {
            return horizontal ? Span{r.x, r.w} : Span{r.y, r.h};
        }
        Span across(const Rect& r, bool horizontal) {
            return along(r, !horizontal);
        }
        Rect rectOf(Span main, Span cross, bool horizontal) {
            return horizontal ? Rect{main.at, cross.at, main.len, cross.len} : Rect{cross.at, main.at, cross.len, main.len};
        }
        double onGrid(double v, double origin, int step) {
            return origin + (std::round((v - origin) / step) * step);
        }
        Rect onGrid(const Rect& r, const Grid& grid) {
            const double x = onGrid(r.x, grid.originX, grid.step), y = onGrid(r.y, grid.originY, grid.step);
            return Rect{x, y, std::max<double>(grid.step, onGrid(r.x + r.w, grid.originX, grid.step) - x), std::max<double>(grid.step, onGrid(r.y + r.h, grid.originY, grid.step) - y)};
        }
        bool overlap(const Rect& a, const Rect& b) {
            return std::min(a.x + a.w, b.x + b.w) - std::max(a.x, b.x) > 1 && std::min(a.y + a.h, b.y + b.h) - std::max(a.y, b.y) > 1;
        }
        bool holds(const Rect& r, double x, double y) {
            return x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h;
        }
        Rect boxOf(std::span<const JoinPlace> places) {
            double x0 = std::numeric_limits<double>::max(), y0 = x0, x1 = std::numeric_limits<double>::lowest(), y1 = x1;
            for (const auto& p : places) {
                x0 = std::min(x0, p.frame.x);
                y0 = std::min(y0, p.frame.y);
                x1 = std::max(x1, p.frame.x + p.frame.w);
                y1 = std::max(y1, p.frame.y + p.frame.h);
            }
            return places.empty() ? Rect{} : Rect{x0, y0, x1 - x0, y1 - y0};
        }
        // The least length of a window along or across, its band counted.
        double least(const Constraints& c, bool width) {
            return width ? c.minW : c.minH + c.band;
        }
        // A window that cannot grow to its frame would leave a hole in the group: its maximum counts here, unlike in a zone (TL8).
        bool suits(const Constraints& c, const Rect& frame) {
            constexpr double kSlack = 0.5;
            return fitsFrame(c, frame) && (c.maxW <= 0 || frame.w <= c.maxW + kSlack) && (c.maxH <= 0 || frame.h <= c.maxH + c.band + kSlack);
        }
        // Where a joined group may lie: the work area with a margin round it.
        Rect innerOf(const Area& area) {
            return Rect{area.box.x + area.margin, area.box.y + area.margin, std::max(1.0, area.box.w - (2 * area.margin)), std::max(1.0, area.box.h - (2 * area.margin))};
        }
        // How far to move [at, at + len] so that it lies in `room`: its start first where it is longer.
        double into(Span s, Span room) {
            if (s.len >= room.len)
                return room.at - s.at;
            return within(s.at, room.at, room.end() - s.len) - s.at;
        }
        // Moves every place so that the whole lies in `room`.
        void bringInto(std::vector<JoinPlace>& places, const Rect& room, const Grid& grid) {
            const Rect   box = boxOf(places);
            const double dx = into({box.x, box.w}, {room.x, room.w}), dy = into({box.y, box.h}, {room.y, room.h});
            for (auto& p : places)
                p.frame = onGrid(Rect{p.frame.x + dx, p.frame.y + dy, p.frame.w, p.frame.h}, grid);
        }
    } // namespace

    std::optional<Join> joinAt(const Rect& moved, const Constraints& limits, std::span<const JoinWindow> windows, const Area& area) {
        struct Found {
            size_t   index = 0;
            JoinSide side  = JoinSide::Right;
            double   gap   = 0;
        };
        std::optional<Found> found;
        for (size_t i = 0; i < windows.size(); ++i) {
            const auto& w = windows[i];
            if (!w.still)
                continue;
            for (const JoinSide side : {JoinSide::Left, JoinSide::Right, JoinSide::Top, JoinSide::Bottom}) {
                const bool   horizontal = sideways(side), before = side == JoinSide::Left || side == JoinSide::Top;
                const Span   m = along(moved, horizontal), s = along(w.frame, horizontal);
                const double gap = before ? s.at - m.end() : m.at - s.end();
                if (gap < -kJoinOver || gap >= kJoinReach || (found && std::abs(gap) >= std::abs(found->gap)))
                    continue;
                const Span   mc = across(moved, horizontal), sc = across(w.frame, horizontal);
                const double from = std::max(mc.at, sc.at), to = std::min(mc.end(), sc.end());
                if (to - from < std::min(mc.len, sc.len) * kJoinFacing)
                    continue;
                // The middle of what faces it, just inside the still window: a window in front of it there hides that side.
                const double inside = before ? s.at + 1 : s.end() - 1, middle = (from + to) / 2;
                const double x = horizontal ? inside : middle, y = horizontal ? middle : inside;
                if (std::ranges::any_of(windows.first(i), [&](const JoinWindow& front) { return holds(front.frame, x, y); }))
                    continue;
                found = Found{.index = i, .side = side, .gap = gap};
            }
        }
        if (!found)
            return std::nullopt;

        const auto& mate       = windows[found->index];
        const bool  horizontal = sideways(found->side), before = found->side == JoinSide::Left || found->side == JoinSide::Top;
        const Rect  inner      = innerOf(area);
        const Span  room       = along(inner, horizontal);
        std::vector<JoinPlace> places{JoinPlace{}, JoinPlace{.id = mate.id, .frame = onGrid(mate.frame, area.grid)}};
        for (const auto& w : windows) {
            if (mate.group != 0 && w.group == mate.group && w.id != mate.id)
                places.push_back(JoinPlace{.id = w.id, .frame = w.frame});
        }
        if (places.size() > kMostJoined)
            return std::nullopt;
        const bool alone = places.size() == 2;
        Span       still = along(places[1].frame, horizontal), cross = across(places[1].frame, horizontal);
        // Across: the still window's own length, unless the other one needs more; a group keeps its shape.
        const double need = least(limits, !horizontal);
        if (alone)
            cross.len = std::clamp(cross.len, std::min(std::max(need, least(mate.limits, !horizontal)), across(inner, horizontal).len), across(inner, horizontal).len);
        // Along: its own length, less when the work area has no room for all of them; two windows alone share what there is.
        double       length = along(moved, horizontal).len;
        const double taken  = along(boxOf(std::span{places}.subspan(1)), horizontal).len;
        if (alone && still.len + area.margin + length > room.len) {
            const double all = room.len - area.margin, part = all * still.len / (still.len + length);
            const double leastStill = std::max(least(mate.limits, horizontal), std::min(kJoinLeast, still.len)), leastMoved = std::max(least(limits, horizontal), std::min(kJoinLeast, length));
            if (leastStill + leastMoved > all)
                return std::nullopt;
            const double kept = within(part, leastStill, all - leastMoved);
            still             = Span{.at = before ? still.end() - kept : still.at, .len = kept};
            length            = all - kept;
        } else if (!alone) {
            length = std::min(length, room.len - area.margin - taken);
            if (length < std::max(least(limits, horizontal), std::min(kJoinLeast, along(moved, horizontal).len)))
                return std::nullopt;
        }
        const Span landing{.at = before ? still.at - area.margin - length : still.end() + area.margin, .len = length};
        places[0].frame = onGrid(rectOf(landing, cross, horizontal), area.grid);
        places[1].frame = onGrid(rectOf(still, cross, horizontal), area.grid);
        for (size_t i = 2; i < places.size(); ++i) {
            if (overlap(places[0].frame, places[i].frame))
                return std::nullopt; // that side of the group is taken
        }
        bringInto(places, inner, area.grid);
        if (!suits(limits, places[0].frame) || !suits(mate.limits, places[1].frame))
            return std::nullopt;
        return Join{.mate = mate.id, .side = found->side, .gap = found->gap, .holds = found->gap < kJoinHold, .still = mate.frame, .moved = moved, .places = std::move(places)};
    }

    drop::Shape bridgeAt(const Rect& still, const Rect& moved, JoinSide side) {
        drop::Shape  shape;
        const bool   horizontal = sideways(side), before = side == JoinSide::Left || side == JoinSide::Top;
        const Span   s = along(still, horizontal), m = along(moved, horizontal), sc = across(still, horizontal), mc = across(moved, horizontal);
        const double a = before ? s.at : s.end(), b = before ? m.end() : m.at, gap = std::abs(b - a);
        const double from = std::max(sc.at, mc.at), to = std::min(sc.end(), mc.end());
        if ((before ? a - b : b - a) <= 0.5 || gap >= kJoinReach || to - from < 8)
            return shape;
        const double middle = (from + to) / 2, near = 1 - (gap / kJoinReach);
        // Wide where it leaves each window, thinner between them; the closer they are, the less it thins.
        const double wide = std::min(kJoinReach * 1.4, (to - from) * 0.3) * (0.45 + (0.55 * near));
        const double way  = b > a ? 1 : -1, sunk = wide * 0.75;
        const auto   at   = [&](double v) { return horizontal ? drop::Point{v, middle} : drop::Point{middle, v}; };
        const auto   box  = [](const Rect& r) { return drop::Box{r.x, r.y, r.w, r.h}; };
        shape.window      = drop::Body{.box = box(still), .radius = 0};
        shape.tile        = drop::Body{.box = box(moved), .radius = 0};
        shape.picture     = 0.F;
        shape.outside     = 0.F;
        shape.mist        = 1.F;
        // The two windows never melt into each other, which two sides nearer than the melt would do along their whole length: only the
        // necks hold them.
        shape.melt = std::min(drop::kMelt, gap);
        if (gap < kJoinHold) {
            const double thin  = gap / kJoinHold;
            shape.necks[0]     = drop::Neck{.a = at(a - (way * sunk)), .b = at(b + (way * sunk)), .ra = wide, .rb = wide, .pinch = (wide - 2) * thin * thin};
            shape.neckCount    = 1;
        } else {
            // Each side reaches for the other and does not touch it yet.
            const double out   = (gap / 2) * 0.55 * (1 - ((gap - kJoinHold) / (kJoinReach - kJoinHold)));
            shape.necks[0]     = drop::Neck{.a = at(a - (way * sunk)), .b = at(a + (way * out)), .ra = wide, .rb = 2, .pinch = 0};
            shape.necks[1]     = drop::Neck{.a = at(b + (way * sunk)), .b = at(b - (way * out)), .ra = wide, .rb = 2, .pinch = 0};
            shape.neckCount    = 2;
        }
        const double low = std::min(a, b), reach = wide + drop::kMelt;
        const Rect   strip = rectOf({low, gap}, {std::max(from, middle - reach), std::min(to, middle + reach) - std::max(from, middle - reach)}, horizontal);
        shape.bounds       = box(strip);
        return shape;
    }

    std::vector<JoinPlace> joinMoved(std::span<const JoinPlace> places, double dx, double dy, const Area& area) {
        std::vector<JoinPlace> out(places.begin(), places.end());
        for (auto& p : out) {
            p.frame.x += dx;
            p.frame.y += dy;
        }
        bringInto(out, innerOf(area), area.grid);
        return out;
    }

    std::vector<JoinPlace> joinFitted(std::span<const JoinPlace> places, const Area& area) {
        std::vector<JoinPlace> out(places.begin(), places.end());
        const Rect             box = boxOf(places), inner = innerOf(area);
        const double           kx = std::min(1.0, inner.w / std::max(1.0, box.w)), ky = std::min(1.0, inner.h / std::max(1.0, box.h));
        // The sides move with their distance from the group's corner; the margin between two windows is made whole again after that.
        const auto shrink = [&](double& at, double& len, double start, double end, double k, bool width) {
            if (k >= 1)
                return;
            const double from = at, to = at + len;
            const bool   follows = std::ranges::any_of(places, [&](const JoinPlace& o) {
                const double side = width ? o.frame.x + o.frame.w : o.frame.y + o.frame.h;
                return std::abs(from - area.margin - side) < 1.5;
            });
            const double low = start + ((follows ? from - area.margin : from) - start) * k + (follows ? area.margin : 0);
            at  = low;
            len = std::max(1.0, start + ((to >= end - 1 ? end : to) - start) * k - low);
        };
        for (auto& p : out) {
            shrink(p.frame.x, p.frame.w, box.x, box.x + box.w, kx, true);
            shrink(p.frame.y, p.frame.h, box.y, box.y + box.h, ky, false);
        }
        bringInto(out, inner, area.grid);
        return out;
    }

    std::optional<std::vector<JoinPlace>> joinWithin(std::span<const JoinWindow> windows, const Area& area) {
        std::vector<JoinPlace> places;
        places.reserve(windows.size());
        for (const auto& w : windows)
            places.push_back(JoinPlace{.id = w.id, .frame = w.frame});
        places = joinFitted(places, area);
        for (size_t i = 0; i < places.size(); ++i) {
            const auto& f = places[i].frame;
            if (!suits(windows[i].limits, f) || f.w < std::min(kJoinLeast, windows[i].frame.w) - 1 || f.h < std::min(kJoinLeast, windows[i].frame.h) - 1)
                return std::nullopt;
        }
        return places;
    }

    std::optional<std::vector<JoinPlace>> parseJoinPlaces(std::string_view text) {
        if (text.size() > kMaxJoinBytes)
            return std::nullopt;
        std::vector<JoinPlace> out;
        const auto             entries = static_cast<size_t>(std::ranges::count(text, ';')) + 1;
        for (const auto& home : drop::parseHomes(text)) {
            if (std::ranges::find(out, home.address, &JoinPlace::id) != out.end())
                return std::nullopt;
            out.push_back(JoinPlace{.id = home.address, .frame = Rect{home.tile.x, home.tile.y, home.tile.w, home.tile.h}});
        }
        return out.size() == entries && out.size() >= 2 && out.size() <= kMostJoined ? std::optional{std::move(out)} : std::nullopt;
    }

    std::optional<JoinForm> parseJoinForm(std::string_view name) {
        if (name == "columns")
            return JoinForm::Columns;
        if (name == "main")
            return JoinForm::Main;
        if (name == "grid")
            return JoinForm::Grid;
        return std::nullopt;
    }

    namespace {
        // `total` shared between lengths that want `wanted` and need `least`, `gap` between them. Empty when there is no room.
        std::vector<double> shared(std::span<const double> wanted, std::span<const double> leasts, double total, double gap) {
            const double free = total - (gap * static_cast<double>(wanted.size() - 1));
            double       sumLeast = 0, sumWanted = 0;
            for (size_t i = 0; i < wanted.size(); ++i) {
                sumLeast += leasts[i];
                sumWanted += std::max(1.0, wanted[i]);
            }
            if (sumLeast > free + 0.5)
                return {};
            std::vector<double> out;
            out.reserve(wanted.size());
            for (size_t i = 0; i < wanted.size(); ++i)
                out.push_back(std::max(leasts[i], free * std::max(1.0, wanted[i]) / sumWanted));
            // Those above their least give back what the others took.
            for (int pass = 0; pass < 8; ++pass) {
                double sum = 0, slack = 0;
                for (size_t i = 0; i < out.size(); ++i) {
                    sum += out[i];
                    slack += out[i] - leasts[i];
                }
                if (sum - free < 0.5 || slack <= 0)
                    break;
                const double k = std::min(1.0, (sum - free) / slack);
                for (size_t i = 0; i < out.size(); ++i)
                    out[i] -= (out[i] - leasts[i]) * k;
            }
            return out;
        }
    } // namespace

    std::optional<std::vector<JoinPlace>> joinFormed(JoinForm form, std::span<const JoinWindow> windows, const Area& area) {
        if (windows.size() < 2)
            return std::nullopt;
        std::vector<JoinPlace> places;
        places.reserve(windows.size());
        for (const auto& w : windows)
            places.push_back(JoinPlace{.id = w.id, .frame = w.frame});
        Rect       box   = boxOf(places);
        const Rect inner = innerOf(area);
        const bool inARow = std::ranges::all_of(places, [&](const JoinPlace& p) { return std::abs(p.frame.y - box.y) < 2 && std::abs(p.frame.h - box.h) < 2; });
        // Rows of columns: which windows each holds, and whether the columns are the outer division (Main).
        std::vector<std::vector<size_t>> lines;
        const bool                       columnsFirst = form != JoinForm::Grid;
        if (form == JoinForm::Columns) {
            for (size_t i = 0; i < windows.size(); ++i)
                lines.push_back({i});
        } else if (form == JoinForm::Main) {
            lines.push_back({0});
            lines.emplace_back();
            for (size_t i = 1; i < windows.size(); ++i)
                lines.back().push_back(i);
        } else {
            for (size_t i = 0; i < windows.size(); i += 2)
                lines.push_back(i + 1 < windows.size() ? std::vector<size_t>{i, i + 1} : std::vector<size_t>{i});
        }
        // The lines share one side of the box, the windows of a line the other. A side too short for the least sizes grows, up to the work
        // area.
        std::vector<double> wanted, leasts;
        double              leastAcross = 0;
        for (const auto& line : lines) {
            double most = 1, sum = -area.margin;
            for (const size_t i : line) {
                most = std::max(most, least(windows[i].limits, columnsFirst));
                sum += least(windows[i].limits, !columnsFirst) + area.margin;
            }
            leasts.push_back(most);
            leastAcross = std::max(leastAcross, sum);
            wanted.push_back(form == JoinForm::Columns && inARow ? windows[line[0]].frame.w : 1); // columns already: each keeps its share
        }
        if (form == JoinForm::Main)
            wanted = {3, 2};
        double sumLeast = area.margin * static_cast<double>(lines.size() - 1);
        for (const double l : leasts)
            sumLeast += l;
        double&      mainLen = columnsFirst ? box.w : box.h;
        double&      crossLen = columnsFirst ? box.h : box.w;
        const double mainRoom = columnsFirst ? inner.w : inner.h, crossRoom = columnsFirst ? inner.h : inner.w;
        mainLen  = std::min(std::max(mainLen, sumLeast), mainRoom);
        crossLen = std::min(std::max(crossLen, leastAcross), crossRoom);
        const auto lengths = shared(wanted, leasts, mainLen, area.margin);
        if (lengths.empty() || leastAcross > crossLen + 0.5)
            return std::nullopt;
        double at = columnsFirst ? box.x : box.y;
        for (size_t l = 0; l < lines.size(); ++l) {
            std::vector<double> even, need;
            for (const size_t i : lines[l]) {
                even.push_back(1);
                need.push_back(least(windows[i].limits, !columnsFirst));
            }
            const auto parts = shared(even, need, crossLen, area.margin);
            if (parts.empty())
                return std::nullopt;
            double across = columnsFirst ? box.y : box.x;
            for (size_t k = 0; k < parts.size(); ++k) {
                places[lines[l][k]].frame = onGrid(rectOf({at, lengths[l]}, {across, parts[k]}, columnsFirst), area.grid);
                across += parts[k] + area.margin;
            }
            at += lengths[l] + area.margin;
        }
        bringInto(places, inner, area.grid);
        for (size_t i = 0; i < places.size(); ++i) {
            if (!suits(windows[i].limits, places[i].frame))
                return std::nullopt;
        }
        return places;
    }

} // namespace gf::tiling
