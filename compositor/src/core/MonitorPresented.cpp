#include "MonitorPresented.hpp"

#include "Tiling.hpp"

#include <algorithm>
#include <vector>

namespace gf::monitorPresented {

    void CPresence::reset() {
        m_state = Presence::NotPresented;
    }

    void CPresence::present(bool presented, bool on) {
        if (presented && on)
            m_state = Presence::Presented;
    }

    Presence CPresence::state() const {
        return m_state;
    }

    std::string presentedJson(std::span<const SEntry> monitors) {
        std::string                   out = R"({"v":"gfc/1","type":"presented","monitors":{)";
        std::vector<std::string_view> named;
        named.reserve(monitors.size());
        for (const auto& m : monitors) {
            if (m.state == Presence::Unknown || !tiling::outputNameOk(m.name) || std::ranges::find(named, m.name) != named.end())
                continue;
            if (!named.empty())
                out += ',';
            named.push_back(m.name);
            out += '"';
            out += m.name; // [A-Za-z0-9._-] only: nothing to escape
            out += m.state == Presence::Presented ? R"(":true)" : R"(":false)";
        }
        out += "}}";
        return out;
    }

} // namespace gf::monitorPresented
