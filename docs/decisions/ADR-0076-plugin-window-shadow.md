# ADR-0076: The compositor plugin draws the window shadow

Status: Accepted as built (shipped in 1.0.0-rc15; 2026-12-26, by the lead's delegation, to be confirmed by the owner). Before: Proposed · Date: 2026-12-12 · Decider: owner (the finish plan of 12 December, group S2: "ADR d'abord, le plugin prend une
part du rendu de Hyprland"), design by the compositor engineer · Related: ADR-0068 (lot 4: the window shadow on Grassfield's
elevation scale), ADR-0024 (the dark inner rim the plugin draws, the model for this decoration), ADR-0073 (one device pixel
grid), ADR-0009 (the plugin's Hyprland versions), cahier des charges R-4.1.8, R-4.5.2, `docs/design-system.md` section 7,
`docs/specs/compositor.md` FR3, `docs/testing/ui-audit-2026-12-12.md` O2 · Number: 0076 (0075 is taken by the Mist that follows the
time of day, ADR-0075 in its own pull request, written at the same time; renumber at merge if another change took it)

## Context

`docs/design-system.md` section 7 gives a window two shadows: the key window's 0 24 60 at 28 % (50 % dark), and the reduced
shadow of a window that is not key, 0 10 28 at 16 % (35 % dark). The tokens are `window.shadowActive*` and
`window.shadowInactive*`. The difference in size is what tells the key window at a glance among overlapping windows
(R-4.1.8 as amended by Q-44: the key window reads by its shadow, its filled capsule and its title).

Hyprland 0.56.2 and 0.57.2 hold one shadow range and one offset for every window (`decoration.shadow.range`, `offset`); the
only per-window shadow rule is `no_shadow`, and the only per-state value is `color_inactive`. So today an inactive window
keeps the key window's 60 px spread and 24 px drop at a lower opacity: section 7's reduced shadow is not drawn (UI audit of
2026-12-12, O2, certain; `config/hypr/grassfield/looknfeel.lua` and FR3 say so). Only the plugin can change the size.

Read from Hyprland's sources at the tags (v0.56.2 and v0.57.2, `src/render/decorations/CHyprDropShadowDecoration.cpp`,
`src/desktop/types/OverridableVar.hpp`, `src/render/Renderer.hpp`): the drop shadow is a window decoration of the BOTTOM
layer that grows the window's box (with its reserved decorations, the plugin's titlebar) by the range on every side, moves it
by the offset, scales and rounds it (hyprutils' `CBox::round`), and draws it with the renderer's `drawShadow` (box, corner,
rounding power, range in device pixels, colour, alpha). It is skipped when the window's `no_shadow` property is true. That
property is an overridable value with four priorities (layout, workspace rule, window rule, set prop); a rule re-evaluation
resets the window-rule priority only.

## Decision

1. **The plugin owns the window shadow while it is loaded.** One decoration per window (`CGrassfieldShadow`, next to the
   titlebar and the rim in `main.cpp decorate()`), on Hyprland's BOTTOM layer as Hyprland's own, draws the shadow with the
   renderer's own `drawShadow`, so the falloff (`decoration.shadow.render_power`), the corner and the rounding power are
   exactly Hyprland's. Hyprland's drop shadow on that window is turned off with `no_shadow` at the set-prop priority, which no
   rule re-evaluation resets; the unload clears that priority on every window it set, so Hyprland's own shadow comes back
   (gate C2: the session works without the plugin, with today's shadow).
2. **Two elevations, from the tokens.** The key window's shadow has `window.shadowActiveBlur` (60) as its range and
   `window.shadowActiveOffsetY` (24) as its drop; a window that is not key has `window.shadowInactiveBlur` (28) and
   `window.shadowInactiveOffsetY` (10). The opacity and the colour are Hyprland's `decoration.shadow.color` and
   `color_inactive`, which the shell already pushes for the appearance shown (UI audit O1: 28 % / 16 % light, 50 % / 35 %
   dark), so one place sets them and a later colour (Q-52's phases) reaches the plugin unchanged.
3. **The change of key window is a crossfade of `motion.reducedMax` (100 ms)**, the old elevation fading out while the new
   one fades in, nothing travels or grows. It is a fade, so it is its own Reduce Motion form (`docs/design-system.md`
   section 8). A change during a crossfade starts from the weights on screen.
4. **What draws nothing**: a window Hyprland draws no edge on (X11 that wants no border, an override-redirect window,
   `decorate = false`), a window whose own rules ask `no_shadow` (read at the window-rule and lower priorities, so a user's
   rule still wins), full screen, `decoration.shadow.enabled = false`, an unmapped window.
5. **Testable core.** The geometry (the boxes on the output, rounded as Hyprland rounds them; the extents the decoration
   reports; the corner Hyprland's formula gives), the elevations and the crossfade are pure C++ in
   `compositor/src/core/WindowShadow.*`, unit-tested in `compositor/tests/WindowShadowTest.cpp`. The Hyprland wiring is in
   `compositor/src/WindowShadow.*`, with the 0.56 / 0.57 differences in `HyprCompat.hpp` (the 0.57 `drawShadow` takes the
   render context and the window's presentation, which the decoration base now keeps for the draw).

## Consequences

- Section 7's two shadows are drawn with the plugin; `looknfeel.lua`'s single range and offset stay as the fallback without
  it. `docs/specs/compositor.md` FR3 is amended.
- One custom pass element per window per frame, the same shader and the same number of shadow draws as Hyprland's own
  (two only during a 100 ms crossfade). Gate P3 (frames on time) must be measured on the reference machine with many windows
  (`just gate-p3`); not measured in the change that brings this ADR.
- The plugin takes one more part of Hyprland's rendering: a Hyprland update that changes the drop shadow's arithmetic or
  `drawShadow` must be followed here (ADR-0009's rebuild check names the files). `tests/compositor/edge_measure.py` measures the
  drawn shadow against section 7 in the nested session.
- A `no_shadow` set by a user with `hyprctl setprop` uses the same priority: while the plugin is loaded such a value is the
  plugin's (documented limit).

## Alternatives considered

- **Only the inactive shadow in the plugin**, Hyprland keeping the key window's: on every change of key window both shadows
  would show at once for Hyprland's colour fade (the old window's large shadow at the inactive opacity over the plugin's small
  one), and two owners for one surface. Rejected.
- **`color_inactive` transparent, the plugin drawing the reduced shadow**: without the plugin no inactive window would have a
  shadow (gate C2 broken), and the shell would need to know whether the plugin is loaded. Rejected.
- **A per-window range from Hyprland**: none exists in 0.56.2 or 0.57.2.

## Amendment 2026-12-24 (audit of 24 December, D3): a soft edge

On light hills the shadow read as a grey rectangle: Hyprland's falloff is whole inside the shadow's box, so the 24 px of drop
under a window were flat, then the fourth power fell steeply. A blurred box shadow (section 7's "0 24 60") is half as dark at
the box's edge and fades on both sides of it.

- The plugin still draws one `drawShadow` per elevation. It passes a box inset by 16/60 of the blur, a falloff over 84/60 of the
  blur and 75 % of the opacity (`core/WindowShadow.hpp` `kInset`, `kRange`, `kShare`), with `render_power` 2: the profile follows
  the Gaussian of sigma = blur / 2 within 5 % of the shadow's opacity everywhere the window does not cover it, and decreases from
  the window's edge on (`WindowShadowTest`). The numbers are the best fit of one draw; two draws would reach 1.3 % at twice the fill.
- `decoration.shadow.render_power` goes from 4 to 2 and `range` from 60 to 36: the session without the plugin keeps the amount of
  shadow it had.
- The decoration reaches 68/60 of the blur beyond the frame (it reached the blur): its extents and damage follow.
- P3 is not measured here (no GPU in the audit's virtual machine): the number of draws is unchanged, the shaded ring is 8 px
  wider.
