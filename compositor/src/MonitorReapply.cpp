#include "MonitorReapply.hpp"

#include "DeferredFocus.hpp"
#include "Ipc.hpp"
#include "MonitorPresented.hpp"
#include "Plugin.hpp"
#include "core/MonitorReapply.hpp"
#include "core/Protocol.hpp"

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/config/shared/monitor/MonitorRuleManager.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include <aquamarine/backend/DRM.hpp>
#include <aquamarine/backend/Session.hpp>

#include <functional>
#include <string>
#include <utility>
#include <vector>

namespace {
    namespace mr = gf::monitorReapply;

    struct SState {
        bool                      ready = false;
        std::vector<std::string>  requests; // waiting for the event loop ("" = every monitor), each posts its event
        gf::deferredFocus::CLater later;    // runs them (its callback is code of this library: cancelled by stop())
    };

    // Constructed on first use inside a guarded call (R13). stop() cancels the callback before dlclose.
    SState& st() {
        static SState s;
        return s;
    }

    // Hyprland's monitors as core/MonitorReapply sees them (allMonitors: what ensureMonitorStatus walks).
    std::vector<mr::SMonitor> listed(const std::vector<PHLMONITOR>& monitors) {
        std::vector<mr::SMonitor> out;
        out.reserve(monitors.size());
        for (const auto& m : monitors)
            out.push_back(mr::SMonitor{.name = m ? std::string_view{m->m_name} : std::string_view{}, .reapplicable = m && m->m_output && !m->m_isUnsafeFallback});
        return out;
    }

    void post(std::string_view monitor, bool dpms) {
        gf::ipc::postEvent(gf::events::Key{.channel = gf::events::Channel::MonitorReapplied, .id = std::hash<std::string_view>{}(monitor)},
                           gf::gfc::monitorReappliedJson(monitor, dpms));
    }

    bool sessionActive() {
        return g_pCompositor && g_pCompositor->m_sessionActive && !g_pCompositor->m_isShuttingDown;
    }

    // A monitor's output as core rechecksOutputs sees it (aquamarine's public members only: the backend's type and DRM device,
    // CDRMOutput::enabledState).
    mr::SOutput outputOf(const PHLMONITOR& m) {
        mr::SOutput out{.enabled = m->m_enabled, .dpmsOn = m->m_dpmsStatus};
        const auto  backend = m->m_output ? m->m_output->getBackend() : nullptr;
        if (!backend || backend->type() != Aquamarine::AQ_BACKEND_DRM)
            return out;
        const auto* drm = dynamic_cast<const Aquamarine::CDRMOutput*>(m->m_output.get());
        if (!drm)
            return out;
        out.drm           = true;
        out.outputEnabled = drm->enabledState;
        out.device        = backend->drmFD();
        return out;
    }

    // The DRM backend of device `fd` re-checks its connectors and CRTCs (aquamarine 0.15.1 CDRMBackend::recheckOutputs, a
    // private member): the change event a kernel hotplug uevent gives that device (CSession::dispatchUdevEvents, HOTPLUG=1),
    // whose one listener is that backend (DRM.cpp registerGPU, AQ_SESSION_EVENT_CHANGE_HOTPLUG: recheckOutputs(); Hyprland
    // 0.56.2 listens to no session device). Only while the session is active. True when the device was found.
    bool recheckDevice(int fd) {
        if (!g_pCompositor || !g_pCompositor->m_aqBackend || !g_pCompositor->m_aqBackend->hasSession())
            return false;
        const auto& session = g_pCompositor->m_aqBackend->session;
        if (!session || !session->active)
            return false;
        const auto devices = session->sessionDevices; // copied: a re-check may add or remove outputs, never devices, but no list is held
        for (const auto& d : devices) {
            if (d && d->fd == fd) {
                Aquamarine::CSessionDevice::SChangeEvent event; // no connector or property named: the whole device, as a bare uevent
                event.type = Aquamarine::CSessionDevice::AQ_SESSION_EVENT_CHANGE_HOTPLUG;
                d->events.change.emit(event);
                return true;
            }
        }
        return false;
    }

    // The lost CRTC (audit 2.1; core rechecksOutputs): a monitor named whose DRM output is still disabled although Hyprland has
    // it on (its enabling commit failed, most often "No CRTC attached to output") first has its device re-check its outputs and
    // CRTCs, once per device, the re-check aquamarine runs at a hotplug and at the session's return from another VT
    // (restoreAfterVT): a CRTC free by then is given to it, so the DPMS-on and modeset commits that follow can succeed.
    void recheckLostOutputs(const std::vector<PHLMONITOR>& monitors, const std::vector<bool>& chosen) {
        std::vector<mr::SOutput> outputs;
        for (size_t i = 0; i < monitors.size(); ++i) {
            const auto& m = monitors[i];
            if (!chosen[i] || !m || !m->m_output)
                continue;
            outputs.push_back(outputOf(m));
            if (mr::rechecksOutputs(outputs.back()))
                gf::logRequest(Log::WARN, "monitors reapply: {}: its DRM output is still disabled although Hyprland has it on (its enabling commit failed): "
                                          "the outputs and CRTCs of its device are checked again first, as at a hotplug",
                               m->m_name);
        }
        for (const int fd : mr::recheckDevices(outputs)) {
            if (!recheckDevice(fd))
                gf::logRequest(Log::WARN, "monitors reapply: no session device for DRM device fd {}: its outputs are not checked again", fd);
        }
    }

    void run() {
        auto&      s        = st();
        const auto requests = std::exchange(s.requests, {});
        if (requests.empty())
            return;
        const auto& state = State::monitorState();
        const auto& rules = Config::monitorRuleMgr();
        if (!sessionActive() || !state || !rules) {
            gf::logRequest(Log::WARN, "monitors reapply: Hyprland's session is inactive or its monitors are gone: nothing done");
            return;
        }
        // Copied: applying a rule may add or remove monitors from Hyprland's lists.
        const std::vector<PHLMONITOR> monitors = state->allMonitors();
        const auto                    view     = listed(monitors);
        std::vector<bool>             chosen(monitors.size(), false);
        for (const auto& r : requests) {
            for (const auto i : mr::select(r, view).monitors)
                chosen[i] = true;
        }
        // Before the commits: a lost CRTC is given back only by this re-check (a monitor it disconnects loses its output and
        // is skipped below).
        recheckLostOutputs(monitors, chosen);
        std::vector<std::pair<std::string, bool>> done; // name, DPMS on forced: kept for the events (Hyprland's lists may change)
        for (size_t i = 0; i < monitors.size(); ++i) {
            const auto& m = monitors[i];
            if (!chosen[i] || !m || !m->m_output)
                continue;
            const bool dpms = mr::forcesDpmsOn(m->m_enabled, m->m_dpmsStatus);
            gf::monitorPresented::reapplied(m->m_name); // its frames count again from here (feature monitor-presented)
            if (dpms) {
                m->m_dpmsStatus = false; // else setDPMS(true) returns at once, whatever the output shows
                m->setDPMS(true);
            }
            m->m_activeMonitorRule = {}; // "rules were lost" (Compositor.cpp, the session's return): applied again in full
            done.emplace_back(m->m_name, dpms);
        }
        if (done.empty())
            return;
        rules->scheduleReload();
        rules->ensureMonitorStatus();
        rules->ensureVRR();
        for (const auto& [name, dpms] : done) {
            gf::logRequest(Log::INFO, "monitors reapply: {}: rule applied again{}", name, dpms ? ", DPMS on forced" : "");
            post(name, dpms);
        }
    }
} // namespace

namespace gf::monitorReapply {

    bool start() {
        auto& s = st();
        s.later.clear(); // a previous stop() cancelled it
        s.requests.clear();
        s.ready = State::monitorState() != nullptr && Config::monitorRuleMgr() != nullptr;
        if (!s.ready)
            gf::log(Log::WARN, "monitors reapply: Hyprland's monitor state or rule manager is missing: monitor-reapply not advertised");
        return s.ready;
    }

    void stop() {
        auto& s = st();
        s.later.cancel();
        s.requests.clear();
        s.ready = false;
    }

    bool ready() {
        return st().ready;
    }

    bool request(std::string_view request) {
        auto& s = st();
        if (!s.ready)
            return false;
        const auto& state = State::monitorState();
        if (!state)
            return false;
        const auto selection = select(request, listed(state->allMonitors()));
        if (selection.refusal == Refusal::InvalidName) {
            gf::logRequest(Log::WARN, "monitors reapply: rejected: the name is not 1-64 characters of [A-Za-z0-9._-]");
            return false;
        }
        if (selection.refusal == Refusal::NoMatch) {
            gf::logRequest(Log::WARN, "monitors reapply: no monitor named '{}': nothing done", request);
            return false;
        }
        if (!sessionActive()) {
            gf::logRequest(Log::INFO, "monitors reapply: Hyprland's session is inactive (another VT): nothing done, its return reapplies every monitor");
            return false;
        }
        s.requests.emplace_back(request);
        s.later.schedule([] { gf::guarded("monitors reapply", [] { run(); }); });
        return true;
    }

} // namespace gf::monitorReapply
