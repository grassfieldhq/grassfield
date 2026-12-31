#include "AreaFollow.hpp"

#include <algorithm>
#include <utility>

namespace gf::areaFollow {

    bool Follower::announced(uint64_t now) {
        until        = now + kAwaitMs;
        bool waiting = false;
        for (auto& output : outputs) {
            if (output.changedAt != 0 && now - output.changedAt < kFirstMs)
                output.pending = true;
            waiting = waiting || output.pending;
        }
        return waiting;
    }

    bool Follower::frame(std::string_view name, const tiling::Rect& whole, const tiling::Rect& work, uint64_t now) {
        const auto seen = std::ranges::find(outputs, name, &SOutput::name);
        if (seen == outputs.end()) {
            outputs.push_back(SOutput{.name = std::string{name}, .whole = whole, .work = work, .was = work});
            return false;
        }
        if (seen->work == work && seen->whole == whole)
            return false;
        const bool sameOutput = seen->whole == whole; // else its mode, scale or place changed: not the Dock's doing (TL11, TL41)
        const auto was        = std::exchange(seen->work, work);
        seen->whole           = whole;
        if (!sameOutput) {
            seen->pending   = false;
            seen->changedAt = 0;
            return false;
        }
        // A change that goes on is carried from where it began: a Dock that goes from an edge to another leaves one, then takes the other.
        if (!seen->pending && (seen->changedAt == 0 || now - seen->changedAt >= kFirstMs))
            seen->was = was;
        seen->changedAt = now;
        if (now >= until)
            return false;
        until         = now + kAwaitMs;
        seen->pending = true;
        return true;
    }

    std::vector<Change> Follower::settled() {
        std::vector<Change> changes;
        for (auto& output : outputs) {
            if (!std::exchange(output.pending, false))
                continue;
            output.changedAt = 0;
            changes.push_back(Change{.output = output.name, .was = output.was});
        }
        return changes;
    }

    void Follower::clear() {
        outputs.clear();
        until = 0;
    }
}
