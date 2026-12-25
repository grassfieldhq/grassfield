#include "PointerClicks.hpp"

#include <cmath>

namespace gf::pointerclicks {

    CClickReport::CClickReport() : m_budget(kBurst, kRefill) {}

    void CClickReport::setOn(bool on) {
        m_on = on;
    }

    bool CClickReport::on() const {
        return m_on;
    }

    std::optional<SClick> CClickReport::press(double x, double y, bool locked, events::TimePoint now) {
        constexpr double kFar = 1e6;
        if (!m_on || locked || !(std::abs(x) <= kFar) || !(std::abs(y) <= kFar)) // a NaN fails both comparisons
            return std::nullopt;
        if (!m_budget.take(now))
            return std::nullopt;
        return SClick{.x = static_cast<int>(std::lround(x)), .y = static_cast<int>(std::lround(y)), .id = m_seq++ % kKeys};
    }

} // namespace gf::pointerclicks
