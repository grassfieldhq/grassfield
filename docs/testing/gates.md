# Gate tooling (GF-008, D-6)

How each measurable gate of master-prompt section 10 is run. Every tool prints numbers, sample counts and the threshold,
and ends with a verdict. Exit codes: 0 PASS, 1 FAIL, 2 INCONCLUSIVE or usage error (no valid evidence is never a pass).
All of them are registered in `tests/inventory.json`; the pure logic is tested offline by `tests/shell/gates.sh`
(part of `just test`). Bare commands (outside the Claude sandbox) are marked.

| Gate | Command | Notes |
|---|---|---|
| P1† idle CPU, <= baseline + 0.5 pt | `just gate-idle --nested` (this tree's nested session) or `just gate-idle --real [--baseline-pid PID]` (the owner's session, read only) | utime + stime from `/proc/<pid>/stat` of grassfield-shell and the menu bridge over 600 s (`--seconds`); the desktop must be idle; `--nested` and windows shorter than 600 s are "PROXY, NOT VERIFIED" (exit 2): PASS only for the owner's real session over 600 s; bare |
| P2 memory, <= baseline + 150 MB | `just gate-rss --real --baseline-pid PID` (omarchy-shell in the Omarchy session) or `--baseline-mb 458` (ADR-0006's measured omarchy-shell RSS) | VmRSS (and PSS); without a baseline the verdict is INCONCLUSIVE; bare |
| P3† frames on time, >= 95 % within 1.2 refresh periods (ADR-0006 as amended 2026-11-19) | `just gate-frames --real [dock, overview, apps or all] [N=20]` (the owner's session), `just gate-frames [--nested]` (this tree's nested session), `just gate-frames --proxy` (fallback) | the probe `tests/tools/presentprobe` (a 1x1, almost transparent overlay layer surface that commits on every frame callback) records the `wp_presentation` feedback of every frame; `scripts/gates/frame_pacing.py` judges the frames in each request's window (request + 250 ms + the animation's token duration + 100 ms; the Dock: its sweep + `motion.fast`) against the output's own refresh period (20.0 ms at 60 Hz, 10.0 at 120, 8.3 at 144, 5.0 at 240) and prints the share on time, p50/p95/p99, the worst stall, the missed frames; 100 intervals minimum; frames the probe itself handled late (a loaded CPU) are left out, more than 5 % of them is INCONCLUSIVE. `--real`: the Overview and Apps opened and closed through the shell's IPC, the Dock swept by hand when asked; the only mode that can PASS. `--nested`: "NESTED, NOT VERIFIED" or "NESTED FAIL" (the nested output is paced by its host). `--proxy`: the shell's render-thread time, "PROXY, NOT VERIFIED" or "PROXY FAIL", never a PASS (also used by `--nested` when the probe cannot run). Offline test: `tests/shell/frame_pacing_probe.sh` (recorded probe runs at 60, 120, 144 and 240 Hz, `tests/fixtures/frame-pacing/`); bare |
| P3s signature gestures on time, >= 99 % within 1.2 refresh periods (owner decision Q-57, 2026-12-12): the Overview, a desktop switch, Sprout and a window resize; P3 stays at 95 % for everything else | `just gate-frames --real overview` today (the harness's Overview scenario); the desktop switch, Sprout and resize scenarios are still to be added to `scripts/gates/frame-pacing.sh` (they need the session) | the same probe and judge as P3: `scripts/gates/frame_pacing.py` judges a surface whose name, or a window whose mark label, is `overview`, `desktop-switch`, `sprout` or `resize` (its `SIGNATURE`) against `--signature-share` 99, any other against `--min-share` 95; a record that holds both is judged per class and passes only when each does; `--nested` and `--proxy` never pass it. Offline test: `tests/shell/frame_pacing_probe.sh` (the 60 Hz record at 97.5 % passes as Apps and fails as the Overview; `weston-60-signature.marks` puts both classes in one record) |
| P5† session to usable, <= 2 s | `just gate-startup [--boots N]` | journal: uwsm start line to the shell's `grassfield-shell: usable` line (menu bar and Dock of every output drew a frame); a shell without the marker is INCONCLUSIVE; bare. Last measured on the test laptop with rc11 (median 13.8 s) and rc14: far from the gate. On 2026-12-26 in the audit's virtual machine (two processors, no graphics card: only the differences count): the login after an update 96.2 s before and 76.1 s after the changes of A11-04 and A11-59 (every unit started at once, the interface shipped compiled, what nobody asks for at login built later), the time from the session's target to the shell's process 8.6 to 11.7 s before and 2.6 to 6.8 s after, a later login unchanged (55 to 64 s, then 55 to 73 s with noise): there the processor is the limit. To be measured on the laptop |
| Q1 lint | `just check` (qmllint and `scripts/dev/tidy.sh`) | tidy runs over every compositor translation unit; a passing run is stamped, `scripts/dev/tidy.sh --force` re-runs |
| Q3 coverage >= 70 % | `just coverage` | gcov JSON summary (`scripts/gates/coverage_report.py`) of `compositor/src/core` and the menu bridge logic; the Hyprland glue and the bridge's Bridge/main/LauncherWatcher are listed as not measured |
| local CI | `just release-check [--rc-headers ROOT] [--rc]` | clean build of `git archive HEAD`: `just check`, `scripts/dev/check-version.sh --release` (no notes left under the changelog's "## Unreleased"; run before tagging), `just test`, coverage, gitleaks of the history, plugin build (and against rc-channel headers when given; with `--rc` the rc-channel gate below too); the summary lists the skipped cases of `just test`; bare |
| D1a difference from macOS, colours (ADR-0068 D-8) | `python3 -m unittest tests/visual/test_contrast_tokens.py` (the extended `test_no_token_copies_a_macos_system_colour`) and the provenance test, from lot 1 | every chromatic token colour at CIE76 ΔE ≥ 9 from the reference list (the 62 macOS colours of the test plus the 48 HIG system colours), neutrals under 0.08 HLS saturation exempt; identity colours (accents, Terre, the capsule's) ≥ 20; no new or changed token whose source cites macOS (cahier R-5.1.2) |
| D1b difference from macOS, blind test | `docs/testing/d1-protocol.md` | at least 8 people, 4 of them Mac users, three captures; ≥ 7 of 8 say "not a Mac" within 3 s, ≥ 6 of 8 recognise Grassfield within 5 s; first run at the end of lot 3, report in `docs/testing/runs/`; bare (people) |
| D1c legal review | the owner's counsel, on the new direction | before any public release (cahier § 11); bare |
| CI | `.github/workflows/ci.yml` (pull requests, pushes to main) | a throwaway `archlinux:latest` container (no option, device or host mount): `scripts/gates/ci.sh setup` installs the PKGBUILD's makedepends and the desktop package's depends from current Arch, `ci.sh toolkit` the audit's toolchain pinned by sha256 (the Hyprland 0.56.2 stack from the Arch archive, Omarchy's Quickshell 0.3.2.r7), then as the unprivileged user `builder`: `just check` when `compositor/` changed (clang-tidy) or `just check-quick`, and `just test`; the test summary and the logs are uploaded (artifact `ci-summary-<run>`) and shown on the run page. Replay here: `just ci check [BASE]`, `just ci test` (docs/testing/README.md "CI") |
| T-5, T-10, C3 rc-channel toolkit | `just gate-rc [--only lint,test,plugin] [--channel rc\|stable]` | a throwaway Arch container set up as an Omarchy machine of the channel (`[omarchy]` first, Omarchy's own Quickshell build; Arch's repositories from the channel's dated mirror; ADR-0041 step 2c): the QML lint against the rc Quickshell's qmltypes, the offscreen suites (data, logic, headless) on the rc Qt, Quickshell and KDE Frameworks, the plugin build and its unit tests against the rc Hyprland headers; the report (`.dev/rc-toolkit/<timestamp>/`, `summary.json` for the watch job of ADR-0033 f) names the toolkit and what moved against this machine; INCONCLUSIVE without docker; bare |
| C1 soak | `tests/compositor/soak.sh [seconds] [stages]` | aims at each window's real titlebar; counts effective actions; FAIL on a shell restart, an RSS slope above `SOAK_MAX_RSS_MB_H` (10), an unreadable log; HARNESS ERROR (exit 2) when an action type never took effect; bare, nested |
| GF-013 version agreement | `just gate-version --nested` or `--installed` | VERSION is the reference; PASS needs every source of the mode (nested: menu bridge and plugin; installed: About file, pacman for both packages, bridge, plugin from `hyprctl grassfield`); a missing one is INCONCLUSIVE (exit 2), a differing one FAIL; bare |
| off-machine copy | `just backup DIR` | git bundle of every ref, verified, with its SHA-256 |

P4 (Search latency), R1 to R3 and A1 have no tool yet (GF-008 remains open for them).

## P2 and the security process (ADR-0041 step 1; S2 of 2026-11-08)
P2 counts both Quickshell processes of the session: the UI (`grassfield-shell`) and the security process
(`grassfield-security`, the lock, idle and the sleep inhibitor since S2). `just gate-rss --nested` sums the security
process (this tree's `.dev/security.pid`, started beside the shell by `scripts/dev/shell-run.sh`) with the shell; with
`--pid` give both. Measurements so far:

| When | Where | Security process | UI | Notes |
|---|---|---|---|---|
| S1, 2026-10-31 (#72) | nested, the integrator | 157 MB RSS at idle (root hosting one IPC handler) | not taken | sets `MemoryHigh=320M`, `MemoryMax=640M` |
| S1 (main 8b04383c), 2026-11-08 | offscreen proxy in the agent's container, 15 s after start, three runs | 64.9-65.1 MB RSS, 27.2-27.5 MB PSS | cannot load offscreen (layer-shell windows) | `qs -p` of the root, `QT_QPA_PLATFORM=offscreen`, isolated homes and runtime directory, `/proc/<pid>/smaps_rollup` |
| S2 (feat/safe-mode-s2), 2026-11-08 | the same proxy, three runs | 108.4-117.0 MB RSS (median 110.2), 66.3-75.8 MB PSS (median 68.2), lock and idle loaded, unlocked | cannot load offscreen | about +45 MB RSS, +41 MB PSS (medians) moved out of the UI with the lock, idle and the inhibitor; nothing is drawn offscreen (no lock surfaces, no stills) |
| S2, nested | NOT VERIFIED (the integrator, bare) | expected about 202 MB unlocked; about 268 MB locked on two 4K outputs (stills about 33 MB each) | expected lower than before S2 by the lock module and its stills | `scripts/dev/nested-up.sh`, then `scripts/gates/rss.sh --nested --baseline-mb 458 --samples 6 --interval 10` unlocked, then `tests/visual/ipc.sh lock lock` and the same command locked |

The offscreen rows are a proxy of the QML objects and JavaScript only (no GPU or Wayland buffers); P2's verdict needs the
nested and real-session rows.

The security process's memory guard keeps the lock's former headroom until those rows exist: `grassfield-security.service`
has `MemoryHigh=1536M`, `MemoryMax=3G`, the values `grassfield-shell.service` gave the lock before S2 (the integrator's
decision on the opus review of 77a0ceb3, MAJOR-2: the lock is never throttled before it is measured). It is lowered only
after the nested `scripts/gates/rss.sh --nested`, locked and unlocked on two outputs, and the owner's
`systemctl --user show -p MemoryPeak,MemoryCurrent grassfield-security.service` after a lock and an unlock: then
`MemoryHigh` is set to at least twice the locked peak (memory.current counts page cache, kernel memory and the lock
surfaces' buffers, which RSS misses).

## P2 and the UI's surfaces (stability audit of 2026-11-30, Bug 4; measured 2026-12-01)

The audit's bench: the real UI shell and security process of this tree on a headless sway (1920x1080 outputs, the clients'
GL on llvmpipe, which puts the "GPU" memory in the RSS: absolute figures overstate a discrete GPU, the ratios and the growth
hold, and an integrated GPU takes that memory from the RAM anyway), a fake Hyprland IPC, session mode (GRASSFIELD_SESSION=1),
RSS from `/proc/<pid>/smaps_rollup` 30 to 45 s after the start. Not gate P2 (no Hyprland, no real GPU): a proxy that
discriminates the changes.

| Build | 1 output | 3 outputs | render threads (1 / 3 outputs) | an output plugged and unplugged, per cycle |
|---|---|---|---|---|
| main 0cffbcb (before) | 583 to 590 MB | 1156 MB | 6 / 16 | 583 -> 720 -> 767 -> 784 -> 789 MB (1 output, 4 cycles) |
| Overview chrome unmapped while closed | 509 MB | 990 MB | 5 / 13 | |
| + Search, Overview, Apps, OSD, switcher window built on demand, dropped 30 s after use | 481 MB | 970 MB | 4 / 12 | 970 -> 1075 -> 1103 -> 1121 MB (3 outputs) |
| + Qt's basic render loop in the UI process | 412 MB | 790 to 824 MB | 0 / 0 | 790 -> 799 -> 801 -> 807 MB (3 outputs) |

The security process stayed at 117 to 131 MB unlocked throughout. What remains per output is the wallpaper, the desktop
icons, the Dock and the menu bar windows; the icons' full-screen transparent window alone is about 50 MB per output on this
bench (824 -> 670 MB on three outputs without it), the next candidate (drawing the icons in the wallpaper's window). The
memory the threaded render loop kept after an unplug was jemalloc's (Quickshell's allocator) dirty pages in the arenas of the
exited render threads: an explicit purge (`mallctl("arena.4096.purge")` through gdb) took the shell from 786 to 559 MB.
