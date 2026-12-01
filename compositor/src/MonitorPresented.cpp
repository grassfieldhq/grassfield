#include "MonitorPresented.hpp"

#include "Plugin.hpp"
#include "core/MonitorPresented.hpp"

#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include <algorithm>
#include <memory>
#include <vector>

namespace gf::monitorPresented {

    namespace {
        // One monitor. The listeners last: members are destroyed in reverse order, so they go before the state they write.
        struct SMonitor {
            PHLMONITORREF           monitor;
            WP<Aquamarine::IOutput> output; // the output whose present events are listened to
            CPresence               presence;
            CHyprSignalListener     present;
            CHyprSignalListener     dpms;
            CHyprSignalListener     mode;
            CHyprSignalListener     connect;
        };

        struct SState {
            std::vector<CHyprSignalListener>       listeners; // monitors added and removed
            std::vector<std::unique_ptr<SMonitor>> monitors;  // stable addresses: the listeners point at their entry
            bool                                   ready = false;
        };

        // Constructed on first use inside a guarded call (R13); stop() removes every listener before dlclose.
        SState& st() {
            static SState s;
            return s;
        }

        // Enabled with its DPMS on in Hyprland's view: a presented frame counts only then.
        bool on(const PHLMONITORREF& ref) {
            const auto m = ref.lock();
            return m && m->m_enabled && m->m_dpmsStatus;
        }

        // Listens to the output's present events (again when the monitor's output is another one than before).
        void listenOutput(SMonitor& e, const PHLMONITOR& m) {
            if (!m->m_output || e.output.lock() == m->m_output)
                return;
            e.output        = m->m_output;
            SMonitor* entry = &e; // owned by st().monitors; the listener dies with it
            e.present       = m->m_output->events.present.listen([entry](const Aquamarine::IOutput::SPresentEvent& event) {
                guarded("monitor presented present", [&] { entry->presence.present(event.presented, on(entry->monitor)); });
            });
        }

        SMonitor* find(const PHLMONITOR& m) {
            for (const auto& e : st().monitors) {
                if (e && e->monitor.lock() == m)
                    return e.get();
            }
            return nullptr;
        }

        void attach(const PHLMONITOR& m) {
            auto& s = st();
            std::erase_if(s.monitors, [](const std::unique_ptr<SMonitor>& e) { return !e || e->monitor.expired(); });
            if (!m)
                return;
            if (auto* e = find(m)) {
                listenOutput(*e, m);
                return;
            }
            auto      e     = std::make_unique<SMonitor>();
            SMonitor* entry = e.get();
            e->monitor      = m;
            e->dpms         = m->m_events.dpmsChanged.listen([entry] { entry->presence.reset(); });
            e->mode         = m->m_events.modeChanged.listen([entry] { entry->presence.reset(); });
            e->connect      = m->m_events.connect.listen([entry] {
                entry->presence.reset();
                guarded("monitor presented connect", [entry] {
                    if (const auto mon = entry->monitor.lock())
                        listenOutput(*entry, mon);
                });
            });
            listenOutput(*e, m);
            s.monitors.push_back(std::move(e));
        }

        void detach(const PHLMONITOR& m) {
            std::erase_if(st().monitors, [&m](const std::unique_ptr<SMonitor>& e) {
                const auto mine = e ? e->monitor.lock() : nullptr;
                return !mine || mine == m;
            });
        }
    } // namespace

    bool start() {
        auto& s = st();
        if (s.ready)
            return true;
        auto& bus = Event::bus();
        if (!bus || !State::monitorState())
            return false;
        auto& ev = bus->m_events.monitor;
        // newMon: before onConnect (its applyMonitorRule and connect reset the state); added: a monitor enabled again.
        s.listeners.push_back(ev.newMon.listen([](const PHLMONITOR& m) { guarded("monitor presented newMon", [&] { attach(m); }); }));
        s.listeners.push_back(ev.added.listen([](const PHLMONITOR& m) { guarded("monitor presented added", [&] { attach(m); }); }));
        s.listeners.push_back(ev.destroyMon.listen([](const PHLMONITOR& m) { guarded("monitor presented destroy", [&] { detach(m); }); }));
        // Monitors already there stay Unknown until their next change or frame (one that presents nothing while idle is not
        // judged on a state from before the load).
        for (const auto& m : State::monitorState()->allMonitors())
            attach(m);
        s.ready = true;
        return true;
    }

    void stop() {
        auto& s = st();
        s.monitors.clear(); // the per-monitor listeners first: they point into their entries
        s.listeners.clear();
        s.ready = false;
    }

    bool ready() {
        return st().ready;
    }

    std::string json() {
        std::vector<SEntry> out;
        if (const auto& state = State::monitorState()) {
            for (const auto& m : state->allMonitors()) {
                if (const auto* e = m ? find(m) : nullptr)
                    out.push_back(SEntry{.name = m->m_name, .state = e->presence.state()});
            }
        }
        return presentedJson(out);
    }

    void reapplied(std::string_view name) {
        for (const auto& e : st().monitors) {
            const auto m = e ? e->monitor.lock() : nullptr;
            if (m && m->m_name == name)
                e->presence.reset();
        }
    }

} // namespace gf::monitorPresented
