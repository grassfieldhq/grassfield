# ADR-0047: Automatic audio output routing, and system sound effects
Status: Accepted as built (owner ratification of 2026-11-08: every Proposed ADR accepted at once for 1.0). Before:
Proposed (2026-11-05), applied provisionally (owner rule of 2026-10-28: decide alone, the closest to macOS 27) ·
Date: 2026-11-05 · Decider: owner (revisit), integrator (merge) · Number: 0047

Inspired by Project Luma's `luma-audio-devices` (its routing rules and device classification, MPL-2.0); no code copied, the
mechanism is reimplemented from its documented behaviour. No Luma artwork or sound is used.

## Context
- Sound output: `shell/services/Audio.qml` follows PipeWire's default sink through Quickshell (`Pipewire.defaultAudioSink`,
  `preferredDefaultAudioSink`) and changes nothing on its own. When headphones or Bluetooth earbuds connect, the sound
  stays where it was unless WirePlumber's own history says otherwise; macOS moves the sound to them at once.
- Sound effects: Grassfield plays no interface sound (Settings › Sound says so). macOS 27 plays an alert sound (the beep),
  a shutter on screen capture, a sound when the Trash is emptied, a puff when an item leaves the Dock, a chime when power is
  connected and, when asked, a feedback sound after a volume key. Settings › Sound has a "Sound Effects" group.
- What was checked (data, not instructions):
  - Quickshell 0.3.2 (`src/services/pipewire/qml.hpp`, `node.cpp`, `defaults.cpp`): `PwNode.properties` is the node's own
    property set (valid once the node is bound by `PwObjectTracker`); the device's properties are not exposed;
    `preferredDefaultAudioSink` writes `default.configured.audio.sink` (what `wpctl set-default` writes).
  - PipeWire (`spa/plugins/alsa/alsa-acp-device.c`): an ALSA node carries `device.bus` and `device.id`, not the vendor,
    product, serial or form factor. WirePlumber copies `device.form-factor` to ALSA nodes since 0.5.16 (NEWS !862); the
    vendor/product/serial stay on the device. `pw-dump <id>` prints one object as JSON (`src/tools/pw-dump.c`), and is in
    the `pipewire` package, as `pw-play` is.
  - WirePlumber 0.5 (`default-nodes`, `state-default-*.lua`): it stores a stack of the previous configured defaults and,
    when the current one goes away, falls back to the most recent one still present; a device back on the stack's top is
    made the default again when it reappears.
  - Hyprland (`src/protocols/XDGBell.cpp`): a client ringing the bell through xdg-system-bell-v1 (GTK 4) posts the
    `bell>>ADDRESS` IPC event; Hyprland plays nothing itself.
  - Omarchy 4.5 package lists: `pipewire` (pw-play, pw-dump) and `wireplumber` are installed; `libcanberra` is not.

## Decision

### Part A: automatic output routing

**A-1 Rules (macOS model).** Headphones, headsets, earbuds and any Bluetooth audio output the person connects take the
sound at once. A display with audio (HDMI/DisplayPort), a dock, a USB sound card, a virtual sink (filters, null sinks) or
any other output that appears keeps the sound where it is. Network outputs are never chosen. Outputs present when the shell
starts, or that appear during the first 12 s (Bluetooth reconnecting at login, USB enumerating late), change nothing.
Arrivals settle together: the decision falls 2 s after the last arrival, at most 8 s after the first, so a dock or a
Bluetooth profile change is decided once; among several takers the highest `priority.session` wins. A device whose last
node left less than 3 s ago and comes back is the same connection (a Bluetooth profile switch), not a new arrival.

**A-2 A manual choice is remembered per device.** When the default moves away from a device that takes the sound by itself
and that device is still connected 1.5 s later (an unplug also moves the default), it stops taking the sound when it next
connects; choosing it again (the default moving to it more than 1 s after it arrived) brings the behaviour back. A default
change within 1 s of the new default's arrival is WirePlumber restoring its history, not a person choosing. When a device
leaves, WirePlumber's configured default at that moment, when Quickshell still resolves it, records the choice too, but
only while the leaving device is still the default as far as the router knows (a reported change is the 1.5 s check's) and
never when that configured default is the router's own last switch: the router writes the same configured default a person
does (review of 2026-11-05, MAJOR: earbuds A, then a headset B the router switched to, then A switched off, left A
remembered as "moved away"). The router's last switch is forgotten at the first default change that is not its own.

**A-3 Going back.** When the device leaves, WirePlumber already returns the sound to the previous configured default (its
stack, above); Grassfield does nothing then, so it never fights WirePlumber.

**A-4 Device keys.** `bluez:<MAC>` (from `api.bluez5.address`, else the `bluez_output.<MAC>` node name), `usb:<vendor>:
<product>[:<serial>]` (from the device's properties), else `node:<node.name>` (a stable name: ALSA builds it from the
card's udev identity). The device's properties come from `pw-dump <device.id>` (read-only, an argument vector, once per
new node); without an answer the node's properties alone decide (a USB headset is then "other": it does not move the sound,
the safe side).

**A-5 Where.** `shell/services/AudioRoutingLogic.js` is a pure state machine: fed events with a timestamp (start, node
added or updated, node removed, default changed, tick), it returns decisions and the next deadline, and keeps no timer.
`Audio.qml` feeds it from Quickshell's Pipewire module, runs one single-shot timer to the next deadline, logs every decision
(`audio routing: switched|kept|remembered ...`) and switches through `select()`, the guarded write. No new service, no
new UI: macOS has no switch for this.

**A-6 Memory.** `$XDG_STATE_HOME/grassfield/audio-routing.json` (state class, ADR-0020; 0600 in a 0700 directory, atomic):
`{"version": 1, "devices": {"<key>": {"auto": false, "name": "<description>", "at": <ms since the epoch>}}}`. Only devices that stopped taking the sound
are written (at most 64, the most recent kept); a missing, malformed or newer-version file is an empty memory and is not
rewritten until a choice changes (a newer one is never rewritten).

**A-7 Dev sessions.** A nested session sees the owner's PipeWire: the router runs and logs its decisions, but the switch
goes through `Audio.backendWrite`, which refuses it (`dev guard: audio output device suppressed`); its memory lives in the
dev state directory. `pw-dump` only reads.

### Part B: sound effects

**B-1 An original sound set** (`branding/sounds/`): `generate.py` (Python standard library: `wave`, `math`, `struct`;
additive synthesis with envelopes, a fixed-seed noise generator, 44.1 kHz mono 16-bit) writes the WAV files of the
`grassfield` sound theme; `--check` fails when a committed file differs. Licence: MIT, the project's own (the generated
sounds are the script's output). **Owner confirmed (2026-11-06):** MIT for the generated sounds (the
integrator's choice of 2026-11-05), although Grassfield's other own art is CC-BY-SA-4.0 (owner decision of 2026-10-27). Nothing imitates or names Apple's sounds.

| File (Sound Naming Specification name where one exists) | Use |
|---|---|
| `grassfield-alert-meadow.wav` (default), `-dewdrop`, `-reed`, `-lantern`, `-ember`, `-thistle` | Alert sound choices |
| `bell.wav` (link to the default alert, installed by the PKGBUILD) | Error bell of libcanberra users |
| `screen-capture.wav` | Screenshot shutter |
| `trash-empty.wav` | Empty Trash |
| `audio-volume-change.wav` | Volume feedback |
| `power-plug.wav` | Power adapter connected |
| `grassfield-dock-remove.wav` | An item dragged off the Dock |

**B-2 The theme.** `branding/sounds/grassfield/index.theme` (`Inherits=freedesktop`, directory `stereo`), installed by the
PKGBUILD to `/usr/share/sounds/grassfield`. The session's sound theme: `packaging/dconf/grassfield.d/30-sounds.conf`
(`org.gnome.desktop.sound theme-name='grassfield'`, `event-sounds=true`, `input-feedback-sounds=false`), defaults, not
locks. The theme's one directory is `stereo` though the files are mono: the Sound Theme Specification's output profile
names the device the sounds are meant for (stereo speakers or headphones), not the files' channels, and `stereo` is the
profile every player looks up first.

**B-3 Settings (contract keys, ADR-0020).** `sound.alert` (enum of the six ids, default `meadow`), `sound.alertVolume`
(0 to 1, default 0.75), `sound.effectsOutput` (`""`: the selected output device, else a PipeWire node name; rule
`nodeName`), `sound.uiEffects` (default true), `sound.volumeFeedback` (default false, as macOS).

**B-4 Settings › Sound** gets the macOS 27 "Sound Effects" group above "Output & Input": Alert sound (inline pop-up; a pick
plays it, and a play button beside it plays it again), Play sound effects through ("Selected Sound Output Device" and each
output; a remembered output that is not connected shows as "Device not connected"), Alert volume (the slider row; the alert
plays once the drag rests), "Play user interface sound effects", "Play feedback when volume is changed". No "Play sound on
startup": Grassfield has no start-up sound. Previews run `pw-play` through the Settings backend's guarded actions (a new
exact form in `systemguard.cpp`, so a dev session plays nothing).

**B-5 Who plays what.** The shell's `Sounds` singleton (`shell/services/Sounds.qml`; the rules are `ui/Grassfield/Ui/SoundEffects.js`, public in Grassfield.Ui because
Settings' previews build the same argument vectors) plays:
- the alert on Hyprland's `bell` event (GTK 4 apps' error bell), at the alert volume, through the effects output; an alert
  volume of 0 silences it ("alert sounds off": then the error bell is silent too, as on macOS);
- interface sounds when `sound.uiEffects` is on: Empty Trash (`Trash.emptyNow`), an item poofed off the Dock, power
  connected (on battery → on the adapter, after start), at the alert volume through the effects output;
- volume feedback when `sound.volumeFeedback` is on: once 350 ms after the last volume up/down key (macOS plays it when the
  key is released; Grassfield's keys repeat after 250 ms, so a held key plays once at its end), at full stream volume through
  the default output (the volume being changed), never for mute.
The same sound is not started twice within 120 ms. GNOME's keys follow these settings (integrator decision of
2026-11-05): `org.gnome.desktop.sound event-sounds` is on only while interface sounds are on and the alert volume is above
0 (`SoundEffects.gnomeEventSounds`; GNOME has one switch for both, the stricter reading wins), `input-feedback-sounds` off;
the shell writes them with `gsettings set` (an argument vector) a second after start and after each change, never in a dev
session. So libcanberra and GSound applications, their error bell included, are silent when Grassfield's alerts or interface
sounds are. `grassfield-capture` plays the shutter itself (it is not part of the
shell) once grim has taken the picture (saved, or copied alone with `--save clipboard`), reading the three keys it needs from `grassfield.json` with the contract's rules.
Everything runs `pw-play` with an argument vector (`--media-role Notification --volume V [--target NODE] -- FILE`), never a
shell. Volumes are cubic, as `wpctl` and the volume keys (stream volume = level³).

**B-6 Do Not Disturb.** macOS keeps alert, interface and volume sounds with a Focus on (a Focus silences notifications);
Grassfield does the same. Notification sounds stay out of this ADR (Grassfield's notifications play none).

**B-7 Dev sessions.** `Sounds.play` in a dev session logs `dev guard: sound <event> suppressed` and runs nothing (the nested
session would play on the owner's speakers); the capture helper runs only in a real session (its binding is real-session
only).

## Packaging
`grassfield-desktop` installs `/usr/share/sounds/grassfield/{index.theme,stereo/*.wav}` and `bell.wav` (a link to the
default alert), ships `packaging/dconf/grassfield.d/30-sounds.conf`, and depends on `pipewire` (pw-play, pw-dump; already
on every Omarchy install, declared rather than assumed, as wireplumber is). `sound-theme-freedesktop` is not required: an
inherited theme that is missing only means no fallback for names Grassfield does not ship.

## Persisted files (amends ADR-0020's table)
| File | Directory | Writer / reader | `version` | Notes |
|---|---|---|---|---|
| `audio-routing.json` (ADR-0047 A-6) | state (0600 in 0700, `services/write-private.sh`) | shell / shell | 1 | the devices that stopped taking the sound; at most 64; a newer version is read as empty and never rewritten |

## Failure modes
- Wired headphones in a laptop's jack are a port of the built-in sink (ALSA's route changes on that node; no node appears),
  and Quickshell exposes neither routes nor port availability, so they never take the sound when the default is another
  output (HDMI, a dock, USB). PipeWire itself moves the built-in sink's route to the headphones, which covers the usual case
  (the built-in output is the default). Watching the card's routes would mean polling `pw-dump` or a `pw-mon` process:
  not cheap or reliable enough for this slice (review of 2026-11-05, MINOR 3: recorded as a limit).
- `gsettings` without the org.gnome.desktop.sound schema (gsettings-desktop-schemas missing): the write fails, nothing else.
- No PipeWire, or Quickshell not ready: no routing; `pw-play` missing: no sound (one warning per start).
- `pw-dump` fails or times out (2 s): the node's own properties decide (A-4).
- A wall-clock jump: deadlines are timestamps of `Date.now()`; a jump at worst decides early or late once.
- A user repeat delay above 350 ms (Settings › Keyboard): a held volume key plays the feedback also at its start.
- The effects output gone: the shell plays through the default output; the capture helper leaves the fallback to
  WirePlumber (a missing target falls back to the default).

## Tests
- `tests/unit/tst_audioroutinglogic.qml`: classification, keys, startup grace, settle and its cap, takers and priority,
  memory (move away, unplug, WirePlumber restore, choose again, removal with the configured default), reconnect, deadlines,
  persistence (version, malformed, cap).
- `tests/unit/tst_soundslogic.qml` (SoundEffects.js): alert files, argument vectors, volumes, targets, settings gates,
  debounce, repeat gap; `tests/unit/tst_settingssystem.qml`: the Sound Effects group (pick and preview, outputs, alert
  volume, switches, dev session).
- `tests/unit/tst_settingscontract.qml` vectors for the new keys; `tests/unit/settings/tst_systemguard.cpp` for `pw-play`.
- `branding/sounds/generate.py --check`; `tests/shell/capture.sh` (a `pw-play` fake: played after a save and after a copy to
  the clipboard, not when the switch is off or the alert volume is 0, not when no picture was taken).
- `tests/shell/audio_dev_guard.sh`: the guard body also checks that `Sounds.play` runs nothing in dev and that GNOME's
  keys are not written (a `gsettings` shim), and that both run in the control.
- `tst_audioroutinglogic.qml` after the review: the router's switch then the first device leaving (reported or not yet),
  two takers in a row, a person's choice after a router switch, a device that never had the sound; each of the four
  conditions of the removal rule has a mutant that fails a test.

## NOT VERIFIED (cloud container: no PipeWire, Quickshell runtime or Hyprland)
- Routing on real hardware (Bluetooth earbuds, a USB headset, an HDMI display, a dock); WirePlumber's fallback on unplug.
- That `pw-dump <id>` answers within 2 s on the owner's machine; the node properties of the owner's devices.
- Every sound played (`pw-play`, volumes, `--target`), Hyprland's `bell` from a GTK 4 app, the capture shutter.
- Settings › Sound's new group: visual NOT verified.

## Amendment A-1 (2026-12-10): one tonal family, a loudness per class, Quiet and Calm, the notification sound, the visual alert

Status: accepted (owner decisions Q-27, Q-28 and Q-38 of 10 December, cahier des charges section 13; UI audit 2026-12-09
§ 10.3). It replaces B-6 and the parts of B-1, B-2 and B-5 named below; the rest stands.

- **A-1.1 One family (B-1).** Every sound is a tonal voice of `generate.py`: the mallet, the felt mallet, the bell, a tone whose
  pitch moves, the pluck. The noise voice is gone: `screen-capture` is one light strike of a small bell (not two clicks, not a
  shutter: the word is gone from the code), `trash-empty` three felt notes falling by fourths, `grassfield-dock-remove` one soft
  felt tone sinking a fourth (not the retired "poof"), `audio-volume-change` a short felt tap. Noise only excites the pluck and
  breathes faintly under the reed. Fixed seeds, standard library only, at most 0.9 s, peaks at most -3 dBFS.
- **A-1.2 A loudness per class.** Each file is set to its class's target, measured as the loudest 400 ms of the K-weighted signal
  (ITU-R BS.1770 momentary loudness): alerts -19 LUFS, the volume feedback -19, the events (capture, Trash, Dock, power) -21, the
  notification -23 (docs/design-system.md section 9). The generator refuses a sound that cannot reach its target under the peak
  and mean ceilings. Measured on the committed files: every one within 0.01 dB of its target (`generate.py --loudness`).
- **A-1.3 Volume feedback (B-5)** plays at the alert volume, no longer at full stream volume, through the default output: the
  alerts' level, as the audit asked.
- **A-1.4 Repeat gap (B-5).** The same event never starts again while it plays: the gap is the file's length
  (`SoundEffects.DURATION_MS`, `gapFor`), never under 120 ms. A burst of bells plays one alert at a time (it stacked up to 7).
- **A-1.5 Quiet and Calm (replaces B-6, Q-28).** They hold the calls from outside: the alert (an application's bell), its edge
  flash, the notification sound, and the bell of libcanberra and GSound applications (`event-sounds` off: GNOME has one switch,
  so those applications' other sounds go with it). The answer to the person's own action stays: the capture, Empty Trash, a
  removal from the Dock, power connected, the volume. `Sounds.quiet` is the banners' own rule (`CaptureFile.silenced`: Quiet as
  set, or the Quiet a recording asks for).
- **A-1.6 The notification sound (Q-38).** `grassfield-notification.wav`, event `notification` (kind `notice`), key
  `sound.notifications` (default true, Settings > Sound > "Play a sound for notifications"). Played when a notification's banner
  is posted: a new notification of normal or critical urgency without the hint `suppress-sound` (`History.bannerSound`); never a
  replacement, a low-urgency one, the shell's own notices (no sound at start), under Quiet or Calm, or at an alert volume of 0.
  The capture helper's notice carries `suppress-sound`.
- **A-1.7 The visual alert (Q-27).** Key `accessibility.visualAlert` (default false), Settings > Accessibility > Hearing > Alerts.
  Every alert bell flashes the active display's edge in Highland Mist (`VisualAlert`, `EdgeFlashWindow`; docs/specs/osd.md
  § Visual alert), at any alert volume, held with the alert by Quiet and Calm, at most three flashes a second (WCAG 2.3.1).
- **A-1.8 Empty Trash from Files.** Files empties the Trash through KIO; once the job succeeded it asks the shell for the same
  event (`qs ipc -p <shell> call sounds trashEmptied`, `FileLogic::trashEmptiedCall`). That IPC plays `trash-empty` and nothing
  else, through `Sounds.play` (its switch, its gap, the dev guard).
- **A-1.9 libcanberra and GSound (B-2).** The theme inherits no other theme (`Inherits=freedesktop` removed). Their error bell is
  the chosen alert: the packaged `bell.wav` stays the default alert, and the shell links `$XDG_DATA_HOME/sounds/grassfield/stereo/
  bell.wav` (or `~/.local/share/...`) to the chosen alert's file (`SoundEffects.bellLink`; `mkdir -p`, then `ln -sfnT`, argument
  vectors), at start and after each choice, never in a dev session. libcanberra looks a theme's directories up in the data home
  before the data directories (as read from its sound-theme lookup; not verified on a session). Limit: libcanberra itself falls
  back to the `freedesktop` theme for a name a theme lacks, whatever `Inherits` says (same source, not verified), so an installed
  sound-theme-freedesktop can still answer names Grassfield does not ship.
- **A-1.10 Provenance in every check.** `just check-sounds` (`generate.py --check`) runs in `just check-quick` and `just check`.
- **A-1.11 Dev sessions (B-7).** The capture helper plays nothing in a dev session either (`dev_session()`, ADR-0019's rule),
  whatever binding started it.

Persisted files (amends ADR-0020's table): the bell link `$XDG_DATA_HOME/sounds/grassfield/stereo/bell.wav`, a symbolic link the
shell writes in the person's data directory (no version: it is remade from `sound.alert` at each start).

Tests: `tests/unit/tst_soundpalette.qml` (the family as source, the lengths, the loudness re-measured per class, the wiring of
Files, the notification and `check-sounds`), `tst_soundslogic.qml` (the gap, Quiet and Calm, the notification sound, the bell
link), `tst_notifhistory.qml` (`test_bannerSound`), `tst_visualalert.qml`, `tst_settingsaccessibility.qml`, `tst_settingssystem.qml`,
`tests/unit/files/tst_filelogic.cpp` (`TrashSound`), `tests/shell/capture.sh` (no sound in dev, the notice's hint),
`tests/shell/audio_dev_guard.sh` (no bell link in dev; the link made in the control, in the test's own data directory).

Not verified: listening to the redrawn sounds (the D1b panel's "à écouter"), any sound on PipeWire, the notification sound in a
session, libcanberra's lookup of the bell link, the edge flash on a compositor.
