import QtQuick
import Quickshell.Hyprland

// The compositor's focus grab (hyprland_focus_grab_v1): while `active` its `windows` have the keyboard at once, whatever their
// layer asks for, and a press anywhere else ends it (`cleared`) and goes where it was aimed (measured: ADR-0012). For a surface
// that takes the keyboard for a moment and must not hold it from the windows, as an Exclusive layer would: an answer typed in a
// banner (docs/specs/notifications.md, Answering in the notification). Who had the keyboard before is FocusReturn's.
HyprlandFocusGrab {}
