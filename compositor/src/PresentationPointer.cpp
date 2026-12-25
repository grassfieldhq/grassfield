#include "PresentationPointer.hpp"

#include "DeferredFocus.hpp"
#include "Ipc.hpp"
#include "Plugin.hpp"
#include "core/EventThrottle.hpp"
#include "core/PointerClicks.hpp"
#include "core/Protocol.hpp"

#include <hyprland/src/managers/input/InputManager.hpp>

#include <optional>
#include <string_view>

namespace gf::presentation {

    namespace pc = gf::pointerclicks;

    namespace {
        struct SState {
            pc::CClickReport clicks;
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
        if (key != pc::kConfigPointerClicks)
            return false;
        const auto on = parseSwitch(value);
        if (!on) {
            logRequest(Log::WARN, "config: rejected ({} = true|false)", key);
            return true;
        }
        st().clicks.setOn(*on);
        logRequest(Log::INFO, "config: {} = {}", key, value);
        return true;
    }

    void beforePointerButton(bool pressed) {
        auto& clicks = st().clicks;
        if (!pressed || !clicks.on() || !g_pInputManager)
            return;
        const auto at    = g_pInputManager->getMouseCoordsInternal();
        const auto click = clicks.press(at.x, at.y, deferredFocus::sessionLocked(), events::Clock::now());
        if (click)
            ipc::postEvent(events::Key{.channel = events::Channel::PointerClick, .id = click->id}, gfc::pointerClickJson(click->x, click->y));
    }

    void stop() {
        st() = SState{};
    }

} // namespace gf::presentation
