# Gate tooling (GF-008, D-6)

How each measurable gate of master-prompt section 10 is run. Every tool prints numbers, sample counts and the threshold,
and ends with a verdict. Exit codes: 0 PASS, 1 FAIL, 2 INCONCLUSIVE or usage error (no valid evidence is never a pass).
All of them are registered in `tests/inventory.json`; the pure logic is tested offline by `tests/shell/gates.sh`
(part of `just test`). Bare commands (outside the Claude sandbox) are marked.

| Gate | Command | Notes |
|---|---|---|
| P1† idle CPU, <= baseline + 0.5 pt; + 1 pt on battery in Low Power Mode (Q-166) | `just gate-idle --nested` (this tree's nested session) or `just gate-idle --real [--baseline-pid PID]` (the owner's session, read only) | utime + stime from `/proc/<pid>/stat` of grassfield-shell, the security process (its other half, ADR-0041 S2) and the menu bridge over 600 s (`--seconds`), each found by its unit's main process (one missing is INCONCLUSIVE); the desktop must be idle; `--nested` and windows shorter than 600 s are "PROXY, NOT VERIFIED" (exit 2): PASS only for the owner's real session over 600 s; bare. Under each process, what the programs it started and that ended used, in the window and since it began (GF-RQ-401: a login's work is done by such programs; read, not judged). Measure at least 15 minutes after the login |
| P2 memory, <= baseline + 150 MB | `just gate-rss --real --baseline-pid PID` (omarchy-shell in the Omarchy session) or `--baseline-mb 458` (ADR-0006's measured omarchy-shell RSS) | VmRSS (and PSS); without a baseline the verdict is INCONCLUSIVE; bare |
| P3† frames on time, >= 95 % within 1.2 refresh periods (ADR-0006 as amended 2026-11-19) | `just gate-frames --real [dock, overview, apps or all] [N=20]` (`all` plays the gestures of P3s too) (the owner's session), `just gate-frames [--nested]` (this tree's nested session), `just gate-frames --proxy` (fallback) | the probe `tests/tools/presentprobe` (a 1x1, almost transparent overlay layer surface that commits on every frame callback) records the `wp_presentation` feedback of every frame; `scripts/gates/frame_pacing.py` judges the frames in each request's window (request + 250 ms + the animation's token duration + 100 ms; the Dock: its sweep + `motion.fast`) against the output's own refresh period (20.0 ms at 60 Hz, 10.0 at 120, 8.3 at 144, 5.0 at 240) and prints the share on time, p50/p95/p99, the worst stall, the missed frames; 100 intervals minimum; frames the probe itself handled late (a loaded CPU) are left out, more than 5 % of them is INCONCLUSIVE. `--real`: the Overview and Apps opened and closed through the shell's IPC, the Dock swept by hand when asked; the only mode that can PASS. `--nested`: "NESTED, NOT VERIFIED" or "NESTED FAIL" (the nested output is paced by its host). `--proxy`: the shell's render-thread time, "PROXY, NOT VERIFIED" or "PROXY FAIL", never a PASS (also used by `--nested` when the probe cannot run). Offline test: `tests/shell/frame_pacing_probe.sh` (recorded probe runs at 60, 120, 144 and 240 Hz, `tests/fixtures/frame-pacing/`); bare |
| P3s signature gestures on time, >= 99 % within 1.2 refresh periods (owner decision Q-57, 2026-12-12): the Overview, a desktop switch, Sprout and a window resize; P3 stays at 95 % for everything else | `just gate-frames --real [overview, desktop-switch, sprout or resize] [N=20]` (the owner's session; the resize is made by hand for 10 s when asked), `just gate-frames [--nested]` the same (the scripted pointer resizes); `--proxy` does not see the last three | the same probe and judge as P3: `scripts/gates/frame_pacing.py` judges a surface whose name, or a window whose mark label, is `overview`, `desktop-switch`, `sprout` or `resize` (its `SIGNATURE`) against `--signature-share` 99, any other against `--min-share` 95; a record that holds both is judged per class and passes only when each does; `--nested` and `--proxy` never pass it. The harness plays the last three with a window of its own (`tests/tools/presentprobe/gesturewindow.c`, a program that already runs, so no application's start is in the frames; a title too long for its bar): the desktop switch by the shell's own keys' path, there and back; Sprout announced to the plugin as the Dock announces it, from the bottom centre of the display, and judged from the opening for `motion.sproutDuration` + 100 ms; the resize by the window's edge. A gesture that was not played is INCONCLUSIVE, never on time: a desktop that does not change, Reduce Motion, a plugin without `sprout`, a window resized for less than 70 % of the 10 s. Offline test: `tests/shell/frame_pacing_probe.sh` (the 60 Hz record at 97.5 % passes as Apps and fails as the Overview; `weston-60-signature.marks` puts both classes in one record; `sway-60-*` are the three gestures as the harness played them on a private headless sway, references for the judge and not measurements of Grassfield) |
| P4 the files of a search on the screen within 300 ms of the key, on 100,000 files (`docs/specs/search.md` S5); the applications within 50 ms per key (S2); 95 % of the searches | `just gate-search --nested` (this tree's nested session on a folder of 100,000 files made for it), `just gate-search --real` (the owner's session, the searches typed with the running version, read only); without either, the file provider alone | the shell's own lines: `search keystroke->files N ms, M files via index`, from the key to the frame that shows the first files (`shell/search/FilesFrame.qml`; the 100 ms the search waits after a key included), and `search keystroke->results N ms` (computed, render not included). `--nested` types 40 searches, about a minute once the session is up. `--real` needs 20 searches that found files, and has "NO VERDICT" within the limit on a home folder of fewer than 100,000 files; over the limit is a FAIL everywhere. Told apart and not judged: files only the reading of the whole disk found, and searches in what files hold, which wait for the sentence. The provider alone is "PROXY". It prints the power it ran on; the limits are the same on battery. Offline tests: `tests/shell/gate_tools.sh`, `tests/shell/search_files_time.sh` (the real Search on a small folder); bare |
| P5† the shell's launch to usable: a median of 4 s on mains, 6 s on battery in Low Power Mode (OD-1, Q-166, ADR-0006 as amended 2026-12-29) | `just gate-startup [--boots N] [--power mains\|battery]` | journal: the first start of `grassfield-shell.service` after the login to the shell's `grassfield-shell: usable` line (menu bar and Dock of every output drew a frame); prints the total from the login (uwsm's start line) and every phase too; the journal does not say the power of a login: this boot's is taken to be on the power of now, several boots or a file have no verdict (exit 2) without `--power`; `--max-s N` compares with a bound of one's own and is never the verdict; the last login never usable is a FAIL; a shell without the marker is INCONCLUSIVE; bare. Last measured on the test laptop with rc11 (median 13.8 s from the login) and rc14 (18.05 s from the login, 12.46 s from the shell's launch). On 2026-12-26 in the audit's virtual machine (two processors, no graphics card: only the differences count): the login after an update 96.2 s before and 76.1 s after the changes of A11-04 and A11-59 (every unit started at once, the interface shipped compiled, what nobody asks for at login built later), the time from the session's target to the shell's process 8.6 to 11.7 s before and 2.6 to 6.8 s after, a later login unchanged (55 to 64 s, then 55 to 73 s with noise): there the processor is the limit. To be measured on the laptop |
| A1 a screen reader announces every control (cahier R-8.2): no control without a name, and a listening with Orca | `just gate-a11y [shell] [settings] [app] [--only REGEX]` for the names; the listening is the owner's | opens the shell's surfaces, every pane of Settings and the applications in this tree's nested session (`tests/visual/a11y-surfaces.txt`), reads what each exposes over AT-SPI on the nested private bus (`tests/visual/a11y-inventory.py`) and lists the controls without a name, with their place and what they are in. PASS: every surface was read and every control has a name; FAIL: one has none; INCONCLUSIVE: a surface did not open or a program is not built; what needs a battery, a player or a second keyboard layout is told apart; a part of the surfaces has no verdict. It does not see what is not exposed at all (the static scan of `docs/release-quality/10-ACCESSIBILITY.md` does), nor say whether a name is a good one. About four minutes. Offline test: `tests/visual/test_a11y_inventory.py`, which also holds the list to the panes and the popups; bare |
| Q1 lint | `just check` (qmllint and `scripts/dev/tidy.sh`) | tidy runs over every compositor translation unit; a passing run is stamped, `scripts/dev/tidy.sh --force` re-runs |
| Q3 coverage >= 70 % | `just coverage` | gcov JSON summary (`scripts/gates/coverage_report.py`) of `compositor/src/core` and the menu bridge logic; the Hyprland glue and the bridge's Bridge/main/LauncherWatcher are listed as not measured |
| local CI | `just release-check [--rc-headers ROOT] [--rc]` | clean build of `git archive HEAD`: `just check`, `scripts/dev/check-version.sh --release` (no notes left under the changelog's "## Unreleased"; run before tagging), `just test`, coverage, gitleaks of the history, plugin build (and against rc-channel headers when given; with `--rc` the rc-channel gate below too); the summary lists the skipped cases of `just test`; bare |
| D1a difference from macOS, colours (ADR-0068 D-8) | `python3 -m unittest tests/visual/test_contrast_tokens.py` (the extended `test_no_token_copies_a_macos_system_colour`) and the provenance test, from lot 1 | every chromatic token colour at CIE76 ΔE ≥ 9 from the reference list (the 62 macOS colours of the test plus the 48 HIG system colours), neutrals under 0.08 HLS saturation exempt; identity colours (accents, Terre, the capsule's) ≥ 20; no new or changed token whose source cites macOS (cahier R-5.1.2) |
| D1b difference from macOS, blind test | `docs/testing/d1-protocol.md` | at least 8 people, 4 of them Mac users, three captures; ≥ 7 of 8 say "not a Mac" within 3 s, ≥ 6 of 8 recognise Grassfield within 5 s; first run at the end of lot 3, report in `docs/testing/runs/`; bare (people) |
| D1c legal review | closed by the owner on 2026-12-27 without a lawyer (cahier § 11, Q-155; ADR-0109) | was: before any public release |
| CI | `.github/workflows/ci.yml` (pull requests, pushes to main) | a throwaway `archlinux:latest` container (no option, device or host mount): `scripts/gates/ci.sh setup` installs the PKGBUILD's makedepends and the desktop package's depends from current Arch, `ci.sh toolkit` the audit's toolchain pinned by sha256 (the Hyprland 0.56.2 stack from the Arch archive, Omarchy's Quickshell 0.3.2.r7), then as the unprivileged user `builder`: `just check` when `compositor/` changed (clang-tidy) or `just check-quick`, and `just test`; the test summary and the logs are uploaded (artifact `ci-summary-<run>`) and shown on the run page. Replay here: `just ci check [BASE]`, `just ci test` (docs/testing/README.md "CI") |
| T-5, T-10, C3 rc-channel toolkit | `just gate-rc [--only lint,test,plugin] [--channel rc\|stable]` | a throwaway Arch container set up as an Omarchy machine of the channel (`[omarchy]` first, Omarchy's own Quickshell build; Arch's repositories from the channel's dated mirror; ADR-0041 step 2c): the QML lint against the rc Quickshell's qmltypes, the offscreen suites (data, logic, headless) on the rc Qt, Quickshell and KDE Frameworks, the plugin build and its unit tests against the rc Hyprland headers; the report (`.dev/rc-toolkit/<timestamp>/`, `summary.json` for the watch job of ADR-0033 f) names the toolkit and what moved against this machine; INCONCLUSIVE without docker; bare |
| C1 soak | `tests/compositor/soak.sh [seconds] [stages]` | aims at each window's real titlebar; counts effective actions; FAIL on a shell restart, an RSS slope above `SOAK_MAX_RSS_MB_H` (10), an unreadable log; HARNESS ERROR (exit 2) when an action type never took effect; bare, nested |
| GF-013 version agreement | `just gate-version --nested` or `--installed` | VERSION is the reference; PASS needs every source of the mode (nested: menu bridge and plugin; installed: About file, pacman for both packages, bridge, plugin from `hyprctl grassfield`); a missing one is INCONCLUSIVE (exit 2), a differing one FAIL; bare |
| off-machine copy | `just backup DIR` | git bundle of every ref, verified, with its SHA-256 |

**P1 without a real session.** `tests/integration/shell_at_rest.sh` starts the whole UI shell on a private headless sway and counts the frames Qt draws: none
while nothing moves, with each of five panels closed, open and closed again. It finds an animation or a timer that never ends; it measures no processor time,
knows nothing of the compositor or the extension, and passes no gate. It is skipped where sway is not installed, the CI included.

**Mains and battery** (owner decision Q-164; ADR-0006, amendment of 2026-12-28 on the power). P1, P3 and P5 are measured twice: on mains with the Balanced
profile, and on battery in Low Power Mode. Each tool prints the power it ran on (`gate_power` in `scripts/gates/lib.sh`: the kernel's power supplies and
`powerprofilesctl get`), P1 and P3 read it at the start and at the end. Both powers have a verdict (owner decision Q-166; ADR-0006, amendment of 2026-12-29): P3 is held to
the same share on battery, P1 to one point instead of half, P5 to 6 s instead of 4. Any other power, and one that changed on the way, gives the numbers and "MEASURED,
NO VERDICT" (exit 2).

R1 to R3 have no complete tool yet (GF-008 remains open for them).

### The ten-minute check
Run by the owner on every published candidate, after an update and a restart: on mains in Balanced, then on battery in Low Power Mode. One command, without the
source tree, in a terminal of the Grassfield session:

    curl -fsSL https://raw.githubusercontent.com/grassfieldhq/grassfield/main/scripts/gates/ten-minutes.py | python3 -I -

(`just gate-ten-minutes` from a source tree.) A little over a minute without touching the computer. It prints the start of the session (P5's figure), Apps and
Search opened ten times each by the shell's own clock and from outside, how often the shell's own limits held it back, what the programs the shell started
cost since the login (GF-RQ-401), the busiest programs, and two versions side by side: the same check on an earlier version on the same power, and everyday
use over the last 30 days, version by version. It reads the user's journal and writes two lines to it, so the next candidate finds these openings; it keeps no
file and sends nothing. "Asked->answered" holds the start of the `qs` program that carries the request: it compares two versions, it is not what a click takes.
Restart the computer first: the start it prints is the boot's first, and it says so when that was an earlier version's.
It ends with **PASS, FAIL or NO VERDICT** (exit 0, 1, 2), by the owner's thresholds (Q-166; ADR-0006, amendment of 2026-12-29): the start within P5's budget, 95 % of the
openings of Apps and of Search within 300 ms (`docs/specs/apps.md` A10; one that did not show is not within), and nothing slower than in the earlier version, a
median more than a fifth and more than 20 ms above. A FAIL is corrected before the next step. Offline test: `tests/shell/ten_minutes.sh` (stand-ins for the journal, the shell and the power).

### When a heavy site or app brings something down
`scripts/gates/heavy-load.py`, one file like the ten-minute check, run in the session during the heavy work itself (a video call). It only reads: the starts of the computer that
ended without shutting down, the desktop's sessions that were not asked to end, the programs that crashed and in which functions, what the kernel said of memory, the graphics card, heat and disks,
and the session's services that failed, over seven days; then, for thirty seconds, the processor's speed and heat, the memory, the disk, how long programs wait for each,
who uses the most, and how long the compositor takes to answer. It has no verdict: it says where to look (URR-077). Offline test: `tests/shell/heavy_load.sh`.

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

Since 2026-12-28 Search, Overview and Apps are dropped 10 min after their last use (ADR-0056 amendment 4): measure P2 before their first use
or 10 min after the last.

The security process stayed at 117 to 131 MB unlocked throughout. What remains per output is the wallpaper, the desktop
icons, the Dock and the menu bar windows; the icons' full-screen transparent window alone is about 50 MB per output on this
bench (824 -> 670 MB on three outputs without it), the next candidate (drawing the icons in the wallpaper's window). The
memory the threaded render loop kept after an unplug was jemalloc's (Quickshell's allocator) dirty pages in the arenas of the
exited render threads: an explicit purge (`mallctl("arena.4096.purge")` through gdb) took the shell from 786 to 559 MB.
