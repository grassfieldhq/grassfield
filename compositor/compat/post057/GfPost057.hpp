#pragma once
// Local compatibility (Hyprland after 0.57): Hyprland replaced its global managers with accessors in namespaces. The
// plugin's names map onto them; force-included in builds against such a Hyprland (CMakeLists.txt).
#define GF_HYPRLAND_POST057 1
#define g_pInputManager (::Input::mgr())
#define g_pHyprRenderer (::Render::renderer())
#define g_pEventLoopManager (::EventLoop::mgr())
#define g_layoutManager (::Layout::mgr())
#define g_pSeatManager (::Seat::mgr())
#define g_pSessionLockManager (::SessionLock::mgr())
#define g_pCompositor (::Core::compositor())
#define g_pDecorationPositioner (::Render::decorationPositioner())
#define g_pPluginSystem (::Plugins::system())
// Used as Render::GL::g_pHyprOpenGL.
#define g_pHyprOpenGL gl()
