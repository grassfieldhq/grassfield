#pragma once

// The camera pointer of the capture toolbar's window pick: Hyprland glue; the rule is in core/CapturePointer.*.
// Compositor thread only, nothing blocks.

namespace gf::capturePointer {

    // Listens for the toolbar's layer closing. False when Hyprland's event bus is missing (the verb is then not registered).
    bool start();

    // Unload: the pointer comes back if the camera shows (the override names no code of this library). Safe more than once.
    void stop();

    bool ready();

    // hl.plugin.grassfield.capture_pointer(on): the shell's wish; the camera shows while it holds and a toolbar is mapped.
    void arm(bool on);

} // namespace gf::capturePointer
