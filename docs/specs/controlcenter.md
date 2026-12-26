# Quick Settings spec · shell-engineer · M2; Grassfield's form in lot 6 (ADR-0068)

UI naming: the user sees "Quick Settings" (fr « Réglages rapides »). The words are the lexicon's (cahier des charges R-4.8.5,
docs/design-system.md section 13): the do-not-disturb toggle is **Calm** (fr « Calme »), the one mode of cahier des charges
section 13, Q-42; Stages is **Plateaus** (fr « Plateaux », R-4.8.2). A long tile name wraps to a second line inside its
tile (two lines at most) at its own size; only a single word wider than the tile, which a larger Text Size makes ("Apparence" at
1.3), is drawn smaller, as large as the tile lets it and never under its size at Text Size 1 (`RadioRow.fittedSize`), and past that ends in
an ellipsis (GF-097); the state line follows the same rule and wraps to two lines too: only a device or network name
longer than that ends in an ellipsis (`tests/unit/tst_cclabels.qml`); the accessible name stays "name, state".

Identifiers (R-4.8.3). Lot 6 reworked the module, so its own components lost the old name: `shell/overlay/QuickSettings.qml`
(was `ControlCenter.qml`), `controlcenter/Tile.qml` (was `Module.qml`), `controlcenter/ToggleTile.qml` (new),
`controlcenter/PlateausToggle.qml` (was `StagesToggle.qml`), the Overlay's component `quickSettings`. Kept, as wire names or
names other modules share: the popup kind `controlcenter` (`Popups.open`, the menu bar's item, `PopupKinds`), the IPC target
`controlcenter` (`volume`, `brightness`, `state`...), the directory and QML module `shell/overlay/controlcenter`
(`qs.overlay.controlcenter`, named like that kind), the tokens `quicksettings.*`, `panel.cc*` and `panel.controlCenterWidth`,
the settings keys (`calm.on` since Q-42, `windows.stages`, `material.*`, `appearance`), the services' own names
(`Notifications.calm`, `setCalm`, `Settings.windowsStages`).

## Layout and motion (lot 6: cahier des charges § 6.7, R-7.3, R-7.7, R-8.4; docs/design-system.md sections 4.3, 8 and 12.12)
`shell/overlay/QuickSettings.qml` + `shell/overlay/controlcenter/*` (pure logic in `Model.js`, tests `tests/unit/tst_ccmodel.qml`).
- **One panel** (§ 6.7 keeps "un panneau unifié"): one Material of Highland Mist, the panel class, `radius.panel` (R-4.5.1),
  the "menu" elevation (a popover's shadow, section 7), `quicksettings.panelPadding` (one gap) round its content. It is the
  only surface: `QuickSettings.surfaces` is `[panel]` and the Overlay gives it one blur region on the panel itself. The tiles
  are its near plane (cahier § 5.2, "Deux reliefs"), never surfaces of their own (no blur, grain or shadow: `Tile.qml`).
  Position: under the menu bar at the right edge (`quicksettings.edgeMargin`, `topGap`, set in `Overlay.qml`), 16 from both,
  the Feed's and the banners' inset (`notification.centerInset`; UI audit 2026-12-09, 5.4).
- **The grid** (12.12): 4 columns of `quicksettings.cell` 63, `quicksettings.gap` 13 (`panel.controlCenterWidth` 291). From the
  top:
  1. The toggles, a Flow declared in row order (so Tab follows rows): Wi-Fi, Bluetooth, Calm (the moon) and Appearance (its
     own symbol, `appearance`: a sun on the horizon line, light and dark at once; the Auto choice of its detail shows it too),
     Airplane Mode, Plateaus, Night Light, On-Screen Keyboard, Rotation Lock and Low Power Mode, each a tile of two cells with its name and its state (audit of
     2026-12-24: the last four were a glyph alone, named only by a tooltip). A toggle with nothing behind it (no Wi-Fi device or
     NetworkManager, no Bluetooth adapter (one plugged in later brings its tile: `BluetoothState` waits for BlueZ on the system bus before
     it lets Quickshell look for it, which it does once), no rfkill or radio switch, no plugin `stages-available`, no `grassfield-nightshift`
     or hyprsunset, no squeekboard, no picture that turns with the computer, no laptop battery) is not shown and the tiles after it close up: no hole, no fake toggle.
  2. The levels: one tile (corner `quicksettings.radiusSlider`, the card role, 12: docs/design-system.md section 6.1) with a row each (`quicksettings.levelRowHeight` 32, at least
     `density.minHit`): the display (sun), the keyboard backlight (keyboard, only with a `*kbd_backlight` LED) and the sound,
     whose glyph is its mute button and whose chevron opens the sound devices. The tile shows from the rows' own conditions (`levelDisplay`, `levelKeyboard`, `levelSound`), never from their `visible`: that is the effective visibility, false while the panel is hidden, and a tile built on it stayed off from the second opening (rc13; `tests/shell/quick_feed`). Each row: its glyph (`quicksettings.levelGlyph`
     18), the knobless slider shared with the sound menu (`Slider.knobless`, `control.sliderTrackCompact`), named by its
     accessible name. Every row keeps one leading column (the mute button's width) and one trailing column (the devices
     chevron's), empty where the row has no control there, so the tracks start and end on one vertical (UI audit 2026-12-09,
     5.4). The tile is hidden when no level has a device.
  3. Now Playing, a strip across the panel (a 4x1 tile, corner `quicksettings.radiusTile`): the artwork (`panel.ccArtSize`,
     `radius.artwork`), the title and the artist on two lines, previous / play-pause / next; shown only while something plays
     or a track is paused (`StatusLogic.nowPlayingShown`, the bar item's rule; UI audit 2026-12-09, 5.4: the empty strip was
     noise), "Not playing" with its controls disabled if the player goes while it is shown. The artwork and the title open the app that plays. The Now Playing status item's popover
     shows the same tile on the one popover form, Grassfield.Ui's `Popover` (the panel class, `radius.popover`, no tail; `NowPlayingPopover.qml`, the corner the blur takes: `PopupKinds.blurCorner`; docs/design-system.md section 12.10).
  4. The battery's line, as text on the panel (only with a laptop battery): its glyph, the charge (Inter 13/600) and where the
     power comes from (`Battery.description`, wrapping to two lines); then the dev guard's note ("dev: not applied", or why
     Airplane Mode used its fallback) for `panel.ccNoteTimeout`.
- **A toggle tile** (`ToggleTile.qml`: a `Tile` holding a `RadioRow`). The disk (`quicksettings.iconDisk` 36) sits in the
  tile's rounded end, concentric with it (13.5 from the edges): the disk, the name (Inter 13/600, the headline role) and
  the state (Inter 12/400, the callout role, secondary colour); a toggle with a detail (Wi-Fi, Bluetooth, Appearance) shows a
  chevron right after its state whenever the state leaves it room on its line (it never takes room from a word: "Automatique"
  fills the line).
  At rest the tile takes the text colour at `quicksettings.tileFillOpacityLight` / `Dark` (6 % / 10 %) inside and
  `tileOutlineOpacity` (10 %) round it; on, the accent's tint (`tileOnTintOpacity` 14 %) and outline (`tileOnOutlineOpacity`
  35 %): the window capsule's language (12.3). Increase Contrast doubles the outline. The state is never in the colour alone
  (R-8.4): on, the disk is filled with the selection colour (the controls' accent) and the glyph is the selection's text
  colour; off, the glyph stands alone on the tile; the state line and the accessible name say it in words. A2
  (`tests/unit/tst_quicksettings.qml`): the glyph holds 3:1 on its disk and the name and the state 4.5:1 on a tile at rest
  and on, over the panel's Mist at its floor on a black and a white wallpaper, in every accent and both appearances.
- **Detail in place** (12.12): opening Wi-Fi, Bluetooth, Sound (output and input lists) or Appearance (Appearance + Material)
  shows the detail in the same panel instead of the tiles: back button, title (Inter 15/600, the title role), power switch
  (Wi-Fi, Bluetooth), then the list; Sound's two lists each under Grassfield.Ui's section header ("Output", "Input":
  `SectionHeader`, Inter 13/600 at the rows' label inset, docs/design-system.md section 12.21). Esc and the Left key go back first, then Esc closes; focus returns to the tile (or the
  sound chevron) that opened it. Each section's list is made when it is opened and let go when it closes (a Loader per
  section), and the whole panel is made once in the background four seconds after start and let go (`Overlay.qml`
  `prewarm`): the first click only makes the instance, compiled types ready.
- **Entrance** (R-7.7, design-system section 8): the panel comes in from the screen's right edge, the edge it stands against:
  it starts `entranceTravel` (its width and `quicksettings.edgeMargin`) to the right of its place and slides there over
  `motion.panel` (650 ms) on `motion.curvePanel`, whose control point 1.04 is the section's "slight overshoot". The panel
  itself moves (its `x`), so its blur region and its grain follow it; its Mist is judged over its place at rest
  (`Material.backdropRect` = `QuickSettings.restRect`). Under Reduce Motion (R-7.3) it does not move: it fades in where it
  stands within `motion.reducedMax` (`Appearance.duration`).
- **Exit** (lot D, design-system section 8): closed, it goes back to that edge over `motion.normal` (220 ms) on
  `motion.curveExit`; under Reduce Motion it fades out where it stands within `motion.reducedMax`. One mechanism owns the way in
  and out, `shell/platform/PanelMotion.qml` (`QuickSettings.panelMotion`, `enter: "panel"`). The Overlay keeps it loaded, drawn
  in its place and mapped until the exit ends (`Overlay.leaving`, `drawnKind`), while the keyboard and the input go at once
  (`engaged` follows `open`: keyboard None, empty input mask, a late press swallowed); its blur follows it to the edge (not
  through the Reduce Motion fade). Opened again on that output during the exit, it comes back from where it is. The compositor
  adds no fade to the overlay layer (`windows.lua`, `gf-overlay-no-anim`): its menus fade out in the shell too (menubar.md).
  Tests: `tests/shell/quick_feed` (the real panel: off its place by its travel at the start, on its way at a third, at its place
  within motion.panel; closed, no input at once, at its edge within motion.normal, back from where it was when opened during
  the exit; under Reduce Motion in place, faded in and out within motion.reducedMax), `tests/unit/tst_panelmotion.qml`,
  `tests/shell/panel_exit_wiring.sh`, `tests/shell/reduce_motion_wiring.sh`, `tests/unit/tst_motionroles.qml`,
  `tst_quicksettings.qml`.
- **Heights glide** (UI audit of 2026-12-12, M6; design-system section 8, "Quick Settings resize"): one owner per change.
  Opening or closing a detail swaps the panel's content; for `motion.normal` (`swapping`) the panel's height glides over
  `motion.normal` on the standard curve, its content clipped to the gliding edge (the clip is on the content, never on the
  Mist, whose shadow lies outside the shape). Inside a detail, the Wi-Fi and Bluetooth lists glide their own height when they
  gain or lose rows (`glide`, off while the panel swaps) and the panel follows them frame by frame. The Mist is judged over the
  height at rest (`restRect` from `panel.restHeight`), never once per frame of a glide; the panel's first layout as it comes in
  is not animated. Under Reduce Motion every height is taken at once (no motion; nothing to fade).
- **No re-sort under the pointer** (M6): while the pointer is over the Wi-Fi or the Bluetooth list, or the keyboard is in it,
  its rows keep the order they are shown in (`Model.holdOrder`): a row still there keeps its place and takes its fresh values
  (strength, connecting, battery), a row gone leaves, a new one comes last. The list takes the sorted order again (connected
  first, then by strength or name) as soon as it is let go. Tests: `tst_ccmodel.qml` (`test_holdOrder*`, `test_heightsGlide`).
- **Keyboard** (CC9): Tab follows the rows (the toggles are declared in row order). Up/Down move focus to the tile above or
  below and Left/Right to the control beside (spatial navigation, `Model.navTarget`), so walking the panel with Down never
  changes a value. A focused level changes with Left/Right (Home/End: ends) only; its Up/Down move focus
  (`Slider.verticalKeys: false`). Space toggles a tile; Return too, except on a tile with a detail (Wi-Fi, Bluetooth,
  Appearance), where Return opens it, and so does Right on the last tile of a row. Left (or Esc) goes back in a detail, then Esc
  closes; at the panel's edge Left/Right step to the menu bar's previous or next status menu. The focus ring (3 px outside,
  keyboard only) follows each tile's corner.
- Not built (no backend or out of scope): file sharing between devices, display mirroring, a screenshot tile, an edit mode.

- Wi-Fi: Quickshell Networking; scan list (deduplicated, connected first, then strength), lock icon for secured, connect to known/open networks, new WPA/WPA2/WPA3-personal network: inline password field (`connectWithPsk`), 802.1X: Settings › Wi-Fi, which has the form. A click on the network in use shows its details under the list (`ConnectedDetails`: the signal, the security) and never cuts it; Disconnect is a button there (usage audit of 2026-12-24, U11). A captive portal (NetworkManager's connectivity is Portal, held `quicksettings.signInSettleMs`) reads "Sign-in needed" on the tile, in the row and in the menu bar's network menu ("Open the Sign-In Page…"), and sends one notification per network whose click opens the page: any plain http address leads there, and the one opened is the address Arch's NetworkManager asks for its own check (U8). Scanning is enabled only while the list is open. SSIDs are PlainText and elided. States (StateMessage, docs/specs/ui.md, States): "Searching for networks…" with the shared Spinner, then "No networks found" once a scan has found nothing for `quicksettings.wifiScanTimeoutMs` (10 s; a network that appears or Wi-Fi switched off and on starts the wait again); "Wi-Fi is off"; a failed join says "Could not join “name”." with one written sentence for its kind (NetworkManager's reason code to the log only), wrapped, never cut. The last row, "Wi-Fi Settings…", closes the panel and opens Settings › Wi-Fi. Without the network service or a Wi-Fi adapter the tile is hidden (the shell hides the control; Settings explains).
- Bluetooth: paired devices with their battery if exposed; a click connects a device, or shows a connected one's details with Disconnect as a button (U11). Devices are not discovered or paired from here (no pairing flow): the empty list says "No paired devices" with "Pair a device in Bluetooth Settings.", and the last row, "Bluetooth Settings…", opens that pane. A connection or disconnection that falls back (Connecting, then Disconnected) or has not arrived after `quicksettings.bluetoothConnectTimeoutMs` (20 s) is said by the shell's failure notice in the Feed (`Failures`, docs/specs/ui.md, States), never silent.
- Airplane Mode (CC3, conflict C-QS-1 resolved: the rfkill requirement is the stricter and is implemented): an rfkill soft block of Wi-Fi, Bluetooth and cellular radios (`rfkill block|unblock wlan bluetooth wwan`, `shell/services/Rfkill.qml`, pure parsing in `Rfkill.js`). No root: `/dev/rfkill` is opened through the session's uaccess ACL (logind). State is read from `rfkill --json list` and refreshed by `rfkill event` (event driven). NetworkManager and BlueZ follow the block. When rfkill is not usable (no `/dev/rfkill`, not readable and writable by the user, or no `rfkill` tool) the tile falls back to the Wi-Fi radio (NetworkManager) and the Bluetooth adapter power (BlueZ) and says so in plain words in the note line at the panel's foot ("Airplane Mode turns Wi-Fi and Bluetooth off one at a time on this computer."); rfkill's reason goes to the log only (UI audit 2026-12-09, section 10.6: no tool name on screen). Airplane Mode is its own state: turning it on remembers which radios were on (`Airplane.js`, persisted in `$stateDir/airplane.json`) and blocks them all; turning it off restores exactly those and leaves the others as they were. Wi-Fi switched off alone is not Airplane Mode (the state is not derived from the radios), and a persisted on is erased (written, not just hidden) once every known radio is on again, checked at start and after each change (3 s grace after switching on, so a failed block leaves nothing behind). The state file is `airplane.json`, mode 0600 in a 0700 directory. The tile's state is On or Off. The dev guard applies to both paths and changes no state.
- Battery (§5.2 duty; hidden without a laptop battery): the battery's line on the panel (lot 6; it was a 4x2 module) with the percentage, the power source (Power Adapter or Battery) and the time remaining or until full, and a 1x1 toggle tile, Low Power Mode (the power-saver profile of power-profiles-daemon through `PowerProfiles`; off returns to Balanced). `shell/services/Battery.qml`, logic in Grassfield.Ui's `BatteryLogic.js` (shared with the menu bar, the Battery widget and Settings › Battery: one wording of the states, one duration, the low and critical levels; UI audit 2026-12-09 § 10.6), test `tests/unit/tst_battery.qml`. The line reads "Power Adapter · 1:12 until full" (the source, then `BatteryLogic.stateText`) and shows the menu bar's level glyph. The dev guard refuses the profile change. When the power source changes, the service runs `omarchy-powerprofiles-set autodetect`, so the profile Omarchy remembers for that source applies (Settings > Battery > Low Power Mode sets the two; Omarchy's own shell did the same); never in a dev session.
- On-Screen Keyboard (audit 2, A11-41): a toggle tile of `accessibility.onScreenKeyboard` (docs/specs/settings.md, "Everyday functions"), there once
  squeekboard is installed (looked for each time Quick Settings opens). Rotation Lock: `displays.rotationLocked`, there while Settings > Displays turns
  the picture with the computer and the sensor speaks (`PanelRotation.available`).
- Night Light: a toggle tile (lot 6; it was a switch on the Display module's title line), driving `packaging/bin/grassfield-nightshift on|off|status` (interface unchanged: `status` prints `on` or `off`; hyprsunset behind it; `off` whenever hyprsunset does not run, and from nothing but a whole temperature it answered). Hidden when the helper or hyprsunset is missing. The state is read each time Quick Settings opens and after each change (no event source). The dev guard refuses the change (hyprsunset is the owner's). A change the helper reports as failed is said by the shell's failure notice (`Failures`). `shell/services/NightShift.qml`.
- Slider IPC (acceptance CC5/6): `qs ipc call controlcenter volume <0..1>` and `brightness <0..1>` make the same calls as the sliders (the dev guard answers `refused: dev guard`); `volumeLevel` and `brightnessLevel` read what the sliders show. Volume scale: PipeWire stores a linear channel volume; `wpctl`, pavucontrol and the volume keys use the cubic one (`wpctl get-volume` 0.50 is linear 0.125), and Quickshell's `PwNodeAudio.volume` already speaks the cubic one (measured nested: raw 0.007994, `wpctl` 0.20, `PwNodeAudio.volume` 0.20). The shell reads and writes it as is everywhere (sliders, menu bar label, OSD, `volumeLevel`; `Audio.qml`), so the slider is perceptual and equals `wpctl`; `volumeLevel` reads the real sink even under visual fixtures (`Audio.deviceVolume`), not the fixed 0.50. Test hooks: refused (`refused`) outside a dev session (docs/specs/security.md "IPC surface", SEC-04). Test: `tests/shell/cc_sliders_ipc.sh` (nested). The write half of the acceptance is the owner's L2 check with the sliders themselves (drag, then `wpctl get-volume @DEFAULT_AUDIO_SINK@` / `brightnessctl -m get`).
- State IPC (dev only, read-only): `qs ipc call controlcenter state` answers JSON `{appearance, dark, transparency, reduceTransparency, reduceMotion, calm, nightShift}` (`nightShift` is `hidden` without the helper or hyprsunset, else `on`/`off`), what the shell applies. Used by `tests/visual/flow-quicksettings.sh` and `flow-settings.sh`.
- Sound: the volume of each app that plays (`docs/specs/menubar.md`, Sound menu), then output and input device lists (PipeWire), default checked; an empty list says "No output devices" or "No input devices" (StateMessage); the last row, "Sound Settings…", opens that pane.
- Dev guard (`GRASSFIELD_DEV=1`): Wi-Fi/Bluetooth/airplane toggles, connects, device switches and mute are not executed (logged as `dev guard: ... suppressed`, a "dev: not applied" line appears at the panel's foot); nothing ever changes the owner's audio (volume, mute, default output or input, volume keys), brightness, keyboard backlight or the Now Playing transport: every audio write goes through `Audio.backendWrite()`, which refuses before touching the backend (no exception path; `tests/shell/audio_dev_guard.sh`). A slider whose change is refused snaps back to the real value.
- Known gaps: Bluetooth device lists are not exercised in the dev session guard keyboard backlight and Bluetooth device rows unverified on this hardware (no kbd LED, no paired devices).

**Components (UI audit of 2026-12-12, K5).** The Wi-Fi password is the shared `PasswordField` (password echo, no prediction or learning by the input method, no copy; `control.fieldHeight`, the focus ring outside): Return joins (the field hands its text over once and empties itself), Escape empties it first, then gives up the network.

## Auto appearance (CC8, owner decision 2026-10-23)
Appearance offers Light, Dark and Auto in Quick Settings (Appearance detail) and in Settings > Appearance; the same `appearance` key (`dark|light|auto`) in both. Auto is light by day and dark at night. Grassfield has no location service, so it uses a fixed local schedule, dark from 19:00 to 07:00 (tokens `autoAppearance.darkFromHour` 19 and `darkToHour` 7, local clock). The rule is one pure function (`ui/Grassfield/Ui/AutoAppearance.js`; C++ copy `apps/autoappearance.h` for Files and Preview, kept equal to the tokens by `tests/shell/auto_appearance_tokens.sh`). The shell, Settings, Files and Preview re-evaluate it every `autoAppearance.recheckInterval` (60 s) only while the setting is "auto", so every surface switches within a minute of the boundary. The Quick Settings Appearance tile's state shows Light, Dark or Auto; its glyph shows the appearance in effect. With Settings > Appearance > Terminal and Developer Apps > Match Appearance on, Omarchy's theme follows each of these switches too (`shell/services/TerminalTheme.qml`, after `autoAppearance.terminalSettleMs`; ADR-0045 OC-11, docs/specs/settings.md).

## Purpose and non-goals
Quick settings backed by real services only (§5.8): NetworkManager (Quickshell Networking), BlueZ (Quickshell
Bluetooth), PipeWire (Quickshell Pipewire), UPower, MPRIS, brightness via `brightnessctl` or logind
`SetBrightness` (no root). Non-goals: file sharing between devices, display mirroring (no backend), privileged commands from QML.

## Functional requirements
1. CC1 Wi-Fi tile: on/off, current SSID; expand → scan list, connect to known/open networks; secured new
   network → password field (NetworkManager agent via Quickshell); the network in use → its details, with Disconnect; 802.1X → Settings.
2. CC2 Bluetooth tile: power on/off, expand → paired devices: connect, or details with Disconnect.
3. CC3 Airplane mode: rfkill soft block (no root); NetworkManager/BlueZ switches only as the stated fallback.
4. CC4 Calm tile (fr « Calme », the lexicon's one mode for Do Not Disturb and Focus, Q-42) ↔ `calm.on`, the same switch as Le Fil's head (docs/specs/notifications.md).
5. CC5 Display brightness, keyboard brightness if present. One Display slider for each display whose brightness can be set
   (A11-45; `services/BrightnessLogic.js` `sliderTargets`): the built-in display's backlight first, then every external display that
   answers DDC/CI, the main one (ADR-0044, `MainDisplay.screenName`) before the others, through Omarchy's
   `omarchy-brightness-display-ddc <output> N%` under `timeout -k 2 12` (ADR-0045 OC-4; one command at a time for a display, the last
   value of a drag wins); none: hidden. With several, each slider stands under its display's name ("Built-in Display", the model, with
   the connector for two of one model), which is also in its accessible name. They do not follow the pointer (the brightness keys do,
   docs/specs/osd.md O10). Same level row, same slider (no other look, OC-0.7).
6. CC6 Sound: output volume slider + mute (a level above 0 gives a muted output its sound back; up to `Audio.maxVolume`, osd.md O6); expand → output device list (Pipewire sinks); input device list.
7. CC7 Now Playing: MPRIS title/artist/art, play/pause/next/prev on the active player.
8. CC8 Material: transparency slider (`material.transparency`, 0–1) and appearance (Light/Dark/Auto).
9. CC9 Keyboard: Tab/arrow navigation across tiles, Space toggles, Esc closes; every control has Accessible.name.
10. CC10 All values update live from the services (no polling except what the service APIs require).

## Acceptance criteria
| ID | Test | Level |
|---|---|---|
| CC5/6 | change slider via IPC → `wpctl get-volume @DEFAULT_AUDIO_SINK@` matches | L1 |
| CC8 | slider at 0 / 0.25 / 0.6 → 3 screenshots, A2 contrast script passes | L1 |
| CC9 | keyboard-only scenario reaches every control | L1 |
| CC1–3 | owner checks with real hardware | L2† |

## Degraded behavior
Missing service → tile hidden with a note in the spec, never a fake toggle.

## Known limitations
- Lot 6 (2026-12-02) was checked offscreen only (`tests/unit/tst_quicksettings.qml`, `tst_cclabels.qml`, `tst_ccmodel.qml`,
  `tests/shell/quick_feed`, a dev render under Xvfb in light and dark, English and French): NOT on a compositor. Not verified: that
  Quickshell's blur region follows the panel's own `x` frame by frame while it slides in (the region names the panel item), the
  slide's frames and P3, the pointer on the tiles and their tooltips, `just shot`. The French strings of `QuickSettings`,
  `ToggleTile`, `PlateausToggle` and the changed ones wait for the catalog update (`just i18n-update`): the component was renamed,
  so its strings changed context.
- Wi-Fi Enterprise (802.1X) and hidden networks are set up in Settings › Wi-Fi (docs/specs/settings.md). The captive portal's
  state and notification were run without a portal (the dev guard, `tests/shell/network_details`): NOT VERIFIED on a real one.
- An external display has a slider only when it answers DDC/CI (DDC/CI on in its menu, the `i2c-dev` module, access to
  `/dev/i2c-*`; CC5). The slider shows the level the shell last knew: a change made with the display's buttons or in Settings shows after
  the next brightness key. The `controlcenter brightness` and `brightnessLevel` IPC hooks still speak of the backlight only (dev
  session test hooks, where no display is asked over DDC/CI).
- No file sharing between devices, no display mirroring.
