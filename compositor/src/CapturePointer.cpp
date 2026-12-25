#include "CapturePointer.hpp"

#include "Outputs.hpp"
#include "Plugin.hpp"
#include "core/CapturePointer.hpp"

#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/pointer/cursor/CursorShapeOverrideController.hpp>

#include <string>
#include <vector>

namespace gf::capturePointer {

    namespace {
        namespace cp = gf::capturepointer;

        struct SState {
            bool                             ready = false;
            bool                             armed = false;
            bool                             shown = false;
            std::vector<CHyprSignalListener> listeners;
        };

        // Constructed on first use inside a guarded call (R13).
        SState& st() {
            static SState s;
            return s;
        }

        // A toolbar surface exists on some output (a layer stays in its output's list until it is destroyed; its close,
        // layer.closed, disarms the camera first).
        bool toolbarMapped() {
            bool found = false;
            gf::outputs::forEach([&found](const PHLMONITOR& m) {
                for (const auto& level : m->m_layerSurfaceLayers) {
                    for (const auto& ref : level) {
                        const auto ls = ref.lock();
                        if (ls && ls->m_namespace == cp::kNamespace)
                            found = true;
                    }
                }
            });
            return found;
        }

        // The lowest override group: Hyprland's own (a drag's resize arrows, drag and drop) still win while they last.
        constexpr auto kGroup = Pointer::Cursor::CURSOR_OVERRIDE_UNKNOWN;

        void apply() {
            auto& s = st();
            if (!Pointer::Cursor::overrideController)
                return;
            const bool armed = s.ready && s.armed;
            switch (cp::next(s.shown, armed, armed && toolbarMapped())) { // no layer walk while disarmed
            case cp::Change::Show:
                Pointer::Cursor::overrideController->setOverride(std::string{cp::kShape}, kGroup);
                s.shown = true;
                break;
            case cp::Change::Hide:
                Pointer::Cursor::overrideController->unsetOverride(kGroup);
                s.shown = false;
                break;
            case cp::Change::None:
                break;
            }
        }

        void onLayerClosed(const PHLLS& ls) {
            if (!ls || ls->m_namespace != cp::kNamespace)
                return;
            st().armed = false; // the toolbar went away (closed, or its shell quit): never leave the camera on
            apply();
        }
    } // namespace

    bool start() {
        auto& s = st();
        auto& bus = Event::bus();
        if (!bus)
            return false;
        s.listeners.push_back(bus->m_events.layer.closed.listen([](const PHLLS& ls) { gf::guarded("capture pointer layer.closed", [&] { onLayerClosed(ls); }); }));
        s.armed = false;
        s.shown = false;
        s.ready = true;
        return true;
    }

    void stop() {
        auto& s = st();
        s.armed = false;
        apply();
        s.ready = false;
        s.listeners.clear();
    }

    bool ready() {
        return st().ready;
    }

    void arm(bool on) {
        auto& s = st();
        if (!s.ready)
            return;
        s.armed = on;
        apply();
    }

} // namespace gf::capturePointer
