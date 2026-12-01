#include "MonitorReapply.hpp"

#include "Tiling.hpp"

#include <algorithm>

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

    bool rechecksOutputs(const SOutput& output) {
        return output.drm && output.enabled && output.dpmsOn && !output.outputEnabled;
    }

    std::vector<int> recheckDevices(std::span<const SOutput> outputs) {
        std::vector<int> out;
        for (const auto& o : outputs) {
            if (o.device >= 0 && rechecksOutputs(o) && std::ranges::find(out, o.device) == out.end())
                out.push_back(o.device);
        }
        return out;
    }

} // namespace gf::monitorReapply
