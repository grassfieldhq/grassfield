#pragma once

// Sticky Keys (ADR-0097), Hyprland 0.56.2 glue: while the seat's keyboard has Grassfield's xkb option, says on the gfc/1 event which
// modifier keys hold (core/StickyKeys.*), after each key and when the configuration is read again. It reads the keyboard's latched and
// locked modifiers, never which key was pressed, and changes nothing. Compositor thread only, nothing blocks.

namespace gf::stickyKeys {

    // False without Hyprland's event bus.
    bool start();

    // Unload: the listeners and the callback removed (they are code of this library).
    void stop();

} // namespace gf::stickyKeys
