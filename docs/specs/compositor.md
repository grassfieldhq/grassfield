# grassfield-compositor spec · compositor-engineer · M0 spike S2 → M1 decorations → M2 minimize → S5 appmenu → M3 overview v2 → desktop focus

Status: titlebars, gfc/1 capabilities, minimize/restore with animation (M2), the `config` verb
(double-click setting), the appmenu protocol server (feature 3, step A of global menus; spike S5), the overview
live transforms (feature 4, Mission Control v2: the plugin side; spike and shell contract in `docs/specs/overview.md`;
R13 fixes 2026-10-18) and the desktop focus policy (feature `desktop-focus`, FR30-FR32, ADR-0012 amendment; v2
`desktop-focus-v2`) implemented; Stages prototype behind a feature flag (features `stages-available` / `stages`,
FR33-FR38, ADR-0013, spec `docs/specs/stages.md`; input guards after the R13 review of 46b3e9b; active window, menus
and focus reasons after the R13 counter-review of 17208af; no focus under an Exclusive layer after the R13 counter-review #3 of e9ebc7f); cursor
refresh for the pointer size (feature `cursor-refresh`, FR39-FR40, ADR-0014); the focus after the Overview closes (feature
`overview-focus`, FR41-FR43, owner decision 2026-10-19 batch 5; its deferred-focus core shared with Stages); click focus
for Hyprland's focused window without the keyboard (FR30 (d)) and the keyboard back after an unlock (FR30 (e)), plugin
0.8.2-clickfocus; the funnel minimize effect (internal name Genie), the shrink effect and the Reduce Motion fade (feature `minimize-effect`,
FR44-FR46, Track B3, owner defect #6), plugin 0.9.0-genie; the macOS 26 titlebar (F2a: 32-px bar, 14-px lights,
hover glyphs, grey lights on inactive windows, square bar/content join, FR3-FR4c), plugin 0.10.0-chrome; window tiling
(feature `window-tiling`, FR47-FR50), plugin 0.11.0-tiling; the pointer focus on a shell layer that maps or takes the
keyboard under a resting pointer (feature `layer-pointer`, FR51-FR52), plugin 0.12.0-pointer; the GF-AUDIT-001
remediation (2026-10-23): restore on the window's own display at its frame (FR15, owner decision D-1), a dialog that opens
during the Overview close gets the keys (overview.md "Close focus", GF-038), the chrome follows the appearance (feature
`appearance`, FR53, UX-06), the tiling preview is the blurred material (FR48, D-8), `CLater` cancels on destruction
(ARCH-21), the rebuild for a new Hyprland (ADR-0009 amendment, GF-033). Plugin 0.13.0-audit. The unified toolbar's
plugin work item (ADR-0015 P1-P7, feature `client-chrome`) and the presented-frame times of gate P3 (FR54, feature
`frame-times`): plugin 0.14.0.
Code: `compositor/`. Build and run: `compositor/README.md`.

## macOS reference behavior (from design/reference/, described in words — no Apple images committed)

- Every standard window has a titlebar strip about 32 pt tall that is part of the window: same corner
  radius as the window at the top, square joint with the content, one continuous outline and shadow.
  macOS 26: titlebar-only windows have a corner radius of about 13 pt, toolbar windows about 26 pt
  (docs/testing/f1-reference-gaps.md, "Window chrome"); macOS 27, the target: one corner for every window, 16.5–16.7 pt
  circle-equivalent at 45° (ADR-0024 C-1).
- Three circular buttons on the left, 14 pt diameter, evenly spaced (9 pt gaps, 23 pt pitch), the first centre
  about 15.6 pt from the window's left and top edges, vertically centered: close, minimize, zoom. Glyphs appear on
  hover; inactive windows show grey buttons.
- The window title is centered on the full titlebar width in semibold system text, never overlapping the
  buttons, truncated with an ellipsis when too long.
- Dragging the titlebar moves the window; double-clicking it performs the user's chosen action (default: Fill, which
  is also what Zoom does since ADR-0036 D78).
- Buttons act on mouse-up over the same button (press, move away, release = cancel).
- Minimize: the window goes into its own tile in the Dock, right of the separator. System Settings > Desktop & Dock
  > "Minimize windows using": "Genie Effect" (the default: the window's bottom is pulled into the tile through a
  curved funnel, its sides pinch toward the tile's width, then the whole window slides down into it, about half a
  second) or "Scale Effect" (the window shrinks uniformly while it moves, accelerating, about a third of a second).
  Clicking the tile plays the effect backwards and makes the window key again. Shift held plays it in slow motion.
  With Reduce Motion the window fades instead of moving. (Grassfield names its own options "Funnel" and "Shrink", FR45.)

## Purpose and non-goals

Purpose (S2): prove that a Hyprland 0.56.2 plugin built against the installed headers can draw and drive
macOS-like titlebars on floating windows, and that the shell can discover the plugin's capabilities over
IPC under Hyprland's Lua config (input for ADR-0007). M2: real minimize with an animation toward the Dock
tile rectangle the shell sends (ADR-0002), and the user's double-click setting.

Window tiling (FR47-FR50 here) grows into layouts, arrangements, tile groups and the green-light popover:
`docs/specs/tiling.md`, ADR-0036 (Proposed, owner brief 2026-10-27, which takes tiled windows out of the non-goals).

Non-goals: the pressed-button state, appearance switching, CSD negotiation; for the overview: the
layout, labels, Desktops bar and input (the shell), transforming popups; for appmenu: reading or
rendering DBusMenu menus (that is `grassfield-menu-bridge` and the shell, step B, ADR-0008), the
`com.canonical.AppMenu.Registrar` service, X11 (XWayland) menus.

## Functional requirements (numbered, testable)

- **FR1** The plugin refuses to hook anything when `__hyprland_api_get_hash()` differs from
  `__hyprland_api_get_client_hash()`, logs the mismatch and shows one notification. The plugin's own notices (this one
  and the failed start) are in the session's language (GF-067; macOS shows system notices in the user's language): a
  compiled table, `core/Notices.hpp`, French or English by gettext's rule: `LANGUAGE`'s first entry unless the locale is
  C or POSIX, then `LC_ALL`, `LC_MESSAGES`, `LANG` (the first set and not empty). The shell can differ: it takes Qt's
  system locale, which still follows `LANGUAGE` under `LANG=C.UTF-8`, where gettext ignores it, so
  `LANGUAGE=fr LANG=C.UTF-8` gives a French shell and English plugin notices (gettext's rule, kept on purpose);
  `tests/NoticesTest.cpp` fails when a notice is missing from the table's list or has no French text. They are Hyprland notifications, shown
  before any gfc/1 channel exists, so gfc/1 is unchanged.
- **FR2** Every mapped window, floating or arranged by Hyprland's own layout (Super+Ctrl+G; audit of 2026-12-25, A3-10: such a
  window had no close, minimize or zoom left), not full screen, `decorate` rule not false, not X11
  override-redirect, gets a titlebar decoration 32 px (logical) tall above its content; a
  full-screen window gets none (zero extents). A full-screen window's titlebar is revealed by the pointer at the top
  edge of its monitor (P6 below, macOS): it is the pointer's way out of full screen.
- **FR3** The titlebar background is the window's own colour (`titlebar.background*`, the window tokens, ADR-0039 Q8) down to
  its last row: no line is drawn at its foot (docs/design-system.md section 12.1: "same capsule, no line"; the one-point hairline
  of ADR-0039 step 21 is retired), so the bar and a content of the same colour read as one surface. It uses the window's corner radius and rounding power on its top corners,
  is square at the bottom, and the bar and the content join square (macOS: one shape, no curve where they meet);
  the window border and shadow wrap titlebar + content. Hyprland 0.56.2 rounds the surface's four corners with one
  radius, so under the surface the plugin fills the two cut top corners with the bar colour, then draws the content's
  own texture there, unrounded, clipped to the two corner squares. That texture is drawn only where it maps 1:1 onto
  the surface box (no buffer transform, no viewport crop, the squares inside the texture), and not for a window hidden
  from captures while its display is captured (FR59); otherwise the bar colour stays. A window in the overview or
  Stages keeps its whole bar and these corners: its pass is drawn at its place, then transformed (HV3). A window whose
  input is blocked gets them too (before GF-RQ-300 a transformed or input-blocked window kept the bar colour there):
  blocking input changes nothing in how the texture maps. Known limits (R13 of F2a, 2026-10-22): XWayland windows keep a thin 1-px
  arc at the join (radius 12 and 26, scale 1 and 2; the patch is drawn, the anti-aliased edge of the rounded surface
  still blends with what is behind it, cause not proven); a translucent window (foot at alpha 0.5) shows lighter
  corner squares and the curve (before F2a: dark squares).
  Radius since ADR-0024 lot 2 (C-1), kept by the cahier des charges R-4.5.1 (owner decision Q-11): one radius for every
  window, 17 at rounding_power 2.6 since the note of 2026-11-04 (20 before; global `decoration.rounding` and the rules
  `gf-third-party-rounding` and `gf-client-chrome-info-rounding`), replacing 26 for `org.grassfield.*` and 12 otherwise.
  Hyprland 0.56.2 draws `CWindow::rounding()` = rounding x rounding_power / 2 (22.1 pt) times the scale, cut to whole
  device pixels (27 px at 1.25), at the power 2.6: measured 16.7 pt circle-equivalent at 45° on GF-REF at 1.25 (token
  `radius.sheet`). The bar's top corners, the tiling preview and the rim (FR57) take that same int (core
  `windowCornerPx`): the bar rounded 32.5 px up to 33 before, a corner a device pixel rounder than the window's edge.
  The window shadow (lot 4 of ADR-0068; R-4.5.2, R-4.1.8; `docs/design-system.md` section 7, tokens `window.shadow*`) is
  the active window's 0 24 60 at 28 %: `decoration.shadow` range 36, offset 0 24 (`window.shadowActiveOffsetY`), black at
  alpha 71/255 (`window.shadowActiveOpacity`), render_power 2 (without the plugin, Hyprland's falloff `(1 - d / range)^power`
  then holds as much shadow outside the window as a Gaussian of sigma = blur / 2 at that opacity, `window.shadowActiveBlur`
  60: range / (power + 1) against blur / (2 sqrt(2 pi)) = 0.1995 blur); an inactive window gets the reduced one,
  `color_inactive` at 41/255 (`window.shadowInactiveOpacity`). Before lot 4 it was a fit to measured captures (range 68,
  render_power 4, black 0.25, offset 0 16). Hyprland 0.56.2 and 0.57.2 hold one range and one offset for every window
  (their only shadow window rule is `no_shadow`), so with the plugin loaded the plugin draws the window shadow (ADR-0076;
  UI audit of 2026-12-12, O2): a decoration on Hyprland's BOTTOM layer (`CGrassfieldShadow`, one per window next to its
  titlebar and rim) draws the renderer's own `drawShadow` at the key window's elevation, blur `window.shadowActiveBlur` 60
  and drop `window.shadowActiveOffsetY` 24, or at the reduced one of a window that is not key, `window.shadowInactiveBlur` 28
  and `window.shadowInactiveOffsetY` 10. The edge is soft (audit of 2026-12-24, D3): Hyprland's falloff is whole inside the
  box and starts at its edge, which with the drop drew a flat 24 px band under every window; the plugin insets the box by
  16/60 of the blur, runs the falloff over 84/60 of it and draws it at 75 % of the opacity, which at render_power 2 follows the
  section's Gaussian within 5 % of that opacity, still in one draw. The box is laid out as Hyprland's drop shadow's (the frame
  with the titlebar grown by the falloff's reach, moved by the drop, scaled and rounded as `CBox::round`), and the room it declares
  to Hyprland, which is what is drawn again when the window moves, counts the titlebar above the surface: without it, a thread of shadow
  stayed above a window that had moved, the corner Hyprland's (rounding plus border, its diagonal taken
  back under a power of 2), the opacity and colour Hyprland's `color` and `color_inactive` as the shell pushes them. A change
  of key window is a crossfade of `motion.reducedMax` (100 ms), its own Reduce Motion form. Hyprland's own drop shadow is
  turned off on each window with `no_shadow` at the set-prop priority, which no rule re-evaluation resets; a window's own
  `no_shadow` rule (window or workspace rule) is still read and wins, and so do `decorate = false`, an X11 window that wants
  no border, full screen and `decoration.shadow.enabled = false`. The unload gives every window back to Hyprland's shadow
  (gate C2); without the plugin the inactive shadow keeps the active size, as before. Core `gf::shadow` (`WindowShadowTest`:
  elevations, layout, whole device pixels at 1, 1.25, 1.5 and 2, corner, crossfade, extents, rules); the Hyprland side
  (`compositor/src/WindowShadow.cpp`, `HyprCompat.hpp` `drawShadow`, `CCustomPassElement`, `setPluginNoShadow`) not
  compiled nor seen on a screen in the change that brings it (nested: `tests/compositor/edge_measure.py`, gate P3). A
  `hyprctl setprop no_shadow` uses the same priority: while the plugin is loaded such a value is the plugin's. Known limits:
  the offset box draws an even band of the full
  alpha for the drop (24 pt, 10 pt under a window that is not key) under the window where section 7's Gaussian fades; and the config holds the light appearance's
  opacities, the shell pushing the pair of the appearance shown (`window.shadowActiveOpacityDark` 0.5,
  `window.shadowInactiveOpacityDark` 0.35 in the dark one; `shell/platform/Compositor.qml` `pushShadow`,
  `Minimized.shadowCall`: at start, on a change of appearance with the window edge, and after a config reload; UI audit of
  2026-12-12, O1). `tst_windowshadow` holds the config to the tokens; nested,
  `tests/compositor/window_edge.sh` checks the render against Hyprland's model at those values (within 0.03) and logs
  the difference to section 7's box shadow. The look of the new shadow on a screen is not verified (no nested session in
  lot 4's container). The window border is a dark contact pixel, pushed by the shell with the appearance (ADR-0024 note
  2026-11-03; `tests/compositor/window_edge.sh`, with and without the plugin: the edge and the shadow are not the
  plugin's). The dark appearance's light inner rim is the
  plugin's (FR57; Hyprland 0.56.2's inner glow cannot draw it: no window rule, no rim along the rounded corners).
  `tests/compositor/chrome.sh` expects the corner's first fill pixel on the diagonal within 1 px of the drawn corner's
  45-degree point (5 px at rounding 17, scale 1; 6 was measured at 20 on 2026-11-03 with the new edge).
- **FR57** The dark appearance's inner rim (ADR-0024 note 2026-11-03; core `WindowRim.*`, glue `WindowRim.*`): in the dark
  appearance every window whose edges Hyprland draws (mapped and shown, not an X11 window that wants no border,
  `decorate` not false) gets 1 pt of white just inside its frame, 0.10 per point on the key window and 0.08 on the others
  (tokens `window.rimDark*`, macOS 27's Appearance Dark captures), in whole device pixels as Hyprland rounds its border
  (`roundf(scale)`: 1 at 1 and 1.25, 2 at 1.5 and 2) with the same light per point (0.125 in the one device pixel at
  1.25). The frame is the surface and, while it is shown, the plugin's titlebar: the rim runs along the bar's top and
  sides, never under its hairline. One `CBorderPassElement` per window from a decoration on Hyprland's OVER layer (after
  the surface, so over the client's edge pixels; under the window's popups): Hyprland's border shader drawn inside the
  frame, its outer arc the window's own corner (Hyprland 0.56.2's `CWindow::rounding()`, decoration.rounding x
  rounding_power / 2 = 22.1 pt, times the scale and cut, core `windowCornerPx`: 27 px at 1.25, at the rounding power) and
  its inner arc concentric, so the
  rim is continuous round the corners; Hyprland draws a border only on its ring's band, so no offscreen pass. None in the light appearance and none in full screen (macOS); Hyprland's maximized mode and Fill keep
  it, inside the frame (a filled window's margins stay the wallpaper). A change of key window or appearance damages the
  rims concerned (their bands). The rim waits for the shell's first `appearance` push after a load; the unload resets
  the pushed appearance and the rims' globals (Hyprland keeps an unloaded plugin's library mapped, its statics would
  survive a reload), so a plugin reloaded in a session turned light draws no dark rim before the push, and a plugin
  without the shell draws none. Without the plugin there is no rim (C2); the unload damages every rim's band, then
  removes it.
- **FR59** Capture privacy (SEC-01, security.md SEC11; core `CapturePrivacy.*`, glue `CapturePrivacy.*`): a window with
  Hyprland's effective `no_screen_share` (`config/hypr/grassfield/privacy.lua`: the password managers) shows none of its
  pixels in a capture of a display through the plugin's drawings. Hyprland 0.56.2 copies the frame the display shows and
  paints one black box per such window, the window's own box at its real place, rounded on all four corners
  (`ScreenshareFrame.cpp` `renderMonitor`); a window capture (toplevel export) draws such a window not at all, and no
  decoration. Three drawings of the plugin put the window's pixels outside that box: the content's top corners under the
  titlebar's square join (FR3; `lock_privacy.sh` screenshare, 2026-11-09, plugin loaded: 98 green px of the Bitwarden
  fixture, four runs of four), an overview or Stages miniature (the box stays at the real place), and a minimize or
  restore animation (the window is hidden or transparent, no box). While a capture of the display is in progress
  (Hyprland's `outputCopyFBState`: a frame pending, or a session that copied one less than 500 ms ago; not "any session":
  each grim run leaves one behind) the plugin draws none of them there, on screen too: the bar colour stays in the
  corners, a black square plate (`Colors::BLACK`, out to whole pixels and one more on every side) covers the miniature's
  surface and subsurfaces, and the animation is not drawn (the window goes, or comes back at its end). The window's bar
  lies outside the box too: its title (the window's own text) is not drawn meanwhile, so apart from a plain bar with its
  lights the window is black in the capture. The display is drawn whole when its capture state changes (`render.pre`,
  before Hyprland reads the frame's damage), so a capture never copies pixels drawn before it began. A capture's end
  redraws only the displays whose capture was in progress at their last frame and is over now: when Hyprland reports
  the end of a display share (`screenshare.state`; window shares are ignored, they change no display, and a display with
  a frame still pending is still captured: review of e21c2071, MAJOR-1, a live thumbnail's events twice a second had
  redrawn every display), and at a check every second while a display capture is in progress (a request that dies
  before its first copy gets no end event). Without these listeners a protected window's pixels are never drawn
  outside its box. No hook into the capture itself (patching Hyprland is excluded). Not advertised: the shell has
  nothing to do, and without the plugin there is nothing of the plugin's to hide (C2). Every plugin function that draws
  a window's pixels or its title asks `gf::capturePrivacy::mayDrawContent` in its own body; the functions and their uses
  are pinned (unit-checked). Not hidden: the edge of a blur over the window's surroundings (Hyprland's own blur samples
  the frame), and the window's title wherever the shell shows it (Dock, menu bar, switcher: the shell's own surfaces).
- **FR4** The capsule (cahier des charges R-4.1.1 to R-4.1.7, ADR-0068 lot 2; `core/TitlebarLayout.*` capsuleRect, buttonRect,
  capsuleLook; the apps' `WindowControls.qml` draws the same from the same `window.*` tokens): one capsule 26 px high, radius
  13, centred in the 32 px bar, 4 px from the window's side (`window.capsuleInsetTitlebar`: concentric with the 17 px corner),
  on the left by default or on the right (`config("controlsSide", "left" | "right")`, Settings `windows.controlsSide`,
  feature `capsule`); three 22 px buttons inside it (2 px padding, 1 px apart): close, minimize, zoom from its left end, hit
  inside their squares (the capsule's padding and the gaps are drag area). Never three coloured discs (R-4.1.1).
- **FR4b** Look (R-4.1.2, R-4.1.3, R-4.1.7): monochrome at rest, the ink (the title colour at full strength) at
  `window.capsuleFillOpacity*` inside and `window.capsuleOutlineOpacity` round it, drawn as two opaque rounded rects
  composited over the bar's opaque background; the symbols × − and a rounded square always shown (`glyphMask`: one optical size in a 10 px box, the cross 7, the
  bar 8, the square 7 with a 1.25 corner, 1.4 px strokes with round caps, the straight strokes on the device grid; cached per
  colour; docs/design-system.md, the Capsule component); with the pointer over the capsule of the topmost window under it, the accent at
  `window.capsuleHoverTintOpacity` (outline `window.capsuleHoverOutlineOpacity`; `window.capsulePressedOpacity` while a
  button is pressed, when the pressed button's disc also darkens by `window.capsulePressedShade`) and the button under the pointer filled: Terre (`window.closeColor`) with a white symbol for close,
  the accent with its text colour for minimize and zoom. The accent is the user's: the shell pushes
  `config("accentColors", "#accent,#accentText,#accentLine")` (lower case; the tokens' default accent until then). An
  unavailable button (`core/ClientChrome.hpp` lightAvailable) keeps a dimmed symbol and no disc. Only the titlebars whose hover state or button changes are
  damaged.
- **FR4c** Inactive windows: the capsule of every window but Hyprland's focused one keeps its outline only, its symbols at
  `window.capsuleInactiveGlyphOpacity`; under the pointer it takes the accent as FR4b. No bar wears a line along its top,
  focused or not: the horizon line of the key window was retired by owner decision Q-44 (R-4.1.8 as amended). A focus change damages the
  titlebars of the window that lost the focus and of the one that got it.
- **FR4d** The other button (audit of 2026-12-25, A11-41): pressed anywhere on a titlebar the plugin draws, the capsule and a revealed
  full-screen bar included, it brings the window to the front and posts `titlebar-menu` (its address, the place): the shell opens the
  window's own Window menu at the pointer, Close Window at its end (`docs/specs/menubar.md`, 5). Its press and release never reach
  another client; a finger has no other button. Grassfield's own applications draw their bar: the empty space of their toolbar opens a short menu of the same acts (Minimize, Fill the Screen or Go Back, Enter Full Screen, Close Window: `UnifiedToolbar`, `WindowActions.menuRows`). Limit: any other application that draws its own bar has its own menu there, or none.
- **FR5** The title is centered on the bar and kept at least 8 px clear of the buttons (symmetric margins);
  it is limited to the remaining width.
- **FR6** A left press on a button arms it; releasing over the same button activates it: close → close the
  window (Hyprland's close action); zoom → Grassfield's Zoom, which is Fill (ADR-0036 D78, tiling.md TL35: the window
  fills the work area as a tile with the tiling margins, and back to its box from before; Hyprland's full-screen mode
  *maximized* toggled without the `window-tiling` feature); minimize → post
  `minimize-request`; the shell, which owns the Dock tile rectangle, answers with
  `hl.plugin.grassfield.minimize(address, rect)` (FR14), or parks the window on `special:minimized` itself
  when the plugin lacks the `minimize` feature.
- **FR7** A left press elsewhere on the bar focuses and raises the window (without warping the cursor) and
  starts an interactive move that follows the pointer from the press point; release ends it. The move (and
  an armed button, FR6) also ends, where it is, on any new press, and on a pointer motion when Hyprland
  reports no held button or a pointer device present at the press has disappeared: a lost release never
  leaves the window following the pointer.
- **FR8** Two presses on the drag area within 400 ms and 4 px do what Settings say
  (`windows.titlebarDoubleClick`, pushed by the shell, FR16): `fill` (default since ADR-0036 D78; the shell sends
  `zoom` without `tiling-arrange`, D36) and `zoom` → the zoom button's toggle (no move; Zoom is Fill, TL35);
  `minimize` → the minimize button's path (FR6); `none` → nothing (the second press is a single press). Before the
  shell's first push the plugin's own default is `zoom`, the same toggle. A press moves the window only after the pointer travelled more than 4 px
  (`kDragThreshold`); a click never writes the window geometry. A drag that starts on a maximized window
  first leaves the maximized mode and places the restored floating size under the pointer (same horizontal
  fraction of the window, same offset on the titlebar), then follows the pointer (macOS).
- **FR9** At load and on `hl.plugin.grassfield.hello()` the plugin posts the socket2 event
  `grassfield>>{"v":"gfc/1","type":"capabilities","features":[...]}`: `decorations` always; `minimize` only
  when the `minimize`/`restore` Lua functions and the minimize render hooks registered; `config` only when the
  `config` Lua function registered; `appmenu` (FR18), `overview` (FR29), `desktop-focus` + `desktop-focus-v2` (FR31),
  `stages-available` (FR33), `cursor-refresh` (FR40), `overview-focus` (FR43) and `layer-pointer` (FR52) likewise;
  `minimize-effect` (FR45) with `minimize` and `config`; `window-tiling` (FR50) when the `tile` Lua function and `config`
  registered; with it, `tiling-arrange` when `arrange`, `hyprctl grassfield-tiling` and the tiling listeners registered and
  `tile-hover` when `tile_popover` and `move_to` registered (`docs/specs/tiling.md` TL6, TL22-TL26), and with
  `tiling-arrange` `tiling-layouts`, `tiling-groups` (when `group_front` registered), `tiling-shared-edge` and
  `tiling-split` (when `split` and `unsplit` registered; TL27-TL33), and `tiling-custom-layouts` (when `layouts` registered; TL36), then `tiling-drag-layouts` (when `active_layouts` and `layout_strip` registered too; TL39, TL40), and `tiling-follow` (when `tiles_follow` registered; TL42), then `tiling-join` (when `group_move`, `group_form` and `group_join` registered; TL43, TL44), last in the list; `appearance` (FR53) with `config`; `client-chrome` (ADR-0015 P2) when the per-window toplevel listeners
  registered; `frame-times` (FR54) when the presentation listeners and `hyprctl grassfield-frames` registered;
  `keyboard-focus` (FR20) with `appmenu`; `monitor-reapply` (FR60) when `monitors_reapply` registered; `monitor-presented`
  (FR62) when its monitor listeners and `hyprctl grassfield-presented` registered; `pointer-clicks` (FR64) and `pointer-shake` (FR65), together, with `config`; `stages` only while its flag is on
  (FR33) (`["decorations","minimize","config","appmenu","overview","desktop-focus","desktop-focus-v2","stages-available","cursor-refresh","overview-focus","minimize-effect","drop","window-tiling","layer-pointer","appearance","client-chrome","frame-times","keyboard-focus"]`
  when everything works and the flag is off).
- **FR10** `hyprctl grassfield` returns the capabilities JSON plus one field, `"version"` (the product version of the plugin, from the VERSION file; GF-013), as its last member. The `capabilities` event is unchanged (no `version`): its wire format is fixed by the unit tests.
- **FR54** Presented-frame times (ADR-0006 gate P3): every output's presented frames (Hyprland's
  `CMonitor::m_events.presented`, the presentation feedback) go into a ring of 1024 CLOCK_MONOTONIC microsecond stamps per
  output (`core/FrameLog.*`, `FrameProbe.*`; a stamp not newer than the last is refused). `hyprctl grassfield-frames`
  (exact, read-only, no argument) returns `{"v":"gfc/1","type":"frames","clock":"monotonic","unit":"us","monitors":[{"name",
  "refreshHz","total","presented":[...],"renders":[[beginUs,cpuUs],...]}],"marks":[{"t","what"}]}` (at most 16 outputs,
  names escaped and cut at 64 bytes). Nothing is recorded unless a measurement asked for it (review of part B,
  2026-10-24: frame times on the lock screen give the typing rhythm away, each key redrawing the password dots):
  `hyprctl grassfield-frames-start` (exact, no argument) records for the next 60 s (`frames::kMaxRecordingMs`; a new one
  extends it) and answers `{"v":"gfc/1","type":"frames-recording","recording":true,"ms":60000}`; while the session is
  locked nothing is recorded, the start is refused (`"recording":false`), what was recorded is dropped and
  `grassfield-frames` answers no monitor. `frame-times` is advertised when both commands registered. One push per presented
  frame on the compositor thread, nothing else. For attribution
  (review 2026-10-24: whose cost were the Overview's missed frames?) each output also keeps the CPU span of every frame
  Hyprland rendered (render.preChecks to RENDER_POST, the plugin's draws included, the GPU's time not; 1024 per output),
  and the Overview marks its phases (`overview-opening`, `overview-open`, `overview-closing`, `overview-closed`; the last
  64, names cut at 32 bytes). `tests/visual/presented-frames.sh` measures real shell animations with it (Overview
  open/close, Launchpad open, the Dock hover sweep) through `tests/visual/frame-stats.py`, each over its animation's own
  window (ADR-0006 amendment 2026-10-24, D-5, macOS model: a static screen owes no frames): from the first frame after the
  request to it + the animation's token duration + one refresh period, or to the Overview's end mark when later
  (`tests/visual/animation-windows.py`); the tail after it is reported, never judged. `tests/visual/frame-attribution.py`
  classes each interval over 1.2 periods, in the animation and in the tail: `compositor` (the compositor's own time for its
  frame was over 0.8 period: the render's CPU plus, before that render, the time the event loop was held or ran the
  plugin's own work, outside any render), `client` (the render began more than 0.5 period after the previous presentation,
  the loop free: nothing new to draw until then), `other`. The loop's records (integrator review of a6d04df: a main-loop
  stall before a render shows only as a late render): while recording, an event-loop timer beats every 1 ms
  (`frames::kBeatUs`: a hold is recorded at most one beat short, so a 12 ms hold before a 3 ms render still reads over the
  budget); a beat more than 1 ms late (`kStallUs`, core `stallOf`) records a stall from its due time to the beat, with the CPU time Hyprland's main thread used since the previous beat (`CLOCK_THREAD_CPUTIME_ID`: little CPU is
  the thread waiting, descheduled under load or blocked; about the stall's length is the compositor working); the plugin
  records its own work outside a render (the shared edge's drag steps, `frameProbe::work`); both 1024 spans, dropped with
  the other records. The reply gains `"loop":{"beats":N,"stalls":[[beginUs,lengthUs,cpuUs],...],
  "work":[[beginUs,lengthUs],...]}` after `marks`; `--gate` fails without beats or without the plugin's work, and with
  `--baseline` compares the gated scenario's compositor-caused long frames per second, per window it resizes (the drag's
  own count: the plugin marks each shared-edge drag's end `edge-drag:F/E`, F of the edge's E windows followed it;
  `--drag-mark`, every drag F = E; `--resizes` for the baseline), with the baseline's (tiling.md TL30: the shared edge against Hyprland's own resize, at most 1.25 times per
  resized window, and at most 1 ms of the plugin's work per frame). The
  attribution lists each
  compositor-caused frame with its render's CPU and the loop's held time before it, split into stalls (with the main
  thread's CPU share in them) and the plugin's work, and sums them per scenario (integrator nested pass of ce82fd3).
- **FR11** No exception escapes into Hyprland; window/monitor pointers are null-checked; no blocking I/O.
- **FR12** `PLUGIN_EXIT` removes all titlebars, Lua functions, the hyprctl command and event listeners,
  and ends a drag in progress. Titlebars of unmapped or hidden windows are destroyed too (Hyprland defers
  their removal), and no pointer to a destroyed titlebar stays in Hyprland's plugin bookkeeping.
- **FR13** Input consistency: the plugin never cancels a pointer button event, so Hyprland's held-button
  state always matches the device and the click after any titlebar gesture reaches the window under the
  pointer. Two exceptions, P6 (the revealed titlebar of a full-screen window) and the shared edge's handle between two tiled
  windows of a group (docs/specs/tiling.md TL30; only where Hyprland's pointer-focus hit test finds no window in front of
  it but the edge's own, no popup: the frontmost window under the pointer gets the click): a press on it and the release
  of that press are cancelled together;
  Hyprland returns before its held-button list for a cancelled event, so the pair leaves it as it was. Such a press is
  taken only when no device holds a button already (the bus event names no device), and a release still owed when the
  button is pressed again was lost and is forgotten. Press ownership: a titlebar consumes a release if and only if a titlebar consumed the matching
  press (per button; a new press of a button supersedes an older one) and Hyprland routes that release to
  a titlebar; elsewhere the release reaches the seat, which drops it for a client that never got the press.
  The release of a press that went to a client is never consumed, even over a titlebar.
- **FR14** `hl.plugin.grassfield.minimize(address, x, y, w, h)`: `address` is a string `0x` + 1–16 hex
  digits of a mapped window, `x, y, w, h` (numbers, layout coordinates) the Dock tile. Everything is
  validated (string and number types read without raising Lua errors, address parsed, never dereferenced but
  compared with the live windows, rectangle finite, 1–1024 px per side and fully inside one monitor); the
  function always returns `hl.dsp.no_op()`. An invalid address is ignored; an invalid rectangle means "no
  animation". The window is snapshotted, moved to `special:minimized` at once (same hidden state as the
  shell's fallback), and its snapshot animates into the tile with the configured effect (FR44-FR46). Scale: it
  shrinks uniformly (aspect ratio kept, centered in the tile) and moves into the tile in 300 ms with an ease-in curve
  (cubic Bézier 0.4, 0, 1, 1), fading out over the last 20 %.
  Then `grassfield>>{"v":"gfc/1","type":"minimized","address":"<hex>"}` is posted (at once without
  animation). A window already on `special:minimized` is left alone.
- **FR15** `hl.plugin.grassfield.restore(address, x, y, w, h)`: same validation. A window on
  `special:minimized` moves back to **the display it was minimized from, on the Desktop that display shows now, at its
  frame** (owner decision D-1 2026-10-23, the macOS model; audit GF-001): never to the display of the Dock that was
  clicked. The plugin records the display (the one under the window's middle, else Hyprland's monitor of the window)
  and the floating box when it minimizes the window (core `planRestore`); the record goes with a restore that brought the
  window back (one that failed keeps it for the next: stability audit of 2026-12-30, ST-P12), the window's
  close and a move of the window off `special:minimized` by any other way, and survives a plugin reload only when the
  library stayed mapped (FR23). A display that moved keeps the frame at the same place relative to it; a display that is
  gone hands the window to the focused one, its frame fitted into the area below the menu bar; without a record (a window
  parked by the shell's fallback) the focused display's Desktop takes it and Hyprland's placement stays. A zoomed or
  full-screen window keeps its state, only its display is chosen. The window is focused and raised at once, and stays
  transparent while its snapshot
  plays the configured effect backwards (Scale: grows from the tile to its box in 300 ms, ease-out, the time-reverse
  of FR14's curve, fading in over the first 20 %); then it is shown and `{"type":"restored"}` is posted. A restore
  during a minimize animation (or a minimize during a restore) completes the running one first; a Scale minimize
  interrupting a restore starts from the restore's current box, a funnel one (either way) from the shape on screen.
- **FR16** `hl.plugin.grassfield.config(key, value)`: allowlist `titlebarDoubleClick` = `zoom` | `minimize` |
  `fill` | `none` (`fill`: tiling.md TL32), `appearance` = `dark` | `light` (FR53), `stagesEnabled` (FR33), `minimizeEffect` = `drop` | `fold` | `shrink` | `fade`
  (FR45) and the tiling keys (FR50) (exact strings); anything
  else is rejected (logged, no change); returns `hl.dsp.no_op()`. The shell pushes the settings after each
  capabilities event and whenever Settings change.
- **FR17** Minimize robustness: a window closed during its animation drops the animation (no event); a
  monitor removed or the monitor layout changing completes every animation at once; unloading the plugin
  completes every animation (a restoring window is made visible, minimized windows stay on
  `special:minimized` for the shell's fallback), drops the snapshots and removes the render hooks and timer;
  nothing is drawn while the session is locked (the drawing hook is not emitted then).
- **FR18** Appmenu global: at load the plugin advertises `org_kde_kwin_appmenu_manager` version 2 (KDE's
  protocol, `compositor/protocols/appmenu.xml`; version 2 adds the manager's `release`), created with
  `wl_global_create` on Hyprland's display; feature `appmenu` is advertised only when the global and the Lua
  function `appmenu` both registered. Version 1 clients (Qt 6.11, Chromium 152) work unchanged.
- **FR19** `org_kde_kwin_appmenu.set_address(service_name, object_path)` is untrusted input: accepted only when
  the service is a D-Bus bus name (unique `:1.42` or well-known `org.foo.Bar`: at least 2 non-empty
  dot-separated elements of `[A-Za-z0-9_-]`, well-known elements not starting with a number, at most 255 bytes)
  and the path a D-Bus object path (`/` or `/`-separated non-empty `[A-Za-z0-9_]` elements, no trailing `/`, at
  most 255 bytes). Anything else is ignored (no protocol error, the client stays connected; one log line per
  object). Strings are JSON-escaped anyway.
- **FR20** The plugin keeps, per `wl_surface`, the latest valid address (the latest request on any appmenu
  object of that surface wins; releasing an object drops the registration it made) and maps the surface to
  its toplevel window when that window is mapped (comparing `CWindow::resource()`, nothing the client sent is
  dereferenced). It posts `grassfield>>{"v":"gfc/1","type":"appmenu","address":"<hex>","service":"…",
  "path":"…"}`: when a mapped window's registration changes (an unchanged one is not re-posted), when a window
  is mapped with one, and for every focused window (with empty service and path when it has none), coalesced
  per window (FR24). A registration made before the window is mapped is posted at map. `pid` (additive, ADR-0008) is
  the registering client's pid; for a mapped Wayland window without a registration it is that window's client pid
  (`wl_client_get_credentials`), so that the shell can ask the menu bridge for the menu that process registered with
  `com.canonical.AppMenu.Registrar` (Electron, ADR-0008 amendment 2026-10-25); 0 for an X11/XWayland window (its
  Wayland client is Xwayland) and for a clear. With the appmenu server (feature `keyboard-focus`) the plugin also posts
  `grassfield>>{"v":"gfc/1","type":"keyboard-focus","address":"<hex>"}` each time the seat's keyboard focus enters a
  mapped window (Hyprland's `input.keyboard.focus`; once per entry: the window that has it is announced again only after
  the keyboard went elsewhere, a layer surface or nothing). The menu bar sends a chosen item's action when the item's
  window has the keyboard back after the menu closed (docs/specs/menu-bridge.md MB12: an Electron click handler runs for
  its focused window only).
- **FR21** When an announced registration goes away — the window is unmapped (`window.close`) or destroyed,
  the appmenu object is released or destroyed (client exit), or the surface is destroyed — the plugin posts
  the same event with `"service":"","path":""`. A window mapped again on the same surface is announced again.
- **FR22** `hl.plugin.grassfield.appmenu(address)`: `address` as in FR14; for a mapped window the plugin posts
  its `appmenu` event (registration or empty); an invalid or unknown address posts nothing (logged). Returns
  `hl.dsp.no_op()`. The shell calls it after a restart (or a missed event) for the windows it shows.
- **FR23** Unload never leaves a Wayland object pointing into the unloaded library: at compositor shutdown
  (`g_pCompositor->m_isShuttingDown`) every appmenu resource and the global are destroyed in `PLUGIN_EXIT`;
  on a runtime unload with client objects alive the library pins itself (`dlopen(RTLD_NOLOAD | RTLD_NODELETE)`),
  removes the global (`wl_global_remove`) and keeps those objects inert (requests ignored, destructors honored),
  and the shell receives a clear event for each announced window; with no client object the global is simply
  destroyed. If pinning fails the objects are destroyed (their clients get a protocol error at their next
  request on them; logged as an error).
  One client holds at most 256 served appmenu objects and 16 bindings of the manager (stability audit of 2026-12-30,
  ST-P03; core `Appmenu.hpp` `kObjectLimit`, `kManagerLimit`, `EventThrottle.hpp` `admit`): past that it gets inert ones
  (the library pinned at the first), as many again, then `wl_client_post_no_memory`. Never a protocol error for holding many.
- **FR55** Key paths log nothing (review of part B, 2026-10-24: a line per key while the session was locked gave a
  password's length and rhythm away in hyprland.log). Every listener of `input.keyboard.key` runs through `gf::keyPath`,
  which opens `core/Quiet.*`'s scope: `gf::log` and `gf::logRequest` write nothing while it is open and do not count what
  they drop (the request budget's "held back" count would count keys). `QuietTest.*` checks the scope and fails on a key
  listener of the plugin's sources without it, or on a hook of Hyprland's key handler. What the key paths start and
  log later logs once per state change, never per event: the Overview's keyboard hand-over once per request, Stages'
  "strip window stays active under the lock" once per window and lock.
- **FR24** No request can flood socket2 (R11). Hyprland disconnects a socket2 subscriber whose event queue
  overflows (`Socket2 fd N overflowed event queue, removing`); Quickshell then gets no Hyprland event until it
  restarts. Every plugin → shell event goes through a throttle (`core/EventThrottle.*`, glue `gf::ipc::postEvent`)
  keyed by (kind, window): `appmenu` per window, `minimize-request` per window, `minimized`/`restored` per window
  (one key: two values of one state), `capabilities` (one key). An event replaces a waiting event of the same key
  (the latest wins); a key posts at once when it has not posted in the last 100 ms, otherwise its latest event is
  posted 100 ms after the previous post by a Hyprland event loop timer (`CEventLoopTimer`; trailing edge: the
  final state of a burst is never dropped). Hard caps: 10 posts per key per second (by construction: two posts of
  one key are ≥ 100 ms apart); all keys together 32 at once, then 50 per second (token bucket; waiting events keep
  their latest-submission order, so a key that keeps changing goes behind keys that changed once). Unload posts
  every waiting event, then removes the timer. Log lines that requests trigger (appmenu bind/create/set_address,
  rejected Lua verb arguments, `config`, titlebar presses and actions from any pointer) share one budget of 20 lines, then 1 per second, and the next written line
  reports how many were held back; set_address is logged at the 1st, 10th, 100th, ... request of an object, never
  per request. One exception with a budget of its own (20 lines, then 2 per second, held-back count appended): the
  Dock rectangle of each minimize ("minimize <hex>: toward the Dock rectangle x,y wxh", 0.6.4-stages), which tests read
  to click the tile the shell named; in a soak the shared budget was spent by titlebar and Stages lines.
- **The shell watches its end of socket2** (stability audit of 2026-12-30, ST-C01; `shell/platform/EventEcho.js`,
  `EventStreamCheck.qml`, owned by `Compositor.qml`). FR24 keeps the plugin from flooding the socket; anything else can
  still overflow the queue, and a dropped subscriber gets no sign: Quickshell 0.3.2 logs "Hyprland event socket
  disconnected" and never connects again (checked by `tests/shell/event_stream_lost.sh`), so windows, desktops, the focus
  and the keys sent as events stopped reaching a shell that still drew and beat. Every 30 s the shell asks Hyprland, on the
  request socket, for one event of Hyprland's own `event` dispatcher (`dispatch hl.dsp.event("gfecho/1 <pid>.<n>")`, which
  writes `custom>>gfecho/1 <pid>.<n>`; no plugin verb, so the session without the plugin has the same check). A miss is
  counted only when Hyprland answered "ok" (it writes the event before it answers), no event of any kind was read from the
  echo's request to 10 s after that answer, and one of this process's echoes was read before. A request Hyprland has not
  answered (a busy compositor; 20 s are waited) gives no verdict and no second echo is sent meanwhile; an error answer
  stops the check, logged once, unless the echo left before Hyprland had told Quickshell which syntax it takes
  (`Hyprland.usingLua`, known after the `status` answer): that refusal is forgotten. Any event read clears the count. Two misses in a row: in a session the shell logs it and
  exits with status 75; `Restart=always` starts it again with a new connection, and the loop detector counts the exit as
  any other failure (`grassfield-shell-failed`: three in 600 s end in safe mode). Outside a session it is only logged.
  Tests: `tests/unit/tst_eventecho.qml`, `tests/shell/event_stream_lost.sh` (a fake Hyprland: echoing, dropping its
  subscriber, not answering, answering without the event, telling its syntax late).
- **FR25** `hl.plugin.grassfield.overview(json)`: one Lua string of at most 16 KiB, copied out of Lua with non-raising
  calls, parsed by a strict JSON reader (`core/Overview.*`): an object with `on` (bool) and `durationMs` (integer
  0..2000) required, `windows` (array of at most 64 objects `{"address","x","y","w","h"}`: address as in FR14, finite
  numbers, w and h ≥ 1, no address twice, optional `delayMs`, an integer 0..2000, default 0) required when `on` is true, optional `curve` (4 finite numbers, x in [0, 1],
  y in [-1, 2]); unknown keys are skipped, a key given twice, nesting deeper than 16, strings over 256 bytes, NaN /
  Infinity / out-of-range numbers and trailing characters are refused. A refused request changes nothing and posts the
  current state with `"reason":"invalid"`. Always returns `hl.dsp.no_op()`. Log lines go through the request log budget
  (FR24).
- **FR26** For `on:true` each listed window is transformed only if it is mapped, not hidden, not pinned, on the active,
  non-special workspace of its monitor, and its rect lies inside that monitor (1 px tolerance);
  other entries are ignored (logged). If windows were listed and none qualifies, nothing changes and the current state is
  posted with `"reason":"no-windows"`. A request that lists a window whose workspace shows a full-screen or a maximized one is
  refused as a whole, `"reason":"fullscreen"`: Hyprland does not draw what is behind, and the shell shows thumbnails
  (`overview.md`). Windows are transformed only while the shell's chrome covers them (R13 fix, relaxed
  2026-10-18): every monitor of the qualifying windows has a mapped layer surface with namespace `grassfield-overview`
  (any keyboard interactivity), and the seat keyboard is on such a surface (or one of its popups) whose interactivity is
  `Exclusive` (the focused output's; with every chrome Exclusive, Hyprland refused to give the keyboard back after the
  close on two outputs); otherwise nothing changes and the current state is posted with `"reason":"no-chrome"`. A
  transformed window gets a
  `Render::IWindowTransformer`; the window's main pass (surface, subsurfaces, decorations) is drawn, live, with its
  surface box fitted (uniform scale, centred) into its rect, decorations scaled with it. The client is never resized
  or configured and its window geometry never changes. Popups are not transformed. Snapshots (close / minimize
  animations) and window captures (`RPT_EXPORT`) show the window untransformed; on another monitor a spanning window
  is not drawn.
- **FR27** Windows animate from their live box to their rect (opening) and back from where they are drawn to their
  live box (closing) over `durationMs` with the cubic-bezier `curve` (default 0.2, 0, 0, 1 = the shell's
  `Tokens.motionCurveStandard`), interpolated every frame by the plugin (no per-frame IPC); `durationMs` 0 jumps to the
  end state. A window entering the overview starts its glide `delayMs` after the request and stays at its live box until
  then (the opening's stagger, docs/design-system.md section 8: the shell sends `motion.overviewStagger` apart in reading
  order, `core/Motion.hpp` tracks with their own start); the phase is `opening` until the last window has settled. A window
  already in the overview is retargeted at once, whatever its delay (`OverviewTest` `AWindowsDelayIsOptionalAndValidated`,
  `Motion.ADelayedTrackWaitsAtItsStartThenRunsItsCurve`). `on:true` while open, opening or closing retargets: listed windows continue from where they are drawn,
  windows no longer listed go back at once. Events (FR24 channel `overview`, one key):
  `{"v":"gfc/1","type":"overview","state":"opening|open|closing|closed","windows":N}` with `"reason"` when a request is
  refused (`invalid`, `no-windows`, `no-chrome`), the plugin unloads (`unavailable`), the overview is interrupted
  (`interrupted`) or a window went full screen while shown (`fullscreen`, state unchanged). A window leaving the
  overview while it is shown posts the current state again with the new count.
  A 150 ms watchdog after the expected end completes an animation when no monitor renders.
- **FR28** Damage: each animation tick (`render.preChecks`) damages every window's previous and new visual box (with
  every decoration extent). While an overview is shown, every frame of a monitor that has damage also redraws that
  monitor's layout boxes (added to its damage ring from `render.pre`); without damage no frame is rendered. The box
  drawn in a frame becomes the window's last damaged box (`core damageStep`, R13 fix): a surface resized while open has
  every box it was drawn in damaged again when it leaves it, and the box damaged at detach is the one drawn last. The
  first frame of each such resize burst is logged at debug level (request log budget).
- **FR29** Failsafes and cleanup: a window that closes, leaves its workspace or becomes pinned leaves the overview at
  once; a window becoming full screen takes every window of its workspace out at once (`fullscreen`). A mapped window
  that takes the keyboard from the chrome with a user or other focus reason, or the keyboard leaving the chrome, starts
  the closing animation (`interrupted`); Hyprland moving focus because a window closed or opened does not (the overview
  stays, the shell retargets; Hyprland 0.56.2 emits `window.active` for the closing window itself, reason "other", while
  it refuses the keyboard to the next window because of the Exclusive chrome: measured). A layer surface with namespace
  `grassfield-overview` closing while windows are shown (opening, open, or an interrupted closing) ends the overview at
  once without animation (`interrupted`); a closing the shell asked for runs to its end. A workspace switch that hides a
  transformed window, a monitor removal or a monitor layout change puts every window back at once (`interrupted`).
  `PLUGIN_EXIT` removes every transformer it attached (none may outlive `dlclose`), damages their boxes and posts
  `closed` with `"reason":"unavailable"` before the event throttle stops. Feature `overview` is advertised only when the
  listeners and the Lua function registered.
- **FR30** Desktop focus policy (feature `desktop-focus`, ADR-0012 amendment; contract `docs/specs/desktop.md`
  "Compositor focus policy"): on a pointer button press (event bus `input.mouse.button`, observed, never cancelled,
  FR13), with the press target = the seat's pointer focus resolved to its window or layer surface (subsurfaces climbed,
  popups to their owner; a Grassfield titlebar under the pointer counts as its window). When that pointer focus is
  missing or stale (no surface, a destroyed surface, or one whose view is unmapped or invisible: Hyprland 0.56.2 updates
  pointer focus on motion only, so a click right after a popup closed still finds the popup), the target is the surface
  under the cursor, looked up in Hyprland's pointer focus order (layer popups, Overlay, Top, windows with their popups,
  surfaces and titlebars, Bottom, Background; a window border outside its titlebar and surface counts as nothing; shell
  integration finding, main 9e76bd7). (a) A press on a normal window while the seat keyboard is on a
  `grassfield-desktop-icons` layer surface (any output) gives that window the keyboard through Hyprland's own click focus
  only (`Desktop::focusState()->fullWindowFocus(w, FOCUS_REASON_CLICK)`, which applies `no_focus`, modal children, the
  lock and Exclusive layers); a refusal leaves the keyboard where it is and is logged once (request log budget). The
  surface focus is never forced (R13 review of 5706cbd: the former `rawSurfaceFocus` fallback could bypass such rules).
  (b) A left press on such a desktop surface gives it the keyboard at once when its committed interactivity is
  `on_demand`, else on its first `on_demand` commit within 1000 ms (`CLayerShellResource` commit listener per desktop
  surface). The waiting grant is dropped by any later press and by any other focus change first: a keyboard focus change
  (`input.keyboard.focus`), a window activation (`window.active`, any reason), a window mapping (`window.open`), a
  workspace switch (`workspace.active`) (R13 review of 5706cbd: a late commit must not take the keyboard from what a key
  binding, a dispatch, a new window or a workspace switch chose). (c) Nothing else: no hover handling, presses on other
  `grassfield-*` layers, on popups, during a keyboard grab, an Exclusive layer or the session lock change nothing.
  (d) Click focus for Hyprland's focused window (real-session bug 2026-10-20, packages 0.4.0-3, plugin 0.8.1-clickfocus):
  a press on the window Hyprland counts as its focused window (`Desktop::focusState()->window()`) while the seat keyboard
  is not on it (its surface, a subsurface or one of its popups) gives it the keyboard, any button, with the same refusal
  rules as (a). Hyprland 0.56.2 refocuses on a click only when the clicked window is not its focused window; after a
  session unlock with the pointer off the windows (desktop, menu bar) it keeps its last window focused while the keyboard
  is on no surface, so a click on that window did nothing (`tests/compositor/click_focus.sh lock`). When Hyprland's focus
  state still names the window's surface, `fullWindowFocus` returns early: the state is reset first
  (`CFocusState::resetWindowFocus`) and the focus made again (`gf::deferredFocus::focusWindow`, shared with the
  titlebar; never while Hyprland refuses window focus). The titlebar's own press focus (FR7) tests the keyboard holder,
  not `isWindowActive`. A grant that does not give the keyboard is logged with the reason the plugin can tell: no keyboard
  device on the seat, window focus refused now (lock or Exclusive layer, the plugin then asks nothing), else Hyprland's
  own rules (`no_focus`, a modal child). (e) The keyboard back after an unlock (macOS model, plugin 0.8.2): on
  `CSessionLockManager::m_events.unlock` a refocus is armed for 1000 ms and tried from the event loop: when no surface
  holds the keyboard, Hyprland's focused window (mapped, visible, on a shown Desktop) gets it through the same shared focus,
  reason `FOCUS_REASON_OTHER`. Never while locked, never past an Exclusive layer, never from a holder: a window or layer
  surface that has the keyboard ends it; the lock surface, still alive a moment after the unlock, is waited out (retried
  every 50 ms: its destruction drops the keyboard without any focus event, measured). A press, a new lock or the end of the
  window cancels it; `stop()` removes its event-loop callback and timer. Hyprland 0.56.2 alone refocuses at the cursor only,
  so with the pointer on the desktop or the menu bar the keys typed after an unlock reached no window.
  (f) A window that opens while the desktop holds the keyboard gets it (audit of 2026-12-24, T2; seen on Hyprland 0.57.2:
  4 openings of 4 came up without the keys, and what was typed was lost). Hyprland maps a window with no initial focus while a layer
  surface that takes the keyboard has it, so a file opened from the desktop, or an app started after a click on it, was in front
  and deaf while the menu bar still said "Desktop". On `window.open`, when the seat keyboard is on the desktop surface, one
  attempt runs from the event loop: if the desktop itself still holds the keyboard (never its menu, a grab, an Exclusive layer or a
  lock), the window (mapped, on a shown Desktop, takes input) gets it through the shared focus, reason `FOCUS_REASON_NEW_WINDOW`.
  Left as they are: the Glance (`org.grassfield.Preview.Glance`: the desktop keeps the arrows, Space and Escape under it), a window
  with a `no_initial_focus` rule, a dialog of another window. Nested case 9 of `tests/compositor/desktop_focus.sh`.
  The pointer usually still rests on the icon that was opened, so on the desktop, which asks for the keyboard on demand: the pointer pass
  Hyprland makes while it focuses the window gave the keys back to the desktop at once (0.57.2, 2026-12-25, GNOME Text Editor opening
  beside the pointer; a window that opens under the pointer hid it). When Hyprland names the window as its focused one, so its own rules
  accepted it, and the desktop holds the keys, the window's surface gets them with no pointer pass; for `kOpenedHold` (1 s) after the
  opening it gets them again if the desktop takes them back without a press. A press, a lock or an Exclusive layer ends it.
  Decision logic pure (`core/DesktopFocus.*`: press table, target source, pending grant, unlock step).
- **FR31** `desktop-focus` is advertised only when its listeners registered. `PLUGIN_EXIT` removes the button, layer,
  commit and focus listeners and any pending grant before the other teardown steps; the keyboard stays where it is.
- **FR32** Withdrawal: after every hook is removed, `PLUGIN_EXIT` posts `{"v":"gfc/1","type":"capabilities","features":[]}`
  directly (not throttled), so the shell returns to its fallbacks for every feature.
- **FR33** Stages flag and capabilities (`docs/specs/stages.md` ST1-ST2): `config("stagesEnabled", "true"|"false")`
  (exact strings, off at every load; turning it off ends Stages at once); `stages-available` when the Stages listeners,
  `hl.plugin.grassfield.stages` and `config` registered; `stages` only while the flag is on; a flag change re-posts the
  capabilities.
- **FR34** `hl.plugin.grassfield.stages(json)`: one Lua string of at most 8 KiB, copied out of Lua with non-raising calls,
  parsed by the strict JSON reader (`core/Json.*`, shared with FR25) and validated by `core/Stages.*` (ops `on`, `off`,
  `activate`, `merge`, `move`; limits in the spec's contract item 3); refused while the flag is off (`disabled`), when a
  strip's monitor, surface or input region does not cover its tiles (`no-strip`), when a stage or window does not exist
  (`unknown`), or when invalid (`invalid`). Always returns `hl.dsp.no_op()`; log lines through the request log budget.
- **FR35** Stages model and drawing (ST3-ST16): the model lives in the plugin (per workspace, recency order, grouped by
  window class); windows of strip stages stay mapped at their real places, are drawn live into their tiles by a
  `Render::IWindowTransformer` (drawing shared with the overview, `WindowTransform.*`) and get the plugin's input block
  reason (`CWindow::setInputBlocked`, bit `1 << 6`), so Hyprland's hit test skips them; no client is moved, resized or
  configured; swaps animate over the `durationMs`/`curve` of the latest `op:on`; Hyprland's window, focus, workspace,
  layer and monitor events keep the model in step (applied through one coalesced `doLater` per event loop pass, also for
  activate / merge / move requests: a dispatch causes at most one focus change).
- **FR36** Stages notice and state (ADR-0007 amendment 2026-10-24: Hyprland cuts socket2 events at 1024 bytes): the event
  is a change notice, `{"v":"gfc/1","type":"stages","gen":N,"on":bool}` (FR24 channel `stages`, one key; at most 100
  bytes), and the state of that generation, `{"v":"gfc/1","type":"stages","gen":N,"on":bool,"monitors":[…]}`, is the reply
  of `hyprctl grassfield-stages` (registered with the plugin, removed at unload; `stages-available` needs it). Both carry
  `reason` as in FR34 plus `interrupted` (a strip surface went away or the monitors changed: that monitor's windows are
  shown normally at once) and `unavailable` (unload). Since 0.6.4-stages each monitor also names the front window of the
  shown Desktop's active stage and its app (`"front":{"address","app"}`, additive; app sanitized to valid UTF-8, at most
  256 bytes), re-posted when it changes: the menu bar's source while Hyprland has no active window (ST24).
- **FR37** Stages cleanup: `PLUGIN_EXIT` (and turning Stages off) removes every Stages transformer before `dlclose` and
  lifts every input block, removes the pending `doLater` callbacks (model sync, pointer refresh) and the watchdog timer,
  and posts `on:false`/`unavailable` before the event throttle stops; `start()` resets the flag and the model (the library
  may have stayed mapped since a previous load, FR23).
- **FR38** Stages input guards (ST6, ST9, ST10, ST23; R13 review of 46b3e9b): no pointer, scroll or key event reaches a
  strip window. Whenever a block changes the plugin re-runs Hyprland's pointer focus logic at the cursor
  (`CInputManager::simulateMouseMovement` plus a pointer frame; from the event loop inside layer-unmap and monitor paths;
  skipped while no pointer device exists, since Hyprland then refuses any pointer focus change); its first pointer button
  listener (`main.cpp`, before the titlebar and desktop focus code) and a scroll listener refresh a pointer focus still on
  a strip window, or clear it while a held button pins it there; a key listener applies a pending sync and moves a
  keyboard focus still on a strip window to the active stage's front window, or to nothing. Button events are never
  cancelled. When the focused window leaves the active stage (close, minimize, move) Hyprland's successor keeps the
  keyboard only if it may hold it; otherwise the active stage's front window, else nothing. Hyprland's `FFM` focus of a
  strip window (restoring its last window) does not bring its stage forward. The desktop focus policy counts a pointer
  focus on a window that does not take input as stale. Decision logic pure (`core/Stages.*`: `beforePointerEvent`,
  `keyboardAfterLeave`, `stripFocusBringsStage`; `core/DesktopFocus.*`: `classifyPointerFocus`). A transformed window
  without a free work buffer is drawn as nothing that frame (`WindowTransform.cpp`), never at its real place.
  R13 counter-review of 17208af (ST24, ST6 menus, ST10): Hyprland's active window is never a strip window (checked after
  every retarget and before every key); a menu (popup grab) of a window going to the strip ends as a click outside it
  would (`CSeatManager::setGrab(nullptr)`); only real user focus reasons bring a strip stage forward (reasons mapped one
  to one, `focusOrigin`; `WORKSPACE_CHANGE` is a restore only for the workspace's last focused window). R13
  counter-review #3 of e9ebc7f (ST23, ST24): while Hyprland refuses window focus (an Exclusive layer is mapped, the session
  is locked) the plugin requests none and changes none of Hyprland's lists: a strip window is cleared from Hyprland's
  active window (`CFocusState::resetWindowFocus` plus Hyprland's "no active window" notifications, keyboard holder,
  monitor, Desktop and special workspace untouched) and the incoming front window is focused once the layer released the
  keyboard, checked again then. `resetWindowFocus` also forgets Hyprland's focus surface, which `rawSurfaceFocus` cannot
  set again while the seat's keyboard is on that layer (it returns at once; read from the binary).
  Keyboard focus before every key (integrator decision 2026-10-24, by the macOS model: a modal system prompt always gets
  the keyboard and there is always a key window; wlr-layer-shell: an Exclusive Top or Overlay surface gets every key).
  Hyprland 0.56.2 drops a keyboard focus change while the session has no keyboard device (`CSeatManager::
  setKeyboardFocus`: "BUG THIS: setKeyboardFocus without a valid keyboard set") and gives a keyboard device that appears
  only its own focus surface (`CInputManager::setupKeyboard`), both read from the binary; in a session whose keyboards
  come and go (a keyboard plugged in, a Bluetooth keyboard reconnecting, an on-screen keyboard) every key was lost after
  a swap under a dialog and after it (stages.sh 8c, 8f, 8g, 8h, 8i(e): the three nested runs whose session had no
  keyboard device of its own failed, the thirteen with one passed). So before every key, Stages on or off
  (`keepKeyboardFocus`, core `keyFocusAction`): the frontmost mapped Exclusive layer (Hyprland's list; the highest
  layer, the latest among equals) on Top or Overlay gets the keyboard when the seat's keyboard is not on it or one of its
  popups; with no Exclusive layer, Hyprland's active window (mapped, shown, taking input, not a strip window) gets it back
  when the seat's keyboard is on nothing. The layer rule also runs from the event loop after Hyprland changed the
  keyboard focus, a layer surface mapped, or a keyboard device appeared (its layout set): Hyprland 0.56.2 gives a surface
  that takes the keyboard on demand the keyboard when it maps, even over an Exclusive dialog, and a key that arrives right
  after `wl_keyboard.enter` can be lost by the client, so the keyboard goes back before the next key (stages.sh 8j: with
  the check before keys only, the first key after such a banner mapped was lost). Through Hyprland's own
  `rawSurfaceFocus`; Hyprland's focus event for the plugin's own move is not taken as a new cause. A session whose only
  keyboard device goes and comes back (the nested session when the parent seat had no keyboard: every `keys.sh` burst is
  a new device; a Bluetooth keyboard reconnecting on a desktop): clients re-create their `wl_keyboard` each time, and a
  Quickshell (Qt) client then ignores the keys of the new one (nested 2026-10-24, with the plugin unloaded: a Quickshell
  layer surface and a Quickshell window got the first burst only, foot every burst; after a keyboard leave/enter cycle the
  Quickshell window got the next one). So when a device replaces the previous one while no other keyboard is left, the
  surface that holds the keyboard gets `wl_keyboard.leave` and `enter` again as soon as its client's re-created
  `wl_keyboard` exists (every `wl_seat` the client bound, through libwayland's list of its resources, checked every 10
  ms for at most 500 ms after the device appeared; Qt 6.11 activates a window only after a `wl_display.sync` round trip,
  so a key sent in the same batch as the enter is dropped: an announce made in the key path lost the first key of every
  burst, the integrator's keyboard-less run of 2026-10-24); else, as a fallback, before the device's first key, and
  that key can then be lost (a key stops a pending announce; the fallback is skipped when the timer already announced
  that device); to that same surface
  (`reannounceKeyboardFocus`, core `reannounceFocus`; not under an input method's grab or with the keyboard on nothing;
  unlocked, not under a seat grab; Hyprland's focus state untouched). While locked, or when the lock state is unknown
  (integrator decision 2026-10-24: a lock screen gone deaf after a desktop's only keyboard reconnected at resume is a
  lock-out; "failures stay locked" never allows a deaf password field): only when the surface that holds the keyboard is
  a session-lock surface (`CSessionLockManager::isSurfaceSessionLock`), to that same surface, and only when a seat grab, if
  any, accepts it; the surface that has the keyboard never changes and nothing else is given it
  (`tests/security/lock_keyboard_replaced.sh`). NOT VERIFIED in a session without a keyboard of its own (a nested session
  that came up with no WAYLAND-1 output, so no backend input until the parent presents its window): the announce made
  once the new `wl_keyboard` exists has run only in sessions with a keyboard (no regression there); in the one
  keyboard-less run so far (2f3d408, key-path announce) the first key of every burst was lost. When the fallback runs,
  the first key of the burst can be lost: on the lock screen that is a password without its first character, one wrong
  password attempt. Owner check (L2, real session): with only an external keyboard, lock, unplug and replug the keyboard,
  then type the password; it must unlock at the first attempt. The focus rules above never act while the session is locked or
  its state is unknown (a missing lock manager counts as locked: failures stay locked), never under an input method's
  keyboard grab, never against a seat grab that rejects the surface (checked first: Hyprland would log a refusal per
  key); a Bottom or Background Exclusive layer keeps Hyprland's normal focus, and no window gets the keyboard while an
  Exclusive layer is mapped. Only while the plugin is loaded (the key listener goes with it); nothing allocated, nothing
  logged per key (the common case returns after two reads). On unload, Hyprland's focus surface is set again to the
  Exclusive layer that holds the seat's keyboard after the plugin cleared it (the seat leaves it for an instant), so a new
  keyboard device keeps the keys there without the plugin. stages.sh 8j: a keyboard device that appears under the layer
  after a swap. Decision logic pure: `activeWindowAction`, `pendingFocusAction`, `focusOrigin`, `keyFocusAction`,
  `replacesFrontmost`.
  R13 counter-review #4 of 0.6.3-stages (ST10 clicks, ST23, ST24): Hyprland reports `FOCUS_REASON_CLICK` for every
  refocus at the cursor (`CInputManager::refocus`, also when a layer unmaps with no active window), so a `CLICK` focus
  is a user choice only when a press caused it: the plugin records pointer button presses (its first button listener),
  touch downs and tablet tip/button presses before Hyprland handles them (`recordPress`, `clickFromPress`: a press
  counts while Hyprland handles it; with an Exclusive layer mapped, a press beside every Exclusive layer on a window
  counts for that window's refocus once the layer is gone). Hyprland's own pick while a focus is deferred neither drops
  it nor raises a window of the active stage; the deferred focus goes to the front window of the remembered Desktop's
  active stage (the remembered window, or the one in front now if it went away). Clearing the active window also runs
  `CWindowRuleApplicator::propertiesChanged(RULE_PROP_FOCUS)` and `CInputManager::recheckIdleInhibitorStatus`.
- **FR39** Cursor refresh (Settings › Accessibility › Pointer, ADR-0014; `docs/specs/settings.md` Pointer):
  `hl.plugin.grassfield.cursor_refresh()` (no argument; any argument is ignored and nothing is read from Lua; returns
  `hl.dsp.no_op()`) draws the pointer on screen again at the size Hyprland holds now. The shell calls it after its
  `setcursor <theme> <size>` was answered `ok`: Hyprland 0.56.2's `CCursorManager::changeTheme` loads the theme at the new
  size but leaves the image on screen until a client sets a shape again. The plugin re-applies the image Hyprland shows the
  way `IHyprRenderer::setCursorHidden(false)` does (read from the 0.56.2 binary):
  `IHyprRenderer::setCursorFromName(m_lastCursorData.name, true)` (same name, same shape index, image loaded again from the
  theme at its current size; the pointer position is not touched). Only when the decision (`core/CursorRefresh`, pure) is
  `redraw`: Hyprland renders the pointer (`shouldRenderCursor()`; a forced `setCursorFromName` bypasses Hyprland's hidden
  state, so it is never called while the pointer is hidden), the last image is not a client's own surface
  (`m_lastCursorData.surf` empty: a client surface carries its own image and size, and a client that hid its pointer with
  `wl_pointer.set_cursor` without a surface reads like this on 0.56.2), a named shape is recorded (no guessed default) and
  at least one monitor exists. Otherwise nothing is done (`hidden`, `client-surface`, `no-shape`, `no-output`).
- **FR40** Cursor refresh rate and lifecycle: the first request of a quiet period runs at once; requests within 25 ms of the
  last run are folded into one trailing run when the interval ends (a Hyprland event loop timer), so the last size is
  always drawn and a flood costs at most one run per 25 ms. Log lines through the request log budget: one when the outcome
  or the shape changes and at 1, 10, 100, … runs or folded requests. `cursor-refresh` is advertised when the Lua function
  registered and Hyprland's renderer exists; `PLUGIN_EXIT` removes the timer and the Lua function.
- **FR41** Overview close focus request (`docs/specs/overview.md` "Close focus"): `hl.plugin.grassfield.overview_focus(json)`,
  one Lua string of at most 512 bytes copied out of Lua with non-raising calls, parsed strictly (`core/OverviewFocus`:
  `{"target":"window","address":"0x…"}`, `{"target":"workspace","workspace":N}`, `{"target":"remembered","address":"0x…",
  "workspace":N?}`, `{"target":"none"}`, optional `"id"` 0..2^32-1; addresses 1-16 hex digits, not 0; workspaces 1..2^31-1;
  a field the target does not use, a key given twice or trailing text is refused; unknown keys skipped). A refused payload
  posts outcome `invalid` and changes nothing; a valid one replaces a waiting request and posts `pending`. Request log lines
  share the request log budget.
- **FR42** Overview close focus behaviour: the request waits while Hyprland refuses window focus (its Exclusive-layer list is
  not empty, read only; the shared `deferredfocus::mustWait`), tried from the event loop after every commit of a mapped layer
  surface (commit listeners on each `CLayerShellResource` while a request waits, and on layers that map meanwhile), a layer
  unmap, a keyboard focus change and the session lock, and synchronously before every key; bounded by 1 s (a timer: outcome
  `timeout`). Under the session lock: outcome `refused`, nothing focused. Once Hyprland accepts window focus the target is
  checked again: a named window that is mapped, not hidden, not on a special workspace and on a shown Desktop is focused with
  `CFocusState::fullWindowFocus(w, FOCUS_REASON_DISPATCH_FOCUSWINDOW)` (as `hl.dsp.focus({window = …})` after its Desktop
  switch, without its cursor warp); when Hyprland counts that window focused without the keyboard (its own focus attempt
  under the chrome was refused), `resetWindowFocus()` then the same focus again. A Desktop shown: its front window; not shown:
  `Config::Actions::changeWorkspace(ws)` (exported, the path of `hl.dsp.focus({workspace = …})`; never for the Desktop already
  shown, so `workspace_back_and_forth` cannot apply), then its front window; no window: Hyprland's active window and the
  keyboard cleared (`fullWindowFocus(nullptr)`, then `rawSurfaceFocus(nullptr)` if the keyboard stayed on a released chrome)
  unless an `on_demand` layer holds it, and that monitor focused. Fallback (window gone, minimized, hidden, not shown, Desktop
  missing, focus refused by Hyprland, target `none`): the front window of the remembered Desktop when shown, else of the
  Desktop on Hyprland's focused monitor, else no window. Front window: eligible windows (on the Desktop, mapped, not hidden,
  `acceptsInput()`, not `m_X11ShouldntFocus`) by their last focus since the load (`window.active`), then the stack top down
  (pure `frontOrder`); each candidate Hyprland refuses (a rule) is skipped. A press after the request (pointer button from the
  plugin's first button listener, touch down, tablet tip/button; `deferredfocus::recordPress` on the shared press context)
  beside every Exclusive layer on a window retargets to it; a press while Hyprland accepts window focus, or a `window.active`
  user choice of another window, ends the request (`superseded`). Events: channel `overview-focus` (FR24),
  `{"v":"gfc/1","type":"overview-focus","outcome":"pending|focused|fallback|timeout|refused|superseded|unavailable|invalid",
  "target":"…","id":N}` plus `address`, `workspace`, `reason`. Decision logic pure (`core/OverviewFocus`: `parseRequest`,
  `step`, `judgeWindow`, `plan`, `fallbackSpace`, `frontOrder`, `pressEffect`, `supersedes`, `eventJson`).
- **FR43** Overview close focus lifecycle and sharing: `overview-focus` is advertised when its listeners and the Lua function
  registered. `PLUGIN_EXIT` (before the event throttle stops) ends a waiting request with outcome `unavailable`, removes its
  listeners, commit watches, event-loop callback (`deferredFocus::CLater`) and timer; `start()` resets everything (the library
  may stay mapped, FR23). The deferred-focus core is shared with Stages: `core/DeferredFocus` (focus reasons and origins, press
  records, the refusal gate) and `DeferredFocus.*` (Hyprland's refusal checks, keyboard holder, cursor on an Exclusive layer,
  press context, reason mapping, coalesced event-loop attempt); Stages uses them unchanged (same conditions, order and doLater
  semantics; `gf::stages` keeps aliases).
- **FR44** The fold (setting value `fold`; the default until the drop, FR67, and still what runs where the drop cannot be drawn; ADR-0068 lot 2, replacing the Genie
  "funnel" and its GL mesh): the window folds into a band around its middle in `motion.foldDuration` (220 ms), keeping its
  x and width, the band as tall as the Dock tile; then the band travels to the tile in `motion.foldTravel` (330 ms) and
  fades out over the last fifth of the travel. A restore plays it backwards in `motion.restoreDuration` (450 ms) on the
  enter curve (`motion.curveEnter`, exported to the plugin with `motion.curveExit`; docs/design-system.md section 8). Drawn as
  the shrink is (the snapshot into the frame's box): no custom GL, no output restriction. An animation interrupted by the
  opposite one continues from the state on screen (`core/Minimize.*`).
- **FR45** Effect setting (`windows.dockEffect`, Settings > Desktop & Dock > "Minimized window animation": "Drop" | "Fold" | "Shrink";
  fr « Goutte » | « Repli » | « Rétrécissement »): `hl.plugin.grassfield.config("minimizeEffect", "drop" | "fold" | "shrink" | "fade")`, accepted
  only while `minimize` is available; the feature `minimize-effect` tells the shell the key exists, and `drop` that it takes that
  value (an older plugin is sent `fold`, `Minimized.windowEffect`). The retired `funnel`
  is still taken as the fold from an older shell for one release; a stored `funnel` setting reads as the default, `drop`.
  The shell sends `fade` while `accessibility.reduceMotion` is on: the snapshot fades out (minimize) or in (restore) at
  the window's own place in 100 ms (`motion.reducedMax`), linearly. Default before any push: `drop`. A change applies to
  the next animation. Shift held on any keyboard when an animation starts plays it 10 times slower, for every effect.
- **FR46** Retired with the Genie (ADR-0068 lot 2): the fold needs no custom pass element.
- **FR67** The drop (setting value `drop`, the default; cahier des charges R-4.3.1, ADR-0126; see "The drop"): a window goes to its Dock tile
  as a drop of Mist in `motion.dropIn` (300 ms) and comes out of it in `motion.dropOut` (350 ms), at a restore and when its launch was
  announced from a tile (`sprout`). One path is walked both ways, so an animation interrupted by the opposite one continues from the
  shape on screen. Two frames in a row of 50 ms or more end it at once. The fold runs where the drop cannot be drawn.
- **FR47** Window tiling by dragging (macOS 15+, owner request 2026-10-22): during a titlebar drag (the plugin's own
  move, FR6/FR8) the pointer within `kEdge` (4 px) of a FREE left or right edge of an output tiles the window into that
  half of the output's free area (`logicalBoxMinusReserved`: the menu bar and the Dock left out); also within
  `kCorner` (96 px) of the output's top or bottom, into that quarter; the pointer on the menu bar strip (the output's
  top reserved area) fills the free area. An edge shared with another output never tiles (the drag moves the window
  over). Not for full-screen, maximized, pinned or tiled-by-layout windows. Pure logic `core/Tiling.*`
  (`placeForPointer`, `surfaceFor`), unit tests `TilingDrag.*`, `TilingPlace.*`. Since tiling step 2
  (`docs/specs/tiling.md` TL16-TL20): Hyprland's own move (an app's toolbar drag, Super+drag) tiles the same way, a tiled
  window it drags away takes back its size from before (the drag ended and begun again), Alt held gives the nearest half,
  quarter or fill anywhere (`dragPlace`), the titlebar drag snaps like Hyprland's move away from a place, and a
  double-click on a resize border extends that side (with Alt the opposite one too; Alt on a corner fills).
- **FR48** Preview: while the release would tile, the place's frame (titlebar included) is drawn under the dragged window
  and over the windows behind it (the titlebar decoration's DECORATION_LAYER_UNDER pass) as the **blurred material**
  (owner decision D-8, macOS's frosted pane; audit UX-07 / GF-027): an edge of `kTilePreviewRim` px in the appearance's
  rim colour, and inside it Hyprland's own blur of what is behind (`CRectPassElement` with `blur`, live, not xray: the
  windows behind count) under the appearance's material tint (tokens `titlebar.previewTint*`, `previewRim*`, FR53),
  corners at the window's rounding. Since tiling step 2 the place shows after the pointer rested on it for
  `tiling.previewDelay` (at once with Alt, TL17), and Hyprland's moves draw the same preview through the window's
  decoration, also under a client-chrome window whose bar is hidden. One blurred element, drawn only while a drag has a place; with Hyprland's blur
  disabled in the config the tint is drawn alone. Old and new frames are damaged when the place changes and when the
  gesture ends or is cancelled. Measured by `tests/compositor/tiling.sh` (a pattern window behind the preview keeps under
  30 % of its detail; an alpha-only pane keeps about 55 %).
- **FR49** Placement: the release sets the surface box (`setTargetGeom`) to `surfaceFor(place)`: margins `kMargin` (8)
  around and between the tiles when "Tiled windows have margins" is on, the titlebar (`kTitlebarHeight`) inside the
  frame below the menu bar. The box from before the FIRST tiling is remembered (per window, forgotten when the window
  goes, on unload); a later drag of a tiled window gives that size back under the pointer at the same relative place
  (like the un-zoom, `unzoomedDragBox`). `hl.plugin.grassfield.tile(address, place)` places a window the same way for
  the Window menu (Fill, Center, Move & Resize: halves, quarters) and the keys Super+Ctrl+arrows; place `previous`
  returns to the remembered box (Return to Previous Size, Super+Ctrl+R; centred on the window's output now when the old box lies off every output). The output is the one under the window's middle (Hyprland does not see the plugin's own drags, R13; since tiling step 1 the end of such a drag, and a tile onto another output, give the window the Desktop of the output under its middle, as Hyprland's own move does, tiling.md TL21). Since tiling step 1 (`docs/specs/tiling.md` TL1-TL15) every placement uses the work area read at that moment (Stages strip column left out), edges on the output's device-pixel grid, the window's limits, a half beside a tiled neighbour, and a tile record per window that follows the TL10 state machine (a user resize through Hyprland keeps it; a move, an app's own configure or a keyboard move ends it); `hl.plugin.grassfield.arrange(json)` fills a layout of the catalogue (TL6) and `hyprctl grassfield-tiling` returns the records. Since tiling step 3 (TL22-TL26) the pointer resting on a window's zoom
  light (the titlebar's, or a Grassfield app's own at its token place) for `tiling.hoverDelay` posts `tile-hover` (enter,
  then leave; no light counts while the session is locked, while an Exclusive layer other than the shell's popups is mapped
  or while a Top or Overlay layer covers the pointer), `hl.plugin.grassfield.tile_popover(address)` posts it as `open` for the keyboard, and
  `hl.plugin.grassfield.move_to(address, output)` moves a window onto another output (a tiled one into the same tile
  there; refused while locked). Since tiling step 6a (TL33) `hl.plugin.grassfield.split(address, side)` makes a Split View
  Desktop (the next free workspace id on the window's output, shown; the window in that half of the whole output) and
  `hl.plugin.grassfield.unsplit(address)` sends a member back to the Desktop it came from, into its tile there when its zone
  is free (both refused while locked); the plugin keeps each Split View Desktop's members (whatever their state), fills the
  one left, ends one without a member (at the unlock when locked), and refuses the tiling of a member; the zoom light of a
  member leaves the Split View, and a member's lights are those of full screen (its minimize light grey and inert, ADR-0036
  D56). `split` and a pick into a Split View's other half refuse a window whose minimum size does not fit that half; the
  `tile-hover` event says it (`splittable`, D57) and the state reply lists such windows (`unfit`, D57 amended); a window of
  fixed size posts no `tile-hover` and `tile_popover` is refused for it, the reply listing it (`fixed`, tiling.md TL24,
  ADR-0040 step 1b). Step 6b: a
  double-click on the separator (the shared edge between the two members) puts both back to equal halves (D60); a member
  dragged by its titlebar swaps halves with the other when released over it, else goes back in its half (D59). Step 6c:
  after an output goes away, a floating window left off every output (Hyprland moves only the removed output's Desktops)
  comes back centred on the work area of its Desktop's output at its size (D67; not a full-screen, Stages strip or
  minimized window; one INFO line each), and the revealed titlebar of a full-screen window posts `titlebar-reveal` (P6,
  D65). Step 6d: `unsplit(address[, how])` also takes Make Window Full Screen ("fullscreen": home, then full screen there)
  and Replace Tiled Window ("replace": home without showing it, the other member waiting again with the suggestion of the
  vacated half from that Desktop's windows but the one replaced; refused with one member), feature `tiling-split-rows`
  (D71). Step 6e: a member's titlebar is away and no band is kept above it (D73, feature `tiling-split-titles`); the pointer
  at the top edge over its half reveals that half's bar (P6, per half, the other half's coming across the band, the gap
  between the halves the revealed bar's own, D74), and a left press on the revealed bar away from its lights drags the
  member, hanging below its bar (D75: swap over the other half, else back in its half; another press, a pointer device
  gone, the lock or the unload ends it). A window that leaves a Split View any way gets its titlebar band below the menu
  bar (D73 amended). Untrusted: fixed-size strings, the address
  compared with live windows, the place and the side from fixed lists, the output name checked and compared with the live
  outputs.
- **FR50** Settings (macOS Desktop & Dock > Windows, all on by default; tiling.md TL32): `windows.tilingEdges` ("Drag
  windows to left or right edge of screen to tile"), `windows.tilingMenuBar` ("Drag windows to menu bar to fill screen"),
  `windows.tilingOptionDrag` ("Hold Alt key while dragging windows to tile"), `windows.tilingMargins` ("Tiled windows have
  margins"), pushed with `hl.plugin.grassfield.config("tilingEdges" | "tilingMenuBar" | "tilingOptionDrag" |
  "tilingMargins", "true" | "false")` once the plugin advertises `window-tiling`; `windows.tilingLayouts` ("Show layouts
  when hovering over the green button": off, the hover tracker posts no `enter`; `tile_popover` still posts `open`) with
  `tile-hover`, and `windows.tilingSuggestions` ("Suggest windows to fill the rest of a layout": off, an arrangement keeps
  no suggestion and the pending one is dropped) with `tiling-layouts`; core `tiling::switchOf` maps the keys.
  `windows.tilingGroups` ("Bring tile groups forward together") is the shell's alone (ADR-0036 D38). Without the plugin
  (C2) the shell shows no tiling items and the keys do nothing; drags move windows as Hyprland does.
- **FR56** A window's titlebar never goes under the menu bar (macOS; owner report from the 1.0.0-rc1 real session:
  Chromium dragged up until its tab strip was under the menu bar could not be grabbed again). For floating windows (not
  full screen or zoomed), on every output, with the plugin's titlebar (a 32 px band above the surface) or the app's own
  (client chrome, ADR-0015: no band, the surface top): the frame's top is held at the bottom of the menu bar strip (the
  output's top reserved area) of the output the frame's top edge is on (the one sharing most of its width when the edge
  crosses several; when the edge is on no output, above the outputs or in a gap between them, the nearest output below it
  that shares some of its width; the output under the pointer only when neither exists), so a window can always be
  grabbed again. The top edge decides, not the pointer: a SUPER+drag (`config/hypr/grassfield/bindings.lua`) or a resize
  grips the window anywhere (review of e0a3734: with the output under the pointer, a window sitting correctly on an upper
  output was moved onto the lower one, or cut, at the release). Only the top is held: a window may hang off the sides or
  the bottom. A titlebar drag by the plugin holds it at every step (the window stops at the menu bar while the pointer
  goes on, and follows it again on the way down); a pointer on the menu bar still tiles to fill (FR47). Hyprland's own
  interactive move and resize (an app's `xdg_toplevel.move`/`resize`, a mouse binding) have no hook during the drag: the
  release of the button that ends one (seen before Hyprland handles it) schedules one callback after Hyprland ended the
  drag, which moves the window down (a move) or stops its top edge at the menu bar, the bottom edge kept (a resize that
  moved the top edge: the window's box at the drag's first motion, recorded by the plugin's motion listener, is compared
  with the box at the end; a resize from the bottom or a side edge, or one never seen moving, is left alone). Hyprland's
  drag itself is left alone. Since the 1.0.0-rc6 report ("the window stuck on the menu bar is still there"), the cases
  the drags did not cover, measured in nested: a window moved to a Desktop of another output (the Overview, a key: Hyprland's
  move to a workspace) that does not fit that output's work area keeps it inside the output and bottom-aligned, its
  titlebar under the menu bar (a filled window from a 1440 x 900 output onto a 1536 x 864 one: titlebar top at y 3, menu
  bar bottom 24); it is now made to fit and held below the menu bar once Hyprland placed it (tiling.md TL21); so is a
  window dropped where its tile was refused (the clamp had left it to the tile); and when the shell's menu bar maps on an
  output (the session's start, the shell back after a restart) every window placed while it was away and now under it goes
  below it (`layer.opened` of `grassfield-menubar`, read after events). And an app whose least height grows once its window is
  open (GTK 4 says it after its first size; visual audit of January 2027, VQ-032): Hyprland makes the window that tall round its
  middle, so on a 1366 x 768 screen its titlebar went 38 px under the menu bar's bottom, out of reach; the window is held below the
  menu bar once it was resized (`ClientChrome.cpp` `onLeastHeight`, `gf::tiler::holdGrown`), its foot past the screen's if it must:
  its titlebar is what moves and closes it. An app that says it at its map (GTK 3) is made smaller than it by the placement
  (`placement.lua` `fit` does not know it), and Hyprland gives the height back round the middle at the app's next commit: 733 px fitted
  to 659 opened at y -7, its header bar under the menu bar (VQ-042). The window is given the height its app asks from the top before that
  (`withLeastHeight`), and is held again when Hyprland, which counts the top of the app's shadow in that height, makes it taller once more
  (`grewToLeast`). Not covered: windows placed by keyboard moves or
  resizes (they never reach the clamp), and an X11 app that places itself under the bar after it mapped (placement.lua's
  `fit` holds it at map). Pure:
  `core/TopClamp.*` (`tests/TopClampTest.cpp`); glue `TopClamp.*`; nested `tests/compositor/top_clamp.sh`. Without the
  plugin (C2) nothing holds the top: Hyprland's behaviour.
- **FR51** Pointer focus on the shell's layers (feature `layer-pointer`, plugin 0.12.0-pointer; integrator finding 2026-10-22,
  `docs/specs/menubar.md` "Known limitations": a click with no pointer motion since a bar menu opened reached no surface).
  Cause (Hyprland 0.56.2, measured, and read from the binary): when a layer surface takes the keyboard (`CLayerSurface::onMap`
  for a layer mapped Exclusive, or OnDemand while the pointer is not constrained; `CLayerSurface::onCommit` when a mapped
  layer becomes so) Hyprland releases the held buttons, gives it the keyboard and gives it the pointer focus at once with the
  surface-local position cursor - (layer `m_geometry` + monitor `m_position`). The layer geometry is already in layout
  coordinates, so on an output that is not at the layout origin the monitor offset counts twice: on GF-REF (x = 1440 in the
  nested session) the menu overlay was told the pointer at x - 1440. `CInputManager::mouseMoveUnified` skips the rest of its
  work while the cursor's floored position is unchanged, so until the pointer moved by a whole pixel a click was delivered
  there, outside the overlay. On WAYLAND-1 (at 0,0) the same clicks worked without the plugin (measured). A layer that maps
  without taking the keyboard gets no pointer focus at map (read from the binary, not measured): the surface below keeps it.
  Behaviour: when a layer surface whose namespace is `grassfield-` followed by a non-empty name maps (event bus
  `layer.opened`) or gets the seat keyboard (`input.keyboard.focus` on the layer surface itself, not a popup), the plugin
  re-runs Hyprland's pointer focus logic at the cursor (`CInputManager::simulateMouseMovement`, which shifts Hyprland's last
  floored cursor position by one pixel and runs `mouseMoveUnified`, then `CSeatManager::sendPointerFrame`): the surface
  under the cursor gets `wl_pointer.enter`/`motion` at its right position, exactly what one pixel of motion does (Hyprland's
  rules apply: constraints, the lock, `follow_mouse`, blocked Stages windows). It runs once per burst, from Hyprland's event
  loop (both events come before Hyprland sets the miscomputed focus). While a button is held (a menu opens on the press and
  maps while the button is down; Hyprland keeps the pressed surface) it waits for the release and runs from the event loop
  after Hyprland handled it; without a pointer device it runs before the next press (the plugin's first button listener,
  before Hyprland handles that press; also a press read in the same event loop pass as the map). Other clients' layers and
  every other path are untouched; no event or button is ever cancelled. Unmaps need nothing: `CLayerSurface::onUnmap`
  already calls `simulateMouseMovement` (read from the binary; measured: a click without motion after the menu closed
  reaches the window under the pointer, with and without the plugin). Decision logic pure (`core/LayerPointer.*`:
  `isGrassfieldNamespace`, `CRefreshState`). Only a keyboard that MOVES to a Grassfield layer counts, and what a refresh
  itself causes is never a new reason: Hyprland sets the keyboard focus again on the on-demand layer under the cursor (the
  desktop icons) on every refresh, and counting that looped for ever (stages.sh on 2026-10-23: 10 million refreshes after a
  press on the desktop, the nested compositor stopped answering IPC, its log grew to 3.3 GB). A backstop bounds the
  event loop's refreshes to 20 a second: over it the refresh stays owed and its attempt runs again from an event-loop timer
  when the second is over (`attemptAt` → `Defer`; logged at the 1st, 10th, ... deferral). It is never dropped (a dropped
  refresh left the next press at the stale position, reviewer 2026-10-23), and a press is never deferred (the user's,
  it cannot loop). `beginRefresh`/`endRefresh` wrap Hyprland's code in a scope guard.
  **A window that opens** (VQ-064, 2027-01-02; Hyprland 0.57.2, measured with `WAYLAND_DEBUG` and gdb in a virtual machine) took a pointer
  that is elsewhere, two ways, both inside `CWindow::mapWindow`. The raise of the window that becomes active
  (`config/hypr/grassfield/stacking.lua`) runs `CInputManager::simulateMouseMovement`, which looks for what is under the cursor while the
  new window's animated position is still 0,0: a window whose size covers that point is found there. And `mapWindow` ends with
  `sendMotionEventsToFocused`, which gives the pointer of any other window to the one that has just taken the keyboard, wherever the
  cursor is. Nothing looks again until the pointer moves. Settings, opened from the keyboard with the pointer resting on the desktop at
  (24, 540), kept a row of its sidebar hovered, and a click on the desktop without motion was delivered to the new window (over another
  window Hyprland refocuses before it gives the click; over a layer it does not). The plugin listens to `window.openLate` (any client) and
  refreshes the pointer alone (`CInputManager::refocusPointer`, which never moves the keyboard; `HyprCompat.hpp refocusPointerOnly`), with
  the same rules: once per burst, after the release of a held button, before the next press, within the same budget; never while an
  app holds the pointer. A shell layer among the reasons makes it the whole refresh above. Hyprland 0.56 has no refresh of the pointer
  alone, and the whole one would hand the keyboard of the new window to an on-demand layer under the cursor (the desktop's icons): on 0.56
  nothing changes.
- **FR52** `layer-pointer` (no verb; the shell needs no change) is advertised when its two listeners registered, after
  `window-tiling` in the list. `PLUGIN_EXIT` removes the listeners, the scheduled event-loop callback
  (`deferredFocus::CLater`) and the budget timer before `dlclose`; `start()` resets the state (the library may stay mapped, FR23). One DEBUG log
  line at the 1st, 10th, 100th, ... refresh (request log budget, FR24).
- **FR53** The chrome follows the appearance (audit UX-06; feature `appearance`, advertised with `config`): the shell pushes
  `hl.plugin.grassfield.config("appearance", "dark" | "light")` (the appearance it shows, `Appearance.dark`) after each
  capabilities event and when it changes; the plugin draws every titlebar (bar, title, grey lights of inactive windows)
  and the tiling preview (FR48) in that appearance's palette and redraws them at once (the title textures are rebuilt).
  The colours are design tokens: `ui/tokens/tokens.json` group `titlebar` (both appearances), generated by
  `ui/tools/gen-tokens.py` into `compositor/src/core/ThemeTokens.hpp` (`--check` fails on a stale header, run by `just
  check-shell`), read by `core/Theme.hpp titlebarPalette`. Until the shell pushes it the appearance is dark (Grassfield's
  default); an older shell never sends the key, an older plugin rejects it (the shell sends it only with the feature).
- **FR58** A browser tab torn off moves with the pointer (URR-030; ADR-0036 amendment 2026-11-08; feature `toplevel-drag`, no
  verb): the plugin serves `xdg_toplevel_drag_manager_v1` version 1 (wayland-protocols staging), the protocol Chromium and
  Google Chrome use to move the window a dragged tab carries. While the tab's drag and drop runs, an attached window follows
  the pointer as a floating move (a window mapped while attached at the pointer minus the client's offset; one mapped already
  without jumping; a tiled one at its size from before, TL16), snaps away from a tiling place (TL19) and keeps its top below
  the menu bar (FR56); it is never the drag's target, so the tab can drop back into another window's tab strip; the tiling
  preview shows as for any drag (TL17), and a drag ended by the release tiles the place shown or leaves the window where it
  is, on that output's Desktop; Escape (a cancel without the release) only removes the preview. Protocol errors: only
  `invalid_source` (a second object for one source, a source passed to `set_selection`), which rests on the client's own
  resources. Never `toplevel_attached` nor `ongoing_drag`: they would rest on the drag's state as the plugin infers it from
  the events it sees, and a protocol error disconnects the whole client (audit 2026-11-30, 1.2: Hyprland 0.56.2 ended a drag
  with `dnd_finished` alone, Chromium destroyed its object, the plugin answered `ongoing_drag` and every Chromium window
  closed). A second `attach` replaces the first (that window detached as at an unmap); the client's `destroy` during the drag
  ends it for the window (no tile without the release) and releases the object; no pointer motion is held back once the drag
  ended, seen or not, nor more than 2 s after the release when the drop's target does not finish (stability audit of
  2026-12-30, ST-P02; core `kReleasedWaitMs`, `releaseWaitOver`: a client that hangs kept Hyprland's drag, and every pointer
  motion held back, for as long as it hung; the drag itself still ends as a drop whenever Hyprland ends it). One client holds
  at most 16 live objects and 16 bindings of the manager (ST-P03, core `kObjectLimit`): past that it gets inert ones (240,
  then `wl_client_post_no_memory`), as after an unload. Mechanism and limits: "Toplevel drag (xdg_toplevel_drag_v1)" below.
- **FR60** Monitor reapply (audit 2026-11-30, 2.1-2.3; feature `monitor-reapply`, verb `monitors_reapply`): the shell can ask
  for a monitor's rule to be applied again in full (mode, position, scale, a modeset) and its output really turned on again,
  as Hyprland does itself at its return from another VT, also when the recorded rule already "matches" and when Hyprland
  believes the output on while its DPMS-on commit failed; an output whose DRM side is still disabled although Hyprland has it
  on (a lost CRTC) first has its DRM device re-check its outputs and CRTCs, as at a hotplug. An unknown name does nothing,
  never every monitor. Contract: "Monitor reapply" below.
- **FR61** One instance per Hyprland (audit 2026-11-30, G5): a second copy of the plugin loaded from another path (the
  packaged build and the user's rebuild, a dev build loaded by hand) while one is active refuses itself in `PLUGIN_INIT`
  before anything is hooked: it logs the path of the active one, shows the translated notice "already loaded" (core
  `Notices`), and its description ends with `[inactive: already loaded]`. Each instance answers the exported
  `grassfield_compositor_active()` (1 while active); a build without it is judged by its description (`[inactive`), so an
  inactive copy (ABI mismatch, refused duplicate) never blocks the next one (core `Instances.*`). Hyprland 0.56.2 itself
  refuses the same path twice.
- **FR62** Monitor presented (audit 2026-11-30, 2.1; feature `monitor-presented`, `hyprctl grassfield-presented`): per
  monitor, whether its output presented a frame since its last DPMS change, mode change, connection or reapply; a boolean
  per monitor and nothing else, answered while the session is locked too. The security process's display check uses it to
  tell a monitor Hyprland lists on, at its size, whose DPMS-on or modeset commit failed (black). Contract: "Monitor
  presented" below.
- **FR63** Keys held (ADR-0097): while the seat's keyboard has the xkb option `grassfield:sticky_keys`, the plugin posts `keys-held`
  when the modifiers that hold for the next key (xkb's latched ones) or until they are pressed again (locked) change: Shift, Control,
  Alt, Super and AltGr, never Caps Lock or Num Lock. Looked at from the event loop after a key, after the
  keyboard's own modifiers signal (an input method's keyboard sends them after the key) and after the configuration is read; it
  reads the keyboard's modifiers, never which key was pressed. Without the option nothing runs; the bar shows it (`StickyKeys.qml`).
- **FR64** The places of the clicks (ADR-0066 slice D1, ADR-0079 section 5; feature `pointer-clicks`, config `pointerClicks`): while the
  shell asks for it, each press of a pointer button posts `pointer-click` `{x, y}`, the pointer's place in layout coordinates. Places
  only: never a key, nor which button or window; a release and a motion say nothing. Off at load and at unload, silent while
  the session is locked (an undecidable lock counts as locked), and bounded (8 at once, then one per 50 ms; the rest is
  dropped). Observed in the plugin's first pointer button listener, before anything may cancel the press, and never cancelled.
  Code: `PresentationPointer.*` (glue), `core/PointerClicks.*` (when, how many, the place).
- **FR65** A shake of the pointer (ADR-0079 section 5; feature `pointer-shake`, config `pointerShake`): while the shell asks for it, a
  shake posts `pointer-shake` `{x, y}`, the pointer's place then. A shake is five strokes in a row, back and forth on one axis, each of
  100 px or more, within a second; a stroke ends when the pointer comes back by 12 px. Nothing counts while a button is held (a
  drawing, a selection, a drag, also one the plugin holds itself) or while the session is locked, and the next shake is told 1.5 s
  later at the earliest. The state is a few numbers per axis: no path is kept, none is sent. Off at load and at unload. Read in
  the plugin's pointer motion listener. Code: `PresentationPointer.*` (glue), `core/PointerShake.*` (the shake).
- **FR66** Capture pointer (verb `capture_pointer`, core/CapturePointer.hpp): while the shell arms it and a capture toolbar
  surface (layer `grassfield-capture`) is mapped, the pointer is `grassfield-camera` of the cursor theme, set with Hyprland's
  shape override at its lowest group (Hyprland's own drags still change it while they last). Disarmed by `false`, by the
  close of a toolbar surface (a shell that quits with it armed never leaves it on) and by unload. A theme without the shape
  (a custom-colour theme built before) shows Hyprland's default arrow.

## Acceptance criteria (each mapped to a test or scenario; level L0/L1/L2)

| FR | Test / scenario | Level | S2 result |
|---|---|---|---|
| FR1 | Code review of `PLUGIN_INIT`; scripted mismatch test (C2) | L0 / L1 | match path verified (log); mismatch path NOT VERIFIED |
| FR2 | nested: open foot → screenshot | L1 | verified (floating); tiled/full-screen hiding NOT VERIFIED |
| FR3 | unit `ContentCornerPatch.*`; nested `tests/compositor/chrome.sh` (junction count, 4x corner crops) | L0 / L1 | 2026-10-22, Hyprland 0.56.2: pixels of the cut top corners that differ from the content 0 / 0 for foot (radius 12) and Settings (radius 26); before the content-texture corners 21 and 98 per corner (`.dev/chrome/run-20261022-101750` vs `run-20261022-133902`) |
| FR4 | unit `TitlebarLayout.*`, `ButtonGroup.*`, `CapsuleLook.*`, `HorizonLine.*`, `AccentColors.*`, `Theme.*`, `ClientChromeTokens.*`; nested `tests/compositor/chrome.sh` (the capsule's box, place and tones; `tests/compositor/capsule_look.sh` holds what is expected, from the tokens) | L0 / L1 | 2026-12-26, Hyprland 0.57.2: `chrome.sh` PASS. One capsule of 72 x 26 at 4 px of the bar's side and middle, its symbols in the middle of their buttons (23 px apart), fill and outline the ink's shares over the bar, in the dark and the light appearance, with the controls on the right too; the bar 1 row of rim and 31 of its colour; Settings' own capsule 13 px from its corner |
| FR4b | unit `ButtonGroup.*`, `GlyphSize.*`, `GlyphMask.*`; nested `tests/compositor/chrome.sh` | L0 / L1 | 2026-12-26: the three symbols always shown; under the pointer the capsule takes the accent's tint, close is Terre with a white symbol, zoom the accent with its text colour; on the capsule's edge the tint and no disc |
| FR4c | unit `LightColor.*`; nested `tests/compositor/chrome.sh` | L0 / L1 | 2026-12-26: a window that is not active keeps the outline, no fill, and dimmed symbols; the pointer on its capsule gives it the look of an active one |
| FR5 | unit `TitlebarLayout.Title*`; screenshot with long and short titles | L0 / L1 | verified |
| FR6 | nested: virtual pointer clicks on close / zoom / minimize; press on close + release elsewhere; `tests/compositor/minimize.sh` | L1 | verified (close closed the window; zoom toggled `fullscreen` 0↔1; cancel kept the window). Minimize (2026-10-17): the button posted `minimize-request`, the shell answered with `hl.plugin.grassfield.minimize`, the window went to `special:minimized` (see FR14) |
| FR7 | nested: virtual pointer drag, window position before/after; abandoned drag (pointer tool exits after `down drag`, its device is destroyed) then move and click elsewhere with a new pointer | L1 | verified: press (500,186) → release (600,286) moved the window (370,200) → (470,300), cursor not warped. Abandoned drag (2026-10-17): before the fix the window followed the unpressed pointer and jumped to the next click; after it the window stays where the drag left it, the next click lands on the desktop, log `titlebar gesture cancelled: no button held or a pointer device went away` |
| FR8 | unit `ClickTracker.*`, `DragThreshold.*`, `UnzoomedDragBox.*`; nested `tests/compositor/zoom_restore.sh`, `tests/compositor/double_click_setting.sh` | L0 / L1 | Setting (2026-10-17, `double_click_setting.sh` PASS): `minimize` → window on `special:minimized`, `none` → geometry and mode unchanged, `zoom` → maximize then restore 700×500 at (610,264). Zoom: verified: `fullscreen` 0 → 1, titlebar kept on the maximized window. Restore by double-click on the maximized bar (2026-10-17): before the fix `fullscreen` 1 → 0 but the window kept the maximized box (1920×980 at the work-area origin) because the first click started a titlebar move whose release wrote the maximized box into the floating geometry (a single click on the maximized bar followed by the zoom button did the same); after the fix (no geometry write below the drag threshold; a drag on a maximized window un-zooms it under the pointer) double-click restores 700×500 at (2050,264), the original place; click + zoom button restores it too; a drag on the maximized bar from 25 % of its width to (1000,400) on GF-REF un-zoomed the window to 700×500 with its surface at (2265,414): pointer at 25 % of the width, 14 px above the surface (on the titlebar); a normal drag moves by exactly (+100,+150). Scenario: `tests/compositor/zoom_restore.sh` |
| FR9 | spike `spikes/s2-ipc/shell.qml` (Quickshell `rawEvent`); unit `Protocol.OnlyRegisteredFeaturesAreAdvertised`; shell log | L0 / L1 | verified for `hello`; 2026-10-17 shell log `compositor plugin present, features: decorations,minimize,config`; load-time event not observable |
| FR10 | `hyprctl grassfield` against the nested instance | L1 | verified: `{"v":"gfc/1","type":"capabilities","features":["decorations","minimize","config"]}` (2026-10-17) |
| FR11 | code review; `clang-tidy` (Q1); C1 soak `tests/compositor/soak.sh` | L0 / L1 | see "Performance (gates affected)" |
| FR12 | `just plugin-unload` (needs `scripts/nestctl`); nested shutdown (SIGTERM → `CCompositor::cleanup` → `unloadAllPlugins` → `PLUGIN_EXIT`, then dlclose, then windows destroyed) with windows on `special:hidden` | L1 | runtime `hyprctl plugin unload` NOT VERIFIED (no `scripts/nestctl`); shutdown with 2 windows on `special:hidden`: log `[grassfield] grassfield-compositor unloaded`, `Hyprland has reached the end.`, no core dump. Hidden (`isHidden()`) / unmapped-window path: code inspection only |
| FR13 | unit `PointerGesture.*`; nested `tests/compositor/input_consistency.sh` (two mouse-reporting foot windows: fast titlebar drag and close-button press moved away on C, then a click inside B) | L0 / L1 | 2026-10-17, 3 rounds (6 gestures): before the fix (releases cancelled on the bus) FAIL, exit 1: all 6 clicks inside B were delivered to C at its edge (`[<0;1;1M`/`m`), B got none; after the fix PASS, exit 0: B got all 6 clicks (`[<0;13;8M`/`m`), C got no button event, 2 seat warnings `sendButton release on a non-pressed button` (the dropped releases). Also after the fix: double-click maximize, zoom-button restore, drag (+140,+150 exact), close press moved away (window kept), close click (closed) |
| FR14 | unit `MinimizeAddress.*`, `MinimizeTarget.*`, `MinimizeGeometry.*`, `MinimizeEasing.*`, `MinimizeFrames.*`, `MinimizeSnapshot.*`; nested `tests/compositor/minimize.sh` | L0 / L1 | 2026-10-17, `minimize.sh 20` PASS exit 0 (run `.dev/minimize/run-20261017-065654`): titlebar button → `minimized` event, window on `special:minimized`, Dock tile appeared (the Trash moved exactly one slot right: 0 px differ; the new slot differs from the Trash by 421/2304 px); move → `minimized` event 368 ms (animated); a capture during the animation shows the window at ≈90 % size moving toward the target (`minimize-frames.png`). Earlier back-to-back captures (`.dev/shots/minimize-burst.png`) show the shrink across 3 frames. Without a valid rectangle (the shell's Dock target outside the current monitor layout after the nested WAYLAND-1 window was resized) the move → event time is ≈0 ms: minimized without animation, as specified |
| FR15 | same | L0 / L1 | same run: click on the Dock tile → `restored` event 395 ms after the move back (animated), window back at 700×500 (610,264) on workspace 2 and focused (`activewindow`); captures during the animation (`restore-frames.png`, `.dev/shots/restore-burst.png`) show it growing from the target. Rapid repetition: 20 minimize + restore rounds, every 4th restore clicked 120 ms after the minimize click: 0 missing events, final geometry unchanged; a second run of 60 rounds on a fresh instance: PASS (22 + 26 of them animated before the nested WAYLAND-1 window was resized, the rest without animation) |
| FR16 | unit `Protocol.ConfigAllowlist`, `tst_minimized` `configCall`; nested `double_click_setting.sh` | L0 / L1 | 2026-10-17 PASS (see FR8). Push after the handshake: before the fix the shell's first push was skipped (`features` is assigned before `pluginPresent`, so `has("config")` was still false); after it the shell logs `compositor setting titlebarDoubleClick = minimize` right before `plugin present` and a fresh plugin honored it |
| FR18 | `hyprctl grassfield`; plugin log; `WAYLAND_DEBUG` of clients (`tests/compositor/appmenu.sh`) | L1 | 2026-10-17 verified: features `["decorations","minimize","config","appmenu"]`; log `appmenu: org_kde_kwin_appmenu_manager version 2 advertised`; Qt and Chromium see `wl_registry.global(69, "org_kde_kwin_appmenu_manager", 2)` and bind version 1; the edge-case client binds version 2 and releases the manager without error |
| FR19 | unit `AppmenuBusName.*`, `AppmenuObjectPath.*`, `AppmenuAddress.*`, `Protocol.AppmenuJson*`; nested `appmenu.sh edge-cases` | L0 / L1 | 2026-10-17 verified: 15 invalid requests (empty, missing parts, space, `..`, leading number, `:1`, Latin-1 byte, relative path, `//`, trailing `/`, `-` in a path, JSON-breaking quotes, 299-byte name and path) ignored, client still connected (roundtrip without error), no event |
| FR20 | unit `AppmenuRegistry.*`; nested `appmenu.sh qt-registrar`, `chromium` | L0 / L1 | 2026-10-17 verified: Qt sent `set_address(":1.1", "/MenuBar/1")`, released it, then `set_address(":1.1", "/MenuBar/2")`, both before map; the plugin posted one event right after `openwindow` with `/MenuBar/2`; Chromium's second window (File > New window clicked through DBusMenu) got its own event (`/com/canonical/menu/3`); focus path verified in run `run-20261017-113205` (`activewindowv2` → appmenu event, empty strings for an unregistered window) |
| FR21 | unit `AppmenuRegistry.*`; nested `appmenu.sh` | L0 / L1 | 2026-10-17 verified: File > Quit through DBusMenu → `closewindow` then the clear event (same address, empty strings); killed apps (all variants) → clear event |
| FR22 | nested `appmenu.sh qt-registrar` (Quickshell `Hyprland.dispatch`, `tests/compositor/appmenu-reemit/`) | L1 | 2026-10-17 verified: three calls (the window, `"0xnot-hex"`, `"0x1"`) → exactly one event, for the window; log `appmenu: rejected: invalid window address`, `appmenu: no mapped window 1 (or appmenu inactive)` |
| FR23 | nested shutdown with live appmenu clients (`scripts/dev/nested-down.sh`); code review | L1 | 2026-10-17 shutdown verified: `appmenu: global and 5 client object(s) destroyed (shutdown)`, `Hyprland has reached the end.`, no core dump; runtime unload NOT VERIFIED (no `scripts/nestctl`) |
| FR24 | unit `TokenBucket.*`, `EventThrottle.*`, `LogLimiter.*`, `LogMilestone.*` (timer simulated, time injected); nested `tests/compositor/event_flood.sh` (`appmenu-client --spam N`: a mapped window, N valid set_address on one object in one burst, last path `/MenuBar/final`; one Lua dispatch with 1000 `hello()` + 1000 `appmenu(<window>)`; after each flood a foot window with its own app id must become the menu bar's window, `qs ipc call menubar bridgeState`) | L0 / L1 | 2026-10-17. Before the fix (plugin at 6791eea, run `.dev/event-flood/run-20261017-174942`, exit 1): 200 requests → 200 `appmenu` events; the Lua flood → 491 `capabilities` + 490 `appmenu` events (and 491 `config` pushes back from the shell), `Socket2 fd 52 overflowed event queue, removing` (the shell) and `fd 87` (the test's socat), the shell's menu bar stuck on an old window, 202 plugin log lines. After (run `.dev/event-flood/run-20261017-185707`, exit 0): 200 requests → 2 events (`/MenuBar/1`, then `/MenuBar/final`), 25000 requests (sent in 83 ms) → 3 events ending with `/MenuBar/final`; Lua flood → 2 `capabilities` + 2 `appmenu`; no overflow line, no shell event socket error, the shell showed each new foot window; 14 plugin log lines for 25200 requests + 2000 Lua calls |
| FR25 | unit `OverviewRequest.*`, `OverviewEvents.Json`; nested `overview.sh` check "invalid" | L0 / L1 | 2026-10-18 verified: 6 malformed payloads (missing fields, bad address, duration 99999, not JSON, 1e999, a number instead of a string) → `"reason":"invalid"`, state unchanged (`closed`), Hyprland alive; one Lua dispatch with 500 open/close pairs → 2 overview events posted, socket2 subscriber still connected, final state `closed`, windows at their place (run `run-20261018-003207`) |
| FR26 | unit `OverviewBounds.*`, `OverviewGeometry.*`; nested `overview.sh` check "sizes", "layout", "live", "invalid" (rect outside the monitor + unknown window → `no-windows`) | L0 / L1 | 2026-10-18 verified (run `.dev/overview/run-20261018-001222`): at/size of 6 windows identical before / during / after; terminal colour at 6/6 rect centres while open (1/6 before); the ticker's rect changed by 2233 px between two open frames, an idle window's by 0 px |
| FR27 | unit `OverviewTiming.*`, `OverviewGeometry.Interpolation*`; nested `overview.sh` check "events", frames during the 900 ms animations | L0 / L1 | 2026-10-18 verified: `opening` (6) → `open` (6), `closing` (6) → `closed` (0); a frame 250 ms into opening differs from before (214400 px) and from open (64237 px) |
| FR28 | nested `overview.sh perf 30` (9 windows) | L1 | 2026-10-18: open idle 0.3 % Hyprland CPU, open with one terminal printing 10 lines/s 6.4 % (3.7 % closed), continuous open/close 12.2 % (docs/specs/overview.md "v2 spike" (d)) |
| FR29 | nested `overview.sh` check "failsafe", "restore", "unload" | L1 | 2026-10-18 verified: fixture surface closed → `closing`/`closed` `interrupted`; after `on:false` the output matched the frame before (0.35 px, menu bar masked); `scripts/nestctl plugin unload` during an open overview: rc 0, Hyprland alive, windows back at their place, `closed`/`unavailable` posted; `plugin load` again → features include `overview` |
| FR26-FR29 (R13 fix) | unit `OverviewEvents.NewReasons`, `OverviewFocus.*`, `OverviewChrome.*`, `OverviewDamage.*`; nested `overview.sh` check (29 checks) | L0 / L1 | 2026-10-18, plugin 0.5.0-df, run `.dev/overview/run-20261018-085303`: **29/29 PASS** (the f12f610 script had 20 checks, not 21). On:true without the chrome → `no-chrome`, no `opening`; chrome mapped with keyboard None → `no-chrome`; closing the active window while open → no `closing`, `open`/6 posted, terminal grey at 6/6 remaining rects; a window going full screen → `open`/0 `fullscreen`, then on:true → `no-windows`; resize while open: damage log `open box height 351, box damaged at the start of the shrink 491` (with the fix reverted, run `run-20261018-084158`: `none`, FAIL; captures show no stale pixels either way); chrome unmapped (process alive) → `closed`/`interrupted` with no `closing`; chrome keyboard → None → `closed`/`interrupted`; process exit → `closed`/`interrupted`; flood and unload with the chrome mapped PASS |
| FR30-FR32 | unit `DesktopFocusPolicy.*`, `DesktopFocusLayers.*`, `DesktopFocusGrant.*`, `Protocol.WithdrawnCapabilitiesHaveNoFeature`; nested `tests/compositor/desktop_focus.sh` (`check`, `baseline`) | L0 / L1 | 2026-10-18, plugin 0.5.0-df, run `.dev/desktop-focus/run-20261018-085225-check`: **21/21 PASS**: last active foot clicked while the desktop holds the keyboard gets the keys; click the desktop then type at once 5/5 to the desktop; hover Dock / menu bar / a window and presses on Dock / menu bar keep the keys on the desktop; last active foot on the other output gets the keys; menu grab untouched (keys to the menu, Esc back to the desktop, outside click swallowed, next click on that foot works); unload while the desktop is focused: rc 0, empty capabilities posted, keys still reach the desktop, a click on another foot works, reload advertises `desktop-focus` and the policy works. All 22 window grants worked with `fullWindowFocus` alone (the `rawSurfaceFocus` fallback was not needed), 0 "NOT granted". `baseline` (plugin unloaded, run `run-20261018-080056-baseline`): the three review defects reproduce (keys typed after clicking the last active foot reach the desktop, also across outputs; 0/5 keys reach the desktop when typed right after its click) |
| FR30 (R13 minors + shell finding, 2026-10-18) | unit `DesktopFocusGrant.*` (focus events cancel or fulfil a waiting grant), `DesktopFocusTarget.*` (stale or missing pointer focus falls back to the surface under the cursor); nested `desktop_focus.sh` cases 7 and 8 (`check`, and `race` / `stale` against any loaded build) | L0 / L1 | Baseline plugin e066a19 (loaded with `nested-up.sh --no-plugin` + `scripts/nestctl plugin load`): `stale` FAIL (`desktopA=pf`: the click on the foot after menu → pointer onto the foot → Esc left the keys on the desktop), `race` 1/4 (run `run-20261018-135258-race`: the late `on_demand` commit took the keyboard from the window a focus dispatch
had just focused, 7a `desktopA=ka`, and from a new window, 7b `desktopA=kn`; 7c PASS. An earlier 7a used ALT+TAB, which is
not bound for the virtual keyboard in nested: foot received `ESC TAB`). Fixed build: `desktop_focus.sh check` **26/26 PASS** (runs `.dev/desktop-focus/run-20261018-121710-check`, `run-20261018-142147-check` on the final 0.6.0-stages build), `race` 4/4 (plugin log `cancelled (keyboard focus moved)`, `cancelled (window opened)`). The `rawSurfaceFocus` fallback is removed; `no_focus` windows are skipped by Hyprland's hit test, so the refusal path is reached only for rules applied while the pointer rests on a window (not exercised) |
| FR30 (d) (real-session click bug, 2026-10-20) | unit `DesktopFocusPolicy.PressOnHyprlandsFocusedWindowWithoutTheKeyboardFocusesIt`, `.HyprlandsFocusedWindowThatHasTheKeyboardOrCannotTakeItIsLeftAlone`, `.HyprlandsFocusedWindowWaitsForLockGrabAndExclusiveLayers`; nested `tests/compositor/click_focus.sh check` (and C2 with the plugin unloaded) | L0 / L1 | 2026-10-20/21, plugin 0.8.1-clickfocus, Hyprland v0.56.2 (efb50993): unit 235/235; `click_focus.sh` clients **14/14** (foot, Qt grassfield-settings, GTK4 nautilus, Chromium and Electron obsidian on Wayland, Chromium on XWayland: content and titlebar) and unlock **6/6** (pointer on the desktop, the bar, the window; content and titlebar; plugin log `press (button 0x110) on window … (pointer focus, Hyprland's focused window) while the keyboard is on none -> keyboard to the window`). Pre-fix build 0.8.0-ovfocus (0a4fb5a, loaded from another path with `scripts/nestctl plugin load`): unlock with the pointer on the desktop or the bar **0/4** (keys lost, A stays Hyprland's active window), the owner's symptom. Regressions: `desktop_focus.sh` 26/26, `window_stacking.sh` PASS. The shell-timing cases (`closed`, `menubar`) depend on how fast the shell's commits land: in a loaded nested session (load 3.5 to 6.7 on 8 CPUs) a closed surface stayed mapped 0.1 to 8 s and some runs lost a case to that |
| FR30 (d)/(e) follow-up (R13 findings on 0f3adf7) | unit `DesktopFocusUnlock.*` (focus when no surface holds the keyboard, never from a holder, wait for the lock surface, never while locked or past an Exclusive layer, armed window); nested `click_focus.sh check` sections `layer` (on-demand layer fixture `tests/compositor/click-focus-fixture`) and `unlock` | L0 / L1 | 2026-10-21, plugin 0.8.2-clickfocus, Hyprland v0.56.2 (efb50993): unit 239/239; `unlock` **15/15** (keys back in A with no click, 0 lost letters, pointer on the desktop, the bar, the window; plugin log `after the unlock the keyboard was on no surface: window … -> keyboard to the window`); merged 0.8.1 (0f3adf7, loaded from another path): keys with no click **0/4** with the pointer off the windows (the click cases pass); `layer` 2/2 on 0.8.2 and 0.8.1, **0/2** on 0.8.0-ovfocus (0a4fb5a). A first 0.8.2 build without the 50 ms retry also failed 0/4: the attempt found the lock surface still holding the keyboard and no focus event followed its destruction |
| FR26 (relaxed chrome rule) | unit `OverviewChrome.*`; nested `overview.sh` two-output case | L0 / L1 | 2026-10-18, plugin 0.6.0-stages, runs `.dev/overview/run-20261018-130541` and `run-20261018-142052` (final build): **32/32 PASS**: chrome Exclusive on GF-REF and None on WAYLAND-1 → opens with 7 windows; a click at the WAYLAND-1 window's real place reaches nothing; after the close the previously active window gets the keys |
| FR33-FR37 | unit `Stages*`, `Protocol.StagesFeaturesFollowAvailabilityAndTheFlag`; nested `tests/compositor/stages.sh` (`check`, `perf`) | L0 / L1 | 2026-10-18, plugin 0.6.0-stages, run `.dev/stages/run-20261018-141943-check`: **40/40 PASS** (detail and CPU table in `docs/specs/stages.md`); plugin 0.6.1-stages run `.dev/stages/run-20261018-200428-check`: **45/45 PASS**; plugin 0.6.2-stages runs `.dev/stages/run-20261019-080913-check` (GF-REF only) and `run-20261019-082610-check` (two outputs): **51/51 PASS**; plugin 0.6.3-stages runs `run-20261019-140152-check` (two outputs) and `run-20261019-131100-check` (GF-REF only): **58/58 PASS** |
| FR38 (R13 review of 46b3e9b) | unit `StagesInput.*` (pointer guard decisions, keyboard after a leave, strip focus origin), `DesktopFocusTarget.PointerFocusOnABlockedWindowIsStale`; nested `stages.sh` 5b (click without motion after a swap), 7b (after a new window), 8b (swap under an Exclusive layer), 12b (minimize the only window of the active stage), 12c (`cycle_next` stays in the active stage); `minimize.sh stages`; `soak.sh 660 stages` | L0 / L1 | 2026-10-18, plugin 0.6.1-stages, Hyprland v0.56.2 (efb50993): stages.sh 45/45, `minimize.sh stages` PASS (O gets the keys after A, alone in the active stage, is minimized), soak PASS; the pre-fix build fbacf15 fails the 5b, 8b and 12b sequences (scratch probe, `docs/specs/stages.md` acceptance) |
| FR38 (R13 counter-review of 17208af) | unit `StagesInput.HyprlandsActiveWindowNeverStaysOnAStripWindow`, `StagesInput.OnlyRealUserFocusIsAChoice`, `StagesInput.ADesktopSwitchRestoringItsLastWindowIsNotAChoice`; nested `stages.sh` 8c (window actions after a swap under an Exclusive layer), 8d (strip menus), 8e (`WORKSPACE_CHANGE`) | L0 / L1 | 2026-10-19, plugin 0.6.2-stages: stages.sh 51/51 (twice); the pre-fix build b7f0c3d fails 8c (both checks) and 8d (the swap check) in the same session (`.dev/stages/run-20261019-081839-check`) |
| FR38 (R13 counter-review #3 of e9ebc7f) | unit `StagesInput.UnderAnExclusiveLayerTheActiveStripWindowIsOnlyCleared`, `StagesInput.ADeferredFocusWaitsForTheLayerAndIsCheckedAgain`, `StagesInput.HyprlandsActiveWindowNeverStaysOnAStripWindow`; nested `stages.sh` 8c (no window or monitor focus under an Exclusive layer, `close()` closes no window), 8f (special workspace), 8g (Desktop not shown), 8h (polkit-like dialog) | L0 / L1 | 2026-10-19, plugin 0.6.3-stages: stages.sh 58/58 on two outputs (three runs) and GF-REF only; the pre-fix build ffdef45 51/58 in the same session (8c, 8f, 8g, 8h first check; `.dev/stages/run-20261019-130127-check`, `run-20261019-130612-check`); `soak.sh 1260 stages` and `soak.sh 1260` PASS |
| FR36, FR38 (R13 counter-review #4 of 0.6.3-stages) | unit `StagesInput.ARefocusAtTheCursorWithoutAPressIsNotAClick`, `APressIsAClickWhileHyprlandHandlesIt`, `APressBesideAnExclusiveLayerChoosesTheWindowPressed`, `ADeferredFocusFallsBackToTheFrontWindowNow`, `StagesEvents.TheFrontWindowAndItsApp`, `ClientTextIsSanitized`; nested `stages.sh` 8i (refocus at the cursor over an unrelated window, the stage's back window, empty desktop; remembered window closed; a click beside the layer or just after it wins; `front` in the event) and 8c (a focus-matched window rule rechecked) | L0 / L1 | 2026-10-19, plugin 0.6.4-stages, Hyprland v0.56.2 (efb50993): stages.sh **66/66** on the headless pair GF-REF + GF-REF2 (`.dev/stages/run-20261019-165827-check`) and on GF-REF only (`run-20261019-170037-check`), WAYLAND-1 disabled; the pre-fix build 3a1a7a8 (0.6.3-stages) **60/66** in the same session (`run-20261019-170310-check`: 8c rule, 8i(a) both checks, 8i(b), 8i(d), 8i(e) just after); after the merge with cursor-refresh (plugin 0.7.1-stages): 66/66 on the pair (`run-20261019-174116-check`) and GF-REF only (`run-20261019-174322-check`); `soak.sh 1260 stages` PASS (735 rounds, 92 minimize/restore pairs through the Dock, Hyprland exit status 0 only at `nested-down.sh`); details in `docs/specs/stages.md` "Fix pass 4" |
| FR39-FR40 | unit `CursorRefresh.*` (12); nested `tests/compositor/cursor_refresh.sh check` / `baseline` / `stress` | L0 / L1 | 2026-10-19, plugin 0.7.0-cursor, Hyprland v0.56.2 (efb50993), theme grassfield-cursors: `check` **PASS** 3 runs (`.dev/cursor-refresh/run-20261019-153210-check` final): a still arrow over the desktop 15×21 → 29×41 → 57×82 → 15×21 px (heights ×1.95 / ×3.9, back to the identical first image, 0 px differ), a still I-beam over foot 10×20 → 20×40 → 38×78 → 10×20, w/h kept (arrow 0.71, I-beam 0.50), `cursorpos` unchanged, image anchored at the hotspot; foot's hide-when-typing pointer stays hidden after a size change and a refresh (plugin outcome `client-surface`), shown again by a motion at the size applied meanwhile; 30 calls at 10/s + a 1000-call flood: 2 runs for the flood, `1/10/100 request(s) folded` logged, same image; unload: features `[]`, the still pointer keeps 24 px; load: grows again. `baseline` on `nested-up.sh --no-plugin` **PASS**: `hyprctl grassfield` "unknown request", 0 `[grassfield]` log lines, shell "ready degraded", every size sent (`pointer /setcursor grassfield-cursors N`), no script error, the still pointer keeps 24 px at 48/96, also after desktop → Dock → desktop, and shows 96 after an I-beam round trip. `stress 880` next to `soak.sh 900`: 7499 calls, 250 size changes, 0 failed (see C1) |
| FR41-FR43 | unit `OverviewFocus*` (request validation, gate, target plan, fallback Desktop, front window order, presses, user focus, events, capability: 11), `DeferredFocus*` (3; the Stages cases run through the aliases); nested `tests/compositor/overview_focus.sh check` / `baseline` / `stress`; `stages.sh`, `overview.sh`, `desktop_focus.sh`, `minimize.sh`, `soak.sh` (C1) | L0 / L1 | 2026-10-19, plugin 0.8.0-ovfocus, Hyprland v0.56.2 (efb50993): `check` **66/66 PASS** on the headless pair GF-REF + GF-REF2, WAYLAND-1 disabled (`.dev/overview-focus/run-20261019-194052-check`, final build; `run-20261019-192909-check`): letters reach exactly the target for the window active at open (three release orders), a window on the other output (chromes mapped or unmapping), the current Desktop, a Desktop on the other output, another Desktop, a closed and a minimized target (fallback), a press beside the remaining chrome, a polkit-like dialog during the close (its field gets the letters, `timeout`; a short one: the target after it), the lock (`refused`, nothing typed, no window focused); invalid payloads, a 300-request flood (one outcome), unload while waiting (`unavailable`, reload advertises the feature). `baseline` (the verb a no-op): old build 0.7.1-stages and `--no-plugin` both **32/44**, safety PASS (`run-20261019-201004-baseline`, `run-20261019-200901-baseline`): the targets on the other output, another Desktop and the press get nothing, keys lost after a closed or minimized target. Regressions on the same builds: `stages.sh` **66/66** (pair, `.dev/stages/run-20261019-193039-check`; final build with GF-REF + WAYLAND-1, `run-20261019-200634-check`), `overview.sh` 32/32, `desktop_focus.sh` 26/26, `minimize.sh` PASS |
| FR17 | nested `minimize.sh` step 4; code review; unload path | L1 | 2026-10-17: a window killed 100 ms into its minimize animation and another killed 100 ms into its restore animation: both gone, the other window unaffected, nested Hyprland alive, no core dump of its PID. Monitor removal and runtime plugin unload mid-animation: NOT VERIFIED (no hotplug in nested; no `scripts/nestctl` for `plugin unload`); shutdown with the plugin loaded: see FR12. Lock screen: code inspection only (RENDER_POST_WINDOWS is not emitted while locked, Hyprland 0.56.2 `renderAllClientsForWorkspace`). Runtime unload mid-animation: verified 2026-10-20 by `tests/compositor/genie.sh` step 5 (FR44-FR46 row) |
| FR44-FR46 | lot 2 (2026-12-02): unit `FoldTest.*` (the fold's frames, timing, restore on the enter curve, takeover, the effect allowlist); nested: NOT VERIFIED (`minimize.sh`; the C2 fallback moved to `minimize_fallback.sh`). The record that follows is of the retired Genie: unit `GenieEdge.*`, `GenieGeometry.*` (exact window at 0, exact target at 1, inside the bounds, monotonic, rows never cross, genie not scale midway, only toward the Dock), `GenieMesh.*`, `GenieTiming.*`, `MinimizeEffect.*`; QML `tst_minimized` `configCallMinimizeEffect`; nested `tests/compositor/genie.sh` (shape of captures, timing, unload / load mid-animation), `genie.sh c2` (C2) | L0 / L1 | 2026-10-20, plugin 0.9.0-genie, Hyprland v0.56.2 (efb50993), headless GF-REF 1920x1080@60 on i915, host load 9-18 (other agents' sessions): unit 248/248; `genie.sh` **PASS** (`.dev/genie/run-20261020-163707`): genie minimize 4 of 5 slow-motion captures classified genie (funnel, top 4-7x wider than the neck), restore 4 of 5; scale 0 genie (3 + 5 rectangles); Reduce Motion: every footprint at the window's own box, move -> event 101 / 102 ms; unload 1 s into a slow genie minimize: Hyprland alive, window on `special:minimized`; reload advertises `minimize-effect`; unload 1 s into a slow genie restore: window fully shown at its place; no core dump, 0 exceptions. Timing at normal speed, no capture: genie 10 animations / 310 frames, frame interval mean 16.9 ms, worst 20.2 ms (0 frames over 25 ms), Genie draw CPU 0.35-5.0 ms; scale 6 / 114 frames worst 18.9 ms; fade 6 / 42 worst 19.8 ms. Captures (grim screencopy) stalled the nested compositor for 0.4-3.8 s per capture burst with every effect, hence slow motion for the captures. Two multi-second frames without captures were seen in genie rounds (3.0 s in `run-20261020-162322`, 1 of 10; 2.2 s in `.dev/minimize/run-20261020-171057`, 1 of 20) under that load; cause not isolated. `genie.sh c2 993 1032` **PASS** (`.dev/genie/run-20261020-172150`, `nested-up.sh --no-plugin`): `hyprctl grassfield` "unknown request", shell degraded, SUPER+M parks the window, the Dock tile restores it. `minimize.sh 20`: FAIL twice under load (`run-20261020-171057`: 3 events late beyond 3 s, the shell answering minimize-requests 1.4-1.5 s late; `run-20261020-172302`: the nested shell vanished without a core dump or a log line between 17:24:09 and 17:24:12, next to an i915 GPU hang of another nested Hyprland reported at 17:24:16 ("Resetting rcs0 for preemption time out"), with 6 fence timeouts on this instance); a third and fourth run on 2026-10-20 (Genie and Scale) also failed on late events, and the nested shell vanished once more with Genie. 2026-10-22, after merging main 072824f (minimize.sh rounds wait on the event socket, `MZ_ROUND_MS` 10 s, c7969ff; the shell's hello retries, ff5f888), host load ~7, 0 fence timeouts in the previous 20 min: `tests/compositor/minimize.sh` (20 rounds, Genie default) **PASS** (`.dev/minimize/run-20261022-081719`: 0 missing events, 22 minimized / 21 restored / 23 minimize-request, the shell alive to the end); `genie.sh` **PASS** (`.dev/genie/run-20261022-081918`: genie 4 of 5 captures, restore 4 of 5, scale 0 genie, fade in place, unload / load mid-animation; normal speed: genie 10 animations / 310 frames, interval mean 16.7 ms, worst 17.8 ms, 0 over 25 ms, frame CPU mean 2.23 ms, worst 5.73 ms, Genie draw worst 0.46 ms; scale 6 / 114 frames worst 17.3 ms; fade 6 / 42 worst 16.8 ms); `genie.sh c2 1019 1032` **PASS** (`.dev/genie/run-20261022-082227`). The 500 ms Genie needs no timing change in minimize.sh: its mid-animation click comes 0.12 s after the move, inside both effects. `soak.sh 300`: not run |
| FR47-FR50, tiling.md TL16-TL21 (step 2) | unit `TilingAltDrag.*`, `TilingDwell.*`, `TilingSides.*`, `TilingExtend.*`, `TilingRecord.AnEdgePlacementIsItsOwnPlacement`, `TilingJson.*` (the `sides` field); mutation run over `core/Tiling.cpp` (87 mutations, all killed); nested `tiling.sh` step-2 cases (Hyprland's move of a client-chrome window and Super+drag tile at the release with the preview; a tiled window dragged away by Hyprland's move takes back its size from before under the pointer; Alt-drag in the middle of the screen; the preview delay; a release under the menu bar that tiles is not moved by the top clamp; double-click on a side, Alt-double-click on a corner; unload in the middle of a drag) | L0 / L1 | step 2 branch: unit core suite 430/430 in the cloud container (g++ 13, gtest 1.15.2), clang-tidy 18 clean on core/Tiling.cpp and TilingTest.cpp; the plugin glue is not compiled there (no Hyprland headers); nested cases written, not run |
| FR47-FR50, tiling.md TL1-TL15 (step 1) | unit `TilingGrid.*`, `TilingFit.*`, `TilingNeighbour.*`, `TilingCenter.*`, `TilingCatalogue.*`, `TilingRecord.*`, `TilingArrange.*`, `TilingJson.*`, `Protocol.TilingArrangeComesWithWindowTiling`; mutation run over `core/Tiling.cpp` (51 mutations, all killed), `TilingOutputs.*`; nested `tiling.sh` step-1 cases (state reply, a window dropped on the other output on its Desktop, arrange, invalid, margins, full screen, minimize, zone taken, locked through the foreign locker fixture; gate C1: a window that unmaps alive during the plugin's titlebar drag, `tests/tools/xdgact` on SIGUSR2, focused or not, moving or still, with the plugin's guarded line; `tiling.sh --c1 --plugin PATH` for the A/B against an older build) | L0 / L1 | step 1 branch: unit core suite 421/421 in the cloud container (g++ 13, gtest 1.15.2), clang-tidy 18 clean on core/Tiling.cpp and TilingTest.cpp; opus review of 3831dc0 FAIL fixed, integrator review of 5eeb88e PASS on content (tidy 62 files 0 findings, 418/418 under ASan/UBSan); nested pass of 426a676: `tiling.sh` 13/30 (arrange refused after the plugin's cross-output drag; the test read the free area before the shell reserved it), `stages.sh` 71/71; both fixed on the branch, nested re-run by the integrator |
| FR47-FR50 | unit `TilingDrag.*`, `TilingPlace.*`, `TilingNames.*` (7); QML `tst_appmenumodel` `test_windowMenuTilingItems`, `settings_apply` (tiling keys); nested `tests/compositor/tiling.sh` | L0 / L1 | 2026-10-22, plugin 0.11.0-tiling (integrator): unit 280/280; `tiling.sh` **10/10 PASS** on GF-REF (left edge shared with WAYLAND-1, right edge free): right edge -> 948x926 at 2404,64, drag-out -> 800x500 back, top of the right edge -> 948x443 quarter, shared left edge -> no tiling, menu bar -> 1904x926 at 1448,64, IPC `left` then `previous`, `tilingEdges false` -> no tiling; preview captures viewed (right half, fill); Window > Move & Resize capture viewed. Not run: C2 without the plugin, soak, R13 |
| FR51-FR52 | unit `LayerPointer.*` (20; also under `-fsanitize=address,undefined`); nested `tests/compositor/layer_pointer.sh` (`check`, `--output WAYLAND-1`, `--expect plugin` against an older build and with the plugin unloaded, C2) | L0 / L1 | VQ-064 (2027-01-02, Hyprland 0.57.2-12.1 in a virtual machine, `LP_SLOW=8`): without the new listener `map-window` and `map-desktop` FAIL (the window keeps the pointer and gets the click on the desktop), with it every case PASS (`run-20270102-122457-check`); built and unit-tested against 0.56.2 and 0.57.2 (850), not run on 0.56. Final, after the merge with window tiling (plugin 0.12.0-pointer, Hyprland v0.56.2 efb50993, host load 0.8-4.6): unit 290/290 and the ASan/UBSan build 290/290 (0 reports); `layer_pointer.sh check` **PASS** on a fresh instance (`.dev/layer-pointer/run-20261022-231314-check`) and after the soak (`run-20261022-232723-check`); C2 `nested-up.sh --no-plugin`: `hyprctl grassfield` "unknown request", shell "ready degraded", 0 QML errors, `layer_pointer.sh check` PASS with the 3 map cases KNOWN (`run-20261022-232743-check`); regressions PASS: `menubar-macos.sh` 10/10, `click_focus.sh` 43/43, `chrome.sh`, `window_reachable.sh` 12/12, `tiling.sh` 10/10, `soak.sh 600` (C1 below). Before the merge, plugin 0.11.0-pointer (the same code), GF-REF at x = 1440 next to WAYLAND-1 at 0,0, host load ~3: unit 283/283 (ASan/UBSan build 283/283, 0 sanitizer reports); `layer_pointer.sh check` **PASS** on GF-REF (`.dev/layer-pointer/run-20261022-223323-check`): a second click without motion closes the menu opened by a press (same pointer, and a new pointer device sending no motion), and the menu opened by IPC under the still pointer; 1-px control and the click after a menu closed over foot PASS; `--output WAYLAND-1` PASS. Defect shown: the 0.10.0-chrome build (loaded from another path with `scripts/nestctl plugin load`) with `--expect plugin` **FAIL** 3/3 map cases (`run-20261022-223421-check`), the plugin unloaded likewise (`run-20261022-223339-check`); without the plugin the map cases pass on WAYLAND-1 (at the origin) and fail on GF-REF (baseline probes `run-20261022-221741-probe`, `run-20261022-221846-probe`). First fix (map only) left the menu opened by a press failing: diagnostic lines showed the overlay maps while the button is still down with keyboard None and takes the keyboard after the release (`CLayerSurface::onCommit`, same miscomputed position): hence the keyboard trigger and the wait for the release. Runtime unload / load: rc 0 both, Hyprland alive, `layer-pointer` withdrawn and advertised again, check PASS after the reload (`run-20261022-223449-check`) |
| FR53 | unit `Protocol.AppearanceConfigAndFeature`, `Theme.PaletteComesFromTheTokensForBothAppearances`; `gen-tokens.py --check`; QML `tst_minimized` `configCallAppearance`; nested `tests/compositor/chrome.sh` step 3b (light bar, lights, grey inactive, back to dark) | L0 / L1 | unit PASS (2026-10-23, this branch); nested chrome.sh 3b NOT RUN yet (no nested session in the agent sandbox) |
| P9 (1.0.0-rc6 report: two title bars; review of 3ca47a4b: imv and foot csd lost every bar) | unit `ClientChromeDecoration.*` (8); nested `tests/compositor/decorations.sh` (D1-D12) | L0 / L1 | 2026-11-07, Hyprland 0.56.2 (efb50993): unit 543/543, the same under ASan and UBSan; decorations.sh PASS 16/16 at scale 1.25 on the headless GF-REF (foot, foot csd, imv, xdgact server_side, client_side and unbound, a plain Qt window and a plain GTK 3 window keep the plugin's strip; xdgact bound without an object, a Qt frameless window and a GTK 3 header bar are tagged, each decided once at its map in the plugin's log; the capture shows one bar per window; unload removes only the plugin's tag, reload adds it again). The first run's D9 failed on the test: imv, opened at its picture's zoom, covered the measured windows (fixed: imv closed, each window raised) |
| P9 frame rule (rc7 audit R7-UX-01, R7-REQ-01: a Qt frameless window that draws nothing, Firefox's Title Bar mode) | unit `ClientChromeDecoration.AFramelessWindowThatDrawsNothingKeepsThePluginsTitlebar` (fails on the 2026-11-07 rule), `.AFrameIsAWindowGeometryInsideItsSurface`; nested `decorations.sh` (D1-D12, D4c), `frameless_chrome.sh` (F1-F6), `third_party_chrome.sh` | L0 / L1 | 2026-11-08, Hyprland 0.56.2 (efb50993): unit 545/545; the new test fails against the 2026-11-07 rule (`drawsOwnTitlebar({.managerBound = true})` true); `decorations.sh` PASS (17 checks) at scale 1.25 (D4, D5 keep the strip; D4c, a frameless xdg client with a 16 px frame, tagged; D9 capture; D10 unload removes the tag, reload adds it); `frameless_chrome.sh` PASS at 1.25 (a QtWayland frameless window: plugin log "manager bound, client has no object, frame none: the plugin's titlebar"; with QtWayland custom margins 16: "frame its own: draws its own title bar", still tagged while maximized by Hyprland's dispatcher and after; a GTK 3 window of app id firefox with a client-side frame tagged (KDE client), a plain one not (KDE server); capture: one bar each); a GTK 3 header bar reads "frame its own" too. `third_party_chrome.sh` at scale 1 (its measures assume scale 1): every tag and strip check OK (Chromium, Obsidian, Evince, Nautilus tagged without a strip; foot, the web app and the Firefox stand-ins with the strip); its other failures (the settings portal refused on the private bus; Nautilus's buttons on the right, so its zoom and minimize clicks miss; Chromium's second zoom click) are the same with the origin/main plugin loaded in the same session (A/B, 2026-11-08). `desktop_focus.sh` PASS 26/26 (the commit listener now holds the layer id); `chrome.sh` PASS (Settings case skipped: not built). Telegram and Firefox themselves NOT VERIFIED (not installed) |
| tiling.md TL17, TL21, FR56 (1.0.0-rc6 report: slow fill, overflow on a smaller display, titlebar under the menu bar; review of 3ca47a4b: fit on every Desktop move) | unit `TilingDwell.TheMenuBarFillsAtOnceWhenNothingIsAbove`, `TilingFitIntoArea.*` (4, `OnlyAMoveFromAnotherOutputsDesktopFits` included); nested `tiling.sh` cases menu-bar-at-once and drag-follows, `tests/compositor/display_fit.sh` (F1-F7) | L0 / L1 | 2026-11-07, Hyprland 0.56.2: display_fit.sh `--source WAYLAND-1 --target GF-REF` PASS 7/7 at scale 1.25, GF-REF (1536x864 logical, work area 1536x840) the smaller target (F3: the moved window 1520x792 at 1448,64, the frame of a window filled there); the earlier claim of a 1.25 run with GF-REF the smaller target was wrong (those runs had GF-REF as the source, review of 3ca47a4b); at scale 1 F1-F5 PASS before the review (WAYLAND-1 the target). tiling.sh A/B at scale 1 (GF-REF alone: the owner's screen asleep, no WAYLAND-1), two runs each: this tree 343 and 341 PASS, main f85396e8 347 and 342 PASS; every case that fails on this tree also fails in a main run (the split, popover, hover, covered, fixed-keys and group-front cases, after a shell overlay that Esc does not close), and main fails menu-bar-at-once and drag-follows in both runs, which this tree passes; the fixed-keys cases checked alone on this tree: Super+Alt+F fills and unfills, the zoom light fills. drag-follows capture shows the window under the pointer right after a jump (the measure's first run had a format bug, fixed). Same day: top_clamp.sh PASS 11/11 at 1.25; minimize.sh 5 repeats at 1, this tree and main alike: everything but 2b, which needs a second display |
| FR56 | unit `TopClamp.*` (13: the move and resize rules, the output under the frame's top edge (level outputs above the edge: the one sharing most of its width, review of 9ba1d40), the review cases of e0a3734 on stacked and bottom-aligned outputs: SUPER+drag ending on the lower output, bottom-edge and right-edge resizes, a top-edge resize and a move into the lower output's menu bar); nested `tests/compositor/top_clamp.sh` (P foot titlebar drag, C Chromium tab strip, R bottom-edge resize with the titlebar under the menu bar, G an app's least height that grows) | L0 / L1 | unit 393/393 PASS (2026-10-25, branch m7-clamp-fix; clang-tidy clean on the changed files); nested top_clamp.sh after the fix 2026-10-26 PASS, 8/8 (Hyprland 0.56.2 efb50993; P1-P3, R0 height 400 -> 500 with R1 top 24 -> 24 (titlebar at -8, under the 24 px bar, left alone), C0-C2); C1 soak shortened to 300 s PASS (103 rounds, every action effective but restore 7/9, no coredump, no plugin exception; RSS slopes not judged at that length); C2: plugin unloaded, a window still maps, plugin loaded again. These nested runs used the build of the Electron branch, which merges this one. 2026-10-26 after the review of 9ba1d40 (tie rule, keyboard-focus events): unit 394/394, top_clamp.sh 8/8 PASS again 2027-01-01 (VQ-032): unit 845/845; case G written and not run nested (no nested session there); the same fixture measured by hand in the virtual machine (Hyprland 0.57.2, 1366 x 768, menu bar 24): surface top -9 as Hyprland made it, 56 after the hold (titlebar 24); `gtk4-widget-factory` -14, then 24. The same day (VQ-042): unit 847/847; case H written and not run nested; `gtk3-widget-factory` in the same virtual machine: 733 px high at y -7 before, 732 at y 32 after; `gtk3-demo` and Print Settings keep the size and place they had |
| FR57 | unit `WindowRim.*` (15: the tokens, the dark appearance only and after the shell's push, none in full screen, the width in whole device pixels and macOS 27's light per point at 1, 1.25, 1.5 and 2, the frame with the titlebar, the snapping, the ring's box and radii, and through Hyprland 0.56.2's border and rounding shader arithmetic: the straight sides' first device pixels, never outside the window's shape, continuous round the arcs); nested `tests/compositor/window_edge.sh` (checks 4 to 6, with and without the plugin), `window_edge.sh c2`, `window_edge.sh cost` | L0 / L1 | 2026-11-03, Hyprland 0.56.2 (efb50993), GF-REF 1920x1080 at 1.25: unit 524/524; `window_edge.sh` PASS with the plugin (200 checks: Settings 66 over 39 on its sides and 65-66 on its arcs, inactive 61 and 60-61; foot's bar top 67 over 40, its sides 63 over 36, no second line under the hairline; Evince, dark theme, 78 over 53; none in light) and without it (no rim, no titlebar); `c2` PASS (unload with two windows open: Hyprland alive, rim and titlebar gone; reload: the shell's push, the rim back at 27 levels; 0 plugin exceptions); `cost 6`: render CPU median 2.17 ms with the rim, 2.13 ms without (p95 2.98 / 2.80 ms), 60 Hz either way; C1 `soak.sh 480` PASS (481 s, 166 rounds, every action type effective, minimize 15/20 and restore 15/15, 0 plugin exceptions, no core dump, the shell kept its PID; RSS slopes not judged at that length) |
| FR58 | unit `ToplevelDrag*` (45: the drag target picked in Hyprland's order with its own window properties, floating windows admitted and the dragged one ignored; the release ending the window's drag when the target finishes late or never and kept until the end, the client's offset for a window mapped while attached, no jump for one mapped already (the grab held at the attach), the regrab, a second attach replacing the first and the same one again changing nothing, unmap and role destruction detaching, attach again after a remap, drop, release-then-cancel as a drop, Escape and a destroyed source as a cancel, one live object per source; audit 2026-11-30 1.2: attach, start, release, a lone `dnd_finished` (with the drop first), destroy: clean; the client's destroy ending the drag (a drop after the release, a cancel before); the source or the window destroyed mid-drag, then the object: clean; a drop onto an XWayland window ended unseen, then its late `dnd_finished`; no end kind leaving pointer motion held back); `Protocol.*` (the feature); nested `tests/compositor/toplevel_drag.sh` (T0-T19, C1/C2; also at scale 1.25) with the fixture client `tests/compositor/toplevel-drag-fixture/tdrag.c` | L0 / L1 | unit PASS (2026-11-08, branch feat/toplevel-drag, Hyprland 0.56.2 efb50993); 2026-12-01 (audit 1.2): unit PASS (every suite), the same under ASan/UBSan, Hyprland 0.56.2; nested T8 (no error from an inferred state), T12/T13 (pointer after the drag), T17-T19 NOT RUN (the agent sandbox cannot start a nested session): pending the integrator's run |
| FR60 | unit `MonitorReapply.*` (the selection: every monitor with an output for nil or "", exactly the named one, an unknown or malformed name selecting none and never every monitor, the forced DPMS on only for an output Hyprland believes on, the per-monitor event, the feature and the verb names; the CRTC re-check only for a DRM output left disabled while Hyprland has it on, once per DRM device) | L0 | 2026-12-01: unit PASS, ASan/UBSan PASS (Hyprland 0.56.2 build; the 0.57.2 API it uses read in v0.57.2's sources, not built; the CRTC re-check's members not checked against 0.57.2); the reapply itself NOT RUN (no DRM output in the agent sandbox): read in Hyprland 0.56.2's and aquamarine 0.15.1's sources |
| FR61 | unit `Instances.*` (another active copy found, the first copy alone, an inactive copy (answer or description) not blocking, an older active copy without the answer counting, this library and other plugins ignored); `Notices.*` (the notice in French and English) | L0 | 2026-12-01: unit PASS; a second load NOT RUN (no nested session in the agent sandbox) |
| FR62 | unit `MonitorPresented.*` (unknown until a change or a frame, a change resets, only a frame really presented while the monitor is on counts, the reply: a boolean per valid name in order, unknown monitors, malformed and repeated names left out, the feature and the command); `tests/security/display_check.sh` (black: a monitor listed on without a presented frame re-applied alone; blind: a plugin without the feature, nothing sent) | L0 / L1 | 2026-12-01: unit PASS, ASan/UBSan PASS (Hyprland 0.56.2 build); display_check.sh PASS (5 runs), and its `black` run FAILS on the display check before this change; the listeners on a real output NOT RUN (no DRM output, no nested session in the agent sandbox): read in Hyprland 0.56.2's (`Monitor.cpp` onConnect, setDPMS, applyMonitorRule) and aquamarine 0.15.1's (`DRM.cpp` handlePF, invalidateFrame) sources |
| FR63 | unit `StickyKeys.*` (the option among the others, the modifiers kept and said once, the event), `Quiet.*` (no log line on the key path); `tests/unit/tst_stickykeys.qml`; `tests/shell/sticky_keys.sh` (the option itself, in libxkbcommon) | L0 | |
| FR64 | unit `PointerClicks.*` (nothing until asked, nothing while locked, a place that is no number or far outside, a flood cut to the budget with a key of its own for each click, the event's text, the feature); nested `tests/visual/capture-suite.sh` phase `marks` | L0 / L1 | 2026-12-25: unit PASS; nested NOT RUN (no GPU in the agent sandbox) |
| FR65 | unit `PointerShake.*` (a shake along x or y seen within a second; a slow sweep, a tremble, two strokes, a line, a drag and a held button are none; at most one per 1.5 s; the event and the feature); nested `tests/visual/capture-suite.sh` phase `marks` | L0 / L1 | 2026-12-25: unit PASS; nested NOT RUN (no GPU in the agent sandbox) |
| FR66 | unit `CapturePointer.*` (shown only while armed with a toolbar mapped; hidden when disarmed or the toolbar goes); the window pick in the real session (camera over a display, arrow over the bar, arrow back at close) | L0 / L2 | 2026-12-16: unit PASS, ASan/UBSan PASS (GCC 16, 691/691); the plugin build NOT RUN here (this machine has a Hyprland newer than 0.57, which the whole plugin does not build against); the window pick in the owner's real session: the camera over a window seen; the arrow over the bar and at close NOT VERIFIED |
| FR59 | unit `CapturePrivacy.*` (17: capture state from Hyprland's counts, a protected window drawn only while not captured and only with the listeners, whole redraws when a capture begins and ends and at a load during one, the end of a share redrawing only a display whose capture ended and never for a window share, a capture dying before its first copy, the frame-by-frame grim scenario of 2026-11-09, the miniature's plate on whole pixels at 1, 1.25, 1.5 and 2 and over the subsurfaces, start() registering once even after a call that failed midway, the source scanner itself, every plugin function that draws a window's pixels or title asking in its own body with the functions and their uses pinned, and a new draw site of each of the 8 kinds the scan knows (texture, surface state, its texture or buffer, the title, `renderWindow`, `CSurfacePassElement`, the mirror texture) caught, guarded or not); nested `tests/security/lock_privacy.sh` step screenshare (no green px of the Bitwarden fixture's box, plugin loaded) and `tests/compositor/capture_privacy.sh` (still: no cyan px and a flat bar; overview, Stages strip and slow-motion minimize captured: no cyan px, the green twin's controls) | L0 / L1 | 2026-11-09, integrator's bare nested run of e21c2071 (Hyprland 0.56.2-4): `lock_privacy.sh` 38/38 with the plugin (the 98 px gone) and 38/38 without, `chrome.sh` 19/19, `genie.sh` 42/42. After the review of e21c2071 (end redraw filtered, end check, title, subsurfaces, per-function scan): unit PASS; `capture_privacy.sh` NOT RUN (the agent sandbox cannot start a nested session): pending the integrator's run |
| HV1-HV5 (Hyprland 0.56 and 0.57) | build against 0.56.2 (installed) and 0.57.2 (`compositor/hypr-sysroot.sh`, CI job); unit suite on both builds; clang-tidy on the 0.56 build | L0 | 2026-11-19: both builds clean (0 errors, 0 warnings), unit 634/634 on each; tidy see docs/compat.md; runtime on 0.57 NOT VERIFIED |

## Interfaces / contracts (versions)

`gfc/1` (master-prompt §5.3). Measured transport in S2:

| Direction | Mechanism | Payload |
|---|---|---|
| plugin → shell | Hyprland socket2 event `grassfield` | `{"v":"gfc/1","type":"capabilities","features":["decorations","minimize","config"]}` (FR9) |
| plugin → shell | socket2 event `grassfield` (minimize button, double-click set to minimize) | `{"v":"gfc/1","type":"minimize-request","address":"<hex, no 0x>"}` |
| plugin → shell | socket2 event `grassfield` (end of a minimize / restore) | `{"v":"gfc/1","type":"minimized","address":"<hex>"}`, `{"v":"gfc/1","type":"restored","address":"<hex>"}` |
| shell → plugin | Lua function `hl.plugin.grassfield.hello()` via `Hyprland.dispatch("hl.plugin.grassfield.hello()")` | re-posts capabilities |
| shell → plugin | `hl.plugin.grassfield.minimize("0x<hex>", x, y, w, h)` / `restore(...)` (Dock tile, layout px, integers) | FR14 / FR15 |
| shell → plugin | `hl.plugin.grassfield.config("titlebarDoubleClick", "zoom"\|"minimize"\|"fill"\|"none")` | FR16 |
| shell → plugin | `hl.plugin.grassfield.config("minimizeEffect", "drop"\|"fold"\|"shrink"\|"fade")` (only with feature `minimize-effect`; `drop` only with feature `drop`) | FR45 |
| shell → plugin | `hl.plugin.grassfield.config("controlsSide", "left"\|"right")`, `config("accentColors", "#rrggbb,#rrggbb,#rrggbb")` (only with feature `capsule`) | FR4, FR4b, FR4c |
| plugin → shell | socket2 event `grassfield` (appmenu registration of a mapped window changed, window mapped with one, window focused, re-emit) | `{"v":"gfc/1","type":"appmenu","address":"<hex>","service":"<bus name>","path":"<object path>","pid":N}`; `"service":"","path":""` = no `set_address` menu, with the window's Wayland client pid (0: X11/XWayland or a clear) (FR20–FR22) |
| plugin → shell | socket2 event `grassfield` (the seat's keyboard focus entered a mapped window; feature `keyboard-focus`) | `{"v":"gfc/1","type":"keyboard-focus","address":"<hex>"}` (FR20) |
| shell → plugin | `hl.plugin.grassfield.appmenu("0x<hex>")` | re-posts that window's appmenu event (FR22) |
| client → plugin | Wayland global `org_kde_kwin_appmenu_manager` v2 (`create(new_id, wl_surface)`, `release` since 2); `org_kde_kwin_appmenu.set_address(s, s)`, `release` | FR18–FR21 |
| client → plugin | Wayland global `xdg_toplevel_drag_manager_v1` v1 (wayland-protocols staging: `get_xdg_toplevel_drag(new_id, wl_data_source)`, `destroy`); `xdg_toplevel_drag_v1.attach(xdg_toplevel, i, i)`, `destroy`; feature `toplevel-drag` while it is up | FR58 |
| shell → plugin | `hl.plugin.grassfield.overview("<json>")` | `{"on":bool,"durationMs":int,"curve":[x1,y1,x2,y2]?,"windows":[{"address":"0x<hex>","x","y","w","h","delayMs"?}…]}` (FR25-FR27) |
| plugin → shell | socket2 event `grassfield` (overview state) | `{"v":"gfc/1","type":"overview","state":"opening\|open\|closing\|closed","windows":N}` (+ `"reason"`: `invalid`, `no-windows`, `no-chrome`, `unavailable`, `interrupted`, `fullscreen`; FR27) |
| plugin → shell | socket2 event `grassfield` at unload (FR32) | `{"v":"gfc/1","type":"capabilities","features":[]}` |
| plugin (no verb) | feature `desktop-focus` (+ `desktop-focus-v2`): click-to-focus for the layer surface `grassfield-desktop-icons` on pointer presses | FR30; contract `docs/specs/desktop.md` "Compositor focus policy" |
| shell → plugin | `hl.plugin.grassfield.config("stagesEnabled", "true"\|"false")` | FR33 |
| shell → plugin | `hl.plugin.grassfield.stages("<json>")` | `{"op":"on"\|"off"\|"activate"\|"move"\|"merge",…}` (FR34; contract `docs/specs/stages.md`) |
| plugin → shell | socket2 event `grassfield` (Stages change notice) | `{"v":"gfc/1","type":"stages","gen":N,"on":bool}` (+ `"reason"`; FR36) |
| shell → plugin | `hyprctl grassfield-stages` (request socket; StagesLink, on each notice with `on:true`) | the state: `{"v":"gfc/1","type":"stages","gen":N,"on":bool,"monitors":[…]}` (+ `"reason"`; FR36) |
| shell → plugin | `hl.plugin.grassfield.arrange("<json>")` (feature `tiling-arrange`) | `{"layout":"<catalogue id>","windows":["0x<hex>",…],"fill":bool?,"zone":int?,"output":"<name>"?}` (tiling.md TL6, ADR-0007) |
| plugin → shell | socket2 event `grassfield` (tiling change notice) | `{"v":"gfc/1","type":"tiling","gen":N}` (+ `"reason"`) |
| shell → plugin | `hyprctl grassfield-tiling` (request socket) | the state: `{"v":"gfc/1","type":"tiling","gen":N,"outputs":[{"name","area","class","grid","windows":[…]}],"splits":[{"workspace","output","home"}],"unfit":[…],"fixed":[…],"suggestion":…}` (tiling.md TL15, TL28, TL33) |
| shell → plugin | `hl.plugin.grassfield.split("0x<hex>", "left"\|"right")`, `hl.plugin.grassfield.unsplit("0x<hex>")` (feature `tiling-split`) | Full Screen › Left or Right of Screen; Exit Full Screen of a Split View window (tiling.md TL33, ADR-0007); the `tiling` notice follows |
| shell → plugin | `hl.plugin.grassfield.cursor_refresh()` (feature `cursor-refresh`), after the shell's `setcursor <theme> <size>` was answered `ok` | the pointer is drawn again at that size, same shape, same place (FR39-FR40); no event |
| shell → plugin | `hl.plugin.grassfield.overview_focus("<json>")` (feature `overview-focus`) when the Overview starts closing | `{"target":"window"\|"workspace"\|"remembered"\|"none",…}` (FR41; contract `docs/specs/overview.md` "Close focus") |
| plugin → shell | socket2 event `grassfield` (overview focus outcome) | `{"v":"gfc/1","type":"overview-focus","outcome":"…","target":"…","id":N}` (+ `"address"`, `"workspace"`, `"reason"`; FR42) |
| plugin (no verb) | feature `layer-pointer`: the pointer focus is re-run at the cursor after a `grassfield-*` layer surface maps or takes the keyboard, and the pointer's alone after any window opens | FR51-FR52 |
| shell → plugin | `hl.plugin.grassfield.monitors_reapply(name)` (feature `monitor-reapply`): `name` nil or `""` = every monitor, else exactly that monitor (1-64 of `[A-Za-z0-9._-]`) | returns a boolean (`true`: a reapply was scheduled; `false`: an unknown or malformed name, nothing done); FR60, "Monitor reapply" |
| plugin → shell | socket2 event `grassfield` (one per monitor whose rule monitors_reapply applied again) | `{"v":"gfc/1","type":"monitor-reapplied","monitor":"<name>","dpms":true\|false}` (FR60) |
| plugin → shell | socket2 event `grassfield` (what Sticky Keys holds changed) | `{"v":"gfc/1","type":"keys-held","latched":["shift"],"locked":["ctrl"]}`, names `ctrl alt shift super altgr` (FR63) |
| shell → plugin | `hl.plugin.grassfield.capture_pointer(on)` while the capture toolbar's window pick has the pointer on a display, off the bar | the camera pointer, or the pointer back; no reply; FR65 |
| security → plugin | `hyprctl -j grassfield-presented` (request socket: the line `j/grassfield-presented`; feature `monitor-presented`) | `{"v":"gfc/1","type":"presented","monitors":{"<name>":true\|false,…}}` (FR62, "Monitor presented") |
| shell → plugin | `hl.plugin.grassfield.config("pointerClicks", "true"\|"false")` (feature `pointer-clicks`) | whether the clicks' places are posted (FR64) |
| plugin → shell | socket2 event `grassfield` (one per press, while asked for) | `{"v":"gfc/1","type":"pointer-click","x":N,"y":N}` (FR64) |
| shell → plugin | `hl.plugin.grassfield.config("pointerShake", "true"\|"false")` (feature `pointer-shake`) | whether a shake of the pointer is told (FR65) |
| plugin → shell | socket2 event `grassfield` (one per shake, while asked for) | `{"v":"gfc/1","type":"pointer-shake","x":N,"y":N}` (FR65) |
| query | `hyprctl grassfield` | capabilities JSON |

The shell sends every verb guarded (`local p = hl.plugin and hl.plugin.grassfield; if p and p.<verb> then
p.<verb>(...) end`), built only from validated pieces (`shell/platform/Minimized.js`: verb allowlist, hex
address, finite rounded numbers, config allowlist).

Findings for ADR-0007 (evidence in "Automated tests · Manual verification steps"):

1. Under Hyprland 0.56.2's Lua config, `hyprctl dispatch X` and Quickshell 0.3.1's `Hyprland.dispatch(X)`
   are evaluated as Lua `return hl.dispatch(X)`. A legacy plugin dispatcher name (`grassfield:hello`,
   registered with `HyprlandAPI::addDispatcherV2`) is a Lua syntax error and is unreachable, so the plugin
   no longer registers it.
2. `HyprlandAPI::addLuaFunction(handle, "grassfield", "hello", fn)` exposes `hl.plugin.grassfield.hello()`.
   The function returns `hl.dsp.no_op()` so that `hl.dispatch(hl.plugin.grassfield.hello())` succeeds
   without an error reply.
3. Plugin → shell events posted with `g_pEventManager->postEvent({"grassfield", json})` arrive in
   Quickshell's `Hyprland.rawEvent` with `name == "grassfield"` and `data == json`.

Verbs follow the same pattern: `hl.plugin.grassfield.<verb>(args)`, results as `grassfield` socket2 events.
ADR-0007 lists `restore(address)`; the implemented verb takes the Dock tile too (`restore(address, x, y, w, h)`)
for the reverse animation; `config(key, value)` is new. Both are additions within `gfc/1` (no payload of an
existing message changed); the ADR's verb list should be updated by its owner.

## Appmenu (feature 3, spike S5): mechanism

Feasibility in Hyprland 0.56.2 (headers in `/usr/include/hyprland`, exported symbols of `/usr/bin/Hyprland`):

- `HyprlandAPI` (`src/plugins/PluginAPI.hpp`) has **no protocol or Wayland-global function**. What Hyprland's own
  protocols use is reachable from a plugin, though: `g_pCompositor->m_wlDisplay` (public member), libwayland-server
  (`wl_global_create`, `wl_global_remove`, `wl_global_destroy`, resolved from Hyprland's process), the exported
  `IWaylandProtocol` constructor / destructor / `removeGlobal`, the exported `CWLSurfaceResource::fromResource`,
  and hyprwayland-scanner 0.4.6, which generates the same kind of server wrappers Hyprland compiles
  (`COrgKdeKwinAppmenuManager`, `COrgKdeKwinAppmenu`). So a plugin **can** add a Wayland global. It is internal API
  covered by the same ABI-hash check as the rest of the plugin, not a stable plugin API: re-verify on every
  Hyprland update.
- `IWaylandProtocol` is not used: its bind trampoline is Hyprland's but calls a virtual of the plugin's subclass,
  and its destructor destroys the global at once. Plain libwayland keeps every pointer on the plugin side and lets
  the plugin choose between removing and destroying the global at unload.
- The generated code is compiled as its own object with `-fvisibility=hidden`: its `wl_interface` symbols cannot
  clash with a future Hyprland that would export the same names.
- **Unload hazard.** Every `wl_resource` the plugin creates points into the library (its `wl_interface` tables, the
  request table, the destroy listener); libwayland follows those pointers on each request and when the client
  disconnects, and Hyprland's shutdown order is `unloadAllPlugins` (PLUGIN_EXIT, `dlclose`) first, clients later.
  Destroying a resource the client still holds is no alternative at runtime: libwayland answers the client's next
  request on it with `invalid object` and disconnects the client. Hence FR23: destroy everything at shutdown,
  pin the library (`RTLD_NODELETE`) and keep the objects inert on a runtime unload with live client objects.
  The bind callback of a removed (not destroyed) global stays valid because the library stays mapped. Pinning
  is the technique GStreamer uses for plugins whose registrations cannot be revoked.
- Windows: `window.open` (map: announce a stored registration), `window.close` (unmap: clear),
  `window.destroy` (sweep registered windows that are no longer mapped), `window.active` (focus: post the focused
  window's registration or an empty one). The registrations themselves are pure logic (`core/Appmenu.*`).
- Third-party notice: `compositor/protocols/appmenu.xml` is KDE's protocol description (LGPL-2.1-or-later,
  © 2017 David Edmundson, notice kept in the file); the generated server code is compiled into the MIT plugin,
  as Hyprland (BSD-3-Clause) does with KDE's LGPL-2.1-or-later server-decoration protocol. To list in
  `THIRD_PARTY.md` and to cover in the §14 legal review (ADR-0005). Not a legal conclusion.

## Toplevel drag (xdg_toplevel_drag_v1): mechanism

FR58, ADR-0036 amendment 2026-11-08 (the decision, its errors, its ABI risk), URR-030. Code: `ToplevelDrag.*` (glue),
`core/ToplevelDrag.*` (the state machine, unit-tested). Read in the 0.56.2 headers and binary (efb50993):

- **Global.** As the appmenu global above (plain libwayland, generated server code compiled with `-fvisibility=hidden`, FR23
  at unload). The XML is the installed wayland-protocols' (`pkg-config --variable=pkgdatadir wayland-protocols`, a
  dependency of Arch's `hyprland`); a build without it defines `GF_TOPLEVEL_DRAG_PROTOCOL=0` and serves nothing. The generated
  code references `xdg_toplevel_interface` and `wl_data_source_interface`, exported by `/usr/bin/Hyprland` (`nm -D`).
- **Seeing the drag without patching Hyprland.** No function hook (the project's rule; `CWLDataDeviceProtocol::initiateDrag`
  and its end are private). libwayland's public protocol logger (`wl_display_add_protocol_logger`,
  `wayland-server-core.h:713-736`) is installed while an object waits for or runs its drag: the request
  `wl_data_device.start_drag` (opcode 0, class `wl_data_device`) naming the object's source begins it; the events
  `dnd_drop_performed`, `cancelled` and `dnd_finished` on that source end it. Hyprland 0.56.2 sends `dnd_finished` alone in
  two cases (audit 2026-11-30, 1.2): a target that destroys its offer without `wl_data_offer.finish` (`~CWLDataOfferResource`,
  `DataDevice.cpp:79-85`), and a drop onto an XWayland window (`XWM.cpp:493`, `XdndFinished`); Chromium destroys its
  object on it. Its callback compares an opcode or a few addresses for every other message, records only, and schedules the
  rest on Hyprland's event loop (`doLater`, `deferredFocus::CLater`). A libwayland destroy listener on the source's
  `wl_resource` forgets it (and ends the drag). `PROTO::data->dndActive()` (`DataDevice.hpp:145`, which reads
  `m_dnd.currentSource`) is checked at every pointer motion: while it is false, every drag still running here ended unseen
  (a drop onto an XWayland window clears Hyprland's drag with no event to the source, `dropDrag`, then simulates a motion),
  so no motion is ever held back for a drag Hyprland no longer runs.
- **Never a protocol error from an inferred state** (audit 2026-11-30, 1.2). Only `invalid_source` is raised: it rests on the
  client's own resources (a second live object for one source, `set_selection` seen on the wire). `toplevel_attached` and
  `ongoing_drag` would rest on what the plugin infers (the drag's end, an attached window's role and map state), and a
  protocol error disconnects the whole client: Chromium destroyed its object after a lone `dnd_finished`, the plugin answered
  `ongoing_drag`, and every Chromium window closed. So a second `attach` replaces the first (that window is detached as at an
  unmap; the same toplevel again changes nothing), and the client's `destroy` during the drag ends it for the window
  (`EndKind::ClientEnded`: a drop after the release, else a cancel: the preview goes, nothing tiles) and releases the object.
  The client destroying a window of the drag (Chromium's `OnWindowRemoved`) detaches it first, then its destroy is clean.
- **Following.** The plugin's `input.mouse.move` listener (bus listeners run in registration order, hyprutils
  `CSignalBase::emitInternal`; the plugin's is registered at load) moves the window as the titlebar drag does
  (`setTargetGeom`, `warpPositionSize`, `performSnap`, `topClamp::heldMove`) and calls `gf::tiler::dragMotion`.
- **Not a drag target.** In the same listener: the surface under the pointer in Hyprland's order (layer popups, Overlay,
  Top, `CViewHitTester::windowAt(pos, 0x113, ignoreWindow = the dragged window)` then `windowSurfaceAt`, Bottom,
  Background; core `pickTarget`), handed to `CSeatManager::setPointerFocus`. 0x113 (RESERVED_EXTENTS, INPUT_EXTENTS,
  ALLOW_FLOATING, FOLLOW_MOUSE_CHECK) is what `mouseMoveUnified`'s own window lookup passes (its helper at 0x6b96a0); the
  first build passed FOCUS_PRIORITY alone, which admits no floating window, so the drag entered the wallpaper instead of the
  window under the pointer (integrator nested run of 3ae753c2).
  While `dndActive()` that function only sets `m_state.dndPointerFocus` and emits `dndPointerFocusChange` (Hyprland's
  `onDndPointerFocus` then sends leave and enter), and the event is cancelled: `mouseMoveUnified` returns right after the
  bus for a cancelled event, so its own pass does not run. `initiateDrag` registers the data device's motion listener on the
  same bus event at each drag start, after the plugin's: it still runs and sends `wl_data_device.motion` relative to
  `dndPointerFocus`'s global box. Under the lock or an Exclusive layer the plugin leaves the focus to Hyprland.
- **The end, at the release** (review of aa8211de). Hyprland 0.56.2 drops at any button's release
  (`CWLDataDeviceProtocol::dropDrag`, 0x972b30: drop and leave to the target, its input listeners removed, the source kept)
  and sends `dnd_drop_performed` only from `completeDrag` (0x971e00), run by the target's `wl_data_offer.finish`, late or
  never; a drop nobody accepted is cancelled inside `dropDrag`. So the plugin's button listener (before the data device's)
  ends the window's drag at the release (core `release()`, kept until the drag ends): no more following; the target is still
  picked without the window while it stays attached and Hyprland's drag runs (core `excludes()`: Hyprland's own pass would
  send it an enter for its own drag, counter-review of 2dcae1f2);
  from the event loop, the place shown tiles (`tile()`), else, when the drag moved the window, `followOutput` and
  `fitAfterDrop`. The drag's own end (`dnd_drop_performed`, `cancelled`, `dnd_finished`, the source gone, Hyprland's drag gone
  unseen, the client's destroy) changes nothing more for a released window; without a release (Escape, the client, the source
  gone, a lone `dnd_finished`) it only calls `dragDone()`. A window that unmaps while attached is detached (`window.close`),
  as is one whose role goes (`CXDGToplevelResource::m_events.destroy`).
- **Kept under the pointer.** Chromium attaches its new tab window before mapping it (`attach(toplevel, 267, 18)` in its
  `WAYLAND_DEBUG` trace) and changes its window geometry right after the map (10,10 to 0,0, shadows); Hyprland then fitted the
  980x620 window into the work area, 116 px above the pointer, until the next motion (integrator nested run of 1c576658, T9).
  At each commit of the following window the plugin puts it back where the drag placed it, at most core
  `kMaxCorrectionsBetweenMotions` times between two motions (never a tug of war with whoever moved it).
- **A released drag is a drop for the client.** Hyprland 0.56.2 sends `wl_data_source.cancelled` without
  `dnd_drop_performed` for a drop nobody accepted, and for a target that finishes without `wl_data_offer.receive`
  (its `finish` handler, 0x972ee0, completes only an offer both accepted and received, else `abortDrag`); Chromium's tab drag
  does not receive, and reads a lone cancel as Escape: the tab goes back (`wayland_window_drag_controller.cc`, `HandleDragEnd`:
  kCancelled, then a synthesized Escape). Hyprland also sends `dnd_finished` alone (a target that destroyed its offer, a drop
  onto an XWayland window). The core protocol sends `dnd_drop_performed` when the user performs the drop, then `cancelled`
  or `dnd_finished`. So, for a toplevel-drag source whose drag was released, the plugin posts `dnd_drop_performed` from the
  protocol logger as Hyprland's `cancelled` or lone `dnd_finished` is being sent (it is marshalled first; core
  `dropBeforeEnd`, once, never without a release: Escape stays a cancel). Hyprland's own `dnd_drop_performed` (a target
  that received and finished) needs none.
- **invalid_source for a selection.** The logger also sees `wl_data_device.set_selection` (opcode 1) naming a toplevel-drag
  source; `invalid_source` is posted on the manager that made the object from the event loop (never inside the logger walk),
  only while that manager lives (its back reference is cleared when it goes) and belongs to the object's and the source's
  client (core `misuseRaisable`: one client's misuse never disconnects another).
- **A Hyprland that serves the protocol.** `dlsym(RTLD_DEFAULT, "xdg_toplevel_drag_manager_v1_interface")` finds its exported
  interface (the plugin's copy is hidden); the plugin then creates no global (logged) and does not advertise the feature.
- **Logs** (request budget, FR24): `toplevel drag: drag began`, `attached window <hex>`, `window <hex> follows the pointer`,
  `window <hex> released: its drag ends here`, `window <hex> unmapped: detached`, `window <hex> dropped: tiled into the place
  shown | stays where it is`, `window <hex> cancelled`, `Hyprland's drag ended unseen: cancelled`, `its client destroyed it
  while its drag ran here: the drag ends (no protocol error)`, `attach while window <hex> is attached: it is detached and
  replaced (no protocol error)` (WARN), `invalid_source` at WARN.
- **Re-verify on every Hyprland update** (gate C3; ADR-0036 amendment item 7): the cancel return of `mouseMoveUnified`, the bus
  listeners of `initiateDrag` and its motion's reference surface, `setPointerFocus`'s drag branch, the listener order,
  `dropDrag`'s drop at any release with the source kept until `wl_data_offer.finish` runs `completeDrag`, the senders of a
  lone `dnd_finished` (`~CWLDataOfferResource`, `XWM.cpp` `XdndFinished`) and `dropDrag`'s silent end for an XWayland target.

## Keep on Top

R-6.14.9, ADR-0079 section 4.1; what the person sees is `docs/specs/window-tools.md` § 1. Code: `KeepOnTop.*` (glue),
`core/KeepOnTop.*` (the order, the event; unit-tested). Contract: verb `keep`, event `kept`, feature `keep-on-top` (ADR-0007,
amendment of 2026-12-25).

**Mechanism.** Hyprland stacks its windows in one list and has no level above it but `pin`, which shows a window on every
workspace. Any raise, by Hyprland or by the plugin, may put an ordinary window over a kept one. The plugin does not hook the
raises: on `render.preChecks`, which Hyprland emits before it ticks its animations and builds a frame, it reads the order of each
workspace that holds a kept window and, when it is wrong, raises the kept ones again (`WindowState::raise`). The order is
therefore right in every frame that is built. With no kept window the listener returns at once; with some it reads one list per
frame and changes nothing while the order is right.

- **Above what.** The ordinary floating windows of its own workspace, zoomed ones included. Never above a full-screen window (the
  workspace is left alone while it has one), nor above a layer surface (the Dock, the menu bar, the lock).
- **Its dialogs** (up to 8 parents up) go with it. A sheet or a dialog of the ordinary window in front stays above the kept ones: it
  must be answered. So does an X11 menu or tooltip (override-redirect), whether or not its app names a parent for it, and a
  question of the system, which may name none: Hyprland's own (`CWindow::priorityFocus()`, in 0.56 and 0.57), and the portal's,
  known by the xdg tags `access-alert` and `file-panel` or by the app id of GTK's portal and of the screen share picker
  (`core/KeepOnTop` `asks()`).
- **Not kept while**: zoomed itself (it fills the work area: it is then an ordinary window), hidden, in the strip of the
  Plateaus, on a special workspace (minimized, hidden). A window pinned by Hyprland is left to Hyprland.
- **Pointer.** After a raise the window under the pointer may be another one: Hyprland's own pointer pass runs again, after the
  frame.
- **The set** is the plugin's: at most 32 windows, each until it closes or unmaps; it goes with the plugin. `keep` is refused while
  the session is locked.

Tests: `compositor/tests/KeepOnTopTest.cpp`; nested `tests/compositor/keep_on_top.sh`, whose step 3 looks for a frame with the wrong
order. Run on 2026-12-27 on Hyprland 0.57.2, in a virtual machine with this plugin: passed, no wrong frame of 31.

## Monitor reapply

FR60, audit 2026-11-30 (2.1-2.3). Code: `MonitorReapply.*` (glue), `core/MonitorReapply.*` (which monitors a request names,
unit-tested). The shell's recovery of an output left black after a wake, a DPMS on or a hotplug; the shell decides when (it
checks that each enabled output is on, has a mode and, with `monitor-presented`, presented a frame: "Monitor presented"
below), the plugin only does it.

**Contract (for the shell).** Only while the capabilities list `monitor-reapply`. The shell sends, through its guarded
dispatch (`shell/platform/Minimized.js` `guardedPluginCall`, the verb in its `pluginVerbs`):

```
function() local p = hl.plugin and hl.plugin.grassfield; if p and p.monitors_reapply then p.monitors_reapply("DP-3") end end
```

- Argument: one monitor's name (Hyprland's `name` in `hyprctl monitors -j`, 1 to 64 characters of `[A-Za-z0-9._-]`,
  case-sensitive), or nothing / `nil` / `""` for every monitor. A name no monitor has, or a malformed one, does nothing:
  never every monitor (unlike `hyprctl dispatch dpms off <unknown name>`, which turns every output off).
- Return: a boolean, `true` when a reapply was scheduled for at least one monitor; `false` for an unknown or malformed name,
  while Hyprland's session is inactive (another VT: Hyprland's own return reapplies every monitor) or when the plugin is not
  ready. The guarded dispatch above does not read it; a Lua caller may.
- Pace (stability audit of 2026-12-30, ST-P04; core `CPace`, `kMinIntervalMs`): a reapply is a mode set that blocks
  Hyprland's thread, so one monitor is reapplied at most once per second and one reapply runs at a time. A request for
  monitors that were all reapplied less than a second ago returns `false` and does nothing; a request that already waits
  is not queued twice. Each monitor has its own pace (the shell asks once per failing display, in a burst), and the shell's
  own cadence (2.5 s between its looks) is never held back.
- When: on Hyprland's event loop right after the call, never inside it; calls of one event loop pass are done together.
- Event: once done, one socket2 event per monitor, `{"v":"gfc/1","type":"monitor-reapplied","monitor":"DP-3","dpms":true}`
  (`dpms`: that output also got a forced DPMS-on commit). None for a call that named no monitor.
- Cost: a full modeset of each monitor named (a visible blink of that screen, as at a return from another VT), and its
  layout arranged again. The shell calls it for the monitor that did not present, or for every monitor once after a wake
  (2 s and 8 s, audit 2.3), not in a loop.

**Mechanism** (read in Hyprland 0.56.2's sources, `/usr/include/hyprland`, and aquamarine 0.15.1; the same members in
0.57.2's sources). For each monitor named among `State::monitorState()->allMonitors()` that has an output and is not the
unsafe fallback:
0. **The lost CRTC first** (audit 2.1; core `rechecksOutputs`, `recheckDevices`): when the monitor's output is a DRM output
   (`IOutput::getBackend()->type()` is `AQ_BACKEND_DRM`) that aquamarine still has disabled (`CDRMOutput::enabledState`
   false: no commit enabling it succeeded since it was last disabled) while Hyprland has the monitor enabled with its DPMS on,
   its enabling commit failed; with three displays most often "No CRTC attached to output" (`DRM.cpp` `commitState`): an
   output gives its CRTC back while it is off (`recheckCRTCs`, "disabled outputs release their CRTCs") and gets one back only
   in a later re-check (pass 2, the backup slots), which aquamarine runs at a hotplug uevent, at the session's return from
   another VT (`restoreAfterVT`) and after another output's enabled state changed, never for the failed output itself.
   Before anything else, that output's DRM device re-checks its connectors and CRTCs (`CDRMBackend::recheckOutputs`), once
   per device: the plugin emits the change event a kernel hotplug uevent gives that device (`CSessionDevice::events.change`,
   `AQ_SESSION_EVENT_CHANGE_HOTPLUG`, the session device whose `fd` is the backend's `drmFD()`), whose one listener is that
   backend (`DRM.cpp` `registerGPU`; Hyprland 0.56.2 listens to no session device). `recheckOutputs` itself is private; this
   is its only public trigger that runs nothing else (the session's `changeActive` would also run Hyprland's own return
   path for every monitor and aquamarine's restore commit of every CRTC; `onReady` announces every output again). Its effect
   is a hotplug's: the connectors read again, a connector gone disconnected, a new one connected, CRTCs reassigned; an
   output enabled with a CRTC keeps it (a working display is never touched), disabled ones release theirs and take backups.
   Never while Hyprland's session is inactive (step 0 runs inside the reapply, which is refused then, and the session device
   is used only while `CSession::active`), never for another backend (nested, headless) nor for a working output.
1. **A real DPMS-on commit when Hyprland believes the output on** (`m_enabled` and `m_dpmsStatus`): `m_dpmsStatus` is set to
   off, then `CMonitor::setDPMS(true)`, Hyprland's own path (the output state enabled, a commit retried once after two frames,
   `dpmsChanged` for the output-power protocol, the fade from black). `setDPMS` alone returns at once when the status already
   equals the request, even when the commit that set it failed (`Monitor.cpp` `commitDPMSState`: "Couldn't retry committing
   output"), and aquamarine's CRTC reassignment can disable an output behind Hyprland's back (`DRM.cpp` `recheckCRTCs`, pass
   1): such an output stays black while `hyprctl monitors` says it is on, and every later "dpms on" is ignored (audit 2.1).
   An output Hyprland believes off stays off (the shell's own `dpms on` wakes it).
2. **The rule applied again in full**: `m_activeMonitorRule = {}` ("rules were lost", what `Compositor.cpp:510-514` does for
   every monitor when the session becomes active again), then `Config::monitorRuleMgr()->scheduleReload()`,
   `ensureMonitorStatus()` and `ensureVRR()` (what a config reload runs, `config/lua/ConfigManager.cpp`). The cleared rule no
   longer matches (`MonitorRuleManager.cpp:159` skips a monitor whose rule matches, which is why a plain `hyprctl reload`
   cannot help, audit 2.2), so `applyMonitorRule` runs in full: the mode chosen and tested again, a modeset commit with the
   output enabled, position and scale, the layers and the layout arranged again; a monitor whose mode could not be set is
   retried by Hyprland (`scheduleModeRetry`).
Both commits are enabling modesets, and aquamarine sets a connector's DisplayPort link status back to good on every one
(`impl/Atomic.cpp` `addConnectorModeset`): what an output whose link training failed at wake needs (audit 2.3). Limits: the
re-check of step 0 helps exactly when a VT switch and back would (the same `recheckCRTCs`): it gives the output a CRTC that
is free and possible for it by then. Its greedy assignment (CRTCs in order, connectors in order, `possibleCrtcs`) can leave
an output without one when every CRTC it can use is held by another output (an enabled one keeps its CRTC, a disabled one
may take one as a backup first); no re-check fixes that, only the user disabling another display, and the output stays
black after the shell's bounded attempts. A connector the re-check reads disconnected (a display that dropped its hotplug
line in deep standby) is removed as at a real hotplug. A commit that fails for another reason leaves the output black
until the next call; the shell's next check calls it again.

## Monitor presented

FR62, audit 2026-11-30 (2.1). Code: `MonitorPresented.*` (glue), `core/MonitorPresented.*` (one monitor's state and the reply,
unit-tested). A monitor whose DPMS-on or modeset commit failed stays in `hyprctl monitors` on, at its normal size, and black
(Hyprland 0.56.2 records the state before the commit); that list has no word of frames, and the frame probe (FR54) records
nothing while the session is locked, where nearly every wake happens. This answer tells it, with nothing a lock screen must
not give away.

**Contract (for the security process and the shell).** Only while the capabilities list `monitor-presented` (a plugin
without it, or no plugin: Hyprland answers `unknown request`, which a reader takes for "no answer").

- Request: `grassfield-presented` on Hyprland's request socket (`hyprctl grassfield-presented`; `j/grassfield-presented`, as
  the security process sends it, gives the same JSON). Exact, read-only, no argument.
- Reply: `{"v":"gfc/1","type":"presented","monitors":{"DP-3":false,"eDP-1":true}}`, one member per monitor in Hyprland's
  order (`allMonitors`), keyed by Hyprland's `name`. `true`: its output presented a frame since the monitor's last change;
  `false`: it changed and presented nothing since. A change is a DPMS change (on or off), a mode applied (or a mirror set),
  the monitor connected or enabled, and a `monitors_reapply` of it. Left out: a monitor the plugin has seen neither change
  nor present since it was loaded (one already there and idle: its state from before the load is unknown), a name that is
  not 1 to 64 characters of `[A-Za-z0-9._-]`, a name given twice. Nothing else: no time, no count, no content, so it is
  answered while the session is locked.
- Reading it: a monitor listed enabled, on (`dpmsStatus`), at its size, and `false` here about 2 s after it was turned on is
  black. `false` means nothing while the monitor's DPMS is off (no frame counts then). A monitor not named is judged by
  Hyprland's list alone. The security process's display check (`shell/security/idle/DisplayCheck.qml`,
  `shell/lib/MonitorRecovery.js` `presentedOf`, `failing` "no frame") asks it with every check after a wake, a display added
  and a resume, and re-applies (FR60) such a monitor alone, at most three times.

**Mechanism** (read in Hyprland 0.56.2's sources and aquamarine 0.15.1's). Per monitor, attached when Hyprland adds it
(`Event::bus()` `monitor.newMon`, before its `onConnect`; `monitor.added`) and to every monitor at load, removed at
`monitor.destroyMon`:
- reset by its `CMonitor::m_events` `dpmsChanged` (`setDPMS` emits it before its commit, so a failed commit leaves `false`),
  `modeChanged` (after `applyMonitorRule`'s commit; a mirror set) and `connect` (end of `onConnect`), and by
  `monitors_reapply` before its DPMS-on and rule;
- set by its output's own present event (`IOutput::events.present`: the DRM backend's page-flip completion, `handlePF`) with
  `SPresentEvent::presented` true, while Hyprland has the monitor enabled with its DPMS on. Hyprland's
  `CMonitor::m_events.presented` is not used: it fires for every present event, also the `presented = false` one aquamarine
  sends for a queued frame a modeset cancelled (`invalidateFrame`), and while the session is on another VT. A DPMS-on
  commit, being an enabling modeset, cancels any flip still queued from before (`commitState`), so no frame of before the
  reset can count after it. Hyprland's own fade from black after a DPMS on waits for five presented frames: an output that
  presents none shows black whatever Hyprland believes.
One flag written per presented frame, nothing else on the compositor thread.

Limits: a frame presented is the CRTC scanning out; a link that trained badly can still show nothing (aquamarine sets a
DisplayPort link back to good only at a modeset, audit 2.3), and that one reads `true`. A monitor whose DPMS stayed on across
a suspend keeps the answer it had before (no change happened): the resume's checks judge it by the list alone.

## S5 results

2026-10-17, nested Hyprland 0.56.2 with plugin 0.3.0-s5, Qt 6.11.2 (`qt6-base` 6.11.2-3: the Wayland QPA now lives
in qt6-base), Chromium 152.0.7977.82 (`/usr/lib/chromium/chromium` directly, so the owner's `chromium-flags.conf`
is not read; no extra flag), Firefox not installed (not tested; per §2 its Wayland global menu needs
`widget.gtk.global-menu.wayland.enabled`, off by default). Command: `tests/compositor/appmenu.sh <variants>`; each
variant runs on its own private D-Bus bus **without service activation** (no portal or other service can start),
the registrar is `tests/fixtures/fake-registrar`, the Qt app `tests/fixtures/menu-demo`. Runs
`.dev/appmenu/run-20261017-110915` (qt-registrar, PASS, exit 0), `run-20261017-110937` (five Qt variants, exit 0),
`run-20261017-111508` (chromium), `run-20261017-111403` (chromium-no-registrar), `run-20261017-111816`
(edge-cases, PASS), `run-20261017-112009` (qt-no-global).

| Variant | Registrar on the bus | Environment | Client requests (`WAYLAND_DEBUG`) | Menu bar in the window | Plugin event |
|---|---|---|---|---|---|
| qt-registrar | before the app | `QT_QPA_PLATFORMTHEME` unset | bind v1; `create`, `set_address(":1.1", "/MenuBar/1")`, `release`, `create`, `set_address(":1.1", "/MenuBar/2")`, all before map | hidden (DBusMenu bar) | yes, right after `openwindow`; clear after `closewindow` |
| qt-gtk3 | before | `QT_QPA_PLATFORMTHEME=gtk3` | same | hidden | yes |
| qt-portal | before | `QT_QPA_PLATFORMTHEME=xdgdesktopportal` (no portal on the bus) | same | hidden | yes |
| qt-kde | before | `XDG_CURRENT_DESKTOP=KDE KDE_SESSION_VERSION=6 KDE_FULL_SESSION=true` | same | hidden | yes |
| qt-no-registrar | none | unset | bind v1 only | shown | none |
| qt-late-registrar | 3 s after the app | unset | bind v1 only | shown | none |
| qt-no-global | before | `QT_WAYLAND_DISABLED_INTERFACES=org_kde_kwin_appmenu_manager` | none | **hidden** (no menu anywhere) | none |
| chromium | before | none | bind v1; `create`, `set_address(":1.2", "/com/canonical/menu/1")`; a second window: `/com/canonical/menu/3` | (browser has no menu bar) | yes, per window; clears at exit |
| chromium-no-registrar | none | none | bind v1 only | – | none |

(Menu bar visibility as reported by the app: `QMenuBar::platformMenuBar()` / `isVisible()`; visual NOT verified.)

DBusMenu side (same runs): Qt exports `com.canonical.dbusmenu` at the announced address (introspection lists the
interface; `GetLayout(0, -1, [])` returns File / Edit / View with submenus, mnemonics as `_`, shortcuts, toggle
state); `Event(id, "clicked", <0>, 0)` on File > New and on View > Theme > Dark (after `AboutToShow` on Theme) ran
the app's own actions (action log `file.new`, `view.theme.dark=on`), File > Quit closed the app and the plugin
posted the clear event. Chromium's object has **no introspection data** (empty node) and rejects untyped
arguments (`GetLayout` with `[]` guessed as `av` → `error occurred in GetLayout`); with explicit signatures
(`int32 0`, `int32 -1`, `@as []`) it returns File (New tab, New window, …), Edit, View, History, …, and
`Event(int32 2, "clicked", <int32 0>, uint32 0)` on "New window" opened a second browser window.

Findings:

1. **Qt 6.11 calls `set_address` if and only if `com.canonical.AppMenu.Registrar` is owned on the session bus
   when the menu bar is created** (QtGui creates its `QDBusMenuBar` only then; the check is done once, a registrar
   that appears later changes nothing). The platform theme (generic, gtk3, xdgdesktopportal, KDE) and KDE
   variables do not matter. Qt never calls `RegisterWindow` on Wayland: the registrar only has to exist; the link
   goes through `QWaylandPlatformServices::registerDBusMenuForWindow` → `org_kde_kwin_appmenu`. Service = the app's
   unique bus name, path `/MenuBar/<n>`; Qt recreates the object once while starting (before map).
2. **Chromium 152 behaves the same without any flag**: registrar present → one appmenu object per browser
   window at `/com/canonical/menu/<n>`; no registrar → nothing. Its DBusMenu needs explicit D-Bus signatures.
3. Both clients bind manager version 1; version 2 (manager `release`) is exercised only by the test client.
4. **Registrar without a working appmenu path hides menus**: with the registrar present but no global (or no
   compositor support), Qt hides its in-window menu bar and nothing shows the menu (qt-no-global). Owning the
   registrar is therefore only allowed while the whole chain works (plugin feature `appmenu`, bridge, shell
   menu bar), and never on the owner's bus during development.
5. KDE apps with the KF6 platform theme (plasma-integration) and GTK apps were not tested (not installed / no
   Wayland menu export).

Shutdown with live appmenu clients (FR23, `.dev/s5/shutdown-test.sh`, scratch): two menu-demo instances with
registered menus on a private bus, then `scripts/dev/nested-down.sh` (SIGTERM): the nested log ends with
`appmenu: global and 5 client object(s) destroyed (shutdown)`, `grassfield-compositor unloaded`,
`[PluginSystem] Plugin grassfield-compositor unloaded.`, `Hyprland has reached the end.`; no Hyprland core dump
since the start (`coredumpctl list --since`), no fixture process left. Runtime unload (pinning path): NOT
VERIFIED (no `scripts/nestctl`; `hyprctl plugin unload` is an owner action).

Full matrix on the same instance after the soak (run `.dev/appmenu/run-20261017-113205`, all ten variants,
RESULT PASS, exit 0): same results as the table; the windows took focus this time, so the focus path is
verified too: `openwindow` → appmenu (map) → `activewindowv2` → appmenu (focus, same registration); a window
without a registration gets `activewindowv2` → appmenu with empty strings; no clear is posted for a window that
never had a registration.

Regressions (same plugin build, 2026-10-17): `compositor/build-direct.sh tidy` exit 0, no diagnostic;
`grassfield-compositor-tests` 90/90 PASS (direct and CMake builds); `tests/compositor/input_consistency.sh 3`
PASS exit 0; `tests/compositor/soak.sh 300` PASS exit 0 (178 rounds, 22/22 minimizes animated, RSS 152.0 →
158.8 MB, no core dump, 0 grassfield exceptions); `tests/unit/tst_minimized.qml` 20/20 PASS. The CMake build
(`cmake -S compositor -B .dev/cmake-build -G Ninja`, now that cmake and ninja are installed) builds the plugin
and the tests (exit 0).

## Minimize (M2): mechanism

Chosen in Hyprland 0.56.2 after reading its headers and the v0.56.2 sources of `IHyprRenderer::makeSnapshotFB`,
`renderFadeouts`, `CWindowFadeout`, `CWindow::moveToWorkspace` and `CGlobalWindowController::moveWindowToWorkspace`
(upstream data, cross-checked with the installed headers and exported symbols):

- **Hidden state: `special:minimized`**, the special workspace the shell's fallback already uses
  (`Config::Actions::moveToWorkspace(ws, silent = true, window)`; the workspace is resolved like the Lua
  dispatcher does: `getWorkspaceIDNameFromString`, `State::workspaceState()->query().id()`, `create()` on the
  focused monitor). Consequences: the shell rebuilds its Dock tiles from it after a restart; a plugin unload,
  crash or mismatch leaves windows minimized and restorable by the fallback; a window minimized by the
  fallback is restored by the plugin and the other way round. Hyprland keeps the floating geometry of a window
  on a special workspace (translated when that workspace is on another monitor); the plugin gives the recorded frame
  back exactly (FR15), and the shell's fallback moves the window to the Desktop its own display shows now (D-1).
- **State first, animation second.** Minimize moves the window at once and animates a snapshot; restore moves
  it back at once (focused, transparent through `WINDOW_ALPHA_MOVE_FROM_WORKSPACE`, the alpha Hyprland itself
  animates 0 → 1 when a window arrives on a visible workspace) and shows it when the snapshot has grown back.
  Nothing can act on a half-minimized window, and an interrupted animation never leaves a wrong state.
  Hyprland's own fade-out of a window leaving a visible workspace (`WINDOW_ALPHA_MOVE_TO_WORKSPACE`) and its
  fade-in on arrival are completed at once (`warp()`), as the snapshot replaces them.
- **Animation: a transformed snapshot drawn by a render pass element.** `makeSnapshotFB(window)` (what
  Hyprland uses for its close animation: a monitor-sized framebuffer with the window, its titlebar, border
  and shadow at their place) is drawn with a `CTexPassElement` at the box `core/Minimize.cpp textureBox()`
  computes (Hyprland's `CWindowFadeout::renderBox` math, generalized to another monitor), clipped to the
  window's mapped box, from the `render.stage` event `RENDER_POST_WINDOWS` (after windows, under the top
  layers: the shrinking window passes under the menu bar and into the Dock). Each animation is ticked from
  `render.preChecks` (where Hyprland ticks its own animations), which damages the old and new boxes and so
  schedules the next frames; a 450 ms event-loop timer completes animations if no monitor renders.
- **Rejected: animating the window's own `m_realPosition`/`m_realSize` (`PHLANIMVAR`).** Their begin callback
  calls `sendWindowSize` (v0.56.2 `CWindow` map code), so the client would be configured to every
  intermediate size, the titlebar (fixed height) would not scale, and the layout would fight the animation.
- **Rejected: a custom `Desktop::IFadeout` added to `fadingOutState()`.** It would render in Hyprland's own
  planes, but Hyprland would then hold objects whose vtable lives in the plugin: unloading safely needs
  `clear()` (drops Hyprland's own fadeouts) or relying on `cleanupForMonitor`; the plugin-owned pass element
  keeps every pointer on the plugin side.
- **The fold (ADR-0068 lot 2, R-4.3.1): drawn as the shrink is, one `CTexPassElement` per frame.** Each tick computes
  the frame in `core/` (`foldFrameAt`: the band, then the travel and its fade) and the glue draws the snapshot into that box
  through the same textured element as the Scale effect. No custom pass element, no GLES program of its own (the Genie's
  `IPassElement` draw, its mesh and its shader were removed with it).

### The drop (ADR-0126, FR67)

- **Shape** (`src/core/Drop.hpp`, `compositor/tests/DropTest.cpp`, pure C++): `shapeAt(window, radius, tile, place)` gives the whole picture at
  a place between 0 (behind the icon) and 1 (the window alone): the window's body and its corners, the Mist around it, the body left at
  the tile, the neck that joins the two or its two ends once it has broken, and how much of the window's own picture shows.
  The neck's foot stands near the edge that it leaves by, and far enough from that edge's ends for the sides of the window to stay straight:
  a tile under a corner swells nothing.
  `placeAt(way, elapsed)` walks it on the way out or in, `elapsedFor` is its inverse (a takeover), `pathBounds` holds every shape of the way
  (what is repainted), `pictureBox` keeps the window's picture unbent: cut, never squeezed.
- **Computed bounds cross.** What is held between two bounds that are computed goes through `gf::within` (`src/core/Within.hpp`), never `std::clamp`:
  by a rounding the low bound is a hair over the high one, and the packages, built with the standard library's assertions, would end the session
  there. Both builds of the plugin and its tests carry the same assertions (`_GLIBCXX_ASSERTIONS`), so that the checks run what is shipped.
- **Drawing** (`src/DropProgram.cpp`): one quad and one fragment shader, a smooth union of rounded boxes and necks, filled with the Dock's
  Mist (the tint, saturation, edge, grain and shadow of `ThemeTokens.hpp`, light or dark as the titlebars) and the window's picture. No
  refraction, no lensing, no rim of light.
- **Backdrop**: what is under the way is copied once, small and softened, when the drop starts; the blur is not computed again.
- **Glue** (`src/DropDraw.cpp`): a pass element for a minimize and a restore, from the snapshot of `src/Minimize.cpp`; from inside the window's
  own transformer for a window that opens (`src/Sprout.cpp`), so it is live and takes input from its first frame. Hyprland's fade is
  settled for that window: the drop brings the picture in itself. A window hidden from captures stays hidden (SEC-01, `mayDrawContent`).
- **Closing** (`closeToDock`): the shell says beforehand where each window goes (`homes`, ADR-0007), for the windows whose icon stays: an
  app kept in the Dock, Files, or an app with another window. At `window.close` the plugin takes its own snapshot, makes the window
  transparent so that Hyprland's closing fade shows nothing, and runs the way in. Not for a dialog, a minimized or full-screen window, one the
  Overview moves, or one still coming out of its tile: those close as before.
- **Low Power Mode** draws no neck (`dropNeck`), **Reduce Transparency** lets nothing show through (`dropPlain`, and no backdrop is taken),
  **Reduce Motion** is the fade (FR45).
- **Where it cannot be drawn** (`usableOn`: a colour-managed display, a refused shader, an OpenGL error, another renderer) the fold and the
  sprout of before run, for the rest of the session after an error.

Crash safety: arguments are copied out of Lua with non-raising calls before any C++ work (Lua errors
longjmp); every hook runs in `gf::guarded`; windows are looked up by comparing addresses, held as weak
references, re-checked every tick (closed or unmapped → animation dropped); snapshots are released with
Hyprland's EGL context made current, never while a frame is being built; monitor removal or layout change
completes all animations; `PLUGIN_EXIT` (`minimizer::stop()`) removes listeners, completes animations
(restoring windows visible again), drops snapshots and removes the timer before the Lua functions go.

Pointer input contract with Hyprland (FR13), decided 2026-10-17 after the counter-review finding. The
plugin observes `input.mouse.button` and never cancels it, for presses and releases alike:

- Hyprland 0.56.2 appends a press to `m_currentlyHeldButtons` before dispatching it, so a press the titlebar
  consumes (`onInputOnDeco` returns true) is recorded as held exactly like a client press, and only a
  release that Hyprland processes removes it. While the list is not empty, `mouseMoveUnified` pins pointer
  focus (binary facts under "Dependencies").
- Keeping the press from the client needs nothing more: the titlebar is a decoration outside the client
  surface, so the consumed press never reaches `CSeatManager::sendPointerButton`.
- Keeping the release from the client needs nothing more either: over a titlebar the titlebar consumes it
  (only if a titlebar consumed the press, `CPointerGestureTracker::takeTitlebarRelease`); elsewhere the seat
  sends it only to a pointer resource that got the press (`CWLPointerResource::m_pressedButtons`), so a
  client that gained pointer focus during the drag gets nothing.
- Rejected: cancelling the release only (the previous strategy). Hyprland had recorded the press, so the
  button stayed held and pointer focus stayed pinned to the dragged window: the next click on another window
  went to it. Rejected: cancelling both press and release. Hyprland would then skip its whole button path
  (keybinds such as SUPER+drag on the bar, decoration routing, focus hold during the drag, refocus after the
  release), and the plugin would have to re-implement it; nothing is gained because the default path
  already keeps both events from clients.

## Sprout from the Dock tile (owner decision Q-54; ADR-0078)

A window opened from its Dock tile grows from that tile (cahier des charges R-7.2 and section 13, Q-54; docs/design-system.md
section 8), as the shell's menus and panels grow from their source (`docs/specs/menubar.md` 2e). Hyprland's `windowsIn` styles
take no origin, so the plugin draws it:

- **Shell** (`Dock.launchItem`, `Compositor.announceLaunch`, `Minimized.sproutCall`; `tests/unit/tst_minimized.qml`): just before
  a launch from a tile, with the feature `sprout` and Reduce Motion off, `hl.plugin.grassfield.sprout(appIds, x, y, w, h)`: the
  tile's icon in global layout coordinates (`Dock.appTileRect`) and up to four ids the window's class may have
  (`Minimized.sproutIds`: the desktop entry's id without ".desktop", its StartupWMClass, the last part of a reverse-DNS id).
- **Core** (`src/core/Sprout.hpp`, `compositor/tests/SproutTest.cpp`, pure C++): the launch bookkeeping (`announce`: plain ids
  compared without case, a tile that is a valid animation target as the fold's, a newer launch of the same app replacing the
  older, at most `kMaxPending`; `take`: the first window of that app within `kLaunchWindowMs`, the launch's other ids going with
  it), the origin (the tile's centre brought inside the window's box: a window above a bottom Dock grows from its bottom edge
  over the tile), the drawn box at a scale and the scale along `motion.curveSprout` from `motion.sproutFrom` (tokens exported to
  `ThemeTokens.hpp`). The same geometry as the shell's `SproutPath`.
- **Glue** (`src/Sprout.cpp`): on `window.open`, a window whose class takes a pending launch (not full screen, not in a Stages
  strip) gets a window transformer (`src/WindowTransform.hpp` `drawFitted`) that draws its surface box at `boxAt(surface,
  origin, scaleAt(t))` for `motion.sproutDuration`; each frame damages the old and new boxes, and the transformer leaves when
  the time is up or the window closes. Hyprland's popin is settled for that window (its fade runs). With the effect setting at `drop`,
  the same launch comes out as a drop instead ("The drop"). Feature `sprout` while
  the verb is registered and the listeners are up (`tests/ci/gfc_parity.py` holds both sides).

A window that does not come from a tile (a keyboard launch, a second window, a dialog), and an app whose window class is none
of the ids, has no visible source: it fades in at its size (`windowsIn` `popin 100%` on the fade's curve, `config/hypr/grassfield/looknfeel.lua`).

**From the desktop** (VQ-089): a folder, a drive and the "N more" tile open in Files, a window: the desktop announces the icon with the same verb
(`IconsView.announce`, `Compositor.announceFrom`, with Files' id) just before it opens it, the first one when several are opened together. With
another app for the folders nothing matches, and its window fades in.

Not verified: the look on a real output at 1x and 1.25; Hyprland 0.56 (built against 0.57 headers only).

## Hyprland versions: 0.56 and 0.57 (one source, `src/HyprCompat.hpp`)

The packages never pin Hyprland and the plugin is rebuilt against the installed one (`grassfield-compositor-rebuild`,
ADR-0009 amendment), so the same sources compile against Hyprland 0.56.x (the project's target) and 0.57.x (current Arch,
Omarchy). Every difference between the two is in `compositor/src/HyprCompat.hpp`, nowhere else (`GF_HYPRLAND_057`, decided by
`__has_include(<hyprland/src/workspace/HLWorkspace.hpp>)`: Hyprland has no numeric version macro). Each 0.57 branch is what
Hyprland 0.57.2 itself does where it replaced the 0.56 call (read from its sources, commit `11cbc6c5`). The ABI stamp is
unchanged: 0.57's `__hyprland_api_get_client_hash` builds the same string with `std::format`
(`<commit>_aq_<x.y>_hu_<x.y>_hg_<x.y>_hc_<x.y>_hlg_<x.y>`), so `abi-stamp.cmake`, the rebuild's `abi_of` and `compositor.lua`
`M.abi` stay as they are.

- **HV1** The plugin, its stamp and the unit tests build against 0.56.2 (installed headers) and against 0.57.2
  (`compositor/hypr-sysroot.sh <dir>`: Arch's hyprland 0.57.2-1, aquamarine 0.16.0, hyprutils 0.14.3, hyprgraphics 0.6.0,
  pinned by sha256, in a sysroot where no 0.56 header can be reached), with no warning; clang-tidy (Q1) is clean on the 0.56
  build. CI builds both (`.github/workflows`, the 0.57 job).
- **HV2** Same behaviour on both. The mappings: window fields became accessors (`mapped()`, `metadata()`, `backend()`,
  `presentation()`, `fullscreenPolicy()`, `effects()`); workspaces became `Workspace::CHLWorkspace` whose id is a number only
  for numbered workspaces (the plugin keeps 64-bit ids: a numbered Desktop's number, a negative id from the address of a named
  or special one, as 0.56's negative ids); hyprctl commands are `IPC::Socket1::SCommand`, socket2 events
  `IPC::Socket2::sock()`; the renderer's state moved into an explicit `Render::CRenderContext` given to decorations, pass
  elements, transformers and render stages (`RENDER_PRE` and `RENDER_POST` have none); decorations are shared pointers and
  0.57 removes a queued decoration at once (the 0.56 work-around for hidden windows is 0.56 only); focus reasons are bits and
  a click is `CLICK_DOWN` / `CLICK_UP` (both read as 0.56's `CLICK`); modifiers are `Input::ModifierMask`; the exclusive
  layer list is `m_exclusiveKeyboardLSes`; `aliveAndVisible()` is `mapped()`, `focusAvailable()` and a non-zero alpha, as
  0.57 tests it.
- **HV3** Window transforms (Overview, Stages): 0.56 hands a transformer a monitor-sized buffer with the window at its real
  place; 0.57 a canvas around the window (its monitor pixels in `in.box`) and clips and damages the output with the
  transformer's `transformedExtents()`. The plugin's transformers declare the fitted box (`gf::transform::fittedExtents`),
  map the input texture through `in.box` and still return one of their monitor-sized buffers (its box: the monitor's
  pixels), drawn with the monitor's pixel space set (`RPT_EXPORT`, `CCanvasScope`) and the context's state put back; 0.57
  removes a detached transformer through its `active()` flag, and frees it then, also when Hyprland itself drops a window's
  inactive transformers (a move, the end of its own effects): the plugin compares the pointer it kept, never follows it, and
  `detachTransformer` asks the window's list for the object (stability audit of 2026-12-30, ST-P01). A transform that has no buffer draws nothing in 0.57 (0.56
  cleared the window's buffer). 0.57 draws the window's pass into the canvas with a render modifier that translates by
  minus the canvas's origin, applied to each element's box but never to its clip box (`IElementRenderer::drawRect` and
  `drawTex`): the titlebar's clipped elements (the bar's background, the content's corners) are queued as a
  `CClippedPass` that, when the pass renders, places the clip box where the renderer draws the box (core
  `clipWhereDrawn`). In a monitor's pass the clip is the one given, unless that pass has render modifiers (Hyprland's
  `renderWorkspace` with a translation or a scale, `Renderer.cpp`): the clip then moves and scales with the box, where it
  used to stay put. Without it every window in the overview lost its bar's background (GF-RQ-300; audit of 2026-12-24, D5). The element reports
  to the pass's simplification where it draws and, for the bar's opaque background, the band it surely covers (core
  `clippedBounds`, `clippedOpaque`; logical, before render modifiers, as Hyprland's own rects). The scratch buffers' "still fits" test compares the frame size (0.57 shrinks the blur
  buffer to 1x1 while blur is off).
- **HV4** Known differences on 0.57 (the data is gone, not a choice): an X11 window's resize increments are no longer
  readable (only min and max sizes are exposed), so X11 tiles are not snapped to them; an X11 window of fixed size counts as
  floated by Hyprland (0.57's `suggestsFloat` trait includes the size test) and is never tiled, where 0.56 refused it by
  its size. A layer's "mapped" is 0.57's `mapped()` (0.56's `m_mapped` plus its surface checks). 0.57 no longer says which output
  a workspace left: a display that comes back on another connector does not get its Desktops back there (`tiling.md` TL41, 2).
- **HV5** Runtime on 0.57 is NOT VERIFIED (docs/compat.md): no 0.57 session has run the plugin. What only a session can show
  is listed in docs/compat.md "Hyprland 0.57".

## Dependencies (verified versions)

- Hyprland 0.56.2 (commit `efb50993780079460b0cbed1363e2166a2de1d9f`), headers in `/usr/include/hyprland`.
- APIs used (all read from the 0.56.2 headers): `HyprlandAPI::{addWindowDecoration, removeWindowDecoration,
  addLuaFunction, removeLuaFunction, registerHyprCtlCommand, unregisterHyprCtlCommand, addNotification,
  getHyprlandVersion}`, `Event::bus()->m_events.{window.open, window.floating, window.fullscreen,
  window.title, window.updateRules, input.mouse.button}` (observed, never cancelled but for FR13's two exceptions; the deprecated
  `registerCallbackDynamic` is not used), `g_pEventManager->postEvent`, `IHyprWindowDecoration`,
  `g_pDecorationPositioner`, `g_pHyprRenderer->addPassElement` with `CRectPassElement` /
  `CTexPassElement`, `renderText`, `g_layoutManager->setTargetGeom` (move),
  `Desktop::focusState()->fullWindowFocus`, `Fullscreen::controller()->setFullscreenMode`,
  `Config::Actions::{closeWindow, alterZOrder}`, `Event::bus()->m_events.input.mouse.move`,
  `g_pInputManager->{hasHeldButtons(), m_pointers, getMouseCoordsInternal()}`,
  `Pointer::Cursor::overrideController->{setOverride, unsetOverride}` (special-action group: the shared edge's cursor,
  tiling.md TL30), `Desktop::viewState()->hitTest().windowAt(pos, RESERVED_EXTENTS | INPUT_EXTENTS | ALLOW_FLOATING)` and
  `CWindow::hasPopupAt` of every visible window, `CWindow::isX11OverrideRedirect` and `getWindowMainSurfaceBox` (what is in
  front of the shared edge's handle: a popup, an X11 menu), `CWorkspace::isVisible`, `g_pSessionLockManager->m_events.lock` (the lock
  ends its drag), `MIN_WINDOW_SIZE` (macros.hpp: the tiling minimum's floor), `CEventLoopTimer` (the frame probe's loop
  beats, FR54),
  `CWindow::{m_windowDecorations, m_decosToRemove}`, `g_pDecorationPositioner->{uncacheDecoration,
  forceRecalcFor}`, `g_pPluginSystem->getPluginByHandle()->m_registeredDecorations`.
  Minimize (M2, also checked in the exported symbol table): `Event::bus()->m_events.{render.preChecks,
  render.stage (RENDER_POST_WINDOWS), window.close, monitor.removed, monitor.layoutChanged}`,
  `IHyprRenderer::{makeSnapshotFB(PHLWINDOW), damageBox, damageWindow, type(), m_renderData.pMonitor}`,
  `IFramebuffer::getTexture`, `Render::GL::g_pHyprOpenGL->makeEGLCurrent()`,
  `Config::Actions::moveToWorkspace(ws, silent, window)`, `getWorkspaceIDNameFromString`,
  `State::workspaceState()->{query().id().run(), create()}`, `State::monitorState()->monitors()`,
  `Desktop::focusState()->monitor()`, `CWindow::{alpha(WINDOW_ALPHA_MOVE_TO_WORKSPACE |
  WINDOW_ALPHA_MOVE_FROM_WORKSPACE), getWindowMainSurfaceBox, getWindowExtentsUnified, geometricBox(GOAL),
  positionAnimation, sizeAnimation}`, `CEventLoopTimer` with `g_pEventLoopManager->{addTimer, removeTimer}`,
  `Time::steadyNow`. The fold (FR44-FR45) draws through the Scale effect's `CTexPassElement`;
  `g_pInputManager->getModsFromAllKBs()` with `HL_MODIFIER_SHIFT`, `render.stage` `RENDER_POST`. Behavior read from the v0.56.2 sources (data, see "Minimize (M2): mechanism").
  Desktop focus (FR30-FR32) and the overview R13 fixes, read from the 0.56.2 headers: `g_pSeatManager->{m_state.keyboardFocus,
  m_state.pointerFocus, m_seatGrab->m_keyboard}`, `CWLSurfaceResource::m_role` with `SURFACE_ROLE_SUBSURFACE` /
  `CSubsurfaceRole::m_subsurface` / `CWLSubsurfaceResource::m_parent`, `Desktop::View::CWLSurface::fromResource()->view()`,
  `IView::type()`, `CWindow::fromView`, `CLayerSurface::{fromView, m_namespace, m_mapped, m_monitor, m_layerSurface}`,
  `CPopup::{fromView, layerOwner, getT1Owner}`, `CLayerShellResource::{m_current.interactivity, m_events.commit}`,
  `Desktop::layerState()->layers()`, `Desktop::viewState()->hitTest().windowAt`, `Desktop::focusState()->{fullWindowFocus,
  rawSurfaceFocus}`, `g_pInputManager->{m_exclusiveLSes, getMouseCoordsInternal}`,
  `g_pSessionLockManager->isSessionLocked()`, `Event::bus()->m_events.{layer.opened, layer.closed, input.keyboard.focus,
  window.active (with eFocusReason)}`, `Fullscreen::controller()->getFullscreenModes(PHLWORKSPACE)`. Measured in nested
  (not read from sources): Hyprland emits `window.active` for a closing window (reason `FOCUS_REASON_OTHER`) while it
  refuses the keyboard to the next window because of an Exclusive layer ("Refusing a keyboard focus to a window because of
  an exclusive ls"); `fullWindowFocus` moves the keyboard to a window Hyprland already counts as focused when a layer
  surface holds it (22/22 presses in `desktop_focus.sh`).
- Behavior read from the installed 0.56.2 binary (`objdump -d` of the exported symbols; member offsets
  checked with `static_assert(offsetof(...))` against the headers), relied on by FR7, FR12, FR13:
  - `CWindow::updateWindowDecos()` returns at once when `!m_isMapped` or `isHidden()`, so a removal queued by
    `removeWindowDecoration` → `CWindow::removeWindowDeco` (push to `m_decosToRemove`) waits for the window
    to be mapped and visible again.
  - `CPluginSystem::unloadPlugin(plugin, false)` calls `pluginExit` first, then `removeWindowDecoration()` for
    every pointer in a copy of `CPlugin::m_registeredDecorations` (never pruned by Hyprland), then `dlclose`.
    `CCompositor::cleanup()` (normal exit) unloads every plugin this way.
  - `CInputManager::onMouseButton` emits `input.mouse.button` first; a cancelled event returns before
    `m_currentlyHeldButtons` is updated. Otherwise a press is appended to that list *before* it is
    dispatched, so a press a decoration consumes is recorded as held too; a release removes every entry
    of its button, and a release of a button not in the list is dropped. Button events are then
    dispatched by `processMouseDownNormal`: `CKeybindManager::onMouseEvent`, the decorations of
    `windowAt(pos, RESERVED_EXTENTS | INPUT_EXTENTS | ALLOW_FLOATING)` through `CWindow::checkInputOnDecos`
    (box contains point, no popup there), and finally `CSeatManager::sendPointerButton`. After a release
    that empties the list while `m_focusHeldByButtons` is set, pointer focus is recomputed.
  - `CInputManager::mouseMoveUnified`: while `m_currentlyHeldButtons` is not empty (and no drag-and-drop
    runs), pointer focus stays on the current pointer-focus surface whatever is under the pointer
    (`m_focusHeldByButtons`). A stale entry therefore pins pointer focus indefinitely.
  - `CInputManager::releaseAllMouseButtons` sends a release for every held button straight to the seat
    (no `input.mouse.button` event) and empties the list.
  - `CWLPointerResource::sendButton` logs `sendButton release on a non-pressed button` (with its source
    location) and sends nothing when that resource never got the press (`m_pressedButtons`).
  - `CInputManager::destroyPointer` does not release the buttons held by the removed device.
- Measured pitfalls: `Config::Actions::focus()` warps the cursor to the window middle when the pointer is
  on the titlebar (outside the client surface); with it, drags through `CLayoutManager::beginDragTarget` or
  `CKeybindManager::changeMouseBindMode` jumped by (middle − press point). The plugin now focuses through
  `focusState()` and moves the window itself (no snapping); Hyprland's drag path should be re-tested in M1.
- The decoration priority must be above the border's (10005 used): at 10000 the titlebar was placed
  outside the border.
- Appmenu (S5, read from the 0.56.2 headers, exported symbols checked with `nm -D /usr/bin/Hyprland`):
  `g_pCompositor->{m_wlDisplay, m_isShuttingDown}`, libwayland-server 1.26.0 `wl_global_{create, remove,
  destroy}`, `wl_client_get_credentials`, `CWLSurfaceResource::fromResource` and `m_events.destroy`,
  `Desktop::View::IView::resource()`, `Event::bus()->m_events.window.{open, close, destroy, active}`, glibc
  `dladdr`, `dlopen(RTLD_NOW | RTLD_NOLOAD | RTLD_NODELETE)`. Code generator: hyprwayland-scanner 0.4.6
  (`compositor/protocols/appmenu.xml`). Test fixtures: Qt 6.11.2 Widgets/DBus, wayland-scanner 1.26.0, gdbus.
- Overview (M3, read from the 0.56.2 headers; behavior read from the v0.56.2 sources as data, see
  `docs/specs/overview.md` "v2 spike"): `Render::IWindowTransformer` (`transform`), `CWindow::m_transformers`,
  `IHyprRenderer::{m_bRenderingSnapshot, m_renderData.{pMonitor, projectionType, damage}, bindTempFB, draw(CClearPassElement::SClearData),
  draw(CTexPassElement::SRenderData, CRegion), damageBox, damageWindow}`, `Render::RPT_MONITOR`,
  `CMonitor::{resources()->getUnusedWorkBuffer(), m_damage.{hasChanged, damage}, m_transformedSize}` (`resources()` is a
  weak pointer over a unique pointer: never `lock()`ed), `Fullscreen::controller()->getFullscreenModes`,
  `CWorkspace::{m_renderOffset, m_isSpecialWorkspace}`, `CWindow::{m_floatingOffset, m_pinned, getWindowMainSurfaceBox}`,
  `CLayerSurface::m_namespace`, `Event::bus()->m_events.{render.{preChecks, pre}, window.{close, destroy, moveToWorkspace,
  fullscreen, pin, active}, layer.closed, workspace.active, monitor.{removed, layoutChanged}}`.
- Stages (M5 prototype, read from the 0.56.2 headers; exported symbols checked with `nm -D /usr/bin/Hyprland`; behaviour
  read from the v0.56.2 sources as data, see `docs/specs/stages.md` "Spike results"): `CWindow::{setInputBlocked,
  acceptsInput, m_class, m_isFloating, m_pinned, isX11OverrideRedirect}` (`eWindowInputBlockReason` bits 0-2 used by
  Hyprland; the plugin uses `1 << 6`), `CViewHitTester::windowAt` (skips windows that do not accept input),
  `CLayerSurface::{m_layer, m_geometry, resource()}`, `SSurfaceState::{input, inputIsInfinite}`,
  `State::monitorState()->monitors()`, `CEventLoopManager::{doLater, removeDoLater}`, `Event::bus()->m_events.window.{open,
  floating}`. Input guards (FR38, plugin 0.6.1-stages): `CInputManager::simulateMouseMovement` (exported; re-runs
  `mouseMoveUnified` at the cursor), `CSeatManager::{m_state.pointerFocus, m_state.keyboardFocus, m_mouse, m_seatGrab,
  setPointerFocus, sendPointerFrame}` (`setPointerFocus` refuses and logs "BUG THIS" without a pointer device),
  `CWindow::{noInputBlockedReasonsBesides, isHidden}`, `CWorkspace::isVisible`, `CFocusState::{fullWindowFocus,
  rawSurfaceFocus}`, `Event::bus()->m_events.input.{keyboard.key, mouse.axis}` (observed, never cancelled),
  `Desktop::FOCUS_REASON_FFM` (what `CInputManager::refocusLastWindow` uses when a layer releases the keyboard). Plugin
  0.6.3-stages: `CFocusState::resetWindowFocus`, `CHyprXWaylandManager::activateWindow(w, false)`,
  `CWindow::updateDecorationValues`, `CEventManager::postEvent` (`activewindow` / `activewindowv2` with no window),
  `Event::bus()->m_events.window.active.emit(nullptr, …)` (as `CFocusState::rawWindowFocus` does for no window),
  `CWorkspace::isVisibleNotCovered`, `Event::bus()->m_events.input.keyboard.focus`; `CInputManager::m_exclusiveLSes` is
  only read (Hyprland's refusal condition) and `CLayerSurface::onUnmap` emits `layer.closed` before Hyprland's refocus
  (read from the v0.56.2 sources). Desktop focus v2: `CViewHitTester::{layerPopupSurfaceAt, layerSurfaceAt, windowSurfaceAt}`,
  `CMonitor::m_layerSurfaceLayers`, `State::monitorState()->query().vec()`, `IView::aliveAndVisible`. Plugin 0.6.4-stages
  (all exported, checked with `nm -D /usr/bin/Hyprland`): `CWindowRuleApplicator::propertiesChanged` with
  `Desktop::Rule::RULE_PROP_FOCUS`, `CInputManager::{recheckIdleInhibitorStatus, getMouseCoordsInternal}`,
  `CViewHitTester::windowAt` (Hyprland's press hit test flags) and `layerSurfaceAt` / `layerPopupSurfaceAt` on a copy of
  `m_exclusiveLSes`, `Event::bus()->m_events.input.{touch.down, tablet.tip, tablet.button}` (observed, never cancelled);
  read from the v0.56.2 sources: `CInputManager::refocus` is `mouseMoveUnified(…, refocus = true)` and reports
  `FOCUS_REASON_CLICK`; `refocusLastWindow` falls back to it when there is no active window on that monitor; the touch
  down, tablet tip and tablet button handlers emit their bus event before their own `refocus`.
- Cursor refresh (plugin 0.7.0-cursor, read from the 0.56.2 headers `render/Renderer.hpp`, `pointer/cursor/CursorManager.hpp`,
  `pointer/PointerManager.hpp`; exported symbols checked with `nm -D /usr/bin/Hyprland`; behaviour read from the stripped
  binary with `objdump -d`, no source used): `IHyprRenderer::{setCursorFromName(name, force), shouldRenderCursor(),
  m_lastCursorData.{name, surf}}` (public), `Pointer::Cursor::mgr()`, `Pointer::mgr()`, `State::monitorState()->monitors()`,
  `CEventLoopManager::{addTimer, removeTimer}`. `setCursorFromName`: sets `m_cursorHasSurface`; returns when the name is
  unchanged and not forced; assigns the name (self-assignment safe), updates the shape index (timer reset only when it
  changes), resets `surf`; returns when `m_cursorHidden` and not forced; then `CCursorManager::setCursorFromName(name)`
  (theme lookup at the size of the last `changeTheme`). `setCursorHidden(false)`: `surf` → `setCursorSurface(surf, hotspot,
  true)`, else a non-empty name → `setCursorFromName(name, true)`, else `setCursorFromName("left_ptr", true)`.
  `shouldRenderCursor()` = `!m_cursorHidden && m_cursorHasSurface` (both protected).
- Overview close focus (plugin 0.8.0-ovfocus, read from the 0.56.2 headers `desktop/state/FocusState.hpp`,
  Hyprland's `ConfigActions.hpp`, `protocols/LayerShell.hpp`, `managers/SessionLockManager.hpp`,
  `state/WorkspaceState.hpp`, `desktop/Workspace.hpp`; exported symbols checked with `nm -D /usr/bin/Hyprland`
  (`Config::Actions::focus`, `Config::Actions::changeWorkspace(PHLWORKSPACE)`); behaviour read from the binary with
  `objdump -d`, no source used): `Config::Actions::focus` runs `changeWorkspace` when needed, then
  `CFocusState::fullWindowFocus(w, FOCUS_REASON_DISPATCH_FOCUSWINDOW = 3)`, then `CWindow::warpCursor`; `changeWorkspace`
  focuses the monitor, `CMonitor::changeWorkspace`, its focus candidate, and may warp the pointer per config. Used:
  `CFocusState::{fullWindowFocus, resetWindowFocus, rawSurfaceFocus, rawMonitorFocus, window, monitor}`,
  `CLayerShellResource::m_events.commit`, `CSessionLockManager::m_events.lock`, `State::workspaceState()->query().id().run()`,
  `CWindow::{acceptsInput, isHidden, m_X11ShouldntFocus}`, `CEventLoopManager::{doLater, removeDoLater, addTimer, removeTimer}`.
  Measured in nested: Hyprland's successor focus of a window closed under the chrome logs "On closed window, new focused
  candidate is …", then "Refusing a keyboard focus to a window because of an exclusive ls", and leaves that window as its
  focused window without the keyboard (a later `fullWindowFocus` of it returns early: hence the state reset); a plugin load
  or unload reloads the config (its monitor rules enable WAYLAND-1 again); a plugin unloaded with appmenu clients alive stays
  mapped and a load of the same path gets the same library (FR23): test a rebuild in a new nested session.
- GCC 16.2.1, C++23. Lua 5.5 headers (Hyprland links `liblua.so.5.5`). GoogleTest 1.18.0 for tests.
- Quickshell 0.3.1 for the IPC spike.

## Degraded behavior (plugin missing, service missing)

- ABI mismatch: no hooks, one notification, no `grassfield` event, `hyprctl grassfield` unknown → the
  shell sees no capabilities and keeps client-side decorations (§5.6).
- Init failure: everything registered so far is torn down, one notification, same fallback.
- Minimize without the `minimize` feature (plugin absent, mismatched, or its hooks failed): the shell parks
  the window on `special:minimized` itself (no animation) and restores it from there; same hidden state, so
  windows minimized either way stay restorable after the plugin comes or goes.
- Funnel unavailable (Vulkan renderer, shader failure, a GL error, custom elements not drawn, transformed monitor, tile
  behind the window): that animation uses the shrink effect, a running one included (FR44, FR46). A plugin without
  `minimize-effect` (older build): the shell sends no `minimizeEffect` and the plugin keeps its own animation.
  The shell sends its choices once per change, when everything that depends on it is settled: each request has a socket of its own, so
  two values sent one after the other may arrive the other way round (`tests/shell/tiling_switches`).
- Minimize without a Dock (no shell, or no target rectangle): the shell sends an empty rectangle and the
  plugin minimizes/restores without animation; with no shell at all, the minimize button only posts
  `minimize-request` and nothing happens (there would be no way to restore the window).
- Without the `config` feature the double-click always zooms (the plugin's own default; Zoom is Fill with
  `window-tiling`). Without `window-tiling` (or `zoom-fill` for the shell's Window > Zoom) Zoom is Hyprland's
  maximized mode, as before ADR-0036 D78 (gate C2).
- Without the `appmenu` feature (plugin absent, mismatched, or the global failed): no
  `org_kde_kwin_appmenu_manager` global, no `appmenu` events; the shell keeps T0 menus. Whoever owns
  `com.canonical.AppMenu.Registrar` (the bridge, step B) must not own it then: Qt would hide its in-window menu
  bars with nowhere to show them (S5 finding 4).
- Without the `overview` feature (plugin absent, mismatched, or its listeners failed): `hl.plugin.grassfield.overview`
  does not exist and the shell keeps the v1 thumbnails. A refused request (`invalid`, `no-windows`, `no-chrome`) or an
  unload during an overview (`unavailable`) is reported in the `overview` event, so the shell can fall back for that open.
- Without the `desktop-focus` feature (plugin absent, mismatched, its listeners failed, or withdrawn at unload): Hyprland's
  own focus handling only; the shell keeps its kicker surface and pointer-leave drop and no file-changing desktop keys
  (ADR-0012 amendment). The unload posts a capabilities event with no feature (FR32) so the shell switches at once.
  Without `desktop-focus-v2` the shell keeps the file-changing desktop keys off (shell main 23caeab).
- Without `stages-available` (plugin absent, mismatched, its listeners failed): no Stages at all; Quick Settings hides the
  toggle. With it but the flag off: `stages` is not advertised and the verb refuses (`disabled`). A monitor without the
  shell's strip surface: its windows are shown normally.
- Without `cursor-refresh` (plugin absent, mismatched, an older plugin, or withdrawn at unload): the shell still sends
  `setcursor` and sends no refresh (`shell/platform/Pointer.qml` checks the capability; the call is guarded anyway); the
  pointer keeps its previous size until the shape name changes: entering another surface that sets the same shape
  (desktop → Dock, both `default`) is not enough, since `setCursorFromName` returns for an unchanged name. Measured:
  `tests/compositor/cursor_refresh.sh baseline` and the unload step of `check`.
- Without `overview-focus` (plugin absent, mismatched, an older plugin, its listeners failed, or withdrawn at unload): the
  verb does not exist (the shell's guarded call is a no-op) and the shell restores the focus after the Overview itself (checks
  and retries: `FocusReturn.startFallback`, docs/specs/overview.md "Close and keyboard"). An unload while a request waits posts outcome `unavailable` first. Measured:
  `tests/compositor/overview_focus.sh baseline` (an older build, a `--no-plugin` session) and case 14 of `check`.
- Without `layer-pointer` (plugin absent, mismatched, an older plugin, its listeners failed, or unloaded): Hyprland's own
  pointer focus. Every shell surface works; on an output away from the layout origin a click with no pointer motion since a
  menu, Search or another shell layer that takes the keyboard opened is delivered to the wrong place (the bar menu stays
  open) until the pointer moves by one pixel; a real mouse moves, a trackpad tap may not. Measured:
  `tests/compositor/layer_pointer.sh` with the plugin unloaded (map cases KNOWN, the others PASS) and the same with
  `--expect plugin` (FAIL, the defect shown).
- Without `toplevel-drag` (plugin absent, mismatched, built without wayland-protocols' XML, the global failed, or unloaded):
  no `xdg_toplevel_drag_manager_v1` global; Chromium and Google Chrome behave as before FR58 (a tab comes off into a window
  that does not follow the pointer, nothing tiles; the empty part of the tab strip still moves and tiles the window). A drag
  in progress at the unload goes on as Hyprland's plain drag and drop; the shell needs nothing.

## Automated tests · Manual verification steps

Automated (L0): `compositor/build/grassfield-compositor-tests` — protocol JSON (wire format, escaping,
advertised features, config allowlist), button layout, hit-testing, title placement, double-click detection,
drag threshold and un-zoom box, theme values, pointer press ownership and gesture end (`PointerGesture.*`),
minimize logic (`Minimize*`: address parsing, target validation, aspect fit, Bézier easing, frames,
snapshot texture box on the same and on another monitor), appmenu logic (`Appmenu*`: bus name and object path
validation, registrations and their announcements; `Protocol.Appmenu*`: event JSON), event and log rate limits
(`TokenBucket.*`, `EventThrottle.*`, `LogLimiter.*`, `LogMilestone.*`, FR24), overview logic (`Overview*`: payload
parsing and validation, bounds, timing, interpolation, texture box, event JSON, FR25-FR28). Shell side: `tests/unit/tst_minimized.qml`
(request builders, config allowlist, `movewindowv2` parsing). Lint (Q1): `compositor/build-direct.sh tidy`
(`compositor/.clang-tidy`). Soak (C1): `tests/compositor/soak.sh [seconds]` (see `compositor/README.md`).
Nested scenarios: `tests/compositor/minimize.sh [repeats] [stages]` (FR6, FR14–FR17; since 0.6.4-stages it clicks the
Dock tile the shell itself sent with the minimize, read from the plugin's log line "minimize <hex>: toward the Dock
rectangle x,y wxh" (a log budget of its own: 20 at once, then 2 per second) through `scripts/nestctl rollinglog -f`
(line-buffered with `stdbuf -oL`), never a position computed from the Dock layout; the Dock fix
pass 31458f5 (recents, dividers) had made the computed tile drift), `tests/compositor/double_click_setting.sh` (FR8, FR16), `tests/compositor/zoom_restore.sh`
(FR8), `tests/compositor/input_consistency.sh [rounds]` (FR13), `tests/compositor/appmenu.sh [variants]`
(FR18–FR22, spike S5; fixtures `tests/fixtures/{menu-demo, fake-registrar, appmenu-client}`, built by
`tests/fixtures/build.sh`), `tests/compositor/event_flood.sh [requests...]` (FR24; needs grassfield-shell),
`tests/compositor/overview.sh [check | perf [seconds]]` (FR25-FR29; fixture `tests/compositor/overview-fixture`),
`tests/compositor/desktop_focus.sh [check | baseline | race | stale]` (FR30-FR32; fixture `tests/compositor/desktop-focus-fixture`),
`tests/compositor/stages.sh [check | perf [seconds]]` (FR33-FR37; fixture `tests/compositor/stages-fixture`),
`tests/compositor/minimize.sh` (the minimize and restore through the Dock, Shift slow motion) and
`tests/compositor/minimize_fallback.sh [X Y]` (gate C2: the shell's fallback without the plugin, run by `abi_mismatch.sh`).
Unit tests `Fold*` and `MinimizeEffect.*` cover the fold's band, frames, timing, restore on the enter curve, takeovers and
the effect allowlist ("drop", "fold", "shrink", "fade"; the retired "funnel" reads as "fold").
Unit tests also cover the desktop focus policy (`DesktopFocus*`: decision table, layer classification, pending grant,
press target source), Stages (`Stages*`: model, request validation, thumbnail geometry, events, flag) and the cursor
refresh (`CursorRefresh.*`: verb and feature names as the shell sends them, advertised list, decision table, log names,
rate gate). Nested: `tests/compositor/cursor_refresh.sh [check | baseline | stress [seconds]]` (FR39-FR40),
`tests/compositor/overview_focus.sh [check | baseline] [--plugin PATH]` (FR41-FR43; fixture
`tests/compositor/overview-focus-fixture`, the foreign locker `tests/security/foreign_locker/ForeignLocker.qml`). Unit tests
also cover the overview focus (`OverviewFocus*`: request validation, gate, target plan, fallback Desktop, front window order,
presses, user focus, events, capability) and the shared deferred focus (`DeferredFocus*`), and the layer pointer focus
(`LayerPointer.*`: namespaces, one refresh per burst, waiting for the release or a pointer device, the press fallback, the
feature). Nested: `tests/compositor/layer_pointer.sh [check | probe] [--output NAME] [--expect plugin | degraded]` (FR51-FR52:
clicks without motion on a bar menu opened by a press, from a new pointer device and by IPC; the 1-px control; a click after
a menu closed over a window, and after another window opened elsewhere (VQ-064); C2 and an older build through `--expect`; `LP_SLOW=8` on a virtual machine).

Manual (L1, nested only):

1. Build: `compositor/build-direct.sh`.
2. Start: `scripts/dev/nested-up.sh` (`config/hypr/dev.lua` loads `GRASSFIELD_PLUGIN` at parse time; a load
   from a `hyprland.start` callback would be ignored because Hyprland applies the config's plugin list right
   after parsing; fixed in commit eaa953c, the S2 shim is gone).
3. Log (`$XDG_RUNTIME_DIR/hypr/<nested instance>/hyprland.log`):
   `[grassfield] grassfield-compositor 0.3.0-s5 initialised on Hyprland v0.56.2 (commit …), ABI hash match`.
   Hyprland buffers this log: lines written after start-up can appear only much later.
4. `WAYLAND_DISPLAY=$(cat .dev/nested.wayland) setsid foot >/dev/null 2>&1 &`, then
   `scripts/dev/shot.sh titlebar GF-REF`.
5. IPC: `WAYLAND_DISPLAY=… HYPRLAND_INSTANCE_SIGNATURE=… timeout 10 qs -p spikes/s2-ipc/shell.qml`.
6. Pointer (`tests/tools/vpointer`, coordinates relative to an output): e.g.
   `scripts/dev/pointer.sh output GF-REF abs 960 250 down drag 700 400 up`. Abandoned drag (FR7):
   `scripts/dev/pointer.sh output GF-REF abs 960 250 down drag 800 350` (no `up`), then
   `scripts/dev/pointer.sh output GF-REF abs 1400 700 sleep 200 abs 300 300 click`: the window must not move.

## Performance (gates affected) · Accessibility · i18n

- **A slow frame must not feed itself.** Qt takes a window for hidden when the compositor has not asked for its next picture within
  100 ms, and draws it again in full when the compositor does. Where the compositor's own frame takes longer (a computer that draws with
  the processor), each window's new picture made the next slow frame, without end. Seen on the bench on 2026-12-30: 360 % of a processor
  with nothing moving on the screen, and `hyprctl` without an answer. The session (`packaging/uwsm/env-grassfield`) and the login screen
  (`packaging/greetd/greeter`) set `QT_WAYLAND_FRAME_CALLBACK_TIMEOUT` to 1000, ten times Qt's own; a value already set is kept. Not
  more: a Qt app that draws with Vulkan waits this long, once, when it is hidden. The bench without KVM needs a longer one, because its
  frames take seconds (`docs/testing/vm-bench.md`): with it, under 5 % at rest and an answer in 0.3 s. Test:
  `tests/shell/greetd_start.sh`. An app in a Flatpak sandbox keeps Qt's own limit.
- C1: soak script `tests/compositor/soak.sh` (nested only). 2026-10-17, plugin 0.2.0-m2 (minimize, config,
  drag threshold / un-zoom): `tests/compositor/soak.sh 600` → PASS, exit 0 (600 s, 352 rounds: 352
  short-lived + 352 churn windows, 88 drags, 44 abandoned drags, 88 zoom pairs, 44 cancelled and 44 real close
  clicks, 44 minimize + Dock-restore pairs; nested Hyprland alive, RSS 151.6 → 159.8 MB, flat from round 100
  to the end, no core dump, 0 grassfield exceptions in the flushed log, 210 seat warnings as designed). Most
  soak minimize pairs ran without animation: the Dock rectangle of `Quickshell.screens[0]` (the resizable
  nested WAYLAND-1 window, resized by the owner's session layout during the run) was rejected (90 "no valid
  Dock rectangle" log lines). The animated path ran in `minimize.sh`: 20 + 60 rounds on fresh instances,
  42 animated minimizes and 47 animated restores (move → event ≥ 250 ms), 5 + 15 Dock clicks 120 ms after
  the minimize click (normally during its animation), 2 + 2 windows killed 100 ms after a minimize / restore
  click, PASS, no core dump. Shutdown (SIGTERM) right after a minimize
  click: `[grassfield] grassfield-compositor unloaded`, `Hyprland has reached the end.`, no core dump (that
  minimize had no animation, see above). Earlier, plugin at commit 62bd114 (FR13
  fix, button events never cancelled): `tests/compositor/soak.sh 600` → PASS, exit 0 (600 s, 319 rounds:
  319 short-lived + 319 churn windows, 91 drags, 46 abandoned drags, 92 zoom pairs, 45 cancelled and 45 real
  close clicks; nested Hyprland alive, RSS 150.4 → 165.9 MB, flat over the last 200 rounds, no core dump,
  0 grassfield exceptions). 168 seat warnings `sendButton release on a non-pressed button`: the releases of
  titlebar presses that ended outside a titlebar while a client had pointer focus, dropped by the seat as
  designed (FR13). `tests/compositor/input_consistency.sh 5` right after the soak, same instance → PASS.
  Earlier run (plugin at commit a475092, releases still cancelled on the bus): `soak.sh 1260` → PASS
  (758 rounds, RSS 151.7 → 158.5 MB), but that build had the held-button defect, which the soak does not
  detect. The 1 h and 8 h runs are scheduled: C1 stays NOT VERIFIED until the 8 h run passes. C2 (scripted
  degradation) not run.
  FR24 (event throttle, 2026-10-17): `soak.sh 1200` → PASS (711 rounds, 89 animated minimize pairs, RSS
  152.1 → 159.0 MB, no core dump, 0 grassfield exceptions) on the build before a tidy-only refactor of
  `CEventThrottle::due`/`drain`; on the final build `soak.sh 600` → PASS (354 rounds, 44 animated minimize pairs,
  RSS 152.3 → 160.6 MB, no core dump, 0 exceptions), `minimize.sh` 20 rounds PASS, `input_consistency.sh` PASS,
  `appmenu.sh` PASS, `event_flood.sh` PASS, `tests/integration/global_menus.sh` 26/26 PASS (a first run failed
  1 check: transient shell QML warnings in phase B, which runs without the plugin).
  Plugin 0.5.0-df (desktop focus + overview R13 fixes, 2026-10-18): `soak.sh 660` → PASS, exit 0 (log
  `.dev/soak-20261018-085426.log`: 391 rounds, 97 drags, 49 abandoned, 98 zoom pairs, 49 cancels, 49 closes, 49 minimize
  pairs all animated; RSS 152.3 → 160.6 MB, flat from round 100; no core dump; 0 grassfield exceptions; 224 seat
  warnings as designed); then on a fresh instance `desktop_focus.sh` 21/21, `overview.sh check` 29/29,
  `input_consistency.sh`, `minimize.sh`, `appmenu.sh`, `event_flood.sh` PASS, `tests/integration/global_menus.sh` 30/30
  PASS (phase B without the plugin). C2: `nested-up.sh --no-plugin` → `hyprctl grassfield` unknown, shell log
  "no compositor plugin reply, running in degraded mode".
  Plugin 0.6.0-stages (desktop focus v2, relaxed overview chrome rule, Stages behind its flag, 2026-10-18): `soak.sh 660`
  → PASS, exit 0 (log `.dev/soak-20261018-131749.log`: 390 rounds, 97 drags, 49 abandoned, 98 zoom pairs, 49 cancels, 49
  closes, 48 minimize pairs all animated; RSS 152.4 → 159.4 MB, flat from round 100; no core dump; 0 grassfield
  exceptions; 224 seat warnings as designed; Stages flag off, its default); `desktop_focus.sh` 26/26, `overview.sh check`
  32/32, `stages.sh check` 40/40, `input_consistency.sh`, `minimize.sh`, `appmenu.sh`, `event_flood.sh` PASS,
  `tests/integration/global_menus.sh` 31/31 PASS. C2: `nested-up.sh --no-plugin` → `hyprctl grassfield` "unknown request",
  `hl.plugin.grassfield` is nil (an unguarded call errors; the shell guards every verb), shell log "no compositor plugin
  reply, running in degraded mode".
  Plugin 0.6.1-stages (Stages input guards, R13 review of 46b3e9b, 2026-10-18, Hyprland v0.56.2 commit efb50993):
  `soak.sh 660 stages` → PASS with Stages on (log `.dev/soak-20261018-201156.log`: 372 rounds, 74 moves into new strip
  stages, 52 swaps, 1393 stages events, 46 minimize pairs all animated, 0 Dock clicks skipped and every one on the
  minimized foot tile; RSS 152.5 → 160.8 MB, flat from round 100; no core dump; 0 grassfield exceptions; 226 seat warnings
  as designed); Stages off: `desktop_focus.sh` 26/26, `overview.sh check` 32/32, `input_consistency.sh`, `minimize.sh`,
  `appmenu.sh`, `event_flood.sh` PASS; Stages on: `stages.sh` 45/45, `minimize.sh stages` PASS;
  `tests/integration/global_menus.sh` PASS (41 checks). C2: `nested-up.sh --no-plugin` → `hyprctl grassfield` "unknown
  request", `hl.plugin.grassfield.stages(...)` errors (nil `grassfield`), no `[grassfield]` line in the nested log, shell
  log "no compositor plugin reply, running in degraded mode".
  Plugin 0.6.2-stages (Stages fix pass 2, R13 counter-review of 17208af, 2026-10-19, Hyprland v0.56.2 commit efb50993, host
  loaded by other agents' sessions, load average ~6): `soak.sh 360 stages` → PASS (log `.dev/soak-20261019-083846.log`:
  166 rounds, 33 moves into new strip stages, 23 swaps, 594 stages events, 17 minimize pairs all animated (3 skipped, no
  move seen); RSS 151.4 → 161.0 MB; no core dump; 0 grassfield exceptions; 86 seat warnings as designed). A first
  `soak.sh 360 stages` on another fresh instance ended at round 20 (`.dev/soak-20261019-082810.log`): the nested Hyprland
  vanished without a core dump, a crash report or a log line, a foot of the run was SIGKILLed at the same moment and
  xdg-desktop-portal-hyprland segfaulted on its lost connection; no OOM or systemd-oomd entry in the journal; cause not
  found (not reproduced). Stages on: `stages.sh` 51/51 (two runs, one with GF-REF only, one with GF-REF and WAYLAND-1),
  `minimize.sh stages` PASS; Stages off: `desktop_focus.sh` 26/26, `overview.sh check` 32/32 (a first run 31/32: the
  WAYLAND-1 probe window opened on GF-REF, the rerun passed). C2: `nested-up.sh --no-plugin` → `hyprctl grassfield`
  "unknown request", `hl.plugin.grassfield.stages(...)` errors (nil `grassfield`), 0 `[grassfield]` lines, shell log "no
  compositor plugin reply, running in degraded mode"; under an Exclusive layer `hl.dsp.window.close()` closes Hyprland's
  active window as usual (no Stages, nothing hidden).
  Plugin 0.6.3-stages (Stages fix pass 3, R13 counter-review #3 of e9ebc7f, 2026-10-19, Hyprland v0.56.2 commit
  efb50993, two outputs, host load ~2): `soak.sh 1260 stages` → PASS (log `.dev/soak-20261019-131315.log`: 764 rounds,
  152 moves into new strip stages, 108 swaps, 2579 stages events, 95 minimize pairs all animated, 0 skipped; Hyprland
  alive, RSS 161.0 MB from round 100 to the end; no core dump; 0 grassfield exceptions); `soak.sh 1260` with Stages off →
  PASS (`.dev/soak-20261019-133750.log`: 771 rounds, 96 minimize pairs, RSS 160.7 MB flat, no core dump, 0 exceptions).
  The Stages-on run used the build before the version-string change (code identical); the Stages-off run, the final
  `stages.sh` run and C2 used the 0.6.3-stages build.
  Plugin 0.7.0-cursor (cursor refresh, 2026-10-19, Hyprland v0.56.2 commit efb50993): `soak.sh 900` → PASS, exit 0 (log
  `.dev/soak-20261019-151502.log`: 546 rounds, 137 drags, 69 abandoned, 136 zoom pairs, 68 cancels, 68 closes, 68 minimize
  pairs all animated, 0 skipped; RSS 152.7 → 162.2 MB from round 100 to 500 → 160.8 MB at the end; no core dump; 0 grassfield
  exceptions; 320 seat warnings as designed) with `cursor_refresh.sh stress 880` running at the same time (7499 verb calls
  at 10/s, 250 `pointer.size` changes through the shell, 0 failed calls, `cursor-refresh` still advertised); then on the
  same build `overview.sh` 32/32, `desktop_focus.sh` 26/26, `minimize.sh` PASS, `cursor_refresh.sh check` PASS. C2:
  `nested-up.sh --no-plugin` → `cursor_refresh.sh baseline` PASS (FR39-FR40 row).
  Plugin 0.8.0-ovfocus (overview close focus, 2026-10-19, Hyprland v0.56.2 commit efb50993, GF-REF + WAYLAND-1): `soak.sh 1260`
  → PASS, exit 0 (log `.dev/soak-20261019-194150.log`: 732 rounds, 183 drags, 92 abandoned, 184 zoom pairs, 91 cancels, 91
  closes, 90 minimize pairs all animated, 1 skipped (no move seen); RSS 159.1 MB at rounds 600-700, 157.8 MB at the end; no
  core dump; 0 grassfield exceptions; 418 seat warnings as designed) with `overview_focus.sh stress 1200` running at the same
  time (4239 overview focus requests at ~4/s over the churned windows, 423 invalid, every one answered, `overview-focus` still
  advertised); `stress 180` alone afterwards: 647 requests, 2 floods of 100 each answered with one outcome. 0 i915 fence
  timeout or GPU hang lines in `journalctl -k` during the runs. C2: `nested-up.sh --no-plugin` → `hyprctl grassfield` "unknown
  request", shell "running in degraded mode", `overview_focus.sh baseline` safety PASS (FR41-FR43 row).
  Plugin 0.12.0-pointer (layer pointer focus after the merge with window tiling, 2026-10-22, Hyprland v0.56.2 commit efb50993,
  GF-REF + WAYLAND-1, host load 0.8-4.6): `soak.sh 600` (shortened C1 run) → PASS, exit 0 (log `.dev/soak-20261022-231710.log`:
  351 rounds, 87 drags, 44 abandoned, 88 zoom pairs, 44 cancels, 44 closes, 44 minimize pairs all animated, 0 skipped; RSS
  154.8 MB at the start, 163.1 MB at rounds 100-300, 161.8 MB at the end; no core dump; 0 grassfield exceptions; 201 seat
  warnings as designed); `layer_pointer.sh check` PASS on the same instance right after. C2: FR51-FR52 row. The 1 h and 8 h
  runs were not made for this build.
  **Nested Hyprland losses (C1 investigation).** The reviewer's `soak.sh 1260 stages` on e9ebc7f lost the nested Hyprland
  at round 554 (10:46:19). Findings: its log ends mid-stream with no shutdown line (a SIGTERM stop logs "Hyprland
  received signal 15" and "Hyprland has reached the end", as 60+ other nested logs of that day did), no crash report, no
  core dump, no kernel segfault or OOM line and no systemd-oomd action in the journal (previous boot, from 2026-10-18
  21:00); xdg-desktop-portal-hyprland segfaulted 0.5 s later inside `exit()` on its lost connection (a consequence, seen
  at every loss). Among the nested instances whose logs survived until the 11:31 power loss, five ended this way:
  2026-10-18 22:24 and 22:48 (another worktree, overview work, Stages never turned on), 2026-10-19 07:33 (a 9 s old
  instance, no Stages), 08:28 (fix pass 2's first soak, a foot of the run SIGKILLed at the same moment) and 10:46 (the
  reviewer). Two of five never used Stages, so the losses are not tied to Stages; a loss without any log line, core dump
  or crash report matches a SIGKILL from outside (the crash handler covers SIGSEGV/SIGABRT, SIGTERM is logged, an OOM
  kill is logged by the kernel). The sender of a SIGKILL is not recorded without root tools (audit, BPF): NOT identified.
  This pass ran each soak under a dev-only supervisor (scratch `.dev/fp3/supervise.py`, not tracked: it detaches from the
  agent's tools, makes itself the child subreaper and runs `nested-up.sh`, so Hyprland's wait status is recorded, and
  samples Hyprland every 10 s). Both 1260 s runs kept the nested Hyprland alive; it exited only at `nested-down.sh`,
  "exited with status 0". Samples (Stages on / off): RSS 151.2 → max 166.7 → 152.8 MB / 153.5 → max 166.4 → 152.5 MB after
  the run; fds 120 → max 177 → 141 / 128 → max 149 → 124; sockets back to 27 both times: no growth. The 11:31 stop was
  a power loss of the machine (external, not this pattern).
  Title textures are cached per window and rebuilt only when the title, scale or available width changes;
  drawing adds 6 rect pass elements and 1 texture per decorated window.
- Q1: `compositor/build-direct.sh tidy` must exit 0 with no diagnostics. 2026-10-22, plugin 0.12.0-pointer (merged tree, 47
  translation units; build-direct.sh now lists the tiling sources, which the tiling merge had added to CMake only): exit 0,
  0 diagnostics in the layer-pointer files, 3 `bugprone-unchecked-optional-access` warnings in the window-tiling code
  (`src/Tiling.cpp:159`, `:171`, `tests/TilingTest.cpp:106`), left to that feature's owner.
- Accessibility: titlebar buttons are compositor-drawn and not exposed to assistive technologies; keyboard
  equivalents exist (SUPER+W close, SUPER+ALT+F zoom).
- i18n: no plugin strings are shown except the degradation notifications (English, compositor-side).

## Activation model spike (2026-10-22): no-go on Hyprland 0.56.2

Goal (macOS model, `docs/specs/dock.md` requirement 21): an app may take the focus when its activation follows user input
(a link clicked in one app brings the browser forward); otherwise its Dock icon bounces and the focus stays. Grassfield keeps
`misc.focus_on_activate = true` (every request focuses); `false` would only mark every request urgent. Question: can the
plugin see each request with its origin and token validity and decide per request (focus when the token is valid and recent,
else urgent without focus)? Sources: the installed headers and the 0.56.2 binary (`objdump` of the handlers named below; no
Hyprland source is installed).

What Hyprland 0.56.2 does:

- xdg-activation (`src/protocols/XDGActivation.hpp`): a token's `set_serial`, `set_app_id` and the issued string are stored in
  `CXDGActivationToken` (`m_serial`, `m_appID`, `m_token`: private), the issued tokens in `CXDGActivationProtocol::m_sentTokens`
  (private). The commit handler issues a token for every commit (`CTokenManager::registerNewToken`, `sendDone`) without
  consulting the seat; the `activate` handler only looks the string up in `m_sentTokens` (unknown: "activate event for
  non-existent token"), erases it, resolves the surface to a window (else "non-window or gone surface") and calls
  `CWindow::activate(false)`. The serial is never compared with an input serial and the creating client is never compared
  with the focused one: every issued token is "valid", whoever asked and whenever.
- X11 `_NET_ACTIVE_WINDOW`: the XWM turns it into `CXWaylandSurface::events.activate`, a `CSignalT<>` with no payload (the
  source indication and the timestamp are not passed on), handled by `CWindow::activateX11` (private listener), which
  compares the window's PID with the focused window's (`CWindow::getPID`), asks `CXWaylandSurface::wantsFocus` and ends in
  `CWindow::activate(false)` (calls read from the binary; the branches between them not traced).
- `CWindow::activate(bool force)` (public): in call order in the binary, it checks Hyprland's focused window, posts
  `urgent>>ADDRESS`, emits the event bus `window.urgent` (`Event<PHLWINDOW>`, not cancellable), then reads
  `misc:focus_on_activate` and focuses. The per-window inputs of that decision are public in the headers
  (`CWindowRuleApplicator::focusOnActivate`, `m_suppressedEvents` with `SUPPRESS_ACTIVATE` / `SUPPRESS_ACTIVATE_FOCUSONLY`,
  `m_isUrgent`); how `activate` combines them follows Hyprland's documented rules and was not traced instruction by
  instruction.

What a plugin can see: only `window.urgent` with the window, after the decision inputs are gone (no origin, no token, no
serial, no timestamp), and before the focus. Every request kind looks the same there.

Ways to get the macOS behaviour, and why none is taken:

1. A function hook (`HyprlandAPI::createFunctionHook`) on `CWindow::activate` or on the activate handler (an unnamed lambda):
   patches Hyprland's code at run time, and even then the token's serial and creator are private and unchecked. Excluded
   (no patching of Hyprland).
2. From the `window.urgent` listener, set `SUPPRESS_ACTIVATE_FOCUSONLY` in the window's public `m_suppressedEvents` when the
   request does not "follow user input", and clear it afterwards: the bit is owned by window rules (`suppress_event`), so a
   rule update in between would be lost or clobbered; and "follows user input" could only be guessed from the timing of the
   last key or button press (no token data): a slow browser start would bounce instead of coming forward, a background app
   asking right after a click elsewhere would steal the focus. Not the token rule asked for; not a documented hook.
3. Replace Hyprland's `xdg_activation_v1` global with the plugin's own (as for the appmenu global, FR18) to check serials
   itself: Hyprland's global, token list and the seat's serial history are private, clients bind whichever global they see
   first, and live tokens would break at unload. Invasive, no graceful degradation.

Decision: **no-go**, nothing implemented; `focus_on_activate = true` stays (activation always focuses; urgency without
activation still bounces). Needed upstream for a later attempt: Hyprland validating the token (serial from the focused
client's recent input, as other compositors do) and exposing the result, e.g. a cancellable event bus `window.activate` with
the window, the source (xdg-activation, X11, foreign toplevel) and the validity; the plugin decision would then be a small pure
rule (valid and recent: focus; else `urgent` only) with graceful degradation (no event: Hyprland's behaviour).

### Activation requests while the person types (2026-12-25, A11-09)

Hyprland 0.57 gives the front only to a request whose token carries the serial of an input its application received, and marks the others
urgent (the Dock shows it). It keeps the last few hundred serials, however old, and an X11 application's request carries none, so a message
that arrives or a page that has loaded could still take the keyboard in the middle of a sentence. `hl.plugin.grassfield.typing()`
(core/Typing.hpp `CTyping`: at least two typed keys within three seconds, no click, Return, Escape, function key or shortcut since) says whether the person types, and
`config/hypr/grassfield/attention.lua` uses it: Hyprland emits `window.urgent` before it reads the window's own `focus_on_activate`, so the property is
set there, and taken back once the person has stopped. The window keeps its mark; it takes the front by a click on its tile, as any other. A link
followed or a file opened (a click, Return) brings its window forward as before. No key is stored: the class keeps two times.
Tests: `compositor/tests/TypingTest.cpp`, `tests/shell/placement_windows.sh`.

## Plugin work item: client chrome (ADR-0015)
Grassfield apps draw their own lights and toolbar (grassfield-ui `WindowControls` / `UnifiedToolbar`) and tag their window
with an xdg-toplevel tag (`browser`, `settings`, `viewer`, `info`; apps/windowchrome.h). The plugin steps aside for those
windows. Full text and rationale: docs/decisions/ADR-0015-unified-toolbar.md, "Implementation: app side ... and the plugin
work item". P1-P7 are implemented (`core/ClientChrome.*`, `ClientChrome.*`, `Titlebar.cpp`, `core/Stages.*`, `Theme.hpp`;
plugin 0.14.0), P8 since GF-056 part 2, P9 (an app whose decoration requests prove a bar of its own) since the 1.0.0-rc6
report; the app side, S1-S3 and H1 were done before. Unit tests: `tests/ClientChromeTest.cpp`.
A window tagged after it mapped (a rule change) loses its strip on `window.updateRules`; its bridges P4 and P5 check the tag
when they run, P8 is re-evaluated there.

| Id | Change | Test |
|---|---|---|
| P1 | `isClientChrome(window)`: the window's Hyprland tags hold `grassfield-client-chrome` (a dynamic tag prints with `*`); `Titlebar::shouldShow()` is false for it; re-evaluated on `window.updateRules`; never `decorate = false` | GTest on the predicate; `client_chrome.sh` assertion 3 |
| P2 | gfc/1 feature `client-chrome` (additive, ADR-0007), advertised only when P1 is registered | `Protocol.*` GTest |
| P3 | Stages band (`core/Stages.cpp:486-489`, `Stages.hpp:49`) uses P1: band 0 for a tagged window | `StagesTest`, `stages.sh` |
| P4 | `requestMove` for tagged windows: a zoomed window restores its remembered box under the pointer at the same grab ratio, then moves (FR8 for the app-drawn row). Done: the press is recorded before Hyprland handles it (the window is still zoomed then); the move request that answers it (same window, button held, within 3 s) leaves the zoom if Hyprland's own handler did not, places the floating size by `titlebar::unzoomedDragBox`, then ends the move Hyprland started and begins one from there (`CLayoutManager::endDragTarget` / `setTargetGeom` / `beginDragTarget`) | `ClientChromeZoomedDrag.*` GTest; `client_chrome.sh` assertion 10 |
| P5 | minimize bridge for tagged windows: `stateChanged` with `requestsMinimize` runs the FR6 path (`minimize-request`, `special:minimized`) | `client_chrome.sh` assertion 5 |
| P6 | the plugin titlebar's green button with Alt held: true full screen (`FSMODE_FULLSCREEN`), glyph = full-screen arrows while Alt is held over the group (REQ-ADR0002-6, plugin part). The way back (review 2026-10-23: no pointer way out of full screen): the pointer within 2 px of the monitor's top edge reveals the window's titlebar, square, over its content, below the shell's menu bar (`grassfield-menubar` layer height on that monitor, at most 64 px; 0 without it); it stays while the pointer is within 8 px below it or a press on it is held, and goes with the full screen. A Split View member's titlebar (tiling step 6e, ADR-0036 D73-D75) is away the same way: the pointer at the top edge over its half reveals that half's bar alone, the other half's comes when the pointer moves across within the bar's band (the revealed bar keeps the gap between the halves), and no other bar comes while a press on a revealed bar is held; a left press away from its lights drags the member, hanging below its bar (swap over the other half, else back in its half). Its zoom light (arrows) leaves full screen, close closes, minimize is grey and inert (macOS). Hyprland 0.56.2 draws no decoration on a full-screen window and places decoration input above the window, outside the monitor, so the revealed bar is drawn at `RENDER_POST_WINDOWS` (under the overlay layers) and its presses are taken on the bus: a press inside it and the release of that press are cancelled together. `CInputManager::onMouseButton` returns right after the bus when an event is cancelled, before it records the button as held or released (read from the binary: the `cancelled` test follows `emitInternal`, the held-button list is touched after it), so the pair leaves Hyprland's held-button state unchanged; a release still owed when the same button is pressed elsewhere was lost and is forgotten (never cancel a release Hyprland expects). The bus event names no device and Hyprland's held buttons are per button, so a press is taken only when no device holds that button already (another device's release of the same button can then never be mistaken for the bar's). What Hyprland holds is known only once the plugin has seen it hold nothing (`core CHeldButtons`): until then no press is taken (a button held when the plugin loaded would otherwise delay its device's release behind a bar press). While the session is locked no light acts, an armed one included, and nothing is logged. Each press over the revealed bar logs one INFO line, with no position: taken (and which light), or left to Hyprland and why; each release of an armed light whether it acted. Never revealed while the session is locked, while the client confines or locks the pointer (`CInputManager::isConstrained`: a game that scrolls at the screen's edge must not meet a working close light), during a move or resize (`CDragStateController::mode`) or a drag and drop, or under a special workspace shown on the monitor; never taking a press under a layer popup or an Overlay layer (review of part B, 2026-10-24). The cheap test (the pointer at the top edge) runs first on every motion. Logic pure (`core/ClientChrome.*`: `nextRevealed`, `lightAvailableInFullscreen`, `CRevealPresses`). Since tiling step 6c (ADR-0036 D65) the plugin posts `titlebar-reveal` {output, revealed} on each change of the outputs with a revealed bar (its reveal, its going away, the window leaving full screen or closing, the unload), and the shell's menu bar there comes into view with it and leaves with it. Not covered: direct scanout of a full-screen window (no composition, so no bar) | `ClientChromeZoomLight.*`, `ClientChromeFullscreenTitlebar.*` GTests; `zoom_restore.sh` cases 6 and 7 (7: a click where the light would be, coming from below, stays the window's; top edge then the light leaves full screen); `fullscreen_reveal.sh` (a mouse-reporting foot gets neither the press nor the release of a click on the bar; minimize inert; an Overlay layer over the lights keeps its press; nothing while locked; the way out) |
| P7 | the light constants come from `window.*` of `ui/tokens/tokens.json` (generated, or a GTest comparing `Theme.hpp` with it) | GTest |
| P8 | minimize capability (GF-056 part 2): GTK4 greys a minimize button the compositor does not offer, and Hyprland 0.56.2 sends every toplevel `wm_capabilities` fullscreen and maximize, once, from `CXDGToplevelResource`'s constructor (read from the binary). A tagged window, while the P5 bridge runs, is sent `wm_capabilities` again with minimize added (`core wmCapabilities`: fullscreen, maximize, minimize; the protocol's enum), then Hyprland's own full configure (`CXDGToplevelResource::setSize` with `m_pendingApply.size`: an `xdg_toplevel.configure` with its current states, then the `xdg_surface.configure`; no early return in the binary). A bare `xdg_surface.configure` is not enough: GTK4 then applied an empty state set (no longer activated or tiled). The toplevel's `wl_resource` is private: found among its client's resources (`wl_client_for_each_resource`, class `xdg_toplevel`, `CXDGToplevelResource::fromResource`); a resource is read with `fromResource` only when it is an `xdg_toplevel` of v5 or later that still has its user data (`core capabilityCandidate`: `fromResource` reads the user data without a check, and it is null while the resource is destroyed). Nothing below xdg_toplevel v5: a window whose resource is not found is remembered as unreachable and never walked again (`core needsTell`). Sent at map (`window.open`) and on `window.updateRules` only when the answer changes; on unload every window told minimize is told Hyprland's own capabilities again (C2: the button greys again), and so is a window told minimize when it unmaps (`window.close`; the event only, its next map carries it in a new configure sequence), so that a toolkit that hides a window and keeps its toplevel cannot keep a minimize button nothing answers after an unload. The click sends `set_minimized`, which P5 routes to the titlebar light's path | `ClientChromeCapabilities.*` GTests (the candidate test, told once, unreachable never again); `third_party_chrome.sh` (Nautilus's own minimize minimizes to the Dock tile and the tile restores it); nested by hand: unload and load with Nautilus open (WAYLAND_DEBUG `wm_capabilities` array[12] / array[8] / array[12], the button enabled / grey / enabled, the window stays active at its size) |
| P9 | the decoration the client negotiated (owner report on 1.0.0-rc6: Telegram and the ArtCraft suite showed two title bars; Google Chrome, not in S1b, too). The protocol is read first, but it tags a window only when it proves the client draws a bar of its own (core `drawsOwnTitlebar`; review of 3ca47a4b, which tagged on any xdg client_side request and on "nothing negotiated", and so took the only bar from imv and from `foot -o csd.preferred=client`): a KDE server-decoration request for client mode (`org_kde_kwin_server_decoration.request_mode` client: GTK 3 header bars), or a client that bound one of the two decoration managers (`zxdg_decoration_manager_v1`, `org_kde_kwin_server_decoration_manager`), holds no decoration object of either protocol and draws a frame of its own (a GTK 4 or libadwaita header bar, whose shadow is the frame: GTK 4.24.2 binds KDE's manager and makes no object for it, `WAYLAND_DEBUG` trace of 2026-12-29; Qt's frameless window with its own title bar: Telegram; manager and objects are found once at map by a walk of libwayland's public list of the client's resources, interface names compared, so this does not depend on Hyprland's private containers; a client whose other window is decorated through the protocol keeps the plugin's bar on its frameless one). A frame of its own (core `frameRead`, `CFrameEvidence`; rc7 audit R7-REQ-01, ADR-0015 amendment 2026-11-08): the window's xdg geometry (`CXDGSurfaceResource::m_current.geometry`, public) lies inside its surface (`CWLSurfaceResource::m_current.size`) by at least `kFrameInsetMin` (2 px) on one side or more and nowhere outside it. The read at the map decides, and a frame read at the first buffer (or on four consecutive commits) is kept for the window's life (the fixture of `frameless_chrome.sh` came back from a maximize without its margins, its bar still its own: F6); any other answer changes only after two consecutive commits that contradict it (a geometry reaching outside the surface proves nothing), and a bare geometry while the window is zoomed or in full screen does not count against a frame (a client drops its shadow there). The plugin's start over windows already mapped reads no first buffer: such a frame stays removable. QtWayland sends a shrinking window's geometry before its buffer (review of c36220a3), so one commit can read a frame that is not there: one read alone never tags a window; xdg-shell defines that geometry without client-side decoration parts such as shadows, and Telegram's lib_ui declares its shadow to QtWayland as custom margins. QtWayland negotiates the same for every frameless window, so a Qt frameless window that draws nothing (no margins: its geometry is its whole surface) keeps the plugin's titlebar. An xdg-decoration client_side request proves nothing on its own (imv and foot ask for it and draw no bar; Chromium tells its two title bar modes apart only through it, which P9c reads for the apps its session rule marks), nor does a client that bound no manager (a bare client): these keep the plugin's titlebar, as do a server_side request, an xdg mode left to the compositor, KDE server, and a KDE object without a client request. Invariant: no window ends up with neither the client's bar nor the plugin's; when the protocol cannot tell, the plugin's bar stays (a second bar can be fixed by S1b, a missing one cannot be fixed by the user). Frameless Electron stays in S1b; Chromium and Google Chrome are P9c's. Hyprland 0.56.2 answers server_side to every request of both (read from the binary: `xdgModeOnRequestCSD`, `kdeModeOnRequestCSD` return 2) and keeps the client's request in `CXDGDecoration::mostRecentlyRequested` and `CServerDecorationKDE::m_mostRecentlyRequested` (public); the objects themselves sit in private containers (`CXDGDecorationProtocol::m_decorations`, keyed by the `xdg_toplevel` resource; `CServerDecorationKDEProtocol::m_decos`), reached through an explicit instantiation's member pointers (C++ allows naming a private member there; the types are checked against the installed headers at compile time), read on the compositor thread only, never kept. The `xdg_toplevel` resource is found once per window by the P8 walk for any version (core `toplevelCandidate`) and only compared as the map key. Read at map, at a commit of the window's xdg surface that changes its surface size or its window geometry (every commit costs the watch entry's lookup, a scan of the watched windows, three weak-pointer locks, the frame read and two comparisons; xdg-decoration objects must exist before the first buffer, and the GTK 3 header bar's KDE request is there at map, decorations.sh D7; a later switch, or a frame drawn from a later commit, is read at that commit) and on `window.updateRules`. The surface and toplevel listeners hold the watch entry's key (the window's address), never a pointer of the window or its toplevel (rc7 Q1: clang-analyzer-cplusplus.NewDelete followed the release of such a copy into a use after free that could not happen; a closure without a counted pointer leaves nothing to follow). The plugin's tag is static (a rule evaluation keeps it), added only when no tag is there and the only one it removes (core `tagChange`): when the client asks for server-side decorations again, when the window closes and at unload (C2); S1b's rule tag is never removed. A tagged window's own maximize request is the plugin's whoever suppressed it (S2's rule suppresses every app id outside S1/S1b, so the plugin did not set the flag for Telegram). One DEBUG line per change (request budget). X11 windows keep `_MOTIF_WM_HINTS` through Hyprland (`m_X11DoesntWantBorders`) | `ClientChromeDecoration.*` GTests; nested `decorations.sh` (foot, foot with `csd.preferred=client`, imv, xdgact server_side, xdgact client_side, xdgact binding no manager, xdgact binding the manager without an object and drawing nothing else, a Qt frameless window that draws nothing, a plain Qt window and a plain GTK 3 window keep the strip; xdgact binding the manager without an object with a frame of its own and a GTK 3 header bar get the tag; a capture on the headless output: the strip above foot, foot csd, the unbound client and the Qt frameless window, none above the framed client; unload removes only the plugin's tag, reload adds it again); nested `frameless_chrome.sh` (a real QtWayland frameless window that draws nothing keeps the strip, one with its own bar and custom margins is tagged and stays so maximized; Firefox's own frame and its Title Bar mode as GTK 3 stand-ins; a capture) |
| P9c | Chromium-family browsers (ADR-0015 amendment 2026-12-09; Omarchy 4.6 sets `browser.custom_chrome_frame = false`, "Use system title bar and borders", in every Chromium-family profile, and the class rule then left the browser with no controls at all). Since owner decision Q-43 (2026-12-12) the session's stand-in (`packaging/session-bin/chromium`) sets that pref back to true, while the browser is not running, so the browser draws its own frame and the capsule in its tab strip. Since owner decision OD-4 (2026-12-14, GF-RQ-100 and GF-RQ-402) it does so in the profile Chromium will open (`--profile-directory`, else `Local State`'s `profile.last_used`, else `Default`) and in every profile `Local State` lists (`profile.info_cache`, `profile.profiles_order`), and it imposes Grassfield's appearance there: `extensions.theme.system_theme` 1 (the GTK appearance, which draws the capsule) and the user's colour theme cleared (`extensions.theme.id` to "", `browser.theme.user_color2`, `color_variant2`, `is_grayscale2` removed; `color_scheme2` kept). **A custom Chromium theme is replaced by Grassfield's appearance**; the old file is first copied to `Preferences.grassfield-backup` beside it; a profile that does not parse, a link or one of another owner is left untouched with a line on stderr; `Local State` is only read; the plugin's capsule stays for a browser started otherwise or still running with the system title bar (tests/shell/browser_session.sh). The session rule `gf-csd-chrome` marks `chromium` and `google-chrome` with the tag `grassfield-csd-chrome` (core `kCsdTag`, not `kTag`: the mark alone never withholds the capsule). On a marked window with an xdg-decoration object, core `drawsOwnTitlebar` answers from the latest xdg request alone: client_side, its own frame and its own close, minimize and zoom in the tab strip, so the plugin adds `grassfield-client-chrome` as in P9; server_side (the system title bar), a mode left to the compositor or any other value, so the plugin's capsule. A KDE client request still proves a header bar first; without an xdg object the general P9 rules decide. Measured nested (Hyprland 0.57.2, Chromium 159.0.8154.58, `WAYLAND_DEBUG=client`, a throwaway `--user-data-dir` whose `Default/Preferences` holds `custom_chrome_frame`): false asks `set_mode(2)` and sets a whole-surface window geometry; true asks `set_mode(1)` and insets its geometry for its shadow; both bind `zxdg_decoration_manager_v1` and the KDE manager and make no KDE object. The request is the signal and not the frame read: Hyprland tells the browser it is maximized and tiled, and its own frame then drops its inset at once (`set_window_geometry(0, 0, 1036, 529)` measured) while still drawing its controls. The profile's `Preferences` is never read (it is the browser's private state, written back when it exits, and it says nothing about an `--app` window or a profile chosen by flag). Read at map, at a commit that changes the surface size or the window geometry and on `window.updateRules`. Known limit (measured): switching the option from the tab strip's menu sends no new `set_mode` and no new geometry for a window already open, so that window keeps what it opened with until it is closed (no controls after a switch to the system title bar, two sets after a switch back); a window opened afterwards (Ctrl+N: `set_mode(2)`, the capsule) and the next start follow the option. The browser keeps its maximize exemption (S2): its own zoom control, when it draws one, sends the request. Secondary windows (measured nested, Chromium 159, both modes): a `window.open` popup, detached DevTools and the Task Manager carry the class, ask server_side and draw no controls, so they get the capsule (one set); Picture in picture sets no app id (class ""), has a localized title (en-US "Picture in picture", fr "Mode PIP (Picture-in-Picture)", de "Bild im Bild", es "Imagen en imagen"), asks client_side in both modes and draws its own close and back-to-tab buttons; no rule can name it, so the plugin counts a window without an app id as marked when a mapped window of the same Wayland client carries the mark (core `csdChrome`) and tags it while it asks client_side (before, it showed the capsule as well: two sets). An empty class with client_side alone was rejected: a client without an app id that asks client_side and draws nothing would lose every bar. Limits (review of 57238e27): the window without an app id is read again only at its own size or geometry commit or its own `window.updateRules`, not when the marked window closes or loses its mark, so a Picture in picture left open after every marked window has closed gets the capsule at its next size change (two sets, never none); a `--app` web app started alone has only `chrome-*` windows, which carry no mark, so its Picture in picture keeps two sets (as before P9c); any other top-level window without an app id on a marked browser's connection follows its own xdg request the same way (none other was seen). The mark is on the window at the plugin's first read (window.open): the rule runs before it (`chromium_frame.sh` K0, from the plugin's DEBUG line after Hyprland's map line) | `ClientChromeDecoration.AMarkedBrowserDrawsItsOwnBarExactlyWhileItAsksClientSide`, `.TheCsdMarkDecidesOnlyForAMarkedWindowWithAnXdgObject`, `ClientChromeTag.TheCsdMarkIsNotTheClientChromeTag`, `ClientChromeDecoration.AWindowWithoutAppIdOfAMarkedBrowsersClientIsMarkedToo` GTests; `tests/shell/client_chrome_rules.sh`; nested `tests/compositor/chromium_frame.sh` (both modes: request, mark, first-read order, tag, strip, capture; Picture in picture in both modes and in French; a `--app` window as the negative control) |
| P9d | clients that need to hear for a moment that they are not maximized, and the engine of a browser or an Electron app (audit of 2026-12-25, A3-36, A2b-04, A11-16). Hyprland tells every xdg window that it is maximized, floating or not (H21); a client then drops the shadow round its own frame, and it must stay so: Hyprland draws a surface whole, so a window told the truth showed its shadow's margin inside its box and lost as much on its right (measured with GNOME Calculator and Chrome). Chrome sends `unset_maximized` when its zoom button is pressed and nothing more until it sees an answer, so its button worked once: after the zoom the plugin answers "not maximized", then "maximized" again at the first commit that shows the answer. A GTK 4 app closed while it believed it was maximized asks for it at its next start and opens without its shadow, the proof that it draws its own bar, and got the plugin's bar too: a window whose client knows KDE's decoration protocol only and made no object (core `asksForFrame`) is told once at its map that it is not maximized; its shadow proves the frame and it is told again (at most `kNormalCommitsMax` commits); one that shows none keeps the plugin's bar. The app id is remembered for the session (`framedApps`). `gf-csd-chrome` names the other Chromium browsers (Brave, Edge, Vivaldi, Helium, the beta and dev builds). Another window of Chromium's engine (Electron) is known by the file beside its program (`chrome_100_percent.pak`, core `enginePakPath`), looked for once per window, never by a title; its xdg request then tells which bar it draws, as Chrome's; not a window of fixed size nor a browser's web app. Tests: `ClientChromeDecoration.*`; tried on Hyprland 0.57.2 |
| D78 | Zoom is Fill for client chrome (ADR-0036 D78 amended, ADR-0015 amendment 2026-11-03): while `window-tiling` is advertised a tagged window's own maximize request (`set_maximized` / `unset_maximized`, which Hyprland toggles whatever its value) is the plugin's: `SUPPRESS_MAXIMIZE` set on the window by the plugin only when it was not set (core `ownsMaximize`), again at map, on `window.updateRules` and once the IPC registered, cleared only if the plugin set it, at unmap and at unload (C2: Hyprland's maximized mode again); the `stateChanged` listener (P5's) turns `requestsMaximize` into `gf::tiler::zoom` (Fill and back); a request in full screen is ignored, and one within `kMaximizeEchoMs` (1 s) of leaving full screen is the client's echo, swallowed (core `maximizeEcho`, as Hyprland's `m_suppressNextMaximize`) | `ClientChromeZoom.*` GTests; nested `zoom_fill_apps.sh` (Settings, Files), `client_chrome.sh`, `third_party_chrome.sh` |
| S1 (done) | `config/hypr/grassfield/windows.lua`: `hl.window_rule({ name = "gf-client-chrome", match = { class = "^org\\.grassfield\\.(Files|Settings|Preview|Store|Activity)$", xdg_tag = ".+" }, tag = "+grassfield-client-chrome" })` | `tests/shell/client_chrome_rules.sh`; `just check-config`; `client_chrome.sh` assertion 2 |
| S1b (done, GF-056; the fallback since P9) | `gf-client-chrome-third-party`: the same tag on third-party apps whose own close, minimize and zoom work (Evince, Nautilus, Obsidian; Sanaga, the session's browser, since the owner's report on 1.0.0-rc13 (GTK 4 makes no decoration object for a header bar, so P9 knows it by its shadow's margin alone, which a window that opens maximized does not show at first: P9d; its controls: the owner checks them); Claude Desktop, `com.anthropic.Claude`, since the owner's report of 2026-12-18 (Electron, frameless, its controls in its toolbar with no frame margin: ADR-0015's accepted trade-off; its controls not verified on the dev machine); Grassfield Notes since the audit of 2026-12-24 (a winit window draws no frame of its own; the app draws the capsule in its bar in a Grassfield session); Chromium's browser window and Google Chrome left for P9c on 2026-12-09, ADR-0015 amendment of that date: listed, their system title bar had no controls at all; Firefox left on the rc7 audit, ADR-0015 amendment 2026-11-08: listed, its "Title Bar" mode had no controls at all; P9 tells its two modes apart, and it keeps its maximize exemption; ADR-0015 amendment 2026-10-25 thought Hyprland 0.56.2 gave no usable per-window decoration signal, P9 reads it; kept as the fallback for these apps without the plugin's P9 and as their maximize exemption; Nautilus's minimize needs P8), exempt from the maximize suppression (Evince's zoom request was suppressed untagged); the session's GTK button layout is `close,minimize,maximize:` (packaging/dconf), locked in Grassfield's own dconf database since 2026-12-09 (Omarchy 4.6 writes `:` to the user's database; the Omarchy session keeps reading it) | `tests/shell/client_chrome_rules.sh`; `tests/shell/dconf_profile.sh`; `tests/compositor/third_party_chrome.sh` |
| S2 (done) | `gf-no-maximize-event` matches every class but the S1 list, `gf-no-maximize-event-untagged` every window without an xdg tag: only an S1 window (a client-chrome one) is exempt (Q4: its zoom is honoured; another toolkit's tagged window is not, review 2026-10-23) | `client_chrome_rules.sh`; `client_chrome.sh` assertion 6 |
| S3 (done) | windows of role `info`: `match = { class = "^org\\.grassfield\\.Files$", xdg_tag = "^info$" }, rounding = 12` (titlebar style, Q5) | `client_chrome_rules.sh`; `getprop rounding` |
| H1 (done) | shell: `shell/overview/OverviewWindow.qml` band 0 for tagged windows when `client-chrome` is advertised (`ClientChrome.js`); P3 must use the same tag | `tests/unit/tst_clientchrome.qml` + nested Overview shot |

Degraded behaviour: without the plugin the app's lights and toolbar are drawn all the same (close, drag, zoom through
xdg-toplevel requests; minimize has no effect, spike step 6; a GTK4 app's minimize button is greyed: Hyprland's own
capabilities, no P8). With an older plugin that lacks P1 the strip is drawn above the
app's toolbar (plugin and apps ship from one release). `tests/compositor/client_chrome.sh [--no-plugin]` is the nested
scenario: its header lists which assertion needs which item; assertions 3 (no strip, P1), 5 (minimize bridge, P5), 10
(zoomed drag, P4) and 11 (feature, P2) need this plugin, 9 (unload and reload) is run by hand. P6 is case 6 of
`tests/compositor/zoom_restore.sh` (Alt held with `scripts/dev/keys.sh`). P3 also gives the tiling and restore frames no
band above such a window (`Tiling.cpp`, `Minimize.cpp` restore). P7: `ui/tools/gen-tokens.py` writes the `window` group into
`ThemeTokens.hpp`; the colours come from it and `Theme.hpp` checks the metrics against it at compile time.

## Work item GF-116: no restore and no window focus while the session is locked (open, compositor-engineer)

Found by GF-AUDIT-001 SEC-13 / DT-12 and re-read for wave 3 (security-engineer, 2026-10-24; this item is the plugin part,
the shell part is done: every shell surface refuses while locked, `docs/specs/security.md` "Nothing opens over the lock").
Every plugin focus path asks `gf::deferredFocus` first (`DeferredFocus.cpp` `focusWindow` refuses while
`windowFocusRefused()`; Stages and OverviewFocus gate on `sessionLocked()`), except the minimize restore:
`Minimize.cpp` `restore(address, target)` moves the window back and then calls `Desktop::focusState()->fullWindowFocus(w,
Desktop::FOCUS_REASON_OTHER)` directly (after the `alpha(WINDOW_ALPHA_MOVE_FROM_WORKSPACE)` warp, before
`alterZOrder("top")`). `hl.plugin.grassfield.restore("0x<addr>", …)` is callable by any process of the user through
Hyprland IPC, also while locked. Hyprland 0.56.2's `CFocusState::rawWindowFocus` refuses the keyboard under a session lock,
so no key reaches the window today, but the window is un-minimized behind the lock and the plugin asks for a focus the
rule says it never asks for. macOS: nothing un-minimizes while the screen is locked.

Change (precise):
1. At the top of `restore()`, after the address lookup: `if (gf::deferredFocus::sessionLocked()) { gf::logRequest(Log::INFO,
   "restore {:x}: refused while the session is locked", address); return; }` before `takePlace(w)`: the window stays on
   `special:minimized`, its recorded place is kept, no state is posted (the Dock's tile stays as it is).
2. Defence in depth for the focus line: `if (const auto focus = Desktop::focusState(); focus &&
   !gf::deferredFocus::windowFocusRefused()) focus->fullWindowFocus(w, Desktop::FOCUS_REASON_OTHER);` (Hyprland refuses the
   same cases, so nothing changes while unlocked; under an Exclusive layer the window is raised but not focused, as
   Hyprland already decides).
3. Optional, same rule: `minimize()` refused while locked (the shell's `windows minimize` IPC already refuses).
Tests: a core unit test of the decision if it moves to `core/` (`restoreAllowed(locked)`), and DT-12 in nested (bare):
minimize a test window, `qs ipc -p shell call lock lock`, then `scripts/nestctl dispatch
'hl.plugin.grassfield.restore("0x<addr>",0,0,10,10)'` → Hyprland log `restore …: refused while the session is locked`, the
window still on `special:minimized` (`scripts/nestctl -j clients`), keys typed with `wtype` reach only the lock field.

## Drag picture
The picture of a drag and drop stays where it was taken (audit of 2026-12-25, A4-14; `DragIcon.cpp`, `core/DragIcon.hpp`, `tests/DragIconTest.cpp`).
Hyprland 0.57.2 draws it at the pointer plus the offset of the picture surface's last commit (`renderDND`), and loses that offset: a client asks
for it with `wl_surface.offset`, then attaches the buffer, and Hyprland's handler of `wl_surface.attach` writes its x and y, always (0, 0) since version
5, over it. An offset is also relative to the buffer before it (`wayland.xml`), so the picture stands at their sum. Every picture dragged from a Qt app had
its corner at the pointer. The plugin reads the offsets from the requests (libwayland's public protocol logger, as the toplevel drag above: every other
message leaves at the first comparison), adds them up and leaves the sum in the surface's state, which is what Hyprland reads. Every other surface is let go at its first commit with a role (Qt commits the picture once before it starts the drag). At most 16 new surfaces of one
client are watched this way (stability audit of 2026-12-30, ST-P03; core `kMaxWatchedPerClient`): the oldest that is no drag's picture goes first. Without the plugin the picture
is drawn as Hyprland does.

## Known limitations (honest, user-visible gaps vs macOS)

- Activation: a request with an old serial, or of an X11 application, still takes the front when the person is not typing (Activation requests
  above): Hyprland does not tell how old the input is.

- Titlebar join (FR3): a thin 1-px arc remains on XWayland windows and translucent windows show lighter corner squares.
- Capture privacy (FR59): macOS leaves a window hidden from captures as it is on screen; here, while a capture of the
  display runs, such a window's titlebar join shows the bar colour, its bar no title, its overview or Stages miniature a
  black surface, and its minimize animation is not played, on screen too (Hyprland 0.56.2 has no capture-only drawing).
  The look ends at most a second after the capture.
- Titlebar below the menu bar (FR56): during one of Hyprland's own moves (an app's move request, as Chromium's tab strip
  asks, or SUPER+drag) the window passes under the menu bar and is moved down at the release (about 23 px for Chromium's
  strip); macOS holds the title bar below the menu bar for the whole drag. Hyprland 0.56.2 offers no hook during its drag.
  Keyboard moves and resizes are not held.
- One title bar per window (P9): the protocol tells "a bar of its own" only for a GTK header bar or any GTK client-side frame
  (KDE client request: Firefox's own frame) and a client that bound a decoration manager without asking for anything and
  draws its own frame (Qt's frameless window with its shadow margins: Telegram). A client that asks xdg client_side and
  draws its own bar, but is in no list (an Electron or SDL app that hides its frame), keeps the plugin's bar above its own:
  two bars, fixed by adding its app id to S1b; so does a frameless app that draws its own bar without any frame margin (or
  a Telegram built with `DESKTOP_APP_DISABLE_PRIVATE_QT_API`). Telegram is not in S1b: with its "Use system window frame"
  option it is a plain Qt window that keeps the plugin's bar, so the list would leave it without one. The ArtCraft suite:
  NOT verified (its app ids are unknown here; owner check: `hyprctl clients -j` class while it runs, then S1b if its bar
  doubles). A frameless window that draws nothing gets the plugin's titlebar (rc7 audit R7-REQ-01: every window has its
  controls), a splash screen or a panel made that way included; one that draws its own frame (a shadow) and no controls (a
  launcher) gets none, the app having taken the whole frame. A KDE server-decoration object without a client request is
  read as server-side (Hyprland keeps 0 for both "never asked" and KDE's "none"). An app in S1b that asks for server-side
  decorations still gets no plugin bar, so an app with a system title bar mode does not belong there: Firefox left S1b for
  that reason and is P9's (NOT VERIFIED with Firefox itself: not installed here), and Chromium and Google Chrome left it for
  P9c on 2026-12-09 (the 2026-11-08 note that Chromium asks client_side in both modes no longer holds: Chromium 159 asks
  server_side on its system title bar, measured nested; Omarchy 4.6 puts every profile there). A Chromium build that asked
  client_side in both modes again would leave its system title bar without controls, as the class rule did for every build
  before this change (never worse than before); `tests/compositor/chromium_frame.sh` fails on it. P9 reads two private Hyprland containers: a Hyprland that renames or retypes them fails the plugin's build
  (the member pointers are checked at compile time); one that keeps their types and changes their meaning makes the
  lookups miss, and then GTK header bars get two bars again (Evince, Nautilus are in S1b) while every other window keeps
  the plugin's bar: never none. See ADR-0015's amendment of 2026-11-07.
- Chromium and Google Chrome on Wayland: dragging a tab (also the only one) is Chromium's own drag and drop, which moves a
  window only through `xdg_toplevel_drag_v1` or `zcr_extended_drag_v1`; Hyprland 0.56.2 has neither, so the tab came off into
  a new window that did not follow the pointer and nothing tiled (measured in nested with Chromium 155, URR-030). Since FR58
  the plugin serves `xdg_toplevel_drag_v1` (verification pending the integrator's nested run). What stays: touch and tablet
  drags move nothing (the plugin follows the pointer only); a window dragged across outputs takes the Desktop of the output
  it is dropped on only at the drop. The empty part of the tab strip asks Hyprland's move (`xdg_toplevel.move`) and tiles
  like any window (TL16; `tiling.sh` case chromium).
- Browsers' traffic lights (R7-OMA-01, R7-FUN-04; owner decisions 2026-11-08): Chromium and Google Chrome draw the Grassfield
  GTK theme's lights only in their GTK appearance, and never under Omarchy's machine policy BrowserThemeColor (`color.json`),
  whose colour theme replaces the lights in every profile (measured in nested with a mount namespace). A new Chromium
  profile defaults to GTK only when `base::nix::GetDesktopEnvironment` reads a GNOME-like desktop from `XDG_CURRENT_DESKTOP`
  (`prefs::kSystemTheme`, `ui::GetDefaultSystemTheme()`; the Grassfield session reads as OTHER, whose default is Classic).
  Chromium reads its policies only from `/etc/chromium/policies/managed` and `/etc/opt/chrome/policies/managed` (compiled in;
  no flag or variable moves them) and `initial_preferences` only next to the executable, so a file in either place is
  machine-wide and reaches the Omarchy session. The package therefore installs nothing in `/etc`: the Grassfield session
  starts the browsers through `packaging/session-bin/chromium` (first in PATH in that session only, link
  `google-chrome-stable`, and a session-only desktop entry `/usr/share/grassfield/xdg/applications/google-chrome.desktop`,
  because Google's names its binary by absolute path). The stand-in (1) creates `<profile>/Preferences` with
  `extensions.theme.system_theme` 1 and `profile.created_by_version` (the installed browser's version, so Chromium does not
  treat the profile as an old one) only when that file does not exist (a new profile; the macOS model: the system default
  until the user chooses; an existing profile and its later choice are never read or written; created with noclobber, so a
  planted link is not followed), and (2) only where a `color.json` exists, runs the browser in a private mount namespace
  (`/usr/bin/bwrap --dev-bind / / --ro-bind /dev/null <dir>/color.json`, no privilege, absolute paths) where that one file is
  empty. The policy directory itself stays the real, root-owned one: every other file (dot-named ones, files added or replaced
  while the browser runs) applies as on any session. Without bubblewrap (a `depends=` of grassfield-desktop) or user
  namespaces it starts the browser as it is (colour theme, no lights). Known limits: (a) a theme change while the browser
  runs makes the new `color.json` visible again until the browser restarts; (b) bubblewrap sets `no_new_privs` on the browser
  and everything it starts (a terminal opened from a link cannot use sudo or pkexec), and it needs it unprivileged: it is paid
  only where `color.json` exists; (c) the first browser started decides: a Chromium started outside the stand-in (an absolute
  /usr/bin/chromium, Chromium's own web-app shortcuts, a user's launcher) keeps the policy and no lights until it quits, and a
  later launch forwards to it; (d) a profile added from Chromium's own profile picker is not seeded (Chromium keeps no
  default-appearance preference for new profiles, in Local State or elsewhere, that Grassfield could set): it is Classic until
  Settings > Appearance > Mode: GTK; (e) the test variables of the stand-in are honoured only in a dev run. Upgrade from rc7:
  the package no longer holds `zz-grassfield-gtk.json`; pacman removes it as an unmodified `backup=` file of the old package,
  an edited one stays as `.pacsave`, which Chromium still reads (it reads every file of the directory): `post_upgrade` names
  it and what to do, and never deletes it (no check in Settings or the report: not built). Profile edits (Q-43, OD-4: last_used with two profiles, a colour theme cleared and backed up, a corrupt file untouched, idempotence, the browser running) are cases of tests/shell/browser_session.sh. Runtime proof (bare, tests/shell/browser_session.sh):
  the real bubblewrap's view (dot-named policy seen, policy replaced while running seen, no tmpfs, no_new_privs), and a real
  Chromium renderer with seccomp 2 (its own sandbox engages inside the wrapper; reviewer measurement 2026-11-08).
  Edge and Brave (Omarchy writes their policy too) are not handled. Edge and Brave (Omarchy writes their policy too) are not handled. Firefox: not verified (not installed on the dev
  machine). See config/hypr/grassfield/windows.lua.
- Layer pointer focus (FR51): only the shell's own `grassfield-*` layers are corrected; another client's layer surface that
  takes the keyboard on an output away from the layout origin (a third-party launcher) keeps Hyprland's wrong position until
  the pointer moves. The cause is in Hyprland 0.56.2 (`CLayerSurface::onMap` / `onCommit` add the monitor position to a
  geometry already in layout coordinates); worth reporting upstream. The refresh is one pixel's worth of Hyprland motion
  handling, so with `follow_mouse = 1` (not Grassfield's setting, 2) it could also move the keyboard to a window under the
  pointer, as a real one-pixel motion would.
- Stages (prototype behind a flag): limits and risks in `docs/specs/stages.md` "Known limitations and risks".
- Keyboard-less nested session, open item (8i(e2)): after the layer goes, Hyprland neither refocused the window under the
  pointer nor focused the window clicked just after (u): no focus change was logged for the click, and the keys went to the
  window the deferred focus had chosen (h2). Next: an A/B run of stages.sh 8i(e2) with the plugin unloaded the next time
  a session comes up without its own keyboard, to tell Hyprland's pointer path with transient pointer devices from the
  plugin's focus rules.
- Keyboards that come and go, without the plugin (degraded mode): when the session's only keyboard device goes away and
  another appears (a desktop's Bluetooth keyboard reconnecting; in the nested session every `wtype` burst when the parent
  seat had no keyboard at start), the seat loses its keyboard capability in between and clients re-create their
  `wl_keyboard`; a Quickshell (Qt) client then ignores the keys of the new one until it gets a new `wl_keyboard.leave` and
  `enter`. So every Quickshell surface (the lock screen, the polkit dialog, Search, a Quickshell window) is deaf after
  such a reconnect until the keyboard focus changes. The plugin announces the focus again (above); without it the limit
  stays. Repro (nested, plugin unloaded, `devices` listing no keyboard of the session's own): map a Quickshell layer
  surface with Exclusive keyboard interactivity that logs its keys (`tests/compositor/stages-fixture`, role exclusive), run
  `wtype ab`, `wtype cd`, `wtype ef` one after another: it logs a and b only; foot in its place gets all six. A focus
  cycle while the new device exists (another window focused, then this one) makes it take the next burst. Not
  reproducible through `scripts/nestctl`: Hyprland 0.56.2 keeps a disabled keyboard (`enabled = false`) in the seat's
  capabilities. Upstream: Quickshell (an issue text is in the integrator's report of 2026-10-24; filing is the owner's call).
- Overview close focus (`overview-focus`): the shell sends it on every close (`Overview.closeAnd`) and keeps its own
  checked focus path without the capability. Keys typed before the last chrome released still reach that chrome (lost,
  as in the drop table of `docs/specs/overview.md`). The bound is fixed (1 s): a dialog open longer during the close ends the
  request (`timeout`) and Hyprland's own refocus decides when it closes. The activation order behind the front window starts
  at the plugin load (before it, and after a reload, the stack order is used). A touch or tablet press during the close counts
  as a press into the Exclusive layer (it never retargets). Stages on during a close focus was not exercised in nested.
- The animation shows a snapshot taken at the start: a window that changes while it animates (video) is
  frozen for 300 ms; translucent windows are drawn without their blur during the animation (Hyprland renders
  snapshots without blur).
- The Dock tile rectangle comes from the shell: each per-screen Dock registers a provider
  (`Compositor.registerDock`), minimize targets the tile of the window on the Dock of its own monitor
  (separator + 1 + the window's index in the minimized list), restore the window's current tile on the
  focused monitor's Dock. Rectangles are in global layout coordinates, as the plugin validates them.
- `animations:enabled = false` in the Hyprland config does not disable the minimize animation.
- A restoring window is transparent but still receives input during its 300 ms animation (as during
  Hyprland's own fade-in).
- Appearance follows the shell's light/dark appearance (FR53); before the shell's first push (a few hundred ms after a load)
  the titlebars are dark.
- Long titles are clamped to the available width by Hyprland's text renderer; ellipsis behaviour depends on it.
- The square join (FR3) redraws the content's texture under the surface in the two corner squares. Translucent
  content is drawn twice in the part of each square inside the corner curve (slightly more opaque there); windows
  whose texture does not map 1:1 (viewport crop, buffer transform) or whose corners are subsurfaces keep the
  bar-coloured curve.
- The titlebar sits above the client's requested position, so a centered window's titlebar extends 32 px
  above the centered area.
- Runtime unload through `scripts/nestctl` is exercised by `tests/compositor/overview.sh` (unload during an open
  overview) and `tests/compositor/desktop_focus.sh` (unload while the desktop holds the keyboard), each followed by a
  load (Hyprland alive, features back); the appmenu pinning path (FR23) is still not verified with client objects alive,
  so a rebuilt plugin is tested on a fresh nested instance, not by unload + load.
- Desktop focus (FR30): pointer button presses only (touch and tablet taps keep Hyprland's behaviour); a press on a
  window border outside its titlebar and surface is left to Hyprland; keys typed between a desktop click and the shell's
  `on_demand` commit (one frame) go to the previous holder.
- Overview: screen captures showed no stale pixels even with the FR28 fix reverted (most likely a capture repaints the
  whole output; not read from the sources), so the resize case is verified through the plugin's damage log and a unit
  test, not pixels; stale pixels on a real scanout were not observed directly.
- The release of a titlebar press that ends outside a titlebar (a button press moved away, a double-click
  zoom, and most fast drags, because the bar lags the pointer while the window's move animation runs) is
  processed by Hyprland like any release and reaches the seat, which drops it because the client never got
  the press. When a client surface has pointer focus at that moment, Hyprland logs `sendButton release on
  a non-pressed button` (log noise only). Until 2026-10-17 the plugin cancelled these releases on the event
  bus instead; Hyprland then kept the button as held and pinned pointer focus to the dragged window, so
  motion over other windows reached nothing and the next click on another window was delivered to the
  dragged one (counter-review finding, reproduced by `tests/compositor/input_consistency.sh`; an earlier
  version of this section wrongly stated that the next click was correct).
- Appmenu: only Wayland clients that implement `org_kde_kwin_appmenu` (Qt 6.11, Chromium 152) and only when
  `com.canonical.AppMenu.Registrar` is on their bus at start-up; X11 and GTK apps are not covered
  (T0 menus); Electron's are (docs/specs/menu-bridge.md MB17). The plugin only links windows to DBusMenu addresses; reading and showing the menus is step B.
- The plugin library is never unloaded at runtime: its GNU_UNIQUE symbols keep the image mapped after `PLUGIN_EXIT`
  (and appmenu pins it as well when client objects are alive, FR23), so a load of the same path runs the image already
  in memory: a rebuilt plugin runs only after Hyprland restarts (in development: restart the nested session; details in
  compositor/README.md, "Unload"). Appmenu clients' menus are not re-announced by a reloaded plugin until they create
  new appmenu objects.
- Window addresses are reused by Hyprland after a window is destroyed (seen in S5 runs): the shell must apply
  `appmenu` events in order, and a clear always precedes a reuse.
- Hyprland itself never releases the buttons of a removed pointer device: after an abandoned drag (device
  destroyed with the button down) it keeps that button as held until that button's next release, with or
  without the plugin. The plugin only ends its own gesture (FR7).

## Keys, gestures and the config's own work (audit round 2: CIO-01, CIO-03, CIO-06, CIO-08, CIO-10, CIO-17)

- Keys reach the shell in-process (ADR "keys reach the shell in-process"): every shell binding of `bindings.lua` is Hyprland's
  `event` dispatcher, `custom>>gfkey/1 <target> <function> [argument...]` on socket2, read by `shell/platform/shortcuts`
  (it accepts exactly the requests the bindings send and calls the IpcHandler of the target). No process per key; socket2
  keeps the order of the keys. Two keys stay `qs ipc`, since they must work with the UI process dead: the lock
  key, to the security process with Grassfield's stand-in, and Log Out (Super+Shift+Q), which opens the System menu and, with
  no answer in 5 s, ends the session with its usual question (ADR-0124). A Hyprland without the dispatcher gets the `qs ipc` path of before.
- Overview (3 fingers up/down) and Apps (4-finger pinch in/out) send their progress: `custom>>gfgesture/1 <kind> <phase>
  <progress>` from Hyprland's Lua gesture callbacks (begin, updates per 1 %, end with commit or back, cancel). Until the
  Overview and Apps surfaces follow it, the shell opens or closes at a committed end.
- Forwarded chords (`forwarding.lua`) decide terminal / Files by the keyboard's holder, `hl.plugin.grassfield.keyboard_holder()`
  ("window:<class>", "layer:<namespace>", "none"); without the plugin a mapped exclusive layer holds the keys. Search open over a terminal
  gets Ctrl+Left for Alt+Left. Grassfield's Terminal (ADR-0102) receives the letters and signs it alone has commands for with Super held, and F1.
  In every terminal Super+Backspace is Ctrl+U.
- The config forks nothing on a reload: the plugin's `file_identity`, `read_file` and `list_files` (core/FileProbe: lstat, a
  non-blocking regular-file read, a plain sorted listing) replace `stat`, `[ -f ] && timeout head` and `find | sort`;
  `voxtype` is looked up on PATH by Lua. The loader's `--vetted` check of a user build runs once per build and instance: its
  verdict is kept next to the runtime note (`<note>.vetted`) under the identity of the plugin, its stamp and every directory
  up to / (and the installed version); any change asks again. The first parse of a login (no plugin yet) forks only for a
  user build that could pass: no build file, a stamp for another Hyprland, or another source version are refused in Lua
  first, as `--vetted` would refuse them (stability audit of 2026-12-30, ST-P10; the check itself keeps its 5 s bound).
- Touch on titlebars (CIO-06): a finger's down on a shown titlebar is the titlebar's (cancelled on the bus: Hyprland offers
  touches to no decoration); a tap on a light acts on its up over that light, a drag on the bar moves the window as the
  pointer's drag does (snap, tiling preview, drop on another output or the Stages strip), a double tap does the
  double-click action; the lock or the window's end drops the gesture. A tab torn off by touch follows the finger
  (xdg_toplevel_drag over Hyprland's touch drag and drop). Not by touch: revealing a full-screen titlebar (it needs the
  pointer at the top edge) and the zoom light's hover popover.
- A window `placement.lua` resizes or moves at its opening takes that box at once (`hl.plugin.grassfield.settle`): no 300 ms
  growth or slide over its opening. Such a window loses its pop-in scale (its fade stays); a window the hook leaves alone
  keeps its opening animation.
- VRR and scanout (decision recorded in `looknfeel.lua`): `misc.vrr = 2` (full-screen windows only), `render.direct_scanout =
  2` (full-screen surfaces with content-type game), tearing off. Owner check on a VRR display.
- The fold and the shrink draw the snapshot through Hyprland's own textured element, so an output whose colour path is not
  plain sRGB (HDR, wide gamut) gets Hyprland's colour management for them (the Genie's untransformed draw and its Scale
  fallback on such outputs went with the Genie, ADR-0068 lot 2). Not verified on an HDR output.

## Session window behaviour (Lua config, not the plugin)

`config/hypr/grassfield/stacking.lua` and `placement.lua`; nested scenarios `tests/compositor/window_stacking.sh` and
`tests/compositor/window_placement.sh`.

- No blur behind an app's window (`windows.lua`, `gf-windows-no-blur`; ADR-0002 amendment of 2026-12-28): Hyprland's kept blur is for tiled windows,
  and here every window floats, so each frame of a window with an alpha channel blurred its surroundings again. The print sheet, drawn in
  Mist, and a memo while it is translucent, keep it (`gf-portal-blur`, `gf-memos-blur`).
- Stacking: a window that becomes active is raised (`alter_zorder top`) unless it is not floating, full-screen, or on a
  workspace that shows a full-screen window. Hyprland 0.56 already raises a floating window on a pointer press that
  changes focus (measured: press on the back window's visible part raises it, with and without the plugin), but not when
  focus arrives without a press (switcher, Dock, `focus` dispatcher, a program asking for focus): that window stayed behind
  the other one while being active, and a later press did nothing (no focus change, so no raise). The hook covers it.
  A full-screen window that becomes active sends every other floating window drawn over it (`allowed_over_fullscreen`,
  not pinned) behind it (`alter_zorder bottom`), so the full-screen window is shown again when focus returns to it by the
  switcher or the Dock; activating one of those windows later brings it over the full-screen window again (owner report
  2026-12-20: switching back to a full-screen game with Super+Tab left the terminals drawn above it). Hyprland 0.57 marks
  a focused floating window allowed over full screen and does not clear it when a full-screen window takes the focus back.
- Placement: a browser window (class list in `placement.lua`) that opens smaller than 72 % x 82 % of the monitor's usable
  area (output minus the menu bar and Dock) is grown to that size; larger sizes are kept, and the window is centred by
  Hyprland.
- Per-application rules (ADR-0045 OC-12, `config/hypr/grassfield/apps.lua`, loaded by `core.lua` after `privacy.lua` in
  both sessions, optional): the rules of Omarchy 4.0.6's `default/hypr/apps/*.lua` that hold in a floating-first session,
  copied with their match and only the effects kept, each citing its file (pinned in `docs/upstream/omarchy.lock`):
  Battle.net's installer without the window manager's frame (`decorate = false`, no blur, no shadow), DaVinci Resolve's
  menus and dialogs keeping the focus while they show (`stay_focused`, not its main window nor the Project Manager),
  GeForce NOW, Moonlight, RetroArch and Steam keeping the screen awake while full screen (`idle_inhibit = "fullscreen"`,
  which the shell's idle honours), Telegram not taking the focus on a new message (`focus_on_activate = false`; it asks for
  attention instead), Picture-in-Picture (a browser's PiP window: exactly the title "Picture-in-Picture" / "Picture in
  picture", and a class of Omarchy's browser.lua or the Flatpak Firefox; narrowed from Omarchy's unanchored title so that a
  window that only mentions it, Preview showing "Picture-in-Picture.png", is never pinned) pinned above every window on every
  desktop with its proportions kept, and Omarchy's camera overlay (`WebcamOverlay-small|medium|large`) at the
  bottom-right corner, sized from the display's height, pinned, without taking the focus. Left out (the file's header says
  why): float and center (every window), an application's own size (placement), full screen at map, Omarchy's opacity,
  tags, borders and rounding, browser tiling and the special workspace of the screen-sharing indicator, JetBrains'
  `no_follow_mouse` (click-to-focus already), Hermes' HUD, Google Meet's Picture-in-Picture and the PiP's size and corner.
  `tests/shell/app_rules.sh`: the wiring, the effects left out, and each rule against the cited Omarchy file's text.
- **Known limit:** other applications' first windows keep the size they ask for (terminal, Grassfield apps, dialogs,
  panels). Lua cannot tell a dialog, a popup or a utility panel from a main window (no parent or modal field on
  `HL.Window`), so a minimum size for every first window would also enlarge those. Widening the rule needs that signal
  (plugin, or an app class list).
- **Known limits (OC-12):** the rules were not run by Hyprland here (`Hyprland --verify-config` and the nested session are
  the owner's: `just check-config`, then each application by hand). Picture-in-Picture opens where Hyprland centres it,
  not in a corner, and a pinned window is not refitted by `placement.lua`. Omarchy's camera overlay keeps the plugin's
  title bar (32 px above it) and may sit under a wide Dock in its corner. Whether Hyprland's `idle_inhibit = "fullscreen"`
  also counts a zoomed (maximized) window is not verified. Apps Omarchy adds rules for in a later release are not picked
  up (the rules are copied; `just check-upstream` shows the upstream change).
