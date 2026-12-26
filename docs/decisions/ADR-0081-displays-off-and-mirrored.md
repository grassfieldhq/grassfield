# ADR-0081: A display turned off, or showing what another one shows

Status: Accepted as built (shipped in 1.0.0-rc15; 2026-12-26, by the lead's delegation, to be confirmed by the owner). Before: Proposed · Date: 2026-12-24 · Decider: owner (the usage audit of 24 December, U12, accepted as a whole), design by the Settings
lot · Related: ADR-0031 (the two display files, the trial), ADR-0044 (D-4: mirroring was not offered; replaced here), audit G4 (the
lid helper) · Touches `packaging/bin/grassfield-lid`, which asks for the lock (R12: read the one added call)

## Context

Settings > Displays could size, turn and arrange displays, not turn one off nor show the same picture on two: a laptop at a desk
with its lid open, a projector. The only way was a line of `monitors.lua`.

Two facts of the session shape the answer. A rule for "off" cannot be a plain line of the configuration: unplug the other display and
every display is off, with no way to see how to come back. And Hyprland drops the rules given at run time each time it reads its
configuration again, which a change in Settings does.

## Decision

1. **Lines of their own in the same files.** `displays.conf` and the display trial (ADR-0031) take
   `#use <TAB> off <TAB> <key>` and `#use <TAB> mirror <TAB> <key> <TAB> <source key>`, a display having at most one, beside its line
   of size and place, which waits for it. `config/hypr/grassfield/displays.lua` reads a line that starts with `#` as a comment: it is
   unchanged. The built-in panel is always named by its connector, so its row still says "Built-in Display" once it is off.
2. **`grassfield-display-use` applies them**, run by `grassfield-lid` after its own decision, once that decision let go of its lock
   file (a stuck Hyprland here must not hold the next decision, which may have to lock: R12 review of 2026-12-25): a display added or removed, the
   configuration read again, the lid. Those are the moments when what is off may have to change, and the lid helper decides first
   whether the panel is lit. It asks Hyprland for its displays and gives the rules through `hyprctl eval`, as the lid helper does:
   - a display goes off, or mirrors, only while another one is lit on its own. A laptop's panel that was turned off comes back when the
     external display goes; a mirror whose source is gone, or is under a closed lid, is an ordinary display;
   - what comes back is lit first, then the mirrors, then what goes off, so one display is lit at every moment;
   - only a display it changed is given back (`$XDG_RUNTIME_DIR/grassfield-display-use`): one the person's own `monitors.lua`
     disables is left alone.
3. **Settings.** "Use as" offers Main display, Extended display, "Mirror of …" for each other lit display, and Off. Both are trials: the
   15 seconds and Keep of every change of the picture. A display that is off or a mirror is described by no state (Hyprland no longer
   lists it to the shell): "Off or mirrored" lists the kept lines, connected or not, each with "Use as a Display".

## Consequences

- After a change of the configuration the display that is off lights for the helper's settling time (1.5 s) and goes off again; at the
  start of a session too. `displays.lua` could keep it off at the parse, as `system.lua` does with the lid's marker: a change to
  config/hypr, left to that module.
- A mirror takes its own preferred mode; its place and scale wait in its line.
- NOT VERIFIED here on a real Hyprland (this machine has no DRM device; `tests/shell/display_use.sh` runs the helper against a
  stand-in that keeps the displays' state): off, mirror, unplug, lid and Revert, on 0.57.2, belong to the on-screen check.

## Alternatives

- `disabled = true` in `displays.lua`: refused, a session without a lit display is one unplugged cable away.
- Mirroring drawn by the shell (a window that shows the other display): a copy that costs a capture for what the compositor does.
