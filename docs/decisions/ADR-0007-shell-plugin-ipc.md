# ADR-0007: Shell ↔ plugin IPC (`gfc/1`)
Status: Accepted (owner delegation D-5, 2026-10-23; status before acceptance: Proposed (S2 evidence recorded; applied provisionally)) · Date: 2026-10-17 · Decider: owner

## Context
grassfield-shell (Quickshell) must drive `grassfield-compositor` (minimize with target rectangles,
overview transforms, appmenu registrations, capability detection) and receive its events. Constraints:
§5.4 never poll `hyprctl`, never leave IPC sockets open; the shell must work without the plugin (§5.6).
Quickshell 0.3.1 `Quickshell.Hyprland` exposes `Hyprland.dispatch(request)` (Hyprland request socket) and
`Hyprland.rawEvent(event)` (socket2 event stream it already holds open), and a `usingLua` property.
Hyprland 0.56.2 plugin API offers `addDispatcherV2`, `registerHyprCtlCommand`, `addLuaFunction`,
`addEvent` (Lua `hl.on`), and the socket2 event manager.

## Options
1. **Hyprland's own IPC**: shell → plugin through plugin dispatchers (`grassfield:<verb> <args>`);
   plugin → shell through socket2 events (`grassfield>>{json}`); diagnostics via `hyprctl grassfield`.
   Pros: no new socket, reuses connections Quickshell already manages, works under the nested guard rails.
   Cons: dispatcher arguments are a single string; events are broadcast to every socket2 client (no secrets).
2. Plugin-owned Unix socket with JSON lines. Pros: request/response, private. Cons: a second socket to
   secure and version; blocking risks on the compositor thread; more code.
3. D-Bus service inside the compositor process. Cons: event-loop integration in Hyprland, heavier.

## Decision (proposed)
Option 1 adapted to the Lua config, versioned `gfc/1`:
- **Shell → plugin: Lua functions**, registered by the plugin with `HyprlandAPI::addLuaFunction(handle,
  "grassfield", "<verb>", fn)` and reachable as `hl.plugin.grassfield.<verb>(...)`. The shell's platform layer
  sends them through `Hyprland.dispatch(<Lua function body>)` (Quickshell wraps requests as
  `return hl.dispatch(<request>)` when `usingLua` is true), guarded by
  `local p = hl.plugin and hl.plugin.grassfield; if p and p.<verb> then ... end` so a missing plugin is a no-op.
  Each function returns `hl.dsp.no_op()` so the wrapping dispatch does not error.
- **Plugin → shell: socket2 events** `grassfield>>{json}` (`g_pEventManager->postEvent`), received by
  `Hyprland.rawEvent` in `shell/platform/`.
- **Diagnostics**: `hyprctl grassfield` (read-only JSON: the capabilities event plus a trailing `"version"` member, the plugin's product version; the event itself is unchanged).
- Handshake: the shell calls `hl.plugin.grassfield.hello()` at startup; the plugin answers (and emits at load)
  `{"v":"gfc/1","type":"capabilities","features":[...]}`. No reply within 1500 ms → degraded mode (§5.6).
- Verbs implemented (2026-10-17): `hello()`, `minimize(address, x, y, w, h)`, `restore(address, x, y, w, h)`
  (target rect = the Dock tile in layout coordinates), `config(key, value)` (allowlist: `titlebarDoubleClick` ∈
  zoom|minimize|none), `appmenu(address)` (re-posts that window's registration), `overview(json)` (2026-10-18,
  additive: one JSON string `{"on":bool,"durationMs":int,"curve":[x1,y1,x2,y2]?,"windows":[{"address","x","y","w","h"}…]}`
  in layout coordinates, at most 64 windows and 16 KiB, validated strictly by the plugin; live window transforms for
  Mission Control v2, contract in `docs/specs/overview.md` "Shell contract"), `stages(json)` (2026-10-18, additive, only
  while the flag `config("stagesEnabled", "true")` is on: ops `on` / `off` / `activate` / `move` / `merge`, at most 8 KiB,
  validated strictly; contract in `docs/specs/stages.md`, ADR-0013). `config` allowlist: `titlebarDoubleClick` ∈
  zoom|minimize|none, `stagesEnabled` ∈ true|false (off at every load). Planned: `theme(json)`. Events:
  `capabilities` (features: `decorations`, `minimize`, `config`, `appmenu`, `overview`, `desktop-focus`, `desktop-focus-v2`,
  `stages-available`, `stages`), `stages` `{on, monitors:[{monitor, workspace, active, hidden, overlap, stages:[{id, slot,
  windows:[{address, x?, y?, w?, h?}]}]}], reason?}` (coalesced state), `minimize-request`,
  `minimized`, `restored`, `appmenu` `{address, service, path, pid}` (additive field `pid` = the Wayland client's pid
  from `wl_client_get_credentials`; the menu bridge checks it against `GetConnectionUnixProcessID(service)` to stop one
  app pointing its window at another app's menu; without a registration, the mapped Wayland window's client pid, 0 for
  X11/XWayland windows and clears: the bridge serves such a window a menu its process registered with
  `com.canonical.AppMenu.Registrar`, ADR-0008 amendment 2026-10-25), `overview` `{state: opening|open|closing|closed, windows, reason?}`
  (`reason`: `invalid` / `no-windows` / `no-chrome` for a refused request, which changes nothing; `unavailable` at unload;
  `interrupted` when the overview ended without the shell's request; `fullscreen` when a window went full screen while
  shown and its workspace's windows left the overview, the state otherwise unchanged).
- Feature `desktop-focus` (2026-10-18, additive, no verb): the plugin enforces click-to-focus for the shell's desktop
  surface (namespace `grassfield-desktop-icons`) on pointer presses (ADR-0012 amendment); contract in
  `docs/specs/desktop.md` "Compositor focus policy". Advertised only when its listeners registered.
- Feature `desktop-focus-v2` (2026-10-18, additive, always together with `desktop-focus`): the same policy with the press
  target taken from under the cursor when the pointer focus is stale (a click without motion after a popup closed), late
  desktop grants dropped on any other focus change, and the window grant through Hyprland's focus rules only. The shell
  enables its file-changing desktop keys only with `desktop-focus-v2` (shell main 23caeab).
- Overview chrome rule (2026-10-18, relaxed): `overview` `on:true` needs a mapped `grassfield-overview` surface on every
  target monitor and the keyboard on one of them with Exclusive interactivity (the focused output's); the others may be
  keyboard None (`no-chrome` otherwise). Earlier every chrome had to be Exclusive, which made Hyprland refuse to give the
  keyboard back after the close on two outputs.
- Feature `stages-available` / `stages` (2026-10-18, additive, ADR-0013): `stages-available` when the Stages listeners
  and verb registered (the shell pushes its setting `windows.stages` as the flag, see below); `stages` only while the flag
  is on.
- Withdrawal at unload (2026-10-18, additive): `PLUGIN_EXIT` posts `{"v":"gfc/1","type":"capabilities","features":[]}`
  after removing every hook, so the shell drops each feature and returns to its fallbacks (desktop focus workarounds,
  minimize parking, T0 menus, thumbnails). The shell must treat every capabilities event as the current truth.
- Delivery (2026-10-17, after the global menus review: an unbounded `appmenu` stream overflowed the shell's socket2
  connection and Hyprland dropped it): every plugin → shell event goes through `compositor/src/core/EventThrottle`,
  keyed by window (`minimized`/`restored` share one key, as do an appmenu clear and set), latest value wins, at most
  one post per key per 100 ms with an event-loop timer posting the final state after a burst; global cap 32 events
  burst, then 50/s; `overview` and `stages` have one key each (the latest state wins). Events are coalesced, never required one by one: the shell rebuilds minimize state from
  `movewindowv2` and can ask for a window's registration again with `appmenu(address)`. Client-triggerable log lines
  share one budget, titlebar pointer actions included.
- Feature `window-tiling` and verb `tile(address, place)` (2026-10-22, additive, docs/specs/compositor.md FR47-FR50):
  `place` ∈ left|right|top|bottom|top-left|top-right|bottom-left|bottom-right|fill|center|previous (fixed list, the
  address compared with the live windows); the window is placed in the free area of the output under its middle.
  `config` allowlist gains `tilingEdges`, `tilingMenuBar`, `tilingMargins` ∈ true|false (all true at load). The feature
  is advertised only when the `tile` and `config` verbs registered. (Other verbs added since 2026-10-18 and not listed
  above: `cursor_refresh()`, `overview_focus(json)`, `config("minimizeEffect", …)`; see their specs.)
- Feature `appearance` (2026-10-23, additive, audit UX-06, docs/specs/compositor.md FR53): `config` allowlist gains
  `appearance` ∈ dark|light (dark at load); the compositor-drawn titlebars and the tiling preview follow it. Advertised
  with `config`; the shell sends the key only when it sees the feature.
- Stages from Settings (2026-10-23, additive, owner decision D-4, audit ARCH-05): the shell's verb allowlist gains
  `stages`; the shell persists the setting `windows.stages` (off by default) and pushes `config("stagesEnabled", …)` when
  that setting changes and when `stages-available` appears (every plugin load starts with the flag off), not after every
  capabilities event (the plugin re-posts its capabilities when the flag changes; a push then would undo a flag set by
  another caller). `Compositor.stages(request)` sends one operation while `stages` is advertised. Until the shell's strip
  exists nothing sends `op:on`, so the flag alone changes nothing on screen (docs/specs/stages.md "Shell contract" item 1).
- Window tiling, step 1 (2026-10-27, additive, ADR-0036, docs/specs/tiling.md TL1-TL15): `tile` places gain
  left-third|middle-third|right-third|left-two-thirds|right-two-thirds; verb `arrange(json)`
  `{"layout":"<catalogue id>","windows":["0x…",…],"fill":bool?,"zone":int?,"output":"<name>"?}` (at most 4 KiB, 4
  distinct windows, at most the layout's zone count; `zone` 0-based with exactly one window and `fill` false or absent; ids of the
  token catalogue `tiling.layout*`), windows[i] takes zone i and, with `fill` (default true), the next tileable windows in
  stacking order on that output and Desktop (and active stage) fill the rest; the windows placed form a tile group.
  Event `tiling`, a change notice `{"v":"gfc/1","type":"tiling","gen":N}` plus `reason` (at most 79 bytes: a 20-digit
  `gen` and `unavailable`); the state is the reply of `hyprctl grassfield-tiling` (per output: work area, class, grid
  step, tiled windows with state, place or layout and zone, group, box). The reply moves no window (it only drops the
  records of closed windows and of windows moved by other means). Feature `tiling-arrange`, advertised with `window-tiling` only when the verb, the command
  and the tiling listeners registered. `config("titlebarDoubleClick", "fill")` joins the allowlist (the shell sends it in
  step 5). A refused `arrange` posts the notice with `reason:"invalid"` and changes nothing; `tile` and `arrange` are
  refused while the session is locked (`reason:"locked"`, TL34).
- Window tiling, step 2 (2026-10-27, additive, ADR-0036, docs/specs/tiling.md TL16-TL20): no new event, verb or feature.
  The `config` allowlist gains `tilingOptionDrag` ∈ true|false (true at load: with Alt held a drag tiles into the nearest
  half, quarter or fill, TL18). Each window of the `hyprctl grassfield-tiling` reply gains `sides`: the sides a double-click
  on its resize border extended ("top", "bottom", "left", "right" joined by "-" in that order, e.g. "top-left"; "" for a
  place or a layout zone, TL20). Drags by Hyprland's own move (an app's toolbar, Super+drag) post the same notices as the
  plugin's titlebar drag (`moved` when a tiled window leaves its tile, `placed` at a release that tiles).
- Window tiling, step 3 (2026-10-28, additive, ADR-0036, docs/specs/tiling.md TL22-TL26): event `tile-hover`
  `{"v":"gfc/1","type":"tile-hover","address":"<hex>","state":"enter|leave|open"}`; `enter` (the pointer rested
  `tiling.hoverDelay` on a window's zoom light, no button held) and `open` (verb `tile_popover`) add the light's rect
  `x y w h` (global layout coordinates, one decimal) and `tileable` (the window can be tiled now: the popover greys its
  tiles otherwise); `leave` follows an `enter` when the pointer leaves the light or a button is pressed. One zoom light at
  a time (throttle channel `TileHover`, the latest state wins). Verb `tile_popover(address)` posts `open` for that window
  (the zoom light of its titlebar, or of a Grassfield app's own chrome, else the top-left corner of its frame). Verb
  `move_to(address, output)` moves a window onto another output: a tiled one into the same place, layout zone or extended
  sides there, any other to the same relative place with its size (capped at that output's work area); it takes that
  output's Desktop. A refused `move_to` posts the `tiling` notice with `reason:"invalid"` (unknown or same output, a window
  that cannot move) or `reason:"locked"`; a move posts `placed` (tiled) or `forgotten` (a record ended). Feature
  `tile-hover`, advertised with `window-tiling` only when both verbs registered.
- Window tiling, step 4a (2026-10-28, additive, ADR-0036, docs/specs/tiling.md TL27-TL28): `arrange` takes `"with":"0x<hex>"`
  together with `"zone"` and one window: a pick of the suggestions. `with` must be tiled in that layout on the output's
  current Desktop and the zone must not be held by it or by a member of its group in that layout; the window joins its
  group (a new one when it had none). A window minimized by the plugin from that output may be picked: it is restored
  without the Dock animation, then placed. The `hyprctl grassfield-tiling` reply gains `suggestion`, `null` or
  `{"gen":N,"address":"<hex>","layout":"<id>","output":"<name>","zones":[{"zone":i,"x":…,"y":…,"w":…,"h":…}],
  "windows":["<hex>",…]}`: after an `arrange` that left zones of its layout empty, the empty zones in zone order with
  their frames in the work area, and the windows that can fill them (the tileable windows of that output's Desktop in the
  active stage, top first, then the windows minimized from that output, the latest first; at most 12; never one already
  in that layout). It is published while the tile records are still those of `gen` (the generation of the `placed`
  notice that announced it): any later change ends it. Feature `tiling-layouts`, advertised together with
  `tiling-arrange`.
- Window tiling, step 4b (2026-10-28, additive, ADR-0036, docs/specs/tiling.md TL29): verb `group_front(address)`: the
  members of the window's tile group on screen on its Desktop (Tiled or being resized; not minimized, full screen, zoomed
  or hidden) come forward in their stacking order, above every other window, then the window itself when it is on screen,
  whatever its state (zoomed or full screen included; integrator review of cd74af2); the shell sends it after it
  activates or restores the window (a window brought forward from the Dock, its menu, the menu bar's Window menu, the app
  switcher or the Overview), only for a window in a group, so the window ends in front whichever of the two reaches the
  compositor first (a window on a special workspace is not raised: its restore raises it). It
  changes no tile record and posts no notice; a window without a group changes nothing. Refused while the session is
  locked (`tiling` notice `reason:"locked"`) and for an unknown window (`reason:"invalid"`). The groups themselves are the
  `group` of each window in the `hyprctl grassfield-tiling` reply (step 1). Feature `tiling-groups`, advertised with
  `tiling-arrange` when the verb registered.
- Window tiling, step 4c (2026-10-28, additive, ADR-0036, docs/specs/tiling.md TL30): feature `tiling-shared-edge`,
  advertised with `tiling-arrange`: the plugin's own drag of a shared edge's handle between windows of a tile group. No
  verb and no event are added: the drag is the plugin's from the press to the release (both cancelled on the bus, as the
  revealed titlebar's, ADR-0015 P6), the windows along the edge are `Resizing` meanwhile, and its end posts the `tiling`
  notice `reason:"resized"` once. Nothing of it while the session is locked.
- Window tiling, step 5 (2026-10-29, additive, ADR-0036 D36-D38, docs/specs/tiling.md TL32): no new event, verb or
  feature. The `config` allowlist gains `tilingLayouts` ∈ true|false (true at load; false: the hover tracker posts no
  `tile-hover` `enter`, `tile_popover` still posts `open`; the shell sends it with `tile-hover`) and `tilingSuggestions` ∈
  true|false (true at load; false: an `arrange` keeps no suggestion, the pending one is dropped, and the `hyprctl
  grassfield-tiling` reply has `"suggestion":null`; sent with `tiling-layouts`). A plugin built before step 5 rejects both
  keys (a WARN line for each, two per push); the shell's own gates keep the behaviour right (ADR-0036 D39). The shell now sends `tilingOptionDrag` (with `window-tiling`) and
  `titlebarDoubleClick` = `fill` (only with `tiling-arrange`, `zoom` otherwise). "Bring tile groups forward together" adds
  no key: the plugin raises a group only on `group_front`.
- Window tiling, step 6a (2026-10-29, additive, ADR-0036 D40-D47, docs/specs/tiling.md TL33): verbs `split(address, side)`
  and `unsplit(address)`, feature `tiling-split` (advertised with `tiling-arrange` when both registered). `split` (Full
  Screen › Left or Right of Screen, `side` ∈ left|right) makes a Split View Desktop: a new Desktop with the next free id on
  the window's output, shown, the window in that half of the whole output (the menu bar, the Dock and the Stages strip are
  not reserved there; one separator of the tiling margin between the halves), tiled in the `left-right` layout; the
  `hyprctl grassfield-tiling` reply's `suggestion` then offers the other half with the windows of the Desktop it came from
  (always, whatever `tilingSuggestions` says); a pick is an `arrange` with `zone` and `with` as in step 4a and joins the
  window's tile group. No suggestion, or a window left alone once the other left, and it fills the Desktop. `unsplit`
  (a Split View window's Exit Full Screen) sends that window back to the Desktop it came from at its box from before,
  shown; the other fills the Split View Desktop alone; one left empty ends, and goes back to the Desktop it came from when
  it was shown. Refused while the session is locked (`tiling` notice `reason:"locked"`) and for an unknown window, a
  window that cannot be tiled now, one not on the Desktop its output shows or already on a Split View Desktop, a side
  other than left or right, a window of no Split View Desktop (`unsplit`) or while the Stages strip shows on that output
  (`reason:"invalid"`). The reply gains `"splits":[{"workspace":N,"output":"<name>","home":N,"windows":["<hex>",…],
  "waiting":bool}]` (always present, empty without a Split View Desktop): its members (the window it was made for and the
  one picked, whatever their state; another window on that Desktop is none) and whether its one member still waits for
  its second window. The shell lists each right after the Desktop it came from, unnumbered, hides the menu bar and the Dock
  on it, sends `unsplit` for the Exit Full Screen of a member, and `tile(address, "fill")` for a member still waiting once
  its picker is no longer pending (dismissed, refused, timed out). `tile` (except that Fill of a lone member) and
  `arrange` refuse a member (`reason:"invalid"`), and `tile(…, "previous")` does nothing for one: its Desktop places it
  (integrator review of c7a6b6e). The `tile-hover` event's `enter` and `open` add `splittable` (the window can be tiled
  now and fits either half of its output's Split View Desktop, its minimum size with its titlebar band: the popover greys
  Left and Right of Screen otherwise); `split`, and a pick into the other half of a Split View Desktop, refuse a window
  that does not fit its half (`reason:"invalid"`), and the suggestion of that half offers only windows that fit
  (integrator nested pass of 1ee992e, MAJOR C; ADR-0036 D57). The reply gains `"unfit":["<hex>",…]` (always present): the
  windows that can be tiled now and do not fit half of their output; the shell reads it again when the Window menu opens
  and greys its Full Screen Tile for those (integrator PASS on 8316ed2, for later).
- Window tiling, step 6c (2026-10-30, additive, ADR-0036 D64-D68, docs/specs/tiling.md TL33): event
  `{"type":"titlebar-reveal","output":"<name>","revealed":bool}`: the titlebar the plugin draws over a full-screen window
  (ADR-0015 P6) was revealed at the top edge of that output, or went away (the pointer left it, the window left full
  screen or closed, the plugin unloads); posted on each change of the set of outputs with a revealed titlebar, coalesced
  per output (the latest wins). The shell's menu bar on that output then stays in view while it is revealed and leaves with
  it (macOS: the menu bar and the toolbar come and go together). No feature and no verb: an older plugin never sends it
  and the menu bar keeps its own auto-hide; the shell forgets every output when the plugin goes away. Nothing is
  revealed while the session is locked (`revealable()`), so no `true` is posted then. No new verb or reply field:
  the Split View, the green light under an open popover (the shell runs `unsplit` or its own full-screen and Zoom
  requests) and the gathering of windows left off every output after an unplug (the plugin's own move) use what exists.
- Window tiling, D57's model for every place and arrangement (2026-10-30, additive, ADR-0036 D69; capture defect: Quarters
  at 1440 x 900 with a window 420 px tall at least came out with shifted rows). The `tile-hover` event's `enter` and `open`
  add `"unfitZones":["x,y,w,h",…]` (always present, `[]` when the window fits everything): the zones of the places and of
  the layout catalogue, by their twelfths as the shell's glyph tokens hold them, that the window's minimum (titlebar band
  included) does not fit on its output's Desktop; at most every offered zone, under the 1024-byte cut. The reply gains
  `"unfitZones":[{"address":"<hex>","zones":["x,y,w,h",…]},…]` (always present): the same for each window that can be tiled
  now and does not fit some zone (the Window menu reads it again when it opens, as `unfit`). `tile` refuses a place whose
  zone (or TL7 frame beside a neighbour) the window does not fit, and `arrange` a given window that does not fit its zone
  (`reason:"invalid"`, nothing moves); the fill of an arrangement gives each remaining zone the topmost window that fits it,
  and a zone no window fits stays empty; the suggestion offers only windows that fit its zone; a drag shows no preview over a
  place the window does not fit. Fill and Center are always offered. The shell greys the places, arrangements and Layouts
  zones whose zone is listed (the item's zone: a place's, an arrangement's first, a Layouts zone itself).
  The review of D69 (MINOR 1): a half beside a tiled neighbour is placed on the rest of the area beside it (TL7), narrower
  than its zone, so the places are listed apart: the event's `enter` and `open` add `"unfitPlaces":["<place>",…]` (always
  present; the core place names, never fill or center) and each reply object gains `"places":[…]`, each place checked on the
  frame `tile` applies. The shell greys a place by `unfitPlaces` and an arrangement or a Layouts zone by `unfitZones`.
- The window that opened another one, and X11 menus (2026-12-25, additive; audit of 2026-12-25). The `grassfield-tiling` reply gains
  `"parents":[{"address":"<hex>","parent":"<hex>","modal":bool},…]` (always present): every mapped window that another mapped
  window opened (`xdg_toplevel.set_parent`, xdg-foreign, X11's transient-for), and whether its opener waits for it (xdg-dialog-v1,
  X11's modal state). Hyprland tells neither over its own IPC. The shell reads it when a window opens and counts a panel or a dialog
  as its opener's application (docs/specs/dock.md, docs/specs/menubar.md); without the key (an older plugin) each window counts for
  itself, as before. The `appmenu` event of an X11 window without a `set_address` registration carries its process (XRes: the
  kernel's) and `"x11":N`, its X11 window id, which an X11 application registers its menu with (docs/specs/menu-bridge.md, MB17);
  the key is absent for a Wayland window.
- The Full Screen and Zoom keys (2026-10-30, additive, ADR-0040 step 1b's review): verb `window_size(mode)`, mode
  `"fullscreen"` or `"maximized"` (strict). It returns Hyprland's own `hl.dsp.window.fullscreen({ mode = mode })`, or
  `hl.dsp.no_op()` when the focused window is of fixed size (minimum = maximum, the reply's `fixed`) and not in that mode:
  the Window menu greys Zoom and Enter Full Screen for such a window, and Unzoom and Exit Full Screen still act.
  `config/hypr/grassfield/bindings.lua` calls it at each press of Super+Ctrl+F and Super+Alt+F and dispatches the result;
  without the verb (no plugin, an older one), when it fails or returns nothing, Hyprland's dispatcher as before (C2). Not a
  shell verb (the shell does not call it); no feature: the binding tests the verb itself.
- The configuration's own calls (2026-11-19, additive, audit round 2 CIO-03, CIO-08, CIO-10, CIO-17). None is a shell verb;
  each is a plain Lua function the session's config calls under `pcall`, and the config works as before without it (the
  first parse of a login, a session without the plugin):
  - `keyboard_holder()` → `"window:<class>"` (the class, at most 128 bytes) | `"layer:<namespace>"` | `"none"`: who holds the keyboard;
    `forwarding.lua` decides a forwarded chord on it (a terminal or Files behind Search no longer decides for Search).
  - `file_identity(path)` → string|nil: lstat identity (`d:dev:ino:mode:uid` for a directory, `f|l|o:dev:ino:mode:uid:size:
    mtime_ns:ctime_ns` otherwise); `read_file(path, max)` → string|nil (a regular file only: O_NOFOLLOW, O_NONBLOCK, at most
    64 KiB); `list_files(dir, suffix)` → {names} (plain regular files, sorted bytewise, at most 256). The config's forks on
    Hyprland's main thread (`[ -f ] && timeout head`, `find | sort`, the loader's `--vetted` once per build and instance)
    go through them (core/FileProbe.*). Read only; an absolute path without NUL; nothing blocks.
  - `settle(address)`: a floating mapped window takes its goal box now (its layout target's warpPositionSize);
    `placement.lua` calls it after resizing or moving a window in its `window.open` hook, so the window does not grow or
    slide over its opening. Untrusted: the address is compared with the live windows.
- Window tiling, step 6d (2026-10-31, additive, ADR-0036 D70-D72, docs/specs/tiling.md TL33): `unsplit(address[, how])`
  takes an optional second argument, `how` ∈ desktop|fullscreen|replace (no argument, or `desktop`: Exit Full Screen as
  before, the popover's Move Window to Desktop). `fullscreen` (Make Window Full Screen) sends the window back to its home
  Desktop as before and puts it in full screen there. `replace` (Replace Tiled Window) moves it to its home Desktop without
  showing it: the Split View Desktop stays shown, its other member keeps its half and waits again, and the `hyprctl
  grassfield-tiling` reply's `suggestion` offers that half with the windows of the home Desktop but the one replaced (none:
  the other fills alone, D43); refused (`reason:"invalid"`) for a Split View with one member. Any other `how`:
  `reason:"invalid"`; refused while locked (`reason:"locked"`) as every `unsplit`. A plugin before 6d takes one argument and
  ignores a second, so a 6d plugin advertises feature `tiling-split-rows`, always right after `tiling-split`, and the shell
  offers the rows (and sends the argument) only with it.
- Window tiling, step 6e (2026-11-01, additive, ADR-0036 D73-D76, docs/specs/tiling.md TL33): a Split View member's
  titlebar is away and no band is kept above it (its half is filled from the output's top edge); the pointer at the top
  edge over its half reveals it as a full-screen window's is (the `titlebar-reveal` event carries it, unchanged), and its
  revealed bar takes the member's drag as well as its lights (the plugin's own input). A plugin before 6e still draws the
  strip above a member, so a 6e plugin advertises feature `tiling-split-titles`, always right after `tiling-split-rows`,
  and the shell's Overview lays a member out without a strip only with it. No new verb, event field or reply field.
- Zoom is Fill (2026-11-02, additive, ADR-0036 D78, docs/specs/tiling.md TL35): `tile(address, place)` also takes `place`
  = `zoom`, Grassfield's zoom toggle (the window fills its work area as a tile with the margins; a filled window goes back
  to its box from before; a window in Hyprland's maximized mode leaves it into Fill, unless it is client chrome, whose own
  maximize is only taken out). The plugin's zoom light, its titlebar double-click and `window_size("maximized")` do the
  same, with no new argument. A plugin before D78 rejects the place, so a D78 plugin advertises feature `zoom-fill`,
  always right after `window-tiling`, and the shell's Window > Zoom (and the green light clicked under its popover, D64)
  sends `zoom` only with it, Hyprland's maximized dispatcher otherwise. No new verb, event field or reply field.
- Toplevel drag (2026-11-08, additive, ADR-0036 amendment 2026-11-08, docs/specs/compositor.md FR58, URR-030): the plugin
  serves the Wayland global `xdg_toplevel_drag_manager_v1` and advertises feature `toplevel-drag` while it is up, last in
  the list. Informational: the shell needs nothing and sends nothing for it. No new verb, event field or reply field.
- The shell only calls verbs listed in `shell/platform/Minimized.js` `isPluginVerb`.
- All arguments are validated by the plugin (untrusted). Payloads never carry window contents.
- Unknown `v` major → the shell treats the plugin as absent.

## Contract table (`gfc/1`, machine-checked)

The block below is the contract of record for event types, their fields, closed value sets, features and verbs; the
prose above gives the reasons. `tests/ci/gfc_parity.py` (`just check-contracts`) fails when it differs from
`compositor/src` (the JSON builders and `core/Protocol.hpp`) or when the shell reads something the plugin never sends.
Every event also carries `v` and `type`. Nested fields are flattened. `version` is only in the `hyprctl grassfield` reply;
`error` is that reply's failure form. `stages` lists the fields of the event (a change notice: `gen`, `on`, `reason`) and
of the `hyprctl grassfield-stages` reply (the state: the same plus `monitors` and below); `frames` and `frames-recording`
are the replies of `hyprctl grassfield-frames` / `grassfield-frames-start`, and `presented` the reply of
`hyprctl grassfield-presented` (its `monitors` is keyed by monitor name), never events. Change the block in the same commit
as the code.

```gfc1
event capabilities: features version
event minimize-request: address
event minimized: address
event restored: address
event appmenu: address service path pid x11
event keyboard-focus: address
event overview: state windows reason
event overview-focus: outcome target id address workspace reason
event stages: gen on reason
event tiling: gen reason
event tile-hover: address state x y w h tileable splittable unfitZones unfitPlaces
event titlebar-reveal: output revealed
event titlebar-menu: address x y
event layout-strip: state address output layout zone unfitZones
event kept: windows
event monitor-reapplied: monitor dpms
event keys-held: latched locked
event pointer-click: x y
event pointer-shake: x y
event frames: clock marks monitors name presented refreshHz renders t total unit what loop beats stalls work
event frames-recording: ms recording
event presented: monitors
event error:
reply grassfield-stages: gen on reason monitors monitor workspace active hidden overlap front address app stages id slot windows x y w h
reply grassfield-tiling: gen outputs name area x y w h class grid windows address state place layout zone joined band sides group splits workspace home waiting unfit fixed unfitZones places parents parent modal suggestion output zones
enum overview.state: opening open closing closed
enum overview.reason: invalid no-windows no-chrome unavailable interrupted fullscreen
enum overview-focus.outcome: pending focused fallback timeout refused superseded unavailable invalid
enum overview-focus.target: window workspace remembered none press
enum overview-focus.reason: gone hidden minimized not-shown no-workspace none no-window locked exclusive-layer press user-focus unloading invalid refused-by-hyprland
enum stages.reason: invalid disabled no-strip unknown unavailable interrupted
enum tiling.reason: placed moved resized suspended restored forgotten relaid invalid unfit locked unavailable
enum tile-hover.state: enter leave open
enum layout-strip.state: open closed
feature decorations minimize config appmenu overview desktop-focus desktop-focus-v2 stages-available stages
feature cursor-refresh overview-focus minimize-effect drop window-tiling layer-pointer appearance client-chrome frame-times
feature keyboard-focus tiling-arrange tiling-layouts tile-hover tiling-groups tiling-shared-edge tiling-split tiling-split-rows
feature tiling-split-titles zoom-fill toplevel-drag monitor-reapply monitor-presented capsule tiling-custom-layouts tiling-drag-layouts
feature keep-on-top pointer-clicks pointer-shake sprout tiling-follow tiling-join
verb hello minimize restore config appmenu overview stages cursor_refresh overview_focus tile arrange layouts active_layouts layout_strip tile_popover move_to group_front split unsplit keep window_size keyboard_holder file_identity read_file list_files settle monitors_reapply typing capture_pointer sprout tiles_follow homes group_move group_form group_join

```

## Evidence
Spike S2 (2026-10-17, nested Hyprland 0.56.2, Quickshell 0.3.1):
- `Hyprland.dispatch("grassfield:hello")` with an `addDispatcherV2` dispatcher FAILS under the Lua config:
  Quickshell sends `return hl.dispatch(grassfield:hello)` → Lua error "function arguments expected".
- `hl.plugin.grassfield.hello()` registered with `addLuaFunction` WORKS; Quickshell received
  `rawEvent grassfield>>{"v":"gfc/1","type":"capabilities","features":["decorations"]}`.
- `hyprctl grassfield` returns the capabilities JSON plus a trailing `"version"` member (the event is unchanged).

## Amendment 2026-10-24: events stay under Hyprland's 1024-byte socket2 limit; the Stages state is a request
Found in the integrator's nested run on main 8b0db19: 22 `stages` events cut at exactly 1024 bytes of data (17 bytes of
timestamp, `grassfield>>`, then 1024 bytes of JSON), so the test's jq and the shell's strip got broken JSON with about ten
windows under Stages. Hyprland 0.56.2 cuts every socket2 event's data at 1024 bytes: `CEventManager::formatEvent` passes
`min(data.size(), 0x400)` bytes to `std::format("{}>>{}\n")` and turns newlines into spaces (read from the binary). The
request socket has no such limit (a `hyprctl` reply is written whole).
- Every gfc/1 event has a bounded size under that limit (gtest `Protocol.EveryEventStaysUnderHyprlandsSocket2Limit`, at the
  worst case): capabilities (every feature) about 300 bytes; minimize-request, minimized, restored 70; appmenu 609 (service
  and path are validated to at most 255 bytes of characters that need no escaping); overview 103; overview-focus 192
  (reason `refused-by-hyprland`, the longest).
- `stages` grew with every window (about 25 bytes per window, 70 with a tile rect, plus the app name of each monitor's
  front window): the event is now a change notice, `{"v":"gfc/1","type":"stages","gen":N,"on":bool}` plus `reason` (at
  most 90 bytes), and the state, with exactly the former payload plus `gen`, is the reply of `hyprctl grassfield-stages`
  (the state of the latest notice; table line `reply grassfield-stages`). `gen` grows with every notice. The shell
  (StagesLink, the one consumer; it hands each state to Compositor for the menu bar) reads the event as a notice only,
  fetches only while Stages is active, one fetch at a time (notices during a fetch ask one more), applies a state only
  when it is complete and not older than the one shown, retries a failed or timed-out fetch (2 s) three times (200, 400,
  800 ms) and then shows no state (the strip hides rather than show a stale state as current); a notice no successful
  fetch has answered within 3 s also means no state, however many notices keep coming (a fetch under way is waited for,
  up to its 2-s deadline).
- Exception to the first Consequence below (decided by the integrator under owner delegation D-5, review of
  6b3a31f..bbcc769): this is a breaking change of the `stages` event and it stays `gfc/1`, because a session loads a
  plugin only next to the shell of its own Grassfield version (re-review of c3cb01b; the ABI stamp alone did not ensure
  it, it names the Hyprland build only):
  - the packages: `grassfield-compositor` depends on exactly `grassfield-desktop=$pkgver-$pkgrel` (one-way: pacman
    refuses to upgrade the desktop alone while the compositor needs the old version, and upgrading the compositor pulls
    the desktop of its version; the desktop does not depend on the plugin and runs without it, C2).
    `scripts/dev/check-version.sh` fails when the compositor package's final depends lacks that pin;
  - the builds: every stamp has a second line, `source <pkgver-pkgrel>`, the Grassfield version the plugin was built from
    (the PKGBUILD writes it for the packaged build, `grassfield-compositor-rebuild` for the user's). The session loader
    (`config/hypr/grassfield/compositor.lua`) and the rebuild's `--vetted` load a build only when its stamp names the
    running Hyprland's ABI and the installed sources' VERSION (`/usr/src/grassfield-compositor/VERSION`, same package):
    a build in the user's cache made from older sources is stale even for the right Hyprland, `--status` says
    `state=mismatch` / `reason=stale-build`, the shell shows its one degraded notice and, with the opt-in setting,
    rebuilds it (`--session`); otherwise nothing is loaded (C2). Tests: `tests/shell/compositor_rebuild.sh`.
  One mixed pair remains by design: a package upgrade during a session (GF-083, "Log out to finish updating") leaves the
  plugin loaded at login in Hyprland until the next login, so a shell that restarts meanwhile (a crash, a `uwsm`
  restart) is the new version next to the old plugin. Otherwise a mixed pair needs a forced install or a plugin loaded by
  hand. Every mixed pair degrades without broken JSON: a shell from before this amendment finds no monitors in the notice and shows no strip; a
  shell from after it with an older plugin gets `unknown request` from `hyprctl grassfield-stages` and shows no strip.
  `stages-available` is advertised only when `hyprctl grassfield-stages` is registered.

## Consequences
- Breaking payload changes bump `gfc/N` and need a new ADR.
- No event may grow with the number of windows or monitors: a payload that can grow is a `hyprctl` reply announced by a
  small event (amendment 2026-10-24).
- Depends on Quickshell keeping the `usingLua` dispatch wrapping; re-verify on every Quickshell minor update.

## Amendment 2026-11-19: verbs the session's Lua configuration calls (additive)
Five plain Lua functions the configuration calls under `pcall` (`keyboard_holder`, `file_identity`, `read_file`,
`list_files`, `settle`) are in the list of additive changes above and in the `gfc1` verb line (audit round 2,
CIO-03, CIO-08, CIO-10, CIO-17). None is called by the shell.

## Amendment 2026-12-01: monitor reapply (additive)
A verb for the shell's recovery of an output left black (audit 2026-11-30, 2.1-2.3): `hl.plugin.grassfield.monitors_reapply(name)`
applies the monitor's rule again in full and really turns its output on again, as Hyprland does itself at its return from
another VT; `name` nil or `""` is every monitor, an unknown name changes nothing (never every monitor). It returns a boolean
(`true`: a reapply was scheduled), which the shell's guarded dispatch does not read; one `monitor-reapplied` event per monitor
(`monitor`, `dpms`: the output also got a forced DPMS-on commit) follows once Hyprland ran it. Feature `monitor-reapply`,
last in the list, while the verb is registered. Contract and mechanism: docs/specs/compositor.md "Monitor reapply". The
shell calls it only with that feature; without it, it keeps Hyprland's own commands.

## Amendment 2026-12-01: monitor presented (additive)
A read-only reply for the security process's display check (audit 2026-11-30, 2.1): `hyprctl grassfield-presented` answers
`{"v":"gfc/1","type":"presented","monitors":{"<name>":true|false,...}}`, per monitor whether its output presented a frame
since its last DPMS change, mode change, connection or reapply. A reply, not an event: it grows with the number of monitors
(rule above), and the display check asks for it when it judges, about 2 s after a wake. A boolean per monitor and nothing
else, so it is answered while the session is locked, unlike the frame times (`frames`). Feature `monitor-presented`, last in
the list, while the command and its listeners are up; the security process reads the reply itself (a plugin without it, or
no plugin: Hyprland's `unknown request`, read as no answer, and the display check judges Hyprland's monitor list alone, as
before). Contract and mechanism: docs/specs/compositor.md "Monitor presented".

## Amendment 2026-12-02: the capsule (additive)
Lot 2 of ADR-0068 (cahier des charges R-4.1.1 to R-4.1.8): the plugin's titlebar draws the capsule instead of the three lights.
Feature `capsule`, last in the list, while the titlebar is up: it tells the shell the plugin takes two more config keys through
the existing `hl.plugin.grassfield.config(key, value)`, `controlsSide` (`left` | `right`, Settings `windows.controlsSide`) and
`accentColors` (`#rrggbb,#rrggbb,#rrggbb`: the accent, its text colour and the horizon line's colour). No new event, reply or
field. A plugin without it keeps its defaults (left, Vert Grassfield); the shell sends neither key. Contract and mechanism:
docs/specs/compositor.md FR4 to FR4c.

## Amendment 2026-12-25: typing, and a place refused for its size (additive)
- `typing()`: a plain Lua function for the session's configuration (config/hypr/grassfield/attention.lua, under `pcall`), never called by the
  shell: a boolean, whether the person types right now (docs/specs/compositor.md "Activation requests while the person types"). No key is
  kept nor told. Nothing in the feature list: without it the configuration holds nothing back.
- The `tiling` notice has the reason `unfit`: a key, a request or a drag asked for a place the window is larger than, and nothing changed. `gen`
  does not grow. The shell's OSD says it (docs/specs/osd.md O12); an older shell reads a reason it does not know, as a change without one.

## Amendment 2026-12-26: the menu of a titlebar (additive)
Event `{"type":"titlebar-menu","address":"<hex>","x":N,"y":N}`: the other button was pressed on the titlebar of that window, at that place of
the compositor's layout (whole pixels); the shell opens the window's Window menu there (docs/specs/compositor.md FR4d). Coalesced: one
menu at a time, the latest press wins. No feature: an older plugin never sends it and the press does nothing, an older shell ignores it.

## Amendment 2026-12-13: the capture pointer (additive)
A verb for the capture toolbar's window pick (pull request #110: the pick showed the plain arrow, so nothing said that a click takes a picture):
`hl.plugin.grassfield.capture_pointer(on)` shows the camera of Grassfield's cursor theme (`grassfield-camera`) while `on` is
true and a toolbar surface (layer `grassfield-capture`) is mapped, through Hyprland's shape override at its lowest group;
`false`, or the close of a toolbar surface, gives the pointer back. A client cannot ask for it itself: a Wayland pointer shape
comes from a fixed list. No feature, event or reply: the shell sends it guarded, and without the plugin the pick keeps the
crosshair. Contract: docs/specs/compositor.md FR66, docs/specs/capture-suite.md C2b.

## Amendment 2026-12-18: sprout from the Dock tile (additive)
A verb for the sprout of a window launched from its Dock tile (owner decision Q-54, cahier des charges R-7.2; ADR-0078):
`hl.plugin.grassfield.sprout(appIds, x, y, w, h)`, `appIds` up to four plain ids separated by one space (the desktop entry's
id, its StartupWMClass, the last part of a reverse-DNS id), the rectangle the tile in layout coordinates. The first window of
that app that opens within 8 s grows from the tile; nothing is returned and no event follows. Feature `sprout`, last in the
list, while the verb is registered and the plugin's listeners are up. The shell sends it only with that feature and never
under Reduce Motion; without it, a new window fades in at its size. Contract and mechanism: docs/specs/compositor.md "Sprout
from the Dock tile".
## Amendment 2026-12-25: the person's own layouts (additive)
Lot 8a of ADR-0079 (docs/specs/tiling.md TL36). A verb `hl.plugin.grassfield.layouts(json)`, at most 4096 bytes:
`{"layouts":[{"id":"user-<n>","zones":[[x,y,w,h],…]},…]}`, the whole set each time, at most 16 layouts of 1 to 8 zones in 1/120 of
the work area. Untrusted: the plugin checks the syntax, the counts, the ids (`user-1` to `user-9999`, each once), the least
span of a zone (`tiling.minZoneSpan`) and that the zones tile the work area (no overlap, no hole); on the first error it keeps the
set in use and posts the `tiling` notice `reason:"invalid"`. The names the person gave never leave the shell. The same set again
changes nothing: the shell sends it after each `capabilities` event and after each change. The windows tiled in a layout that
changed are placed again (one `tiling` notice, as after a margins change); those of a layout or a zone that is gone stay where
they are and leave their record (`reason:"forgotten"`). `arrange` then takes these ids as those of the catalogue, with up to 8
windows and a `zone` up to 7. A zone off the twelfths is named with one decimal (`"1.5,0,3,12"`), and only the `hyprctl
grassfield-tiling` reply lists the person's zones a window does not fit in its `unfitZones`: the `tile-hover` event keeps to the
catalogue's (it is bounded to 1024 bytes). Feature `tiling-custom-layouts`, last in the list, with `tiling-arrange` when the verb
registered. The set belongs to a load of the plugin: an unload forgets it.

## Amendment 2026-12-25: the layouts during a drag (additive)
Lot 8c of ADR-0079 (docs/specs/tiling.md TL38 to TL40). Feature `tiling-drag-layouts`, after `tiling-custom-layouts` and only with it,
when both verbs below registered.
- Verb `active_layouts(json)`, at most 4096 bytes: `{"outputs":[{"name":"<output>","layout":"<id>"},…]}`, the active layout of the
  desktop each output shows, the whole set each time (at most 16 outputs, each once). The shell resolves it (the desktop's own choice,
  else its display's, else the first of its class); an output or a layout the plugin does not know falls back to the first layout of
  the output's class. Sent after each `capabilities` event and each change.
- Event `layout-strip`: `{"state":"open","address","output","layout","zone","unfitZones"}` once a dragged window has rested near the
  top of an output, then at each zone the pointer comes to on the strip (`layout` "" and `zone` -1: none that takes the window);
  `{"state":"closed"}` when the strip goes. `unfitZones` as in `tile-hover`: the catalogue's only, the event stays under 1024 bytes.
- Verb `layout_strip(json)`, at most 4096 bytes: where the shell drew it,
  `{"output":"<output>","box":[x,y,w,h],"layouts":[{"layout":"<id>","box":[x,y,w,h]},…]}` in layout coordinates, each box the one a
  miniature's zones fill. Until then the strip has no zone. The pointer stays the compositor's for the whole drag: the shell's surface
  takes no input, and the plugin alone decides where the window goes. Untrusted as every payload: finite boxes, each miniature inside the
  strip, each layout once and known; a payload for an output without an open strip is ignored.
- `config` takes `tilingShiftDrag` and `tilingStrip` (`true|false`, true at load).
- The `hyprctl grassfield-tiling` reply gives a window that holds several zones of its layout (TL39) `zones`, their indices, beside
  `zone`, the first of them; a window in one zone has no `zones`.

## Amendment 2026-12-25: Keep on Top (additive)
Lot 10 of ADR-0079 (cahier R-6.14.9; docs/specs/compositor.md "Keep on Top"). Feature `keep-on-top`, last in the list.
- Verb `keep(address, request)`: `on`, `off`, `toggle`, or `state`, which only says the set again (the address is not read). The address
  is compared with the live windows; refused while the session is locked, and past 32 windows.
- Event `kept`: `{"windows":["<address>",…]}`, the whole set, the first kept first, after each request and each kept window that closes. A
  shell that starts, or sees a new `capabilities` event, asks for it with `state`.
- The set belongs to a load of the plugin, and a window to the set until it closes or unmaps.

## Amendment 2026-12-25: the places of the clicks and the shake (additive)
For Show Clicks (ADR-0066 slices D1 and A11, ADR-0079 section 5). Feature `pointer-clicks` while `config` is
registered: the shell may push `config("pointerClicks", "true" | "false")`. While it is `true`, each press of a pointer button posts
`{"v":"gfc/1","type":"pointer-click","x":N,"y":N}`: where the pointer was, in layout coordinates, whole pixels. Nothing else is
said (not the button, the window, a release, a motion, and never a key). Off at load, silent while the session is locked, and at most
8 places at once, then 20 a second: what is over is dropped, so that a virtual pointer's flood leaves the event budget to the
other events. Contract and mechanism: docs/specs/compositor.md FR64.

For Find Pointer (ADR-0079 section 5): feature `pointer-shake`, always together with `pointer-clicks`, last in the list. While the shell
pushed `config("pointerShake", "true")`, a shake of the pointer posts `{"v":"gfc/1","type":"pointer-shake","x":N,"y":N}`, where the
pointer was when the shake was seen, at most once per 1.5 s; no path of the pointer is kept or sent. The ring then follows the pointer by
Hyprland's own `cursorpos`, which is also how the key and Search find it without the plugin. Contract: docs/specs/compositor.md FR65.

## Amendment 2026-12-31: tiles follow the Dock and the menu bar (additive)
ADR-0036 D79 (docs/specs/tiling.md TL42). Feature `tiling-follow`, last in the list, only with `window-tiling` and `tiling-arrange`.
- Verb `tiles_follow()`, without an argument: the person has just changed a setting of the Dock or of the menu bar that can change an
  output's reserved area. For 15 s, and 15 s more after each change, the tiled windows of an output whose area changes follow it. Nothing is returned; the event `tiling`
  (reason `relaid`) follows when a window moved. Sent again, it only awaits longer. It names no window and no size: the plugin reads the area
  itself.
- The shell sends it with the change, never for the values it reads at its start.

## Amendment 2026-12-31: the drop (additive)

ADR-0126, for 1.0.0-rc24. Feature `drop`, right after `minimize-effect` and always with it.
- `config("minimizeEffect", "drop")` is accepted. A shell sends that value only to a plugin with the feature, and `fold` to an older one.
- `config("dropNeck", "true" | "false")`: `false` in Low Power Mode. `config("dropPlain", "true" | "false")`: `true` under Reduce
  Transparency. The next frame takes them.
- Verb `homes(text)`: where each window goes when it closes, the icon of its app in the Dock: `address x y w h`, whole layout coordinates,
  separated by `;`, 200 at most. It replaces the list; an empty text empties it. A malformed entry is left out. The shell names only the
  windows whose icon stays without them, sends it once per change while the effect is `drop`, and again when the plugin announces itself.
  Places and addresses only: no title, no app name. Nothing is returned, and no event follows a window that closed so.

## Amendment 2026-12-31: joined windows (additive)

ADR-0036 D80, for 1.0.0-rc24 (docs/specs/tiling.md TL43, TL44). Feature `tiling-join`, last in the list, only with `window-tiling` and
`tiling-arrange`.
- `config("tilingJoin", "true" | "false")`: whether a drag joins the windows it brings side by side. On by default. Off, the groups already
  made stay.
- Verb `group_move(address)`: the person has pressed the grip of the group of that window. The group follows the pointer until the button is
  released; the event `tiling` says its end, moved or not. Nothing moves when no button is held, or when the window is in no joined group.
- Verb `group_form(address, form)`: `columns`, `main` or `grid`. The group of that window is set out so in the box it takes now.
- Verb `group_join(text)`: the windows of a mise en place joined again, `address x y w h` by window, the boxes of their surfaces in whole
  layout coordinates, separated by `;`; from 2 to 9 windows, each once, 640 bytes at most. One malformed entry and nothing is done. The
  windows are on one desktop.
- Each window of the `grassfield-tiling` reply that is joined has `joined` (true, absent otherwise) and `band`, the height of its titlebar
  above its box. The event `tiling` follows each change, as for the other tiles. The three verbs are refused while the session is locked.
