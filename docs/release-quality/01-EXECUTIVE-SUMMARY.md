# Grassfield 1.0 release-quality audit: 01, executive summary

**Interim, 2026-12-14.** This version is written before the on-screen and hardware work is finished. Every statement below says
whether it was measured, confirmed in the code, a prior claim or NOT TESTED. Section 9 lists what the final version still needs.

- **Audited code.** `main` at `79600358b` (1.0.0-rc14), plus live read-only measurements of the owner's session on the installed
  rc14 packages.
- **Sources.** `00-INVENTORY.md` (stage 1), `02` to `06` (stages 2 to 4), `07-FINDINGS-REGISTER.md` (39 findings),
  `09-TEST-RESULTS.md`, `10-ACCESSIBILITY.md`, `11-LIVE-MEASUREMENTS-RC14.md`. The corrective plan is
  `08-RELEASE-QUALITY-ROADMAP.md`.
- **Words.** *Measured*: a number from a run, with its conditions. *Confirmed*: read in the code or shown by a capture.
  *Hypothesis*: a likely cause, not shown. *NOT TESTED*: in scope, not run. *Prior claim*: from an earlier document, not re-run.

---

## 1. Readiness verdict

**Is Grassfield 1.0 ready to deliver a polished, coherent, fluid and reliable desktop experience on real Linux hardware? No,
not yet.**

The feature list is complete, and the work behind it is careful. But the release rule is that every gate passes (CLAUDE.md § 6),
and today:

- one gate **fails**: P5. A login takes 11.65 to 18.05 s against a 2 s budget;
- six gates **have no verdict**: P1, P3, P3s, R1, C1 and Q3;
- D1b and D1c have **not been run**;
- the Overview, a signature surface, has a **confirmed visible defect**;
- the default browser does not reach the form the owner decided for it;
- the product has run on **one Intel laptop** only, and **no screen reader** has ever been used on it.

| Quality asked | Verdict | Basis |
|---|---|---|
| Polished | **Partly.** Most surfaces render as the design system specifies at scales 1, 1.25 and 1.5, in both appearances and in French. Some confirmed defects remain: | |
| | the Overview draws no title-bar background on any window | [GF-RQ-300](07-FINDINGS-REGISTER.md#gf-rq-300-in-the-overview-no-window-has-its-title-bar-background) (P1) |
| | Chromium, the default browser, does not reach the form decided in Q-43 | [GF-RQ-100](07-FINDINGS-REGISTER.md#gf-rq-100-an-existing-chromium-profile-gets-its-own-frame-with-chromiums-classic-controls-not-the-capsule), [GF-RQ-402](07-FINDINGS-REGISTER.md#gf-rq-402-the-chromium-stand-in-edits-default-not-the-profile-chromium-opens) |
| | Memos cuts its first-run text | [GF-RQ-305](07-FINDINGS-REGISTER.md#gf-rq-305-memos-first-memo-cuts-its-own-welcome-text-at-the-default-size) |
| | one control blurs at the owner's 1.25 scale | [GF-RQ-301](07-FINDINGS-REGISTER.md#gf-rq-301-the-selected-segments-label-sits-on-half-device-pixels-at-125) |
| | an off switch sits at 1.25:1 against its surface | [GF-RQ-004](07-FINDINGS-REGISTER.md#gf-rq-004-the-off-switch-is-nearly-invisible-in-the-light-appearance) |
| | third-party windows have never been seen on Hyprland | [GF-RQ-101](07-FINDINGS-REGISTER.md#gf-rq-101-the-portal-chain-of-third-party-theming-has-never-run-on-hyprland) |
| Coherent | **Yes on the evidence, with small gaps.** Tokens, lints, i18n and the D1a scan all pass. The gaps: | |
| | two conflicts between the governing documents | [GF-RQ-002](07-FINDINGS-REGISTER.md#gf-rq-002-two-accent-fills-in-the-dark-appearance), [GF-RQ-005](07-FINDINGS-REGISTER.md#gf-rq-005-whats-new-title-fraunces-in-the-cahier-inter-in-the-design-system-and-the-code) |
| | one token source names an Apple product, and the test that should catch it cannot | [GF-RQ-304](07-FINDINGS-REGISTER.md#gf-rq-304-a-token-source-names-an-apple-product-and-the-provenance-test-cannot-see-it) |
| Fluid | **Not demonstrated.** P3 and P3s have never run on hardware; the last recorded nested P3 run failed when closing the Overview (41.9 to 82.1 %, October, prior claim). The session takes 6 to 9 times its start budget. | [GF-RQ-200](07-FINDINGS-REGISTER.md#gf-rq-200-p5-fails-on-the-real-journal-1165-to-1670-s-against-2-s), [GF-RQ-203](07-FINDINGS-REGISTER.md#gf-rq-203-one-gui-thread-renders-every-shell-surface-and-a-321-ms-step-is-still-on-it), [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict) |
| Reliable | **Encouraging, not established.** On rc14 since boot: no core dump, no QML runtime error, memory flat over 24 h (on rc11). The 8 h soak (C1) and the restart gate (R1) have never run. | [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict) |
| On real hardware | **One machine.** An Intel UHD 630 laptop, one output, 60 Hz. No AMD, no NVIDIA, no external monitor, no high refresh rate. | [GF-RQ-207](07-FINDINGS-REGISTER.md#gf-rq-207-hardware-coverage-is-one-intel-laptop-and-one-software-rendered-vm) |

In short: rc14 is a sound, coherent beta that works on the machine it was built on. It is not yet a 1.0 that the evidence shows
to be fluid and reliable elsewhere. The roadmap has 15 mandatory items: nine corrections and six gate or measurement campaigns.

## 2. General state

- **Findings.** 39 in all.
  - By severity: P0 none; P1 four; P2 twelve; P3 seventeen; P4 six.
  - By kind: 7 confirmed defects, 12 confirmed inconsistencies, 3 accessibility problems and 17 potential risks. A potential
    risk is a gap in what has been measured, not a failure that has been seen.
  - The four P1s:
    - the Overview's title bars ([GF-RQ-300](07-FINDINGS-REGISTER.md#gf-rq-300-in-the-overview-no-window-has-its-title-bar-background));
    - the session start ([GF-RQ-200](07-FINDINGS-REGISTER.md#gf-rq-200-p5-fails-on-the-real-journal-1165-to-1670-s-against-2-s));
    - the gates that have never produced a verdict ([GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict));
    - Chromium's window controls ([GF-RQ-100](07-FINDINGS-REGISTER.md#gf-rq-100-an-existing-chromium-profile-gets-its-own-frame-with-chromiums-classic-controls-not-the-capsule)).
- **What was looked at.**
  - On screen: 328 valid captures of the nested session's visual matrix (scales 1, 1.25 and 1.5; light and dark; English and
    French), plus 30 more surfaces at 1.25. Every capture was looked at.
  - Offscreen: 35 gallery captures at five scales.
  - Static and headless checks: every one run passed (`09` V-01 to V-29, T-01 to T-27, F-01 to F-23).
  - Live, read-only, on the owner's rc14 session with the panel on: P1, P2, P5, the journal and the health log (`11`).
- **What was not looked at.**
  - The visual matrix at scales 1.75 and 2, Reduce Transparency, 1366 × 768, the login screen and safe mode.
  - The real-session portal chain, the Orca screen reader, the soak, frame pacing, other GPUs and multiple monitors.
  - The reason in every case: the panel went off, or the step needs the owner, root access or hardware the project does not
    have.

### 2.1 Status changes after the register was written

| Change | Effect on this audit |
|---|---|
| **PR #97 merged** (the Users pane, R12 reviewed) into `main` on 2026-12-14, merge `410b321b2`. It came with a sidebar fix, `9bb009d0e`. | That fix corrects a Settings defect that is **not in the register**. Settings asked the sidebar to show the selected row before the list had its height, so General and the rows above Appearance opened scrolled out of view. They were 8 px out on rc14 and 40 px out once the Users row was added. It is fixed on `main` and pinned by `test_sidebarOpensAtItsTop`. The Users pane itself was never audited: it postdates `79600358b`. It also moves the Settings rows again, which makes the coordinate-driven visual scenarios even less reliable ([GF-RQ-302](07-FINDINGS-REGISTER.md#gf-rq-302-the-visual-scenarios-are-written-for-scale-1-and-some-no-longer-reach-their-target-at-any-scale)). |
| **PR #98 open**: the "Horizon" logo and the `GrassfieldMark` component. CI is green; the on-screen captures are still awaited. | Nothing in this audit covers the new mark; the rc14 captures carry the old one. If it merges before the legal review, the D1c packet must include it. |
| **The host now runs rc14 with Omarchy 4.6.1** (`pacman -Q`: `grassfield-desktop 1.0.0rc14-1`, `omarchy 4.6.1-1`). | Stage 3's real-session checks were blocked because the host ran rc11. They can run now. The Omarchy 4.6 drift is still open ([GF-RQ-405](07-FINDINGS-REGISTER.md#gf-rq-405-omarchy-461-is-installed-no-drift-lock-and-no-allowlist-release-names-any-46-tree)). |
| **The website's PR #10 is blocked**: a Next.js security advisory stops its build. This status comes from the brief; this document did not verify it. | Not a finding of the product. It must be cleared before any public announcement (`08` § 7). |

## 3. Major strengths (measured or confirmed)

1. **Design discipline that tools enforce.**
   - `just check-contrast`: 278 chromatic tokens, none under its floor; identity colours at 20.5 to 23.7 ΔE; 63 + 3 tests (V-01).
   - `just check-literals`: no literal values, with every lint passing its self-test (V-02).
   - No Apple name in any visible string; 1,056 files scanned (V-03).
   - Symbol strokes checked: 143 symbols and 34 bold twins (V-04).
   - French complete: 5,006 messages, 0 unfinished (V-05).
2. **Accessibility built in, statically.**
   - All 595 click targets were read, and every control is named (`10` § 1).
   - One focus-ring component, used 58 times, keyboard-only, with lints (`10` § 2).
   - Every one of 151 animation durations has its Reduce Motion form (`04` § 9).
   - Reduce Transparency, Increase Contrast and Text Size are forwarded by every app.
   - 18 headless accessibility suites pass (F-01 to F-18).
3. **The surfaces seen on screen hold.** In the nested captures at 1, 1.25 and 1.5:
   - the menu bar, menus, Dock forms, Quick Settings, the Feed, Calm, Search, Apps, the Switcher and the lock screen render as
     specified;
   - French fits everywhere it was captured (`02` § 9.3).
4. **Memory and stability on the real session (rc14, one output).**
   - P2 PASS: 500 MB against 608, and 524 MB while locked (L-03, L-04).
   - The security process is 37 MB smaller than on rc11.
   - No core dump since boot (L-14); 0 errors from the Grassfield units, 54 warnings, almost all harmless (L-12).
   - The 24 h memory log on rc11 is flat (D-06).
5. **A low idle cost once settled.**
   - In the quietest 241 s on rc14 with the panel on, the shell and the menu bridge used 0.249 % of a core and the security
     process 0.116 % (L-10).
   - This is a proxy, not a P1 verdict. The plugin animates nothing at idle (`04` § 8).
6. **Third-party theming exported correctly.**
   - 690 of 694 exported colours equal their tokens; the other 4 are explained (T-07).
   - 225 generated GTK 3, GTK 4 and libadwaita stylesheets parse with 0 errors (T-05, T-06).
   - The Qt file dialog reaches Grassfield's panel through the real portal frontend (T-27).
7. **The gates have real tools.**
   - P2, P3, P3s and P5 have honest tools: a run with no valid evidence never passes.
   - P5's tool caught the start-time failure on its first real run.

## 4. Critical weaknesses

### 4.1 Confirmed (shown by a capture, a run or the code)

| Weakness | Evidence | Finding |
|---|---|---|
| In the Overview, no window keeps its title-bar background. In light, the controls float white over the wallpaper, with white wedges at the corners. Every scale and appearance captured shows it. | `docs/release-quality/shots/onscreen-overview-titlebar-light-vs-dark.png` | [GF-RQ-300](07-FINDINGS-REGISTER.md#gf-rq-300-in-the-overview-no-window-has-its-title-bar-background) (P1; the cause is a hypothesis) |
| The session start fails P5. | measured: 18.05 s on rc14's first login (cold QML cache); 11.65 to 16.70 s on rc11 (median 13.83 s) | [GF-RQ-200](07-FINDINGS-REGISTER.md#gf-rq-200-p5-fails-on-the-real-journal-1165-to-1670-s-against-2-s), [GF-RQ-400](07-FINDINGS-REGISTER.md#gf-rq-400-the-first-login-after-every-update-compiles-the-shells-qml-at-start) |
| P5 cannot pass by fixing the shell alone. | computed from `05` § 5 and `11` § 2: about 5.1 to 5.9 s pass before the shell starts; from the shell's launch, the best login took about 6.5 s | [GF-RQ-200](07-FINDINGS-REGISTER.md#gf-rq-200-p5-fails-on-the-real-journal-1165-to-1670-s-against-2-s) |
| Chromium does not reach the form Q-43 decided. The stand-in edits the `Default` profile, while Chromium opens the last-used one (a second profile on the test machine). Existing profiles keep Chromium's own Classic controls in its own frame. | confirmed in the code and by a prior rc13 capture; NOT TESTED on screen for rc14 | [GF-RQ-100](07-FINDINGS-REGISTER.md#gf-rq-100-an-existing-chromium-profile-gets-its-own-frame-with-chromiums-classic-controls-not-the-capsule), [GF-RQ-402](07-FINDINGS-REGISTER.md#gf-rq-402-the-chromium-stand-in-edits-default-not-the-profile-chromium-opens) |
| P1's documented command cannot find the installed shell or the menu bridge. | measured: exit 2 on rc11 and rc14 | [GF-RQ-201](07-FINDINGS-REGISTER.md#gf-rq-201-just-gate-idle---real-cannot-find-the-installed-shell-or-the-menu-bridge) |
| No drift lock names Omarchy 4.6. On this machine `just check` fails, and on 4.6.x Software Update runs no migration unattended. Between 4.6.0 and 4.6.1, none of the 62 pinned files changed. | measured | [GF-RQ-405](07-FINDINGS-REGISTER.md#gf-rq-405-omarchy-461-is-installed-no-drift-lock-and-no-allowlist-release-names-any-46-tree), [GF-RQ-105](07-FINDINGS-REGISTER.md#gf-rq-105-omarchy-46s-qtengine-and-folio-are-unrecorded-gtk3-is-omarchys-value-is-no-longer-true) |
| Memos cuts its first-run text at the default window size. | capture at 1.25 | [GF-RQ-305](07-FINDINGS-REGISTER.md#gf-rq-305-memos-first-memo-cuts-its-own-welcome-text-at-the-default-size) |
| The selected label of a segmented control blurs at 1.25, the owner's scale. | capture | [GF-RQ-301](07-FINDINGS-REGISTER.md#gf-rq-301-the-selected-segments-label-sits-on-half-device-pixels-at-125) |
| The off switch in the light appearance is at 1.25:1 to 1.3:1 against its ground. | confirmed on a Mist surface; on a window, offscreen only | [GF-RQ-004](07-FINDINGS-REGISTER.md#gf-rq-004-the-off-switch-is-nearly-invisible-in-the-light-appearance) |
| One token source names an Apple product, and the provenance test does not see it. | read in the code | [GF-RQ-304](07-FINDINGS-REGISTER.md#gf-rq-304-a-token-source-names-an-apple-product-and-the-provenance-test-cannot-see-it) |
| The visual scenarios assume scale 1. Some no longer reach their target at any scale, and the day phase follows the real clock. With baselines approved from them, wrong states would become the reference. | captures | [GF-RQ-302](07-FINDINGS-REGISTER.md#gf-rq-302-the-visual-scenarios-are-written-for-scale-1-and-some-no-longer-reach-their-target-at-any-scale), [GF-RQ-303](07-FINDINGS-REGISTER.md#gf-rq-303-the-visual-captures-follow-the-real-time-of-day-not-the-frozen-clock), [GF-RQ-001](07-FINDINGS-REGISTER.md#gf-rq-001-no-approved-baseline-and-no-on-screen-pass-at-15-or-175) |

### 4.2 Not demonstrated (gaps in what was measured, not failures that were seen)

- **Fluidity.**
  - P3 and P3s have never run on hardware, and three of P3s's four scenarios are not written ([GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict)).
  - The shell draws every output on one GUI thread, and a 321 ms step still runs on it ([GF-RQ-203](07-FINDINGS-REGISTER.md#gf-rq-203-one-gui-thread-renders-every-shell-surface-and-a-321-ms-step-is-still-on-it)).
- **Endurance.** C1's 8 h soak and R1 have never run ([GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict)).
- **Multiple outputs.** Memory is over budget on the three-output proxy: 790 to 824 MB against 608. It has never been measured
  on a real external monitor ([GF-RQ-204](07-FINDINGS-REGISTER.md#gf-rq-204-memory-with-several-outputs-is-over-budget-on-the-proxy-and-never-measured-on-hardware)).
- **Hardware.** No AMD, NVIDIA, high-refresh, 4K or low-memory machine has been tried ([GF-RQ-207](07-FINDINGS-REGISTER.md#gf-rq-207-hardware-coverage-is-one-intel-laptop-and-one-software-rendered-vm)).
- **Screen reader.** Orca has never been run, and gate A1 has no tool ([GF-RQ-208](07-FINDINGS-REGISTER.md#gf-rq-208-the-screen-reader-has-never-been-run-and-a1-has-no-tool)).
- **Third-party windows on Hyprland.**
  - The portal chain has never run there ([GF-RQ-101](07-FINDINGS-REGISTER.md#gf-rq-101-the-portal-chain-of-third-party-theming-has-never-run-on-hyprland)).
  - Whether GTK 4 and libadwaita apps get one title bar (Papers, Omarchy's document viewer, among them) is NOT TESTED
    ([GF-RQ-102](07-FINDINGS-REGISTER.md#gf-rq-102-one-title-bar-for-gtk-4-and-libadwaita-apps-outside-s1b-is-untested-and-s1b-names-apps-omarchy-46-does-not-ship)).
- **The first minutes after login.** The shell uses about 1 % of a core for six minutes, and its child processes spend 53 s of
  CPU, outside every gate's window. The cause is not established ([GF-RQ-401](07-FINDINGS-REGISTER.md#gf-rq-401-the-first-minutes-after-login-cost-about-1--of-a-core-and-53-s-of-childrens-cpu)).

## 5. Release blockers

These items keep the public 1.0 from shipping under CLAUDE.md § 6 and the register's severity rules. Section 3 of `08` gives each
one's corrective action and its validation.

| # | Blocker | Kind | Findings |
|---|---|---|---|
| 1 | The Overview's title bars | confirmed defect, P1 | [GF-RQ-300](07-FINDINGS-REGISTER.md#gf-rq-300-in-the-overview-no-window-has-its-title-bar-background) |
| 2 | P5 fails; its start point and budget need an owner decision, then work on the start | gate FAIL | [GF-RQ-200](07-FINDINGS-REGISTER.md#gf-rq-200-p5-fails-on-the-real-journal-1165-to-1670-s-against-2-s), [GF-RQ-400](07-FINDINGS-REGISTER.md#gf-rq-400-the-first-login-after-every-update-compiles-the-shells-qml-at-start) |
| 3 | P1, P3, P3s, R1, C1 and Q3 have no verdict; P1's tool cannot find its processes; P3s lacks three scenarios | gates without a verdict | [GF-RQ-209](07-FINDINGS-REGISTER.md#gf-rq-209-five-performance-gates-have-never-produced-a-valid-verdict), [GF-RQ-201](07-FINDINGS-REGISTER.md#gf-rq-201-just-gate-idle---real-cannot-find-the-installed-shell-or-the-menu-bridge), [GF-RQ-202](07-FINDINGS-REGISTER.md#gf-rq-202-p1-leaves-out-the-security-process-which-idles-above-the-ui) |
| 4 | Chromium's frame and profile | confirmed inconsistency and defect | [GF-RQ-100](07-FINDINGS-REGISTER.md#gf-rq-100-an-existing-chromium-profile-gets-its-own-frame-with-chromiums-classic-controls-not-the-capsule), [GF-RQ-402](07-FINDINGS-REGISTER.md#gf-rq-402-the-chromium-stand-in-edits-default-not-the-profile-chromium-opens) |
| 5 | No 4.6 drift lock and no 4.6 migration allowlist (R12 for the allowlist) | confirmed inconsistency, on the update path | [GF-RQ-405](07-FINDINGS-REGISTER.md#gf-rq-405-omarchy-461-is-installed-no-drift-lock-and-no-allowlist-release-names-any-46-tree), [GF-RQ-105](07-FINDINGS-REGISTER.md#gf-rq-105-omarchy-46s-qtengine-and-folio-are-unrecorded-gtk3-is-omarchys-value-is-no-longer-true) |
| 6 | D1b (the blind test) and D1c (the legal review) | gates not run | none (CLAUDE.md § 6); [GF-RQ-304](07-FINDINGS-REGISTER.md#gf-rq-304-a-token-source-names-an-apple-product-and-the-provenance-test-cannot-see-it) must be fixed before D1c |
| 7 | No screen-reader pass, against R-8.2 | not demonstrated | [GF-RQ-208](07-FINDINGS-REGISTER.md#gf-rq-208-the-screen-reader-has-never-been-run-and-a1-has-no-tool) |
| 8 | Hardware beyond one Intel laptop, or a written owner decision to ship naming the hardware tested | not demonstrated | [GF-RQ-207](07-FINDINGS-REGISTER.md#gf-rq-207-hardware-coverage-is-one-intel-laptop-and-one-software-rendered-vm) |
| 9 | Each P2 finding is fixed or accepted in writing; Memos is the confirmed one | register rule for P2 | [GF-RQ-305](07-FINDINGS-REGISTER.md#gf-rq-305-memos-first-memo-cuts-its-own-welcome-text-at-the-default-size) and the other P2 findings in `08` |

## 6. Gates at a glance

The full table, with evidence, is in `08` § 2.

| Pass | Fail | No verdict | Not run |
|---|---|---|---|
| D1a (with a hole: [GF-RQ-304](07-FINDINGS-REGISTER.md#gf-rq-304-a-token-source-names-an-apple-product-and-the-provenance-test-cannot-see-it)); A2 (its tool; two marks outside its roles: [GF-RQ-004](07-FINDINGS-REGISTER.md#gf-rq-004-the-off-switch-is-nearly-invisible-in-the-light-appearance), [GF-RQ-103](07-FINDINGS-REGISTER.md#gf-rq-103-thin-marks-of-the-light-yellow-and-green-accents-at-1911-and-2331-in-gtk-and-libadwaita)); P2 (one output only); Q1 (prior claim, rc14 notes) | P5 | P1 (two 600 s runs fail as run, under the wrong conditions) | D1b, D1c, P3, P3s, R1, C1 (8 h), Q3, A1 (no tool), P4 (proxy only) |

R12: the direction change, PR #94 and PR #97 were reviewed. Three audit findings wait for the dedicated review: [GF-RQ-003](07-FINDINGS-REGISTER.md#gf-rq-003-the-wi-fi-password-sheet-loses-the-security-type-behind-a-long-network-name-r12),
[GF-RQ-404](07-FINDINGS-REGISTER.md#gf-rq-404-the-security-process-logs-created-graphical-object-was-not-placed-in-the-graphics-scene-for-lockstills-r12) and the allowlist part of [GF-RQ-405](07-FINDINGS-REGISTER.md#gf-rq-405-omarchy-461-is-installed-no-drift-lock-and-no-allowlist-release-names-any-46-tree).

## 7. Recommended priorities

In order. Stability and performance come before cosmetics.

1. **Measure now, on rc14, what decides the fixes.** The host runs rc14, so these can run today:
   - a second (warm-cache) login for P5;
   - a quiet 600 s P1 window;
   - P3 and the Overview's P3s;
   - P2 with an external monitor;
   - the real-session toolkit pass with the owner's Chromium.
2. **Settle the gate definitions.** These are owner decisions:
   - P5's start point and budget;
   - whether P1 counts the security process;
   - whether P2's budget is per session or per output.
3. **Fix the confirmed defects:**
   - the Overview title bars;
   - the Chromium stand-in;
   - Memos' first memo;
   - the token source that names an Apple product;
   - the Omarchy 4.6.1 lock and allowlist.
4. **Make the gates runnable:**
   - fix P1's process discovery;
   - write P3s's three missing scenarios;
   - make the visual scenarios scale-aware before any baseline is approved.
5. **Reduce the start time**, within the scope that step 1 shows.
6. **Cut a release candidate** (it will carry the Users pane, and the Horizon mark if it merges). Then:
   - run every gate on it and archive the runs;
   - do the screen-reader and hardware passes;
   - run D1b, then D1c.

## 8. What the evidence does not support

These must not be read as results:

- **Causes not shown.**
  - [GF-RQ-300](07-FINDINGS-REGISTER.md#gf-rq-300-in-the-overview-no-window-has-its-title-bar-background)'s cause (a clip box in the Overview's sub-pass) is a hypothesis.
  - How much of rc14's 9.13 s QML phase is compilation is not established ([GF-RQ-400](07-FINDINGS-REGISTER.md#gf-rq-400-the-first-login-after-every-update-compiles-the-shells-qml-at-start)).
  - What the shell's child processes do in the first minutes is not established ([GF-RQ-401](07-FINDINGS-REGISTER.md#gf-rq-401-the-first-minutes-after-login-cost-about-1--of-a-core-and-53-s-of-childrens-cpu)).
- **P1 has not passed.** The 0.249 % figure is a 241 s proxy, and both 600 s runs on rc14 were taken while other work was
  running.
- **P2 has passed on one output only.** The multi-output proxy is over budget.
- **No toolkit result on screen.** "Third-party apps match Grassfield" is verified for the exported colours only; nothing has
  been seen on screen on Hyprland.
- **Nothing beyond the Intel laptop.** No statement about fluidity on AMD, on NVIDIA or at high refresh rates is supported.

## 9. What the final version still needs

1. **A re-run on current code.** A new audit base on `main` at `410b321b2` or later (the Users pane and the sidebar fix): the
   static checks again, and on-screen captures of the Users pane.
2. **The owed measurements.** Every row of `08` § 4 run, each with its conditions recorded.
3. **Gate verdicts.** A verdict for every gate on the release candidate, archived in `docs/testing/runs/`.
4. **The rest of the on-screen work.**
   - Stage 2: scales 1.75 and 2, Reduce Transparency, the light-French and dark extras, 1366 × 768, the login screen, safe mode,
     Reduce Motion in the compositor, live A2 on worst-case wallpapers, and the pixel probes (V-30 to V-39).
   - Stage 3: T-28 to T-34.
   - Stage 4: N-01 to N-14.
5. **Hardware.** The hardware rows of `06` § 3 that the owner decides to cover.
6. **Outcomes.**
   - The Orca pass, and the AT-SPI inventory adopted as A1's tool.
   - D1b's report and D1c's result.
   - PR #98's captures and decision; the website PR #10 cleared.
7. **Closures.** Each mandatory item of `08` closed with its own validation, the owner decisions of `08` § 6 recorded, and the
   readiness verdict above revised.
