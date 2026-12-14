# Grassfield 1.0 release-quality audit: 05, performance (Audit D)

Stage 4 of the release-quality audit: the static and offline half of the performance audit. It collects every committed
measurement, measures what can be measured read-only on the owner's live session while its display is off, and writes the
plan for the measurements that need frames. Findings go to `07-FINDINGS-REGISTER.md` (GF-RQ-200 and later), the checks to
`09-TEST-RESULTS.md` (stage 4). The static reading of the shell's fluidity costs is in `04-FLUIDITY-AUDIT.md`. No product file
changed.

- **Tree.** Branch `docs/release-quality-perf` on `docs/release-quality-visual` (`f94d7e16c`), over `main` `79600358b`
  (1.0.0-rc14). Date 2026-12-13/14 (the sampling window crossed midnight).
- **Evidence.** `.claude/integrator/evidence/release-quality/perf/` in the main checkout (not committed): `logs/` (raw samples,
  gate outputs, the shell's health lines, the journal phases) and `tools/` (the read-only samplers and scans of this stage).
- **Status words.** As in `02-VISUAL-AUDIT.md`: **measured** (this stage took the number), **NOT TESTED** (in scope, needs
  frames or the owner; the command is given), **prior claim** (an earlier document, with its date and version, not re-checked).

---

## 1. Conditions of every number in this document

| Item | Value (read 2026-12-13/14) |
|---|---|
| Machine | Dell laptop, Intel i5-10400H (4 cores, 8 threads), Intel UHD Graphics CometLake-H GT2 (`i915`), 30 GiB |
| Panel | eDP-1 1920 × 1080 at 60.056 Hz, scale 1.25; **dpms off** for the whole stage (`hyprctl -j monitors`: `dpmsStatus: false`) |
| Power | no battery is exposed (`/sys/class/power_supply`: `AC`, two `ucsi` sources; the session journal skips the low-battery unit: `ConditionPathExistsGlob=/sys/class/power_supply/BAT*`) |
| Kernel | 7.3.6-15-omarchy |
| Omarchy | `omarchy 4.6.0-1` (greetd login) |
| Hyprland | `hyprland 0.57.2-12`, commit `11cbc6c5`, explicit sync supported |
| Qt | `qt6-base 6.12.1-1`, `qt6-declarative 6.12.1-1` |
| Quickshell | `quickshell 0.3.2.r7.g2b4501a-15` |
| Mesa | `mesa 1:26.3.1-3` |
| **Grassfield installed** | **`grassfield-desktop` and `grassfield-compositor` 1.0.0rc11-1** (`/usr/share/grassfield/VERSION`: 1.0.0-rc11). The audited tree is rc14: **every live number below measures rc11** |
| Session | logged in 2026-12-12 23:37, about 24.4 h old at the sampling start; one output; the owner's Settings app window open (pid 223031) |

Every live number is labelled **"live, rc11, idle, dpms off"**. With the display off nothing is composited or presented, so these
numbers say nothing about frames, the GPU or interaction; the CPU figures are a floor of the idle cost (timers, heartbeats,
IPC), not the P1 verdict.

## 2. Gate status at a glance

| Gate | Threshold | Status after this stage | Basis |
|---|---|---|---|
| P1 idle CPU | ≤ baseline + 0.5 pt of one core, 600 s, real session | **NOT VERIFIED; the gate's tool cannot run on an installed session** (GF-RQ-201). Proxy: 0.29 % (shell) + 0.00 % (bridge), live rc11, dpms off, 903 s | § 4 |
| P2 memory | ≤ 458 + 150 = 608 MB (shell + security, RSS) | **PASS on one output, live rc11, idle, dpms off**: 513 MB (shell 309 + security 203); multi-output never measured on hardware, proxy 790-824 MB (GF-RQ-204) | § 4, § 3 |
| P3 frames | ≥ 95 % within 1.2 periods, real | **NOT TESTED** (needs frames); never run `--real` | § 6 |
| P3s signature gestures | ≥ 99 % | **NOT TESTED**; three of its four scenarios are not written (`docs/testing/gates.md:13`) | § 6 |
| P5 session to usable | ≤ 2 s | **FAIL on the real journal, rc11**: 4 logins, median 13.83 s, 11.65 to 16.70 s (GF-RQ-200) | § 5 |
| R1 restart | ≤ 3 s | NOT TESTED (needs a kill of the live shell: owner) | § 6 |
| C1 soak | ≤ 10 MB/h, 8 h | NOT TESTED (nested, needs frames); the 8 h run never happened. The shell's own health log gives a 24 h memory trend of real use: flat (§ 4.3) | § 3, § 4.3 |
| P4 search | files ≤ 300 ms, apps ≤ 50 ms | NOT TESTED (proxy tool only) | § 6 |

## 3. Committed and recorded past measurements

All **prior claims**. "Stale" means measured on a build or stack that the release no longer runs: rc14 changed the shell since
rc11 and earlier, Hyprland moved from 0.56.2 to 0.57.2 and Omarchy from 4.5 to 4.6 around 2026-12-09
(`00-INVENTORY.md` § 7.1).

| Gate | Date | Version and stack | Conditions | Result | Source | Stale? |
|---|---|---|---|---|---|---|
| P1 | 2026-10 (GF-040 amendment) | pre-rc, Hyprland 0.56 | real session, how long not recorded | 0.25-0.33 % of one core | ADR-0006:57 | yes: rc14, 0.57.2, 4.6; the tool no longer finds the shell (GF-RQ-201) |
| P1 | as of 2026-10-24 | main `0054eb7` | | NOT VERIFIED | STATE:229 | — |
| P2 | 2026-10-17 | pre-rc | real session | about 296-311 MB (UI only, before the security process existed) | STATE:230 | yes |
| P2 | 2026-11-09 | rc7, Hyprland 0.56.2, Omarchy 4.5 | real session after 20 h, `rss.sh --real --baseline-mb 458 --samples 6 --interval 10` | shell 462 MB RSS / 356 PSS + security 99 / 25 = 562 ≤ 608, PASS | STATE:920-922 | yes |
| P2 proxy | 2026-12-01 | main before rc12 | headless sway, llvmpipe, fake Hyprland IPC | 1 output 412 MB; **3 outputs 790-824 MB**; +17 MB over three plug cycles (790 → 807) | `docs/testing/gates.md:52-70` | proxy, not the gate; never re-measured on hardware |
| P2 security proxy | 2026-11-08 | S2 branch | offscreen, no surfaces | 108-117 MB RSS | `docs/testing/gates.md:36-40` | proxy |
| P3 nested | 2026-10-24 | part B branch | nested, under load | Overview open 95-100 %, Apps 97.6-100 %, Dock 96.5 %, **Overview close 41.9-82.1 % FAIL** | STATE:231 | yes; nested is never a verdict |
| P3 nested | undated | | nested | Overview close with no window 70.6 % | STATE:7385 | yes |
| P3 real | never | | | "Open: the owner's first real-session run" | ADR-0006:116-118 | — |
| P5 | never verified | | | NOT VERIFIED in rc10 to rc14 notes | STATE:234; `docs/release/1.0.0-rc14-notes.md:57` | measured here (§ 5) |
| Start, nested proxy | 2026-11-10 | pre-rc8 | nested, load 3-5, warm cache | launch to "started" 2.31 s median (2.84 before ADR-0056 amendment 1); Apps 280 ms, Switcher 140, Search 103, Overview 71, OSD 47 of a 2.66 s start | ADR-0056:137-141, 205-208 | yes |
| Cold open after linger | 2026-12-01 | main before rc12 | headless sway, llvmpipe | request to built: Overview 4-7 ms, Apps 16-41 ms, Search 32 ms; Overview chrome's first frame 74-107 ms | ADR-0056:243-245 | proxy |
| Apps rebuild | 2026-11-10 | | nested | `AppsController.rebuildApps` (75 apps) one 321 ms main-thread step about 4 s after start | ADR-0056:210-212 | the code is still one step (`shell/apps/AppsController.qml:207-240`) |
| First install start | 2026-11-11 | rc7, Omarchy 4.5.0-3, Hyprland 0.56.2, Qt 6.12.0 | VM: q35/KVM, 4 vCPU, 6 GiB, `virtio-vga` (no GPU acceleration) | "started" 13:14:10 → "usable" 13:14:17 (7 s, first boot after install) | `.claude/integrator/vm/logs/run7/r-check.log` | yes |
| C1 | about 2026-10-19 | | nested | 1,260 s PASS | STATE:91-99 | yes |
| C1 | 2026-10-30 / 2026-11-09 | | nested | 600 s harness error; "soak FAIL (load 31)" | STATE:927, 2633-2636 | yes |
| C1 8 h | never | | | | STATE:240 | — |
| Q1 | rc14 | | offline | qmllint 1,075 files 0 warnings; tidy 85 files 0 findings | `docs/release/1.0.0-rc14-notes.md:31-32` | current |
| Q3 | never | | | NOT VERIFIED | STATE:237 | — |
| D1a | 2026-12-03 | | offline | PASS | `docs/testing/runs/20261203T005853Z-d1a.md:13` | current |

`docs/testing/runs/` holds no P or C run: no performance gate result was ever archived with `just gate-archive`.

## 4. Live read-only sampling (live, rc11, idle, dpms off)

### 4.1 Method

`tools/sample.py` read `/proc/<pid>/stat` (utime + stime), `status` (VmRSS, threads, voluntary and involuntary context
switches) and `smaps_rollup` (PSS) of eleven processes every 15 s from 00:00:04 to 00:15:07 (903 s, 61 samples). Nothing was
signalled, started or stopped in the session; `hyprctl` was used read-only (`-j monitors`, `systeminfo`, `version`). It ran
outside the Claude sandbox because the sandbox has its own PID namespace (`pgrep` inside it sees nothing of the session).

**Load.** The audit's own offline tests (`qmltestrunner`) ran during the window: the load average was 0.22 to 9.03 (above 1
from 00:02 to 00:08). The per-process figures below are the session's own; the contention may have stretched them slightly.
The window is therefore a **proxy, not a quiet-desktop P1 window**.

### 4.2 Results

| Process | pid | CPU, % of one core (mean) | Peak 15 s interval | RSS MB | PSS MB | Threads | Context switches/s |
|---|---|---|---|---|---|---|---|
| Hyprland | 1240 | 0.066 | 0.13 | 193.5 | 126.4-127.6 | 14 | 5.45 |
| grassfield-shell (`qs -n -p …/shell`) | 1401 | **0.285** | 1.07 | 307.3-310.4 | 209.8-214.1 | 38 | 7.28 |
| grassfield-security (`qs … security.qml`) | 1383 | **0.347** | 0.46 | 201.2-207.9 | 104.8-112.6 | 19 | 8.86 |
| grassfield-menu-bridge | 1365 | 0.001 | 0.07 | 20.7 | 4.6-4.8 | 2 | 0.07 |
| grassfield-prompter | 1377 | 0.000 | 0.00 | 21.0 | not readable (the process is not dumpable) | 4 | 0.00 |
| grassfield-portal-settings | 1381 | 0.000 | 0.00 | 15.2 | 2.5-2.7 | 2 | 0.00 |
| grassfield-clipboard-helper | 1740 | 0.000 | 0.00 | 21.0 | 4.3-4.6 | 1 | 0.02 |
| grassfield-crash-watch (Python) | 1404 | 0.002 | 0.07 | 16.0 | 8.5-8.8 | 2 | 0.00 |
| grassfield-shell-watchdog (bash) | 5266 | 0.010 | 0.07 | 4.8 | 1.1-1.2 | 1 | 0.11 |
| grassfield-settings (open window) | 223031 | 0.024 | 0.13 | 213.8 | 118.6-121.8 | 17 | 0.91 |
| inotifywait (child of the shell) | 1653 | 0.000 | 0.00 | 2.5 | 0.4 | 1 | 0.00 |

Totals: the two Quickshell processes 0.63 % of one core and 515 MB RSS (322 MB PSS); the session's Grassfield processes listed
above about 840 MB RSS with the Settings window, 625 MB without it. The system ran 298 to 349 processes.

Observations:
- **The security process costs more idle CPU than the UI** (0.35 % against 0.29 %), with the displays off. Over the 24.4 h
  session both had used the same CPU (shell 290.4 s, security 289.8 s of utime + stime at 00:02). P1 measures the shell and the
  menu bridge only (`scripts/gates/idle-cpu.sh:2`); the security process is outside the gate (GF-RQ-202).
- Wake-ups: the UI shell switches context about 7.3 times a second at idle and the security process 8.9. The static reading
  explains most of it: `RealTimer` wakes every 250 ms while it runs (`shell/security/lock/RealTimer.qml:79-85`; the lock
  heartbeat `LockPublisher.qml:99-104` runs always), the UI's lock client wakes every 250 ms (`shell/services/LockClient.qml:173-179`),
  the UI writes its health beat every 3 s (`shell/services/ShellHealth.qml:90-99`, `ProcessHealth.js:85`). No `perf` or
  powertop was run; per-timer attribution is NOT TESTED.
- Spawned processes at idle: a 50 ms `/proc` poll for 180 s (`tools/children.py`) saw no new child of Hyprland, the shell, the
  security process, the bridge or the prompter except `process-health.sh` (the shell's 300 s health sample,
  `ShellHealth.qml:108-112`). The children's reaped CPU still rose (shell +0.42 s, security +0.14 s in 8 min), which fits
  short children the 50 ms poll misses: the security process's safe-mode look runs `timeout … systemctl --user show` every
  60 s (`shell/security/safemode/SafeMode.qml:122-136`, `LOOK_IDLE_MS` 60000). Long-lived children: `inotifywait`, `gio monitor`,
  `rfkill event`, the clipboard helper (shell); two `gdbus monitor` and `systemd-inhibit` (security).
- No growth in the window: RSS moved by at most 3 MB (shell) and 7 MB (security).

### 4.3 The shell's own 24 h memory record (live, rc11, real use then idle)

The shell logs `grassfield-shell: health periodic` every 300 s (`ShellHealth.qml:108`). The 294 lines from 2026-12-12 23:38 to
2026-12-14 00:02 (`logs/health.txt`, read with `journalctl --user -b 0 _PID=1401`) cover the owner's real use of the day and the
idle evening:

| Value | Min | Max | First (23:38) | Last (00:02 next day) |
|---|---|---|---|---|
| RSS MB | 295 | 306 | 302 | 300 |
| PSS MB | 191 | 222 | 222 | 206 |
| Unit memory (cgroup) MB | 464 | 539 | 464 | 503 |
| Unit shmem MB | 202 | 258 | 202 | 226 |
| Threads | 38 | 42 | | |

The shell's own memory is flat over 24 h of use on one output: no leak visible at this resolution (rc11). The unit's cgroup
memory rose 39 MB, mostly shared memory and page cache, and fell back part of it; it is not a gate value. Compared with the
rc7 measurement (462 MB RSS after 20 h, 2026-11-09) the UI is about 150 MB smaller on rc11, consistent with the basic render
loop and the surfaces built on demand (ADR-0056 amendment 2, ADR-0060 amendment of 2026-12-01).

Twenty-four hours of the shell's journal (`_COMM=qs`, 735 lines) pass `tests/ci/qml_warnings.py` (exit 0): no binding loop,
TypeError or ReferenceError in product code. The only repeated warning is `quickshell.io.socket … HyprQuery … PeerClosedError`
(118 times in 24 h), Hyprland closing a request socket after its answer.

## 5. P5 session to usable: FAIL on the real journal (rc11)

`scripts/gates/session-start.sh --boots 5` (bare, read-only), exit **1**:

```
P5: uwsm start 2026-12-12T23:37:13.981 -> usable 23:37:25.876: 11.90 s
P5: uwsm start 2026-12-10T21:29:12.299 -> usable 21:29:23.950: 11.65 s
P5: uwsm start 2026-12-09T18:51:45.670 -> usable 18:52:01.430: 15.76 s
P5: uwsm start 2026-12-08T09:18:46.284 -> usable 09:19:02.979: 16.70 s
P5 startup: FAIL: 4 session start(s), median 13.83 s, slowest 16.70 s (needs median <= 2 s)
```

All four are rc11 on Hyprland 0.57.2 (the first three on Omarchy 4.6.0; 2026-12-08 on the day of the 4.6 move). Where the
time goes, from the same journal (`logs/p5-phases.log`):

| Phase | 12-12 | 12-10 | 12-09 | What it is |
|---|---|---|---|---|
| uwsm start → Hyprland's socket and variables ready | 3.82 s | 3.80 s | 3.80 s | uwsm's environment preloader (0.8 s), Hyprland's start (`AsyncResourceGatherer` …) |
| → `grassfield-shell.service` started | 1.14 s | 1.15 s | 1.17 s | the graphical-session target, autostart units, the security process first |
| → Quickshell launches `shell.qml` | 0.18 s | 0.16 s | 0.17 s | |
| → "Configuration Loaded" | 3.85 s | 3.93 s | 7.94 s | QML compilation and creation of the root; the security process loads at the same time (its "Configuration Loaded" is 0.4 s earlier) |
| → menu bar and Dock shown | 2.52 s | 2.41 s | 2.60 s | the entrance waits for the wallpaper's first frame ("wallpaper eDP-1 still loading after 1500 ms" on 12-12 and 12-09); `Entrance.qml:7-14`, `Usable.qml:8` |
| → "usable" | 0.39 s | 0.20 s | 0.09 s | first frames reported |
| **Total** | **11.90 s** | **11.65 s** | **15.76 s** | |

What this establishes:
- **Confirmed:** P5, as the tool defines it, fails on this machine with rc11 by a factor of six.
- **Confirmed:** about 5 s pass before the shell process exists (compositor and session units). With the start point the tool
  uses (uwsm's line), 2 s is out of reach even for an instant shell. The gate's start point and the budget need an owner
  decision (the cahier's "usable in ≤ 2 s" may mean from the compositor's first frame, or from the login).
- **Confirmed:** the shell's own part, from launch to usable, is 6.5 to 10.6 s, of which 3.9 to 7.9 s are QML loading and
  2.4 to 2.6 s waiting for the wallpaper behind the entrance. The ADR-0056 nested proxy measured 2.3 s launch-to-started: the
  real start is slower than its proxy, cold page cache after login being a likely part (hypothesis).
- **Not established:** rc14's figure (the gate must be re-run after the owner installs rc14); whether the QML disk cache is
  used on the installed rc11 (the "Configuration Loaded" spread, 3.9 vs 7.9 s, suggests variance in compilation or I/O;
  hypothesis).

Recorded as **GF-RQ-200**.

## 6. Measurement plan for when the display is on

Preconditions for every real-session row: the owner **installs rc14 first** (M14 of the inventory, `00-INVENTORY.md` § 7.9),
logs in, turns nothing else on, the panel on and awake, the laptop on AC, Hyprland 0.57.2 and Omarchy 4.6.0 as now. Rows marked
**owner** touch the live session (input, a kill, a login) and are the owner's to run; the others are bare read-only commands an
agent may run while the owner leaves the desktop idle. Each gate writes its report through `just gate NAME CMD` so that
`just gate-archive` can commit it to `docs/testing/runs/`.

### 6.1 Gates

| Gate | Command (bare, from the repository at the rc14 tag) | Who | Notes |
|---|---|---|---|
| P1 | first fix GF-RQ-201 or pass the pids: `just gate idle -- scripts/gates/idle-cpu.sh --pid $(systemctl --user show -p MainPID --value grassfield-shell.service)=shell --pid $(pgrep -u $(id -u) -f '^/usr/bin/grassfield-menu-bridge')=bridge --real-session --seconds 600` | agent, desktop idle 10 min, display on | add `--pid $(systemctl --user show -p MainPID --value grassfield-security.service)=security` as a second, informative run (GF-RQ-202); a baseline needs an Omarchy session: `--baseline-pid $(pgrep -f 'quickshell.*omarchy/shell')` there |
| P2, 1 output | `just gate rss -- scripts/gates/rss.sh --real --baseline-mb 458 --samples 6 --interval 10` after hovering the Dock, one menu, one Overview, 10 min idle (`rss.sh:18-20`) | owner (the interactions), then agent | |
| P2, locked | `loginctl lock-session`, wait 30 s, then the same command; unlock | owner | the security process's stills |
| P2, 2 outputs and hotplug | plug an external display, the same command; unplug and plug 3 times, the same command after each | owner | the multi-output proxy is 790-824 MB (GF-RQ-204) |
| P3 | `just gate frames -- scripts/gates/frame-pacing.sh --real all 20` | owner (it opens and closes the Overview and Apps through IPC and asks for a Dock sweep by hand) | the only P3 PASS mode |
| P3s | `just gate frames-sig -- scripts/gates/frame-pacing.sh --real overview 20` | owner | desktop switch, Plateaus (Sprout) and window resize scenarios must be written first (`docs/testing/gates.md:13`) |
| P5 | log out and in 3 times, then `just gate startup -- scripts/gates/session-start.sh --boots 3` | owner (logins), agent (the read) | decide the start point first (GF-RQ-200) |
| R1 | `kill -SEGV $(systemctl --user show -p MainPID --value grassfield-shell.service)`, then `scripts/gates/r1-restart.sh --journal` | owner | `r1-restart.sh:17` |
| C1 1 h | nested, needs frames: `tests/compositor/soak.sh 3600` | agent, bare, when the display is on (a nested capture with the panel off is invalid) | `SOAK_MAX_RSS_MB_H=10` |
| C1 4 h and 8 h | `tests/compositor/soak.sh 14400`, then `tests/compositor/soak.sh 28800` in the background, machine otherwise idle | agent, overnight with the display on and dpms disabled for the run (owner sets it) | the 8 h is the gate |
| Real-session memory over a day | already logged: `journalctl --user -b 0 _PID=$(systemctl --user show -p MainPID --value grassfield-shell.service) \| grep 'health periodic'` | agent | the 4.3 table on rc14 |
| P4 | `scripts/gates/p4-search-latency.sh` (proxy) and the journal's `search keystroke->results` lines after 20 searches | owner types, agent reads | |
| Q3 | `just coverage` | agent, offline | never run |

### 6.2 Interaction latency (no gate; P95 per interaction)

The shell logs open-to-visible only for Search (`shell/search/SearchPanel.qml:198`) and Apps (`shell/apps/AppsWindow.qml:141`).
The Overview, Quick Settings, menus and the desktop switch have no latency line (`00-INVENTORY.md` § 4.3). Plan:

1. Search and Apps, from the journal (owner opens each 30 times, half after more than 30 s of disuse so the surface is rebuilt,
   ADR-0056 amendment 2):
   `journalctl --user -b 0 -o cat _PID=<shell> | grep -E 'search open->visible|apps open->visible' | awk '{print $NF}' | sort -n`
   then P50 and P95 over each half (warm and cold surface).
2. Overview, Quick Settings, a menu, the desktop switch: the plugin's presentation log is the clock. Run
   `hyprctl grassfield-frames-start`, trigger the interaction 30 times through IPC with a timestamp
   (`date +%s%N; qs ipc call overview toggle`, likewise Quick Settings `qs ipc call menubar open controlcenter ''` and a menu
   `qs ipc call menubar open system ''` (`shell/menubar/MenuBar.qml:44,1262`; each `qs ipc` call with the unit's
   `qs -n -p /usr/share/grassfield/shell` path),
   a workspace switch by `hyprctl dispatch` — **owner only**, on the real session), then `hyprctl grassfield-frames` and
   `tests/visual/frame-attribution.py` to find the first presented frame after each request. Latency = first frame that
   carries the new surface minus the request. No script does the pairing yet: write it as a small tool under `tests/tools/`
   before the run (NOT TESTED).
3. Keyboard-driven variants (Super+Space, Super+F3) need input injection, which the real session does not offer to agents;
   the owner presses, the same log pairs them by time.

### 6.3 App launch, cold and warm

No app logs its first frame except the Viewer (`apps/preview/src/main.cpp:139`, with `GRASSFIELD_PREVIEW_TIMING=1`). The
compositor's `openwindow` event is the common clock (mapped, not drawn):

```
# owner, real session, one app at a time; cold = first launch after a reboot (or after `sync; echo 3 | sudo tee /proc/sys/vm/drop_caches`, root: owner)
sock="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"
t0=$(date +%s%N); gtk-launch org.grassfield.Files.desktop &      # or the app's desktop id
socat -u UNIX-CONNECT:"$sock" - | while read -r l; do case $l in openwindow*) echo $(( ($(date +%s%N)-t0)/1000000 )) ms "$l"; break;; esac; done
```

Run each app 1 cold and 10 warm launches (quit between runs), report the cold value and the warm P50/P95:

| App | Desktop id or command | First-frame marker |
|---|---|---|
| Files | `org.grassfield.Files.desktop` | none (mapped only) |
| Settings | `org.grassfield.Settings.desktop` | none |
| Store | `org.grassfield.Store.desktop` | none |
| Activity | `org.grassfield.Activity.desktop` | none |
| Sanaga | `sanaga.desktop` (`/usr/bin/sanaga`, grassfield-sanaga 0.6.0.r204) | none |
| Notes | `grassfield-notes.desktop` (grassfield-notes 1.0.0.r40) | none |
| Viewer | `org.grassfield.Preview.desktop` | `GRASSFIELD_PREVIEW_TIMING=1` → `TIMING first-frame` |
| Memos | `org.grassfield.Memos.desktop` | none |
| Capture | `org.grassfield.Screenshot.desktop` | none |

All rows NOT TESTED. Adding a `first frame` journal line to each app (as the Viewer does) would turn "mapped" into "drawn".

### 6.4 What the nested session can do once the display is on (agent, bare)

`00-INVENTORY.md` § 7.5 lists it: `just gate-frames --nested all 20`, the frame tools of `tests/visual/`, `just gate-rss --nested`
with 1 then 3 headless outputs and plug cycles, `scripts/gates/r1-restart.sh --nested`. All are proxies (no real vblank); they
discriminate changes, they do not give a gate verdict.
