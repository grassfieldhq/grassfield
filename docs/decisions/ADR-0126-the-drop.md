# ADR-0126: The drop, from the Dock tile and back

Status: Accepted (asked by the owner, 2026-12-31, decisions Q-190 and Q-191) · Date: 2026-12-31 · Decider: owner (what, where and when); the lead, by
delegation, for the way · Amends: ADR-0078 (the window's sprout from its tile), ADR-0002 (the minimize effect) · Related: cahier des charges R-4.3.1, R-7.2
and section 13 (Q-54, Q-190, Q-191), `docs/design-system.md` section 8, `docs/release/goutte-plan.md`, `docs/specs/compositor.md` "The drop"

## Context

The owner wants a window that is opened from the Dock to come away from its icon like a drop, and to gather back into it when it is minimized or closed. They
also said where it stops: apps from the Dock, and the In Progress capsule (ADR-0074). Menus, quick settings, Search, notifications and the Dock's folders keep the
motion they have, because an effect that is everywhere tires.

Until now such a window grew from 85 % of its size (ADR-0078), was folded into a band when it was minimized (R-4.3.1), and faded out when it was closed: three
gestures for one path. None of them can show a neck between the window and its icon: Hyprland draws boxes, and the two shapes have to melt into one.

## Decision

1. **One path, walked both ways.** `core/Drop.hpp` gives a shape for every place between the tile (0) and the window (1). Opening and restoring walk it forward
   (`motion.dropOut`), minimizing and closing walk it backward (`motion.dropIn`). A gesture taken back halfway continues from the place it was at.
2. **One shape, drawn once.** The plugin has one fragment shader (`src/DropDraw.cpp`). It adds the window's outline, the Mist behind the icon and the neck into
   one distance field, fills it with Highland Mist, and cuts the window's picture by its outline. The picture is scaled whole: it is never bent, stretched or
   refracted. There is no shine and no specular rim.
3. **The backdrop is taken once.** When a drop starts, what is behind its path is copied small and softened, and the same copy serves every frame. Hyprland's own
   blur is neither asked for nor changed.
4. **The app never waits.** The window has the keyboard and the pointer from its first frame, as before; the drop is only how it is drawn.
5. **It never drags.** After two late frames in a row the drop goes to its end. In Low Power Mode the neck is not drawn: the same path, a simpler shape.
6. **It steps aside.** Reduce Motion: a fade of `motion.reducedMax`. Reduce Transparency: a plain shape. A display with its own colour management (HDR, an ICC
   profile), a renderer that refuses the shader, or a drawing error: the fold and the sprout of before, for the rest of the session. Without the plugin: the
   fallbacks of ADR-0002, unchanged.
7. **Only what has a tile.** A window whose app has no tile in the Dock, a dialog, a window opened by another app, a full screen window and one in a Stages strip
   have no source to come from: they fade, as today.
8. **The fold stays as a choice** in Settings, with the shrink. It is also what replaces the drop where the drop cannot be drawn. The setting is
   `windows.dockEffect`, which takes the place of `dock.minimizeEffect`: a settings file holds every default of the day it was written, so a person
   who never chose anything has `fold` in it and would never have seen the drop. That value of the former key is read as no choice; the shrink, which had
   to be chosen, is kept (`formerDefault`, `scripts/dev/gen-settings.py`).

## Consequences

- The plugin compiles a shader again, for the first time since the funnel went (lot 2 of ADR-0068). Both Hyprland versions it supports are covered by
  `HyprCompat.hpp`, and a failure costs the effect, never the window.
- Closing needs the tile's place at a moment when the shell is not asked: the shell sends the places of the Dock's tiles when they change.
- Gates P1, P3 and D1b are run again with the drop before the candidate that carries it (Q-191).
