# Grassfield 1.0 release-quality audit: 07, findings register

One register for every stage of the audit. Stage 2 (visual quality, `02-VISUAL-AUDIT.md`) created it; later stages append
their findings after the last ID, never renumber, and close a finding only with the validation it names.

## How to read an entry

- **ID.** `GF-RQ-NNN`, in the order found.
- **Category.** One of:
  - **Confirmed defect**: the product does something its rules or specs say it must not, shown by the evidence;
  - **Confirmed inconsistency**: two parts of the product, or the product and its governing documents, disagree;
  - **Accessibility problem**: a measured or observed barrier against A2, R-8.x or the design system § 11;
  - **Potential risk**: not shown failing, but nothing stops it from failing unseen;
  - **Improvement opportunity**: works as written; a better form is within the existing rules.
- **Severity.**
  - **P0**: blocks the release: unusable, data loss, a security hole, a crash on a primary path.
  - **P1**: a visible defect on a primary surface, or an A2 failure on primary text; fix before 1.0.
  - **P2**: a visible defect on a secondary surface, or a gap that lets visual regressions ship unseen; fix before 1.0 or
    accept in writing.
  - **P3**: a minor defect, an edge case or a document conflict; fix when the area is next touched, before 1.0 if cheap.
  - **P4**: polish and document hygiene.
- **Evidence.** A capture, a log or a `file:line` at `79600358b` (1.0.0-rc14). Capture paths are relative to
  `.claude/integrator/evidence/release-quality/visual/` in the main checkout unless they start with `docs/`.
- **Root cause.** Marked **confirmed** (read in the code or shown by a run) or **hypothesis**.
- **R12.** A finding in `shell/security/`, the prompter, the greeter, the update helper or polkit rules goes to the dedicated
  security review; the audit only records it.

## Summary

| ID | Severity | Category | Component | Title |
|---|---|---|---|---|
| GF-RQ-001 | P2 | Potential risk | Visual regression harness | No approved baseline: no visual regression can fail a test, and no surface has been seen on screen at 1.5 or 1.75 |
| GF-RQ-002 | P3 | Confirmed inconsistency | Colour, dark appearance | Two accent fills in the dark appearance: menus use `accent` with dark text, buttons and selections use `selectionDark` with white |
| GF-RQ-003 | P3 | Confirmed defect (R12) | Secret sheet, Wi-Fi | A long network name pushes the security type out of the two-line title, with no other place showing it |
| GF-RQ-004 | P3 | Accessibility problem | `Switch`, light appearance | The off switch's track and knob sit at 1.26:1 and 1.3:1 against their grounds |
| GF-RQ-005 | P3 | Confirmed inconsistency | What's New | The cahier wants a Fraunces title; the design system, the spec and the code draw Inter 13/600 |
| GF-RQ-006 | P3 | Potential risk | Offscreen test layer | Offscreen tests run Qt Quick's software adaptation: symbols, check marks and the grain are never drawn by any automated test |
| GF-RQ-007 | P4 | Confirmed inconsistency | Design system § 16.3 | The Files row still lists a 16 px tab close target; the code draws the 24 px compact button |
| GF-RQ-100 | P1 | Confirmed inconsistency | Chromium stand-in (Q-43) | An existing Chromium profile gets its own frame with Chromium's Classic controls, not the capsule |
| GF-RQ-101 | P2 | Potential risk | Third-party theming, test routes | The portal chain has never run on Hyprland: the nested bus has no portal, the headless routes are absent here, the owner's machine runs rc11 |
| GF-RQ-102 | P2 | Potential risk | Decorations (P9, S1b) | One title bar for GTK 4 and libadwaita apps outside S1b is untested; S1b names apps Omarchy 4.6 does not ship; the spec contradicts itself |
| GF-RQ-103 | P3 | Accessibility problem | GTK themes, libadwaita sheet | Thin marks of the light yellow and green accents at 1.91:1 and 2.33:1, where the shell draws the horizon line at 5.4:1 |
| GF-RQ-104 | P3 | Accessibility problem | Qt platform-theme plugin | Increase Contrast does not reach Qt Widgets apps' palette |
| GF-RQ-105 | P3 | Confirmed inconsistency | Qt theme choice, portals, compat | Omarchy 4.6's qtengine and Folio are unrecorded; "gtk3 is Omarchy's value" is no longer true |
| GF-RQ-106 | P3 | Confirmed inconsistency | Finish standard (§ 16.1) | Qt 5 and Firefox are claimed; there is no mechanism and no written limit |
| GF-RQ-107 | P4 | Confirmed inconsistency | libadwaita sheet | `accent_color` is unused by libadwaita 1.10: accent text is libadwaita's oklab shade |
| GF-RQ-108 | P4 | Confirmed inconsistency | Document drift | Sanaga "not installed", GTK 4 "binds no decoration protocol", Gliff "libadwaita": three stale statements |

Count by severity (stage 2): P0 0, P1 0, P2 1, P3 5, P4 1.
Count by severity (stage 3, Audit B, GF-RQ-100 to 108): P0 0, P1 1, P2 2, P3 4, P4 2.

Stage 4 (fluidity, performance, hardware, accessibility; `04`, `05`, `06`, `10`):

| ID | Severity | Category | Component | Title |
|---|---|---|---|---|
| GF-RQ-200 | P1 | Confirmed defect | Session start (gate P5) | P5 fails on the real journal: 11.65 to 16.70 s from session start to usable against 2 s (rc11) |
| GF-RQ-201 | P2 | Confirmed defect | Gate tooling (P1) | `just gate-idle --real` finds neither the installed shell nor the menu bridge, so P1 cannot be measured |
| GF-RQ-202 | P3 | Potential risk | Security process, idle cost | P1 leaves out the security process, which idles above the UI (0.35 % against 0.29 % of a core) with 4 Hz wake-ups |
| GF-RQ-203 | P2 | Potential risk | Shell rendering | Every shell surface on every output renders on one GUI thread; a 321 ms JavaScript step is still there; P3 never ran on hardware |
| GF-RQ-204 | P2 | Potential risk | Memory, several outputs (P2) | Over budget with three outputs on the proxy (790-824 MB against 608) and never measured on a real external monitor |
| GF-RQ-205 | P3 | Potential risk | Desktop icons | One delegate per file of the desktop folder, with no bound |
| GF-RQ-206 | P3 | Potential risk | Compositor plugin | Per-frame costs never measured: the elided title re-rendered each frame of a resize, the Plateaus transforms |
| GF-RQ-207 | P2 | Potential risk | Hardware coverage | One Intel UHD 630 laptop at 60 Hz and one software-rendered VM; no AMD, NVIDIA, multi-monitor, high refresh or low memory |
| GF-RQ-208 | P2 | Potential risk | Accessibility, screen reader | Orca never run, the AT-SPI inventory never run, gate A1 has no tool |
| GF-RQ-209 | P1 | Potential risk | Release gates | P1, P3, P3s, R1 and C1 have never produced a valid verdict, and no performance run is archived |
| GF-RQ-210 | P4 | Confirmed inconsistency | justfile, gate P3 | The `gate-frames` recipe says the gate runs "while the Dock magnifies"; magnification is forbidden |

Count by severity (stage 4): P0 0, P1 2, P2 5, P3 3, P4 1.

Stage 2 on screen (2026-12-14, the nested pass that was BLOCKED; `02-VISUAL-AUDIT.md` § 9):

| ID | Severity | Category | Component | Title |
|---|---|---|---|---|
| GF-RQ-300 | P1 | Confirmed defect | Compositor plugin, Overview | In the Overview no window has its title bar background; light shows floating capsules and white corner wedges |
| GF-RQ-301 | P3 | Confirmed defect | `SegmentedControl` at 1.25 | The selected segment's label sits on half device pixels ("M st") |
| GF-RQ-302 | P2 | Potential risk | Visual scenarios | Written for scale 1, and three no longer reach their target at any scale; one fails at 1.25 and 1.5 |
| GF-RQ-303 | P3 | Potential risk | Visual harness, day phase | The artwork follows the real hour, not the frozen clock |
| GF-RQ-304 | P3 | Confirmed inconsistency | Token sources, provenance test | A token source names "About This Mac"; two say "Control Center"; the provenance pattern misses them |
| GF-RQ-305 | P2 | Confirmed defect | Memos, first memo | The first memo's welcome text is cut by the default window size |

Count by severity (stage 2 on screen): P0 0, P1 1, P2 2, P3 3, P4 0. Stage-2 findings rechecked on screen: GF-RQ-002 partly
confirmed, GF-RQ-003 not tested, GF-RQ-004 confirmed on a Mist surface (see the end of this register).

Live measurements on rc14 (`11-LIVE-MEASUREMENTS-RC14.md`; the owner's session, read-only, panel on):

| ID | Severity | Category | Component | Title |
|---|---|---|---|---|
| GF-RQ-400 | P2 | Potential risk | Session start (P5), QML cache | The first login after every update compiles the shell's QML at start: 341 units, a 9.13 s QML phase, P5 18.05 s on rc14 |
| GF-RQ-401 | P3 | Potential risk | Shell, the minutes after login | For about six minutes after login the shell idles near 1 % of a core and its children spend 53 s of CPU, outside P1 and P5 |
| GF-RQ-402 | P2 | Confirmed defect | Chromium stand-in (Q-43) | The stand-in edits `Default`; Chromium opens `Local State`'s last-used profile, so the owner's profile is never changed |
| GF-RQ-403 | P4 | Confirmed inconsistency | Shell services, Q2 filter | `PopupKinds.js` logs "used before its declaration" in both Quickshell processes at every start; no check sees it |
| GF-RQ-404 | P4 | Potential risk (R12) | Security process, lock stills | "Created graphical object was not placed in the graphics scene" for `LockStills` at every start of the security process |
| GF-RQ-405 | P3 | Confirmed inconsistency | Upstream drift, migration allowlist | Omarchy 4.6.1 is installed; no drift lock and no allowlist release names any 4.6 tree, though 4.6.1 changed none of the pinned files |

Count by severity (live rc14): P0 0, P1 0, P2 2, P3 2, P4 2.

---

## GF-RQ-001: no approved baseline, and no on-screen pass at 1.5 or 1.75

- **Category.** Potential risk.
- **Component.** The visual regression harness (`tests/visual/run.sh`, `tests/visual/matrix.sh`) and every surface it covers.
- **Severity.** P2.
- **Evidence.**
  - `tests/visual/baselines/` does not exist (`git ls-files tests/visual/baselines` is empty at `79600358b`).
  - `tests/visual/run.sh:135-140`: a shot without a baseline is "FAIL (no approved baseline)", so every `just visual` run fails
    for every scenario and a real regression is indistinguishable from the standing failure.
  - `docs/design-system.md` § 16.2 step 4 and § 16.3: "No surface is declared finished yet"; the finish matrix captures were
    never made.
  - This stage could not make them either: the owner's panel was off for the whole window (`logs/display-poll.log`), and a
    nested capture taken while it is off is invalid (02-VISUAL-AUDIT.md § 1.3).
  - `docs/testing/ui-audit-2026-12-12.md` § 9.2: scales 1.5 and 1.75 have never been audited; `tests/visual/matrix.sh:20` defaults
    to `1 1.25 2` and `docs/testing/visual.md` lists only those three.
- **Reproduction.** `ls tests/visual/baselines` → no such directory; `tests/visual/run.sh --only menubar --lang en` (bare, nested)
  ends with `FAIL (no approved baseline)`.
- **Expected.** `docs/design-system.md` § 16.2 step 4: each finished surface's captures are the baselines, so a regression fails
  `just visual`.
- **Actual.** No baseline; `just visual` cannot discriminate a regression; the scales 1.5 and 1.75 are outside the matrix's default.
- **Root cause.** Confirmed: the owner approval step (F1, `docs/testing/visual.md` "Baseline approval") was never run, and the
  candidates it needs were never produced on a Hyprland session.
- **Recommendation.** Run `tests/visual/matrix.sh --scales "1 1.25 1.5 1.75 2" --appearances "light dark" --transparency both`
  with the owner's display on, review the candidates, approve the baselines of the scale the owner uses (1.25) first. Add 1.5
  and 1.75 to the matrix's documented axes (`docs/testing/visual.md`).
- **Regression risk.** None in the product; baselines that are approved without review would freeze a defect.
- **Validation.** `just visual` passes on the approved set and fails when a token is changed on purpose (for example a radius).

## GF-RQ-002: two accent fills in the dark appearance

- **Category.** Confirmed inconsistency.
- **Component.** Colour roles across `PopupMenu`/`MenuItem`, `Button`, `Toggle`, `CheckBox`, `RadioButton`, `SidebarRow`,
  `AlertButtons`, `Sheet` (dark appearance, default accent).
- **Severity.** P3.
- **Evidence.**
  - `offscreen/gallery/1/dark.png`, sampled: the menu's highlighted row is `#52AE71` with dark text; the default push button,
    the on toggle, the checked box and radio, the selected sidebar row and the alert's default button are `#2F804B` with white
    text. `offscreen/whatsnew/whatsnew-dark.png` and `offscreen/security/polkit-dark.png`: the same `#2F804B` on Continue and Allow.
  - `docs/design-system.md` § 2.2: `accent` dark `#52AE71` with text `#06240F` (6.0:1) is "the default accent"; § 12.6: the menu
    highlight is "in `accent` with `accentText`"; § 12.7: "Primary: `accent` fill, `accentText`".
  - `ui/tokens/tokens.json:144`: `color.selectionDark.multicolor` `#2F804B` with white text (4.87:1), "the dark-appearance
    selection fill"; `ui/Grassfield/Ui/Button.qml:33` and `Switch.qml:50` draw the selection colour, not the accent.
- **Reproduction.** Dark appearance, default accent: open a menu of the bar beside a window with a default button (for example
  Settings with a confirmation, or the gallery harness `offscreen/harness/tst_gallery.qml`).
- **Expected.** One rule: § 12.7 says a primary button is `accent` with `accentText`, like the menu highlight of § 12.6.
- **Actual.** Two greens with opposite text colours for the same meaning ("the chosen, the default"). The light appearance does
  not show it (both are `#27723F` with white).
- **Root cause.** Confirmed in the code (controls read `colors.selection`, menus `colors.accent`); whether the split is intended
  is a hypothesis: the selection fill was tuned for white text at D1a's identity floor, and § 12.7 was not updated.
- **Recommendation.** An owner decision, then one change: either write in § 12.7 that controls and selections use the selection
  fill (and say why it differs from the menu highlight), or move the controls to `accent` + `accentText`. Check A2 with
  `just check-contrast` either way.
- **Regression risk.** Low for a document change; a colour change touches every control in the dark appearance and every
  accent (eight `selectionDark.*` pairs).
- **Validation.** Dark captures of a menu and a default button side by side show the chosen rule; `test_contrast_tokens.py`
  passes.

## GF-RQ-003: the Wi-Fi password sheet loses the security type behind a long network name (R12)

- **Category.** Confirmed defect. **R12**: route to the security review.
- **Component.** Secret sheet, NetworkManager request (`shell/security/secret/SecretSheet.qml`, `SecretSheetModel.qml`).
- **Severity.** P3.
- **Evidence.**
  - `offscreen/security/wifi-dark.png`: for the SSID "Café de la Gare – Invités 5 GHz" (31 characters) the title reads
    "The Wi-Fi network “Café de la Gare – Invités 5 GHz” requires a…"; "WPA2 password" is cut.
  - `shell/security/secret/SecretSheet.qml:53` `titleLines: 2`, `:231-232` `maximumLineCount` with `Text.ElideRight`; `:220`
    `tipEnabled: false` (no tooltip on outside text, by the R12 review of rc14).
  - `shell/security/secret/SecretSheetModel.qml:341-348`: the security type is only in the sentence; `Prompter.js:44` caps an
    SSID at 64 characters, so names longer than this one are allowed. French adds about 30 %.
- **Reproduction.** The harness `offscreen/harness/tst_secretgrab.qml` (offscreen, the real sheet and model, a request shaped as in
  `tests/security/tst_secretsheetmodel.qml`), or a NetworkManager secret request for a network with a long name.
- **Expected.** `docs/design-system.md` § 16.1, Typography: a cut text shows its full text somewhere; the sheet must say what it
  asks for (the kind of password) whatever the name.
- **Actual.** The cut removes the end of the sentence, which is the part that says what is asked; the full title exists only
  as the accessible name.
- **Root cause.** Confirmed: the variable part (the SSID) sits in the middle of a sentence capped at two lines with a right
  elision.
- **Recommendation.** For the security review: elide the SSID itself (a middle elision to a token width) so the sentence's end
  always shows, or give the title three lines for network requests. Check French at 1366 × 768.
- **Regression risk.** Low; the sheet's height changes for long names only. R12 review needed.
- **Validation.** The harness capture with a 64-character SSID in English and French shows the whole kind of password;
  `tests/security/secret_sheets.sh` passes.

## GF-RQ-004: the off switch is nearly invisible in the light appearance

- **Category.** Accessibility problem.
- **Component.** `ui/Grassfield/Ui/Switch.qml` (and `Toggle`), every Settings row that uses it, light appearance, Increase
  Contrast off.
- **Severity.** P3.
- **Evidence.**
  - `offscreen/gallery/1/light.png`, sampled: off track `#E1E2E1` on the window ground `#FBFCFA` = 1.26:1; the white knob on that
    track = 1.30:1. `offscreen/probe/crop-125-light.png` (zoomed, 1.25): the off switch reads as a faint grey pill.
  - `ui/Grassfield/Ui/Switch.qml:50,53,73`: off track = `colors.fill` at `control.toggleOffTrackOpacity`, a 0.14 hairline,
    a white knob.
  - `offscreen/gallery/1/light-ic.png`: Increase Contrast outlines the track and the knob, which then read clearly.
  - The contrast test covers text roles and glyphs (`tests/visual/contrast-roles.json`), not a control's track.
- **Reproduction.** Settings in the light appearance, any switch that is off; or the gallery harness.
- **Expected.** `docs/design-system.md` § 11 and R-8.4: state is never told by colour alone, and the control itself stays
  perceivable (WCAG 1.4.11 asks 3:1 for the parts that identify a control's state).
- **Actual.** The state is still told by the knob's side, but the control's outline is at 1.26:1 and the knob at 1.3:1, so an off
  switch is hard to find on a light window without Increase Contrast.
- **Root cause.** Hypothesis: the off track opacity was tuned for look, not measured against a non-text contrast floor. The
  knob shadow (`Switch.qml:87`) may add some edge on screen; it was not confirmed offscreen (GF-RQ-006).
- **Recommendation.** Measure on screen first (Settings, light, 1 and 1.25). If confirmed, raise the off track's hairline (or
  its fill) to 3:1 against `windowBackground` and `groupFill`, with a token and its source, and add the role to the contrast test.
- **Regression risk.** Low; every switch in the light appearance changes look.
- **Validation.** A capture of Settings with switches off, light, 1.25, and a contrast-test row for the off track.

## GF-RQ-005: What's New title, Fraunces in the cahier, Inter in the design system and the code

- **Category.** Confirmed inconsistency (governing documents and code).
- **Component.** What's New (`shell/whatsnew/WhatsNewPanel.qml`).
- **Severity.** P3.
- **Evidence.**
  - `docs/cahier-des-charges.md` § 6.11: « une fenêtre présente les notes … : titre en Fraunces, version, trois nouveautés,
    « Continuer » »; R-5.3.2 lists « Quoi de neuf » among Fraunces' page titles.
  - `docs/design-system.md` § 12.17: "the Grassfield symbol, the bold title (never Fraunces)"; `docs/specs/updates.md:465`: "the
    sparkle symbol …, the bold title".
  - `shell/whatsnew/WhatsNewPanel.qml:85-97`: title Inter 13/600; `:72` the symbol is `sparkle`, while its own header comment
    (`:8`) and § 12.17 say "the Grassfield symbol".
  - `offscreen/whatsnew/whatsnew-light.png`, `whatsnew-dark.png`: the title in Inter bold. (The symbol is not drawn offscreen,
    GF-RQ-006.)
- **Reproduction.** Read the three documents; render `WhatsNewPanel` (`offscreen/harness/tst_wngrab.qml`).
- **Expected.** CLAUDE.md § 1: the cahier wins; a disagreement is fixed in the lower document in the same pull request.
- **Actual.** The cahier and the design system disagree on the title's family and on the symbol; the code follows the design system.
- **Root cause.** Confirmed: § 12.17 and U40 moved What's New to the one alert form (UI audit 2026-12-09, 5.8) without amending
  R-6.11 and R-5.3.2.
- **Recommendation.** Owner decision: keep the alert form and amend the cahier (R-6.11, R-5.3.2), or draw the title with
  `Heading` (and list the surface in `tests/ci/type_roles.py`). Fix § 12.17's "Grassfield symbol" or the code's `sparkle` in the
  same change.
- **Regression risk.** None for documents; a Fraunces title in a 260 px alert needs a French check.
- **Validation.** The three documents say the same; `type_roles.py` passes; a capture in French.

## GF-RQ-006: offscreen tests never draw a symbol, a check mark or the grain

- **Category.** Potential risk.
- **Component.** The headless test layer (`tests/unit/tst_*.qml` through `qmltestrunner` with `QT_QPA_PLATFORM=offscreen`),
  `ui/Grassfield/Ui/Icon.qml`, `MistGrain.qml`.
- **Severity.** P3.
- **Evidence.**
  - `offscreen/probe/iconprobe.png`, made by `offscreen/harness/tst_icon.qml`: under `qmltestrunner -platform offscreen`, `GraphicsInfo.api`
    is 1 (Software). A plain `Image` of `search.svg` draws; the same symbol through `Icon` (a `ShaderEffect`,
    `Icon.qml:53`) draws nothing, and no warning is logged.
  - `QSG_RHI_BACKEND=vulkan` and `opengl` give byte-identical renders (the offscreen platform has no GPU surface here).
  - Every gallery capture (`offscreen/gallery/*/*.png`): no check mark in the checked box, no symbol in search fields, toolbar
    groups, menu rows or the alert's symbol frame; no grain on the Mist.
  - `Icon.qml:67-82`: the `MultiEffect` fallback runs only when the shader's status is `Error`; under the software adaptation
    the status is not an error, so the fallback never runs.
- **Reproduction.** Run `offscreen/harness/tst_icon.qml` with `QT_QPA_PLATFORM=offscreen qmltestrunner -import ui`.
- **Expected.** The finish standard's geometry and symbol criteria (`docs/design-system.md` § 16.1) are "checked by"
  `tst_pixelgrid` and captures; a symbol regression should fail an automated test.
- **Actual.** `tst_pixelgrid` and the other headless tests check positions of items whose pixels are never drawn; a broken glyph
  shader, a wrong symbol colour or a missing grain passes the whole L0 layer.
- **Root cause.** Confirmed for the test layer. Hypothesis for the product: a session forced onto Qt Quick's software
  adaptation (`QT_QUICK_BACKEND=software`) would show no symbols, since the fallback does not trigger; not verified on screen.
- **Recommendation.** Treat the nested captures as the only symbol evidence until a GPU-backed offscreen path exists; in `Icon`,
  fall back to the `MultiEffect` (or a plain tinted `Image`) when `GraphicsInfo.api === GraphicsInfo.Software`. Write the limit
  in `docs/testing/README.md`.
- **Regression risk.** Low.
- **Validation.** `tst_icon.qml` draws the symbol offscreen; a nested capture shows no change on the GPU path.

## GF-RQ-007: design system § 16.3 still lists the 16 px tab close target

- **Category.** Confirmed inconsistency (document drift).
- **Component.** `docs/design-system.md` § 16.3, Files row.
- **Severity.** P4.
- **Evidence.** `docs/design-system.md` § 16.3 (Files row, "Gaps"): "the tab close target is 16 px (R-5.4.3)".
  `apps/files/qml/TabBar.qml:259-270`: a compact `ToolButton`, "a 24 target in the 28 tab (UI audit of 2026-12-12, K14; R-5.4.3:
  it was 16)"; `ui/tokens/tokens.json:1264` `files.tabCloseSize` 24, ref `control.toolButtonCompactSize`.
- **Reproduction.** Read both.
- **Expected.** § 16.3 lists open gaps only.
- **Actual.** A fixed gap is still listed.
- **Root cause.** Confirmed: K14 updated the code and the token, not the status table.
- **Recommendation.** Remove the gap from the Files row the next time § 16.3 is edited.
- **Regression risk.** None.
- **Validation.** § 16.3 and `TabBar.qml` agree.

---

## Stage 3: third-party toolkit integration (Audit B)

Found by `03-TOOLKIT-INTEGRATION.md`. Evidence paths starting with `toolkit/` are relative to
`.claude/integrator/evidence/release-quality/` in the main checkout; `file:line` is at `79600358b` unless it names an installed
file. No on-screen check ran in this stage (the owner's panel was off): every on-screen result below is marked NOT TESTED or
prior evidence.

## GF-RQ-100: an existing Chromium profile gets its own frame with Chromium's Classic controls, not the capsule

- **Category.** Confirmed inconsistency (the rc14 code against owner decision Q-43).
- **Component.** The session's browser stand-in, `packaging/session-bin/chromium` (Chromium and Google Chrome; Omarchy's web apps
  through `omarchy-launch-webapp`).
- **Severity.** P1: Chromium is Omarchy's default browser; every person who comes from the Omarchy session has an existing
  profile, and its window controls would not be Grassfield's.
- **Evidence.**
  - `docs/cahier-des-charges.md:561` (Q-43): the stand-in turns "Use system title bar and borders" off "pour que la capsule soit
    dans la barre d'onglets".
  - `packaging/session-bin/chromium:86-111`: in an existing profile it sets only `browser.custom_chrome_frame` to true.
    `:13-14`: an existing profile's appearance is never written; `system_theme 1` (the GTK appearance, the only one that draws
    the GTK theme's capsule, `windows.lua:53-59`) goes only into a new profile (`:70-84`).
  - Chromium picks the GTK appearance by itself only on GNOME-like desktops (`packaging/session-bin/chromium:12-13`); elsewhere a
    profile is "Classic".
  - The owner's real profile, read-only (`jq` of two keys of `~/.config/chromium/Default/Preferences`): `custom_chrome_frame
    false`, `extensions.theme.system_theme` absent, theme id `""`, created by Chromium 152: exactly the profile Q-43 rewrites.
  - Prior evidence, the rc13 verify run of 2026-12-11 (`tests/compositor/chromium_frame.sh`, a profile holding only
    `{"browser":{"custom_chrome_frame":true}}`): `toolkit/prior/full-chromium-own-frame-session-1.png`, crop committed as
    `docs/release-quality/shots/prior-rc13-chromium-own-frame-classic-profile.png`. One set of controls, on the left, but
    Chromium's own glyphs (×, −, restore) on a light-blue Classic tab strip: no capsule, no Grassfield colour. The test marks this
    capture "visual NOT verified" (`toolkit/prior/tests_compositor_chromium_frame.sh.log:42`).
- **Reproduction.** In a Grassfield session with rc14, a Chromium profile made in the Omarchy session (system title bar on, no theme
  chosen): close Chromium, start it from the Dock. Or in the nested session: `03-TOOLKIT-INTEGRATION.md` § 8.2, the
  `chromium-classic` capture.
- **Expected.** Q-43 and R-4.1: the capsule in the tab strip, one set of controls in Grassfield's form.
- **Actual.** One set of controls in Chromium's Classic form (from the code and the prior capture; the owner's own profile after an
  rc14 start is NOT TESTED).
- **Root cause.** Confirmed in the code: Q-43 changes the frame of existing profiles but not their appearance, and only the GTK
  appearance draws the GTK theme's capsule.
- **Recommendation.** An owner decision (it touches a preference of the person's profile), then one of: (a) when the stand-in turns
  the frame on in a profile whose theme is the default (`extensions.theme.id` empty, no `system_theme`, no user colour), set
  `system_theme` 1 too, with the same not-running and noclobber rules; (b) leave the frame preference alone in a profile that is
  not in the GTK appearance, so the plugin's capsule stays above the tab strip. Write the choice in `docs/specs/compositor.md` P9c.
- **Regression risk.** Medium: (a) changes the look of the person's browser in the Omarchy session too (the preference is the
  profile's); (b) brings back the strip above the tab strip that Q-43 removed, for those profiles.
- **Validation.** `03-TOOLKIT-INTEGRATION.md` § 8.4 step 5 (the owner's profile after an rc14 start) and § 8.2's two Chromium
  captures: the capsule in the tab strip, or the plugin's strip in the Classic case under (b).

## GF-RQ-101: the portal chain of third-party theming has never run on Hyprland

- **Category.** Potential risk.
- **Component.** Every third-party mechanism that goes through the Settings portal: GTK 3 (`GTK_USE_PORTAL`), GTK 4
  (`GDK_DEBUG=portals`), libadwaita (the sheet's link and the portal's appearance), the Qt plugin's live palette and KDE scheme, the
  live pointer, the button layout, the Open and Save panels for other toolkits.
- **Severity.** P2: a gap that lets visual regressions ship unseen on every third-party window.
- **Evidence.**
  - `docs/design-system.md:1494` (§ 16.3): third-party theming "verified on Xvfb …; not yet on Hyprland or at 1.25".
  - The nested session cannot run it: its private bus has no service folder (`scripts/dev/dev-bus.conf:2-8`), `shell-run.sh`
    masks the portal (ADR-0011:79-84), and `tests/compositor/third_party_chrome.sh:294-299` asserts the portal is refused there.
    Nested tests force `GTK_THEME` (`tests/compositor/gtk_lights.sh:5`).
  - The headless routes are missing on the dev machine: `command -v Xvfb weston` finds neither, so
    `tests/integration/gtk_themes.sh` SKIPs and `portal_settings.sh` scenario 7 SKIPs (`toolkit/logs/`, `toolkit/logs-bare/`).
  - The owner's machine runs rc11 (`pacman -Q grassfield-desktop` 1.0.0rc11-1, BUILD-COMMIT `e0ba161`): no variant files, no
    capsule, no libadwaita sheet, no KDE schemes, no pointer lock (261 differences between `/usr/share/themes/Grassfield-*` and
    the tree's generator output; `gsettings get` gives `cursor-theme 'default'` and `font-name 'Inter 10'` under the session
    profile; `~/.config/gtk-4.0/gtk.css` does not exist).
- **Reproduction.** Read `scripts/dev/dev-bus.conf:2-8`; `command -v Xvfb weston`; `pacman -Q grassfield-desktop`.
- **Expected.** Each mechanism of `03-TOOLKIT-INTEGRATION.md` § 2 seen working on Hyprland at 1 and 1.25 at least once before 1.0
  (§ 16.1, "third-party captures").
- **Actual.** Seen on Xvfb and weston only (prior claim, `design-system.md:1494`); never on Hyprland.
- **Root cause.** Confirmed: the nested session excludes the portal on purpose (the document portal would unmount the owner's
  `$XDG_RUNTIME_DIR/doc`), and no other Hyprland route exists.
- **Recommendation.** Either route is enough: (a) a private x-d-p frontend with Grassfield's backend on the nested session's
  private bus, as `tests/integration/portal-bus.sh` already does for the integration tests, with the document portal left masked;
  (b) the owner's check in a real session with rc14 installed (`03-TOOLKIT-INTEGRATION.md` § 8.4). Install `weston` and
  `xorg-server-xvfb` on the dev machine so the two headless tests stop skipping.
- **Regression risk.** None for (b); (a) must keep the document portal off the private bus.
- **Validation.** § 8.4 run with every step passing, or (a) as a scripted nested test with captures at 1 and 1.25.

## GF-RQ-102: one title bar for GTK 4 and libadwaita apps outside S1b is untested, and S1b names apps Omarchy 4.6 does not ship

- **Category.** Potential risk, with a confirmed inconsistency in the spec.
- **Component.** The compositor plugin's decoration reading (P9) and the session's S1b list (`config/hypr/grassfield/windows.lua:79`).
- **Severity.** P2.
- **Evidence.**
  - `windows.lua:79`: S1b lists Obsidian, Evince, Nautilus and Sanaga. `pacman -Q evince nautilus`: neither is installed with
    Omarchy 4.6; Omarchy's document viewer is Papers 51, and Pinta 3.1 and Ghostty 1.4 are libadwaita apps too (`pacman -Qi`
    "Depends On").
  - `docs/specs/compositor.md:1861` (P9): a KDE server-decoration request for client mode proves a header bar for "GTK 3 and
    GTK 4 header bars, libadwaita". `:1865` (S1b) and `windows.lua:75-78`: "GTK 4 binds no decoration protocol, so P9 cannot see"
    Sanaga. `strings /usr/lib/libgtk-4.so.1` (GTK 4.24.2) contains `org_kde_kwin_server_decoration` and
    `org_kde_kwin_server_decoration_manager`.
  - No nested test runs a GTK 4 or libadwaita app outside the list: `decorations.sh` uses GTK 3 and Qt clients;
    `gtk_lights.sh:152-153` gives its GTK 4 fixture Evince's app id; `third_party_chrome.sh:326-327` runs Evince and Nautilus only
    when installed.
- **Reproduction.** Nested session, `03-TOOLKIT-INTEGRATION.md` § 8.3 S-01: Papers, Pinta and Ghostty with the libadwaita sheet.
- **Expected.** R-4.1 and ADR-0015: one set of controls per window.
- **Actual.** Unknown (NOT TESTED). If these apps send the KDE client request, P9 tags them and they show one bar; if not, each
  shows the plugin's bar above its own header bar.
- **Root cause.** Hypothesis: the S1b list was made for the GNOME apps of an earlier Omarchy, and the GTK 4 path of P9 was never
  measured.
- **Recommendation.** Run S-01. Add a GTK 4 header-bar fixture with its own app id (not Evince's) to `decorations.sh`. Put Papers
  (`org.gnome.Papers`) on S1b if P9 does not see it. Make P9 and S1b say the same thing about GTK 4.
- **Regression risk.** Low (a rule list and a test).
- **Validation.** `decorations.sh` with the new fixture passes; S-01 captures show one bar.

## GF-RQ-103: thin marks of the light yellow and green accents at 1.91:1 and 2.33:1 in GTK and libadwaita

- **Category.** Accessibility problem (A2: 3:1 for glyphs and non-text marks), and a confirmed inconsistency with the shell.
- **Component.** `ui/tools/gen-gtk-themes.py` (`palette`, the "thin marks": sliders, progress and level bars, the tab underline)
  and the libadwaita sheet (`accent_bg_color`, which libadwaita draws its progress bars and sliders with).
- **Severity.** P3 (two of nine accents, light appearance, third-party windows).
- **Evidence.**
  - `tests/ci/gtk_themes.py`, run here (exit 0): "the light yellow thin marks: 1.91:1 at worst on GTK's window, 2.02:1 under high
    contrast (pinned)", "the light green thin marks: 2.33:1 … 2.46:1 (pinned)", justified as "the shell's own yellow" and "the
    shell's own green" (`toolkit/logs/gtk_themes.py.log`).
  - The shell no longer draws those marks in the raw accent: `ui/Grassfield/Ui/Accent.js:49-62` sets `accentLine` to the accent's
    ink, `color.accentInkLight` yellow `#816500` (5.38:1 on `#FBFCFA`) and green `#467427` (5.39:1); `docs/design-system.md:572`
    draws the slider's track and every progress in `accentLine` (Q-53). Ratios computed with the WCAG formula from the tokens.
  - `docs/design-system.md:873` records the pin as updated in lot 1, before Q-53 moved the shell to `accentLine`.
- **Reproduction.** Generate the themes; the progress and slider colour in `Grassfield-yellow/gtk-4.0/gtk.css` is `#DCAE16`; or
  `03-TOOLKIT-INTEGRATION.md` § 8.3 S-04 on screen.
- **Expected.** A2 3:1 for a mark that carries a value; the same horizon line as the shell (§ 12.22).
- **Actual.** `#DCAE16` (yellow) and `#77B335` (green) on the light grounds.
- **Root cause.** Confirmed: the generator's thin marks use the appearance's accent; the shell's change to `accentLine` was not
  carried to the generator, and the test pins the old ratio.
- **Recommendation.** Draw the GTK thin marks and the libadwaita sheet's accent marks in `accentInkLight` where the accent is under
  `control.focusRingMinContrast`, as the focus ring already does; update the pin in `tests/ci/gtk_themes.py`.
- **Regression risk.** Low; the selection fills (which carry dark text on yellow and green) must not move.
- **Validation.** `tests/ci/gtk_themes.py` with the pin at 3:1 or more; the S-04 capture.

## GF-RQ-104: Increase Contrast does not reach Qt Widgets apps' palette

- **Category.** Accessibility problem.
- **Component.** The Qt platform-theme plugin, `packaging/qt-platform-theme/src/GrassfieldThemePlugin.cpp`.
- **Severity.** P3.
- **Evidence.**
  - `GrassfieldThemePlugin.cpp:92` `grassfieldPalette(bool dark, const tk::Accent &accent)`: no contrast input; the portal's
    `contrast` key reaches only the KDE scheme's name (`-hc`), and `contrastPreference()` is the gtk3 base's.
  - The KDE `-hc` scheme differs from the plain one only in `ForegroundInactive` (`diff` of the generated
    `Grassfield-multicolor.colors` and `Grassfield-multicolor-hc.colors`).
  - GTK 3 and GTK 4 switch to GTK's high-contrast stylesheets under the same setting (`gen-gtk-themes.py:79-86`).
- **Reproduction.** Real session, rc14: Settings › Accessibility › Increase Contrast with Designer or OBS open
  (`03-TOOLKIT-INTEGRATION.md` § 8.4 step 3).
- **Expected.** Design-system § 11: Increase Contrast honoured; for third-party apps "where the toolkit lets them" (§ 16.1). Qt
  lets a platform theme give any palette.
- **Actual.** The same palette with and without Increase Contrast (from the code; on screen NOT TESTED).
- **Root cause.** Confirmed in the code.
- **Recommendation.** A contrast form of the Qt palette from the tokens (secondary text at the text colour, borders opaque, as the
  shell's Increase Contrast does), chosen by the portal's `contrast` key, and a `contrastPreference()` that answers it.
- **Regression risk.** Low.
- **Validation.** A `tests/integration/qt_platform_theme.sh` case reading the palette under `contrast` 1; § 8.4 step 3.

## GF-RQ-105: Omarchy 4.6's qtengine and Folio are unrecorded; "gtk3 is Omarchy's value" is no longer true

- **Category.** Confirmed inconsistency (the repository against the installed Omarchy).
- **Component.** `config/hypr/grassfield/qttheme.lua`, `config/hypr/session.lua`, ADR-0054, `tests/shell/qt_platform_theme.sh`,
  `docs/compat.md`, the portal routing tests.
- **Severity.** P3.
- **Evidence.**
  - `/usr/share/omarchy/default/hypr/envs.lua:14`: `hl.env("QT_QPA_PLATFORMTHEME", "qtengine")`; migration
    `/usr/share/omarchy/migrations/1792902457.sh`: "Theme Qt apps through qtengine instead of the GTK platform theme". `qtengine`
    0.2.4 is installed.
  - `qttheme.lua:4,10` and `session.lua:132`: Omarchy's environment sets `gtk3`; the fallback keeps "Omarchy's 'gtk3'". No file of
    the tree names qtengine (`grep -rni qtengine`).
  - The owner's `~/.config/xdg-desktop-portal/hyprland-portals.conf` (Omarchy 4.6) routes `FileChooser=folio;gtk` (`folio` 0.8.4,
    `/usr/share/xdg-desktop-portal/portals/folio.portal`); the tree models Omarchy 4.5.0's file (`default=hyprland;gtk`,
    `packaging/bin/grassfield-portal-config:7-9`). No file of the tree but stage 1's inventory names folio.
  - `docs/release/1.0.0-rc14-notes.md`: `just check-upstream` fails, "no drift lock names Omarchy 4.6.0".
- **Reproduction.** Read the two Omarchy files; `grep -rni qtengine config tests docs packaging`.
- **Expected.** CLAUDE.md § 5, "verify, do not recall": the session's statements about Omarchy match the installed Omarchy.
- **Actual.** The Grassfield session still works (it sets its own theme and routing first: `session.lua:128-157`,
  `grassfield-portals.conf`), but its fallback no longer gives the Omarchy session's look, and the routing tests do not model
  the file a 4.6 user has.
- **Root cause.** Confirmed: Omarchy 4.6 changed both after the code was written; no drift lock names 4.6.
- **Recommendation.** Write the 4.6 facts into `docs/compat.md` and ADR-0054's limits; decide whether the fallback should be
  `qtengine` (Omarchy's look) or stay `gtk3` (the look the Grassfield GTK themes give through Qt's gtk3 theme); add Omarchy 4.6's
  portals file to `portal_settings.sh` scenario 4c; add the 4.6 drift lock.
- **Regression risk.** None for documents; a fallback change needs new `tests/shell/qt_platform_theme.sh` cases.
- **Validation.** `just check-upstream` passes on 4.6; `docs/compat.md` names qtengine and Folio.

## GF-RQ-106: the finish standard claims Qt 5 and Firefox; there is no mechanism and no written limit

- **Category.** Confirmed inconsistency (the design system against the product). Registers stage 1's M8.
- **Component.** `docs/design-system.md` § 16.1, "Third-party apps" row.
- **Severity.** P3.
- **Evidence.** `docs/design-system.md:1445`: "GTK 3 and 4, libadwaita, Qt 5 and 6, Electron and Chromium, Firefox: … what cannot be
  reached is written down". `packaging/qt-platform-theme/CMakeLists.txt:14`: Qt 6 only; no qt5ct or Kvantum in the session; no Qt 5
  limit in ADR-0054 or `docs/compat.md`. Firefox: "NOT VERIFIED" (`windows.lua:47-48`), not installed (`pacman -Q firefox`).
- **Reproduction.** Read the three files.
- **Expected.** Each claimed toolkit is reached, or its limit is written down (§ 16.1's own rule).
- **Actual.** Qt 5 apps get Qt 5's defaults (under `QT_QPA_PLATFORMTHEME=xdgdesktopportal` they need Qt 5's own portal theme, not
  installed), with no written limit. Firefox's behaviour is inferred from GTK 3 stand-ins.
- **Root cause.** Confirmed: the standard was written for the target, not for the shipped scope.
- **Recommendation.** Write the Qt 5 limit in ADR-0054 and § 16.3 (no plugin: Qt 5 apps keep their own look; the portal file
  dialog only with Qt 5's own xdgdesktopportal plugin); keep Firefox as "the owner checks on the second machine" until seen.
- **Regression risk.** None.
- **Validation.** § 16.1 and § 16.3 agree with ADR-0054.

## GF-RQ-107: the libadwaita sheet's `accent_color` is unused by libadwaita 1.10

- **Category.** Confirmed inconsistency (generator intent against the toolkit).
- **Component.** `ui/tools/gen-gtk-themes.py:216-218,820-823` (`accent_color` = `accentInk`: "the accent where it holds A2's 4.5:1
  …, else the text colour").
- **Severity.** P4.
- **Evidence.** libadwaita 1.10.0's own stylesheet, read from the library's resources with `Gio.resources_lookup_data
  ('/org/gnome/Adwaita/styles/gtk.css')` (no display): `:root { … --accent-bg-color: @accent_bg_color; --accent-fg-color:
  @accent_fg_color; --accent-color: oklab(from var(--accent-bg-color) var(--standalone-color-oklab)) }`, with
  `--standalone-color-oklab` `min(l, 0.5) a b` in light and `max(l, 0.85) a b` in dark; no libadwaita rule reads `@accent_color`.
  Computed (oklab; the rendered value is a hypothesis): the dark multicolor accent text is `#8AE6A5` (10.2:1 on `#1F2722`) instead of
  `#52AE71` (5.6:1); the light yellow `#865B00` (5.8:1) instead of `accentInkLight` `#816500` (5.4:1).
- **Reproduction.** `03-TOOLKIT-INTEGRATION.md` § 4, T-11.
- **Expected.** The generator's documented rule (`gen-gtk-themes.py:216`).
- **Actual.** libadwaita's own derivation; both pass A2, but libadwaita's links and accent labels are a lighter green than the
  Grassfield apps' in the dark appearance.
- **Root cause.** Confirmed: libadwaita 1.6 and later derive the accent text from the accent fill through a CSS variable.
- **Recommendation.** Set `--accent-color` per appearance in the sheet's `:root` to `accentInk`, or drop `accent_color` and write
  the libadwaita convention down.
- **Regression risk.** Low.
- **Validation.** A libadwaita capture of a link in the dark appearance shows `accentInk`.

## GF-RQ-108: three stale statements about the installed toolkits

- **Category.** Confirmed inconsistency (document drift).
- **Component.** `config/hypr/grassfield/windows.lua:75-78`, `docs/specs/compositor.md:1865`, `00-INVENTORY.md` § 7.4.
- **Severity.** P4.
- **Evidence.**
  - Sanaga "NOT VERIFIED here (not installed on the dev machine)" (`windows.lua:77-78`; `compositor.md:1865`, "its controls not
    verified on the dev machine"): `pacman -Q grassfield-sanaga` gives `0.6.0.r204.g67b0296-1`.
  - "GTK 4 binds no decoration protocol" (`windows.lua:76`, `compositor.md:1865`): GTK 4.24.2 carries the KDE server-decoration
    interfaces (GF-RQ-102).
  - Stage 1 lists Gliff as libadwaita (`00-INVENTORY.md` § 7.4): `pacman -Qi gliff` depends on `vulkan-icd-loader`, no GTK.
- **Reproduction.** The three commands.
- **Expected.** Comments and specs describe the machine they cite.
- **Actual.** They do not.
- **Root cause.** Confirmed: written before the package was installed, or from memory.
- **Recommendation.** Fix the comments when S1b is next edited (GF-RQ-102); stage 1's table is corrected in
  `03-TOOLKIT-INTEGRATION.md` § 9.
- **Regression risk.** None.
- **Validation.** Read again after the edit.

# Stage 4 findings (fluidity, performance, hardware, accessibility)

Evidence paths starting with `logs/` or `tools/` are relative to `.claude/integrator/evidence/release-quality/perf/` in the main
checkout. Every live number was taken on the owner's session running **rc11** (not rc14) with the panel **off** (dpms), read-only
(`05-PERFORMANCE-AUDIT.md` § 1).

## GF-RQ-200: P5 fails on the real journal, 11.65 to 16.70 s against 2 s

- **Category.** Confirmed defect (a release gate fails with its own tool).
- **Component.** Session start: uwsm and Hyprland start, `grassfield-shell.service`, the shell's QML load, the entrance.
- **Severity.** P1 (the public 1.0 ships only with every gate passing, CLAUDE.md § 6; the start is the first thing a person
  sees).
- **Evidence.**
  - `scripts/gates/session-start.sh --boots 5`, bare, exit 1 (`logs/p5-session-start.log`): 11.90 s (2026-12-12), 11.65 s
    (12-10), 15.76 s (12-09), 16.70 s (12-08); "FAIL: 4 session start(s), median 13.83 s".
  - Phases from the same journal (`logs/p5-phases.log`, `05-PERFORMANCE-AUDIT.md` § 5): uwsm → Hyprland ready 3.80-3.82 s;
    → shell unit started 1.14-1.17 s; → "Configuration Loaded" 3.85-7.94 s after launch; → menu bar and Dock shown 2.41-2.60 s
    later, behind the wallpaper's first frame ("wallpaper eDP-1 still loading after 1500 ms"); → "usable" 0.09-0.39 s.
  - The entrance waits for the wallpaper by design: `shell/services/Entrance.qml:7-14`, `shell/platform/Usable.qml:8`.
- **Reproduction.** Log in, then bare: `scripts/gates/session-start.sh --boots 1`.
- **Expected.** Median ≤ 2 s (ADR-0006, P5; `docs/testing/gates.md` P5 row).
- **Actual.** Median 13.83 s on rc11, Hyprland 0.57.2, Omarchy 4.6.0, this laptop.
- **Root cause.** Confirmed for the split: about 5 s pass before the shell process starts (outside Grassfield's QML), 3.9 to
  7.9 s are QML loading, about 2.5 s are the wait for the wallpaper. Hypothesis for the size of the QML phase: a cold page
  cache after login and two Quickshell engines loading at once (the security process finishes 0.4 s earlier); the nested
  proxy measured 2.3 s for the same phase (ADR-0056:205-208). Not established for rc14.
- **Recommendation.** (1) Owner decision on the gate's start point: from uwsm's start the 2 s budget is unreachable whatever the
  shell does; from the compositor's ready line or from the shell's launch it is a shell target. Write it in ADR-0006 and in
  `scripts/gates/session_start.py`. (2) Measure rc14 with three logins. (3) If the shell's part stays over budget: profile the
  QML load on the real unit (whether the installed files use the QML disk cache), and bound how long the menu bar and Dock wait
  for a slow wallpaper (on 2026-12-12 the wallpaper's first frame came about 1.7 s after it started loading, and the bars
  13 ms after that frame).
- **Regression risk.** Medium for (3): the entrance order is a design decision (ADR-0040 step 6).
- **Validation.** `scripts/gates/session-start.sh --boots 3` exit 0 on rc14, with the start point decided.

## GF-RQ-201: `just gate-idle --real` cannot find the installed shell or the menu bridge

- **Category.** Confirmed defect (tooling).
- **Component.** `scripts/gates/idle-cpu.sh` (gate P1); also `scripts/gates/rss.sh` for the menu bridge line.
- **Severity.** P2 (a release gate cannot be measured with its documented command).
- **Evidence.**
  - `scripts/gates/idle-cpu.sh:61-62`: `--real` looks for `gate_find 'qs -n -c grassfield'` and
    `pgrep -u … -x grassfield-menu-bridge`.
  - The units start the shell by path: `packaging/systemd/grassfield-shell.service:82`
    `ExecStart=/usr/bin/qs -n -p /usr/share/grassfield/shell`. `rss.sh:59` says so ("`qs -n -c grassfield` matched nothing any
    more", GF-115) and uses the unit's MainPID (`rss.sh:62-63`); `idle-cpu.sh` was not updated.
  - The bridge's `comm` is cut to 15 characters (`/proc/<pid>/comm`: `grassfield-menu`), so `pgrep -x grassfield-menu-bridge`
    never matches ("pgrep: pattern that searches for process name longer than 15 characters will result in zero matches").
  - Run bare on the live rc11 session: `scripts/gates/idle-cpu.sh --real --seconds 30 --interval 10` → "no grassfield-shell found
    in this user's processes (is the real session visible from here? the Claude sandbox hides it: run as a bare command)",
    exit 2 (`logs/p1-idle-real.log`). The message blames the sandbox; the command ran outside it.
  - `scripts/gates/rss.sh --real` prints no menu bridge line for the same reason (`logs/p2-rss-real.log`; the bridge is listed,
    not summed, so P2's verdict is unaffected; `rss.sh:66`).
  - `tests/shell/gates.sh` (exit 0) tests the arithmetic and the verdicts, not the `--real` discovery.
- **Reproduction.** Bare, in a Grassfield session: `just gate-idle --real`.
- **Expected.** P1's command measures the real session's shell and bridge for 600 s (`docs/testing/gates.md` P1 row).
- **Actual.** Exit 2 at once.
- **Root cause.** Confirmed: the discovery pattern predates GF-115, and `pgrep -x` is given a name longer than `comm`.
- **Recommendation.** Use the units' MainPID in `idle-cpu.sh --real` as `rss.sh` does, and the bridge unit's MainPID (or
  `pgrep -f '^/usr/bin/grassfield-menu-bridge$'`) in both; add a `--real` discovery case to `tests/shell/gates.sh` with fake units.
  Until then, P1 runs with `--pid … --real-session` (`05-PERFORMANCE-AUDIT.md` § 6.1).
- **Regression risk.** Low.
- **Validation.** `just gate-idle --real --seconds 60` lists the shell and the bridge and ends with a verdict.

## GF-RQ-202: P1 leaves out the security process, which idles above the UI

- **Category.** Potential risk (gate scope and idle cost).
- **Component.** `grassfield-security` (`shell/security.qml`), the UI's lock client; gate P1.
- **Severity.** P3.
- **Evidence.**
  - Live, rc11, idle, dpms off, 903 s (`logs/samples.jsonl`): security process 0.347 % of one core and 8.9 context
    switches/s; UI shell 0.285 % and 7.3/s; menu bridge 0.001 %.
  - Over the 24.4 h session both had used the same CPU (about 290 s each).
  - P1 sums the shell and the menu bridge only (`scripts/gates/idle-cpu.sh:2`); P2 counts the security process since S2
    (`docs/testing/gates.md:29-33`). With it, the idle sum is 0.63 %, above P1's 0.5-point bound when the baseline is 0 (the
    tool's default).
  - 4 Hz wakers: `shell/security/lock/RealTimer.qml:79-85` (one per running `RealTimer`; the heartbeat
    `LockPublisher.qml:99-104` always runs) and `shell/services/LockClient.qml:173-179` (UI, always). The security process also
    spawns a `systemctl` look every 60 s (`shell/security/safemode/SafeMode.qml:122-136`).
- **Reproduction.** Bare: `python3 -I tools/sample.py OUT 900 15 <shell pid>=shell <security pid>=security`, desktop idle.
- **Expected.** The idle cost of the whole Grassfield session is bounded by P1, whichever process carries it.
- **Actual.** Half of it is outside the gate.
- **Root cause.** Confirmed for the gate scope (written before S2 moved the lock and idle out of the UI). Hypothesis for the
  wake-ups' share: the 250 ms wakers, deliberate for deadline accuracy (`RealTimer.qml:1-12`).
- **Recommendation.** Count the security process in P1 as in P2 (owner decision, ADR-0006 amendment); measure wake-ups with
  powertop or `perf sched` with the display on; consider one waker per process, or a monotonic timer that sleeps to the next
  deadline. The security process is an R12 path: any change there goes to the dedicated security review.
- **Regression risk.** Medium if the timers change (the lock's fail-closed timing depends on them).
- **Validation.** P1 with the security process counted, 600 s, real session, within the bound.

## GF-RQ-203: one GUI thread renders every shell surface, and a 321 ms step is still on it

- **Category.** Potential risk.
- **Component.** The UI process's render loop and its long JavaScript steps.
- **Severity.** P2.
- **Evidence.**
  - `shell/shell.qml:1-9`: `QSG_RENDER_LOOP=basic`, every window of the process drawn on the GUI thread with one context
    (chosen for memory and first frames on a llvmpipe bench).
  - ADR-0056:210-212: `AppsController.rebuildApps` (75 apps) measured as one 321 ms main-thread step (2026-11-10), "wants to be
    incremental". It is still one pass: `shell/apps/AppsController.qml:207-240`, called from `onListChanged` (364-366) and
    `Component.onCompleted` (441-445).
  - P3 has never run `--real` (ADR-0006:116-118); the last nested P3 failed the Overview close at 41.9-82.1 % (STATE:231).
- **Reproduction.** With the display on: `just gate-frames --real all 20`; then install or remove an app while the Dock and the
  Overview animate.
- **Expected.** ≥ 95 % of frames on time (P3), 99 % for the Overview (P3s).
- **Actual.** Not measured. By construction, a step of N ms on the GUI thread costs about N / 16.7 frames on every output.
- **Root cause.** Hypothesis until P3 runs.
- **Recommendation.** Run P3 and P3s on the real session first (owner). Make `rebuildApps` incremental or move it to the first
  Apps opening. Look for other long steps with `qmlprofiler` on the nested session (display on).
- **Regression risk.** Low for the measurement; medium if the render loop changes (memory, ADR-0060).
- **Validation.** P3 and P3s PASS on rc14; no presented-frame gap over 50 ms in `hyprctl grassfield-frames` while apps are installed.

## GF-RQ-204: memory with several outputs is over budget on the proxy and never measured on hardware

- **Category.** Potential risk.
- **Component.** The UI's per-output windows; gate P2.
- **Severity.** P2.
- **Evidence.** `docs/testing/gates.md:52-70` (2026-12-01, headless sway, llvmpipe): 412 MB with one output, **790-824 MB with
  three**, 790 → 807 MB over three plug cycles; the icons' full-screen window alone about 50 MB per output. P2's budget is
  608 MB. Real P2 runs: one output only (rc7 562 MB, 2026-11-09; rc11 513 MB, this stage, `logs/p2-rss-real.log`).
- **Reproduction.** Owner: plug an external display, then bare `scripts/gates/rss.sh --real --baseline-mb 458 --samples 6 --interval 10`;
  unplug and plug three times, the same command after each.
- **Expected.** ≤ 608 MB with the outputs a user has.
- **Actual.** Unknown on hardware; the proxy overstates (llvmpipe puts GPU memory in RSS), but an integrated GPU takes that
  memory from RAM too.
- **Root cause.** Hypothesis.
- **Recommendation.** The measurement above; then the reduction already named in `gates.md:68-70` (draw the icons in the
  wallpaper's window). Owner decision: is P2's budget per session or per output.
- **Regression risk.** None for the measurement.
- **Validation.** P2 PASS with two outputs and after three plug cycles, flat.

## GF-RQ-205: desktop icons are not bounded

- **Category.** Potential risk.
- **Component.** `shell/desktop/IconsView.qml`, `DesktopFiles.qml`, `DesktopIcon.qml`.
- **Severity.** P3.
- **Evidence.** `IconsView.qml:713-720`: a `Repeater` over every placed entry; `DesktopFiles.qml:489-513` lists the whole folder
  (`FolderListModel`); no cap in the path. Each `DesktopIcon` has asynchronous images and, for a white label, a `MultiEffect`
  layer (`DesktopIcon.qml:250-261`).
- **Reproduction.** Nested, display on: put 2,000 then 10,000 files in the nested session's desktop folder; time the shell's
  response and read its RSS.
- **Expected.** The desktop stays responsive and within P2 (the extreme-content case, `00-INVENTORY.md` § 7.7).
- **Actual.** Not measured.
- **Root cause.** Hypothesis.
- **Recommendation.** Measure; if it stalls, cap the icons drawn (with a way to the rest in Files) or virtualise the grid.
- **Regression risk.** Low.
- **Validation.** 10,000 files: the shell answers within 1 s and stays within P2.

## GF-RQ-206: the plugin's per-frame costs are not measured (elided titles, Plateaus)

- **Category.** Potential risk.
- **Component.** `compositor/src/Titlebar.cpp`, `Stages.cpp`, `WindowTransform.cpp`.
- **Severity.** P3.
- **Evidence.**
  - `Titlebar.cpp:1168-1196`: a title that does not fit its bar is re-rendered (Pango layout, raster, upload) for every new bar
    width; during an animated or interactive resize of such a window that is every frame. The code's own comment says so.
  - `Stages.cpp:356` keeps the strip windows' transformers while Plateaus is on; `WindowTransform.cpp:183, 246-248` renders each
    offscreen into a cached monitor-sized buffer; with more than two blurred outputs, a pool buffer and a whole-monitor clear per
    window per frame (`WindowTransform.cpp:228-244`). Whether Hyprland 0.57 skips a transformer outside the damage cannot be
    told from the headers.
  - Everything else in the plugin is gated or bounded (`04-FLUIDITY-AUDIT.md` § 8).
- **Reproduction.** Display on: resize a window with a long title while `hyprctl grassfield-frames-start` records; turn Plateaus
  on with three windows in the strip and a cursor blinking in another window, then `hyprctl grassfield-frames`.
- **Expected.** No frame over 1.2 periods attributable to the plugin.
- **Actual.** Not measured.
- **Root cause.** Hypothesis.
- **Recommendation.** Measure with the frame log; if costly, cache the elided title per width step and skip the strip's
  transforms when its band is outside the damage.
- **Regression risk.** Low.
- **Validation.** The two scenarios at ≥ 95 % on time on this laptop.

## GF-RQ-207: hardware coverage is one Intel laptop and one software-rendered VM

- **Category.** Potential risk.
- **Component.** The whole session: the plugin's passes, blur and shaders, the render loop, memory.
- **Severity.** P2.
- **Evidence.** `06-HARDWARE-COMPATIBILITY.md`: the only physical machine is this laptop (Intel UHD 630, `i915`, 1920 × 1080 at
  60 Hz, one output, no battery exposed); the drill VM ran rc7 on `virtio-vga` (software rendering), Omarchy 4.5 (2026-11-11).
  No record of AMD, NVIDIA, an external monitor, a high-refresh panel, 4K, low memory or battery operation.
- **Reproduction.** Read the records (`.claude/integrator/vm/logs/run7/`, `00-INVENTORY.md` § 7.6).
- **Expected.** A 1.0 for Omarchy users, who run AMD and NVIDIA too, is tried on at least one machine of each GPU family.
- **Actual.** Intel only.
- **Root cause.** Confirmed (no other hardware available to the project).
- **Recommendation.** Before the public 1.0: one AMD and one NVIDIA install with `just gate-frames --real all` and a 1 h soak; an
  external monitor on this laptop; a panel at 120 Hz or more; the drill VM at 4 GiB. Name the tested hardware in the release
  notes and the rest as untested.
- **Regression risk.** None.
- **Validation.** The rows of `06` § 3 move to "tested", with a recorded run each.

## GF-RQ-208: the screen reader has never been run, and A1 has no tool

- **Category.** Potential risk (accessibility, unverified).
- **Component.** Every surface; cahier R-8.2; gate A1.
- **Severity.** P2.
- **Evidence.** `orca` is not installed (`00-INVENTORY.md` § 7.1); every release note rc10 to rc14 lists Orca under "Not
  verified"; `docs/testing/gates.md:27`: "P4 (Search latency), R1 to R3 and A1 have no tool yet". The static scan finds every
  clickable control named (`10-ACCESSIBILITY.md` § 1) and the headless focus and keyboard tests pass (`09-TEST-RESULTS.md`
  F-01 to F-18), but no AT-SPI tree was ever read from a running shell.
- **Reproduction.** `pacman -Q orca` → not found.
- **Expected.** R-8.2: the session is usable with a screen reader; every control is announced with its name and role.
- **Actual.** Unknown.
- **Root cause.** Confirmed: never run.
- **Recommendation.** The owner installs Orca and does one pass over the main surfaces; an agent runs the AT-SPI inventory
  (`tests/visual/a11y-lib.sh`, `a11y-find.py`) on the nested session and makes it the A1 tool.
- **Regression risk.** None.
- **Validation.** An inventory with no unnamed focusable node, and the owner's Orca notes in `docs/testing/runs/`.

## GF-RQ-209: five performance gates have never produced a valid verdict

- **Category.** Potential risk (release process).
- **Component.** Gates P1, P3, P3s, R1, C1 (and Q3).
- **Severity.** P1 (CLAUDE.md § 6: "The public 1.0 ships only with lots 0 to 7 merged and D1a, D1b, D1c and every existing gate
  passing").
- **Evidence.** `05-PERFORMANCE-AUDIT.md` § 3: P1 never verified on the real session (and now unmeasurable with its command,
  GF-RQ-201); P3 never run `--real` (ADR-0006:116-118); P3s's desktop switch, Sprout and resize scenarios not written
  (`docs/testing/gates.md:13`); R1 never run on the unit; the C1 8 h soak never run (STATE:240); Q3 never run (STATE:237).
  `docs/testing/runs/` holds only D1a. Every older figure predates Hyprland 0.57.2, Omarchy 4.6 and rc14.
- **Reproduction.** `ls docs/testing/runs/`.
- **Expected.** A dated, archived PASS for each gate on the release candidate.
- **Actual.** None.
- **Root cause.** Confirmed: owner-run gates waiting for an rc14 install and a session with the display on.
- **Recommendation.** Install rc14 (owner), then run the plan of `05-PERFORMANCE-AUDIT.md` § 6 in one sitting, each run through
  `just gate NAME CMD` and `just gate-archive`.
- **Regression risk.** None.
- **Validation.** `docs/testing/runs/` holds a PASS for P1, P2, P3, P3s, P5, R1, C1 (8 h) and Q3 on rc14.

## GF-RQ-210: the `gate-frames` recipe says the Dock magnifies

- **Category.** Confirmed inconsistency (document drift).
- **Component.** `justfile:279`.
- **Severity.** P4.
- **Evidence.** `justfile:279`: "Gate P3: frames on time … while the Dock magnifies and the Overview and Apps open and close".
  CLAUDE.md § 3 forbids Dock magnification, "not even as an option"; `docs/testing/gates.md` says the Dock is swept by pointer.
- **Reproduction.** `grep -n magnif justfile`.
- **Expected.** The recipe's comment describes the current gate.
- **Actual.** It names a forbidden behaviour, and `just --list` shows it.
- **Root cause.** Confirmed: the comment was not updated with the direction change.
- **Recommendation.** "while the pointer sweeps the Dock".
- **Regression risk.** None.
- **Validation.** `grep -in magnif justfile` is empty.

---

# Stage 2 on screen (2026-12-14): the nested pass that was BLOCKED

The rows of stage 2 that needed the owner's panel on, run on 2026-12-14 from 01:48 with `eDP-1` reporting `dpmsStatus: true`
throughout (`onscreen/display-poll.log`, one read-only `hyprctl -j monitors` every 20 s). Tree: `docs/release-quality-onscreen`
(rc14 code, `79600358b`, plus the audit's documents); the plugin and every app built from those sources. Evidence paths are
relative to `.claude/integrator/evidence/release-quality/visual/onscreen/` in the main checkout unless they start with `docs/`.
Every capture is of the nested session's `GF-REF` output (1920 × 1080 device pixels), never of the owner's session.

## GF-RQ-300: in the Overview, no window has its title bar background

- **Category.** Confirmed defect.
- **Component.** Compositor plugin: the Overview's window transform (`compositor/src/Overview.cpp`) with the plugin's title bar
  (`compositor/src/Titlebar.cpp:1058-1112`).
- **Severity.** P1.
- **Evidence.**
  - `matrix/1-light-normal/overview.en.png`, `overview.fr.png`, `overview-desktops.en.png`, and the same at 1.25
    (`matrix/1.25-light-normal/overview.en.png`): where each window's title bar belongs, the wallpaper shows. The capsule
    floats white on the night sky, the title ("Terminal 3") is dark grey on near black, and the content's two top corners show
    the bar's corner fills as white wedges. `docs/release-quality/shots/onscreen-overview-titlebar-light-vs-dark.png` (light
    above, dark below, 2x).
  - Dark (`matrix/1-dark-normal/overview.en.png`, `matrix/1.25-dark-normal/overview.en.png`): sampled at (1150, 244-256) the band
    is `#02060A`, the wallpaper, not the bar's `#1F2722` (`compositor/src/core/ThemeTokens.hpp:11`). It passes for a bar only
    because the title is white and the rim outlines the window.
  - Outside the Overview the same windows have their bar (`matrix/1-light-normal/titlebar.en.png`, `appmenu.en.png`).
  - `docs/specs/overview.md:238` ("The decorations (titlebar, border, shadow) scale with the window") and `:363-365` ("The
    plugin's titlebar (32 px) and shadow are drawn around it, scaled").
- **Reproduction.** Nested session with the plugin (`compositor/build/grassfield-compositor.so`), four foot windows,
  `overview open` (`tests/visual/scenarios/overview.sh`), light appearance; scale 1 or 1.25.
- **Expected.** Each window in the Overview keeps its whole title bar, scaled with it.
- **Actual.** Only the capsule, the title text, the rim and the two corner fills are drawn; the bar's background is missing in
  both appearances, and glaring in light.
- **Root cause.** Hypothesis: the background is the one part of the bar drawn with a clip box
  (`addRect(bgBox…, clipBox…)`, `Titlebar.cpp:1112`); inside the Overview's sub-pass (`CTransformedWindowPassElement`, drawn
  into a work buffer, `docs/specs/overview.md:231-238`) that clip seems to remove it, while the unclipped corner fills
  (`Titlebar.cpp:1093-1094`) survive. Not confirmed in a debugger.
- **Recommendation.** Reproduce in the nested session and check the clip box against the sub-pass's framebuffer; then add a
  nested check that samples the bar band of a window in the Overview against the palette's background (the `overview` scenario
  already makes the capture).
- **Regression risk.** Medium: the bar is drawn every frame for every window; a change in the clip path touches the normal view.
- **Validation.** The `overview` scenario in light and dark at 1 and 1.25: the band over each window is the palette's
  background, no white wedges, the title readable.

## GF-RQ-301: the selected segment's label sits on half device pixels at 1.25

- **Category.** Confirmed defect.
- **Component.** `ui/Grassfield/Ui/SegmentedControl.qml:202-214` (every segmented control; seen in Settings › Appearance ›
  Material).
- **Severity.** P3.
- **Evidence.**
  - `matrix/1.25-light-normal/settings.en.png`, `audit-settings-*.en.png` and `matrix/1.25-dark-normal/settings.en.png`: the
    selected "Mist" reads "M st": the stems of "i" and "t" fall between two device columns and render as light grey;
    "Opaque" and "Light Mist" beside it are crisp. At scale 1 the same control is crisp. `docs/release-quality/shots/
    onscreen-segmented-label-1x-vs-1.25.png` (1x above, 1.25 below).
- **Reproduction.** Settings › Appearance at scale 1.25 (the owner's), light or dark.
- **Expected.** Text on the device-pixel grid at every scale (ADR-0073; the owner-reported 1.25 blur of rc1-16).
- **Actual.** One label of the control is half a device pixel off; its vertical strokes blur.
- **Root cause.** Hypothesis: the label is centred by `horizontalAlignment: Text.AlignHCenter` in a segment whose width is
  snapped (`:146`) but whose centring offset is not, so an odd difference in device pixels puts the glyph run on a half pixel.
- **Recommendation.** Place the label at a snapped x (`PixelGrid.snap((width - implicitWidth) / 2, pixelRatio)`) instead of
  centring inside the item; add the control to `tst_pixelgrid`.
- **Regression risk.** Low.
- **Validation.** The same capture at 1.25: the four letters as crisp as at 1; `tst_pixelgrid` at 1.25 covers a segmented control.

## GF-RQ-302: the visual scenarios are written for scale 1 and some no longer reach their target at any scale

- **Category.** Potential risk (test layer).
- **Component.** `tests/visual/scenarios/` (pointer coordinates, masks and checks in 1920 × 1080 logical pixels).
- **Severity.** P2.
- **Evidence.**
  - At every scale: `audit-menus.sh:12` clicks (690, 634) to open the Lock Screen pane; the pane at that row is now Displays
    (`matrix/1-light-normal/audit-lock-page.en.png`), so `audit-menu-settings` shows no combo popup. `audit-interact.sh:12`
    clicks (690, 314) for Wi-Fi and lands on Bluetooth (`audit-settings-wifi.en.png`); Back and Forward (`:15`, `:18`) miss the
    buttons. Both scripts were last aligned on 2026-10-26 (`ed449d881`).
  - At 1.25 and 1.5 (logical output 1536 × 864, 1280 × 720): `notificationcenter.sh:8` clicks (1850, 12), off the logical
    output, so the capture shows the banners, not the Feed (`matrix/1.25-light-normal/notificationcenter.en.png`);
    `controlcenter-detail.sh:9` misses the Wi-Fi tile; the masks of `files.sh:10` and `lock.sh:10` are device rectangles of the
    1x layout and black out the file grid and the "d" of the dev line instead of the path and the caret
    (`matrix/1.25-light-normal/files.en.png`, `lock.en.png`); `ongoing-capsule.sh:18` requires `.x + .w >= 1900` or an exact
    `.x == .itemX` and fails at 1.25 (`x` 1213.6 against `itemX` 1214; `matrix/1.25-light-normal/logs/log-ongoing-capsule.en.txt`),
    so no capsule capture exists above scale 1. Worse, at 1.25 and 1.5 the Back and Forward clicks of `audit-interact.sh`
    land on the Appearance chooser of the pane that is open and switch the appearance: the dark run's
    `audit-settings-forward` and `audit-settings-hover` show a light Settings (`matrix/1.25-dark-normal/`,
    `matrix/1.5-dark-normal/`), the light run's a dark one (`matrix/1.5-light-normal/`).
- **Reproduction.** `tests/visual/matrix.sh --scales 1.25 --appearances light --transparency normal` and look at the named shots.
- **Expected.** A scenario either reaches the state it names at every scale the matrix runs, or the matrix does not run it there.
- **Actual.** At 1, three captures show another state than their name; at 1.25 and 1.5, five more do, and one scenario fails.
  With baselines approved from these (GF-RQ-001), the wrong states would become the reference.
- **Root cause.** Confirmed: coordinates, masks and bounds are literal 1x values; Settings' sidebar gained rows since October.
- **Recommendation.** Drive the scenarios by IPC or by item geometry read from the shell (the `dock centre` and `capsuleState`
  pattern), express masks in logical pixels scaled by the output's scale, and compare `x` to `itemX` within half a device pixel.
- **Regression risk.** None in the product.
- **Validation.** The matrix at 1, 1.25 and 1.5: every capture shows its named state (reviewed), `ongoing-capsule` passes.

## GF-RQ-303: the visual captures follow the real time of day, not the frozen clock

- **Category.** Potential risk (test layer).
- **Component.** `shell/services/DayPhase.qml:31-46` with `tests/visual/lib.sh` (`vs_reset`).
- **Severity.** P3.
- **Evidence.**
  - Every capture of this pass (01:48 to the end of the run) shows the night artwork while the bar shows "9:41 AM", the frozen
    clock (`matrix/1-light-normal/menubar.en.png`).
  - `DayPhase.qml:35` computes the phase from `Date.now()`; `shell/services/FixedTime.qml:7-14` freezes "every clock" for
    the tests, but the phase does not use it. `Wallpaper.qml:156-160` has a dev hook (`wallpaper phase`); `lib.sh` never calls it.
- **Reproduction.** Run any scenario before dawn and after it; compare the backgrounds.
- **Expected.** The determinism contract (`lib.sh:3-6`): fixed time, fixed wallpaper.
- **Actual.** The artwork, the menu bar's text colour over it and the Mist's tint change with the hour of the run; baselines
  approved in the day would fail at night.
- **Root cause.** Confirmed in the code.
- **Recommendation.** `vs_reset` sets `vs_ipc wallpaper phase day` (or derives the phase from `GRASSFIELD_FIXED_TIME`); keep
  one night capture on purpose.
- **Regression risk.** None in the product.
- **Validation.** Two runs at different hours give the same `menubar` capture within the determinism limit.

## GF-RQ-304: a token source names an Apple product, and the provenance test cannot see it

- **Category.** Confirmed inconsistency.
- **Component.** `ui/tokens/tokens.json:990` (`settings.aboutWindowLabelColumn`); `tests/visual/test_token_provenance.py:28`.
- **Severity.** P3.
- **Evidence.**
  - `tokens.json:990`: "…the values start a spacing.sm after it (the mockup; About This Mac's two columns)".
  - CLAUDE.md § 3 (no Apple product name in a new identifier; no token whose source cites macOS) and cahier R-5.1.2.
  - `test_token_provenance.py:28`: `CITES_REFERENCE` matches macOS, Apple, Finder and others, not "Mac" alone, so the ratchet
    reports zero. Two more sources use Apple feature names for Grassfield things: `tokens.json:567` ("a Control Center
    appearance choice") and `:1644` ("Control Center slider"); `tests/ci/ui_names.py:46-49` already treats "Mac" as a
    whole-word name.
- **Reproduction.** `grep -nP '(?<!\w)Mac(?!\w)|Control Center' ui/tokens/tokens.json`.
- **Expected.** Sources cite Grassfield decisions and use the design system's words (§ 13: Quick Settings).
- **Actual.** One source cites an Apple window as its reason; two name Apple's panel.
- **Root cause.** Confirmed: the provenance pattern misses the bare word; the sources predate the direction change.
- **Recommendation.** Rewrite the three sources (cite ADR-0040 ID-19 and the mockup only; "Quick Settings"); add `\bMac\b`
  (case-sensitive, as in `ui_names.py`) and "Control Center" to `CITES_REFERENCE`.
- **Regression risk.** None.
- **Validation.** `python3 -I tests/visual/test_token_provenance.py` passes with the wider pattern.

## GF-RQ-305: Memos' first memo cuts its own welcome text at the default size

- **Category.** Confirmed defect.
- **Component.** `apps/memos/qml/MemoWindow.qml:452-461` (the first memo's `StateMessage`) with `ui/tokens/tokens.json`
  `memos.windowWidth` 240 and `memos.windowHeight` 200.
- **Severity.** P2.
- **Evidence.** `extras/1.25-light-en/x-app-memos.en.png` (taken at 03:41:08, display on):
  "Type here. Memos keeps what you write." wraps to two lines and the second ("you write.") is cut by the paper's bottom edge,
  under the resize grip. `docs/release-quality/shots/onscreen-memos-first-memo-clipped-1.25.png` (2x).
- **Reproduction.** A fresh Memos state (`.dev/state` empty), `grassfield-memos` through `scripts/dev/isolated.sh`, scale 1.25
  (the logical size is the same at every scale, so 1 is expected to show it too; not captured).
- **Expected.** `docs/design-system.md` § 16.1: no clipped text; the first-run message is read whole. French is about 30 %
  longer.
- **Actual.** The scene, the title and one line fit in 240 × 200; the last line does not.
- **Root cause.** Confirmed by the geometry: the `StateMessage` fills the writing area (`anchors.fill: flick`) and is clipped by
  it; its scene plus title plus a two-line detail is taller than the area left under the capsule at the default size.
- **Recommendation.** Let the first memo open taller (a first-memo height token), or use `StateMessage`'s compact form (no
  scene) when the area is shorter than its implicit height; check French.
- **Regression risk.** Low.
- **Validation.** First launch at 1 and 1.25, English and French: the whole sentence shows.

## Status of the stage-2 findings on screen

- **GF-RQ-002** (two accent fills in dark): **partly confirmed.** On screen the dark controls use the selection fill `#2F804B`
  with white: the Apps "All" chip (`matrix/1-dark-normal/apps.en.png`), the Quick Settings Wi-Fi tile
  (`controlcenter.en.png`), the Settings sidebar selection (`audit-settings-hover.en.png`), each sampled. The other side, a menu
  row highlighted in `accent` `#52AE71`, was not captured with the display on (the hover capture,
  `extras/1.25-light-en/invalid-display-off/x-menu-system-hover.en.png`, was taken after the panel went off and is invalid).
- **GF-RQ-003** (Wi-Fi sheet title, R12): **not tested on screen.** No scripted route puts a NetworkManager secret request on the
  nested bus; the finding rests on the offscreen harness.
- **GF-RQ-004** (off switch in light): **confirmed on a Mist surface, not yet on a window.** The Feed's Calm switch, off, light
  (`matrix/1-light-normal/notificationcenter.en.png`, sampled): track `#AFB3B1` on the head's plate `#C2C7C3`, 1.25:1; the white
  knob on the track, 2.2:1. The Settings panes with off switches on the window ground were captured after the panel went off
  (invalid), so the window case stays offscreen-only.

# Live measurements on rc14 (`11-LIVE-MEASUREMENTS-RC14.md`)

Evidence paths starting with `logs/` or `tools/` are relative to `.claude/integrator/evidence/release-quality/live-rc14/` in the
main checkout. Every live number was taken read-only on the owner's session running **1.0.0rc14-1** with the panel **on**,
Omarchy 4.6.1-1, Hyprland 0.57.2-12.1, kernel 7.3.6-17-omarchy, 2026-12-14 from 01:20 (boot) to 01:45; the conditions of each
number (in use or input-quiet, load) are in `11` § 1.

## GF-RQ-400: the first login after every update compiles the shell's QML at start

- **Category.** Potential risk (its share of the start is not yet measured).
- **Component.** Session start (P5): the two Quickshell processes' QML load; Quickshell's compilation cache
  (`~/.cache/quickshell/qmlcache`).
- **Severity.** P2 (P5 already fails, GF-RQ-200; this cost comes back with every release a person installs).
- **Evidence.**
  - `scripts/gates/session-start.sh --boots 1`, bare, exit 1: 18.05 s on rc14's first login (`logs/p5-boots1.log`); phases
    (`logs/p5-phases.log`): shell launch 01:20:21.51 → "Configuration Loaded" 01:20:30.64, **9.13 s** (rc11: 3.85-7.94 s); the
    security process 4.91 s.
  - The rc14 shell had never run before this login: no "Launching config" between the install (00:52, `/var/log/pacman.log`)
    and the shutdown (01:18:55) in boot -1's journal.
  - `find ~/.cache/quickshell/qmlcache -newermt '2026-12-14 01:20:00'`: **341 files** (80 `.jsc`, 261 `.qmlc`, 6.1 MB), written
    01:20:22.96 to 01:20:29.44, inside both processes' load.
  - The cache is keyed on the source files; each update of `grassfield-desktop` changes them under `/usr/share/grassfield/shell`.
- **Reproduction.** After an update, log in; `find ~/.cache/quickshell/qmlcache -newer /var/log/pacman.log | wc -l` and
  `scripts/gates/session-start.sh --boots 1`. Then log in again and compare.
- **Expected.** The first session after an update starts about as fast as the next ones; P5 ≤ 2 s.
- **Actual.** 18.05 s, the slowest start recorded on this machine; the warm-cache rc14 start is not measured.
- **Root cause.** Confirmed: the cache was cold and was filled during the start. Hypothesis: compilation is most of the 9.13 s
  (the first boot on a new kernel, with a cold page cache, also contributes).
- **Recommendation.** First measure a second rc14 login (owner) to size the compilation share. If it is large: compile the
  shell ahead of time at package build (`qmlcachegen` output shipped beside the files, if Quickshell 0.3 loads it; to be
  verified against the installed Quickshell), or warm the cache once after an update, out of the login path (a user unit that
  loads the shell offscreen when the person is idle; needs an ADR: it adds a service).
- **Regression risk.** Low for the measurement; medium for a warm-up unit (start order, CPU after an update).
- **Validation.** On the first login after an update, the QML phase is within 1 s of a warm login's; P5 measured on both.

## GF-RQ-401: the first minutes after login cost about 1 % of a core and 53 s of children's CPU

- **Category.** Potential risk.
- **Component.** The UI shell after "usable"; gates P1 and P5 (neither window sees it).
- **Severity.** P3.
- **Evidence.**
  - `logs/samples.jsonl` (15 s intervals, input-quiet, before the owner's Settings window): 01:23:45 to 01:26:01, the session 3.5
    to 6 minutes old, the shell at 0.80-1.73 % per interval, **1.01 %** mean; from 01:26:46, outside input bursts, 0.20-0.33 %.
  - The shell's reaped children: `cticks` **5,315 (53.2 s)** at 01:23:30, three minutes after the shell started; +5.8 s by
    01:35. Only `inotifywait`, `gio monitor`, `rfkill event` and the clipboard helper are long-lived children (`ps --ppid 1424`).
  - P1 counts `utime + stime` of the process only (`scripts/gates/idle-cpu.sh`), P5 stops at "usable": the children's CPU and
    the first minutes are outside both.
- **Reproduction.** Bare, right after a login: `python3 -I tools/sample.py OUT 900 15 <shell>=shell`, and
  `awk '{print $16+$17}' /proc/<shell>/stat` (children's ticks) every minute.
- **Expected.** The session settles to its idle cost soon after it is usable, and its start-up work is visible to a gate.
- **Actual.** About six minutes near 1 %, and 53 s of CPU in short-lived children in the first three.
- **Root cause.** Not established (no tracing in a read-only stage). Hypotheses: the start's scans (applications, icons, the
  wallpaper's tone analysis logged five times between 01:20:32 and 01:20:37, fonts), each as a child process.
- **Recommendation.** Identify the children on the nested session after a cold start (`strace -f -e trace=execve` or process
  accounting on the nested shell), then defer or bound them; make P1's protocol start no earlier than 15 minutes after login,
  and count children's CPU in the P1 report.
- **Regression risk.** Low.
- **Validation.** The shell's children use under 5 s of CPU in the first 5 minutes after login; P1's report lists the
  children's CPU.

## GF-RQ-402: the Chromium stand-in edits `Default`, not the profile Chromium opens

- **Category.** Confirmed defect (the code against P9c: "sets that pref back to true in the profile it opens").
- **Component.** `packaging/session-bin/chromium` (Q-43); `docs/specs/compositor.md` P9c.
- **Severity.** P2 (one set of controls stays, in the plugin's capsule above the tab strip; Q-43's form is not reached for
  anyone whose last-used profile is not `Default`).
- **Evidence.**
  - `packaging/session-bin/chromium:55-70`: the profile is `--profile-directory` when given, else `Default`; `Local State` is
    never read.
  - Chromium opens `Local State`'s `profile.last_used` when no profile is named. The owner's (read-only, `jq`):
    `profile.last_used` names a second profile, not `Default`; two profiles in `profiles_order`.
  - The last-used profile's `Preferences`: `browser.custom_chrome_frame` false, a user colour theme
    (`extensions.theme.id` `user_color_theme_id`). `Default/Preferences`: `custom_chrome_frame` false, theme id "".
  - `~/.config/chromium-flags.conf` names no profile; `chromium.desktop` runs `chromium %U` through the stand-in
    (`/usr/lib/grassfield/session-bin` second in the session's `PATH`, `/proc/1424/environ`).
- **Reproduction.** A user data dir with two profiles whose `Local State` names the second as last used, both with
  `custom_chrome_frame` false; run the stand-in with a stub browser (`GRASSFIELD_BROWSER_REAL`, dev run) and read both files.
- **Expected.** The profile that opens gets the frame (P9c, Q-43).
- **Actual.** `Default` gets it; the profile that opens keeps the system title bar (from the code; NOT TESTED on screen).
- **Root cause.** Confirmed in the code.
- **Recommendation.** Read `profile.last_used` from `Local State` (with `jq`, the same file checks) when no profile flag is
  given, and fall back to `Default`; add the two-profile case to `tests/shell/browser_session.sh`. Decide with GF-RQ-100 what a
  profile with a chosen colour theme gets (the owner's case).
- **Regression risk.** Low (the same rewrite, one more file read).
- **Validation.** `tests/shell/browser_session.sh` two-profile case; on screen, the owner's Chromium from the Dock shows the
  capsule where Q-43 puts it.

## GF-RQ-403: `PopupKinds.js` logs "used before its declaration" at every start, and no check sees it

- **Category.** Confirmed inconsistency (Q1/Q2 report zero warnings; the shipped shell logs one).
- **Component.** `shell/services/PopupKinds.js`; `tests/ci/qml_warnings.py`.
- **Severity.** P4.
- **Evidence.**
  - Journal, boot 0, both units: `WARN qt.qml.usedbeforedeclared: file:///usr/share/grassfield/shell/services/PopupKinds.js:55:31
    Variable "dialogs" is used before its declaration at 60:7.` (shell) and the same as `qs:@/qs/services/PopupKinds.js` (security).
  - `shell/services/PopupKinds.js:54-60`: `sprouts()` reads `const dialogs`, declared six lines below.
  - `tests/ci/qml_warnings.py` looks only for TypeError, ReferenceError, binding loops, failed assignments and "is not a
    function/constructor"; `journalctl --user -b 0 _COMM=qs -o cat | python3 -I tests/ci/qml_warnings.py` exits 0.
- **Reproduction.** Start the shell; `journalctl --user -b 0 | grep usedbeforedeclared`.
- **Expected.** No QML warning from product files at start.
- **Actual.** One per Quickshell process per start. Harmless at run time (the function runs after the module is evaluated).
- **Root cause.** Confirmed.
- **Recommendation.** Move `dialogs` above `sprouts()`; add `usedbeforedeclared` to `qml_warnings.py`'s failures.
- **Regression risk.** None.
- **Validation.** No `usedbeforedeclared` line after a start; `qml_warnings.py --selftest` covers it.

## GF-RQ-404: the security process logs "Created graphical object was not placed in the graphics scene" for `LockStills` (R12)

- **Category.** Potential risk (R12: recorded only; the dedicated security review decides).
- **Component.** `shell/security/lock/LockStills.qml`, `Lock.qml`'s run-time creation.
- **Severity.** P4.
- **Evidence.** Journal 01:20:25.19, `qs[1406]`: `WARN scene: QML LockStills at @security/lock/LockStills.qml[10:1]: Created
  graphical object was not placed in the graphics scene.` `LockStills.qml:6-9`: `Lock.qml` creates it at run time with
  `Qt.createComponent`, by design, so that a failing file costs only the backdrop. Its root is an `Item` with no visual parent.
  A second warning of the same process, when the idle lock engaged at 01:44:24: `WARN: ShaderEffect: 'source' does not have a
  matching property` (the line names no file; one of the lock surfaces' effects, not identified in this read-only stage).
- **Reproduction.** Start the security unit; `journalctl --user -b 0 _SYSTEMD_USER_UNIT=grassfield-security.service | grep LockStills`.
- **Expected.** No warning, or a written reason why the object has no visual parent.
- **Actual.** One warning per start. No effect on the lock was observed (the lock was not engaged in this stage: NOT TESTED).
- **Root cause.** Hypothesis: `createObject` with a non-visual parent (or none) for an `Item`; Qt warns when an `Item` is created
  outside a scene. Whether the stills still decode and are found by the surfaces is unaffected by the warning itself.
- **Recommendation.** For the security review: make the root a `QtObject` if nothing in it is drawn, or create it with a visual
  parent; any change goes through R12.
- **Regression risk.** Low, but R12 path.
- **Validation.** No warning at start; the lock tests that load `LockStills` (`tests/security/tst_lockbackdrop.qml`, `tst_lockmist.qml`) pass; the security review signs it.

## GF-RQ-405: Omarchy 4.6.1 is installed; no drift lock and no allowlist release names any 4.6 tree

- **Category.** Confirmed inconsistency (extends GF-RQ-105).
- **Component.** `docs/upstream/` (drift locks), `scripts/dev/upstream-drift.sh`, `packaging/pacman/omarchy-migrations.allow`.
- **Severity.** P3.
- **Evidence.**
  - `pacman -Q omarchy omarchy-settings`: 4.6.1-1; newest migration 1796627673 (432 files).
  - `scripts/dev/upstream-drift.sh`, read-only check, exit 1: "no lock names this Omarchy tree (newest migration 1796627673)"
    (`logs/upstream-drift.log`); with `--lock docs/upstream/omarchy-4.5.0.lock`, exit 1, most of the 62 pinned files changed
    since 4.5.0 (`logs/upstream-drift-vs-4.5.0.log`): the 4.5 → 4.6 review is still owed.
  - The cached packages 4.6.0-1 and 4.6.1-1 (`omarchy`, `omarchy-settings`), extracted to a scratch folder and compared: **none
    of the 62 pinned files changed**; the changes are 9 new and 3 changed hardware migrations, previews and icons, the uwsm
    environment (`HYPRLAND_EGL_NO_MODIFIERS` on AMD GFX6-8), lid bindings for `gpio-keys` (aarch64), `games.lua`, the menu's
    `important` flag and `os-release` (`11` § 7).
  - `omarchy-migrations.allow` lists releases 4.0.6-1 and 4.5.0-3 only: on 4.6.x Software Update runs no migration unattended
    (the closed default: Omarchy's terminal).
- **Reproduction.** `scripts/dev/upstream-drift.sh; echo $?`.
- **Expected.** The installed, supported Omarchy has a reviewed lock (`upstream-drift.sh` header) and an allowlist release.
- **Actual.** Neither, for 4.6.0 or 4.6.1; `just check` fails on this machine since 4.6.0.
- **Root cause.** Confirmed: the 4.6 review was not done (rc12 to rc14 notes).
- **Recommendation.** Review 4.5.0 → 4.6.1 against the files the 4.5.0 lock names (4.6.1 adds nothing to that review), write
  `docs/upstream/omarchy-4.6.1.lock`, regenerate the allowlist for 4.6.1-1 (`scripts/dev/omarchy-migrations-allow.py --tree /`),
  and say in `docs/compat.md` whether 4.6.0 is supported too (a lock of its own, newest migration of 4.6.0). The lock, idle and
  polkit sources are among the changed files: R12.
- **Regression risk.** None for the documents; the allowlist is an R12 path.
- **Validation.** `scripts/dev/upstream-drift.sh --require` exit 0 on 4.6.1; `tests/shell/omarchy_migrations_allow.sh` passes.

## Notes on stage 3 and 4 findings after the rc14 live measurements

These notes add to the entries above; the entries themselves are not rewritten.

- **GF-RQ-200 (P5).** Still FAIL on rc14: 18.05 s on rc14's first login (2026-12-14 01:20), QML phase 9.13 s with a cold
  compilation cache (GF-RQ-400); median of the last two logins 14.97 s. A warm-cache rc14 login is still needed.
- **GF-RQ-201 (P1 tooling).** Unchanged on rc14: `idle-cpu.sh --real --seconds 30 --interval 10` exit 2; `pgrep -x
  grassfield-menu-bridge` matches nothing (`/proc/1391/comm` is `grassfield-menu`); `rss.sh --real` still prints no bridge line.
  The `--pid … --real-session` form works (two 600 s runs, exit 1 each, `11` § 4).
- **GF-RQ-204 (P2, several outputs).** One output on rc14: `rss.sh --real --baseline-mb 458 --samples 6 --interval 10` exit 0,
  500 MB (shell 334, security 166), display on, in use, session 7 min old: PASS, 13 MB below rc11; the security process 37 MB
  smaller. Locked (the session's own idle lock, dpms off): 524 MB (security 190), PASS. Several outputs still NOT TESTED.
- **GF-RQ-100 (Chromium).** The Q-43 rewrite is rc14-only and has not run on the owner's machine (Chromium not started since
  the install); both profiles say `custom_chrome_frame` false. It would edit `Default`, not the profile the owner uses
  (GF-RQ-402), and that profile has a chosen colour theme, which option (a) does not cover.
