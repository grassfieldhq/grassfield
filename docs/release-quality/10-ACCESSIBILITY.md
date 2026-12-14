# Grassfield 1.0 release-quality audit: 10, accessibility (Audit F, static half)

Stage 4 of the release-quality audit. A static reading of accessibility coverage, plus the headless accessibility tests run
again. Nothing was seen on screen (the owner's panel was off), no screen reader was run, and no AT-SPI tree was read. Findings
go to `07-FINDINGS-REGISTER.md` (GF-RQ-208); the runs are in `09-TEST-RESULTS.md` (stage 4, F-xx rows).

- **Tree.** Branch `docs/release-quality-perf` over `main` `79600358b` (1.0.0-rc14). Date 2026-12-14.
- **Rules.** Cahier R-8.x; `docs/design-system.md` § 11; CLAUDE.md § 4 (visible focus ring 3 px outside, keyboard only; every
  control named; Reduce Motion, Increase Contrast, Reduce Transparency).
- **Scan.** `a11y_scan.py` (evidence `tools/`; output `logs/a11y_scan.out`), heuristic: brace-matched QML blocks of `shell/`,
  `ui/Grassfield/` and `apps/*/qml/`.

---

## 1. Every control named: `Accessible.name` coverage

**Method.** A target is (a) a `MouseArea` or `TapHandler` with a click, press, tap or double-click handler, or (b) an instance of
a shared interactive control (`Button`, `ToolButton`, `Toggle`, `Switch`, `CheckBox`, `RadioButton`, `Slider`, `ComboBox`,
`SegmentedControl`, `TextField`, `SearchField`, `SidebarRow` …) outside its own definition. It is **named** when it, or one of its
four nearest enclosing blocks, sets `Accessible.name`, `accessibleName` or an `Accessible.onPressAction`, or (for a shared
control) gives it `text`, `label`, `title` or `accessibleName`, which the control forwards. It is **dismiss or backing** when it
only closes on an outside click, swallows input, or takes the side mouse buttons.

**Result.**

| Area | Targets | Named | Dismiss or backing | Not named by the heuristic |
|---|---|---|---|---|
| Shared controls (instances) | 453 | 437 | | 16 |
| Click handlers | 142 | 111 | 19 | 12 |

Per directory (`logs/a11y_scan.out`): the shell's surfaces 139 targets, the apps 440 (Settings 222, Files 119), the shared
components 16.

**Every one of the 28 not named by the heuristic was read by hand. None is an unnamed control:**
- 13 `SidebarRow` instances: the row's plate, `Accessible.ignored: true` by design (`ui/Grassfield/Ui/SidebarRow.qml:13, 37`:
  "Display only: the host keeps the clicks, the keys and the accessible row"); the hosts carry the row role and name
  (for example `apps/activity/qml/ProcessList.qml:323-326`).
- 3 component roots: `apps/settings/qml/InfoButton.qml:8` and `MoreButton.qml:10` (their users pass `accessibleName`: 3 of 3
  `InfoButton` uses do; `MoreButton.qml:35` forwards it), `ui/Grassfield/Ui/SearchField.qml:9` (`TextField` names itself from
  its placeholder, `TextField.qml:43-44`; the clear button is named, `SearchField.qml:82`).
- 12 handlers that are backing areas, not controls: a list's background press (`apps/activity/qml/ProcessList.qml:227`), the
  holds of alerts and sheets (`apps/files/qml/AccessAlert.qml:404`, `PrintSheet.qml:994`, `FilePanel.qml:1165`), the title drag
  area (`BrowserWindow.qml:836`), text selection and annotation canvases (`apps/preview/qml/TextLayer.qml:60`,
  `apps/screenshot/qml/AnnotationLayer.qml:210`), the tiling strip's press router (`shell/overlay/Overlay.qml:386`), the saver's
  waking click (`shell/saver/Saver.qml:175`), and three in R12 paths, recorded only: the lock's focus-the-field click
  (`shell/security/lock/LockView.qml:284`), the held polkit and secret sheets (`AuthAgent.qml:556`, `SecretAgent.qml:491`).

**Reading.** By this measure, every clickable control of the shell and the apps has an accessible name. The scan cannot see:
items that take keys without a click handler, `Accessible.role` set without a name, names that are empty at runtime (an
`accessibleName` bound to an empty string), and the order and roles a screen reader would meet. Those need the AT-SPI
inventory (`tests/visual/a11y-lib.sh`, `a11y-find.py` on the nested private bus), NOT TESTED in this stage (needs the nested
session with frames).

Existing static guards: `tests/ci/buttons.py` (no hand-drawn button outside the shared components) exit 0;
`tests/ci/components.py` (stage 2, exit 0).

## 2. Focus ring

- One component draws it: `ui/Grassfield/Ui/FocusRing.qml` (header lines 1-5): `Tokens.controlFocusOutline` 3 px outside the
  shape, `Tokens.controlFocusGap` 2 px off it, shown with `visible: root.visualFocus` (keyboard focus only, never after a click),
  or `activeFocus` for text fields; the colour is the accent, or the text colour where the accent does not hold 3:1
  (`focusRingMinContrast` 3.5, `ui/tokens/tokens.json:474`).
- 58 `FocusRing {` instances across the shell and the apps.
- Lints: `tests/ci/rings.py` exit 0 and `drop_rings.py` (stage 2) exit 0.
- Tests run now: `tst_selectionring` 8/8, `tst_keyfocus` 12/12, `tst_focusreturn` 24/24, `tst_qsfocus` 5/5, `tst_desktopfocus`
  37/37, `tst_windowcontrols` 36/36, `tst_a11ypress` 6/6.
- Exceptions by design: the lock and login password field wears no ring (`ui/tokens/tokens.json:470`, `focusRing` source: "the
  lock field none"); R12 area, recorded only.
- On screen (the ring visible at 1 and 1.25, never after a click): NOT TESTED (display off).

## 3. Reduce Motion, Reduce Transparency, Increase Contrast, Text Size

| Setting | Static coverage | Tests (this stage unless said) | Status |
|---|---|---|---|
| Reduce Motion | `Appearance.duration()` caps every duration at `motion.reducedMax` (`Appearance.qml:451-453`); 112 of 151 animation durations use it, the other 39 read by hand all honour Reduce Motion (`04-FLUIDITY-AUDIT.md` § 9); 48 files name `reduceMotion`; every app forwards it (Activity, Files, Memos, Viewer, Capture, Settings, Store) | `tst_reducemotion` 6/6; stage 2: `tst_motionroles`, `tst_panelmotion`, `tst_overviewmotion`, `tst_sprout` | static PASS; in frames (fades ≤ 100 ms, compositor side) NOT TESTED: `tests/visual/reduce-motion-compositor.sh` |
| Reduce Transparency | in the shell through the Mist classes: `Appearance.effectiveTransparency` is 0 under it (`Appearance.qml:69`), every `Material` reads it (`Material.qml:23, 121`), and the compositor's blur follows (`Appearance.qml:439-440`); the apps draw opaque windows (`transparency` 0, for example `apps/files/qml/FilesAppearance.qml:18-22`, `apps/preview/qml/Theme.qml:21-22`), Memos forwards the setting for its translucent paper (`apps/memos/qml/MemoWindow.qml:43`) | stage 2: `tst_glassclasses` 58/58, `tst_mist` 9/9, `tst_mistphase` 11/11 | static PASS; the Reduce Transparency column of the visual matrix NOT TESTED (V-31, blocked) |
| Increase Contrast | 25 files name it; forwarded by every app with a window | `tst_increasecontrast` 39/39, `tst_contrast` 6/6, `tst_iconcontrast` 4/4; stage 2: `just check-contrast` (A2 on every Mist level) | static PASS; no IPC to switch it, so it is outside the automated nested matrix (`docs/testing/visual.md:193`) |
| Text Size (1 to 1.3) | `Appearance.textScale`; typography tokens scale with it (`ui/Grassfield/Ui/Tokens.qml:207-245`), symbols up to `controlTextSymbolMax` too (`Appearance.qml:178`); forwarded by every app | `tst_textsizelayout` 4/4, `tst_symboltextsize` 7/7, `tst_settingsaccessibility` 8/8 | static PASS; layouts at 1.3 + French + 1366 × 768 on screen NOT TESTED |
| Visual alert (hearing) | `shell/shell.qml:679-684` built while the setting is on | `tst_accessalert` 31/31 | static PASS |

## 4. Keyboard reachability of the main surfaces

| Surface | Route | Evidence |
|---|---|---|
| Menu bar, its menus | Ctrl+F2 | `config/hypr/grassfield/bindings.lua:277` |
| Status menus | Ctrl+F8, then Left/Right | `bindings.lua:279` |
| Dock | Ctrl+F3 | `bindings.lua:280` |
| Desktop icons | Super+F3 (Show Desktop gives them the keyboard) | `bindings.lua:282`; `tst_desktopfocus` 37/37 |
| Plateaus | Super+Alt+P; Up/Down, Return, Escape | `bindings.lua:297` |
| Feed (notification centre) | Super+N; Tab and keys between cards | `bindings.lua:266`; `shell/notifications/NotificationList.qml:68-75, 797-811` |
| Search, Apps, Overview, switcher, Quick Settings | their own key handling and keyboard-focus requests (`SearchPanel.qml`, `AppsWindow.qml`, `OverviewWindow.qml` 9 key handlers, `SwitcherWindow.qml`, `QuickSettings.qml`) | `tst_qsfocus` 5/5, `tst_keyfocus` 12/12, `tst_focusreturn` 24/24 |
| Window controls of every window | the Window menu (gate A1, D-7: ADR-0006:40-43) | `tst_windowcontrols` 36/36 |
| Notification banners | not focusable; their actions are reached in the Feed | by design |
| Settings > Keyboard | lists and edits the bindings | `tst_settingskeyboard` 10/10 |

Gate A1 still has no tool (`docs/testing/gates.md:27`). A keyboard-only walk of every surface (`scripts/dev/keys.sh` in the nested
session) is NOT TESTED.

## 5. Screen reader

- **Orca: NOT TESTED.** `orca` is not installed on the machine (`pacman -Q orca`: absent, `00-INVENTORY.md` § 7.1); installing it
  needs root (owner). It has never been run on rc10 to rc14 (each release note's "Not verified" section). R-8.2 is therefore
  unverified for 1.0 (GF-RQ-208).
- The AT-SPI inventory tool exists and its logic passes offline: `python3 -I tests/visual/test_a11y_find.py`, 4 tests, exit 0.
  The inventory itself (every surface, names, roles, focus order on the nested bus) is NOT TESTED.
- The live session runs the accessibility bus (`at-spi2-core` 2.62.2; the journal starts `org.a11y.atspi.Registry` at login).

## 6. What remains for the on-screen half

1. Owner: `sudo pacman -S orca`, then an Orca pass over the menu bar, Dock, Search, Feed, Quick Settings, Files and Settings,
   and the lock screen (R12, observation only).
2. Agent, nested with the display on: the AT-SPI inventory of every surface; the keyboard-only walk; the focus ring in shots at 1
   and 1.25; Reduce Motion in frames; Text Size 1.3 + French at 1366 × 768.
3. Colour-blindness simulation on the captures (offline, once captures exist).
