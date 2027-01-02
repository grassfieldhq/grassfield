#pragma once

// Where a drag is when it enters a surface (docs/specs/compositor.md "Where a drag enters"; audit of file drags, 2027-01-02).
// Hyprland (0.57.2, CWLDataDeviceProtocol::updateDrag) tells the surface that the drag is at its middle, and the true place comes with the next
// motion. A hand that stops or lets go at that moment left its files in the middle of the window, or on no tile of the Dock. The plugin has
// Hyprland look at the pointer again right after the enter (CInputManager::simulateMouseMovement, as LayerPointer.cpp), which sends that motion, and
// before the button comes up when it comes up first. Nothing else of the drag is touched. Compositor thread only, nothing blocks.

namespace gf::dragEnter {

    // Listens to the seat's drag focus. False if the listener could not be registered: a drag then enters as Hyprland says.
    bool start();

    // Unload: the listener and the scheduled callback are removed (their code is in this library). Safe to call more than once.
    void stop();

    // From the plugin's first pointer button listener, before Hyprland handles the button.
    void beforePointerButton(bool pressed);

} // namespace gf::dragEnter
