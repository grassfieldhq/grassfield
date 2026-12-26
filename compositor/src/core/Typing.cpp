#include "Typing.hpp"

#include <algorithm>

namespace gf::typing {

    Kind kindOf(uint32_t code) {
        // linux/input-event-codes.h
        constexpr uint32_t kEsc = 1, kTab = 15, kEnter = 28, kLeftCtrl = 29, kLeftShift = 42, kRightShift = 54, kLeftAlt = 56, kCaps = 58, kF1 = 59, kF10 = 68, kNum = 69,
                           kF11 = 87, kF12 = 88, kKeypadEnter = 96, kRightCtrl = 97, kRightAlt = 100, kLeftMeta = 125, kRightMeta = 126, kMute = 113, kPower = 116, kPause = 119;
        switch (code) {
            case kLeftCtrl:
            case kLeftShift:
            case kRightShift:
            case kLeftAlt:
            case kCaps:
            case kNum:
            case kRightCtrl:
            case kRightAlt:
            case kLeftMeta:
            case kRightMeta: return Kind::Silent;
            case kEsc:
            case kTab:
            case kEnter:
            case kKeypadEnter:
            case kF11:
            case kF12: return Kind::Choice;
            default: break;
        }
        if (code >= kMute && code <= kPower)
            return Kind::Silent;
        if (code >= kF1 && code <= kF10)
            return Kind::Choice;
        return code < kPause ? Kind::Typed : Kind::Silent; // media and other keys past the letter block
    }

    void CTyping::key(uint32_t code, bool command, uint64_t nowMs) {
        const Kind kind = kindOf(code);
        if (kind == Kind::Silent)
            return;
        if (command || kind == Kind::Choice) {
            m_count = 0;
            return;
        }
        m_first = m_count > 0 ? m_last : nowMs;
        m_last  = nowMs;
        m_count = std::min(m_count + 1, kKeys);
    }

    void CTyping::click() {
        m_count = 0;
    }

    bool CTyping::active(uint64_t nowMs) const {
        return m_count >= kKeys && nowMs >= m_last && nowMs - m_last <= kWindowMs && m_last - m_first <= kWindowMs;
    }

} // namespace gf::typing
