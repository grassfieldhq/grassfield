#include "PresentationPointer.hpp"

#include "DeferredFocus.hpp"
#include "Ipc.hpp"
#include "Plugin.hpp"
#include "core/EventThrottle.hpp"
#include "core/PointerClicks.hpp"
#include "core/PointerShake.hpp"
#include "core/Protocol.hpp"

#include <hyprland/src/managers/input/InputManager.hpp>

#include <cmath>
#include <optional>
#include <string_view>

namespace gf::presentation {

    namespace pc = gf::pointerclicks;
    namespace ps = gf::pointershake;

    namespace {
        struct SState {
            pc::CClickReport   clicks;
            ps::CShakeDetector shake;
            // The last button event was a press: a button is held, also one the plugin takes for itself (a titlebar, a shared edge), which
            // Hyprland does not count.
            bool               held = false;
        };

        // Constructed on first use inside a guarded call (R13).
        SState& st() {
            static SState s;
            return s;
        }

        // "true" or "false" exactly; anything else is refused.
        std::optional<bool> parseSwitch(std::string_view value) {
            if (value == "true")
                return true;
            if (value == "false")
                return false;
            return std::nullopt;
        }
    } // namespace

    bool config(std::string_view key, std::string_view value) {
        const bool clicks = key == pc::kConfigPointerClicks;
        if (!clicks && key != ps::kConfigPointerShake)
            return false;
        const auto on = parseSwitch(value);
        if (!on) {
            logRequest(Log::WARN, "config: rejected ({} = true|false)", key);
            return true;
        }
        if (clicks)
            st().clicks.setOn(*on);
        else
            st().shake.setOn(*on);
        logRequest(Log::INFO, "config: {} = {}", key, value);
        return true;
    }

    void beforePointerButton(bool pressed) {
        st().held    = pressed;
        auto& clicks = st().clicks;
        if (!pressed || !clicks.on() || !g_pInputManager)
            return;
        const auto at    = g_pInputManager->getMouseCoordsInternal();
        const auto click = clicks.press(at.x, at.y, deferredFocus::sessionLocked(), events::Clock::now());
        if (click)
            ipc::postEvent(events::Key{.channel = events::Channel::PointerClick, .id = click->id}, gfc::pointerClickJson(click->x, click->y));
    }

    void beforePointerMotion() {
        auto& shake = st().shake;
        if (!shake.on() || !g_pInputManager)
            return;
        const auto at   = g_pInputManager->getMouseCoordsInternal();
        const bool idle = !st().held && !g_pInputManager->hasHeldButtons() && !deferredFocus::sessionLocked();
        if (shake.motion(at.x, at.y, idle, events::Clock::now()))
            ipc::postEvent(events::Key{.channel = events::Channel::PointerShake},
                           gfc::pointerShakeJson(static_cast<int>(std::lround(at.x)), static_cast<int>(std::lround(at.y))));
    }

    void stop() {
        st() = SState{};
    }

} // namespace gf::presentation
