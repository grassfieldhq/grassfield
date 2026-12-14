# Grassfield 1.0 release-quality audit: 02, visual quality and design consistency (Audit A)

Stage 2 of the release-quality audit. It measures the product against the cahier des charges (§ 4 to 8), ADR-0068 and
`docs/design-system.md`, and records what it finds in `07-FINDINGS-REGISTER.md` (GF-RQ-001 to GF-RQ-007) and the checks it ran
in `09-TEST-RESULTS.md`. It proposes no new identity and no feature. No product file changed.

- **Tree.** Branch `docs/release-quality-visual` on `docs/release-quality` (`bdf7a48c1`), over `main` `79600358b` (1.0.0-rc14).
  Date 2026-12-13.
- **Evidence.** `.claude/integrator/evidence/release-quality/visual/` in the main checkout (not committed). Paths below are
  relative to it. A curated copy of the offscreen evidence is committed under `docs/release-quality/shots/` (10 PNG, 600 KB;
  the four full gallery sheets are reduced to 256 colours, so sample colours from the evidence folder, not from them):
  `gallery-1x-{light,dark,light-ic,dark-ts13}.png`, `gallery-1.25x-controls-zoom.png`, `gallery-1.75x-controls-zoom.png`,
  `polkit-sheet-light-dark-error.png`, `secret-sheet-wifi-long-ssid.png`, `whatsnew-light-dark.png`, `offscreen-icon-probe.png`.
- **Status words.** **Verified** (seen or measured in this stage), **NOT VERIFIED** (could not be seen; the reason is given),
  **BLOCKED** (in scope, could not run), **NOT MEASURED** (no tool or no run produced a number), **prior claim** (from an
  earlier document, not re-checked).

---

## 1. Method and what blocked it

### 1.1 Planned

1. Offline checks: `just check-contrast`, `just check-literals`, `ui_names.py`, `icon_strokes.py`, `just check-i18n`, the
   component lints, and the headless design tests (`tst_pixelgrid` at the five scales, `tst_glassclasses`, `tst_mist*`,
   `tst_textsizelayout`, the motion tests).
2. The nested session: `tests/visual/matrix.sh` over the 20 scenarios, light and dark, English and French, at 1, 1.25, 1.5,
   1.75 and 2 on the 1920 × 1080 `GF-REF` output; 1366 × 768 and 2560 × 1600 by reconfiguring the headless output; the
   surfaces without a scenario through the repository's IPC and `vs_spawn` (`offscreen/harness/extras.sh`); Increase Contrast
   and Text Size 1.3 through the nested settings file; the greeter (`tests/shell/greeter_nested.sh --shots`), the lock
   (`scenarios/lock.sh`) and safe mode (`tests/security/safe_mode_nested.sh`); the open on-screen checks of the 2026-12-12 audit
   (C1, C2, O4).
3. Motion: `tests/visual/reduce-motion-compositor.sh`, the plugin's own timing lines, the presentation-time tools.

### 1.2 What ran

- Step 1 ran in full (§ 6).
- Everything the nested session needs was built in this worktree (plugin 1459 s, menu bridge, stack and clipboard helpers,
  Settings, Files, Viewer, Store, Activity, Memos, Capture, the portal; `logs/build-summary.txt`).
- Because step 2 could not run (§ 1.3), this stage added an **offscreen route** that does not depend on the owner's display:
  scratch harnesses (not committed to the product; kept in `offscreen/harness/`) that render the real Grassfield.Ui
  components, the real polkit sheet (`AuthDialog` + `AuthDialogModel`), the real secret sheet (`SecretSheet` +
  `SecretSheetModel`) and the real What's New alert over the Grassfield artwork with `qmltestrunner -platform offscreen`, saved
  as PNG: the component gallery at `QT_SCALE_FACTOR` 1, 1.25, 1.5, 1.75 and 2 in light, dark, Increase Contrast, Reduce
  Transparency and Text Size 1.3; the polkit sheet at 1 and 1.25; the secret sheets and What's New at 1.
  Every capture was looked at; the findings cite them.

### 1.3 Blocked: the owner's display was off

- **Rule.** The nested compositor gets frames only while the owner's panel is on; a nested capture taken while it is off is
  invalid.
- **Observed.** `hyprctl monitors -j` (read-only) gave `eDP-1 dpmsStatus false` at every check from 12:52 to 14:13
  (`logs/display-poll.log`: a check every 5 minutes for 60 minutes, then about 15 more minutes of checks while the offscreen work ran).
- **Update 2026-12-14.** The panel was on from 01:48 to 03:42 on 2026-12-14; the on-screen pass ran then and is recorded in
  § 9. The rest of this document is the 2026-12-13 state and is left as written.
- **Consequence.** No nested capture was taken. Every on-screen row of this document is BLOCKED; nothing here claims an
  on-screen result.
- **Also seen.** Another audit agent's nested session (worktree `agent-a6042427f2a4b4896`) was running from 12:51 to about 13:00
  and again from 14:06; the inventory's rule is one nested session at a time, so the batch would have had to wait for it too.

### 1.4 What the offscreen route can and cannot show

- **Can.** Layout, spacing, alignment, typography (families, sizes, weights, wraps, elision), the colour roles and their
  contrast, the focus ring, Increase Contrast outlines, the device-pixel grid at fractional scales, the shapes and radii.
- **Cannot.** Anything drawn by a `ShaderEffect`: the symbols of `Icon` (search glyph, toolbar group glyphs, check marks, menu
  icons, the alerts' symbol frame), the Mist grain, shader shadows. `qmltestrunner -platform offscreen` runs Qt Quick's
  software adaptation (`GraphicsInfo.api` = Software; `offscreen/probe/iconprobe.png`), which skips shader effects silently.
  That limit is also a finding about the test layer (GF-RQ-006). No blur (no compositor). An empty symbol frame or a check
  box without its mark in these captures is this limit, not a product defect.

---

## 2. Scaling and resolution matrix

### 2.1 On screen (nested session)

On 2026-12-13 all cells were **BLOCKED** (display off, § 1.3). The on-screen pass of 2026-12-14 (§ 9) filled the first three
scales of the first row; the cells it could not reach before the panel went off again stay BLOCKED.

| Output | Scale 1 | 1.25 | 1.5 | 1.75 | 2 | Appearances × languages |
|---|---|---|---|---|---|---|
| 1920 × 1080 (`GF-REF`) | done 2026-12-14 (§ 9) | done 2026-12-14 | done 2026-12-14 | BLOCKED | BLOCKED | light, dark × en, fr |
| 1366 × 768 | BLOCKED | BLOCKED | n/a | n/a | n/a | light, dark × en, fr |
| 2560 × 1600 | n/a | n/a | n/a | n/a | BLOCKED | light, dark × en, fr |

- **Emulating the resolutions.** `config/hypr/dev.lua:59-61` fixes `GF-REF` at `1920x1080@60` and accepts only the five scales.
  The installed `hyprctl` has `eval <lua>` (Hyprland 0.57.2), so `scripts/nestctl eval 'hl.monitor({output = "GF-REF",
  mode = "1366x768@60", scale = 1})'` is the candidate route for 1366 × 768 and 2560 × 1600 without touching tracked files.
  **NOT VERIFIED** (no session). The cahier's large reference is 2560 × 1600 at 2 (R-8.5), not 2560 × 1440.
- **The scenarios' pointer coordinates** are written for 1920 × 1080 at scale 1 (`tests/visual/scenarios/audit-interact.sh:3-4`,
  `notificationcenter.sh`). At 1.25 and above the logical output is smaller (1536 × 864 at 1.25), so the
  pointer-driven scenarios may click elsewhere; each capture of such a scenario must be checked before it is trusted.
  NOT VERIFIED.

### 2.2 Offscreen (component level)

`offscreen/gallery/<scale>/<combo>.png`: the shared components over the artwork; combos `light`, `dark`, `light-ic`, `dark-ic`,
`light-rt`, `light-ts13`, `dark-ts13`.

| Scale | Rendered | Device grid (zoomed crops) | Notes |
|---|---|---|---|
| 1 | 7/7 | crisp | baseline for the sampling in GF-RQ-002 and GF-RQ-004 |
| 1.25 | 7/7 | crisp: capsule symbols, button plates, the 3 px focus ring with its 2 px gap (4 and 3 device px) on whole rows (`offscreen/probe/crop-125-light.png`) | the owner's scale |
| 1.5 | 7/7 | crisp | |
| 1.75 | 7/7 | crisp (`offscreen/probe/crop-175-dark.png`) | never audited before (UI audit 2026-12-12 § 9.2) |
| 2 | 7/7 | crisp | |

`tst_pixelgrid` passes at all five scales (§ 6), including 1.5 and 1.75, which `scripts/dev/test.sh:155` does not run (it runs 1.25 and 2 besides the default 1).

---

## 3. Component by component

Each block gives the on-screen status, what was evaluated another way and the findings. "Gaps (prior claim)" are the open
rows of `docs/design-system.md` § 16.3 that this stage could not re-check.

### 3.1 Login screen (greeter) and lock (R12, observation only)

- **On screen.** BLOCKED (`tests/shell/greeter_nested.sh --shots`, `scenarios/lock.sh`).
- **Static.** The lock and login faces share `LockMist`, `LockClock`, `AccountPicture`, `PasswordField`, `LockMessage`,
  `ShakeCue` (§ 12.16); `type_roles.py` confirms Fraunces only in the clock and the faces; `rings.py` exempts the security
  process and the login screens (R12) from the shared ring rule.
- **Gaps (prior claim).** The lock surface is black until its screen is known; the login screen always shows the evening
  artwork; the Mist keeps the day tint (ADR-0075 R12 follow-ups, § 16.3).
- **Findings.** None new.

### 3.2 Menu bar and app menus

- **On screen.** BLOCKED (`menubar`, `appmenu`, `systemmenu`, `audit-menus`, `ongoing-capsule`).
- **Offscreen.** `PopupMenu` in every gallery capture: radius 12, rows 24 (taller at Text Size 1.3), highlight radius 7,
  shortcuts right-aligned, disabled row dimmed, separators inset, middle elision of a long row. Text Size 1.3 grows the rows
  and keeps the shortcuts aligned (`offscreen/gallery/1/dark-ts13.png`).
- **Colour.** The dark highlight is `accent` `#52AE71` with dark text, unlike every other accent fill (GF-RQ-002).
- **Findings.** GF-RQ-002.

### 3.3 Dock (horizon line, Mist shelf, Open Air)

- **On screen.** BLOCKED (`dock` scenario; `extras.sh` group `dock`: the three forms with an open app, hover veil, tooltip,
  menu, left position).
- **Static.** No magnification anywhere (`ui_names.py`, § 15 retirements); the indicator lengths, the launch pulse and its
  still form, attention pulses gated by Reduce Motion (`shell/dock/Dock.qml:1944,1981,2575,2597,2605`).
- **Gaps (prior claim).** A layer's pixel ratio at 1.25 on Hyprland; icon sizes not a multiple of 4 are fractional at 1.25;
  the stack's hand-drawn tail.

### 3.4 Quick Settings, notifications, Le Fil, Calm

- **On screen.** BLOCKED (`controlcenter*`, `notificationcenter`; `extras.sh` groups `feed`: empty Feed, banners, Calm on).
- **Offscreen.** The notification Mist class over the artwork (`offscreen/gallery/*/light.png`, right column).
- **Static.** Banners slide or stand still by Reduce Motion (`shell/notifications/BannerStack.qml:208,245`); panels by
  `PanelMotion` (`shell/platform/PanelMotion.qml:35,89`).

### 3.5 Search, Apps, Overview, Plateaus

- **On screen.** BLOCKED (`search`, `apps`, `overview`, `overview-desktops`, `plateaus`; `extras.sh` groups `search` (no result,
  Settings result), `overview` (two windows, Apps, Apps edit mode)).
- **Static.** Plateaus' tiers slide in `motion.slow` and only fade under Reduce Motion (`shell/plateaus/Plateaus.qml:375-392`);
  the Overview's tracks drop to 0 ms under Reduce Motion (`compositor/src/Overview.cpp:335`).
- **Gaps (prior claim).** UI audit 2026-12-09 § 5.6 and 5.7.

### 3.6 Files, Viewer, Store, Activity, Memos, Capture

- **On screen.** BLOCKED (`files`, `audit-interact`; `extras.sh` groups `apps` and `files` (an empty folder)). All binaries were
  built.
- **Offscreen.** The app window anatomy from Grassfield.Ui: `SidebarPanel`, `UnifiedToolbar` (52 px, title 15/600),
  `ToolbarGroup`, the toolbar `SearchField`, the titlebar style (`offscreen/gallery/*/*.png`, bottom). `SidebarRow`: the selected
  row in the selection fill, hover plate, keyboard ring outside the plate, right elision.
  `StateMessage` with the empty-folder scene in light, dark and Increase Contrast.
- **Findings.** GF-RQ-007 (a stale gap in § 16.3).

### 3.7 Settings

- **On screen.** BLOCKED (`settings`, `audit-interact`; `extras.sh` group `settings` opens each of the 43 panes by
  `--section=<id>` (`apps/settings/src/main.cpp:45-58`, ids from `apps/settings/qml/Main.qml:45-92`)).
- **Offscreen.** The shared controls Settings is built from: `Button`, `Toggle`, `Switch`, `CheckBox`, `RadioButton`,
  `SegmentedControl`, `TextField`, `SearchField`, `ComboBox`, `Slider` (its track is the horizon line), `SectionHeader`.
  Increase Contrast outlines every control; Text Size 1.3 grows the text in fixed 24 px controls without clipping
  (`offscreen/probe/ts13-buttons.png`).
- **Findings.** GF-RQ-004 (the off switch in light), GF-RQ-002 (dark fills).

### 3.8 System, polkit and secret sheets (R12, observation only)

- **On screen.** BLOCKED (nested). Safe mode: BLOCKED (`tests/security/safe_mode_nested.sh` with `SAFE_MODE_SHOT`).
- **Offscreen.** The real sheets with mock requests:
  - polkit (`offscreen/security/polkit-light.png`, `polkit-dark.png`, `polkit-dark-error.png`, and `-1.25` variants): `AlertFrame`
    260 wide, radius 26, "Authentication required" in Inter 13/600, the plain sentence, the user, the password field with its
    keyboard ring, Details closed, Cancel and Allow capsules of one width; the refusal reads "Incorrect password. Try again."
    as § 12.10 requires.
  - secret (`vault-light.png`, `vault-dark.png`, `wifi-dark.png`): the caller's text framed and marked as not verified; Show
    password; Join disabled until something is typed.
- **Findings.** GF-RQ-003 (a long Wi-Fi name cuts the kind of password from the title).

### 3.9 Portal panels, Software Update, empty, error and loading states, tooltips, context menus, widgets

- **On screen.** BLOCKED. `extras.sh` covers the Settings Updates pane (`--section=software-update`), the empty Feed, empty
  search, empty folder, the Dock menu, widgets (`widgets addDesktop`), the OSD, the Switcher and the capture toolbar.
  The portal panels were not scripted (they need the portal on the nested bus, `00-INVENTORY.md` § 7.4: NOT VERIFIED).
- **Offscreen.** `StateMessage` (empty state with scene, detail and action), `Spinner`, `HorizonProgress`, `HorizonPager`,
  `Popover` with its tail.

### 3.10 What's New

- **Offscreen.** `offscreen/whatsnew/whatsnew-light.png`, `whatsnew-dark.png`: the one alert form, Inter bold title, version,
  three items after short horizon lines, Continue full width.
- **Findings.** GF-RQ-005 (Fraunces in the cahier, Inter in the design system and the code).

---

## 4. Cross-cutting evaluation (offscreen and static)

| Axis | Result | Evidence |
|---|---|---|
| Visual hierarchy | Title 13/600 then body 13 then callout or caption 11-12 in alerts and sheets; sheet and alert anatomy identical across polkit, secret, What's New and the shared `AlertFrame` | `offscreen/security/*`, `offscreen/whatsnew/*`, gallery |
| Spacing and alignment | Every spacing a primitive or a reference (`token_primitives.py`: 410 references, 2 allowlisted copies); alert content left-aligned at one inset | `logs/just_check-literals.log` |
| Typography | Fraunces in 16 files, only its 3 components and display surfaces (`type_roles.py`); every wrapping text on its line height (`line_heights.py`, 170 sites); 0 unfinished French strings; typographic apostrophes | logs; GF-RQ-005 |
| Colour | D1a 278 tokens, 0 under floor, identity 20.5 to 23.7; A2 63 token tests pass; two dark accent fills | `logs/just_check-contrast.log`; GF-RQ-002 |
| Materials | 58 class checks (`tst_glassclasses`), `tst_mist`, `tst_mistphase` pass; blur and grain on screen NOT VERIFIED | logs; § 1.4 |
| Icons | 143 symbols + 34 bold twins on the grid (`icon_strokes.py`); drawing on screen NOT VERIFIED (offscreen cannot draw them) | `logs/python3_-I_tests_ci_icon_strokes.py.log`; GF-RQ-006 |
| Interaction states | Rest, hover, pressed-plate, focus ring (keyboard), disabled, selected, inactive selection rendered for the shared controls; hover fades and drag feedback on screen NOT VERIFIED | gallery |
| Contrast of controls | The off switch in light at 1.26:1 and 1.3:1 | GF-RQ-004 |

---

## 5. Motion

Durations are the tokens of `docs/design-system.md` § 8. "Measured" needs frames from the nested session, which was BLOCKED: no
duration below is measured in this stage.

| Gesture | Specified | Reduce Motion form (code) | Automated check run here | Measured |
|---|---|---|---|---|
| Sprout, window from the Dock | 350 ms, `curveSprout`, from 85 %, overshoot 3 %; grows from its centre until the plugin glue exists (prior claim, § 16.3) | a fade of at most 100 ms (Hyprland animation table, `tests/visual/reduce-motion-compositor.sh`) | `tst_sprout` 15/15 | NOT MEASURED (nested BLOCKED) |
| Sprout from every source (menus, popovers, Dock menus) | the sprout's 350 ms, ink `motion.fast` | `SproutScale.form` (`ui/Grassfield/Ui/SproutScale.qml:20`): a fade, no scale | `tst_sprout`, `tst_popupkinds` 16/16 | NOT MEASURED |
| Fold (minimize) and restore | 220 + 330 ms; restore 450 ms on the enter curve | `mz::Effect::Fade`, `kFadeDurationMs` = `motion.reducedMax` (`compositor/src/core/Minimize.hpp:139-140`, `Minimize.cpp:100`) | none offline here (gtest `FoldTest` not run in this stage) | NOT MEASURED; the plugin logs a timing line per animation (`Minimize.cpp:106`), readable only in a session |
| Dock: launch line, count, attention | pulse 1.2 s; line settles in `motion.normal`; 3 pulses of 1.5 s | static pale line; lengths at once; ink within `reducedMax`; static plate (`Dock.qml:1981,2575-2609`) | `tst_motionroles` 15/15 | NOT MEASURED |
| Overview | about 300 ms, 70 ms stagger | tracks of 0 ms, a fade (`compositor/src/Overview.cpp:335`) | `tst_overviewmotion` 9/9 | NOT MEASURED; P3 last nested run failed close at 41.9-82.1 % (prior claim, inventory § 4.2) |
| Plateaus | tiers slide in `motion.slow` | no slide, fade within 100 ms (`shell/plateaus/Plateaus.qml:375-392`; `Stages.cpp:856`) | none specific | NOT MEASURED |
| Menus | in: sprout; out: 120 ms | fade within 100 ms | `tst_popupkinds` | NOT MEASURED |
| Panels, Le Fil, Quick Settings | 650 ms in on `curvePanel`, 220 ms out | fade within 100 ms (`PanelMotion.qml:35,89`) | `tst_panelmotion` 13/13 | NOT MEASURED |
| Notification banners | 650 ms in, 220 ms out | still, fade (`BannerStack.qml:208,245`) | `tst_reducemotion` 6/6 (controls); the shell wiring by `tests/shell/reduce_motion_wiring.sh` (not run here) | NOT MEASURED |
| Sheets and alerts | alert from 96 % in 220 ms; sheet drops from the toolbar | alert from 1 (`AlertFrame.qml:96`); sheet travel 0 (`Sheet.qml:73,464,542`) | `tst_reducemotion` | NOT MEASURED |
| Every QML animation | durations from the scale, one of five curves, retargetable | `Appearance.duration()` caps at `reducedMax` (`ui/Grassfield/Ui/Appearance.qml:451-453`); the three raw `motion.*` durations found are on behaviours disabled under Reduce Motion (`Dock.qml:2599,2607`, `Plateaus.qml:384`) | `motion_curves.py` (145 animations), `retarget.py` | n/a |

Static result: every gesture of § 8 has a Reduce Motion form in the code, within `reducedMax`. Whether they look right, and how
long they take on screen, is BLOCKED.

---

## 6. Tests run in this stage

Every command was run on this tree in this stage; logs in `logs/`. The detailed record is in `09-TEST-RESULTS.md`.

| Check | Exit | Result |
|---|---|---|
| `just check-contrast` | 0 | 63 A2 token tests OK; provenance 3 OK; D1a 278 tokens, 0 under floor |
| `just check-literals` | 0 | literals, motion curves (145), retarget, token primitives (410), rings, drop rings, pixel grid, components, buttons, line heights (170), type roles (559 files) |
| `python3 -I tests/ci/ui_names.py` | 0 | 1056 files, no banned name |
| `python3 -I tests/ci/icon_strokes.py` | 0 | all sets on the grid |
| `just check-i18n` | 0 | 5006 messages, 0 unfinished, 0 bare literals |
| `tests/ci/{components,buttons,rings,drop_rings,pixel_grid,typographic_apostrophes}.py` | 0 each | ok |
| `tst_pixelgrid` at 1, 1.25, 1.5, 1.75, 2 | 0 each | 9/9 each |
| `tst_glassclasses`, `tst_mist`, `tst_mistphase`, `tst_textsizelayout` | 0 | 58, 9, 11, 4 |
| `tst_motionroles`, `tst_reducemotion`, `tst_panelmotion`, `tst_overviewmotion`, `tst_sprout`, `tst_popupkinds`, `tst_horizonprogress`, `tst_selectionring`, `tst_symboltextsize` | 0 | 15, 6, 13, 9, 15, 16, 13, 8, 7 |
| Offscreen gallery (scratch), 5 scales | 0 each | 35 captures |
| Offscreen polkit, secret, What's New, icon probe (scratch) | 0 | 13 captures |
| `tests/visual/matrix.sh`, `run.sh`, `extras.sh`, `greeter_nested.sh`, `lock.sh`, `safe_mode_nested.sh`, `reduce-motion-compositor.sh`, `just contrast`, the C1/C2 probes | not run | BLOCKED (display off) |

---

## 7. Findings of this stage

See `07-FINDINGS-REGISTER.md`. By severity: P0 0, P1 0, P2 1, P3 5, P4 1.

- **GF-RQ-001** (P2): no approved baseline and no on-screen pass at 1.5 and 1.75.
- **GF-RQ-002** (P3): two accent fills in the dark appearance.
- **GF-RQ-003** (P3, R12): the Wi-Fi sheet's title loses the kind of password.
- **GF-RQ-004** (P3): the off switch in light is 1.26:1 against the window.
- **GF-RQ-005** (P3): What's New, Fraunces in the cahier, Inter in the design system and the code.
- **GF-RQ-006** (P3): offscreen tests never draw symbols, check marks or grain.
- **GF-RQ-007** (P4): a fixed gap still listed in § 16.3.

What the absence of on-screen evidence means: these seven are what the code, the tokens and the offscreen renders show. The
risks the inventory ranks highest for this stage (blur rule C1, the layer pixel ratio C2, corners O4, the Dock on device
pixels, the Mist's grain and blur, the plugin titlebar and shadows, every motion) are still unverified.

---

## 8. To finish this stage when the display is on

Run as bare commands in this worktree, one nested session at a time, after `hyprctl monitors -j` shows `eDP-1` with
`dpmsStatus: true`. Captures go to `.dev/visual/matrix/` and are copied to the evidence folder.

```sh
# 1. The scenario matrix, one scale at a time (each about 20 scenarios x 2 languages x 2 appearances)
for s in 1 1.25 1.5 1.75 2; do tests/visual/matrix.sh --scales $s --appearances "light dark" --transparency normal; done
tests/visual/matrix.sh --scales "1 1.25" --appearances dark --transparency reduced
# 2. The surfaces without a scenario (nested session left up by VS_REUSE), light and dark, en and fr at 1.25
bash .claude/integrator/evidence/release-quality/visual/offscreen/harness/extras.sh <outdir> dark en
# 3. 1366 x 768 and 2560 x 1600 at 2 on GF-REF (route not verified)
scripts/nestctl eval 'hl.monitor({output = "GF-REF", mode = "1366x768@60", scale = 1})'
# 4. Login, lock, safe mode (R12: observation only)
tests/shell/greeter_nested.sh --shots <dir>; SAFE_MODE_SHOT=sm tests/security/safe_mode_nested.sh
# 5. Motion and the open on-screen checks of the 2026-12-12 audit (§ 8.1 there)
tests/visual/reduce-motion-compositor.sh; just contrast
```

Then look at every capture against § 3 and § 4 above, and append the results and any new finding after GF-RQ-007.

---

## 9. On-screen results (2026-12-14)

### 9.1 Conditions

- **When.** 2026-12-14, 01:48 to 03:42. `eDP-1` reported `dpmsStatus: true` from 01:48:28 to 03:41:48 and `false` from 03:42:08
  (`onscreen/display-poll.log`: read-only `hyprctl -j monitors` every 20 s). It was still off at 03:52:49, ten minutes later,
  and the remaining batches were stopped (rule of § 1.3).
- **Tree.** `docs/release-quality-onscreen` on `docs/release-quality-audit` (`aada6b165`): rc14's code (`79600358b`) and the
  audit's documents. Every app and the menu bridge were built in this worktree (`apps/*/build-direct.sh`, exit 0 each). The
  plugin is the stage-2 build (2026-12-13 13:24, Hyprland headers 0.57.2) copied in, after `diff -rq` showed its
  `compositor/` sources identical to this tree's.
- **One nested session at a time**, started and stopped by the scripts; never the owner's session. The drivers are scratch
  copies kept with the evidence (`onscreen/harness/onscreen-{matrix,extras,small,rest}.sh`): `matrix.sh`'s loop, but keeping
  the shots of a combination whose `run.sh` fails and checking the panel before each combination.
- **Evidence.** `.claude/integrator/evidence/release-quality/visual/onscreen/` (`matrix/<scale>-<appearance>-normal/`,
  `extras/1.25-light-en/`); committed samples in `docs/release-quality/shots/onscreen-*.png`.
- **Artwork.** All captures show the night artwork (the run was at night): the day phase follows the real clock, not the frozen
  one (GF-RQ-303). Light-appearance surfaces are therefore seen over a dark wallpaper.

### 9.2 What ran

| Batch | Captures | Result |
|---|---|---|
| Matrix, scale 1, light and dark, en and fr | 112 | `run.sh` exit 0 both; all looked at |
| Matrix, scale 1.25, light and dark, en and fr | 108 | exit 1 both (`ongoing-capsule`, GF-RQ-302); all looked at |
| Matrix, scale 1.5, light and dark, en and fr | 108 | exit 1 both (same); all looked at |
| `extras.sh` (copy), 1.25, light, en | 30 valid + 53 invalid | the 30 taken before 03:41:48 looked at; the 53 taken with the panel off moved to `invalid-display-off/` and not used |
| Matrix at 1.75 and 2; Reduce Transparency; extras light fr, dark en and fr; 1366 × 768; greeter, safe mode, Reduce Motion in the compositor, `just contrast`, probes | 0 | BLOCKED (panel off from 03:42) or not reached |

### 9.3 By component

- **Menu bar and menus** (1, 1.25, 1.5; light, dark; en, fr): bar, system menu, app menus, Quick Settings menu, In Progress
  capsule (at 1) drawn as specified; French labels fit ("Fermer la session de grassfield…", "Suspendre l'activité"). The
  capsule's check fails above 1 (GF-RQ-302), so there is no capsule capture at 1.25 or 1.5.
- **Dock** (extras, 1.25 light): the horizon line under the icons with the running app's brighter dash, the Mist shelf with its
  dark dash, Open Air, the left position with a vertical line. The hover veil, tooltip and Dock menu were not drawn by the
  harness's IPC at capture time (not a product finding).
- **Quick Settings, Le Fil, Calm, banners**: panels in light and dark Mist, French fits ("Désactivé", "Activé", "Clair",
  "Sombre"); Le Fil's empty state with its scene; Calm on keeps the list. The off Calm switch in light reads 1.25:1 against
  the head's plate (GF-RQ-004, now on screen for a Mist surface).
- **Search, Apps, Overview, Plateaus, Switcher, Emoji, capture toolbar**: as specified, except the Overview: no window keeps its
  title bar background (GF-RQ-300, P1, both appearances, every scale run). A banner stays over the Overview
  (`extras/1.25-light-en/x-overview-2w.en.png`): noted, no rule found against it.
- **Files, Store, Activity, Memos, Viewer**: Files' empty folder and sandbox views, Store's loading state, Activity's process
  table, Viewer's single image; Memos' first memo cuts its welcome text (GF-RQ-305).
- **Settings** (Appearance, Bluetooth, Displays panes through the scenarios): layout holds at 1, 1.25 and 1.5 in English and
  French; at 1.25 the selected segment's label is off the device grid (GF-RQ-301); dark controls use the selection fill
  `#2F804B` with white (GF-RQ-002, one side confirmed). The 43-pane sweep, Increase Contrast and Text Size 1.3 were taken with
  the panel off: invalid.
- **Lock** (inside the matrix): Fraunces clock, account, field and dev line in light and dark, English and French, at 1, 1.25
  and 1.5.
- **Logo**: these captures carry rc14's mark; the Horizon mark of PR #98 was captured separately on its own branch and is
  reported with that pull request, not here.

### 9.4 Findings of the on-screen pass

GF-RQ-300 (P1), GF-RQ-301 (P3), GF-RQ-302 (P2), GF-RQ-303 (P3), GF-RQ-304 (P3; found while checking a token, not on screen),
GF-RQ-305 (P2). Stage-2 findings: GF-RQ-002 partly confirmed, GF-RQ-003 not tested on screen, GF-RQ-004 confirmed on a Mist
surface. Details in `07-FINDINGS-REGISTER.md`.

### 9.5 Still to run when the panel is on

Bare commands from a worktree of this branch, one nested session at a time, after `hyprctl -j monitors` shows `eDP-1` on:

```sh
tests/visual/matrix.sh --scales "1.75 2" --appearances "light dark" --transparency normal
tests/visual/matrix.sh --scales "1 1.25" --appearances dark --transparency reduced
# extras (copy of offscreen/harness/extras.sh with this worktree's path), groups settings, files, contrast, textsize, highlight
# in light and dark, en and fr, at 1.25; then the 1366 x 768 route (onscreen/harness/onscreen-small.sh, NOT VERIFIED)
tests/shell/greeter_nested.sh --shots DIR; tests/visual/reduce-motion-compositor.sh; just contrast
```
