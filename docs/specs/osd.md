# OSD spec · shell-engineer · M2

## Habit and form (cahier des charges R-0.4; UI audit of 2026-12-09, 5.8; owner decision Q-35)
- The habit kept: a volume, brightness or keyboard-light key (or any change of them) shows the new level for a moment near
  the status items, without taking the pointer or the keyboard; a change of keyboard layout shows its name the same way.
- Grassfield's form: **the first card of the Feed's column**. The former compact pill at the top right was a copy of another
  system's form (UI audit 5.8); it is retired. The card is as wide as a banner and stands at the column's inset under the menu
  bar, so the banners stack under it. Its level is **drawn as the horizon line**: the Dock's 2 px line across the card is the
  whole range, and the line thickens to 4 px over the level's length, as the Dock's line does under an open app
  (`docs/design-system.md` § 12.4). The level is also said in words at the end of the row, so neither the colour nor the length
  alone carries it (R-8.4).

## Purpose and non-goals
Feedback for output volume/mute and display brightness changes, whoever causes them, and for the microphone's key. Non-goals: the microphone's level, input-source popup,
media-key bindings (the session config binds keys to the IPC targets below), slider interaction (the card never takes input).

## Functional requirements
1. O1 The OSD shows on a change of the default sink volume or mute (Quickshell Pipewire through `qs.services.Audio`), on a change
   of the display's backlight (`/sys/class/backlight/<device>/actual_brightness`, watched by FileView; the device is the one
   Omarchy's `omarchy-hw-display` names, else the first of `gmux_backlight`, `amdgpu_bl*`, `intel_backlight`, `acpi_video*`, any
   other, never a Touch Bar: `tests/shell/backlight_device.sh`), and on a
   brightness key that changed an external display over DDC/CI (requirement 10).
2. O2 Layout (`shell/osd/OsdWindow.qml`): a card `osd.width` x `osd.height` (344 x 60; the width refers to
   `notification.bannerWidth`) at `menubarHeight + osd.topInset` from the top and `osd.topInset` from the display's right edge
   (both the Feed's and the banners' inset, `notification.centerInset` 16), Highland Mist of the panel class
   (`docs/design-system.md` § 4.3) with compositor blur, the floating corner `osd.radius` (ref `radius.banner`, 18; no
   half-height corner). Inside, `spacing.lg` from the sides:
   - the row (`osd.rowHeight` 24, `spacing.md` from the top): the kind's glyph at the symbol grid's 20 (`osd.iconSize`:
     `volume-*`, `sun`, `keyboard`), the kind's name in the headline role, 13/600 ("Volume", "Brightness", "Keyboard
     Brightness"; fr « Volume », « Luminosité », « Luminosité du clavier »), elided, and at the row's end the level in words
     ("60%", fr « 60 % ») in the callout role, tabular figures, the secondary colour;
   - the horizon line (`spacing.md` from the foot): a line of `osd.lineThickness` (ref `dock.lineThickness`, 2) across the
     card and over it, from the start, the level as the line thickened to `osd.levelThickness` (ref `dock.indicatorThickness`,
     4) over the level's share of the length, both in the horizon line's colour (`colors.accentLine` where it holds 3.5:1 on
     the Mist, else the text colour: `Accent.focusRing`, the rule of every ring and line on the Mist);
   - muted: the `volume-mute` glyph, the thin line alone, no number.
   The banners make room for the card (`osd.height` + `osd.gap`, ref `notification.bannerGap`: the card stands one banner gap
   above the first banner).
3. O3 It fades in/out (`motion.normal`, capped by Reduce Motion) and hides `osd.hideDelay` (1.6 s) after the last change; a new change
   restarts the timer. The level's thick line glides to a new level over `motion.fast` on the standard curve and takes a new
   kind's level at once; under Reduce Motion it jumps. Never takes input (empty input region).
4. O4 Changes during the first 1.5 s after start and after a default-sink switch are ignored (initial reads are not user actions).
5. O5 Without a backlight device, brightness never shows and the brightness IPC does nothing (logged "no backlight device"), unless
   the active display is an external display that answers DDC/CI (requirement 10).
6. O6 Real changes by IPC (for key bindings): `volume up|down|mute` runs `wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+` /
   `5%-` / `set-mute ... toggle` (`AudioRoutingLogic.keyCommands`), and `set-mute ... 0` after a step up on a muted output: louder is
   heard, never saved up in silence; so do the sliders and a scroll up on the bar's sound item. A step down leaves a muted output
   silent. The output is the one whose level is the loudness (`Audio.levelSink`): behind a processing output (Omarchy's speaker
   tuning on some laptops, EasyEffects: a default sink that is neither `alsa_output.*` nor `bluez_output.*`) the device that
   Omarchy's `omarchy-audio-output-sink` says it feeds, set by its PipeWire id, `brightness up|down` runs `brightnessctl -d <dev> set <n>` on the built-in panel (5 points a press,
   1 point below 5 %, never below 1 %, where some panels go black: `BrightnessLogic.backlightStep`; the sliders stop at 1 % too), or
   `omarchy-brightness-display-ddc <output> +5%|5%-` on an external display (requirement 10); the OSD is shown afterwards even if
   the value did not change (limits).
7. O7 In a `GRASSFIELD_DEV=1` session brightness is never changed (the nested shell controls the owner's hardware): the IPC only logs and
   shows the current level. No display is asked over DDC/CI there either (logged once at start), nor under the visual fixtures.
   Volume changes are real (5 % steps; tests restore the value).

8. O8 Keyboard backlight OSD (REQ-OSD-NG-d1a, master prompt 5.2 "volume/brightness/keyboard OSD"; owner decision 2026-10-23): the same card as volume and brightness (`kind` `keyboard`, the `keyboard` glyph, "Keyboard Brightness" and the horizon line), shown on a change of `/sys/class/leds/*kbd_backlight/brightness` (`Brightness.kbdValue`, watched by FileView; the first value read after start is not a change; O4 applies) and by the IPC target `keyboard up|down` (a step is 1/16 of the range, sixteen steps from dark to full, at least one device step; `brightnessctl -d <device> set <n>` through `Brightness.setKbdLevel`, which in a `GRASSFIELD_DEV=1` session only logs, so the OSD then shows the current level, as O7). Without a keyboard backlight device the IPC logs "no keyboard backlight device" and nothing shows (O5). `osd display keyboard <0..1> false` shows it for tests. Accessible name "Keyboard brightness N%" (fr « Luminosité du clavier N % »). The input-source popup is requirement 9. Test: `tests/shell/osd_keyboard.sh` (offscreen, dev session, shims that fail if `brightnessctl` runs).

9. O9 Input source OSD (the layout's name appears when the keyboard layout changes; owner decision 2026-10-23): the same card, `kind` `inputsource`, the `keyboard` glyph and the layout name (elided, `Osd.label`) in the row's middle, with no line and no number, shown for `osd.hideDelay` when the compositor reports a layout change. `platform/InputSource.qml` listens to Hyprland's `activelayout>>keyboard,layout` event (event-driven; the only code that talks to the compositor) and `InputSource.js` decides (`tests/unit/tst_inputsource.qml`): the first layout seen on a keyboard is remembered without a HUD, so a session with one configured layout never shows anything (nothing says how many layouts exist, a change is the signal); a different layout on the same keyboard shows it; keyboards are independent; malformed events and names over 128 characters are ignored; an event whose layout has no readable name (Hyprland reports `error` for a virtual keyboard that brings its own keymap, such as wtype) is ignored too, the input source being the system's and not a virtual keyboard's. The name is shown in the shell's language: Hyprland sends the English xkb description ("English (US)"), `platform/layout-names.py LANGUAGE NAME...` reads xkeyboard-config's own gettext catalog (`xkeyboard-config-2`, then `xkeyboard-config`) with Python's gettext module (no generated locale needed) and prints the translated name, the English one when there is none; `InputSource.qml` runs it once per name and language (English: no helper), and Settings reads the same catalogs the same way. Tests: `tests/shell/input_source_names.sh`. O4 applies (nothing in the first 1.5 s). Accessible name "Input source <name>" (fr « Source de saisie : <name> »). Hooks (dev session only): `osd layout "<keyboard>,<name>"` feeds an event, `osd state` prints `shown|kind|label`. Tests: `tests/shell/osd_keyboard.sh` (logic, offscreen) and nested `tests/visual/osd-inputsource.sh` (HUD and its absence, capture).
   The kind `notice` is the same card with a few words on why a key did nothing (glyph `desktop`, no line, no number): Show Desktop
   with Plateaus on says "Not available with Plateaus" (`Compositor.showDesktopRefused`, desktop.md). A page that goes on on another device says so the same way, with the glyph `phone` (`ContinuePage.said`, docs/specs/connect.md CN-25). It stays `osd.sentenceDelay`, as O12's; its accessible name is its words.

10. O10 Per-display brightness (ADR-0045 OC-4). The brightness keys act on the active display (`Compositor.activeScreenName`: Hyprland's
   focused monitor, which follows the keyboard focus and the pointer, the display the OSD already showed on; Q-22: the display of
   the active window), decided by `services/BrightnessLogic.js` `keyTarget`: an external display that answers DDC/CI is
   stepped by 5 points (the backlight keys' step) through Omarchy's `omarchy-brightness-display-ddc <output> +5%|5%-`; the built-in
   panel (`eDP-`, `LVDS-`, `DSI-`) through the backlight as before; an external display that does not answer leaves the keys to the
   built-in panel's backlight (the keys keep a display they can change); with neither,
   nothing happens (logged). The card shows the changed display's level on that display (`Osd.output`, `Osd.screenName`: the display
   changed while it is connected, else the active display; the banners make room for it there), the same card as every other kind
   (no new look, ADR-0045 OC-0.7): a backlight change shows on the built-in display (the active display when none is connected, an
   all-in-one's panel); a DDC/CI key shows the level expected at once, and the command's printed answer corrects it.
   `Brightness.qml` asks each connected external output its level once after it appears, once the outputs have settled
   (`BrightnessLogic.SETTLE_MS`, 12 s without an output added or removed: ddcutil never talks to a display whose link is still
   being trained after a plug or a wake, stability audit 2.4; a brightness key on one not asked yet asks at once) (the command with the output alone; the
   compositor's own `HEADLESS-`/`WAYLAND-`/`X11-` outputs are never asked; a display that did not answer is remembered for the
   session by its model and serial number, `$XDG_RUNTIME_DIR/grassfield-ddc-silent-<instance>`, so neither a restart of the shell
   nor another display change asks it again: only a brightness key while it is the active display, at most every 30 s, or a new
   connection of it 10 minutes or more after it failed, `BrightnessLogic.REPROBE_AFTER_MS`, `KEY_REPROBE_MS`; its one journal line
   "does not answer DDC/CI" is written once per session; owner's report of 2026-11-21, 18 "Remote I/O error" lines), runs at most one command per output at a time (what comes
   meanwhile waits, merged: a set replaces what waited, key steps add up; DDC writes take 50 to 200 ms), and runs it as an argument
   vector, never through a shell, bounded by coreutils' `timeout -k 2 12` (the script's ddcutil is a child: `timeout` runs the command
   in a process group of its own and ends the whole group, TERM after 12 s, KILL 2 s later; a TERM to the script alone would leave
   ddcutil on the bus; security review LOW 3), after `command -v` found both (checked again whenever the outputs change). A key steps from the
   display's own level (the command reads it first), so a change made elsewhere (Settings, the display's buttons) is never stepped
   over. An output that did not answer its first query, or whose writes failed three times in a row, is a display without DDC/CI until
   it is plugged again: one journal line names it and what it needs. A missing command: one journal line, every external display keeps
   its own brightness. A run that its bound ended (exit 124) counts as not answered. The output's queue is released only once the
   process has really ended, never at a deadline: a run still going 18 s after its start (past the bound and its kill) gets a TERM
   again (to `timeout`, which passes it to the group) and is still waited for, so two commands never share a bus. Tests:
   `tests/unit/tst_brightnesslogic.qml` (the command's answer, the step, which display a key acts on, the queue, the bound).
11. O11 Active layout OSD (docs/specs/tiling.md TL38, lot 8): the same card, `kind` `layout`, the `overview` glyph and the name of the window layout now active on the desktop, with no line and no number, shown for `osd.hideDelay` on the display whose layout changed when a key makes the next or the previous one active (`Layouts.announced`, `Osd.showLayout`). A choice made in a menu shows nothing: the menu said it. Accessible name "Active layout <name>" (fr « Disposition active : <name> »).

### Surface (audit 2026-11-18)
The card's layer surface stays mapped on the display the OSD shows on, empty and without input while the card is hidden (blur region off), so a key press after a hide only fades the card in instead of mapping a surface and waiting for its first frame, for 30 s after the card last hid: the window is built on the first event and destroyed 30 s after the last one (ADR-0056 amendment 2, stability audit 2026-11-30 4.3; kept for good it held a graphics context and its buffers). It is unmapped while hidden on an output that shows a full-screen window: a mapped overlay surface, even an empty one, would keep the compositor from scanning that window out directly.

### Visual alert (cahier des charges section 11 and section 13, Q-27; ADR-0047 A-1)
The alert sound has a visual form, off by default: Settings > Accessibility > Hearing > Alerts > "Flash the screen edge on an alert
sound" (`accessibility.visualAlert`). When it is on, every alert bell (`Compositor.bell`, the path that plays the alert sound:
`Sounds.bell`) also lights the edge of the active display (`Compositor.activeScreenName`, Q-22): a band of Highland Mist (the panel
class, `osd.alertEdge` = `spacing.lg` wide on each side, no rim, no shadow) with the horizon line (`colors.accentLine`,
`osd.alertLine` = `window.activeLineHeight`) along its inner side. It comes in over `motion.fast` on the entrance curve, is held as
long, and leaves over `motion.normal` on the exit curve; under Reduce Motion each fade is at most `motion.reducedMax` (100 ms,
`Appearance.duration`). It flashes at any alert volume, 0 included (the flash is for a sound that cannot be heard), and is held with
the alert under Calm (Q-28, Q-42). Never more than three flashes a second (WCAG 2.3.1): a bell within `osd.alertMinIntervalMs`
(350 ms, longer than a whole flash and than a third of a second) of the last flash changes nothing (`VisualAlertLogic.allowed`,
which also never goes under a third of a second whatever the token). The colour carries nothing: the flash itself is the signal,
and the alert sound plays with it. Pieces: `shell/services/VisualAlert.qml` (the state: `shown`, `screenName`, `alert()`),
`shell/services/VisualAlertLogic.js` (the rule), `shell/osd/EdgeFlashWindow.qml` (one layer-shell Overlay surface per display,
namespace `grassfield-visual-alert`, empty input region, no keyboard, mapped only while a flash shows), built by `shell.qml` while
the setting is on. Tests: `tests/unit/tst_visualalert.qml` (default off, the rate limit, the window's form and wiring as source),
`tests/unit/tst_settingsaccessibility.qml` (`test_alerts`), `tests/shell/audio_dev_guard.sh` (a bell in the shell flashes only as
the setting says). Not verified: the flash on a compositor (its blur, its frames, `just shot`), and how it reads at 1366 × 768 and
on a 4K display at scale 2.

11. O11 The microphone's key (XF86AudioMicMute, `volume microphone`): `wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle`, then the same card, `kind`
   `microphone`: the `microphone` glyph, crossed (`microphone-off`) when it is off, the name "Microphone" and the word On or Off, no line and no number.
   The key's own light follows through Omarchy's `omarchy-brightness-keyboard-mute` where it is installed. Without a microphone the key does
   nothing (logged). It works under the lock, as the volume keys do.

12. O12 A place on the screen that a window cannot take, since it cannot be made that small (docs/specs/tiling.md TL8: the plugin's `tiling` notice
   with the reason `unfit`, after a key or a drag): the same card, `kind` `unfit`, the window glyph and "GIMP is too large for that place", no line
   and no number, for `osd.sentenceDelay` (3.2 s: a sentence is read). Without a word the key seemed dead (audit of 2026-12-25, A3-37).
13. O13 The trackpad turned off or on, whoever did it (its key, Settings, Search, the last mouse going: `docs/specs/shortcuts.md` KS10): the `trackpad`
    glyph and "Trackpad off", "Trackpad on", or why it came back ("no mouse is connected"), as a notice (`Osd.showNotice`).
14. O14 **The bar's capsule says it instead of the card** (ADR-0074, amendment of 2026-12-31; owner decision Q-190), on a display whose bar can show it (`Osd.barTakes`,
    set by `MenuBar.qml`): the volume, the brightness, the keyboard's light and the microphone, with the same glyph, name and value (`Osd.title`, `valueText`, `share`), the
    level as the capsule's horizon line, for `osd.hideDelay`. The card stays for what is a sentence (O12, the notices), for a layout's name (O9, O11), under the lock, over
    a full-screen window, with a hidden bar, and while a menu or another capsule is open: `Osd.cardShown` and `capsuleShown` are never both true. The banners make
    room for the card, and for the capsule where it hangs over their column (`Popups.capsuleHang`, `CenterLogic.underCapsule`: under its foot by `osd.gap`, as long as it is
    drawn, whatever it says; its item far from the bar's end moves nothing). Two messages are the capsule's only: "Charging" or "Plugged In" when the mains come (`Battery.onBattery`; the charge as the line) and the name of
    headphones that connect (`BluetoothState`). Calm (`Osd.quiet`) keeps these two out; what a key asked for is always said.

## Acceptance criteria
| ID | Test | Level |
|---|---|---|
| O1/O2 | `qs ipc call osd display volume 0.6 false` then `scripts/dev/shot.sh osd-volume WAYLAND-1`: the card with the glyph, "Volume", "60%" and the horizon line thickened over 60 % of its length | L1 |
| O2 | `tests/unit/tst_shellforms.qml`: the card's tokens (a banner's width, the column's inset and gap, the floating corner), the horizon line and its thickened level in the line's colour, the level in words, the accessible names, the Reduce Motion jump (read as source) | L0 |
| O6 | `wpctl get-volume`, `qs ipc call volume up`, `wpctl get-volume` = +0.05, OSD visible; `volume down` restores | L1 |
| O7 | `qs ipc call brightness up` in nested: log "dev session, not changing the backlight", `actual_brightness` unchanged, OSD shows | L1 |
| O5 | on a machine without backlight, `brightness up` logs "no backlight device" | L1 (not run here: the dev machine has intel_backlight) |
| O10 | `tests/unit/tst_brightnesslogic.qml`: the key's display and step, the queue (one command per output, the last value wins) | L0 |
| O10 | real session, external display with DDC/CI: pointer on it, brightness up: `omarchy-brightness-display-ddc <output>` reads 5 more, the card on that display; pointer on the laptop panel: the backlight moves, the card there | L2 (owner, real hardware) |

## Interfaces / contracts
IPC targets (Quickshell IPC, `qs -p <shell> ipc call ...`): `osd display <volume|brightness|keyboard> <0..1> <muted>` and `osd hide` (tests; the
function is not called `show` because `qs ipc` reserves that word), `volume up|down|mute`, `brightness up|down`, `keyboard up|down` (backlight; bind the keyboard-backlight keys of the session config to it).
Tokens: `osd.*` (width, height, rowHeight, iconSize, lineThickness, levelThickness, radius, topInset, gap, hideDelay, sentenceDelay; the visual alert's alertEdge, alertLine, alertMinIntervalMs). Services: `qs.services.Brightness` (device, level, available;
external displays: `ddc`, `outputAnswers(name)`, `outputLevel(name)`, `stepOutput(name, direction)`, `setOutputLevel(name, level)`,
signal `outputLevelChanged(name)`).
Window: layer-shell Overlay, namespace `grassfield-osd`, one display only: `Osd.screenName`, the display whose brightness changed while
it is connected, else the active display (`Compositor.activeScreenName`: the focused output, the first as a last resort; Q-22).

## Dependencies (verified versions)
Quickshell 0.3.1 (`Quickshell.Services.Pipewire`, `Quickshell.Io`), `wpctl` and `brightnessctl` in `/usr/bin` (verified present),
Qt 6.11.2. External displays: Omarchy's `omarchy-brightness-display-ddc` (Omarchy 4.0.6; `ddcutil` behind it, an Omarchy base
package), found on PATH at use time; without it, no external display is controlled (one journal line).

## Degraded behavior
No PipeWire sink: volume OSD never shows, `volume` IPC commands run `wpctl` which fails silently. No backlight or `brightnessctl`
missing: see O5; brightness changes by other programs are still shown when the sysfs file exists. An external display without DDC/CI,
without i2c access, or no `omarchy-brightness-display-ddc`: its keys fall back to the built-in backlight, or do nothing (O10, one
journal line).

## Automated tests · manual verification
Per-display brightness: `tests/unit/tst_brightnesslogic.qml` (O10). Otherwise tokens (`tst_tokens`) and the L1 steps above. Evidence (before the card): `.dev/shots/osd-volume.png`,
`osd-volume-real.png`, `osd-brightness.png` (not committed); the card is not yet captured on a compositor.

## Performance · Accessibility · i18n
Idle cost: one DDC/CI query per external display when it appears, nothing while idle. The card exposes `Accessible.ProgressBar` with name "Volume N%" /
"Brightness N%" / "Keyboard brightness N%" / "Input source <name>" (translated through `qsTr`). Contrast: the kind's name is
primary text on the Mist, the level in words secondary text on the Mist (A2 roles), the line holds 3.5:1 by its colour rule.
Reduce Motion shortens the fades, and the level jumps instead of gliding (ADR-0039 step 5). Checked for French (+30 %): "Luminosité
du clavier" and « 100 % » fit the 344 card's row at Text Size 1.3 (by arithmetic, not on screen).

## Known limitations
- One card at the top of the Feed's column, on the active display (the focused output, not the first one); every screen-less surface (Notification Center, Search, Apps, switcher, centred popups, banners, OSD) opens by that one rule.
- Brightness is not changed in the dev session, so only the display path is verified there.
- No microphone OSD (the keyboard backlight HUD is requirement 8, the input source HUD 9: it shows names as the compositor reports them, not flags or abbreviations, and a real layout switch cannot be made in the nested session, which has one layout); no other placement. The keyboard HUD is not verified on hardware (the dev machine has no `kbd_backlight` LED): the logic is tested with a faked device, the look is the volume card's.
- Volume stops at 100 % (`-l 1`), or at 150 % with Settings > Sound > Allow more than 100% (`sound.above100`, off by default;
  `Audio.maxVolume`): the keys, the scroll and the sliders then go on, the card says "120%" and its line stands for 0 to 150 %.
  Turned off again, a higher level comes down to 100 %. PipeWire amplifies there: loud sounds may be distorted (the row says so).
- `omarchy-audio-output-sink` missing, or a processing output that feeds nothing yet: the level is the processing output's own.
- Hardware keys are bound in `config/hypr/grassfield/bindings.lua` (`XF86MonBrightnessUp|Down` call the `brightness` IPC target).
- External displays (O10, ADR-0045 OC-4) need DDC/CI on in the display's own menu, the `i2c-dev` kernel module loaded and read-write
  access to `/dev/i2c-*` for the user (ddcutil's udev rule or the `i2c` group): Omarchy installs `ddcutil` but neither is checked here.
  Some displays have no DDC/CI at all (many TVs, some docks and adapters, most USB-C hubs drop it), and then the keys fall back to
  the built-in backlight. Slow displays take up to about a second per write: the level moves late, the card shows the expected level
  at once. The first query after a plug detects the display's bus (seconds with several displays), so a key pressed right after a plug
  drives the built-in backlight. A level changed with the display's own buttons is not seen until the next key (DDC/CI has no change
  event; nothing polls). Near the bottom Omarchy's command steps by 1 % instead of 5 % (`+5%` below 5 %) and never goes below 1 %.
  Settings and the keys are two writers to one display: a key pressed during a Settings drag may be lost on the bus (the next one
  works). Not verified on hardware from the cloud session that built it (no display, no i2c).
