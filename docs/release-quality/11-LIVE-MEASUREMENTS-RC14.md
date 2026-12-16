# Grassfield 1.0 release-quality audit: 11, live measurements on rc14

The read-only measurements of the owner's real Grassfield session after the owner installed **1.0.0-rc14** and rebooted. It
re-takes the live numbers of stage 4 (`05-PERFORMANCE-AUDIT.md`, measured on rc11 with the panel off), with the panel on, and
checks the Chromium profile (GF-RQ-100) and the Omarchy 4.6.1 drift. New findings are GF-RQ-400 to GF-RQ-405
(`07-FINDINGS-REGISTER.md`); the checks are in `09-TEST-RESULTS.md`, "Live measurements on rc14". No product file changed.

- **Tree.** Branch `docs/release-quality-live` on `docs/release-quality-audit` (`aada6b165`). Date 2026-12-14, 01:20 to 01:46.
- **Evidence.** `.claude/integrator/evidence/release-quality/live-rc14/` in the main checkout (not committed): `logs/` (raw
  samples, gate outputs, journal extracts) and `tools/` (`sample.py`, the read-only sampler; `summarise.py`).
- **What was done to the session.** Nothing. Reads only: `/proc`, `/sys`, `hyprctl -j monitors|clients|activeworkspace`, the
  user and system journals, `systemctl --user show`, `coredumpctl list`, `pacman -Q`, `busctl --user list`, and the owner's
  Chromium `Preferences` and `Local State` through `jq` (named keys only). Process reads ran outside the Claude sandbox (its PID
  namespace hides the session). No unit, process, compositor setting or D-Bus method was touched.
- **Status words.** As in `05`: **measured**, **NOT TESTED** (with the reason), **prior claim**.

---

## 1. Conditions

| Item | Value (read 2026-12-14) |
|---|---|
| Machine | as in `05` § 1: Dell laptop, i5-10400H, Intel UHD (CometLake-H GT2, `i915`), 30 GiB, AC power, no battery exposed |
| Panel | eDP-1 1920 × 1080 at 60.056 Hz, scale 1.25, **dpms on at every P1 sample** (`hyprctl -j monitors`, read every 15 s, 84 samples). The session idle-locked itself at 01:44:24 (the owner away) and turned the panel off at 01:44:54; the locked P2 run (§ 3) is the only number taken with the panel off |
| Grassfield | **`grassfield-desktop` and `grassfield-compositor` 1.0.0rc14-1** (`/usr/share/grassfield/VERSION` 1.0.0-rc14), installed 2026-12-14 00:52 (`/var/log/pacman.log`) |
| Omarchy | `omarchy` and `omarchy-settings` **4.6.1-1** (from 4.6.0-1, same transaction) |
| Hyprland | `hyprland 0.57.2-12.1` |
| Kernel | `7.3.6-17-omarchy` (from -15, same transaction) |
| Qt, Quickshell, Mesa | `qt6-base 6.12.1-1`, `quickshell 0.3.2.r7.g2b4501a-15`, `mesa 1:26.3.1-3` (unchanged since stage 4) |
| Boot | 2026-12-14 01:20:07 (journal boot 0); `systemd-analyze`: firmware 15.1 s, loader 9.6 s, kernel 29.2 s, userspace 23.3 s; graphical.target after 8.4 s |
| Login | uwsm start 01:20:15.6; the shell and security units started 01:20:21 (pids 1424 and 1406), Hyprland pid 1249 |
| Session at sampling | 3 to 25 minutes old; one output; windows: `foot` (the owner's terminal running Claude), the owner's Settings window (pid 12833, opened about 01:26), and from 01:32 a nested Hyprland window of another agent (pid 17316, class `aquamarine`) |
| Other load | another agent compiled C++ (`cc1plus`, up to 8 jobs) from about 01:32 to 01:40 and ran its nested session and development Settings windows (`grassfield-settings` pids 20709, 22190, 25198, 26733, in a `foot` scope with its own bus); some of its windows mapped on the live compositor and made window events every minute from 01:35 to 01:40. Load average 0.5 to 12.1 |
| Input | read from `/proc/interrupts` per sample: the touchpad (`DELL09C3:00`, i2c-hid on IRQ 17), the keyboard (i8042, IRQ 1), PS/2 aux (IRQ 12), USB (xhci, IRQ 128). The keyboard and USB were silent the whole time; the touchpad was used in bursts until 01:30:47 and never after (the journal shows the owner changing the accent colour at 01:28) |

Every number below carries the label **live, rc14, display on**, plus **in use** or **input-quiet** (the 15 s intervals with no
input interrupt) and the load. No window of this stage was a quiet machine: the conditions P1 asks for ("10 min idle", nothing
else running) were never met, so no number here is a P1 verdict.

## 2. P5, session start (rc14)

`scripts/gates/session-start.sh --boots 1`, bare, **exit 1**; `--boots 2` (adds the last rc11 login), **exit 1**:

```
P5: uwsm start 2026-12-14T01:20:15.597+01:00 -> usable 2026-12-14T01:20:33.643+01:00: 18.05 s
P5 startup: FAIL: 1 session start(s), median 18.05 s, slowest 18.05 s (needs median <= 2 s)
P5: uwsm start 2026-12-12T23:37:13.981+01:00 -> usable 2026-12-12T23:37:25.876+01:00: 11.90 s
P5 startup: FAIL: 2 session start(s), median 14.97 s, slowest 18.05 s (needs median <= 2 s)
```

Only one rc14 login exists (boot 0). It is the **first start of the rc14 shell on this machine**: the shell did not restart between
the install (00:52) and the shutdown (01:18:55), so Quickshell's QML compilation cache (`~/.cache/quickshell/qmlcache`) held
nothing for the rc14 files. During this start Quickshell wrote **341 cache files** (80 `.jsc`, 261 `.qmlc`, 6.1 MB) between
01:20:22.96 and 01:20:29.44, inside the QML load phase of both processes (`logs/p5-phases.log`; `find -newermt`).

Split, with the stage 4 rc11 logins for comparison (`05` § 5):

| Phase | rc14, 12-14 (first start after install, cold QML cache, first boot on a new kernel) | rc11, 12-12 / 12-10 / 12-09 | What it is |
|---|---|---|---|
| uwsm start → Hyprland ready (`All expected variables appeared`) | **4.41 s** | 3.82 / 3.80 / 3.80 s | uwsm's preloader and Hyprland's start |
| → `grassfield-shell.service` started | 1.18 s | 1.14 / 1.15 / 1.17 s | the session units; the security process starts 0.14 s before the shell |
| → Quickshell launches `shell.qml` | 0.32 s | 0.18 / 0.16 / 0.17 s | |
| → shell's "Configuration Loaded" | **9.13 s** | 3.85 / 3.93 / 7.94 s | QML compilation and creation; the security process's own load took 4.91 s (launch 01:20:21.25 → loaded 26.16), the shell finished 4.48 s after it |
| → menu bar and Dock shown | 2.69 s | 2.52 / 2.41 / 2.60 s | the wallpaper's first picture came 2.58 s after "Configuration Loaded" (`wallpaper first picture source=file`), the menu bar 19 ms and the Dock 100 ms after it. rc14 logs no "still loading after 1500 ms" line |
| → "usable" | 0.32 s | 0.39 / 0.20 / 0.09 s | first frames reported |
| **Total** | **18.05 s** | 11.90 / 11.65 / 15.76 s | |

What this establishes:
- **Measured:** P5 fails on rc14 too, 18.05 s on its one login, worse than every rc11 login. GF-RQ-200 stands.
- **Measured:** the growth is in the QML phase (9.13 s against 3.85-7.94 s) and, less, before the shell exists (5.91 s against
  5.11-5.13 s from uwsm to the shell's launch).
- **Confirmed by the cache writes, size not established:** this start compiled the shell's QML (341 units). Every update of
  `grassfield-desktop` changes the files' hashes, so the first login after each update pays the compilation again
  (GF-RQ-400). How much of the 9.13 s it is needs a second rc14 login with a warm cache (NOT TESTED: a login is the owner's).
- **Not established:** rc14's warm-cache figure; whether the first boot on a new kernel (cold page cache for every library)
  explains the 0.6 s more before Hyprland is ready.

## 3. P2, memory (rc14, one output)

`scripts/gates/rss.sh --real --baseline-mb 458 --samples 6 --interval 10`, bare, 01:27:33 to 01:28:24, **exit 0**:

```
P2: grassfield-shell (real session) (pid 1424): RSS 334 MB now (min 331, mean 332, max 334 MB over 6 sample(s)), PSS 240.9 MB
P2: grassfield-security (real session) (pid 1406): RSS 166 MB now (min 165, mean 165, max 166 MB over 6 sample(s)), PSS 85.3 MB
P2: PASS: grassfield-shell RSS 500 MB <= 608 MB (baseline 458 + 150), 6 sample(s)
```

Conditions: live, rc14, display on, **in use** (the owner in Settings, touchpad bursts), load 2.5-2.8, session 7 min old. The
plan's preconditions (hover the Dock, one menu, one Overview, then 10 minutes idle, `rss.sh:18-20`) were not arranged: they
need the owner.

| Process | rc14, display on, in use (this stage) RSS / PSS MB | rc11, dpms off, idle, 24.4 h session (`05` § 4.2) RSS / PSS MB | Change |
|---|---|---|---|
| grassfield-shell | 331-341 / 238-258 (sampler, 618 s) | 307-310 / 210-214 | +25 to +30 MB RSS |
| grassfield-security | 165-167 / 83-91 | 201-208 / 105-113 | **−37 to −41 MB RSS** |
| **P2 sum (shell + security)** | **500** (gate, last sample) | 513 | −13 MB, PASS both |
| Hyprland | 188-192 / 116-132 | 193.5 / 126-128 | flat |
| grassfield-menu-bridge | 19.9-20.6 / 4.4-4.8 | 20.7 / 4.6-4.8 | flat; still no line in `rss.sh` (GF-RQ-201) |
| grassfield-prompter | 21.0 / not readable (not dumpable) | 21.0 | flat |
| grassfield-portal-settings | 15.9 / 2.7-3.1 | 15.2 | flat |
| grassfield-clipboard-helper | 20.9 / 4.4-5.0 | 21.0 | flat |
| grassfield-crash-watch | 15.7 / 8.7-9.0 | 16.0 | flat |
| udiskie (Grassfield's removable-media unit) | 37.8 / 24.5-25.5 | not sampled | |

The shell's own health log agrees: `health start` at 01:21:31, rss 331 MB, pss 251 MB, peak 333 MB, 42 threads, unit 456 MB;
`health periodic` every 300 s to 01:45:31: rss 326-331 MB, pss 221-251 MB, peak 335 MB, 38 threads, unit 457-481 MB
(`logs/health.txt`). A younger session
is not comparable with stage 4's 24 h flat line: the trend over a day on rc14 is NOT TESTED yet (the log keeps writing; read it
with the command of `05` § 6.1).

**P2 locked.** The session locked itself while this stage ran (idle lock 01:44:24, panel off 01:44:54), so the plan's "P2,
locked" row could be read without touching anything: the same command, bare, 01:45:14 to 01:46:04, **exit 0**, "PASS:
grassfield-shell RSS 524 MB <= 608 MB": shell 334 MB (PSS 239.7), **security 190 MB** (PSS 98.5; 165 MB unlocked; 14 → 21
threads at the lock). Conditions: live, rc14, locked, **dpms off**, load 1.05-1.12, session 25 min old (`logs/p2-rss-real-locked.log`).

Multi-output P2 (GF-RQ-204) is still NOT TESTED: one output only, no external monitor was plugged.

## 4. P1, idle CPU (rc14, display on, not idle)

The gate's documented command still finds nothing on rc14 (GF-RQ-201): `scripts/gates/idle-cpu.sh --real --seconds 30
--interval 10`, bare, **exit 2**, "no grassfield-shell found"; `/proc/1391/comm` is `grassfield-menu` and `pgrep -x
grassfield-menu-bridge` prints "pattern that searches for process name longer than 15 characters will result in zero
matches", exit 1. Every P1 run below therefore uses the tool's `--pid` form with `--real-session`, as `05` § 6.1 planned.

### 4.1 Window 1: 01:23:30 to 01:33:48 (618 s), in use

`scripts/gates/idle-cpu.sh --pid 1424=shell --pid 1391=menu-bridge --real-session --seconds 600`, bare, **exit 1**:
"P1: FAIL: sum 0.864 % of one core > 0.500 % (baseline 0 + 0.5) over 605 s" (shell 0.861 %, peak interval 13.8 %; bridge
0.003 %). The same with `--pid 1406=security` added (informative, GF-RQ-202), **exit 1**: sum 1.043 % (security 0.180 %).

The sampler (`tools/sample.py`, every 15 s, 41 intervals) over the same window:

| Process | All intervals: CPU % of one core | peak 15 s | ctx switches/s | Input-quiet intervals (29, 437 s): CPU % | ctx/s | rc11, dpms off, idle (`05` § 4.2): CPU % | ctx/s |
|---|---|---|---|---|---|---|---|
| Hyprland | 2.043 | 6.91 | 52.6 | 1.439 | 24.7 | 0.066 | 5.45 |
| grassfield-shell | 0.889 | 6.64 | 12.3 | 0.622 | 9.7 | 0.285 | 7.28 |
| grassfield-security | 0.180 | 0.33 | 5.35 | 0.178 | 5.37 | 0.347 | 8.86 |
| grassfield-menu-bridge | 0.003 | 0.07 | 0.10 | 0.002 | 0.08 | 0.001 | 0.07 |
| prompter, portal-settings, clipboard helper, crash-watch, watchdog, inotifywait, udiskie | ≤ 0.010 each | ≤ 0.07 | ≤ 0.10 | ≤ 0.009 each | | ≤ 0.010 each | |

Conditions: load 0.51-4.49; dpms on at all 42 samples; touchpad interrupts +417,451 over the window, in bursts at 01:25:16,
01:26:16-01:27:01, 01:27:46-01:28:31 and 01:30:17-01:30:47; the owner's Settings window from about 01:26; another agent's
compile and nested Hyprland window from 01:32.

The shell's CPU per 15 s interval shows two regimes (`logs/samples.jsonl`):
- **01:23:45 to 01:26:01** (the session 3.5 to 6 minutes old, before any input): 0.80 to 1.73 %, mean about 1.0 % (quiet
  subset before the Settings window: 9 intervals, 135 s, shell **1.012 %**, Hyprland 1.883 %, security 0.266 %).
- **From 01:26:46** (outside input bursts): **0.20 to 0.33 %** per interval, the same level as rc11's 0.285 % with the panel
  off. Hyprland 0.66 to 1.46 % per quiet interval, against rc11's 0.066 % with the panel off.

The shell's reaped children used 53.2 s of CPU before the first sample (`cticks` 5,315 at 01:23:30, the session 3 min old), and
5.8 s more by 01:35. The children are short-lived (only `inotifywait`, `gio monitor`, `rfkill event` and the clipboard helper
are alive); which ones cost 53 s at start is NOT TESTED (no process accounting or tracing was run, by the read-only rule). It
is a start cost outside P5's window and outside P1's process (`idle-cpu.sh` sums `utime + stime` of the process only).

### 4.2 Window 2: 01:34:14 to 01:44:30 (615 s)

`scripts/gates/idle-cpu.sh --pid 1424=shell --pid 1391=menu-bridge --real-session --seconds 600`, bare, **exit 1**:
"P1: FAIL: sum 0.688 % of one core > 0.500 % (baseline 0 + 0.5) over 606 s" (shell 0.670 %, peak interval 4.3 %; bridge
0.018 %).

Conditions: **no input interrupt in the whole window** (the owner's last touchpad input was at 01:30:47, the session dimmed at
01:44:14 and locked at 01:44:24); load 1.21-12.12 (another agent's build until about 01:40); its nested window closed at about
01:35:10; window events from its development windows every minute from 01:35 to 01:40; dpms on at all 42 samples.

| Process | Whole window (41 intervals, 618 s): CPU % | peak 15 s | ctx/s | Quietest part, 01:40:02-01:44:04 (16 intervals, 241 s, load 6.7 → 1.2, no window events, before the dim): CPU % | ctx/s |
|---|---|---|---|---|---|
| Hyprland | 2.135 | 11.36 | 42.2 | 1.038 | 17.6 |
| grassfield-shell | 0.663 | 5.23 | 13.8 | **0.249** | 6.56 |
| grassfield-security | 0.223 | 2.06 (the lock) | 6.65 | **0.116** | 4.14 |
| grassfield-menu-bridge | 0.018 | 0.20 | 0.90 | 0.000 | 0.07 |
| the owner's Settings window | 0.112 | 0.80 | 2.52 | 0.046 | 0.97 |
| the other processes of § 4.1 | ≤ 0.011 each | | | | |

The shell's 15 s intervals: median 0.33 %, quartiles 0.27-0.40 %; five spikes of 2.25-5.23 % at 01:35:15, 01:36:30, 01:37:31,
01:38:31 and 01:39:32, each at a burst of the shell's Hyprland queries and "menu bridge: no-owner … the window's process is
gone" lines (the other agent's windows coming and going); none after 01:40. In the quietest part the shell's children used
0.08 s.

### 4.3 What P1 says on rc14

- **Measured, not a verdict:** with the gate's own tool on the real rc14 session, P1 FAILS as run twice (0.864 % and 0.688 %),
  but neither window was a quiet machine: window 1 had the owner's input and the first minutes after login, window 2 had no
  input but another agent's build and windows. P1 stays **NOT VERIFIED**.
- **Measured (proxy, 241 s):** in the quietest 241 s (owner away, no window events, load falling 6.7 → 1.2, panel on) the shell
  and the bridge cost **0.249 %** of a core, the security process 0.116 %: shell + bridge inside the 0.5-point bound with a 0
  baseline, and with the security process counted too (0.365 %). It is shorter than the gate's 600 s, so it is a proxy.
- **Measured:** rc14 with the panel on idles at the rc11 panel-off level for the shell (0.25-0.33 % against 0.285 %), and lower
  for the security process (0.12-0.18 % against 0.347 %, GF-RQ-202).
- **Measured:** the first five to six minutes after login cost about 1 % of a core in the shell and 53 s of CPU in its children.
  A P1 window started within ten minutes of login measures the start, not the idle state (GF-RQ-401).
- **Not established:** a full 600 s P1 window on a quiet machine with the panel on and no agent running, and the Hyprland side:
  about 1 % of a core and 17.6 context switches/s with nothing moving and the owner away (0.066 % and 5.45/s with the panel off
  on rc11); whether something draws frames at idle needs the plugin's frame log, a write to the live compositor (owner).

## 5. Health since boot (rc14)

| Check | Command (bare) | Result |
|---|---|---|
| Coredumps since boot | `coredumpctl list --since '2026-12-14 01:19'` | "No coredumps found", exit 1 (the tool's code for an empty list). Earlier: two `quickshell` SIGSEGV on 2026-12-13 02:39 and 10:32 (not the live shell of that boot, whose pid 1401 ran 24 h; development runs, NOT TESTED further), Chromium SIGABRT 12-13 18:37 and 12-14 00:04, `broadwayd` SIGABRT 12-14 00:26 |
| The shell's health log | `journalctl --user -b 0 _PID=1424 \| grep 'grassfield-shell: health'` | start 01:21:31 and periodic every 300 s; "not responding 0" at start; no "health" warning; RSS 327-331 MB, PSS 235-251 MB (§ 3) |
| Journal of the Grassfield units since boot, to 01:46:30 | `journalctl --user -b 0 -o json` filtered on `_SYSTEMD_USER_UNIT=grassfield*`, ANSI codes stripped | 196 lines (shell 130, security 33, menu bridge 18, prompter 13, portal 1, secrets handover 1); **54 warnings** (shell 46, security 7, portal 1), **0 errors**, 0 critical |
| QML runtime errors | `journalctl --user -b 0 _COMM=qs -o cat \| python3 -I tests/ci/qml_warnings.py` | exit 0 (no TypeError, ReferenceError, binding loop or assignment failure in product files) |
| System journal, priority ≤ 4, Grassfield or greetd | `journalctl -b 0 -p 0..4 \| grep -iE 'grassfield\|greetd'` | 2 lines: greetd's `gkr-pam: couldn't unlock the login keyring` (01:20:14), and the portal line above |

The ten most frequent warning lines of the Grassfield units since boot (`logs/journal-grassfield-units.txt`):

| Count | Unit | Line |
|---|---|---|
| 33 | shell | `WARN quickshell.io.socket: Socket error for HyprQuery_QMLTYPE_N(0xN) QLocalSocket::PeerClosedError` |
| 9 | shell | `WARN quickshell.io.socket: Socket error for Socket_QML_N(0xN) QLocalSocket::PeerClosedError` |
| 2 | security | `WARN qt.qpa.services: Failed to register with host portal … Connection already associated with an application ID` |
| 2 | security | `WARN quickshell.io.socket: Socket error for Socket_QML_N(0xN) QLocalSocket::PeerClosedError` |
| 2 | shell | `WARN qt.qpa.services: Failed to register with host portal … Connection already associated with an application ID` |
| 1 | portal | `Failed to register with host portal … App info not found for ''` (priority 4) |
| 1 | security | `WARN qt.qml.usedbeforedeclared: qs:@/qs/services/PopupKinds.js:55:31 Variable "dialogs" is used before its declaration at 60:7.` |
| 1 | shell | the same, as `file:///usr/share/grassfield/shell/services/PopupKinds.js:55:31` |
| 1 | security | `WARN scene: QML LockStills at @security/lock/LockStills.qml[10:1]: Created graphical object was not placed in the graphics scene.` |
| 1 | shell | `WARN quickshell.io.fileview: got operation finished from dropped operation qs::io::FileViewOperation(0xN)` |

Below the ten: 1, security, `WARN: ShaderEffect: 'source' does not have a matching property`, at 01:44:24 as the idle lock
engaged (the warning names no file).

Reading:
- The `PeerClosedError` lines are the one stage 4 already knew (Hyprland closing a request socket after its answer); harmless.
- `qt.qpa.services ... Connection already associated with an application ID` (both Quickshell processes, twice each at start)
  and `grassfield-portal ... App info not found for ''`: Qt's host-portal registration, harmless (the units already have an app
  id through their scope).
- **New:** `qt.qml.usedbeforedeclared` on `shell/services/PopupKinds.js:55:31` ("Variable \"dialogs\" is used before its
  declaration at 60:7"), once in each Quickshell process at every start. The code runs (the function is called after the module
  is evaluated), but rc14 ships a runtime warning that `tests/ci/qml_warnings.py` does not look for and that Q1's "0 warnings"
  does not see (GF-RQ-403).
- **New, R12 path:** `scene: QML LockStills at @security/lock/LockStills.qml[10:1]: Created graphical object was not placed in
  the graphics scene.`, once at the security process's start. `Lock.qml` creates `LockStills` at run time on purpose
  (`LockStills.qml:6-9`); whether the object should have a visual parent is the security review's to say (GF-RQ-404). With it,
  the `ShaderEffect: 'source' does not have a matching property` line logged when the idle lock engaged.
- Lines of `grassfield-settings[20709]`, `[22190]`, `[25198]` and `[26733]` from 01:34 ("org.freedesktop.portal.Desktop was not provided") belong to
  another agent's development runs in a `foot` scope with its own bus (`_SYSTEMD_USER_UNIT` `app-Grassfield-foot-….scope`);
  the live bus has the portal (`busctl --user list`: `org.freedesktop.portal.Desktop` pid 1471). Not counted.

## 6. GF-RQ-100: the owner's Chromium profiles, read-only

Read with `jq` (named keys only) at 01:25, Chromium not running (no `SingletonLock`, no `chromium` process):

| Item | Value |
|---|---|
| `~/.config/chromium/Local State` | `profile.last_used` names a second profile, not `Default`; two profiles in `profiles_order` |
| `Default/Preferences` | `browser.custom_chrome_frame` **false**; no `system_theme`; the default theme |
| the last-used profile's `Preferences` | `browser.custom_chrome_frame` **false**; no `system_theme`; a user colour theme (`extensions.theme.id` `user_color_theme_id`) |
| Chromium | `Chromium 159.0.8154.58 Omarchy`; `~/.config/chromium-flags.conf`: Wayland Ozone, Omarchy's extensions, no profile flag |
| The installed stand-in | `/usr/lib/grassfield/session-bin/chromium` is identical to the tree's `packaging/session-bin/chromium` (`diff -q`) |
| The session's `PATH` (from `/proc/1424/environ` and `/proc/1249/environ`) | `/usr/lib/grassfield/omarchy-shims:/usr/lib/grassfield/session-bin:…`: a `chromium` started by the Dock, the launcher or `chromium.desktop` (`Exec=chromium %U`) goes through the stand-in |

Answers:
- **Has the rc14 session start set the GTK appearance and the system title bar?** No, and by design it does not: nothing at
  session start touches a Chromium profile. The stand-in acts when the browser starts. Chromium has not been started in this
  boot, and the Q-43 rewrite (`custom_chrome_frame` false → true) exists only from rc14 (the stand-in at tags `v1.0.0-rc11`,
  `rc12` and `rc13` has no such line), so it has never run on this machine: both profiles still say false.
- **What the stand-in intends** (`packaging/session-bin/chromium:7-31`): a new profile gets `system_theme` 1 and the frame on; an
  existing profile gets only `custom_chrome_frame` true, while the browser is not running; its appearance is never written.
- **New:** the stand-in edits the profile named by `--profile-directory`, else **`Default`** (`:55-70`). Chromium opens
  `Local State`'s `profile.last_used` when no profile is named, here a second profile. At the owner's next start from the
  stand-in would turn the frame on in `Default`, which is not the profile in use, and leave the last-used profile
  that opens, with the system title bar (GF-RQ-402). Expected result for this owner (from the code and P9c, NOT TESTED on
  screen: no app may be launched in this stage): the plugin's capsule strip above Chromium's tab strip, one set of controls in
  Grassfield's form; not Q-43's capsule in the tab strip, and not the Classic controls GF-RQ-100 describes for `Default`.
- The profile the owner uses has a **user colour theme**, not the default theme. GF-RQ-100's option (a), "set
  `system_theme` 1 when the theme is the default", would not apply to it: the decision GF-RQ-100 asks for must say what happens
  to a profile with a chosen colour.

## 7. Omarchy 4.6.1 drift

| Check | Command | Result |
|---|---|---|
| Version | `pacman -Q omarchy omarchy-settings` | 4.6.1-1, 4.6.1-1 (from 4.6.0-1 at 00:52) |
| Newest migration | `ls /usr/share/omarchy/migrations \| sort \| tail -1` | **1796627673** (432 migration files) |
| Drift check, read-only | `scripts/dev/upstream-drift.sh` | **exit 1**: "no lock names this Omarchy tree (newest migration 1796627673); known: omarchy-4.5.0.lock → 1793667581, omarchy.lock → 1792334754". Same failure as on 4.6.0 (rc14 notes, GF-RQ-105) |
| Drift against the closest lock (4.5.0), read-only | `scripts/dev/upstream-drift.sh --lock docs/upstream/omarchy-4.5.0.lock` | **exit 1**: of 62 pinned files, many changed since 4.5.0 (the lock, idle and polkit sources, `omarchy-update*`, `omarchy-migrate`, `omarchy-theme-set*`, `omarchy-brightness-display`, `omarchy-capture-screenrecording`, `default/hypr/apps/battlenet.lua` and more: `logs/upstream-drift-vs-4.5.0.log`). That is the 4.5 → 4.6 review still owed, not 4.6.1's |
| 4.6.0 → 4.6.1, the packages themselves | `bsdtar -x` of `omarchy-4.6.{0,1}-1` and `omarchy-settings-4.6.{0,1}-1` from pacman's cache into a scratch folder, `diff -rq` | `omarchy`: 54 differences, of them 28 theme `preview.png`; `omarchy-settings`: 106, of them 96 icons. **None of the 62 files any lock pins changed between 4.6.0 and 4.6.1** |
| Migration allowlist | `grep <id> packaging/pacman/omarchy-migrations.allow` | releases listed: 4.0.6-1 and 4.5.0-3 only; none of 4.6.1's 9 new or 3 changed migrations is listed (nor any 4.6.0 one) |

What 4.6.1 changed, against what Grassfield integrates with:

| 4.6.1 change | Grassfield's use | Effect on Grassfield |
|---|---|---|
| 9 new migrations (1792977340, 1793143637, 1796274360, 1796347250, 1796559010, 1796567651, 1796583325, 1796591343, 1796627673) and 3 changed (1793685083, 1795945139, 1796247972) | Software Update runs Omarchy migrations unattended only when the allowlist names them for the target release (`omarchy-migrations.allow` header) | All are hardware fixes (ASUS ProArt P16, Snapdragon X2, HP OmniBook, AMD discrete GPU memory, Vivobook S14, Zenbook A16 NVMe, T2 Mac fans, NVIDIA DKMS, Btrfs fstab). None touches the session, Hyprland config, portals or browsers. On 4.6.x no migration is on the allowlist, so an update there takes Omarchy's terminal (the closed default) |
| `default/uwsm/default`: `HYPRLAND_EGL_NO_MODIFIERS=1` on AMD GFX6-8 GPUs | the Grassfield session inherits Omarchy's uwsm environment (`HYPRLAND_NO_RT=1` is in Hyprland's environment, `/proc/1249/environ`) | it reaches Grassfield sessions on those GPUs too; nothing to do. Not this machine (Intel) |
| `default/hypr/bindings/utilities.lua`: lid bindings for `gpio-keys` (device-tree laptops) | Grassfield binds only `switch:on/off:Lid Switch` (`config/hypr/grassfield/system.lua:32-33`) | aarch64 only; Grassfield is `arch=(x86_64)` (`packaging/arch/PKGBUILD:34`). None. (The `cros_ec_buttons` lid of x86 Chromebooks, bound by Omarchy since 4.6.0, is not bound by Grassfield: a note for GF-RQ-207, not a 4.6.1 change) |
| `default/hypr/apps/games.lua`: hide an idle cursor over a focused game | Grassfield's `config/hypr/grassfield/apps.lua` ports a named list of Omarchy's app files; `games.lua` is not in it | none (unchanged since 4.6.0) |
| `default/omarchy/omarchy-menu.jsonc`: an `important` flag on "Update Omarchy" | `apps/settings/qml/Setups.js` and `apps/settings/src/systemguard.cpp` copy commands' argv from this file | the argv did not change; none |
| `etc-overrides/os-release`: `VERSION_ID` 4.6.1 | About reads `/etc/os-release` | shows 4.6.1; none |
| Omarchy's own shell (menu, notifications, Bluetooth panel, media) | not run in a Grassfield session | none |
| `bin/omarchy-hw-amd-gfx6-8`, `bin/omarchy-n1x-gpu-modules`, `install/hardware/*` | not used | none |

Verdict: **nothing Grassfield depends on changed between 4.6.0 and 4.6.1.** The drift check still fails because no lock names
any 4.6 tree; the 4.5 → 4.6 review it asks for is still owed (GF-RQ-405, which extends GF-RQ-105).

## 8. Updated verdicts (notes; the stage 4 entries are not rewritten)

| Finding | Stage 4 verdict | With rc14 live data |
|---|---|---|
| GF-RQ-200 (P5) | FAIL on rc11, median 13.83 s | **Still FAIL on rc14**: 18.05 s on its first login, QML phase 9.13 s with a cold compilation cache; a warm-cache rc14 login is needed for the steady figure (GF-RQ-400) |
| GF-RQ-201 (P1 tooling) | the tool finds neither process | **Unchanged on rc14**: `idle-cpu.sh --real` exit 2; `rss.sh --real` still prints no bridge line; `--pid` works |
| GF-RQ-204 (P2 multi-output) | one output PASS 513 MB; multi-output proxy 790-824 MB | one output **PASS 500 MB** on rc14, display on, in use, and **PASS 524 MB locked** (dpms off); the security process is 37 MB smaller unlocked, +25 MB locked; multi-output still NOT TESTED |
| GF-RQ-100 (Chromium) | the Q-43 rewrite leaves an existing profile Classic | the rewrite has never run on the owner's machine (rc14 only, browser not started since); **it would edit `Default`, not the profile the owner uses** (GF-RQ-402); the used profile has a chosen colour theme |
| GF-RQ-202 (security idle) | 0.35 % with the panel off, above the UI | 0.12-0.18 % on rc14 with the panel on (owner away), below the UI's 0.25-0.33 % |

## 9. Still not measured

- P1 on a quiet machine: the panel on, nothing else running, the owner away for 10 minutes, the session older than 15 minutes.
- P5 warm cache: a second rc14 login (owner), then `scripts/gates/session-start.sh --boots 2`.
- P2 after the plan's interactions and 10 minutes idle; P2 with two outputs and plug cycles (owner). (P2 locked: measured, § 3.)
- The shell's 24 h memory trend on rc14 (the health log; readable tomorrow with the same command).
- What the shell's children spent 53 s of CPU on in the first three minutes (needs process accounting or a trace; owner or a
  nested reproduction).
- Why Hyprland spends 0.7-1.9 % of a core with the panel on and nothing moving (needs the plugin's frame log, a write to the live
  compositor: owner).
- GF-RQ-100 and GF-RQ-402 on screen: start Chromium from the Dock and look (owner).
- Every row of `09` N-03 to N-14 not named here is unchanged.
