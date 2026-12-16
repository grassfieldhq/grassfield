# Grassfield 1.0 release-quality audit: 08, release-quality roadmap

**Interim, 2026-12-14.** This is the corrective plan for the 39 findings of `07-FINDINGS-REGISTER.md`, for the gates, and for the
measurements still owed. The summary is in `01-EXECUTIVE-SUMMARY.md`. Section 9 lists what the final version still needs.

- **Base.** The audited code is `79600358b` (rc14). `main` is now at `410b321b2`: PR #97 (the Users pane) and its sidebar fix,
  `9bb009d0e`, are merged; `01` § 2.1 explains. The host runs rc14 with Omarchy 4.6.1.
- **Limits on every item.** No new feature and no redesign. Highland Mist, the palette, Inter and Fraunces, the Dock forms,
  Sprout and Repli stay as they are. No item is justified by another system's behaviour: each cites the cahier, the design
  system, an ADR or a gate.
- **Order.** Items are ranked by:
  - release relevance: a gate or a cahier rule;
  - stability and performance;
  - user impact and frequency;
  - visual prominence;
  - technical risk.

  Stability and performance come before cosmetics.
- **Columns.**
  - *Owner decision*: "yes" names the decision, which is listed in § 6.
  - *R12*: the change goes to the dedicated security review before it merges.

---

## 1. Summary

| Class | Items | Findings covered |
|---|---|---|
| Mandatory corrections (§ 3.1) | 9 (M-01 to M-09) | [GF-RQ-100](07-FINDINGS-REGISTER.md#gf-rq-100-an-existing-chromium-profile-gets-its-own-frame-with-chromiums-classic-controls-not-the-capsule), [GF-RQ-105](07-FINDINGS-REGISTER.md#gf-rq-105-omarchy-46s-qtengine-and-folio-are-unrecorded-gtk3-is-omarchys-value-is-no-longer-true) (documents), [GF-RQ-200](07-FINDINGS-REGISTER.md#gf-rq-200-p5-fails-on-the-real-journal-1165-to-1670-s-against-2-s), [GF-RQ-201](07-FINDINGS-REGISTER.md#gf-rq-201-just-gate-idle---real-cannot-find-the-installed-shell-or-the-menu-bridge), [GF-RQ-202](07-FINDINGS-REGISTER.md#gf-rq-202-p1-leaves-out-the-security-process-which-idles-above-the-ui) (gate scope), [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict) (P3s), [GF-RQ-300](07-FINDINGS-REGISTER.md#gf-rq-300-in-the-overview-no-window-has-its-title-bar-background), [GF-RQ-304](07-FINDINGS-REGISTER.md#gf-rq-304-a-token-source-names-an-apple-product-and-the-provenance-test-cannot-see-it), [GF-RQ-305](07-FINDINGS-REGISTER.md#gf-rq-305-memos-first-memo-cuts-its-own-welcome-text-at-the-default-size), [GF-RQ-400](07-FINDINGS-REGISTER.md#gf-rq-400-the-first-login-after-every-update-compiles-the-shells-qml-at-start), [GF-RQ-401](07-FINDINGS-REGISTER.md#gf-rq-401-the-first-minutes-after-login-cost-about-1--of-a-core-and-53-s-of-childrens-cpu) (protocol), [GF-RQ-402](07-FINDINGS-REGISTER.md#gf-rq-402-the-chromium-stand-in-edits-default-not-the-profile-chromium-opens), [GF-RQ-405](07-FINDINGS-REGISTER.md#gf-rq-405-omarchy-461-is-installed-no-drift-lock-and-no-allowlist-release-names-any-46-tree) |
| Mandatory gate and measurement work (§ 3.2) | 6 (M-10 to M-15) | [GF-RQ-101](07-FINDINGS-REGISTER.md#gf-rq-101-the-portal-chain-of-third-party-theming-has-never-run-on-hyprland), [GF-RQ-102](07-FINDINGS-REGISTER.md#gf-rq-102-one-title-bar-for-gtk-4-and-libadwaita-apps-outside-s1b-is-untested-and-s1b-names-apps-omarchy-46-does-not-ship) (measurement), [GF-RQ-203](07-FINDINGS-REGISTER.md#gf-rq-203-one-gui-thread-renders-every-shell-surface-and-a-321-ms-step-is-still-on-it) and [GF-RQ-204](07-FINDINGS-REGISTER.md#gf-rq-204-memory-with-several-outputs-is-over-budget-on-the-proxy-and-never-measured-on-hardware) (measurement), [GF-RQ-207](07-FINDINGS-REGISTER.md#gf-rq-207-hardware-coverage-is-one-intel-laptop-and-one-software-rendered-vm), [GF-RQ-208](07-FINDINGS-REGISTER.md#gf-rq-208-the-screen-reader-has-never-been-run-and-a1-has-no-tool), [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict); D1b, D1c |
| High-value improvements (§ 3.3) | 14 (H-01 to H-14) | [GF-RQ-001](07-FINDINGS-REGISTER.md#gf-rq-001-no-approved-baseline-and-no-on-screen-pass-at-15-or-175), [GF-RQ-003](07-FINDINGS-REGISTER.md#gf-rq-003-the-wi-fi-password-sheet-loses-the-security-type-behind-a-long-network-name-r12), [GF-RQ-004](07-FINDINGS-REGISTER.md#gf-rq-004-the-off-switch-is-nearly-invisible-in-the-light-appearance), [GF-RQ-005](07-FINDINGS-REGISTER.md#gf-rq-005-whats-new-title-fraunces-in-the-cahier-inter-in-the-design-system-and-the-code), [GF-RQ-006](07-FINDINGS-REGISTER.md#gf-rq-006-offscreen-tests-never-draw-a-symbol-a-check-mark-or-the-grain), [GF-RQ-102](07-FINDINGS-REGISTER.md#gf-rq-102-one-title-bar-for-gtk-4-and-libadwaita-apps-outside-s1b-is-untested-and-s1b-names-apps-omarchy-46-does-not-ship), [GF-RQ-103](07-FINDINGS-REGISTER.md#gf-rq-103-thin-marks-of-the-light-yellow-and-green-accents-at-1911-and-2331-in-gtk-and-libadwaita), [GF-RQ-104](07-FINDINGS-REGISTER.md#gf-rq-104-increase-contrast-does-not-reach-qt-widgets-apps-palette), [GF-RQ-106](07-FINDINGS-REGISTER.md#gf-rq-106-the-finish-standard-claims-qt-5-and-firefox-there-is-no-mechanism-and-no-written-limit), [GF-RQ-108](07-FINDINGS-REGISTER.md#gf-rq-108-three-stale-statements-about-the-installed-toolkits), [GF-RQ-203](07-FINDINGS-REGISTER.md#gf-rq-203-one-gui-thread-renders-every-shell-surface-and-a-321-ms-step-is-still-on-it), [GF-RQ-204](07-FINDINGS-REGISTER.md#gf-rq-204-memory-with-several-outputs-is-over-budget-on-the-proxy-and-never-measured-on-hardware), [GF-RQ-301](07-FINDINGS-REGISTER.md#gf-rq-301-the-selected-segments-label-sits-on-half-device-pixels-at-125), [GF-RQ-302](07-FINDINGS-REGISTER.md#gf-rq-302-the-visual-scenarios-are-written-for-scale-1-and-some-no-longer-reach-their-target-at-any-scale), [GF-RQ-303](07-FINDINGS-REGISTER.md#gf-rq-303-the-visual-captures-follow-the-real-time-of-day-not-the-frozen-clock), [GF-RQ-401](07-FINDINGS-REGISTER.md#gf-rq-401-the-first-minutes-after-login-cost-about-1--of-a-core-and-53-s-of-childrens-cpu) |
| Optional polish (§ 3.4) | 6 (O-01 to O-06) | [GF-RQ-002](07-FINDINGS-REGISTER.md#gf-rq-002-two-accent-fills-in-the-dark-appearance), [GF-RQ-007](07-FINDINGS-REGISTER.md#gf-rq-007-design-system--163-still-lists-the-16-px-tab-close-target), [GF-RQ-105](07-FINDINGS-REGISTER.md#gf-rq-105-omarchy-46s-qtengine-and-folio-are-unrecorded-gtk3-is-omarchys-value-is-no-longer-true) (fallback choice), [GF-RQ-107](07-FINDINGS-REGISTER.md#gf-rq-107-the-libadwaita-sheets-accent_color-is-unused-by-libadwaita-110), [GF-RQ-210](07-FINDINGS-REGISTER.md#gf-rq-210-the-gate-frames-recipe-says-the-dock-magnifies), [GF-RQ-403](07-FINDINGS-REGISTER.md#gf-rq-403-popupkindsjs-logs-used-before-its-declaration-at-every-start-and-no-check-sees-it), [GF-RQ-404](07-FINDINGS-REGISTER.md#gf-rq-404-the-security-process-logs-created-graphical-object-was-not-placed-in-the-graphics-scene-for-lockstills-r12) |
| Defer until after 1.0 (§ 3.5) | 7 (D-01 to D-07) | [GF-RQ-106](07-FINDINGS-REGISTER.md#gf-rq-106-the-finish-standard-claims-qt-5-and-firefox-there-is-no-mechanism-and-no-written-limit) (Qt 5 mechanism), [GF-RQ-202](07-FINDINGS-REGISTER.md#gf-rq-202-p1-leaves-out-the-security-process-which-idles-above-the-ui) (timers), [GF-RQ-203](07-FINDINGS-REGISTER.md#gf-rq-203-one-gui-thread-renders-every-shell-surface-and-a-321-ms-step-is-still-on-it) (render loop), [GF-RQ-205](07-FINDINGS-REGISTER.md#gf-rq-205-desktop-icons-are-not-bounded), [GF-RQ-206](07-FINDINGS-REGISTER.md#gf-rq-206-the-plugins-per-frame-costs-are-not-measured-elided-titles-plateaus), [GF-RQ-207](07-FINDINGS-REGISTER.md#gf-rq-207-hardware-coverage-is-one-intel-laptop-and-one-software-rendered-vm) (the rest), [GF-RQ-400](07-FINDINGS-REGISTER.md#gf-rq-400-the-first-login-after-every-update-compiles-the-shells-qml-at-start) (a warm-up service) |

**15 mandatory items**: 9 corrections and 6 pieces of gate or measurement work. Some findings appear in two classes, one for
each part; the "Findings covered" column says which part.

**Escalation rule.** A high-value or deferred item becomes mandatory when a measurement in § 4 shows that it fails a gate. For
example, H-08 becomes mandatory if P3 fails because of the app-list rebuild, and H-09 if P2 fails with two outputs.

## 2. The 1.0 gates

Status at the date of this version. "Pass" means its own tool passed under the gate's conditions. "No verdict" means a run
happened but under the wrong conditions, or the tool could not run. "Not run" means there is no run at all.

| Gate | Threshold | Status | Evidence | Next step |
|---|---|---|---|---|
| D1a | chromatic tokens ΔE ≥ 9, identity ≥ 20, no source citing macOS | **Pass, with a hole** | `docs/testing/runs/20261203T005853Z-d1a.md` (exit 0); re-run in stage 2 at `79600358b` (V-01: 278 tokens, 0 under floor, identity 20.5-23.7). One source names an Apple product, and the provenance pattern misses it ([GF-RQ-304](07-FINDINGS-REGISTER.md#gf-rq-304-a-token-source-names-an-apple-product-and-the-provenance-test-cannot-see-it)) | M-08 |
| D1b | 7 of 8 say "not a Mac" in 3 s; 6 of 8 recognise Grassfield in 5 s | **Not run** | no report in `docs/testing/runs/`; rc14 notes: "Still before the public 1.0" | M-14 |
| D1c | legal review of the new direction | **Not run** | `docs/legal/d1c-review-packet.md` exists; no result. PR #98's new mark is not in it | M-15 |
| A2 | 4.5:1 text, 3:1 glyphs and rings | **Pass (its tool), with gaps outside its roles** | V-01, `just check-contrast` exit 0. Outside the tested roles: the off switch at 1.25-1.3:1 ([GF-RQ-004](07-FINDINGS-REGISTER.md#gf-rq-004-the-off-switch-is-nearly-invisible-in-the-light-appearance)); GTK thin marks at 1.91:1 and 2.33:1 ([GF-RQ-103](07-FINDINGS-REGISTER.md#gf-rq-103-thin-marks-of-the-light-yellow-and-green-accents-at-1911-and-2331-in-gtk-and-libadwaita), a pinned exception). Live A2 on worst-case wallpapers NOT TESTED (V-38) | H-04, H-05; § 4 row 10 |
| P1 | idle CPU ≤ baseline + 0.5 pt, 600 s, real session | **No verdict** | `--real` exits 2 ([GF-RQ-201](07-FINDINGS-REGISTER.md#gf-rq-201-just-gate-idle---real-cannot-find-the-installed-shell-or-the-menu-bridge), L-05). Two `--pid` runs on rc14: 0.864 % and 0.688 % (L-06, L-08), "failed as run, not a verdict" (input, another agent's build). Proxy: 0.249 % shell + bridge in the quietest 241 s (L-10) | M-04, then M-10 |
| P2 | ≤ 458 + 150 = 608 MB, shell + security | **Pass on one output; multi-output not run** | rc14: 500 MB (in use, display on) and 524 MB (locked) (L-03, L-04). Proxy with three outputs: 790-824 MB ([GF-RQ-204](07-FINDINGS-REGISTER.md#gf-rq-204-memory-with-several-outputs-is-over-budget-on-the-proxy-and-never-measured-on-hardware)). The plan's preconditions (interactions, then 10 min idle) were not arranged | M-10 |
| P3 | ≥ 95 % of frames within 1.2 periods, real session | **Not run** | never `--real` (ADR-0006:116-118). Last nested run, 2026-10-24: Overview close 41.9-82.1 % FAIL (prior claim) | M-10 |
| P3s | ≥ 99 % on the Overview, desktop switch, Sprout, resize | **Not run** | three of the four scenarios are not written (`docs/testing/gates.md:13`) | M-09, then M-10 |
| P5 | session to usable ≤ 2 s | **Fail** | rc14: 18.05 s (L-01, cold QML cache). rc11: 11.65-16.70 s, median 13.83 s (D-01) | M-02, M-03, then M-10 |
| C1 | RSS slope ≤ 10 MB/h, 8 h soak | **Not run** | the 8 h run has never been done. Shorter soaks (prior claims): 1,260 s and 900 s PASS; one FAIL under load 31 (2026-11-09). The 24 h health log on rc11 is flat (D-06), but that is not a soak | M-10 |
| Q1 | zero lint warnings | **Pass (prior claim)** | rc14 notes: qmllint 1,075 files with 0 warnings; tidy 85 files with 0 findings. Not re-run by this audit. A runtime warning ships outside its scope ([GF-RQ-403](07-FINDINGS-REGISTER.md#gf-rq-403-popupkindsjs-logs-used-before-its-declaration-at-every-start-and-no-check-sees-it)) | re-run on the release candidate (M-10) |
| Q3 | coverage ≥ 70 % | **Not run** | never run (STATE:237) | M-10 (agent, offline; can run today) |
| R12 | security review | **Open for three findings** | The direction change (#56), PR #94 and PR #97 were reviewed. Waiting: [GF-RQ-003](07-FINDINGS-REGISTER.md#gf-rq-003-the-wi-fi-password-sheet-loses-the-security-type-behind-a-long-network-name-r12), [GF-RQ-404](07-FINDINGS-REGISTER.md#gf-rq-404-the-security-process-logs-created-graphical-object-was-not-placed-in-the-graphics-scene-for-lockstills-r12), and [GF-RQ-405](07-FINDINGS-REGISTER.md#gf-rq-405-omarchy-461-is-installed-no-drift-lock-and-no-allowlist-release-names-any-46-tree)'s allowlist and its lock, idle and polkit sources | M-06, H-10, O-03 |
| Also existing: R1 | restart ≤ 3 s | **Not run** | owner step (a kill of the live shell) | M-10 |
| Also existing: P4, A1 | search latency; keyboard and screen-reader access | **No tool** (P4: proxy only) | `docs/testing/gates.md:27` | A1: M-12. P4: § 4 row 14 |

## 3. Items

### 3.1 Mandatory corrections

Each one is a single focused pull request (§ 5).

**M-01: the Overview keeps every window's title bar.** Findings: [GF-RQ-300](07-FINDINGS-REGISTER.md#gf-rq-300-in-the-overview-no-window-has-its-title-bar-background) (P1).
- *Why first:* it is a confirmed defect on a signature surface, seen at every open, in both appearances and at every scale
  captured.
- *Smallest action:* reproduce in the nested session. Check the background's clip box (`addRect(bgBox…, clipBox…)`,
  `compositor/src/Titlebar.cpp:1112`) against the Overview's sub-pass framebuffer (`CTransformedWindowPassElement`), and draw
  the background in that pass the way the corner fills already are. The cause is a hypothesis until it is reproduced.
- *Then:* add a nested check that samples the bar band of a window in the Overview against the palette's background. The
  `overview` scenario already makes the capture.
- *Area:* `compositor/src/Titlebar.cpp`, `compositor/src/Overview.cpp`.
- *Regression risk:* medium. The bar is drawn every frame for every window, and a change to the clip path touches the normal
  view.
- *Validation:*
  - the `overview` scenario, light and dark, at 1 and 1.25: the band is the palette's background, with no white wedges;
  - the `titlebar` and `appmenu` captures unchanged;
  - `just check` (the compositor changed), compositor gtests, `just shot`.
- *Owner decision:* no.

**M-02: define P5's start point and budget.** Findings: [GF-RQ-200](07-FINDINGS-REGISTER.md#gf-rq-200-p5-fails-on-the-real-journal-1165-to-1670-s-against-2-s) (P1).
- *Why:* from uwsm's start, about 5.1 to 5.9 s pass before the shell process exists (`11` § 2). The best rc11 login took about
  6.5 s from the shell's launch. Under its current definition, no shell change can reach 2 s.
- *Smallest action:*
  - the owner decides the start point (uwsm start, the compositor's ready line, or the shell's launch) and confirms or re-bases
    the 2 s budget;
  - write the decision in an ADR-0006 amendment;
  - teach `scripts/gates/session_start.py` the chosen start, and have it print every phase.
- *Area:* ADR-0006, `scripts/gates/session_start.py`, `docs/testing/gates.md`.
- *Regression risk:* none in the product.
- *Validation:* `tests/shell/gates.sh` covers the new start point; `session-start.sh --boots 2` on rc14 prints both splits.
- *Owner decision:* **yes**, OD-1.

**M-03: reduce the session start.** Findings: [GF-RQ-200](07-FINDINGS-REGISTER.md#gf-rq-200-p5-fails-on-the-real-journal-1165-to-1670-s-against-2-s) and [GF-RQ-400](07-FINDINGS-REGISTER.md#gf-rq-400-the-first-login-after-every-update-compiles-the-shells-qml-at-start).
- *Scope:* set by the warm-login measurement in § 4, row 1.
- *Smallest action, in order:*
  1. If a warm rc14 login shows that compilation is most of the 9.13 s QML phase, ship the shell's QML compiled ahead of time
     with the package. It is not yet verified whether Quickshell 0.3.2 loads that output: check it against the installed
     Quickshell first. This needs no new service.
  2. Profile the QML phase (`qmlprofiler`, nested, display on) and make the slowest creations lazy.
  3. Only with an owner decision: bound how long the menu bar and the Dock wait for a slow wallpaper's first frame. The
     entrance order is ADR-0040 step 6.
- *Area:* `packaging/arch/PKGBUILD`, `shell/` load path, `shell/services/Entrance.qml`.
- *Regression risk:* medium. The entrance order and the order of the first frames are design decisions.
- *Validation:* `session-start.sh --boots 3` on the release candidate, for the first login after an update and for two warm
  logins. The first login's QML phase must be within 1 s of a warm one.
- *Owner decision:* **yes** if the entrance order changes, or if a warm-up service is chosen instead (OD-12). Neither is needed
  for step 1.

**M-04: make P1 measurable.** Findings: [GF-RQ-201](07-FINDINGS-REGISTER.md#gf-rq-201-just-gate-idle---real-cannot-find-the-installed-shell-or-the-menu-bridge), [GF-RQ-202](07-FINDINGS-REGISTER.md#gf-rq-202-p1-leaves-out-the-security-process-which-idles-above-the-ui) (scope), and [GF-RQ-401](07-FINDINGS-REGISTER.md#gf-rq-401-the-first-minutes-after-login-cost-about-1--of-a-core-and-53-s-of-childrens-cpu) (protocol).
- *Smallest action:*
  - `scripts/gates/idle-cpu.sh --real` takes the shell from the unit's MainPID, as `rss.sh` already does;
  - both scripts take the bridge from its unit's MainPID, or from `pgrep -f '^/usr/bin/grassfield-menu-bridge$'`;
  - add a `--real` discovery case with fake units to `tests/shell/gates.sh`;
  - the P1 protocol starts no earlier than 15 minutes after login, and the report lists the child processes' CPU;
  - count the security process if the owner so decides.
- *Area:* `scripts/gates/idle-cpu.sh`, `scripts/gates/rss.sh`, `tests/shell/gates.sh`, `docs/testing/gates.md`, ADR-0006.
- *Regression risk:* low.
- *Validation:* `just gate-idle --real --seconds 60` lists the shell and the bridge (and the security process, if decided) and
  ends with a verdict; `tests/shell/gates.sh` passes.
- *Owner decision:* **yes**, OD-2 (counting the security process).

**M-05: Chromium opens with the form Q-43 decided.** Findings: [GF-RQ-100](07-FINDINGS-REGISTER.md#gf-rq-100-an-existing-chromium-profile-gets-its-own-frame-with-chromiums-classic-controls-not-the-capsule) (P1) and [GF-RQ-402](07-FINDINGS-REGISTER.md#gf-rq-402-the-chromium-stand-in-edits-default-not-the-profile-chromium-opens).
- *Why:* Chromium is Omarchy's default browser. Every person coming from the Omarchy session has an existing profile.
- *Smallest action:*
  - read `profile.last_used` from `Local State` when no profile flag is given, and fall back to `Default`;
  - add a two-profile case to `tests/shell/browser_session.sh`;
  - apply the owner's policy (OD-4) for profiles that are not in the GTK appearance, including one with a user colour theme,
    which is the owner's own case.
- *The two options of [GF-RQ-100](07-FINDINGS-REGISTER.md#gf-rq-100-an-existing-chromium-profile-gets-its-own-frame-with-chromiums-classic-controls-not-the-capsule), and a recommendation:*
  - (a) also set the GTK appearance in a profile with the default theme;
  - (b) leave the frame preference alone in any profile that is not in the GTK appearance, so the plugin's capsule strip stays
    above the tab strip.

  This document recommends (b): it never rewrites a person's look, and it still gives one set of controls in Grassfield's
  form.
- *Area:* `packaging/session-bin/chromium`, `docs/specs/compositor.md` P9c.
- *Regression risk:* medium. Option (a) also changes the browser in the Omarchy session; option (b) brings back the strip above
  the tab strip for those profiles.
- *Validation:*
  - `tests/shell/browser_session.sh` with the two-profile case;
  - on screen, the owner's Chromium started from the Dock shows one set of controls in Grassfield's form (`03` § 8.4 step 5).
- *Owner decision:* **yes**, OD-4.

**M-06: Omarchy 4.6.1 is a reviewed, supported base.** Findings: [GF-RQ-405](07-FINDINGS-REGISTER.md#gf-rq-405-omarchy-461-is-installed-no-drift-lock-and-no-allowlist-release-names-any-46-tree), plus the documentation part of [GF-RQ-105](07-FINDINGS-REGISTER.md#gf-rq-105-omarchy-46s-qtengine-and-folio-are-unrecorded-gtk3-is-omarchys-value-is-no-longer-true).
- *Smallest action:*
  - review 4.5.0 → 4.6.1 over the 62 pinned files (4.6.1 itself changed none of them, `11` § 7);
  - write `docs/upstream/omarchy-4.6.1.lock`;
  - regenerate `packaging/pacman/omarchy-migrations.allow` for 4.6.1-1;
  - record qtengine and the Folio file chooser in `docs/compat.md` and in ADR-0054's limits;
  - add Omarchy 4.6's portals file to `portal_settings.sh` scenario 4c;
  - say whether 4.6.0 is supported.
- *Area:* `docs/upstream/`, `packaging/pacman/omarchy-migrations.allow`, `docs/compat.md`, `tests/integration/portal_settings.sh`.
- *Regression risk:* low for the documents. A wrong allowlist entry would run a migration unattended. **R12**: the allowlist,
  and the lock, idle and polkit sources among the changed files.
- *Validation:* `scripts/dev/upstream-drift.sh --require` exits 0 on 4.6.1; `tests/shell/omarchy_migrations_allow.sh` passes;
  `just check` passes on this machine.
- *Owner decision:* no. The R12 review is required.

**M-07: Memos shows its whole first-run text.** Findings: [GF-RQ-305](07-FINDINGS-REGISTER.md#gf-rq-305-memos-first-memo-cuts-its-own-welcome-text-at-the-default-size) (P2, confirmed).
- *Smallest action:* use `StateMessage`'s compact form (no scene) when the writing area is shorter than its implicit height,
  or open the first memo taller with a first-memo height token that names its source.
- *Area:* `apps/memos/qml/MemoWindow.qml`, `ui/tokens/tokens.json` if a token is added.
- *Regression risk:* low.
- *Validation:* first launch at 1 and 1.25, in English and French, shows the whole sentence; `just shot` in light and dark.
- *Owner decision:* no.

**M-08: no token source names an Apple product.** Findings: [GF-RQ-304](07-FINDINGS-REGISTER.md#gf-rq-304-a-token-source-names-an-apple-product-and-the-provenance-test-cannot-see-it). [GF-RQ-210](07-FINDINGS-REGISTER.md#gf-rq-210-the-gate-frames-recipe-says-the-dock-magnifies) rides along (O-06).
- *Why mandatory:* D1a's third criterion and the D1c packet depend on it, and it costs almost nothing.
- *Smallest action:*
  - rewrite the three sources: cite ADR-0040 ID-19 and the mockup, and use "Quick Settings";
  - add the bare whole word and the panel's name, case-sensitive as in `ui_names.py`, to `CITES_REFERENCE` in
    `tests/visual/test_token_provenance.py`;
  - change the `gate-frames` recipe comment to "while the pointer sweeps the Dock".
- *Area:* `ui/tokens/tokens.json` (sources only), `tests/visual/test_token_provenance.py`, `justfile`.
- *Regression risk:* none (no value changes; regenerate with `ui/tools/gen-tokens.py --check`).
- *Validation:* the provenance test passes with the wider pattern; `grep -in magnif justfile` is empty.
- *Owner decision:* no.

**M-09: write P3s's three missing scenarios.** Findings: [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict) (P3s part).
- *Smallest action:* add the desktop-switch, Sprout and resize scenarios to `scripts/gates/frame-pacing.sh`, with marks labelled
  `desktop-switch`, `sprout` and `resize` (the judge already knows the labels), plus recorded fixtures.
- *Area:* `scripts/gates/frame-pacing.sh`, `tests/shell/frame_pacing_probe.sh`, `tests/fixtures/frame-pacing/`.
- *Regression risk:* none in the product.
- *Validation:* `tests/shell/frame_pacing_probe.sh` passes with the new fixtures; a nested run writes the three marks. The
  expected verdict there is "NESTED, NOT VERIFIED".
- *Owner decision:* no.

### 3.2 Mandatory gate and measurement work

| Item | Findings | Smallest action | Area | Regression risk | Validation | Owner decision |
|---|---|---|---|---|---|---|
| **M-10: the gate campaign on the release candidate** | [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict), [GF-RQ-203](07-FINDINGS-REGISTER.md#gf-rq-203-one-gui-thread-renders-every-shell-surface-and-a-321-ms-step-is-still-on-it) and [GF-RQ-204](07-FINDINGS-REGISTER.md#gf-rq-204-memory-with-several-outputs-is-over-budget-on-the-proxy-and-never-measured-on-hardware) (their measurements), [GF-RQ-401](07-FINDINGS-REGISTER.md#gf-rq-401-the-first-minutes-after-login-cost-about-1--of-a-core-and-53-s-of-childrens-cpu) | Run `05` § 6.1 in one sitting through `just gate NAME CMD` and `just gate-archive`: P1 (after M-04), P2 (one output after the interactions, two outputs, three plug cycles), P3, P3s (after M-09), P5 (after M-02), R1, C1 at 1 h, 4 h and 8 h, Q1, Q3 | `docs/testing/runs/` | none | an archived PASS for each gate on the candidate. A FAIL triggers the escalation rule (§ 1) | **yes**: owner actions (logins, a kill, a second monitor, dpms off for the soak); OD-3 for P2 |
| **M-11: third-party windows on Hyprland** | [GF-RQ-101](07-FINDINGS-REGISTER.md#gf-rq-101-the-portal-chain-of-third-party-theming-has-never-run-on-hyprland), [GF-RQ-102](07-FINDINGS-REGISTER.md#gf-rq-102-one-title-bar-for-gtk-4-and-libadwaita-apps-outside-s1b-is-untested-and-s1b-names-apps-omarchy-46-does-not-ship), [GF-RQ-100](07-FINDINGS-REGISTER.md#gf-rq-100-an-existing-chromium-profile-gets-its-own-frame-with-chromiums-classic-controls-not-the-capsule) and [GF-RQ-402](07-FINDINGS-REGISTER.md#gf-rq-402-the-chromium-stand-in-edits-default-not-the-profile-chromium-opens) (their on-screen check), [GF-RQ-104](07-FINDINGS-REGISTER.md#gf-rq-104-increase-contrast-does-not-reach-qt-widgets-apps-palette) (expected failure) | Nested: `03` § 8.2, including S-01 (Papers, Pinta, Ghostty). Real session on rc14: `03` § 8.4 steps 1 to 5. Install `weston` and `xorg-server-xvfb` so `gtk_themes.sh` and `portal_settings.sh` scenario 7 stop skipping | tests only | none | every § 8.4 step passes or becomes a finding; the S-01 captures show one bar per window | **yes**: OD-6 (packages need root) and owner actions |
| **M-12: accessibility on screen** | [GF-RQ-208](07-FINDINGS-REGISTER.md#gf-rq-208-the-screen-reader-has-never-been-run-and-a1-has-no-tool) | The agent runs the AT-SPI inventory (`tests/visual/a11y-lib.sh`, `a11y-find.py`) on the nested session and adopts it as A1's tool. The owner installs Orca and checks the menu bar, Dock, Search, Feed, Quick Settings, Files, Settings and the lock screen (observation only: R12). The keyboard-only walk (`scripts/dev/keys.sh`) and the focus ring in captures at 1 and 1.25 | tests; `docs/testing/runs/` | none | an inventory with no unnamed focusable node; the owner's Orca notes in `docs/testing/runs/` | **yes**: OD-6 (installing Orca) |
| **M-13: hardware beyond one Intel laptop** | [GF-RQ-207](07-FINDINGS-REGISTER.md#gf-rq-207-hardware-coverage-is-one-intel-laptop-and-one-software-rendered-vm) | One AMD and one NVIDIA install, each with `just gate-frames --real all`, a sample of the visual matrix and a 1 h soak. An external monitor on this laptop (shared with M-10). The drill VM at 4 GiB. The release notes name the tested hardware and call the rest untested | release notes | none | the rows of `06` § 3 move to "tested", each with a recorded run | **yes**: OD-5 (hardware, or shipping 1.0 with a written Intel-only statement) |
| **M-14: D1b blind test** | gate | `docs/testing/d1-protocol.md` with at least 8 people, 4 of them Mac users, on the candidate's look after M-01 and the logo decision (PR #98) | `docs/testing/runs/` | none | ≥ 7 of 8 "not a Mac" within 3 s; ≥ 6 of 8 recognise Grassfield within 5 s | **yes**: OD-7 |
| **M-15: D1c legal review** | gate; [GF-RQ-304](07-FINDINGS-REGISTER.md#gf-rq-304-a-token-source-names-an-apple-product-and-the-provenance-test-cannot-see-it) fixed first (M-08) | The owner's counsel, on `docs/legal/d1c-review-packet.md`, updated with the Horizon mark if PR #98 merges | `docs/legal/` | none | counsel's written result | **yes**: OD-8 |

### 3.3 High-value improvements

P2 findings in this class need a fix, or the owner's written acceptance, before 1.0 (OD-13).

| Item | Findings | Smallest action | Area | Regression risk | Validation | Owner decision |
|---|---|---|---|---|---|---|
| **H-01: visual scenarios that reach their state at every scale** | [GF-RQ-302](07-FINDINGS-REGISTER.md#gf-rq-302-the-visual-scenarios-are-written-for-scale-1-and-some-no-longer-reach-their-target-at-any-scale) (P2), [GF-RQ-303](07-FINDINGS-REGISTER.md#gf-rq-303-the-visual-captures-follow-the-real-time-of-day-not-the-frozen-clock) | Drive the scenarios by IPC or by item geometry read from the shell, not by 1x coordinates. The Users row (PR #97) moved the Settings rows again. Express masks in logical pixels times the scale. Compare `x` to `itemX` within half a device pixel. `vs_reset` sets the wallpaper phase to day | `tests/visual/` | none in the product | the matrix at 1, 1.25 and 1.5: every capture shows its named state; `ongoing-capsule` passes; two runs at different hours give the same `menubar` capture | no |
| **H-02: approved visual baselines** | [GF-RQ-001](07-FINDINGS-REGISTER.md#gf-rq-001-no-approved-baseline-and-no-on-screen-pass-at-15-or-175) (P2) | After H-01 and M-01: `tests/visual/matrix.sh --scales "1 1.25 1.5 1.75 2" --appearances "light dark" --transparency both` with the display on; the owner reviews and approves 1.25 first; add 1.5 and 1.75 to `docs/testing/visual.md` | `tests/visual/baselines/`, `docs/testing/visual.md` | none, provided each baseline is reviewed before approval (an unreviewed baseline would freeze a defect) | `just visual` passes on the set, and fails when a token is changed on purpose | **yes**: OD-9 |
| **H-03: crisp segmented labels at 1.25** | [GF-RQ-301](07-FINDINGS-REGISTER.md#gf-rq-301-the-selected-segments-label-sits-on-half-device-pixels-at-125) | Place the label at a snapped x (`PixelGrid.snap((width - implicitWidth) / 2, pixelRatio)`); add the control to `tst_pixelgrid` | `ui/Grassfield/Ui/SegmentedControl.qml` | low | the Settings › Appearance capture at 1.25 is as crisp as at 1; `tst_pixelgrid` at 1.25 covers it | no |
| **H-04: a visible off switch** | [GF-RQ-004](07-FINDINGS-REGISTER.md#gf-rq-004-the-off-switch-is-nearly-invisible-in-the-light-appearance) | Measure on a window first (Settings, light, 1 and 1.25). If confirmed, raise the off track's hairline or fill to 3:1 against `windowBackground`, `groupFill` and the Mist plates, through a token with its source; add the role to `tests/visual/contrast-roles.json` | `ui/Grassfield/Ui/Switch.qml`, `ui/tokens/tokens.json` | low (every off switch in light changes look) | a contrast-test row for the off track; a capture of Settings and the Feed at 1.25 | no |
| **H-05: third-party thin marks at 3:1** | [GF-RQ-103](07-FINDINGS-REGISTER.md#gf-rq-103-thin-marks-of-the-light-yellow-and-green-accents-at-1911-and-2331-in-gtk-and-libadwaita) | Draw GTK's thin marks and the libadwaita sheet's accent marks in `accentInkLight` where the accent is under `control.focusRingMinContrast`, as the focus ring already is; move the pin in `tests/ci/gtk_themes.py` to ≥ 3:1 | `ui/tools/gen-gtk-themes.py`, `tests/ci/gtk_themes.py` | low (selection fills must not move) | `tests/ci/gtk_themes.py` passes; the S-04 capture | no |
| **H-06: one title bar for Omarchy 4.6's GTK 4 apps** | [GF-RQ-102](07-FINDINGS-REGISTER.md#gf-rq-102-one-title-bar-for-gtk-4-and-libadwaita-apps-outside-s1b-is-untested-and-s1b-names-apps-omarchy-46-does-not-ship) (P2), [GF-RQ-108](07-FINDINGS-REGISTER.md#gf-rq-108-three-stale-statements-about-the-installed-toolkits) | Depends on M-11's S-01 result. Put Papers (`org.gnome.Papers`) and any other app that shows two bars on S1b; add a GTK 4 header-bar fixture with its own app id to `decorations.sh`; make P9 and S1b agree; fix the stale comments | `config/hypr/grassfield/windows.lua`, `docs/specs/compositor.md`, `tests/compositor/decorations.sh` | low | `decorations.sh` with the new fixture passes; the S-01 captures show one bar | no |
| **H-07: a quiet first five minutes** | [GF-RQ-401](07-FINDINGS-REGISTER.md#gf-rq-401-the-first-minutes-after-login-cost-about-1--of-a-core-and-53-s-of-childrens-cpu) | Find the children that use 53 s of CPU at start (nested cold start, `strace -f -e trace=execve`); defer them, or bound them | the shell's start scans | low | the shell's children use under 5 s of CPU in the first 5 minutes; P1's report lists them | no |
| **H-08: no 321 ms stall on an app-list change** | [GF-RQ-203](07-FINDINGS-REGISTER.md#gf-rq-203-one-gui-thread-renders-every-shell-surface-and-a-321-ms-step-is-still-on-it) (P2) | Make `AppsController.rebuildApps` incremental, or move it to the first opening of Apps. Mandatory if P3 fails because of it | `shell/apps/AppsController.qml` | low to medium | no presented-frame gap over 50 ms in `hyprctl grassfield-frames` while an app is installed; P3 | no |
| **H-09: memory with two outputs** | [GF-RQ-204](07-FINDINGS-REGISTER.md#gf-rq-204-memory-with-several-outputs-is-over-budget-on-the-proxy-and-never-measured-on-hardware) (P2) | Only if M-10 shows P2 over budget with two outputs: draw the desktop icons in the wallpaper's window (about 50 MB per output on the proxy, `docs/testing/gates.md:68-70`) | `shell/desktop/` | medium | P2 PASS with two outputs, flat after three plug cycles | **yes**: OD-3 (budget per session or per output) |
| **H-10: the Wi-Fi sheet always says what it asks for** | [GF-RQ-003](07-FINDINGS-REGISTER.md#gf-rq-003-the-wi-fi-password-sheet-loses-the-security-type-behind-a-long-network-name-r12) | Middle-elide the SSID to a token width so the end of the sentence always shows, or allow three title lines for network requests | `shell/security/secret/` | low. **R12** | the harness capture with a 64-character SSID, in English and French at 1366 × 768; `tests/security/secret_sheets.sh` passes | no (R12 review) |
| **H-11: Increase Contrast reaches Qt apps** | [GF-RQ-104](07-FINDINGS-REGISTER.md#gf-rq-104-increase-contrast-does-not-reach-qt-widgets-apps-palette) | A contrast form of the Qt palette from the tokens, chosen by the portal's `contrast` key, and a `contrastPreference()` that answers it | `packaging/qt-platform-theme/src/GrassfieldThemePlugin.cpp` | low | a `tests/integration/qt_platform_theme.sh` case under `contrast` 1; `03` § 8.4 step 3 | no |
| **H-12: one rule for What's New's title** | [GF-RQ-005](07-FINDINGS-REGISTER.md#gf-rq-005-whats-new-title-fraunces-in-the-cahier-inter-in-the-design-system-and-the-code) | The owner chooses. Either amend the cahier (R-6.11, R-5.3.2) to the alert form, or draw the title with `Heading` and list it in `tests/ci/type_roles.py`. Fix the symbol mismatch (`sparkle` against "the Grassfield symbol") in the same change | the cahier or `shell/whatsnew/WhatsNewPanel.qml`; `docs/design-system.md` § 12.17 | none (documents) or low (a Fraunces title needs a French check) | the three documents agree; `type_roles.py` passes; a capture in French | **yes**: OD-10 |
| **H-13: honest third-party limits** | [GF-RQ-106](07-FINDINGS-REGISTER.md#gf-rq-106-the-finish-standard-claims-qt-5-and-firefox-there-is-no-mechanism-and-no-written-limit) | Write the Qt 5 limit in ADR-0054 and § 16.3; keep Firefox as unverified until it is seen; say both in the release notes | `docs/` | none | § 16.1, § 16.3 and ADR-0054 agree | no |
| **H-14: symbols under Qt Quick's software adaptation** | [GF-RQ-006](07-FINDINGS-REGISTER.md#gf-rq-006-offscreen-tests-never-draw-a-symbol-a-check-mark-or-the-grain) | In `Icon`, fall back to the `MultiEffect` or a plain tinted `Image` when `GraphicsInfo.api === GraphicsInfo.Software`; write the test limit in `docs/testing/README.md` | `ui/Grassfield/Ui/Icon.qml` | low | `tst_icon.qml` draws the symbol offscreen; a nested capture shows no change on the GPU path | no |

### 3.4 Optional polish

| Item | Findings | Smallest action | Area | Regression risk | Validation | Owner decision |
|---|---|---|---|---|---|---|
| **O-01** | [GF-RQ-002](07-FINDINGS-REGISTER.md#gf-rq-002-two-accent-fills-in-the-dark-appearance) | Write in § 12.7 that controls and selections use the selection fill, and why; or move them to `accent` + `accentText` | `docs/design-system.md`, or the controls | none (document) or medium (every dark control) | dark captures of a menu and a default button side by side; `test_contrast_tokens.py` | **yes**: OD-11 |
| **O-02** | [GF-RQ-403](07-FINDINGS-REGISTER.md#gf-rq-403-popupkindsjs-logs-used-before-its-declaration-at-every-start-and-no-check-sees-it) | Move `dialogs` above `sprouts()`; add `usedbeforedeclared` to `tests/ci/qml_warnings.py` and to its self-test | `shell/services/PopupKinds.js`, `tests/ci/qml_warnings.py` | none | no such line after a start | no |
| **O-03** | [GF-RQ-404](07-FINDINGS-REGISTER.md#gf-rq-404-the-security-process-logs-created-graphical-object-was-not-placed-in-the-graphics-scene-for-lockstills-r12) | Make `LockStills`' root a `QtObject` if nothing in it is drawn, or create it with a visual parent; identify the `ShaderEffect 'source'` warning logged at the idle lock | `shell/security/lock/` | low. **R12** | no warning at start; `tst_lockbackdrop`, `tst_lockmist` pass; the R12 review signs it | no (R12 review) |
| **O-04** | [GF-RQ-107](07-FINDINGS-REGISTER.md#gf-rq-107-the-libadwaita-sheets-accent_color-is-unused-by-libadwaita-110) | Set `--accent-color` per appearance in the libadwaita sheet's `:root` to `accentInk`, or write libadwaita's convention down | `ui/tools/gen-gtk-themes.py` | low | a libadwaita link in dark shows `accentInk` | no |
| **O-05** | [GF-RQ-007](07-FINDINGS-REGISTER.md#gf-rq-007-design-system--163-still-lists-the-16-px-tab-close-target), [GF-RQ-105](07-FINDINGS-REGISTER.md#gf-rq-105-omarchy-46s-qtengine-and-folio-are-unrecorded-gtk3-is-omarchys-value-is-no-longer-true) (fallback choice) | Remove the fixed gap from § 16.3. Choose whether the Qt fallback is `qtengine` or stays `gtk3` (the documents are part of M-06) | `docs/design-system.md`, `config/hypr/grassfield/qttheme.lua` | none or low (a fallback change needs new `qt_platform_theme.sh` cases) | § 16.3 matches `TabBar.qml`; `tests/shell/qt_platform_theme.sh` | no |
| **O-06** | [GF-RQ-210](07-FINDINGS-REGISTER.md#gf-rq-210-the-gate-frames-recipe-says-the-dock-magnifies) | Change the comment to "while the pointer sweeps the Dock" (ships with M-08) | `justfile` | none | `grep -in magnif justfile` is empty | no |

### 3.5 Defer until after 1.0

Each is a gap that 1.0 can ship with, provided the measurement in § 4 does not fail. If it fails, the escalation rule applies.

| Item | Findings | Why it can wait | Smallest action (later) | Owner decision |
|---|---|---|---|---|
| **D-01** | [GF-RQ-205](07-FINDINGS-REGISTER.md#gf-rq-205-desktop-icons-are-not-bounded) | no stall has been observed; a large desktop folder is an edge case | measure with 2,000 and 10,000 files (§ 4 row 16); if it stalls, cap the icons drawn or virtualise the grid | no |
| **D-02** | [GF-RQ-206](07-FINDINGS-REGISTER.md#gf-rq-206-the-plugins-per-frame-costs-are-not-measured-elided-titles-plateaus) | everything else in the plugin is gated or bounded; nothing animates at idle | measure (§ 4 row 16); cache the elided title per width step; skip the strip's transforms outside the damage | no |
| **D-03** | [GF-RQ-202](07-FINDINGS-REGISTER.md#gf-rq-202-p1-leaves-out-the-security-process-which-idles-above-the-ui) (timers) | on rc14 the security process idles at 0.12-0.18 %, below the UI; the lock's fail-closed timing depends on the timers | one waker per process, or a monotonic timer that sleeps until the next deadline. **R12** | no (R12 review) |
| **D-04** | [GF-RQ-203](07-FINDINGS-REGISTER.md#gf-rq-203-one-gui-thread-renders-every-shell-surface-and-a-321-ms-step-is-still-on-it) (render loop) | the basic loop was chosen for memory (ADR-0060); changing it is not a small fix | only if P3 fails for reasons H-08 does not cover | yes, if attempted (an ADR) |
| **D-05** | [GF-RQ-400](07-FINDINGS-REGISTER.md#gf-rq-400-the-first-login-after-every-update-compiles-the-shells-qml-at-start) (warm-up service) | M-03 step 1 needs no service | a user unit that warms the QML cache after an update, out of the login path; needs an ADR (it adds a service) | **yes**: OD-12 |
| **D-06** | [GF-RQ-207](07-FINDINGS-REGISTER.md#gf-rq-207-hardware-coverage-is-one-intel-laptop-and-one-software-rendered-vm) (the rest) | M-13 covers the main families | 4K at scale 2, panels at 120 Hz and above, touch, HDR and ICC, hybrid graphics, Intel Xe and Arc, a virgl VM | no |
| **D-07** | [GF-RQ-106](07-FINDINGS-REGISTER.md#gf-rq-106-the-finish-standard-claims-qt-5-and-firefox-there-is-no-mechanism-and-no-written-limit) (Qt 5 mechanism) | H-13 writes the limit | a Qt 5 path, if users ask for one | no |

## 4. Measurement work still owed

"Agent" means a bare, read-only or nested command that an agent may run. "Owner" means the step touches the live session, needs
root, or needs hardware the project does not have. Every row needs the panel on and awake unless it says otherwise: a nested
capture taken with the panel off is invalid. Rows marked *now* can run on the installed rc14 to set the scope of the fixes; the
verdicts come from the release candidate (M-10).

| # | Measurement | Conditions | Who | When | For |
|---|---|---|---|---|---|
| 1 | P5, warm cache: a second rc14 login, then `session-start.sh --boots 2` | rc14; the owner's logins (a 3rd after M-02 for the verdict) | owner logs in, agent reads | now | M-02, M-03, [GF-RQ-400](07-FINDINGS-REGISTER.md#gf-rq-400-the-first-login-after-every-update-compiles-the-shells-qml-at-start) |
| 2 | P1, 600 s, quiet | rc14; panel on; nothing else running (no agent build, no nested window); session older than 15 min; the owner away 10 min; the `--pid` form until M-04 | agent | now | [GF-RQ-201](07-FINDINGS-REGISTER.md#gf-rq-201-just-gate-idle---real-cannot-find-the-installed-shell-or-the-menu-bridge), [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict) |
| 3 | P2 after the plan's interactions, then 10 min idle | rc14; panel on | owner, then agent | now | [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict) |
| 4 | P2 with a second monitor, and after three plug cycles; P3 with two outputs | a second monitor on this laptop | owner | now | [GF-RQ-204](07-FINDINGS-REGISTER.md#gf-rq-204-memory-with-several-outputs-is-over-budget-on-the-proxy-and-never-measured-on-hardware), OD-3 |
| 5 | P3 `--real all 20`; P3s `--real overview 20` | rc14; panel on; the owner sweeps the Dock | owner | now (Overview); after M-09 (the other three) | [GF-RQ-203](07-FINDINGS-REGISTER.md#gf-rq-203-one-gui-thread-renders-every-shell-surface-and-a-321-ms-step-is-still-on-it), [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict) |
| 6 | R1: a SEGV to the shell, then `r1-restart.sh --journal` | rc14 | owner | candidate | [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict) |
| 7 | C1 at 1 h, 4 h and 8 h (`tests/compositor/soak.sh`) | nested; panel on, with dpms disabled for the run (set by the owner); the machine otherwise idle | agent | candidate | [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict) |
| 8 | Q3 (`just coverage`); Q1 (`just check`) | offline | agent | now and on the candidate | gates |
| 9 | Real-session toolkit pass (`03` § 8.4), with the owner's Chromium started from the Dock | rc14; panel on | owner | now | [GF-RQ-100](07-FINDINGS-REGISTER.md#gf-rq-100-an-existing-chromium-profile-gets-its-own-frame-with-chromiums-classic-controls-not-the-capsule), [GF-RQ-101](07-FINDINGS-REGISTER.md#gf-rq-101-the-portal-chain-of-third-party-theming-has-never-run-on-hyprland), [GF-RQ-104](07-FINDINGS-REGISTER.md#gf-rq-104-increase-contrast-does-not-reach-qt-widgets-apps-palette), [GF-RQ-402](07-FINDINGS-REGISTER.md#gf-rq-402-the-chromium-stand-in-edits-default-not-the-profile-chromium-opens) |
| 10 | Nested toolkit pass (`03` § 8.2, S-01); the rest of stage 2 (scales 1.75 and 2, Reduce Transparency, extras in fr and dark, 1366 × 768, greeter, safe mode, Reduce Motion in the compositor, `just contrast`, probes) | nested; panel on; one nested session at a time | agent | now | [GF-RQ-102](07-FINDINGS-REGISTER.md#gf-rq-102-one-title-bar-for-gtk-4-and-libadwaita-apps-outside-s1b-is-untested-and-s1b-names-apps-omarchy-46-does-not-ship), [GF-RQ-001](07-FINDINGS-REGISTER.md#gf-rq-001-no-approved-baseline-and-no-on-screen-pass-at-15-or-175), [GF-RQ-004](07-FINDINGS-REGISTER.md#gf-rq-004-the-off-switch-is-nearly-invisible-in-the-light-appearance), A2 |
| 11 | AT-SPI inventory and keyboard-only walk | nested; panel on | agent | now | [GF-RQ-208](07-FINDINGS-REGISTER.md#gf-rq-208-the-screen-reader-has-never-been-run-and-a1-has-no-tool), A1 |
| 12 | Orca pass | `orca` installed (root) | owner | after OD-6 | [GF-RQ-208](07-FINDINGS-REGISTER.md#gf-rq-208-the-screen-reader-has-never-been-run-and-a1-has-no-tool), R-8.2 |
| 13 | AMD and NVIDIA: `gate-frames --real all`, a matrix sample, a 1 h soak; the drill VM at 4 GiB | AMD and NVIDIA machines; the VM | owner (hardware); agent (VM) | after OD-5 | [GF-RQ-207](07-FINDINGS-REGISTER.md#gf-rq-207-hardware-coverage-is-one-intel-laptop-and-one-software-rendered-vm) |
| 14 | Interaction latency (P95) and app launch, cold and warm (`05` § 6.2, § 6.3); P4 from the journal | rc14; panel on; the owner opens the surfaces; a pairing tool still to be written | owner and agent | candidate | P4; fluidity evidence |
| 15 | Hyprland idle with the panel on (0.7 to 1.9 % of a core with nothing moving); the shell's 24 h memory trend on rc14 | the plugin's frame log is a write to the live compositor (owner); the health log is read-only (agent) | owner, agent | now | [GF-RQ-401](07-FINDINGS-REGISTER.md#gf-rq-401-the-first-minutes-after-login-cost-about-1--of-a-core-and-53-s-of-childrens-cpu), C1 context |
| 16 | Desktop folder of 2,000 and 10,000 files; plugin per-frame cost (a long title resized; Plateaus with three windows) | nested; panel on | agent | candidate | [GF-RQ-205](07-FINDINGS-REGISTER.md#gf-rq-205-desktop-icons-are-not-bounded), [GF-RQ-206](07-FINDINGS-REGISTER.md#gf-rq-206-the-plugins-per-frame-costs-are-not-measured-elided-titles-plateaus) |
| 17 | Colour-blindness simulation on the captures | offline, once the captures exist | agent | after row 10 | R-8.4 |
| 18 | On screen: the Users pane (PR #97) and the Horizon mark (PR #98) | nested; panel on; `main` at `410b321b2` or later | agent | now | audit coverage |

## 5. Suggested order of work

One pull request per focused change (CLAUDE.md § 5). Correction lots never mix with each other or with measurement archives.
Each lot runs `just check-quick` (or `just check` when `compositor/` changes), `just test`, and `just shot` for visible changes.

| Phase | Lot (one PR each) | Items | Depends on |
|---|---|---|---|
| A. Scope, now on rc14 (no PR) | the *now* rows of § 4 | § 4 rows 1-5, 8-11, 15, 18 | the panel on; the owner's logins and actions |
| B. Gate definitions and tools | 1. `fix(tokens)`: sources without Apple names, the provenance pattern, the justfile comment | M-08, O-06 | none |
| | 2. `fix(gates)`: P1 discovery and protocol | M-04 | OD-2 |
| | 3. `docs(adr)` + `fix(gates)`: P5's start point | M-02 | OD-1 |
| | 4. `test(gates)`: P3s scenarios | M-09 | none |
| | 5. `test(visual)`: scale-aware scenarios, frozen day phase | H-01 | none |
| C. Confirmed defects | 6. `fix(compositor)`: Overview title bars | M-01 | none |
| | 7. `fix(session)`: Chromium stand-in | M-05 | OD-4 |
| | 8. `chore(upstream)`: Omarchy 4.6.1 lock and allowlist | M-06 | the R12 review |
| | 9. `fix(memos)`: first memo | M-07 | none |
| | 10. `perf(shell)`: session start | M-03 | § 4 row 1; OD-12 if needed |
| D. High value | 11 onwards, one PR each: H-03, H-04, H-05, H-06 (after § 4 row 10), H-07, H-08, H-10 (R12), H-11, H-12 (OD-10), H-13, H-14 | H-* | as listed |
| E. Candidate and verdicts | cut the next release candidate (it carries #97, and #98 if merged); run M-10, M-11 and M-12 on it; approve baselines (H-02); archive the runs in one `docs(testing)` PR | M-10 to M-12, H-02 | phases B to D |
| F. Before public | M-13 hardware; M-14 D1b; M-15 D1c; the final version of this audit | M-13 to M-15 | phase E; OD-5, OD-7, OD-8 |

Optional polish (O-01 to O-05) fits wherever its area is next touched, one PR each, and never inside a mandatory lot.

## 6. Owner decisions

| # | Decision | Findings | Blocks |
|---|---|---|---|
| OD-1 | P5's start point (uwsm, the compositor's ready line, or the shell's launch), and whether 2 s stays the budget; an ADR-0006 amendment | [GF-RQ-200](07-FINDINGS-REGISTER.md#gf-rq-200-p5-fails-on-the-real-journal-1165-to-1670-s-against-2-s) | M-02, M-03, M-10 |
| OD-2 | Whether P1 counts the security process, as P2 already does; an ADR-0006 amendment | [GF-RQ-202](07-FINDINGS-REGISTER.md#gf-rq-202-p1-leaves-out-the-security-process-which-idles-above-the-ui) | M-04 |
| OD-3 | Whether P2's budget is per session or per output | [GF-RQ-204](07-FINDINGS-REGISTER.md#gf-rq-204-memory-with-several-outputs-is-over-budget-on-the-proxy-and-never-measured-on-hardware) | M-10, H-09 |
| OD-4 | Chromium: what the stand-in may write in an existing profile, including one with a user colour theme. Options (a) or (b) of [GF-RQ-100](07-FINDINGS-REGISTER.md#gf-rq-100-an-existing-chromium-profile-gets-its-own-frame-with-chromiums-classic-controls-not-the-capsule); (b) is recommended | [GF-RQ-100](07-FINDINGS-REGISTER.md#gf-rq-100-an-existing-chromium-profile-gets-its-own-frame-with-chromiums-classic-controls-not-the-capsule), [GF-RQ-402](07-FINDINGS-REGISTER.md#gf-rq-402-the-chromium-stand-in-edits-default-not-the-profile-chromium-opens) | M-05 |
| OD-5 | Hardware: provide AMD and NVIDIA machines and an external monitor, or ship 1.0 with a written statement of the hardware tested | [GF-RQ-207](07-FINDINGS-REGISTER.md#gf-rq-207-hardware-coverage-is-one-intel-laptop-and-one-software-rendered-vm) | M-13 |
| OD-6 | Installing test packages (root): `orca`, `weston`, `xorg-server-xvfb`; optionally `firefox` and `google-chrome` for T-33 | [GF-RQ-208](07-FINDINGS-REGISTER.md#gf-rq-208-the-screen-reader-has-never-been-run-and-a1-has-no-tool), [GF-RQ-101](07-FINDINGS-REGISTER.md#gf-rq-101-the-portal-chain-of-third-party-theming-has-never-run-on-hyprland), [GF-RQ-106](07-FINDINGS-REGISTER.md#gf-rq-106-the-finish-standard-claims-qt-5-and-firefox-there-is-no-mechanism-and-no-written-limit) | M-11, M-12 |
| OD-7 | D1b: recruit at least 8 people, 4 of them Mac users, and run the protocol | gate D1b | M-14 |
| OD-8 | D1c: the legal review by counsel (spending); whether the Horizon mark (PR #98) merges before it, after its captures | gate D1c | M-15 |
| OD-9 | Approval of the visual baselines, 1.25 first | [GF-RQ-001](07-FINDINGS-REGISTER.md#gf-rq-001-no-approved-baseline-and-no-on-screen-pass-at-15-or-175) | H-02 |
| OD-10 | What's New's title: amend the cahier, or draw it in Fraunces | [GF-RQ-005](07-FINDINGS-REGISTER.md#gf-rq-005-whats-new-title-fraunces-in-the-cahier-inter-in-the-design-system-and-the-code) | H-12 |
| OD-11 | One accent rule for dark controls and menus | [GF-RQ-002](07-FINDINGS-REGISTER.md#gf-rq-002-two-accent-fills-in-the-dark-appearance) | O-01 |
| OD-12 | If the start needs it: change the entrance order (ADR-0040 step 6), or add a warm-up service (new ADR) | [GF-RQ-200](07-FINDINGS-REGISTER.md#gf-rq-200-p5-fails-on-the-real-journal-1165-to-1670-s-against-2-s), [GF-RQ-400](07-FINDINGS-REGISTER.md#gf-rq-400-the-first-login-after-every-update-compiles-the-shells-qml-at-start) | M-03, D-05 |
| OD-13 | A written acceptance for each P2 finding that is not fixed before 1.0 | the P2 findings | the public 1.0 |

**Owner actions** (not decisions, but no agent may do them):
- logins and logouts;
- the R1 kill;
- the Dock sweep for P3;
- plugging in a second monitor;
- disabling dpms for the soak;
- starting Chromium on the live session;
- the Orca pass;
- enabling the plugin's frame log on the live compositor.

**Security review (R12)**: [GF-RQ-003](07-FINDINGS-REGISTER.md#gf-rq-003-the-wi-fi-password-sheet-loses-the-security-type-behind-a-long-network-name-r12) (H-10), [GF-RQ-404](07-FINDINGS-REGISTER.md#gf-rq-404-the-security-process-logs-created-graphical-object-was-not-placed-in-the-graphics-scene-for-lockstills-r12) (O-03), the allowlist and sources of [GF-RQ-405](07-FINDINGS-REGISTER.md#gf-rq-405-omarchy-461-is-installed-no-drift-lock-and-no-allowlist-release-names-any-46-tree) (M-06), and any timer
change from [GF-RQ-202](07-FINDINGS-REGISTER.md#gf-rq-202-p1-leaves-out-the-security-process-which-idles-above-the-ui) (D-03).

## 7. Outside the product tree

| Item | Status (from the brief, not verified by this document) | Smallest action | Before |
|---|---|---|---|
| Website PR #10 (`grassfieldhq/website`) | blocked: a Next.js security advisory stops its build | update Next.js to the release named by the advisory; check that the build passes | any public announcement |
| PR #98, the Horizon mark | open, CI green, on-screen captures awaited | the captures in light and dark at 1x and 1.25; then the merge decision | D1b's captures and D1c's packet |

## 8. How an item closes

An item closes only with the validation it names, run on the code that ships. Its finding in `07` gets a dated status note; the
entry is never rewritten. A measurement row closes with an archived run that records its conditions. A run with the panel off,
another agent's load, or a session younger than the protocol allows is a proxy, not a verdict.

## 9. What the final version still needs

1. The results of every row of § 4, with conditions, and the gate table of § 2 filled from archived runs on the release
   candidate.
2. The owner decisions OD-1 to OD-13, recorded with their dates, and each item's class revised where a decision or a measurement
   moved it (the escalation rule).
3. A re-based audit on `main` at `410b321b2` or later: the Users pane covered, and the corrections of phases B to D checked.
4. The outcome of M-13 to M-15, and the status of PR #98 and the website's PR #10.
5. Each mandatory item marked closed, with the commit and the validation that closed it.

## Owner decisions of 2026-12-14

| Decision | Answer | Effect on this roadmap |
|---|---|---|
| OD-1, P5's start point | Measured from the shell's launch, not from the login. The budget is set after the start-time work (aimed at 3–4 s). | M-02 becomes a gate change (ADR-0006 amended, `session-start.sh` start point); M-03 targets the QML load (9.13 s cold after an update, 3.9–7.9 s warm) and the wallpaper wait. |
| OD-4, the Chromium stand-in in existing profiles | Impose Grassfield's appearance in every profile, including one with a user colour theme. | M-05: the stand-in rewrites the profile Chromium opens (`Local State`'s last used, GF-RQ-402) and every other profile, and clears the user colour theme keys so the GTK appearance applies. The page says so (no silent loss). |
| OD-8, the Horizon mark before D1c | Merge PR #98 and ship it in unannounced beta rcs before D1c. D1c stays required before 1.0 and any announcement; the website keeps the old mark until D1c. | PR #98 merges after its on-screen captures and counter-review; website PR #10 waits for D1c. |
| OD-6, test packages | The owner installs orca, weston and xorg-server-xvfb. | M-12 (Orca pass) and the headless tests now SKIPPED become runnable. |
