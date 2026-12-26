#pragma once

// Sticky Keys (ADR-0083, docs/specs/compositor.md FR61): the modifier keys that hold for the next key, for the menu bar's sign. Pure:
// no Hyprland, no key is ever seen here, only which modifiers are latched or locked.

#include <cstdint>
#include <string>
#include <string_view>

namespace gf::sticky {

    // Grassfield's xkb option (packaging/xkb/grassfield): without it in a keyboard's options nothing here runs.
    inline constexpr std::string_view kOption = "grassfield:sticky_keys";

    // Whether the comma-separated xkb options hold it.
    bool chosen(std::string_view options);

    // xkb's latched modifiers (they hold for the next key) and its locked ones (they hold until the key is pressed again), kept to
    // Shift, Control, Alt, Super and AltGr: Caps Lock and Num Lock have their own lights.
    struct Held {
        uint32_t latched = 0;
        uint32_t locked  = 0;

        bool     operator==(const Held&) const = default;
    };

    Held held(uint32_t latched, uint32_t locked);

    // {"v":"gfc/1","type":"keys-held","latched":["shift"],"locked":["ctrl"]}; both lists empty when nothing holds.
    std::string heldJson(const Held& held);

} // namespace gf::sticky
