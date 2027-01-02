# ADR-0075: Highland Mist follows the time of day

Status: Accepted as built (shipped in 1.0.0-rc15; 2026-12-26, by the lead's delegation, to be confirmed by the owner). Before: Proposed · Date: 2026-12-12 · Decider: owner (decision Q-52 of 12 December, `docs/cahier-des-charges.md` § 13),
design by the UI engineer · Related: ADR-0040 (the artwork's phases of the day, IQ-W1 C), ADR-0024 (the adaptive tint, G-3),
ADR-0068 (Highland Mist, D-8), ADR-0071 (the login screen), `docs/testing/finish-plan-2026-12-12.md` (J4, J6) · Number: 0075
(the next free number: `docs/decisions/` ends at ADR-0074; renumber at merge if another change took it)

## Context

Q-52 (accepted on 12 December): the tint of Highland Mist and the colour of the shadows follow the phases of the wallpaper
(dawn, day, evening, night); each phase tint is a token that passes D1a and A2 on the three Mist levels; the change follows the
wallpaper's (`wallpaper.phaseFadeMs`); Increase Contrast, Reduce Transparency, the Opaque Mist and a wallpaper without phases
keep the day tint.

What exists:

- The phase is computed once per session in the UI process (`shell/services/DayPhase.qml`, the pure rule in
  `Grassfield.Ui/TimeOfDay.js`); the desktop's artwork follows it when the Grassfield artwork is shown with the variant
  "Time of day" (`WallpaperConfig.artworkVariantFor`, choice `timeOfDay`), and only then. A picture, a colour, the other
  artworks and the fixed variants (Light, Dark, Automatic) have no phases.
- Every Mist surface is a `Material` (or reads `Appearance` the same way) and knows its output (`Material.screenName`); the
  adaptive tint already works per output (`Appearance.backdrops`, fed by `shell/services/Backdrop.qml`, ADR-0024 G-3).
- The apps run in other processes. They learn the appearance from `grassfield.json` (Settings through `ConfigStore`, Files and
  the others through their backends) and draw every Mist **opaque** (`Appearance.transparency` bound to 0 in each app's
  appearance file, ADR-0024 lot 1).
- The compositor plugin's titlebar is drawn opaque in the window's own colour (`theme::titlebarPalette().background`); the
  only Mist it draws is the tiling preview (`palette.previewTint`, `kTitlebarPreviewTintLight/Dark` over Hyprland's blur),
  shown while a window is dragged onto a tile zone.
- The lock screen runs in the security process (ADR-0041) and draws its Mist itself (`LockMist`, the dark palette's tint).

## Decision

1. **Tokens.** Six phase tints, `mist.tintLightDawn`, `mist.tintLightEvening`, `mist.tintLightNight`, `mist.tintDarkDawn`,
   `mist.tintDarkEvening`, `mist.tintDarkNight`, and three shadow colours, `shadow.colorDawn`, `shadow.colorEvening`,
   `shadow.colorNight`. Day keeps `mist.tintLight` / `mist.tintDark` (the palettes' `materialTint`) and the palettes' `shadow`.
   Values from the signature mockup, kept because they pass D1a (CIE76 ΔE 33 or more from the reference list) and A2 on the
   Opaque, Mist and Light Mist levels with no nudge (`tests/visual/test_contrast_tokens.py` checks every phase tint as the
   material and Mist backdrops of every text role). Warmer at dawn and in the evening, cooler at night, never far from the day
   tint (no channel moves by more than 10 units of 255 for a tint, 26 for a shadow).
2. **One pure module**, `Grassfield.Ui/MistPhase.js`: the phase to colours (`colours`), the gate (`open`: the surface's output
   shows a wallpaper with phases, the Mist is not opaque, Increase Contrast is off), the per-channel mix and the stepped glide
   (`steps`, `plan`, `share`), whether a shown wallpaper has phases (`phasedWallpaper`), and how a change shows (`transition`).
3. **Appearance** exposes it: `dayPhase` (set by the host), `mistPhased` ({output: true}, set by the host),
   `mistPhaseNow` (the glided {light, dark, shadow}), `mistPhaseShown(output)`, `mistTintOn(output, darkTone)` and
   `shadowOn(output)`. `mistFloor`, `mistTint`, `mistAlpha`, `mistBand` and `barBand` take the tint of the surface's output, so
   the legibility floor is computed on the colour that is drawn. `colors.materialTint` and `colors.shadow` do not change: the
   scrims, fills and contrast checks that read them keep their day values.
4. **Who follows.** `Material` (its default `tintColor` and its elevation shadow), the menu bar's band and its screen-sharing
   plate, and the notification close capsules (small pieces of the same Mist). Controls' knob shadows, the dims and scrims
   (`Sheet`'s, the Overview's) and the fills drawn in the shadow colour keep black: they are not elevation shadows (design
   system § 7).
5. **The glide.** A change of the day's phase glides over `wallpaper.phaseFadeMs`, as the wallpaper's crossfade, in steps of
   one unit of 255 on the channel that moves most (at most 26 steps in 20 s: a binding change every 0.77 s or more, never a
   per-frame animation). Reduce Motion: the same glide within `motion.reducedMax` (its fade form). The first phase known at start
   is a cut, as the wallpaper's first phase is. A change of gate (Increase Contrast, Reduce Transparency, the level, a wallpaper
   that gains or loses phases on one output) is a cut: an accessibility switch acts at once, and a tint that moves by a few units
   under a 1 s wallpaper crossfade does not read as a jump. A phase change that the wallpaper defers under a full-screen window
   still glides the Mist: the bar and the Dock are hidden there.
6. **The UI process only.** The shell binds `Appearance.dayPhase` to `DayPhase.shown` and `Appearance.mistPhased` to
   `Backdrop.phased`, which `shell/desktop/Wallpaper.qml` reports per output when a wallpaper is settled on screen (with its
   ground). The apps learn nothing new: their Mist is opaque, which Q-52 keeps at the day tint, so no new key, file or service
   is needed (no new service, no new dependency).
7. **The plugin does not follow.** Its titlebar is not Mist (opaque, the window's own colour), so it has no tint to follow. The
   tiling preview keeps the day tint: following would need a new `gfc/1` configuration key, a phase in the plugin's state and
   per-phase palettes in `ThemeTokens.hpp`, for a pane that shows for under a second during a drag. Written as a gap in
   `docs/design-system.md` § 16.3; revisit with O2 (the plugin's inactive-window shadow, J4), which opens the plugin's
   rendering anyway.
8. **The lock (R12).** The lock's Mist keeps the day tint until a follow-up in the security review: the security process
   would derive the phase from the shown record of `wallpaper.json` (the path it already reads for its backdrop) and pass
   `Appearance.mistTintOn` to `LockMist`. Nothing in `shell/security/` changes here.

## Consequences

- One more state in `Appearance` (a glide timer that runs at most four times a day for 20 s, at most 26 steps each).
- Every Mist surface of the shell re-evaluates its tint and floor at each step: about one binding change per surface per
  0.77 s during a glide, nothing at rest. P1 (idle CPU) is not affected at rest; not measured in a live session (no compositor
  in the container).
- Tests: `tests/unit/tst_mistphase.qml` (the mapping, the gates, the glide and its Reduce Motion form, the wiring), the A2
  model extended to the phase tints, the D1a scan over the new tokens.

## Rejected

- **Changing `colors.materialTint` itself per phase.** Every palette read (scrims, fills, focus ring contrast, the lock's
  model) would move, the apps' opaque window fill with it, and the palette object would be rebuilt at each glide step for
  every binding that reads `colors`.
- **A per-frame animation of the tint.** 20 s of per-frame bindings on every Mist surface for a change of a few units of 255.
- **Telling the apps the phase** (a key in `grassfield.json`, a runtime file like the key-window file): runtime state in the
  user's configuration, or a new file, for surfaces Q-52 keeps at the day tint anyway.

## Amendment January 2027: the lock and the login screen follow (decision 8; VQ-102, R12)

The follow-up of decision 8 is done, by a shorter way: the lock already knows which picture it lies on, so it reads no new file. `LockMist`
takes the artwork's variant (`variant`, "evening.dark"), frozen with the backdrop, and draws that hour's dark tint by the same gates
(`MistPhase.open`); over a photograph, a colour or another artwork it keeps the day's. The tint is the picture's hour, whether the person chose
"Time of day" or one hour for good; nothing glides, for a lock surface keeps what it adopted. The login screen gives it the hour it shows
(ADR-0071 A-17). `test_contrast_tokens.py` holds every line of the lock face on the four dark tints, `lock_palette.py` that the tint is one of
them. Decision 7 (the plugin) is unchanged.
