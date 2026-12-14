# Grassfield 1.0 release-quality audit: 09, test results

One record per check run by an audit stage. Each stage appends its own section. A status is one of **passed**, **failed**,
**blocked** (could not run, with the reason) or **not tested** (in scope, not run, with the reason). An exit code is the
command's own. Logs and captures are under `.claude/integrator/evidence/release-quality/<stage>/` in the main checkout
(not committed); "evidence" below is relative to that folder.

---

## Stage 2: visual quality and design consistency (Audit A)

- **Tree.** `docs/release-quality-visual`, on `docs/release-quality` (`bdf7a48c1`) over `main` `79600358b` (1.0.0-rc14).
- **Machine.** The one described in `00-INVENTORY.md` § 7.1. Date 2026-12-13.
- **Evidence folder.** `.claude/integrator/evidence/release-quality/visual/` (`logs/`, `offscreen/`).

### 2.1 Offline design checks

| # | Check | Command | Exit | Status | Result | Log |
|---|---|---|---|---|---|---|
| V-01 | A2 token contrast, D1a provenance and scan | `just check-contrast` | 0 | passed | 63 + 3 tests OK; 278 chromatic tokens, 0 under floor; identity 20.5 to 23.7 | `logs/just_check-contrast.log` |
| V-02 | Literals and design lints | `just check-literals` | 0 | passed | qml_literals, motion_curves (145 animations), retarget, token_primitives (410 refs), rings, drop_rings, pixel_grid, components, buttons, line_heights (170), type_roles (559 files), each with its selftest | `logs/just_check-literals.log` |
| V-03 | Apple names | `python3 -I tests/ci/ui_names.py` | 0 | passed | 1056 files, none | `logs/python3_-I_tests_ci_ui_names.py.log` |
| V-04 | Symbol strokes | `python3 -I tests/ci/icon_strokes.py` | 0 | passed | 143 regular, 34 bold twins, theme devices, Viewer and Capture sets | `logs/python3_-I_tests_ci_icon_strokes.py.log` |
| V-05 | French and strings | `just check-i18n` | 0 | passed | 5006 messages, 0 unfinished, 0 bare literals, 0 typography | `logs/check-i18n.log` |
| V-06 | Component lints, alone | `python3 -I tests/ci/{components,buttons,rings,drop_rings,pixel_grid,typographic_apostrophes}.py` | 0 each | passed | ok each | `logs/<name>.log` |

### 2.2 Headless design tests (offscreen, `qmltestrunner -import ui`)

| # | Test | Scale | Exit | Status | Totals | Log |
|---|---|---|---|---|---|---|
| V-07 | `tst_pixelgrid` | 1 | 0 | passed | 9/9 | `logs/pixelgrid-1.log` |
| V-08 | `tst_pixelgrid` | 1.25 | 0 | passed | 9/9 | `logs/pixelgrid-1.25.log` |
| V-09 | `tst_pixelgrid` | 1.5 | 0 | passed | 9/9 (not in `scripts/dev/test.sh`) | `logs/pixelgrid-1.5.log` |
| V-10 | `tst_pixelgrid` | 1.75 | 0 | passed | 9/9 (not in `scripts/dev/test.sh`) | `logs/pixelgrid-1.75.log` |
| V-11 | `tst_pixelgrid` | 2 | 0 | passed | 9/9 | `logs/pixelgrid-2.log` |
| V-12 | `tst_glassclasses` | 1 | 0 | passed | 58/58 | `logs/tst_glassclasses.log` |
| V-13 | `tst_mist` | 1 | 0 | passed | 9/9 | `logs/tst_mist.log` |
| V-14 | `tst_mistphase` | 1 | 0 | passed | 11/11 | `logs/tst_mistphase.log` |
| V-15 | `tst_textsizelayout` | 1 | 0 | passed | 4/4 | `logs/tst_textsizelayout.log` |
| V-16 | `tst_motionroles` | 1 | 0 | passed | 15/15 | `logs/tst_motionroles.log` |
| V-17 | `tst_reducemotion` | 1 | 0 | passed | 6/6 | `logs/tst_reducemotion.log` |
| V-18 | `tst_panelmotion` | 1 | 0 | passed | 13/13 | `logs/tst_panelmotion.log` |
| V-19 | `tst_overviewmotion` | 1 | 0 | passed | 9/9 | `logs/tst_overviewmotion.log` |
| V-20 | `tst_sprout` | 1 | 0 | passed | 15/15 | `logs/tst_sprout.log` |
| V-21 | `tst_popupkinds` | 1 | 0 | passed | 16/16 | `logs/tst_popupkinds.log` |
| V-22 | `tst_horizonprogress` | 1 | 0 | passed | 13/13 | `logs/tst_horizonprogress.log` |
| V-23 | `tst_selectionring` | 1 | 0 | passed | 8/8 | `logs/tst_selectionring.log` |
| V-24 | `tst_symboltextsize` | 1 | 0 | passed | 7/7 | `logs/tst_symboltextsize.log` |

No QML warning in any of these logs (`tests/ci/qml_warnings.py` over each, exit 0).

### 2.3 Offscreen captures (scratch harnesses, evidence only)

The harnesses are in `offscreen/harness/` (not committed to the product). Each ran under `qmltestrunner -platform offscreen`,
which uses Qt Quick's software adaptation: shader-drawn symbols and the grain are not rendered (GF-RQ-006).

| # | Harness | Scales | Exit | Status | Output |
|---|---|---|---|---|---|
| V-25 | `tst_gallery.qml`: shared components over the artwork; light, dark, Increase Contrast (both), Reduce Transparency, Text Size 1.3 (both) | 1, 1.25, 1.5, 1.75, 2 | 0 each | passed (35 captures, all looked at) | `offscreen/gallery/<scale>/` |
| V-26 | `tst_authgrab.qml`: polkit sheet, light, dark, wrong password | 1, 1.25 | 0 | passed (6 captures) | `offscreen/security/polkit-*` |
| V-27 | `tst_secretgrab.qml`: Vault and Wi-Fi secret sheets | 1 | 0 | passed (3 captures); shows GF-RQ-003 | `offscreen/security/vault-*`, `wifi-dark.png` |
| V-28 | `tst_wngrab.qml`: What's New | 1 | 0 | passed (2 captures); shows GF-RQ-005 | `offscreen/whatsnew/` |
| V-29 | `tst_icon.qml`: `Image` against `Icon` | 1 | 0 | passed; `GraphicsInfo.api` = Software, `Icon` draws nothing (GF-RQ-006) | `offscreen/probe/iconprobe.png` |

### 2.4 Nested session (on screen)

Preconditions met: the plugin and every app built in this worktree (`logs/build-summary.txt`). The owner's panel `eDP-1` reported
`dpmsStatus: false` at every check from 12:52 to the end of the stage (`logs/display-poll.log`), so no nested capture was taken.

| # | Check | Command | Status (2026-12-13 → 2026-12-14) | Reason and result |
|---|---|---|---|---|
| V-30 | Scenario matrix, 1920 × 1080, scales 1, 1.25, 1.5, 1.75, 2, light and dark, en and fr | `tests/visual/matrix.sh --scales S --appearances "light dark" --transparency normal` (run through the scratch driver `onscreen-matrix.sh`, § 2.5) | 1: **passed** (2026-12-14); 1.25, 1.5: **failed** (2026-12-14); 1.75, 2: **blocked** | 1: `run.sh` exit 0 light and dark, 56 + 56 captures, all looked at. 1.25 and 1.5: exit 1 in each appearance, `ongoing-capsule` fails its geometry check (GF-RQ-302), 54 captures each, all looked at. Findings GF-RQ-300 to 303. 1.75 and 2 not reached before the panel went off at 03:42 |
| V-31 | Reduce Transparency column | `tests/visual/matrix.sh --scales "1 1.25" --appearances dark --transparency reduced` | **blocked** (2026-12-13, 2026-12-14) | queued after V-33; the panel went off at 03:42 and stayed off past 10 minutes |
| V-32 | Surfaces without a scenario (Dock forms, OSD, Switcher, capture toolbar, widgets, Feed, Calm, banners, Search empty, menus, Emoji, Overview, Apps, Store, Activity, Memos, Viewer, Capture, 43 Settings panes, empty folder, Increase Contrast, Text Size 1.3) | `offscreen/harness/extras.sh` (copy `onscreen-extras.sh`, 1.25, light, en) | **partly passed** up to the Viewer, **blocked** from the Capture app on (2026-12-14) | 30 captures valid (03:36:28 to 03:41:21): Dock forms and left position, Switcher, capture toolbar, Feed empty and Calm, banners, Search empty and Settings, system, app and Quick Settings menus, Emoji, Overview with two windows, Apps, Store (loading), Activity, Memos (GF-RQ-305), Viewer. Not shown by the harness although valid: OSD, widgets, Dock hover and Dock menu (the IPC calls returned and nothing was drawn at capture time). 53 captures from 03:41:54 on (Capture app, 43 Settings panes, empty folder, Increase Contrast, Text Size 1.3, menu hover) were taken with the panel off: moved to `invalid-display-off/`, not used. Light fr, dark en and fr not run |
| V-33 | 1366 × 768 and 2560 × 1600 at 2 | `scripts/nestctl eval 'hl.monitor(...)'` (scratch `onscreen-small.sh`) | **blocked** (2026-12-13, 2026-12-14) | display off from 03:42; the route is still not verified |
| V-34 | Login screen | `tests/shell/greeter_nested.sh --shots DIR` | **not tested** (2026-12-14) | not reached; queued after V-32 |
| V-35 | Lock screen | `tests/visual/scenarios/lock.sh` (inside V-30) | **passed** (2026-12-14) | the lock face at 1, 1.25 and 1.5, light and dark, en: Fraunces clock, account, field, dev line; at 1.25 and 1.5 the caret mask hides the "d" of the dev line (GF-RQ-302) |
| V-36 | Safe mode | `SAFE_MODE_SHOT=… tests/security/safe_mode_nested.sh` | **not tested** (2026-12-14) | not reached |
| V-37 | Reduce Motion in the compositor | `tests/visual/reduce-motion-compositor.sh` | **not tested** (2026-12-14) | not reached |
| V-38 | Live A2 on worst-case wallpapers | `just contrast` | **not tested** (2026-12-14) | not reached |
| V-39 | 2026-12-12 audit § 8.1: pixel ratio probes (C2), blur rule (C1), alert corner (O4) | `tests/visual/probes/pixel-ratio-*.qml`, `just shot` | **not tested** (2026-12-14) | not reached; the 1.25 captures of V-30 show one off-grid label (GF-RQ-301) and the icons, capsules and focus-free controls otherwise on whole device pixels |
| V-40 | Motion durations from frames | presentation-time tools, the plugin's timing lines | not tested | depends on V-30 (now available at 1, 1.25, 1.5); not run |
| V-41 | Portal panels (Open/Save, Print, Choose Application) | none scripted | not tested | the portal on the nested bus is not verified (`00-INVENTORY.md` § 7.4) |


### 2.5 On screen, 2026-12-14 (the commands of V-30 to V-39)

- **Tree.** `docs/release-quality-onscreen` on `docs/release-quality-audit` (`aada6b165`), rc14 code `79600358b`.
- **Panel.** `eDP-1` on from 01:48:28 to 03:41:48, off from 03:42:08 to at least 03:58 (`onscreen/display-poll.log`, read-only
  `hyprctl -j monitors` every 20 s). Captures after 03:41:48 are invalid and were set aside.
- **Evidence.** `.claude/integrator/evidence/release-quality/visual/onscreen/` (relative paths below).

| Command (bare, this worktree) | Start | Exit | Result |
|---|---|---|---|
| `apps/settings/build-direct.sh`, `bridges/menu-bridge/build-direct.sh`, `apps/{files,preview,store,activity,memos,screenshot,stack-helper,clipboard-helper}/build-direct.sh` | 01:25 | 0 each | binaries in `.dev/build/` |
| `tests/visual/onscreen-matrix.sh …/onscreen/matrix "1 1.25 1.5" "light dark" normal` (scratch driver around `run.sh --update --lang both`) | 01:48 | 0 (driver) | per combination below |
| ↳ `run.sh`, 1 light | 01:48 | 0 | 56 captures |
| ↳ `run.sh`, 1 dark | 02:06 | 0 | 56 captures |
| ↳ `run.sh`, 1.25 light | 02:24 | 1 | 54 captures; `ongoing-capsule` en, fr fail (GF-RQ-302) |
| ↳ `run.sh`, 1.25 dark | 02:43 | 1 | 54 captures; same |
| ↳ `run.sh`, 1.5 light | 03:00 | 1 | 54 captures; same |
| ↳ `run.sh`, 1.5 dark | 03:18 | 1 | 54 captures; same |
| `tests/visual/onscreen-rest.sh …/onscreen` → `onscreen-extras.sh` 1.25 light en | 03:36 | 0 | 83 captures, 30 valid (before 03:41:48), 53 invalid (`extras/1.25-light-en/invalid-display-off/`) |
| same driver, extras light fr, dark en, dark fr; 1366 × 768; Reduce Transparency | — | stopped | BLOCKED: panel off more than 10 minutes (03:42:08 to 03:52:49); the driver was stopped, no nested session left |

Every valid capture (328 matrix, 30 extras) was looked at, by contact sheet and, for each finding, at full size and zoomed.

---

## Stage 3: third-party toolkit integration (Audit B)

- **Tree.** `docs/release-quality-toolkit`, on `docs/release-quality-visual` (`f94d7e16c`) over `main` `79600358b` (1.0.0-rc14).
- **Machine.** As stage 2; installed Grassfield is **rc11** (`grassfield-desktop 1.0.0rc11-1`, BUILD-COMMIT `e0ba161`), so every
  installed-file reading below describes rc11, and every rc14 check runs from the tree. Date 2026-12-14.
- **Evidence folder.** `.claude/integrator/evidence/release-quality/toolkit/` (`logs/` sandboxed runs, `logs-bare/` runs outside the
  agent sandbox, `scripts/` the scratch scripts, `prior/` the rc13 Chromium captures GF-RQ-100 relies on).
- **Sandbox.** This stage's commands ran in the agent's sandbox unless marked "bare". Two integration tests need sockets and
  process information the sandbox refuses (`broadwayd`: "Operation not permitted"; x-d-p: `AccessDenied` on every call); they were
  run again bare, on their own private buses and displays, as their headers ask. Nothing touched the owner's session.

### 3.1 Offline and static checks

| # | Check | Command | Exit | Status | Result | Log |
|---|---|---|---|---|---|---|
| T-01 | GTK theme generator rules | `python3 -I tests/ci/gtk_themes.py` | 0 | passed | 37 PASS (36 themes, variants, imports, capsule, focus ring, libadwaita sheets, window symbols); the yellow and green thin-mark pins hold at 1.91:1 and 2.33:1 (GF-RQ-103) | `logs/gtk_themes.py.log` |
| T-02 | KDE colour schemes | `python3 -I tests/ci/kde_colors.py` | 0 | passed | 367 PASS | `logs/kde_colors.py.log` |
| T-03 | Generated token headers current | `python3 -I ui/tools/gen-tokens.py --check` | 0 | passed | "up to date" (`PaletteTokens.hpp`, `QtPaletteTokens.hpp`) | console |
| T-04 | Generate 36 GTK themes and 36 KDE schemes into scratch | `gen-gtk-themes.py DIR`, `gen-kde-colors.py DIR` | 0, 0 | passed | 36 + 36; 261 differences from the installed rc11 themes | console |
| T-05 | GTK 4.24.2 CSS parser on every generated GTK 4 file and libadwaita sheet | `scripts/cssparse.py 4 DIR` (no display) | 0 | passed | 153 files, 0 parse errors; negative control 3 errors, exit 1 | `logs/gtk4-css-parse.log` |
| T-06 | GTK 3.24.52 CSS parser on every generated GTK 3 file | `scripts/cssparse.py 3 DIR` | 0 | passed | 72 files, 0 parse errors; negative control 4 errors, exit 1 | `logs/gtk3-css-parse.log` |
| T-07 | Exported colours against `tokens.json` (portal accents, Qt palette, GTK 3/4 grounds, selection, menu highlight, libadwaita sheets, KDE schemes) | `scripts/crosscheck.py ROOT THEMES KDE` | 1 | passed (with reason) | 694 comparisons, 690 equal; the 4 others are the yellow and green KDE focus decorations in the text colour, the focus-ring rule (not a defect); the script's naive expectation exits 1 | `logs/crosscheck.log` |
| T-08 | Fonts under the tree's fontconfig | `FONTCONFIG_FILE=…/fonts.conf fc-match PATTERN` | 0 | passed | sans-serif, sans, `system\-ui`, Cantarell, Segoe UI → Inter; ≥ 20 px → Inter Display; grayscale, slight; monospace the user's; Fraunces not offered | console |
| T-09 | dconf under the session profile, read-only | `gsettings get org.gnome.desktop.interface KEY` | 0 | passed (rc11) | icon theme, button layout locked; `font-name 'Inter 10'` and `cursor-theme 'default'` are rc11's (the tree has 9.75 and the pointer lock, checked by T-15) | console |
| T-10 | Portal routing installed and linked | `diff`, `ls -l ~/.config/xdg-desktop-portal` | 0 | passed | installed routing = tree; the link is in place; Omarchy 4.6's own file routes FileChooser to Folio (GF-RQ-105) | console |
| T-11 | libadwaita 1.10 stylesheet: how the accent is built | `scripts/adwgrep.py REGEX` (library resources, no display) | 0 | passed | `--accent-color` derived from `--accent-bg-color` by oklab (GF-RQ-107) | console |
| T-12 | Decoration protocol in GTK 4 | `strings /usr/lib/libgtk-4.so.1` | 0 | passed | `org_kde_kwin_server_decoration` present (GF-RQ-102, GF-RQ-108) | console |
| T-13 | GTK 4's `portals` debug key, libadwaita's debug variables | `strings` on `libgtk-4.so.1`, `libadwaita-1.so.0` | 0 | passed | "Force use of portals"; `ADW_DEBUG_COLOR_SCHEME`, `ADW_DEBUG_HIGH_CONTRAST`, `ADW_DEBUG_ACCENT_COLOR` | console |

### 3.2 Repository tests of this area

| # | Test | Where | Exit | Status | Totals | Log |
|---|---|---|---|---|---|---|
| T-14 | `tests/shell/dconf_profile.sh` | sandbox | 0 | passed | 26 PASS | `logs/tests_shell_dconf_profile.sh.log` |
| T-15 | `tests/shell/fontconfig_session.sh` | sandbox | 0 | passed | 146 PASS | `logs/tests_shell_fontconfig_session.sh.log` |
| T-16 | `tests/shell/browser_session.sh` | sandbox | 0 | passed | 36 PASS | `logs/tests_shell_browser_session.sh.log` |
| T-17 | `tests/shell/qt_platform_theme.sh` | sandbox | 0 | passed | 45 PASS | `logs/tests_shell_qt_platform_theme.sh.log` |
| T-18 | `tests/shell/cursor_env.sh` | sandbox | 0 | passed | 13 PASS | `logs/tests_shell_cursor_env.sh.log` |
| T-19 | `tests/shell/icon_theme.sh` | sandbox | 0 | passed | 23 PASS | `logs/tests_shell_icon_theme.sh.log` |
| T-20 | `tests/shell/auto_appearance_tokens.sh` | sandbox | 0 | passed | 1 PASS | `logs/tests_shell_auto_appearance_tokens.sh.log` |
| T-21 | `tests/shell/terminal_theme.sh` | sandbox | 0 | passed | "terminal theme: PASS" (its own `ok` lines) | `logs/tests_shell_terminal_theme.sh.log` |
| T-22 | `tests/integration/xdg_settings_standin.sh` | sandbox | 0 | passed | 97 PASS | `logs/tests_integration_xdg_settings_standin.sh.log` |
| T-23 | `tests/integration/gtk_themes.sh` | sandbox | 0 | blocked | SKIP: no Xvfb on this machine (the rendering of the 36 themes under GTK 3 and GTK 4) | `logs/tests_integration_gtk_themes.sh.log` |
| T-24 | `tests/integration/portal_settings.sh` | sandbox | 1 | blocked | 38 PASS (static), 18 FAIL, all `org.freedesktop.DBus.Error.AccessDenied` from x-d-p inside the agent sandbox; superseded by T-25 | `logs/tests_integration_portal_settings.sh.log` |
| T-25 | `tests/integration/portal_settings.sh` | bare | 0 | passed | 56 PASS, 1 SKIP: scenario 7 (a GTK 3, GTK 4 and libadwaita app following the portal live) needs weston, not installed | `logs-bare/tests_integration_portal_settings.sh.log` |
| T-26 | `tests/integration/qt_platform_theme.sh` | sandbox | 0 | blocked | 1 PASS, then SKIP: "broadwayd cannot start here … Operation not permitted"; superseded by T-27 | `logs/tests_integration_qt_platform_theme.sh.log` |
| T-27 | `tests/integration/qt_platform_theme.sh` | bare | 0 | passed | 25 PASS (A1 to A4: the plugin, gtk3 font with the Grassfield palette live, other keys declined; B: QFileDialog reaches the Grassfield backend through the real frontend; D), 2 SKIP: section K (KDE schemes under KColorScheme) needs Xvfb, section C (the Wayland integration) needs the nested session | `logs-bare/tests_integration_qt_platform_theme.sh.log` |

### 3.3 On screen (nested session and real session)

Not run: the owner's panel was off, and the nested session gets no frames then. The scripts are in `03-TOOLKIT-INTEGRATION.md` § 8.

| # | Check | Command | Status | Reason |
|---|---|---|---|---|
| T-28 | Decoration tests: `decorations`, `third_party_chrome`, `frameless_chrome`, `gtk_lights`, `chromium_frame` | `tests/compositor/<name>.sh` (bare, nested) | not tested | display off |
| T-29 | GTK 3, GTK 4, libadwaita, Qt, KDE, Electron, egui apps at 1 and 1.25, light and dark, multicolor and yellow | `03-TOOLKIT-INTEGRATION.md` § 8.2 | not tested | display off |
| T-30 | One title bar for Papers, Pinta, Ghostty (GF-RQ-102) | § 8.3 S-01 | not tested | display off |
| T-31 | Chromium Classic and GTK-appearance profiles with their own frame (GF-RQ-100) | § 8.2 Chromium loop; prior evidence from the rc13 verify run (`prior/`) | not tested | display off; the prior capture is re-read, not re-made |
| T-32 | The live portal chain: appearance, accent, Increase Contrast, Reduce Motion, Text Size, pointer, Open panels from GTK, Qt, LibreOffice and Chromium | § 8.4, real session with rc14 | not tested | needs the owner's session with rc14 (the machine runs rc11); the nested bus has no portal by design (GF-RQ-101) |
| T-33 | Firefox, Google Chrome | § 8.4 step 6 | not tested | not installed on this machine |
| T-34 | Qt 5 | none | not tested | no Qt 5 on this machine, no mechanism (GF-RQ-106) |

## Stage 4: fluidity, performance, hardware, accessibility (Audits C, D, F; static and offline half)

- **Tree.** `docs/release-quality-perf`, on `docs/release-quality-visual` (`f94d7e16c`) over `main` `79600358b` (1.0.0-rc14).
- **Machine.** `05-PERFORMANCE-AUDIT.md` § 1: i5-10400H, UHD 630 (`i915`), 30 GiB, eDP-1 1920 × 1080 at 60 Hz, scale 1.25;
  kernel 7.3.6-15-omarchy, Omarchy 4.6.0-1, Hyprland 0.57.2-12, Qt 6.12.1, Quickshell 0.3.2.r7-15, Mesa 26.3.1.
  **Installed Grassfield: 1.0.0rc11-1. The panel was off (dpms) for the whole stage**; no nested session was started.
  Date 2026-12-13/14.
- **Evidence folder.** `.claude/integrator/evidence/release-quality/perf/` (`logs/`, `tools/`).
- **Live rows** read the owner's session read-only (`/proc`, the user journal, `hyprctl -j`/`systeminfo`/`version`); they ran
  outside the Claude sandbox, which has its own PID namespace. Nothing in the session was started, stopped or signalled.

### 4.1 Gate tools on the live session (rc11, idle, dpms off)

| # | Check | Command (bare) | Exit | Status | Result | Log |
|---|---|---|---|---|---|---|
| D-01 | P5 session to usable | `scripts/gates/session-start.sh --boots 5` | 1 | **failed** | 4 logins, median 13.83 s, 11.65-16.70 s (GF-RQ-200) | `logs/p5-session-start.log`, `logs/p5-phases.log` |
| D-02 | P1 idle CPU, gate tool | `scripts/gates/idle-cpu.sh --real --seconds 30 --interval 10` | 2 | **blocked** | the tool finds neither the shell nor the bridge (GF-RQ-201) | `logs/p1-idle-real.log` |
| D-03 | P2 memory, one output | `scripts/gates/rss.sh --real --baseline-mb 458 --samples 3 --interval 10` (run twice) | 0, 0 | passed (live, rc11, idle, dpms off) | 510 then 513 MB ≤ 608 (shell 307-309, PSS 211-213; security 203, PSS 108.5-109.1); no bridge line (GF-RQ-201) | `logs/p2-rss-real.log` |
| D-04 | Idle sampling, 11 processes | `python3 -I tools/sample.py samples.jsonl 900 15 <pid>=<name>…` | 0 | measured (proxy, not P1) | 903 s, 61 samples, load 0.22-9.03 (this stage's tests ran meanwhile); shell 0.285 %, security 0.347 %, Hyprland 0.066 %, bridge 0.001 % of one core; RSS shell 307-310, security 201-208, Hyprland 193.5 MB (`05` § 4.2) | `logs/samples.jsonl` |
| D-05 | Idle children | `python3 -I tools/children.py 180 <Hyprland> <shell> <security> <bridge> <prompter>` | 0 | measured | 180 s: one new child (`process-health.sh`); short children under 50 ms may be missed | `logs/children.txt` |
| D-06 | The shell's 24 h memory log | `journalctl --user -b 0 _PID=<shell> \| grep 'grassfield-shell: health '` | 0 | measured | 294 samples, 2026-12-12 23:38 → 12-14 00:02: RSS 295-306 MB, PSS 191-222, flat (`05` § 4.3) | `logs/health.txt` |
| D-07 | Runtime QML warnings, 24 h live | `journalctl --user -b 0 -o cat _COMM=qs \| python3 -I tests/ci/qml_warnings.py` | 0 | passed | 735 lines, no binding loop, TypeError or ReferenceError in product code | `logs/qs-journal.txt` |
| D-08 | Versions | `pacman -Q omarchy hyprland qt6-base qt6-declarative quickshell mesa grassfield-desktop grassfield-compositor`; `uname -r`; `hyprctl version -j`; `hyprctl systeminfo` | 0 | recorded | `05` § 1 | — |

### 4.2 Offline checks

| # | Check | Command | Exit | Status | Result | Log |
|---|---|---|---|---|---|---|
| D-09 | Gate logic | `bash tests/shell/gates.sh` | 0 | passed | "PASS gates" | `logs/gates.log` |
| D-10 | P3 judge on recorded runs | `bash tests/shell/frame_pacing_probe.sh` | 0 | passed | "PASS frame_pacing_probe"; the live probe step SKIPPED (no weston installed) | `logs/fpp.log` |
| C-01 | Timer scan | `python3 -I tools/timers.py .` | 0 | done | 316 `Timer` blocks, 46 repeating, each repeating one classified (`04` § 2) | `logs/timers.json` |
| C-02 | Reduce Motion scan | `python3 -I tools/motion_scan.py .` | 0 | done | 151 durations: 112 wrapped, 6 gated, 32 read by hand and honoured, 1 video settle (paused under Reduce Motion) (`04` § 9) | — |
| C-03 | Compositor per-frame review | delegated read-only reading of `compositor/src/` | — | done | nothing animates at idle; two risks (GF-RQ-206) (`04` § 8) | — |

### 4.3 Accessibility (headless, offscreen, `qmltestrunner -import ui -input tests/unit/tst_<name>.qml`)

| # | Test | Exit | Status | Totals |
|---|---|---|---|---|
| F-01 | `tst_a11ypress` | 0 | passed | 6/6 |
| F-02 | `tst_accessalert` | 0 | passed | 31/31 |
| F-03 | `tst_barbandwiring` | 0 | passed | 8/8 |
| F-04 | `tst_contrast` | 0 | passed | 6/6 |
| F-05 | `tst_desktopfocus` | 0 | passed | 37/37 |
| F-06 | `tst_dropring` | 0 | passed | 6/6 |
| F-07 | `tst_focusreturn` | 0 | passed | 24/24 |
| F-08 | `tst_iconcontrast` | 0 | passed | 4/4 |
| F-09 | `tst_increasecontrast` | 0 | passed | 39/39 |
| F-10 | `tst_keyfocus` | 0 | passed | 12/12 |
| F-11 | `tst_qsfocus` | 0 | passed | 5/5 |
| F-12 | `tst_reducemotion` | 0 | passed | 6/6 |
| F-13 | `tst_selectionring` | 0 | passed | 8/8 |
| F-14 | `tst_settingsaccessibility` | 0 | passed | 8/8 |
| F-15 | `tst_settingskeyboard` | 0 | passed | 10/10 |
| F-16 | `tst_symboltextsize` | 0 | passed | 7/7 |
| F-17 | `tst_textsizelayout` | 0 | passed | 4/4 |
| F-18 | `tst_windowcontrols` | 0 | passed | 36/36 |
| F-19 | QML warnings over F-01 to F-18 | `cat logs/*.log \| python3 -I tests/ci/qml_warnings.py` → 0 | passed | none |
| F-20 | AT-SPI finder logic | `python3 -I tests/visual/test_a11y_find.py` → 0 | passed | 4 tests OK (a first call as `python3 -I -m unittest tests/visual/test_a11y_find.py` exited 1 on an import error of the invocation, not of the test) |
| F-21 | Ring lint | `python3 -I tests/ci/rings.py` → 0 | passed | |
| F-22 | Hand-drawn button lint | `python3 -I tests/ci/buttons.py` → 0 | passed | |
| F-23 | `Accessible.name` scan | `python3 -I tools/a11y_scan.py . --list` → 0 | done | 595 targets: 548 named, 19 dismiss or backing, 28 flagged and all read by hand: none is an unnamed control (`10` § 1) |

### 4.4 Not tested (needs frames, the owner, or rc14)

| # | Check | Command | Status | Reason |
|---|---|---|---|---|
| N-01 | P1 on the real session, 600 s | `idle-cpu.sh --pid <shell>=shell --pid <bridge>=bridge --real-session --seconds 600` (`05` § 6.1) | not tested | display off; rc11 installed; GF-RQ-201 |
| N-02 | P2 with 2 outputs, plug cycles, locked | `rss.sh --real --baseline-mb 458 --samples 6 --interval 10` | not tested | owner (external monitor, lock) |
| N-03 | P3 | `scripts/gates/frame-pacing.sh --real all 20` | not tested | needs frames; owner |
| N-04 | P3s | `scripts/gates/frame-pacing.sh --real overview 20`; three scenarios unwritten | not tested | needs frames; owner |
| N-05 | P5 on rc14 | 3 logins, `session-start.sh --boots 3` | not tested | rc14 not installed |
| N-06 | R1 | `kill -SEGV <shell>`; `r1-restart.sh --journal` | not tested | owner |
| N-07 | C1 1 h, 4 h, 8 h | `tests/compositor/soak.sh 3600` / `14400` / `28800` | not tested | needs frames (nested) |
| N-08 | Interaction latency P95 (Search, Apps, Overview, Quick Settings, menus, desktop switch) | `05` § 6.2 | not tested | needs frames; pairing tool not written |
| N-09 | App launch cold and warm (Files, Settings, Store, Activity, Sanaga, Notes, Viewer, Memos, Capture) | `05` § 6.3 | not tested | needs frames; owner |
| N-10 | Wake-ups per timer | `powertop` / `perf sched` | not tested | not installed or needs root; display off |
| N-11 | Blur, grain and plugin per-frame cost | `tests/visual/overview-cost.sh`, `dock-perf.sh`, `hyprctl grassfield-frames` | not tested | needs frames |
| N-12 | AT-SPI inventory, keyboard-only walk, focus ring on screen, Reduce Motion in frames | `tests/visual/a11y-lib.sh`, `scripts/dev/keys.sh`, `tests/visual/reduce-motion-compositor.sh` | not tested | needs the nested session with frames |
| N-13 | Orca | owner installs `orca` | not tested | not installed; root |
| N-14 | AMD, NVIDIA, multi-monitor, high refresh, low memory, battery | `06` § 3 | not tested | no such hardware |

---

## Live measurements on rc14 (`11-LIVE-MEASUREMENTS-RC14.md`)

- **Tree.** `docs/release-quality-live`, on `docs/release-quality-audit` (`aada6b165`).
- **Machine.** As in stage 4, now with **grassfield-desktop and grassfield-compositor 1.0.0rc14-1**, Omarchy 4.6.1-1, Hyprland
  0.57.2-12.1, kernel 7.3.6-17-omarchy. Booted 2026-12-14 01:20:07, logged in 01:20:15. **Panel on** (dpms on at every P1
  sample) until the session's own idle lock turned it off at 01:44:54. Date 2026-12-14, 01:22 to 01:46.
- **Evidence folder.** `.claude/integrator/evidence/release-quality/live-rc14/` (`logs/`, `tools/`).
- **Rules.** Read-only: `/proc`, `/sys`, `hyprctl -j`, the journals, `systemctl --user show`, `coredumpctl list`, `pacman -Q`,
  `busctl --user list`, `jq` reads of named Chromium keys. Bare commands (outside the Claude sandbox). Nothing in the session
  was started, stopped, signalled or configured. Another agent's build and development windows ran during the windows (`11` § 1).

### L.1 Gates on the live session

| # | Check | Command (bare) | Exit | Status | Result (conditions) | Log |
|---|---|---|---|---|---|---|
| L-01 | P5 session to usable, rc14 | `scripts/gates/session-start.sh --boots 1` | 1 | **failed** | 18.05 s, one login (rc14's first start, cold QML cache: 341 units compiled) (GF-RQ-200, GF-RQ-400) | `logs/p5-boots1.log`, `logs/p5-phases.log` |
| L-02 | P5 with the last rc11 login | `scripts/gates/session-start.sh --boots 2` | 1 | failed | 18.05 and 11.90 s, median 14.97 s | `logs/p5-boots2.log` |
| L-03 | P2 memory, one output | `scripts/gates/rss.sh --real --baseline-mb 458 --samples 6 --interval 10` (01:27:33-01:28:24) | 0 | passed (live, rc14, display on, in use, load 2.5-2.8) | 500 MB ≤ 608: shell 334 (PSS 240.9), security 166 (PSS 85.3); no bridge line (GF-RQ-201) | `logs/p2-rss-real-1.log` |
| L-04 | P2 memory, locked | the same (01:45:14-01:46:04), after the session's own idle lock | 0 | passed (live, rc14, locked, dpms off, load 1.1) | 524 MB ≤ 608: shell 334 (PSS 239.7), security 190 (PSS 98.5) | `logs/p2-rss-real-locked.log` |
| L-05 | P1 discovery | `scripts/gates/idle-cpu.sh --real --seconds 30 --interval 10` | 2 | **blocked** | "no grassfield-shell found" (GF-RQ-201, unchanged on rc14); `pgrep -u $(id -u) -x grassfield-menu-bridge` exit 1 | `logs/p1-idle-real-discovery.log` |
| L-06 | P1, window 1 (01:23:30-01:33:45) | `scripts/gates/idle-cpu.sh --pid 1424=shell --pid 1391=menu-bridge --real-session --seconds 600` | 1 | failed as run; **not a verdict** (in use: the owner's touchpad and Settings; session 3-13 min old; load 0.5-4.5) | sum 0.864 % (shell 0.861, bridge 0.003) | `logs/p1-idle-gate.log` |
| L-07 | P1 with the security process, window 1 | the same with `--pid 1406=security` | 1 | failed as run; informative (GF-RQ-202) | sum 1.043 % (security 0.180) | `logs/p1-idle-gate-with-security.log` |
| L-08 | P1, window 2 (01:34:14-01:44:20) | as L-06 | 1 | failed as run; **not a verdict** (no input, but another agent's build, load 1.2-12.1, and its windows' events until 01:40) | sum 0.688 % (shell 0.670, bridge 0.018) | `logs/p1-idle-gate-2.log` |

### L.2 Sampling and health

| # | Check | Command (bare) | Exit | Status | Result | Log |
|---|---|---|---|---|---|---|
| L-09 | Sampler, window 1, 11 processes | `python3 -I tools/sample.py samples.jsonl 615 15 <pid>=<name>…` (with input IRQ, load, dpms per sample) | 0 | measured | 41 intervals; input-quiet 437 s: shell 0.622 %, security 0.178, Hyprland 1.439, bridge 0.002; the shell 0.8-1.7 % until 01:26, 0.20-0.33 % after (GF-RQ-401) | `logs/samples.jsonl`, `logs/p1-summary.md` |
| L-10 | Sampler, window 2 | the same, 11 processes | 0 | measured | 41 intervals, no input; quietest 241 s (01:40:02-01:44:04): shell 0.249 %, security 0.116, bridge 0.000, Hyprland 1.038 (17.6 ctx/s) | `logs/samples-2.jsonl`, `logs/p1-summary-2.md` |
| L-11 | The shell's health log | `journalctl --user -b 0 _PID=1424 \| grep 'grassfield-shell: health'` | 0 | measured | 6 lines, 01:21:31-01:45:31: RSS 326-331 MB, PSS 221-251, peak 335, 38-42 threads, unit 456-481 MB | `logs/health.txt` |
| L-12 | Grassfield units' journal since boot | `journalctl --user -b 0 -o json --until 01:46:30`, `_SYSTEMD_USER_UNIT=grassfield*` | 0 | measured | 196 lines, 54 warnings, 0 errors; new: `PopupKinds.js` used-before-declared (GF-RQ-403), `LockStills` not in a scene and a lock `ShaderEffect` property warning (GF-RQ-404, R12) | `logs/journal-grassfield-units.txt` |
| L-13 | QML runtime errors | `journalctl --user -b 0 _COMM=qs -o cat --until 01:46:30 \| python3 -I tests/ci/qml_warnings.py` | 0 | passed | 163 lines; the filter does not look for `usedbeforedeclared` (GF-RQ-403) | `logs/qs-journal.txt` |
| L-14 | Coredumps since boot | `coredumpctl list --since '2026-12-14 01:19'` | 1 | passed | "No coredumps found" (exit 1 is the tool's empty-list code) | — |
| L-15 | QML compilation cache | `find ~/.cache/quickshell/qmlcache -type f -newermt '2026-12-14 01:20:00'` | 0 | measured | 341 files, 6.1 MB, 01:20:22.96-01:20:29.44 (GF-RQ-400) | — |

### L.3 Chromium profile and Omarchy drift

| # | Check | Command | Exit | Status | Result | Log |
|---|---|---|---|---|---|---|
| L-16 | Chromium profiles, read-only | `jq` of named keys in `~/.config/chromium/Local State` and the two profiles' `Preferences` | 0 | measured | the last-used profile is not `Default`; `custom_chrome_frame` false in both; the last-used profile has a user colour theme; no `system_theme` (GF-RQ-100, GF-RQ-402) | — |
| L-17 | Installed stand-in | `diff -q /usr/lib/grassfield/session-bin/chromium packaging/session-bin/chromium` | 0 | passed | identical; session `PATH` has `session-bin` second | — |
| L-18 | Drift check | `scripts/dev/upstream-drift.sh` | 1 | **failed** | no lock names newest migration 1796627673 (GF-RQ-405) | `logs/upstream-drift.log` |
| L-19 | Drift against the 4.5.0 lock | `scripts/dev/upstream-drift.sh --lock docs/upstream/omarchy-4.5.0.lock` | 1 | failed (expected: the 4.5 → 4.6 review is owed) | many of 62 pinned files changed since 4.5.0 | `logs/upstream-drift-vs-4.5.0.log` |
| L-20 | 4.6.0 → 4.6.1 package diff | `bsdtar -xf` of the cached `omarchy-4.6.{0,1}-1` and `omarchy-settings-4.6.{0,1}-1` into a scratch folder; `diff -rq` | 0 | measured | none of the 62 pinned files changed; 9 new and 3 changed migrations, all hardware fixes; nothing Grassfield depends on changed (`11` § 7) | — |
| L-21 | Migration allowlist | `grep <id> packaging/pacman/omarchy-migrations.allow` for the 12 migrations | 1 each | measured | no 4.6 release listed (releases 4.0.6-1, 4.5.0-3) | — |

### L.4 Still not tested

| # | Check | Status | Reason |
|---|---|---|---|
| N-01 | P1, a full 600 s on a quiet machine, panel on | not tested | no window met the conditions (L-06, L-08); the 241 s proxy is in L-10 |
| N-05 | P5 on rc14, warm cache | not tested | one rc14 login only; a second login is the owner's |
| N-02 | P2 with 2 outputs and plug cycles; P2 after the plan's interactions | not tested | owner (P2 locked: L-04) |
| — | GF-RQ-100 / GF-RQ-402 on screen | not tested | launching Chromium on the live session is the owner's |
| — | The shell's children at start (53 s of CPU) | not tested | needs tracing (GF-RQ-401) |
| — | Hyprland's idle frames with the panel on | not tested | needs the plugin's frame log, a write to the live compositor |
| N-03, N-04, N-06 to N-14 | as in stage 4 | not tested | unchanged |
