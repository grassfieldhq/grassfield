#pragma once

#include <algorithm>

namespace gf {

    // `value` held between two bounds that are computed: the low one where they cross. They do by a rounding as soon as what is held is as
    // large as its room, and std::clamp then ends the process, and the session with it, in the packages, which Arch builds with the
    // standard library's assertions.
    constexpr double within(double value, double low, double high) {
        return std::max(low, std::min(value, high));
    }

} // namespace gf
