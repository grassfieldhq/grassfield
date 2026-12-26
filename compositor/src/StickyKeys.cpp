#include "StickyKeys.hpp"

#include "DeferredFocus.hpp"
#include "Ipc.hpp"
#include "Plugin.hpp"
#include "core/StickyKeys.hpp"

#include "HyprCompat.hpp"
#include <hyprland/src/devices/IKeyboard.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/managers/SeatManager.hpp>

#include <vector>

namespace {
    struct SState {
        gf::sticky::Held                 said;  // what the shell was told last (nothing holds at the start)
        gf::deferredFocus::CLater        later; // one look after the key (code of this library)
        std::vector<CHyprSignalListener> listeners;
        WP<IKeyboard>                    watched; // the seat's keyboard, whose modifiers are followed
        CHyprSignalListener              modifiers;
    };

    SState& S() {
        static SState s;
        return s;
    }

    SP<IKeyboard> keyboard() {
        return g_pSeatManager ? g_pSeatManager->m_keyboard.lock() : nullptr;
    }

    bool on(const SP<IKeyboard>& k) {
        return k && gf::sticky::chosen(k->m_currentRules.options);
    }

    void lookAfter();

    // With an input method (fcitx5, which Omarchy starts) the keys come back through a keyboard of its own, whose modifiers follow the key in a
    // message of their own: one look after the key alone came too early at times, and a held key was not shown. Never called from
    // the signal it replaces.
    void watch(const SP<IKeyboard>& k) {
        auto& s = S();
        if (!k || s.watched.lock() == k)
            return;
        s.watched   = k;
        s.modifiers = k->m_keyboardEvents.modifiers.listen([](const IKeyboard::SModifiersEvent& /*e*/) {
            gf::guarded("sticky keys modifiers", [] {
                if (on(keyboard()) || S().said != gf::sticky::Held{})
                    lookAfter();
            });
        });
    }

    void look() {
        const auto k = keyboard();
        if (on(k))
            watch(k);
        const auto now = on(k) ? gf::sticky::held(k->m_modifiersState.latched, k->m_modifiersState.locked) : gf::sticky::Held{};
        if (now == S().said)
            return;
        S().said = now;
        gf::ipc::postEvent(gf::events::Key{.channel = gf::events::Channel::KeysHeld, .id = 0}, gf::sticky::heldJson(now));
    }

    // The key event comes before Hyprland counts the key: the modifiers are read from the event loop, after it.
    void lookAfter() {
        S().later.schedule([] { gf::guarded("sticky keys", [] { look(); }); });
    }
} // namespace

namespace gf::stickyKeys {

    bool start() {
        auto& bus = Event::bus();
        if (!bus)
            return false;
        auto& s = S();
        s.said  = {};
        s.later.cancel();
        auto& ev = bus->m_events;
        s.listeners.push_back(ev.input.keyboard.key.listen([](IKeyboard::SKeyEvent e, Event::SCallbackInfo& info) {
            gf::keyPath("sticky keys", [](const IKeyboard::SKeyEvent& /*e*/, Event::SCallbackInfo& /*info*/) {
                const auto k = keyboard();
                if (on(k))
                    watch(k);
                if (on(k) || S().said != gf::sticky::Held{})
                    lookAfter();
            }, e, info);
        }));
        s.listeners.push_back(ev.config.reloaded.listen([] { gf::guarded("sticky keys config", [] { lookAfter(); }); }));
        return true;
    }

    void stop() {
        S().listeners.clear();
        S().modifiers.reset();
        S().watched.reset();
        S().later.cancel();
        S().said = {};
    }

} // namespace gf::stickyKeys
