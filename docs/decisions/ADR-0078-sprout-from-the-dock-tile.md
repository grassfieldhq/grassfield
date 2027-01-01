# ADR-0078: The sprout from the Dock tile

Status: Accepted (owner delegation, 2026-12-25; status before acceptance: Proposed) · Date: 2026-12-18 · Decider: owner (decision Q-54 of 2026-12-12: « une fenêtre depuis sa tuile du Dock »),
design by the integrator · Related: cahier des charges R-7.2 and section 13 (Q-54), docs/design-system.md section 8, ADR-0007
(gfc/1), ADR-0013 (Stages: the window transformer this reuses), `docs/specs/compositor.md` "Sprout from the Dock tile" ·
Number: 0078 (the next free number after ADR-0077)

## Context

Q-54 asks every thing that is born somewhere to sprout from there: a menu from its title, a folder from its icon, a window
from its Dock tile. The shell's own surfaces already do (`SproutPath`, `SproutScale`). A window is Hyprland's: its `windowsIn`
styles (popin, slide, gnomed) take no origin, so a new window has no visible source and fades in at its size. The plugin core
(`compositor/src/core/Sprout.*`) already held the launch bookkeeping and the geometry; the docs named what was left, the glue,
and said it needed an ADR because it crosses the shell, gfc/1 and the plugin.

## Decision

1. **The shell announces the launch.** `Dock.launchItem` calls `Compositor.announceLaunch(key, entry)` just before
   `Apps.launch`. With the plugin's `sprout` feature and Reduce Motion off, the shell sends
   `hl.plugin.grassfield.sprout(appIds, x, y, w, h)`: the tile's icon in global layout coordinates (`Dock.appTileRect`, the same
   rectangle the minimize into the app icon uses) and up to four ids the window's class may have (`Minimized.sproutIds`: the
   desktop entry's id without ".desktop", its StartupWMClass, the last part of a reverse-DNS id). Only a launch from the Dock
   is announced: a click on a running app brings its windows forward and does not launch.
2. **The plugin matches the first window.** `src/Sprout.cpp` records the launch under each id (`core/Sprout.hpp` `announce`:
   plain ids only, a tile on a monitor, at most eight launches). On `window.open`, the first window whose class is one of the
   ids, compared without case, within 8 s takes the launch, and the launch's other ids go with it (`take`). A window that
   opens full screen or in a Stages strip does not grow.
3. **A window transformer draws the growth.** The window gets a transformer (`WindowTransform.hpp` `drawFitted`, as the
   overview and Stages draw windows elsewhere) that draws its surface box at `boxAt(surface, origin(tile, surface),
   scaleAt(t))`: from `motion.sproutFrom` of its size about the point of its box nearest the tile's centre, past its size by
   `motion.sproutOvershoot` and back, on `motion.curveSprout`, in `motion.sproutDuration`. The client is never resized or
   configured; each frame damages the old and new boxes; the transformer leaves when the time is up or the window closes.
   Hyprland's own popin is settled for that window, so it is not scaled twice; its fade runs as usual.
4. **Reduce Motion.** The shell sends nothing: the window fades in place, within `motion.reducedMax`, as every new window does
   (`Minimized.motionLeaves.reduced`).

## Consequences

- A window launched from the Dock grows out of its tile; every other new window (a keyboard launch, a second window, a dialog)
  still has no visible source and fades in (Q-54).
- An app whose window class is none of the ids (a launcher that opens another program, a class nothing in its desktop entry
  names) fades in, as before. Nothing breaks: an unused launch expires.
- gfc/1 gains one verb and one feature, both additive (ADR-0007 amendment of 2026-12-18). An older plugin has neither; the
  shell then sends nothing.
- The plugin's transform buffers have a third user (`EUser::Sprout`), released once no window grows.

## Not verified

The look on a real output at 1x and 1.25, the timing against a window that maps before its first commit has its final size,
and Hyprland 0.56 (built against 0.57 headers only).

## Amendment 2026-12-31: a drop where it can be drawn (ADR-0126)

With `windows.dockEffect` at `drop`, the default from 1.0.0-rc24, a window whose launch was announced comes out of its tile as a drop. The
verb, the bookkeeping and the rule for windows without a source do not change. The sprout of this decision stays for the two other values, and
where the drop cannot be drawn.
