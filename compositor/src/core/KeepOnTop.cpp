#include "KeepOnTop.hpp"

#include <algorithm>
#include <format>

namespace gf::keep {

    std::optional<Request> parseRequest(std::string_view text) {
        if (text == "on")
            return Request::On;
        if (text == "off")
            return Request::Off;
        if (text == "toggle")
            return Request::Toggle;
        if (text == "state")
            return Request::State;
        return std::nullopt;
    }

    std::vector<uint64_t> raises(std::span<const Stacked> stack) {
        std::optional<size_t> front; // the front ordinary window
        for (size_t i = 0; i < stack.size(); ++i) {
            if (!stack[i].kept && !stack[i].child)
                front = i;
        }
        if (!front)
            return {};
        std::vector<uint64_t> out;
        for (size_t i = 0; i < *front; ++i) {
            if (stack[i].kept)
                out.push_back(stack[i].id);
        }
        if (out.empty())
            return {};
        for (size_t i = *front + 1; i < stack.size(); ++i)
            out.push_back(stack[i].id); // each raise goes to the very top: what was above keeps its place there
        return out;
    }

    std::string keptJson(std::span<const uint64_t> windows) {
        std::string out = R"({"v":"gfc/1","type":"kept","windows":[)";
        for (size_t i = 0; i < std::min(windows.size(), kMaxKept); ++i)
            out += std::format("{}\"{:x}\"", i > 0 ? "," : "", windows[i]);
        return out + "]}";
    }

} // namespace gf::keep
