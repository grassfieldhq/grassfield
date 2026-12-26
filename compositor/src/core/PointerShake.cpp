#include "PointerShake.hpp"

#include <algorithm>
#include <cmath>

namespace gf::pointershake {

    void CShakeDetector::setOn(bool on) {
        m_on = on;
        forget();
    }

    bool CShakeDetector::on() const {
        return m_on;
    }

    void CShakeDetector::forget() {
        m_x       = {};
        m_y       = {};
        m_started = false;
    }

    bool CShakeDetector::SAxis::move(double at, events::TimePoint now) {
        if (dir == 0) {
            if (std::abs(at - from) >= kTurn) {
                dir = at > from ? 1 : -1;
                far = at;
            }
            return false;
        }
        if ((at - far) * dir >= 0) {
            far = at;
            return false;
        }
        if (std::abs(at - far) < kTurn)
            return false;
        // The way back: the stroke from `from` to `far` ended.
        if (std::abs(far - from) >= kStroke) {
            for (size_t i = kStrokes - 1; i > 0; --i)
                begun[i] = begun[i - 1];
            begun[0] = since;
            count    = std::min(count + 1, kStrokes);
        } else
            count = 0;
        from  = far;
        far   = at;
        since = now;
        dir   = -dir;
        return count == kStrokes && now - begun[kStrokes - 1] <= kWindow;
    }

    bool CShakeDetector::motion(double x, double y, bool idle, events::TimePoint now) {
        if (!m_on)
            return false;
        if (!idle || !std::isfinite(x) || !std::isfinite(y) || now < m_restUntil) {
            forget();
            return false;
        }
        if (!m_started) {
            m_x       = {.from = x, .far = x, .since = now};
            m_y       = {.from = y, .far = y, .since = now};
            m_started = true;
            return false;
        }
        const bool alongX = m_x.move(x, now);
        const bool alongY = m_y.move(y, now);
        if (!alongX && !alongY)
            return false;
        forget();
        m_restUntil = now + kRest;
        return true;
    }

} // namespace gf::pointershake
