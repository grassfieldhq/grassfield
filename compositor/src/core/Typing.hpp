#pragma once

// Whether the person is typing right now (pure logic; docs/specs/compositor.md "Activation requests", audit of 2026-12-25, A11-09).
//
// An application may ask for the front at any moment. Hyprland 0.57 gives it only to a request that carries the serial of an
// input the application received, but keeps the last few hundred serials, however old, and asks nothing of an X11 application: a
// message that arrives, or a page that has loaded, still took the keyboard from the window the person was writing in, and the
// rest of the sentence went there. The session refuses the front to such a request while the person types (the Dock marks the
// application instead); a request that answers a click or a Return is given it as before.

#include <cstdint>

namespace gf::typing {

    // The person types: at least kKeys keys in the last kWindowMs, none of them followed by a click or by a key that chooses.
    inline constexpr uint64_t kWindowMs = 3000;
    inline constexpr int      kKeys     = 2;

    // What a key means here, by its evdev code: a modifier says nothing, Return, Escape and the function keys choose or leave (an
    // application they open or bring forward may take the front), any other is typed.
    enum class Kind : uint8_t {
        Silent,
        Choice,
        Typed,
    };
    Kind kindOf(uint32_t evdevCode);

    class CTyping {
      public:
        // A key went down (`command`: Super, Ctrl or Alt was held: a shortcut chooses, it does not type).
        void key(uint32_t evdevCode, bool command, uint64_t nowMs);
        // A pointer button or a finger went down.
        void click();
        [[nodiscard]] bool active(uint64_t nowMs) const;

      private:
        uint64_t m_last  = 0; // the latest typed key
        uint64_t m_first = 0; // the one before it
        int      m_count = 0; // typed keys since the last choice, up to kKeys
    };

} // namespace gf::typing
