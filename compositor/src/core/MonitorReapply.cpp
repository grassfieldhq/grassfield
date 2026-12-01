#include "MonitorReapply.hpp"

#include "Tiling.hpp"

namespace gf::monitorReapply {

    SSelection select(std::string_view request, std::span<const SMonitor> monitors) {
        SSelection out;
        if (!request.empty() && !tiling::outputNameOk(request)) {
            out.refusal = Refusal::InvalidName;
            return out;
        }
        for (size_t i = 0; i < monitors.size(); ++i) {
            if (monitors[i].reapplicable && (request.empty() || monitors[i].name == request))
                out.monitors.push_back(i);
        }
        if (out.monitors.empty())
            out.refusal = Refusal::NoMatch;
        return out;
    }

    bool forcesDpmsOn(bool enabled, bool dpmsOn) {
        return enabled && dpmsOn;
    }

} // namespace gf::monitorReapply
