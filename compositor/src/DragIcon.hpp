#pragma once

// The picture of a drag and drop stays where it was taken (docs/specs/compositor.md "Drag picture"; audit of 2026-12-25, A4-14).
// Hyprland (0.57.2, CWLDataDeviceProtocol::renderDND) draws it at the pointer plus the offset of the picture surface's LAST commit. An
// offset is relative to the buffer before it, and Qt asks for the whole one once: and Hyprland's handler of wl_surface.attach, which always
// comes after, writes (0, 0) over it. The picture jumped so that its top left corner was at the pointer. The plugin reads the offsets the
// client asks for from its requests (libwayland's protocol logger, as ToplevelDrag.cpp), adds them up, commit after commit, and leaves
// the sum in the surface's state, which is what Hyprland reads. Nothing else of the drag is touched, and no other surface.
// Compositor thread only, nothing blocks. Reported upstream when it is accepted there; the sum then equals what Hyprland keeps.

namespace gf::dragIcon {

    // Listens for new surfaces. False if the listener could not be registered: pictures are then drawn as Hyprland does.
    bool start();

    // Unload: every listener is removed (their callbacks are code of this library). Safe to call more than once.
    void stop();

} // namespace gf::dragIcon
