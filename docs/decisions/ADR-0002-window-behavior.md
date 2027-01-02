# ADR-0002: Window behavior
Status: Accepted (owner delegation D-5, 2026-10-23; status before acceptance: Proposed (applied provisionally)) · Date: 2026-10-17 · Decider: owner

## Context
macOS windows are floating, have titlebars with close/minimize/zoom on the left, minimize into the Dock,
and are focused by click while scrolling follows the pointer. Hyprland 0.56.2 is a tiling compositor
with no server-side titlebars (it answers SERVER_SIDE to xdg-decoration but draws nothing) and no
minimized state (master-prompt §2). D3 puts titlebars and minimize in `grassfield-compositor`.

## Options
1. Floating-first via a catch-all `float = true` window rule; tiling remains available per window.
2. A custom floating algorithm (`HyprlandAPI::addFloatingAlgo`) in the plugin. More control, more risk; not needed for M1.
3. Keep dwindle tiling with a "floating mode" toggle. Not macOS-like.

## Decision
Option 1 for M1, revisit option 2 when Stages (M5) needs placement control.
- **Placement**: new windows float at the client's preferred size, centered on the focused monitor.
- **Focus**: `input.follow_mouse = 2` (keyboard focus on click, pointer focus follows hover, so scrolling
  works on background windows), `float_switch_override_focus = 0`.
- **Titlebars**: drawn by the plugin for windows using server-side decorations; 28 px; buttons on the left
  in the order close, minimize, zoom; title centered; drag to move; double-click action from Settings
  (default: zoom). GTK/libadwaita CSD windows keep their own header bars; Grassfield sets
  `gtk-decoration-layout=close,minimize,maximize:` in its session so their buttons are on the left (§4). Implemented
  2026-10-25 as the dconf default `org.gnome.desktop.wm.preferences button-layout` of the Grassfield session
  (`packaging/dconf/grassfield.d/20-window-buttons.conf`; ADR-0015 amendment 2026-10-25), locked in that database since
  2026-12-09 (ADR-0015 amendment of that date: Omarchy 4.6 writes `':'`, no buttons, to the user's database).
- **Close** = close the window (`window.close`). Apps keep their own quit semantics.
- **Zoom** (green button) = toggle Hyprland `fullscreen` mode `maximized` (fills the work area, menu bar and
  Dock stay). Option+click → true full screen. This follows the current macOS default (green button =
  full screen) only partially: true full-screen Spaces are deferred, documented as a known limitation.
- **Minimize**: plugin hidden state + genie-like scale animation toward the Dock icon rectangle sent by the
  shell (M2). Fallback without plugin: move to a special workspace `special:minimized`, restore from Dock.
- **Keyboard**: SUPER plays Command for desktop actions (`SUPER+Q/W` close, `SUPER+SPACE` Search,
  `CTRL+UP` Overview, `CTRL+LEFT/RIGHT` Spaces). App shortcuts stay on Ctrl (no global Cmd→Ctrl remap in 1.0).
- **Rounding**: fixed 12 px radius, `rounding_power = 2.6` (continuous-corner approximation), hairline border.

## Evidence
`config/hypr/grassfield/{windows,input,bindings,looknfeel}.lua` pass `Hyprland --verify-config` (2026-10-17).

## Amendment proposed 2026-10-27 (ADR-0036, owner brief: window tiling)
Windows stay floating-first and keep this placement, focus and zoom; Grassfield also arranges them in tiles, layouts and
tile groups placed by the plugin (ADR-0036, Proposed; `docs/specs/tiling.md`). The green-light click stays Zoom (owner
decision T5 of 2026-10-27 in `docs/audits/tiling-2026-10-27/decisions.md`, to revisit with the Full Screen tile, T4).

## Consequences
- Some tiling users lose their habits in the Grassfield session (Omarchy session unchanged).
- Cmd-style app shortcuts (Cmd+C) are not remapped; known limitation, possible post-1.0 ADR.
- The plugin must not decorate CSD windows twice; it decorates only windows without client decorations.

## Amendment 2026-12-24 (ADR-0098, owner decisions Q-83 and Q-61)
The Keyboard paragraph above is superseded: Super with a letter reaches the application as its Ctrl chord, the Desktops are on
Super+Alt+Left/Right and Super+Ctrl+1 to 9 (Ctrl+Left/Right and Ctrl+1 to 9 only when Settings › Keyboard asks for them),
Super+Q quits the application and Super+W closes the window. `CTRL+UP` stays the Overview.

## Amendment 2026-12-28: no blur behind an app's window (report of a slow computer; delegated)

Hyprland keeps one blurred picture of what lies behind the windows, and uses it again, **for tiled windows only** (0.57.2, `Renderer.cpp`,
`shouldUseNewBlurOptimizations`: not for a floating one). Here every window floats. A window whose buffer has an alpha channel (GTK 4, Firefox,
Chromium with its own frame, Electron: for their corners and their shadow) then had its surroundings blurred again at every frame it changed, over
the change and 270 px round it with the Balanced effects, 805 px with Full. Nothing of it shows: these windows are opaque (`looknfeel.lua`), and
Highland Mist belongs to the shell's surfaces and to menus, whose blur has rules of its own. Two windows of ours show
what is behind them: the print sheet, drawn in Mist, and a memo made translucent (ADR-0051 D-7).

**Decision.** `windows.lua` gives every window `no_blur` (`gf-windows-no-blur`), right after `gf-float-all`, and the portal's panels and the translucent memos
their blur back (`gf-portal-blur`, `gf-memos-blur`). Menus keep `blur.popups`, the shell its layer
rules, the tiling preview its own pass. A person who wants a translucent terminal over a blurred ground writes a `window_rule` with
`no_blur = false` in `~/.config/grassfield/hypr/user.lua`, which is read last (Q-39).

**Measured** in a virtual machine (Hyprland 0.57.2, llvmpipe, one window of 1100 by 650 with an alpha channel, one letter that changes): 9.9 s of the
compositor's processor per letter with the blur, 5.4 s with the rule, 3.8 s with the blur off everywhere. Only the ratio means something: the machine is
emulated. Not measured on a real graphics card. Test: `tests/shell/client_chrome_rules.sh`.

## Amendment 2026-12-31: the drop is the effect (ADR-0126)

A minimize and a restore run as a drop (Q-191, R-4.3.1). The fold and the shrink stay as choices, and the fold is what runs where the drop
cannot be drawn. A window that closes goes to its app's icon in the Dock too, when that icon stays; its hidden state, its place and what a
restore gives back do not change.
