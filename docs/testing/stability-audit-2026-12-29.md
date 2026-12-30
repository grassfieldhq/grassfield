# Stability audit, 2026-12-29

Grassfield 1.0.0-rc19, commit `e150d548`. An audit: it names what can still go wrong and proposes a correction for each; it
changes no code. It follows the two usage audits of December and uses their form.

## The request

The owner asked for a complete audit of the system's stability, with this bar: *the system must be as stable as macOS; it must
never crash, whatever the reason*; and for everything that can still make its use a problem. The bar is the owner's goal. This
audit reads it as seven things that can be checked:

1. No fault in Grassfield's own code ends the session.
2. A part that fails comes back by itself, with what the person had open, and says so.
3. Nothing waits without a bound: no freeze that only a kill ends.
4. No path leaves the person locked out, or in front of a screen with no way to log out, restart or reach the other session.
5. No update leaves a machine that cannot start, or cannot update again without a terminal.
6. Nothing of the person's (a file, a setting, an arrangement) is lost without a word.
7. Each of these has a proof that was run, on the versions people use.

## How

- Ten readers, one area each: the compositor extension; the session's start, supervision and end; the shell's core; the
  shell's surfaces; the lock and the security process; updates and installation; the bridges and daemons; Files; the other
  apps and the UI library; and what proves stability today. Each read the code with the same questions (what crashes, what
  hangs, what loops, what grows, what is lost, what locks out, what does not come back) and ran what could be run.
- A second reader then opened the cited lines of the gravest findings; those rows say "read twice".
- The column **Seen**: **T** a test or the real code run here, **M** measured here, **C** read in the code. A row marked C
  only is a reasoned reading, not a reproduction.
- **Limit of this audit.** The container has no Hyprland, no Quickshell, no systemd user manager, no pacman from Arch, no
  graphics card; its Qt is 6.4.2 and its compiler g++ 13, not the target's. Nothing was run in a nested or a real session.
  What needed one is listed under "Not checked".

Levels:

| Level | Meaning |
|---|---|
| P0 | The session ends or cannot be used at every login, or the machine cannot update, on a path the product itself leads to, with no way out but a console or a terminal; or a whole class of failure that has no proof at all |
| P1 | A function is lost until the log out or longer, a file or work is lost, the desktop freezes until it is killed, updates stop until a terminal is used; or a recovery mechanism that was never proven |
| P2 | A failure that ends by itself or by a simple gesture; or a serious effect behind an unusual trigger |
| P3 | Narrow, bounded or cosmetic; and suspicions that reading could not settle |

## Result

**144 findings: 7 P0, 27 P1, 52 P2, 58 P3.** No crash was produced in the 26 million inputs given to the fuzzers and no
sanitizer report in the 777 unit tests of the extension's logic: the pure code is in good order. What was found is elsewhere:
in what happens *after* something fails, in the update path, in the code that waits on a disk or another program, and in the
proof.

| Area | P0 | P1 | P2 | P3 | Total |
|---|---|---|---|---|---|
| The session: start, supervision, end (SS) | 1 | 2 | 5 | 6 | 14 |
| The compositor extension (SC) | 1 | | 3 | 7 | 11 |
| Updates, installation, rollback (SP) | 1 | 6 | 7 | 6 | 20 |
| The lock, sleep, the password sheets (SL) | | 3 | 6 | 4 | 13 |
| The shell's core (SU) | | 2 | 4 | 8 | 14 |
| The shell's surfaces (SV) | | 1 | 5 | 7 | 13 |
| The session's daemons (SB) | | 1 | 3 | 10 | 14 |
| Files (SF) | | 3 | 6 | 4 | 13 |
| The other apps and the UI library (SA) | | 1 | 2 | 5 | 8 |
| The machine's resources (SX) | | | 4 | | 4 |
| What proves stability (ST) | 4 | 8 | 7 | 1 | 20 |
| **Total** | **7** | **27** | **52** | **58** | **144** |

The answer to the request, in seven sentences, one per requirement:

1. **A fault in the extension still ends the session, and at every login** (SC-01): the guard that was decided for it
   (ADR-0041, step 6b) was never built. The extension's 18,254 lines of glue have no current proof on the Hyprland people run
   (ST-01).
2. **The parts come back, but not what they held**: a restarted shell or bridge loses Stay Awake, the inhibition of a film,
   small pieces of the arrangement (SU-05, SB-02, SU-11); and when both Quickshell processes cannot run, nothing at all is
   said or offered (SS-01).
3. **Several waits have no bound**: one odd `.desktop` file empties Search and Apps for ever (SU-01, run here), one damaged
   `recently-used.xbel` freezes the shell at every start (SU-02, measured), a dead network mount freezes Files and each new
   launch of it (SF-03), a frozen compositor is watched by nothing (SS-04).
4. **Four ways to be locked out remain**: a Bluetooth keyboard that reconnects on the lock (SL-01), a lock that crashes when
   drawn (SL-03), a security process that hangs at its start (SL-02), and a session that is alive and unusable, which never
   leads to the Omarchy session (SP-05, SS-01).
5. **The update path can stop itself for good**: the hold blocks every system update once Grassfield's updates are off or its
   server is down (SP-01), refuses for packages it was never meant to bound (SP-02, SP-03), and a cut update leaves a lock
   that only `sudo` in a terminal removes (SP-04, and SA-01, run here, makes one from the Settings window).
6. **Four paths lose something without a word**: "Replace" then "Skip" in Files leaves the old file in the Trash and nothing
   in its place (SF-01), a copy cut by a shutdown leaves a cut file under its real name (SF-02), a screen recording runs
   until the disk is full (SV-01), and nothing warns of a disk that fills (SX-01).
7. **Most of the proof is missing**: the chaos test and the endurance test of ADR-0041 do not exist, no gate of stability
   (C1, R1, L1 to L5) has a passing record, sleep and external displays were never tested on hardware, one graphics family
   was tried, CI does not build the extension, and nobody can say how often anything crashed (ST-01 to ST-12).

What holds, and is listed after each table under "Works well", is not small: the separate security process and its
fail-closed lock, the crash-loop counter and safe mode as written, the bounded readers of every bus message and state file
that was fuzzed, the atomic settings file, the display trials that undo themselves, the greeter that always starts.

### Four facts that are not defects of one file

- **The compositor is one process.** When it stops, every app of the session stops with it; ADR-0041 chose to end the
  session cleanly then. Requirement 1 therefore rests on the extension never failing, or on turning it off after it did
  (SC-01), and on seeing a compositor that hangs (SS-04).
- **The ground moves.** Arch and Omarchy replace Qt, Quickshell and Hyprland under Grassfield at any update. The hold is the
  one defence, and today it blocks more than it protects (SP-01 to SP-03); the session's configuration is not checked
  against a new Hyprland before it is used (SP-06).
- **One machine.** Everything measured comes from one Intel laptop and from virtual machines (ST-04).
- **No count.** With no record of crashes, restarts and ended sessions (ST-08), "it never crashes" cannot be measured, on
  any machine, by anyone.

## The session: start, supervision and end

Read (C): the units of `packaging/systemd`, the crash-loop counter, the liveness probe, `grassfield-login`, the session's Lua
configuration, `grassfield-session-end`. Run (T): the session's real `session.lua` under Lua 5.4 with a stand-in for
Hyprland's `hl`, by two readers separately; scratch copies of the counter with a stand-in `systemctl`; the offline tests
(`shell_failures.sh` 59, `shell_watchdog.sh` 29, `unit_restart_limits.sh` 33, `session_end.sh` 58, `lid.sh` 47,
`display_use.sh` 23: all pass); `systemd-analyze verify` on the 28 units and timers (no unit error); shellcheck on the 107
shipped scripts (nothing serious); `luac -p` on the 26 Lua files (no error).

| # | Level | Finding | Where | Proposed correction | Seen |
|---|---|---|---|---|---|
| SS-01 | P0 | **When both Quickshell processes cannot run, every login gives an empty screen: no notice, no menu, no way on the screen to log out, restart or reach the Omarchy session.** The case is the one ADR-0041 expects after a toolkit update from a terminal ("the incident can happen again"). The shell's unit fails three times and is stopped; the security unit meets its start limit and is started again every 30 s to 10 min for ever; the safe-mode card is drawn by the security process, which is down; the probe's notices go to the notification server, which is the shell; the power key is bound to a shell event only, and no Lua file binds a log out. Hyprland lives, so the session lasts more than 20 s and the login's fallback never counts it: the next login is the same. A terminal by Super+Return, or a console, is the way out | `shell/security/safemode/SafeModeModel.js:88-95`; `packaging/bin/grassfield-shell-watchdog:284-301`; `config/hypr/grassfield/bindings.lua:517`; `packaging/bin/grassfield-login:181-186`; `docs/decisions/ADR-0041-stability.md:489,1900` | A last resort that needs neither process: a bind held by the compositor (the power key when the shell does not answer, and one fixed chord) that runs `grassfield-session-end` or a plain dialog; the probe says its notice through `hyprctl notify` when no notification server is there; `grassfield-login` counts a session whose shell never beat as a failed start (with SP-05). A nested test with a `qs` that exits 1 for both units: a notice and a working Log Out within 60 s, the fallback at the next login (R12) | C, read twice |
| SS-02 | P1 | **If Hyprland cuts the first reading of the configuration, the menu bar, the Dock, the lock, the password sheets and the idle lock never start for that session, and nothing starts them later.** Every unit is started by one `hyprland.start` handler, registered at line 175 of 226, after Omarchy's include, the person's `monitors.lua`, `input.lua` and `user.lua`, and two forks. Hyprland 0.57 cuts a reading at 1.5 s (`whole.lua` records it on the test machine on 26 December). The repair is a reload, which gives the bindings back and cannot replay the start. No unit is enabled: nothing else starts them. With the units never started there is no flag, so no safe mode, and the probe's timer never ran. One certain way is line 132: when Omarchy's module was lost, `omarchy.guard_path(...)` is a call on an empty table and stops everything after it | `config/hypr/session.lua:32,96,132,174-176`; `config/hypr/grassfield/autostart.lua:3`; `config/hypr/grassfield/whole.lua:17-20,59-60`; `packaging/arch/PKGBUILD` (no unit enabled) | Register the start handler first in `session.lua`, as `greeter.lua` does; guard line 132; make the start safe to repeat and repeat it from the reload handler when the shell's unit is not active; load `user.lua` after the mandatory modules (the comment there already says "loaded last"). `tests/shell/config_whole.sh` loses each module in turn and still sees one start | T (both readers: `session.lua:132: attempt to call a nil value (field 'guard_path')`, autostart never loaded; 22 of 5,001 cut points end there), read twice. How often Hyprland cuts: not verified |
| SS-04 | P1 | **A compositor that hangs instead of crashing is seen by nothing: the screen stays as it is until the power button is held, and open work is lost.** The probe watches the two Quickshell units; uwsm's unit has no watchdog; Hyprland holds the display, so the console keys are dead. ADR-0041, the security spec and `docs/compat.md` say nothing of a hung compositor | `packaging/bin/grassfield-shell-watchdog:248,276`; `packaging/systemd/wayland-wm@.service.d/10-grassfield.conf`; `packaging/systemd/session-gone` | An owner decision: when both beats are stale, the probe asks Hyprland's socket with a deadline of 2 s; after N misses it ends the compositor's unit with SIGABRT (Hyprland then writes its report) and the login screen comes back. A nested test with SIGSTOP | C, read twice |
| SS-05 | P2 | **The shell can be stopped for good with no safe-mode card.** At the third failure the flag is written, then the unit is stopped, and the stop does not depend on the write. With no room in the runtime folder: no flag, a unit "inactive", and safe mode knows only "flag" or "start limit" | `packaging/bin/grassfield-shell-failed:139-141`; `SafeModeModel.js:93-95` | Stop only when the flag is in place; read "inactive, session alive, no shell for N looks" as safe mode too. A case in `tests/shell/shell_failures.sh` | T (a scratch copy: the stop logged, no flag file, the journal still says "safe mode state written") |
| SS-06 | P2 | **With a runtime folder that cannot be written, a crash loop of the shell is never counted and can run for the whole session**: the bar and the Dock flash for ever. The existing test holds this as intended ("a counter that cannot count counts nothing") | `packaging/bin/grassfield-shell-failed:123-132` | Count without a file: the unit's `NRestarts` from `systemctl show`, or a second ledger under the state folder | T (five failures in 40 s: five "not counted", no stop) |
| SS-08 | P2 | **When Log Out, Restart or Shut Down cannot be done, the screen dims, comes back, and nothing says why.** `systemctl reboot` refused (an inhibitor, another person's open session) is one line on stderr of a detached helper; a password asked by logind is cut at 10 s | `packaging/bin/grassfield-session-end:81,212-242`; `shell/services/Power.qml:64-71` | A notice from `finish` that names the reason; no 10 s bound on a password sheet | C |
| SS-09 | P2 | **A session that dies at login sends the person back to the login screen twice without a word, then alternates with Omarchy for ever.** Nothing on the login screen reads the count; a state file that cannot be written means no fallback at all; only a death within 20 s counts | `packaging/bin/grassfield-login:44-46,61-70,181-186,224-231` | One line on the login screen ("Grassfield could not start; Omarchy was opened instead"); keep the fallback until a Grassfield session reached its first beat | C; T for the counting |
| SS-10 | P2 | **`grassfield-login-check` says the login path is healthy without looking at what breaks a login**: that `Hyprland` and `qs` run, that `session.lua` passes `--verify-config`, that the units and the shell's files are there, that the extension matches | `packaging/bin/grassfield-login-check:28-38` | Add those checks; run it from the pacman hook after a transaction that touches Hyprland, Quickshell or Qt | C |
| SS-11 | P3 | Seven units have no stop bound: a stuck one can hold a log out or a shutdown for 90 s (it happened once with `bt-agent`, ADR-0035) | `grassfield-shell-watchdog`, `-file-manager`, `-portal`, `-portal-settings`, `-pacman-watch`, `-login-language`, `-shell-failed` `.service` | `TimeoutStopSec=5`; `unit_restart_limits.sh` requires it everywhere | T (grep) |
| SS-12 | P3 | Each stop of the shell first waits for `grassfield-energy reset`, which takes a lock without a bound and calls `systemctl` once per limited app, under a stop bound of 5 s | `packaging/systemd/grassfield-shell.service:98,109` | `flock -w 1`, one call, `timeout 3` | C |
| SS-13 | P3 | The low-battery warnings can be absent for a whole session: with no battery seen at its start the watcher ends with success and is not started again | `packaging/bin/grassfield-battery-watch:215-217` | Keep looking for a battery | C |
| SS-14 | P3 | Two watchers can stop for the rest of the session unseen: the crash watcher at its start limit (no more "was closed" notices), the pacman watcher at its trigger limit (no more "log out to finish updating") | `grassfield-crash-watch.service`; `grassfield-pacman-watch.path` | `Restart=always` with growing pauses; a debounce | C |
| SS-15 | P3 | Under disk pressure the probe may kill a slow, healthy shell: its allowance reads the processor's and the memory's pressure, not the disk's (a suspicion) | `packaging/bin/grassfield-shell-watchdog:112-117,147` | Read `io` pressure too | C |
| SS-16 | P3 | A full runtime folder raises an uncaught error in the display helper after the displays were changed | `packaging/bin/grassfield-display-use:151-153` | Catch `OSError` | C |

The session reader also found the extension loaded again after a crash (SC-01) and the probe killing healthy processes on a
full runtime folder (SL-06, SU-04); they are counted once, there.

Works well: a compositor crash ends the session instead of leaving half of one; the counter (three failures in 600 s of
monotonic time, a log out not counted, Try Again keeps the flag until the shell is seen active); the probe kills only a
running unit whose own process wrote the stale beat; the sleep-lock gate arms Omarchy's lock at any doubt; the lock key
still locks when the security process does not answer; the last lit display is never turned off; `grassfield-session-end`
never reads an unknown window list as "no windows"; "Change User" shows the asking session again, locked, when the login
screen does not appear within 25 s.

## The compositor extension

Read (C): `compositor/src` (glue: the entry points, the protocol servers, the deferred callbacks, the draw paths; `Tiling.cpp`
and `Stages.cpp` in part), the loader in `config/hypr`, and the sources of Hyprland 0.56.2 and 0.57.2 for what the extension
relies on. Run: the 777 unit tests of `compositor/src/core` under ASan and UBSan (g++ 13, `<format>` added by flag: all pass,
no report) (T); the 17 parser fuzzers at 300,000 rounds on four seeds, 20.4 million inputs, no crash (M); the real
`session.lua` and `compositor.lua` under Lua 5.4 with a count hook every 10,000 instructions, as Hyprland's own, at each of
5,001 cut points (T); `grassfield-compositor-rebuild --vetted` timed (M). The extension itself was not built or loaded: no
Hyprland headers here.

| # | Level | Finding | Where | Proposed correction | Seen |
|---|---|---|---|---|---|
| SC-01 | P0 | **A fault in the extension at the start of a session ends the session at every login, and nothing turns the extension off.** It runs inside Hyprland; a fault there is Hyprland's (neither version recovers one), and by decision a compositor crash ends the session. The next login reads the same configuration and loads the same file. ADR-0041 step 6b (decision SQ-6, option A: read the crash report at the next login, load no extension once, say so with "Turn On Again") is recorded as answered and is not built: no line of `config/hypr` reads a crash report, and the string "Turn On Again" exists nowhere. There is no file or variable that starts a session without the extension. Only a crash within 20 s of the login reaches the login's fallback, which alternates | `config/hypr/session.lua:186-225`; `config/hypr/grassfield/compositor.lua:261-295`; `docs/decisions/ADR-0041-stability.md:1518-1522,1837,1919-1924` | Build 6b. A form that needs no report: a mark "extension loaded" written before the load and removed by the shell once the session is usable; a mark still there at the next first reading means the last start died: load nothing once, say so. And honour a file such as `~/.config/grassfield/hypr/no-extension`. The nested proof the ADR names | C, read twice (by three readers) |
| SC-02 | P2 | **On a slow reload the extension can go away for a second or more (title bars, Plateaus, minimise, tiling), then come back.** Hyprland unloads an extension that a reading no longer names, and the extension is named last in `session.lua`: a reading cut before its end drops it, with its state. `whole.lua` then reads again and loads it | `config/hypr/session.lua:186-225`; `config/hypr/grassfield/whole.lua:1-6,17-21` | Name the extension first, right after `whole`; on a reload decide from the runtime note alone. The harness as a CI test: the extension named at every cut point | T (222 of 5,001 cut points, 4.4 %, end with no extension named; the stand-in changes the counts a little) |
| SC-03 | P2 | **With an extension rebuilt on the machine, a slow or failed check at a reload can drop it, or replace it by the packaged build that refuses, with an error bar and no new try.** No module is missing, so `whole.lua` does not read again | `config/hypr/session.lua:192-213`; `config/hypr/grassfield/compositor.lua:144-160,275-294` | At a reload keep what the note names without running the check; the fallback prefers the note's path; `whole.lua` reads again when a note exists and no extension is named | T (22 of 5,001 cut points) |
| SC-04 | P2 | **Each login with a rebuilt extension stops the compositor twice on a bash script of some 40 processes, under a bound (6 s) longer than Hyprland's own (1.5 s).** A cold disk at login is when it is slow, which feeds SC-02 and SC-03 | `config/hypr/grassfield/compositor.lua:135-160,191-242`; `packaging/arch/grassfield-compositor-rebuild:98-160` | Check off the compositor's thread, then load; at the least a bound under 1 s and one fork per login | M (warm: 88, 107 and 139 ms; 70 clones); cold: not measured |
| SC-06 | P3 | A part of the extension that throws at each frame or pointer move writes one log line per call, outside the log budget | `compositor/src/Plugin.hpp:178-190` against `:162-176` | The budget in `guarded` | C |
| SC-07 | P3 | A focus that bounces between Plateaus and Hyprland would spin the compositor: the deferred callbacks of `Stages.cpp` have neither the rate budget nor the 1 s bound that the three other such paths have (a suspicion: no case that fails to settle was found) | `compositor/src/Stages.cpp:450-460,1024-1097`; `compositor/src/core/DeferredFocus.hpp:43-54` | The budget of `LayerPointer` | C |
| SC-08 | P3 | A window's title is laid out in the draw path, twice per new title, with no bound on its length | `compositor/src/Titlebar.cpp:1356-1380` | Cut the title to some hundreds of characters first | C |
| SC-09 | P3 | The menu server reads a surface's data without the check that the drag server has (Hyprland's own protocols do the same) | `compositor/src/AppmenuServer.cpp:268` against `ToplevelDrag.cpp:784` | The same check | C |
| SC-10 | P3 | A client that holds very many menu or drag objects costs time by the square on the compositor's thread when it leaves; no cap per client | `compositor/src/AppmenuServer.cpp:148-150`; `ToplevelDrag.cpp:186-188` | A cap per client | C |
| SC-11 | P3 | The extension's file probes read on the compositor's thread; a path on a mount that hangs would stop Hyprland (the callers give local paths) | `compositor/src/Ipc.cpp:764-815`; `compositor/src/core/FileProbe.cpp:52-79` | Refuse paths outside the runtime, cache and system folders | C |
| SC-12 | P3 | `compositor/tests/TilingTest.cpp` uses `std::format` without `<format>`: it does not build with g++ 13 | `compositor/tests/TilingTest.cpp:551,556,564` | The include | M |

Works well: another ABI is refused before anything is hooked, and a second copy is refused; every entry from Lua copies its
arguments and works inside a guard; the readers are bounded and pass the fuzzers; events are merged and budgeted and fit
Hyprland's 1,024 bytes; no thread, socket or child process in the extension; the protocol servers guard every handler and
bound every string; decorations refuse an empty box and unregister themselves; the library is never unloaded at run time.

## Updates, installation and rollback

Read (C): the root helpers of `packaging/pacman/`, `packaging/arch/`, the installation script, `grassfield-login`, the greeter's start, `config/hypr/session.lua`, Software Update in Settings.
Run (T): `tests/shell/update_checked_dbs.sh` and `update_startup_files.sh` pass in the container. Nothing was run with pacman, Hyprland or systemd.
Every correction of this section touches the update helpers, the installation script or the greeter: security review (R12).

| # | Level | Finding | Where | Proposed correction | Seen |
|---|---|---|---|---|---|
| SP-01 | P0 | **With Grassfield's updates turned off, or its server down, the first move of Qt or Quickshell by Omarchy blocks every system update, and no button lifts it.** "Turn Off Grassfield Updates…" (the pane's own main action while an update is refused) removes the repository, its list and its keys, and leaves `grassfield-hold` installed. pacman then refuses every `-Syu` ("required by grassfield-hold"); Update Now ends with "a compatible Grassfield update is expected soon", which is no longer true; "Allow…" refuses because the repository is gone, and with the server only down it has to download `grassfield-unhold` from that server. Only `pacman -Rdd grassfield-hold` in a terminal recovers it. `docs/specs/updates.md` U47 promises the opposite | `packaging/pacman/grassfield-channel.sh:351-357` (`gf_off`), `:417` (`gf_has_section`); `packaging/pacman/grassfield-update-helper:970-1012`; `apps/settings/qml/SoftwareUpdatePage.qml:255-259` | Turn Off and "Update Without Grassfield" lift the hold without the network: ship the empty twin's package file inside `grassfield-desktop` and install it with `pacman -U`, or a helper verb that removes the bound. The pane says what is true when the repository is off. A container case in `tests/integration/update_hold.sh`: repository removed, a Qt minor move, one offered action completes | C, read twice |
| SP-02 | P1 | **Update Now refuses every update, with no action that helps, each time Hyprland, aquamarine or kcoreaddons moves by a minor before Grassfield is rebuilt.** KF6 publishes a minor every month. The check compares five packages; the exemption of "Allow…" covers two (`qt6-base`, `quickshell`). ADR-0041 itself says that kcoreaddons must never be bounded. The loop also judges what is already installed: after one update from a terminal moved Hyprland, every later plan that touches a tracked package is refused | `packaging/pacman/grassfield-update-helper:155` (`GU_TRACKED`), `:967-969` (`u27_exempt`), `:993-1009`; `docs/decisions/ADR-0041-stability.md:1111-1112` | Keep kcoreaddons and aquamarine for the restart advice only; treat Hyprland as ADR-0009 does (the extension is left out, never a refusal); extend the exemption to every tracked package once the person allowed untested updates; give the refusal an action. `tests/ci/hold_parity.py` fails when the check refuses what the hold does not bound | C, read twice |
| SP-03 | P1 | **A new major of `libghostty-vt` in Arch blocks every system update on every machine, and the message sends the person to a terminal that fails the same way.** `grassfield-desktop` depends on `libghostty-vt<2`. The helper recognises only "required by grassfield-hold": this refusal is read as a plain failure, "Update in Terminal…" | `packaging/arch/PKGBUILD:355-362`; `packaging/pacman/grassfield-update-helper:684-687` | Move the bound into the hold pair, so that "Allow…" lifts it; add the package to the watch job and to `hold_parity.py`; read a refusal that names `grassfield-desktop` as "needs a newer Grassfield" | C, read twice |
| SP-04 | P1 | **After a power cut or a hard reset during any update, Update Now, Repair, Turn Off, Allow, Set Up and the snapshots all refuse until someone deletes a file with sudo in a terminal, and the messages are wrong.** The helper proves that no process holds `/var/lib/pacman/db.lck` and still stops ("nothing was changed", while packages may be half installed); the channel verbs say "pacman is running… try again when it has finished", which never becomes true. The run's state is in `/run`: after the restart nothing says an update was cut | `packaging/pacman/grassfield-update-helper:528-540`; `packaging/pacman/grassfield-channel.sh:121-123`; `apps/settings/qml/SoftwareUpdatePage.qml:298-300` | In the root helper, remove a lock that no process holds and that is older than this start of the computer, write it in the log, and go on with a plan that names the half-installed packages; the same test in `gf_require_unlocked`. A case in `tests/shell/update_stall.sh`: a lock dated before the start, no holder | C, read twice |
| SP-05 | P1 | **When an update leaves the Grassfield session alive but unusable, nothing offers the Omarchy session.** Safe mode offers "Try Again" and "Log Out". The fallback of the login counts only sessions that end within 20 s twice in a row: a session whose compositor runs is never counted. The login screen starts one fixed command and has no choice of session. The ways out are Settings (out of reach without a desktop) or a command | `packaging/bin/grassfield-login:181-186`; `packaging/greetd/ui/Login.qml:63`; `shell/security/safemode/SafeModeCard.qml:189,206` | "Open Omarchy at the next login" on the safe-mode card (`grassfield-login set omarchy`); a session that ended in safe mode counts as a failed start. A case in `tests/shell/login_session.sh` | C, read twice |
| SP-06 | P1 | **After a Hyprland update, the session's own configuration is never checked before it is used, although the login screen's is.** Hyprland is never bounded (by decision), so `omarchy update` installs any version. `session.lua` requires `grassfield.core`, `autostart` and `system` without protection: a change of Hyprland's Lua interface stops the configuration before the shell's units start, the session lives more than 20 s, and SP-05 applies. The greeter gets `Hyprland --verify-config` at each start and falls back; the session does not. CI and `just check` run on Hyprland 0.56.2 while the only Omarchy the installer accepts ships 0.57.2 | `config/hypr/session.lua:174-176`; `packaging/wayland-sessions/grassfield.desktop:11`; `packaging/greetd/grassfield-greetd-start:141-162`; `scripts/gates/ci.sh:32-33` | `grassfield-login start` runs the bounded `--verify-config` on `session.lua` and starts Omarchy's session once, with a notice, when it fails; the same check in the rc gate; CI on the Hyprland that Omarchy ships. What Hyprland shows on a failed `require` was not run | C |
| SP-07 | P1 | **"Allow system updates Grassfield hasn't tested…" can fail exactly when it is needed.** It installs the version of `grassfield-unhold` read from a package list that a refused Update Now never renewed; if the server no longer serves that file, "pacman could not install grassfield-unhold". "Check Now" renews another copy | `packaging/pacman/grassfield-channel.sh:421-426,452`; `packaging/pacman/grassfield-hold-helper` | Renew the `[grassfield]` list before the version is read. Depends on how long the server keeps old files, which is not in this repository | C |
| SP-08 | P2 | **A kernel update whose start-up image failed for one kernel can be reported as a success with "Restart", and a full start-up partition is never looked at before.** One "Initcpio image generation successful" counts as success although another kernel printed "mkinitcpio failed for kernel"; the `startup-files` verb and the installation script know this trap, the main run does not. Only `/` is checked for room | `packaging/pacman/grassfield-update-helper:1405-1407` against `:591` | The rule of line 591 in the run; refuse to start when the start-up partition has less room than the installed images need. A case in `tests/shell/update_startup_files.sh` with one success and one failure | C |
| SP-09 | P2 | **Restart or Shut Down chosen while an update installs closes the person's apps, then nothing happens and nothing says why.** The apps are asked to quit first; `systemctl reboot` is then refused by the update's inhibitor | `packaging/bin/grassfield-session-end:220-242`; `shell/services/Power.qml:65-71` | Read the update's state before any app is closed: "An update is being installed; the computer restarts when it is done" | C |
| SP-10 | P2 | **Closing the lid during an update puts the computer to sleep in the middle of the transaction.** The inhibitor is `sleep:idle:shutdown`; the lid needs `handle-lid-switch`. On battery this can end in SP-04. The download's stall detector uses the wall clock and reads the sleep as a stall | `packaging/pacman/grassfield-update-helper:1223-1224,573-574` | Add `handle-lid-switch`; a monotonic clock in the detector. logind's default on Omarchy was not verified | C |
| SP-11 | P2 | **Between an update and the log out, a change of display, keyboard, trackpad or shortcut makes the old compositor read the new configuration.** The reload waits for pacman's lock up to a bound, then "goes ahead anyway" on a tree that may be half replaced | `shell/platform/SessionConfig.qml:69-74,91-93` | While a log out is owed for an update, hold the reloads that are not a display trial and say "applies after you log in again" | C |
| SP-12 | P2 | **The uninstallation run from inside the Grassfield session removes the session's own tools; Restart, Shut Down and Log Out then do nothing.** | `packaging/install/grassfield-install.sh.in:1306-1308,1354`; `shell/services/Power.qml:65-71` | In a Grassfield session: set the next login to Omarchy, ask to log out, remove from there, or restart the computer itself at the end | C |
| SP-13 | P2 | **During a hold, Omarchy's update in a terminal renews the package lists, is refused, and leaves the machine "synced, not upgraded": what is installed next is a partial upgrade.** | `docs/decisions/ADR-0041-stability.md:1133-1136`; `packaging/pacman/pre-refresh-pacman` | The hook Grassfield already has in `omarchy update` sees the refusal on a copy and stops before the lists are renewed | C |
| SP-14 | P2 | **After an update, a shell that restarts runs the new files with the old extension and the old lock process; the difference is announced, never handled.** The protocol stays "gfc/1" although an event changed under that name | `shell/platform/UpdateNotice.qml:25`; `shell/platform/Capabilities.qml:21`; `packaging/arch/PKGBUILD:747-749` | When the extension's version differs from the shell's, the degraded mode until the log out; a CI check that a changed event changes the protocol's name | C |
| SP-15 | P3 | The update goes on when the snapshot failed, and going back to a snapshot needs a working session, then a terminal (Limine: the boot menu) | `packaging/pacman/grassfield-update-helper:1235-1253`; `apps/settings/qml/SnapshotsSheet.qml:98-99` | Ask before going on without a snapshot; "start from the last snapshot" from the login screen or safe mode | C |
| SP-16 | P3 | An installation stopped between the packages and the session's step starts Grassfield at the next login even when `--session omarchy` was asked; a closed terminal may cut the rollback (PIPE is not ignored) | `packaging/install/grassfield-install.sh.in:1415-1419,199,447` | Write the choice before installing; ignore PIPE in `on_exit` | C |
| SP-18 | P3 | The package scriptlet can hold a transaction for two minutes, and its advice goes to pacman's output, which Update Now never shows | `packaging/pacman/grassfield-channel-scriptlet:25` | Wait 0 in a scriptlet; pass the advice through the helper's outcome | C |
| SP-19 | P3 | The hold lets Qt patch releases through because "no private Qt interface that changes within a minor is used": Terminal links `Qt6::GuiPrivate` and `QuickPrivate` | `docs/decisions/ADR-0033-software-update.md:1081-1083`; `apps/terminal/CMakeLists.txt:45` | Correct the ADR; a start test of Terminal in the rc gate | C |
| SP-20 | P3 | No gate installs the previous published version and updates it to the candidate | `scripts/gates/release-check.sh:8-24` | A step of `release-check` that does it in the throwaway container | C |

One more finding of this section (P3) is not described here: see "Not described here".

Works well: every path of the greeter's start ends in `exec greetd` and falls back to Omarchy's configuration; a removed package never locks the person out of a login; hot reload is off in the real session; the extension is chosen by its ABI stamp before it is loaded and never built as root; Update Now plans on a copy of the lists and runs in a system unit that outlives Settings and a log out; the scriptlets restart nothing; the installation script refuses an unsupported machine before it changes anything.

## The lock, sleep and the password sheets

Read (C): `shell/security/`, `LockClient`, the liveness probe's part for this process, the unit, the lid script, the prompter's reader. Run (T): the lock's state machine (`LockMachine.js`) under node; the prompter's protocol fuzz, 5.2 million inputs under ASan and UBSan, no finding (M).
Every correction here is under the security review (R12); none may unlock to recover (SP-1 of ADR-0041).

| # | Level | Finding | Where | Proposed correction | Seen |
|---|---|---|---|---|---|
| SL-01 | P1 | **After a Bluetooth keyboard reconnects on the lock screen, the password field takes no key.** Quickshell ignores the keys of a keyboard that the compositor made again until the surface loses and gets the keyboard. The only correction is in the compositor extension, which is an optional package and is absent after each Hyprland update until it is rebuilt. The process is alive and beats, so nothing restarts it. A desktop with a Bluetooth keyboard only is locked out (the spec says so: "a lock-out") | `docs/specs/security.md:2358-2374`; `packaging/arch/PKGBUILD:385-386,745`; `tests/security/lock_keyboard_replaced.sh` | The lock notices a keyboard that arrives while it holds and makes its surfaces again inside the held lock; at the least a pointer control "The keyboard does not answer" that ends the process, so that it is restarted and takes the lock back from its marker. The test becomes required without the extension | C |
| SL-02 | P1 | **A security process that hangs while it starts is never restarted; if the session was locked, the compositor's "lock screen died" screen stays.** The probe kills only the process that wrote the heartbeat file. After a crash the file still holds the dead process's line: the new one is "new", and its count goes back to zero every 80 s, for ever. systemd sees a running unit. The same holds for the UI's unit. No call that blocks at start was found: the gap is certain, its trigger is not | `packaging/bin/grassfield-shell-watchdog:200,220-227,283`; `docs/decisions/ADR-0041-stability.md:1655-1656` | Judge a process that never beat by its age: running for more than 120 s (`ActiveEnterTimestampMonotonic`, in the question already asked) with no beat of its own gets the same kill. A case in `tests/shell/shell_watchdog.sh` | C, read twice |
| SL-03 | P1 | **If the lock screen crashes each time it is drawn, the person is locked out and needs a console.** Each restart reads the marker and draws the same full lock: stills, effects, picture. After five starts the probe tries again after 30 s, 60 s, up to 10 minutes, into the same crash. No start draws less than the one before | `packaging/systemd/grassfield-security.service:21-22`; `packaging/bin/grassfield-shell-watchdog:284-301`; `shell/security/lock/Lock.qml:545-555`; `docs/specs/security.md:2378-2382` | Count the starts that found the session locked; from the third in a row, a plain lock: the ground colour, the password field and the message, nothing else. An unlock clears the count | C |
| SL-04 | P2 | **If the lock's view fails to load twice, the lock shows a plain colour with no password field, for as long as the process lives.** One retry, then nothing; the process is healthy and beats | `shell/security/lock/LockViewLoader.qml:31-38` | After the failed retry, a fallback view written in the loader (ground and field); if that fails too, end the process so that a new one takes the lock back | C, read twice |
| SL-05 | P2 | **Until the compositor confirms the lock, a typed password vanishes with no message; a lock that is never confirmed stays so.** The field is enabled in the state "locking", empties itself on Return, and the request is dropped. The project measured a lock "confirmed 5 s after the request". The state has no bound in time | `shell/security/LockController.qml:54,174-175`; `shell/security/lock/Lock.qml:372-381,822-824`; `ui/Grassfield/Ui/PasswordField.qml:115-122` | The field stays disabled, with its busy text, until the state is "locked"; after about 15 s in "locking" the process ends and a new one takes the lock back | T (state machine), C |
| SL-06 | P2 | **When the session's runtime folder is full, the probe kills a healthy security process, and the desktop's menus, Search and the Dock's menus stop opening until room is made.** The lock state can no longer be written; the UI reads it as stale, so as locked; the probe cannot tell a failed write from a hang. The UI's own heartbeat has the same fault (SU-04) | `shell/security/lock/LockPublisher.qml:68-85`; `packaging/bin/grassfield-shell-watchdog:259-283` | Before the kill, ask the process once over IPC (5 s): an answer means it runs, no kill, and a notice that the runtime folder is full | C |
| SL-09 | P2 | **When two programs ask for an administrator's password at the same moment, the first waits for ever with no sheet.** Quickshell's agent replaces an open request by the next. The spec lists it as open | `shell/security/polkit/AuthDialogModel.qml:112-145`; `docs/specs/security.md:1629-1645` | Cancel the replaced request at once (its program is told no and can ask again), until Quickshell queues them | C |
| SL-10 | P3 | A restart of the security process longer than 5 s closes the open menus and ends Stay Awake without a word | `shell/services/StayAwake.qml:85-92`; `shell/lib/LockState.js:24` | End Stay Awake on a confirmed lock, not on a stale reading | C |
| SL-11 | P3 | If the password sheets cannot be made at start, every administrator request is refused for the session and nothing on the screen says why | `shell/security/host/SecurityHost.qml:137-167` | A notice, and another try at the next unlock | C |
| SL-12 | P3 | The memory limits of the process that draws the lock were never measured with the lock drawn (the unit says so) | `packaging/systemd/grassfield-security.service:93-106` | `scripts/gates/rss.sh --nested`, locked, on several 4K outputs; `MemoryHigh` at twice the locked peak | C |
| SL-13 | P3 | A PAM stack that asks a second question can never unlock, and the message does not say why | `shell/security/LockController.qml:217-221,358` | Its own message, and a line in the known limits | C |
| SX-04 | P2 | **The process that draws the lock keeps the processor limit that was taken off the desktop for stopping it.** `CPUQuota=150%` stopped the UI 429 times in 40 minutes on the owner's laptop at 1 GHz (URR-076) and was removed from its unit on 28 December; the security unit still has it. Never measured with the lock drawn | `packaging/systemd/grassfield-security.service` (`CPUQuota=150%`) against the comment of `grassfield-shell.service` ("No CPUQuota=") | Read `nr_throttled` of the unit's `cpu.stat` after a lock and an unlock on battery in Low Power Mode; remove the quota if it is ever above 0 | C |

Two more findings of this section (P2) are not described here: see "Not described here".

Works well: only a PAM or fingerprint success leads to "unlocked", and a state that cannot be read is "locking"; each password check is bounded at 30 s; the release ends by a timer, not by the animation; a restart while locked takes the lock back from the marker before the first state is published; the UI reads a missing or stale state as locked; an idle inhibition cannot outlive the program that holds it; the prompter's reader is bounded and a lost shell cancels every request.

## The shell's core (services, platform, state)

Read (C): `shell/shell.qml`, `shell/services`, `shell/platform`, `shell/lib`, `shell/store`, `shell/apps`. Run (T): the real helper scripts on scratch folders, the pure `.js` files under node 22 (107 parsing functions on 53 hostile inputs: none throws or stalls on what a caller can pass), the settings file's own reading script on a FIFO, a link to a device, a folder, a file of 2 MB, an empty file, a loop of links (each answered in under 25 ms). Nothing ran inside Quickshell.

| # | Level | Finding | Where | Proposed correction | Seen |
|---|---|---|---|---|---|
| SU-01 | P1 | **Search lists no app and the Apps panel is empty at every start, with nothing said, when one name ending in `.desktop` is a FIFO, a link to a device, or on a mount that does not answer.** `find -L` lists it (no `-type f`, no bound on size) and awk opens it and never returns. The process has no deadline, and the lists of Search and Apps are built only when it ends. The Dock appears after its own bound; its recent apps never move. The same at the next login. The sibling script already has the guard | `shell/apps/hidden-entries.sh:21,45`; `shell/apps/entry-names.sh:27,66`; `shell/services/Apps.qml:196-238`; the guard: `shell/dock/mime-data.sh:23` | The `find` of `mime-data.sh` (`-type f -readable -size -256k`) in both scripts, `timeout`, and `Apps.qml` publishes its list when the run ends without output or passes a deadline. `tests/shell/hidden_entries.sh` and `entry_names.sh` with a FIFO, a link to `/dev/zero` and a sparse file of 1 GiB. ADR-0041 step 5 named these two scripts for this test | T (both scripts ended only at the test's 6 s bound; 22 ms without the FIFO), read twice |
| SU-02 | P1 | **A malformed `recently-used.xbel` freezes the whole shell two seconds after every start, long enough for the liveness probe to kill it, again at each restart, until safe mode.** The file is GTK's; any app writes it; it has no bound and is not in ADR-0020's table. It is parsed on the GUI thread with a pattern whose cost is the square of the number of bookmarks without a closing tag. A file written by GLib is well formed and costs nothing: the trigger is a damaged or foreign file | `shell/services/RecentItems.qml:131-168` (and `waitForJob()` at `:136`); `shell/search/Files.js:157-178` | Read through a bounded helper (a regular file, 2 MiB at most), off the GUI thread; parse in one pass; no `waitForJob()`. A unit test: 100,000 openings without an end within 50 ms | T (the real `Files.js` under node: 40,000 well-formed bookmarks 0.3 s; 20,000 unterminated 1.5 s; 100,000, 2.6 MiB, 31 s), read twice |
| SU-03 | P2 | **After a damaged `grassfield.json`, a login starts without the screen reader, the zoom, the colour filter and the on-screen keyboard, and their keys cannot turn them on.** These services wait for a valid file; the repair is a banner in Settings, which a person who needs the screen reader cannot reach | `shell/shell.qml:323-362`; `shell/services/ScreenReader.qml:27-29`; `shell/platform/Zoom.qml:39,116-118`; `shell/store/SettingsStore.qml:322-341` | These services wait for "read", not "valid"; an unusable file takes the accessibility keys from `settings-last.json`; a key applies in memory while writing is blocked; a notice with the repair | C; T for one trigger (a file of NUL bytes reads "incomplete") |
| SU-04 | P2 | **When the runtime folder cannot be written, the probe kills a healthy shell after about 80 s, then no longer sees a real hang.** The heartbeat is a file write with no failure handler | `shell/services/ShellHealth.qml:82-99`; `packaging/bin/grassfield-shell-watchdog:189-213` | On a failed write, say it once and remove the file (an absent beat is never judged); or beat by the file's date. What Quickshell does on a full disk was not verified | C |
| SU-05 | P2 | **Stay Awake ends without a word each time the shell restarts; the displays then sleep and the session locks during the presentation it was turned on for.** By design nothing is stored | `shell/services/StayAwake.qml:14-23` | Keep the choice and its end in the runtime folder, for the same compositor instance and an unlocked session (R12: the idle lease) | C |
| SU-06 | P2 | **Show Desktop can stop the menu bar, the Dock and every menu for seconds on a busy disk**: the freeze reported on 28 December and corrected elsewhere. `show-desktop.json` is written with a plain `setText` several times per use; a second one waits on the GUI thread. The Layout Editor's Save reads and writes `shortcuts.lua` the same way | `shell/platform/Compositor.qml:1544-1547,1584-1589`; `shell/platform/SessionConfig.qml:45-59,198-204`; the rule: `shell/lib/StateFile.qml:6-9` | Both through `StateFile`. A CI rule: no `.setText(` outside `StateFile.qml` except under the runtime folder | C |
| SU-07 | P3 | While a write of the settings hangs, the shell starts `mkdir -p` seven times a second, and what changed is kept in memory only | `shell/store/SettingsStore.qml:925-936,1345-1408` | Wait for the writer's end instead of asking again; a deadline for the writer | C |
| SU-08 | P3 | A shell that spins uses a whole core for the session and nothing sees it: the heartbeat still runs, the unit has no processor limit, the health line has no processor time | `shell/services/ShellHealth.qml:90-113`; `shell/services/process-health.sh` | Add the process's own time to the health line; a journal line above a threshold at rest | C |
| SU-09 | P3 | Six background helpers are started once (edits of `.desktop` files, the radio switches, rotation, zoom following the keyboard, the trackpad, the Trash): when one dies its function is gone until the next login | `shell/services/Apps.qml:187-195`, `Rfkill.qml:90-97`, `Touchpad.qml:109-119`, `Trash.qml:118-135`; `shell/platform/PanelRotation.qml:104-119`, `Zoom.qml:88-101` | One component in `shell/lib` that starts a helper again with a growing pause, as `SharePicker.qml` does for its own | C |
| SU-10 | P3 | With an input method set up and its reader unable to run, the shell starts a Python process every 5 s for the whole session | `shell/platform/InputSource.qml:126,213-235` | A pause that doubles to 5 minutes; stop on "not found" | C |
| SU-11 | P3 | A restart of the shell loses, without a word: the desktop of a hidden window, the grouping of a window minimised into its app's tile, the live miniatures, and the apps of last time not yet started | `shell/platform/Compositor.qml:393-395,1392-1406`; `shell/services/Miniatures.qml:14`, `ReopenApps.qml:81-88` | Three small records in the runtime folder, by compositor instance | C |
| SU-12 | P3 | A clock set back just after a headset connects delays the automatic switch of the sound by the size of the step | `shell/services/Audio.qml:375`; `shell/services/AudioRoutingLogic.js:263-267` | A monotonic clock, as Stay Awake has | C |
| SU-13 | P3 | The list of apps to reopen can be left empty by two writers that share one temporary name (a narrow race, not reproduced) | `shell/services/write-private.sh:21-30`; `shell/services/ReopenApps.qml:44-48` | `mktemp`; queue the last text behind the running writer | C |
| SU-14 | P3 | A display plugged or unplugged may leave the shell with no monitor described: two refreshes for the two events Hyprland sends, which the same file says can empty Quickshell's model (a suspicion) | `shell/platform/Displays.qml:296-298` against `:187-194` | One refresh per burst | C |

Works well: the settings file's reading (bounded, tolerant, atomic write with a growing pause); every `JSON.parse` of the shell and the apps that reads a file or another program is in a `try` (159 looked at); the clock's ticking and the phase of the day (3.6 million samples over a year: always a later next time); sockets closed in a later turn, never inside their own signal; the extension's handshake stops after 5 minutes and takes a late one; the menu bridge's limits and its reconnection; the hard bound that shows the bars whatever is pending; the bounded caches (icons 128 MiB, histories, window maps).

## The session's daemons (menu bridge, Connect, portal, clipboard)

Read (C): `bridges/menu-bridge`, `bridges/connect`, `apps/portal`, `apps/portal-settings`, `apps/clipboard-helper`, their units. Run (M): two small programs with the same calls as the code, on Qt 6.4.2 (not the target's Qt). cppcheck 2.13 on all of it: nothing but false alarms.

| # | Level | Finding | Where | Proposed correction | Seen |
|---|---|---|---|---|---|
| SB-01 | P1 | **One application with a status item can make the menu bridge crash in a loop: the tray's pictures, the apps' badges and "keep the screen awake" fall at each crash, and after five the global menus are off for the session.** The reply to the bridge's question about a status item is read as a dictionary without a look at its type; a reply of another type crashes the process inside QtDBus. The call is not counted as "in flight", so nobody is blamed, and the item is asked again after each restart. Every other reader of the bridge checks the type; the portal's code names the hazard ("QtDBus would read past it (a crash)") | `bridges/menu-bridge/src/TrayPictures.cpp:165-168`; `Bridge.cpp:132,577-579,713-741`; the guard elsewhere: `apps/portal/src/chooserlogic.cpp:80-91` | Require the reply's signature `a{sv}` before the cast; count the question as a call in flight. Fixture items that answer other types in `tests/unit/menu-bridge` and `tests/integration/menu_bridge_memory.sh` | M (the same four lines crash with exit 139 on two kinds of reply; three others return), read twice |
| SB-02 | P2 | **After any restart of the menu bridge, a film or a presentation that kept the screen awake no longer does: the display dims and the session locks while it plays.** The inhibitions are in memory only; the app still believes it holds one and is never told. The spec says nothing of it | `bridges/menu-bridge/src/ScreenSaver.cpp:33-50`; `Penalties.cpp:410-424`; `docs/specs/menu-bridge.md:234-254` | Write each inhibition (cookie, sender, app) in the state file and take back those whose sender is still on the bus. A case in `tests/integration/screensaver_inhibit.sh` | C |
| SB-03 | P2 | **After five crashes of the bridge in an hour, the global menus are gone for the rest of the session, nothing is said, and the way back is a terminal or a log out.** A decision of the spec ("No notification is sent", "does not recover by itself"); with SB-01 the menus are lost for a fault that was not theirs | `bridges/menu-bridge/src/Bridge.cpp:577-579`; `docs/specs/menu-bridge.md:148-155,391-392` | Look again when the oldest counted crash leaves the hour; one notice from the shell with "Try Again" | C |
| SB-04 | P2 | **Sending a file that is on a network folder which stopped answering freezes all of Connect** (the device list, the phone's notifications, the calls) until the mount answers. Up to 500 paths are examined on the daemon's only thread; the portal does the same work on a worker with a deadline | `bridges/connect/src/Sender.cpp:30-39,50` | The portal's pattern (`DiskProbe`) | C |
| SB-05 | P3 | When the program that types for another device stops, the pointer's buttons are released and the keys are not: a modifier may stay down (what Hyprland does with a destroyed virtual keyboard was not verified) | `bridges/connect/input/main.cpp:73-77`, `Typist.cpp:114`, `VirtualInput.cpp:170` | Release the held keys at the end of input and in the destructor | C |
| SB-06 | P3 | A daemon of this section that hangs instead of crashing is never seen or restarted: both units are `Type=notify` without `WatchdogSec`. The bridge's `TimeoutStartSec=5` is the bound that the Settings backend had before a login cut it | `packaging/systemd/grassfield-menu-bridge.service:16-26`, `grassfield-connect.service:14-24` | `WatchdogSec=30` with a beat from the main loop; 20 s to start | C |
| SB-07 | P3 | A program on the session bus can end the helper that brings the pointer back from another computer; after three falls, sharing the mouse is refused until Connect restarts (the cast of SB-01, made before the sender is checked) | `bridges/connect/input/PointerReturn.cpp:53-58` | Check the signature and the sender first | C, M for the cast |
| SB-08 | P3 | One program can fill the list of status items (128) for the session: no limit per sender, unlike the registrar, the launcher and the inhibitions | `bridges/menu-bridge/src/TrayWatcher.cpp:30-42,100-109` | 16 per sender, dropped when the sender leaves | C |
| SB-09 | P3 | A stream of notifications with pictures can keep the bridge from answering anything else while it lasts (a suspicion) | `bridges/menu-bridge/src/NotifyWatch.cpp:125-141` | A number of messages per pass | C |
| SB-10 | P3 | A menu made mostly of entries the bridge skips costs time at each fetch and is never counted (a suspicion) | `bridges/menu-bridge/src/Layout.cpp:178-216` | Count every entry | C |
| SB-11 | P3 | The Open and Save backend ends with its open panels if a thread cannot be made (the Settings backend catches this), and its cache of app names has no bound | `apps/portal/src/requesthost.cpp:143-163` | Catch `std::system_error`; a cache of 256 | C |
| SB-12 | P3 | Each connection the bridge refuses leaves a socket object for the life of the process | `bridges/menu-bridge/src/Bridge.cpp:193-197` | Connect before `disconnectFromServer()` | M (50 made, 0 deleted) |
| SB-13 | P3 | While a phone's contacts are written, each question about a name reads the whole folder again on Connect's main loop (a suspicion) | `bridges/connect/src/People.cpp:169-185` | Read once the folder is quiet | C |
| SB-14 | P3 | Connect queues lines without limit for a shell that stopped reading (the bridge bounds this) | `bridges/connect/src/ShellLink.cpp:163-166` | The bridge's bound | C |

Works well: the menus' reading (signature, depth 8, 2,000 items, pictures of 4,096 a side with 64-bit sizes); registrations, badges, activities and inhibitions bounded per sender and dropped with it; every call answered; a lost bus ends the daemon and systemd restarts it; the clipboard's reads (non-blocking, a bound per type, deadlines, 16 writers, history of 100 items and 64 MiB, thumbnails in another process); the portal's requests (16 at most, ended when the caller leaves, a panel without a first frame in 3 s goes to the GTK one); Connect's calls to its engine, all asynchronous with 5 s.

## The apps (except Files) and the UI library

Read (C): Settings first (everything that writes the session's configuration), then Activity's quit, the Store's transactions, Terminal, Preview, Screenshot, Backups, Memos, Messages, `ui/Grassfield`. Run (T): pacman 6.0.2 in a scratch root with its output closed half way; `scripts/dev/gen-settings.py --check`; Activity's readers fuzz, 11 readers of 40,000 inputs each under ASan and UBSan, no finding (M).

| # | Level | Finding | Where | Proposed correction | Seen |
|---|---|---|---|---|---|
| SA-01 | P1 | **After "Allow system updates Grassfield hasn't tested…" or "Hold again", closing Settings while it works (or its 130 s bound) kills pacman in the middle of a transaction; Software Update and the Store then refuse everything (SP-04).** The root helper writes to the pipe of a window that is gone, and pacman dies of it with the database lock. The Store's and Connect's helpers ignore HUP and PIPE; this one does not. For the channel verbs, the hook that follows the root change never runs | `packaging/pacman/grassfield-channel.sh:41-49` (`gf_start`), `:455`; `packaging/bin/grassfield-channel-set:170,235,260,269`; `apps/settings/src/backend.cpp:274-281,306-309`; `apps/settings/src/systemguard.cpp:629,646`; the guard elsewhere: `packaging/store/grassfield-store-helper:65` | `trap '' HUP PIPE` in `gf_start` and the output to the journal, or a transient unit as the Store has; Settings does not end an action that may already be root's, and asks before closing while one runs (R12) | T (return -13, `db.lck` left, "transaction started" without "completed"; with the trap: exit 0 and no lock), read twice. Arch's pacman 7 was not run |
| SA-02 | P2 | **One byte that is not UTF-8 in `mouse-trackpad.lua` makes Mouse and Trackpad put every pointer setting back to its default at the next change, with no copy and no message.** A file that exists and cannot be read is taken for an empty one. It is UL-01 again: its correction covered the two keyboard pages only | `apps/settings/qml/MousePage.qml:31-41`, `TrackpadPage.qml:33-43`; `apps/settings/src/backend.cpp:1783-1797`; the guard: `KeyboardPage.qml:159` | The same guard in both pages; a rule that finds `.ok ? … : defaults()` followed by a write | C |
| SA-03 | P2 | **If Terminal ever stops answering, no new Terminal opens: each launch waits 25 s and opens nothing, and the way out is Force Quit, which ends the programs of every tab.** One process holds every window (ADR-0102). No hang was found in Terminal's code; the same pattern is in Settings, Activity, Memos, Messages and the Store | `apps/terminal/src/terminalinstance.h:76-99`; `apps/terminal/src/main.cpp:149-151` | For Terminal only: with no answer in a few seconds, a window in a process of its own (the mode exists) | C |
| SA-04 | P3 | Closing Settings while a snapshot is made leaves an invisible Settings for up to 30 s, and Settings opened again meanwhile waits | `apps/settings/src/backend.cpp:274-281,548-627` | Start the helper detached, or give the bus name back first | C |
| SA-05 | P3 | The Store's list of packages it never removes still names the old login manager (`sddm`) and not `greetd` | `packaging/store/grassfield-store-helper:448`, `grassland-helper:329`, `grassfield-store-run:196` | Add `greetd` in the three files (R12) | C |
| SA-06 | P3 | The Contrast slider of an external display goes down to 0, at once, outside the "keep this change?" trial of every other picture setting | `apps/settings/qml/System.js:906-910`; `packaging/bin/grassfield-display-ddc:66` | A floor of 10 % in both | C |
| SA-07 | P3 | A damaged font added in Settings is installed for every app after a check of four bytes (no crashing file was found) | `apps/settings/src/fontfiles.h:22-25,55` | `fc-scan` under a deadline before the copy | C |
| SA-08 | P3 | Activity lets the compositor, the shell or the user manager be force quit after one general sheet; `grassfield-portal.service` is not counted as a session's process and gets none (a decision, AM54) | `apps/activity/src/actions.cpp:433-444`; `apps/activity/src/units.cpp:124-141` | Name the consequence for the two that end the session; count the portal | C |

Works well: `grassfield.json` (read again, changed, written whole, refused and repaired from the last good copy when malformed); the three Lua files of Settings are made from fixed lists and read by the session as text under `pcall`, never run; every picture change of a display is a trial of 60 s at most that the shell undoes, and the last lit display is never turned off; a Latin layout always stays first and a shortcut needs Super or Ctrl+Alt; the last administrator, oneself and a signed-in account cannot be removed; the Store's helper runs in a unit of its own and finds a running or ended operation again; backups and restores are user units, an interrupted restore is told, replaced versions are kept; Terminal asks before it closes a running program and bounds its history; Memos saves whole files under a lock; Preview runs one process per document with a limit on a picture's size.

## Files

Read (C): `apps/files` (the transfer engine, the Trash, rename, undo, the single instance, the workers), and KIO's sources of
29 December for what Files relies on. Nothing was built or run: no Qt 6 or KIO here. None of these is listed as corrected in
`docs/testing/files-audit-2026-12-25.md`.

| # | Level | Finding | Where | Proposed correction | Seen |
|---|---|---|---|---|---|
| SF-01 | P1 | **After "Replace" then "Skip" on a copy that fails, the old file is in the Trash and nothing is in its place.** Replace moves the existing file to the Trash first. When the copy of that item then fails (a full disk, a read error) and the person answers Skip, KIO drops the item and ends without an error; the code that puts replaced items back runs only when the whole job ends with one. The report says "not copied"; the person believes the old file stayed | `apps/files/src/undobook.cpp:158-169`; `apps/files/src/kioprompts.cpp:477-488,516-517,596-602` | On "skipped", put back at once what was kept for that item; at the job's end, error or not, put back every kept item whose place is empty. A case in `tests/unit/files/tst_undo.cpp` | C, read twice |
| SF-02 | P1 | **A copy cut by a shutdown, a log out or a crash leaves a cut file under its real name, and nothing says so at the next start.** Files holds a logind lock for sleep only; SIGTERM ends it in the middle of a write; KIO's file worker is a thread of Files, so a crash of Files cuts every copy. A new file is written under its final name. Files keeps windows between runs and nothing about operations. The person may later remove the source of a copy believed whole | `apps/files/src/sleepblock.cpp:36`; `apps/files/src/main.cpp:246-252`; `apps/files/src/windowsstore.cpp:103-110` | A small record of running transfers, removed at the end; one left behind gives a report at the next start that names the unfinished item. Stop the jobs on SIGTERM. A "shutdown" delay lock while a transfer runs, and the log out sheet names it | C, read twice for the Files side; KIO on the target not verified |
| SF-03 | P1 | **Opening a folder on a mount that no longer answers freezes every Files window, and each further launch hangs too.** The address is handed over by D-Bus and examined on the GUI thread; on a network mount whose server is gone the call does not return. The launcher waits 5 s, starts a Files of its own, and that one does the same: one hung process per click. ADR-0086 promises "its existence is not checked first" | `apps/files/src/filesapp.cpp:6272-6274`; `apps/files/qml/Main.qml:611,651`; `apps/files/src/filesinstance.h:119-127` | No look at the disk there: every address is a place, and the tab decides once the probe that already runs off the thread answers. A test with a stand-in whose `stat` blocks | C, read twice |
| SF-04 | P2 | **In a folder on a network mount, Copy, a drag, a right click, Rename, Put Back and Get Info read the disk on the GUI thread.** ADR-0063 allows this for a local disk only; the folder's model follows the rule, the app's actions do not ask. A pause at each right click on a slow share; every window stopped on a dead one, with the progress window | `apps/files/src/filesapp.cpp:2765,990-993,3224,4961,3036-3040`; `apps/files/src/navlogic.cpp:157-162` | One helper `onDisk(path)` from the probe's cache; elsewhere decide from the listing, and read on a worker | C |
| SF-05 | P2 | **One file pasted into a very large folder, and each rename there, list the whole folder on the GUI thread.** The correction of the December audit (F5) looks at the size of the batch, not of the destination | `apps/files/src/filesapp.cpp:254-255,181-186,5125-5126` | Always on a worker (the form exists); for a rename, the names the tab already holds | C |
| SF-06 | P2 | **Renaming many items, New Folder with Selection, aliases, tags, and their Undo, hold every window until they end**, on a slow stick for minutes | `apps/files/src/filesapp.cpp:4050,3632,3580,5405,5558,5741-5769`; `apps/files/src/batchops.cpp:225` | Through the workers, with the guard that already dims Undo | C |
| SF-07 | P2 | **A damaged picture selected with the preview pane open can end all of Files, with its windows and its copies** (a suspicion: no such file is known). The Dimensions row reads the picture inside Files with every installed format; the rest of Files reads pictures in a confined child | `apps/files/src/imagesize.cpp:182-184`; `apps/files/src/foldermodel.cpp:2136-2156` | Read the size in the child that exists | C |
| SF-08 | P2 | **Files started while the running one is busy waits 5 s, then opens a second Files; the first later opens the same windows again.** Two processes: no shared undo, no shared queue | `apps/files/src/filesinstance.h:37,111-130`; `apps/files/src/main.cpp:240-258,275` | Answer `Show` from a second connection on its own thread, which only queues the request | C |
| SF-09 | P2 | **Synchronise applies a comparison made earlier without looking again: a file changed since is written over or deleted, and on a server there is no way back.** Find Duplicates looks again first | `apps/files/src/filesapp.cpp:3825-3828`; `apps/files/src/foldercompare.cpp:403-424` | Look at each item again before a Trash, Delete or Replace step, leave out what changed, and say how many | C |
| SF-10 | P3 | On a FAT or exFAT stick, changing only the capitals of one name is refused as "already taken" (the batch path was corrected, F19; the single rename was not) | `apps/files/src/filesapp.cpp:5125-5128` | Compare device and inode | C |
| SF-11 | P3 | Quitting Files while a picture is turned on a disk that stalls never ends: the one wait without a bound | `apps/files/src/filesapp.cpp:527` | The 3 s bound of the other workers | C |
| SF-12 | P3 | A drop from a sandboxed app can hold every window for 1.5 s | `apps/files/src/filesapp.cpp:1542` | An asynchronous call | C |
| SF-13 | P3 | The record of an unfinished copy on a volume that was pulled out never expires; a later file with a date in the old window could be removed (a suspicion) | `apps/files/src/filesapp.cpp:334-345` | Drop the record at the volume's first return | C |

Works well: batch steps are all or nothing and never write over a name; a rotation never leaves a half-written picture;
Expand and Compress work in a staging folder and sweep at the next start; the model reads tags and types on a local disk
only, after a probe off the thread; the sidebar never reads a folder on the GUI thread; "Show in Folder" is a small service
of its own; the state files are written whole; a stopped or failed Replace puts back what it took; git, phones, PDF and
media facts and conversions run in confined children with deadlines.

## The shell's surfaces

Read (C): the Dock, the menu bar, the overlay's popups, Search, the Overview, the switcher, the Feed, capture, the screen
saver, the desktop. Run under node 22 (T, M), which is not QML's engine: the pure `.js` of the Overview, Search's calculator
and ranking, the desktop's layout. Nothing ran under Quickshell.

| # | Level | Finding | Where | Proposed correction | Seen |
|---|---|---|---|---|---|
| SV-01 | P1 | **A screen recording that is forgotten, or made on a nearly full disk, runs until the disk is full; the recording is then announced as saved and nothing warned.** The helper's loop looks at the lock only: no look at the free room, no longest duration, no refusal to start. A full home folder then breaks every other write of the session | `packaging/bin/grassfield-capture:2163-2172,2180-2183` | In that loop, look at the free room at each turn; under a floor, stop as Stop does and say why; refuse to start under the floor; a recorder that ends with an error is a failed recording | C, read twice (no `statvfs`, `disk_usage` or `ENOSPC` in the file) |
| SV-02 | P2 | **One window with a size that is not a number freezes the whole shell when the Overview opens, until the probe kills it, and again at each opening.** The loop of `readingOrder` removes nothing when the first rectangle fails its own row test. No path from well-formed Hyprland data to such a size was found: the loop is certain, its trigger is not | `shell/overview/V2.js:178-192`; `shell/overview/Layout.js:194` | Always take the first rectangle out before the filter; drop records that are not finite. Cases in `tst_overviewv2` under a time bound | T (the function does not end on NaN, a negative height or an undefined size), read twice |
| SV-03 | P2 | **A long text pasted into Search stalls every surface of the shell at each key.** The field has no longest length; the calculator rewrites the text with two patterns of square cost before its own limit of 200 characters | `shell/search/SearchPanel.qml:687-715`; `shell/search/Calc.js:50-54,303-306` | A longest length on the field (512); the length check first | M (32,000 characters: 1.1 s per key in V8) |
| SV-04 | P2 | **Without the extension, or with a full-screen window, the Overview keeps one capture and two full-size layers per window, with no cap, for ten minutes after it closes** (about 45 MB per 2560 × 1440 window by arithmetic, not measured) | `shell/overview/OverviewWindow.qml:80,84,355-368,1353-1408`; `shell/shell.qml:814,899-905` | Empty the list when it closes; size the capture to the thumbnail; a cap on live views | C |
| SV-05 | P2 | **After the capture helper is killed, the desktop stays in capture mode**: icons hidden, Video unavailable, banners silent under Calm While Recording, until the next capture, lock or login. The state file is trusted without a look at its writer | `shell/services/CaptureState.qml:216-223`; `shell/services/CaptureFile.js:25-50` | Check the writer (its pid and start time are in the file) on load and on a slow timer | C |
| SV-06 | P2 | **After the screen saver ends, typed keys may reach no window until a click** (a suspicion). The saver's window is unmapped in the turn it gives up the keyboard, which the project's own rule (`KeyboardRelease.qml`) says leaves Hyprland without a focus; every other such surface follows the rule | `shell/saver/Saver.qml:139,151` | `KeyboardRelease` and `FocusReturn`, as elsewhere. A compositor test that types after a saver | C |
| SV-07 | P3 | A dialog that opens while a file is dragged out of a Dock stack is invisible, its countdown runs, and the drop closes it | `shell/services/Popups.qml:127-147,195-222` | `open()` ends the drag first | C |
| SV-08 | P3 | If the Feed's column fails to load, its window still takes the keyboard and every click under the menu bar, with nothing drawn (the overlay has this guard) | `shell/notifications/Feed.qml:83,94,101,153-166` | The overlay's guard | C |
| SV-09 | P3 | After "+" in the Overview, an end decided by the extension leaves the Overview's frame open over the windows (Escape closes it) | `shell/overview/OverviewWindow.qml:454`; `shell/overview/Overview.qml:50,130,355-369` | Clear the flag after the switch | C |
| SV-10 | P3 | The capture toolbar opens by itself, with the keyboard, whenever the Other Folder panel ends, however late; if the panel cannot start, the toolbar never returns | `shell/capture/Capture.qml:164-188` | Reopen only soon after; report a failed start | C |
| SV-11 | P3 | A client that posts notifications without pause keeps the GUI thread busy while it lasts: no rate per sender at intake (storage is bounded) | `shell/notifications/Notifications.qml:1586-1610,1409-1415` | A token bucket per sender | C |
| SV-12 | P3 | A status item with a very large menu is built whole, four levels deep, when its menu opens: depth is capped, breadth is not | `shell/menubar/TrayMenuNode.qml:14-71` | A cap per level; build a submenu when first shown | C |
| SV-13 | P3 | Two shared flags wait for a pointer release with no bound: a lost release would leave stale Dock tiles and a drawn, dead menu until the next press (a suspicion) | `shell/dock/Dock.qml:288-303`; `shell/services/Popups.qml:123-136` | A bound of a few seconds | C |

Every surface that takes the keyboard was checked for a way out: each has Escape and a press outside, and the lock closes
all of them; the gaps are SV-02, SV-06, SV-07, SV-08 and SV-09. Works well besides: an overlay with no loaded popup never
holds the keyboard; the Restart and Shut Down countdown counts only while its dialog is the open one; every text of these
surfaces is plain text; notification bodies, pictures and stores are bounded; a desktop of 20,000 files builds only the
visible tiles; the calculator has no `eval` and a bounded depth.

## The machine's resources

What the session does when the machine itself runs short. Found by search across the tree (C); the fourth row (SX-04) is in
the lock's table.

| # | Level | Finding | Where | Proposed correction | Seen |
|---|---|---|---|---|---|
| SX-01 | P2 | **Nothing warns of a disk that fills.** The only place that reads the free room for the person is Search's "why is it slow" line (under 5 % and 10 GiB). A full disk is learned by what breaks: settings that are not saved (SU-07), a probe that kills healthy processes (SL-06, SU-04), a counter that no longer counts (SS-06), an update that cannot start | `shell/search/Why.js`; no other reader in `shell/` or `packaging/bin` | One notice under a floor of the home folder and of the runtime folder, from an existing watcher, with what to do. An owner decision under Q-163 (a correction or a feature) | C |
| SX-02 | P2 | **Nothing protects the session's own processes when memory runs out, and nothing warns before.** No unit sets `OOMScoreAdjust` or a managed policy; the compositor's unit has `OOMPolicy=continue` only; the notices ("was closed to free up memory") come after. What Omarchy sets (oomd, zram) was not verified, and low memory was never run (ST-15) | `packaging/systemd/` (no `OOMScoreAdjust`, no `ManagedOOM`); `wayland-wm@.service.d/10-grassfield.conf` | Run ST-15 first; from what it shows, a lower score for the compositor and the security process | C |
| SX-03 | P2 | **At an empty battery the session only warns ("the computer will shut down soon"); what the machine then does to open work is not known here.** The watcher notifies at 20, 10 and 5 %; nothing of Grassfield acts, and UPower's action on Omarchy (power off or hibernate) was not verified | `packaging/bin/grassfield-battery-watch` | Read UPower's setting on Omarchy and write it in `docs/compat.md`; if it is "power off", say so in the last warning | C |

## What proves stability today

The code is one half of the answer. The other half: what was ever seen to work. Read: ADR-0041 against the files, `docs/testing/gates.md`, the notes of rc10 to rc19, `tests/inventory.json`, the CI scripts, the register of regressions.
Run in the container (T): `shell_failures.sh` (59), `shell_watchdog.sh` (29), `unit_restart_limits.sh` (33), `crash_watch.sh` (93), `sleep_lock_units.sh` (111), `security_unit.sh` (283), `session_services.sh` (85), `shell_unit.sh` (36), `helpers_fuzz.sh` (16), `gates.sh`, `heavy_load.sh`: all pass. The plugin's 777 unit tests pass under ASan and UBSan, and its 17 parser fuzzers pass at 300,000 rounds on each of four seeds (20.4 million inputs, 150 times the usual budget).

### ADR-0041, step by step

| Step | Built | Tested | Seen in a nested or real session | Left |
|---|---|---|---|---|
| 1a, the crash-loop counter | yes | on stand-ins, in CI | under a real systemd: never | three kills by the owner, locked and unlocked |
| S1 to S3, the separate security process | yes | CI, and nested tests that CI cannot run | nested, 9 November and 13 December, with failing checks left "in the test only"; on hardware: no record | L1 to L5 on the laptop |
| S4, safe mode | yes | CI and one nested test | nested 11 November (27 pass); real: never | Try Again and Log Out under a real systemd |
| 2a, the update hold | yes | CI (stand-ins); the container test by hand | real: no record | see SP-01 to SP-03, SP-07 |
| 2b, the toolkit moved under the session | yes | CI | the units under systemd: never | a nested pass |
| 2c, the rc-channel gate | yes | its self-test only | never run to its end | run it; put it on a schedule |
| **3, chaos: every process killed, every return verified** | **no**: `tests/integration/chaos.sh` does not exist | | never | the whole step; R1 was never measured |
| **4, endurance: slope, descriptors, timers; the guards proven** | **no**: `tests/shell/endurance.sh` does not exist | | never | the 8 h run; the guards are the fault of URR-076 |
| 4, the plugin's log budget | yes | a unit test | | Hyprland's own log bound was never recorded |
| 5, fuzzing | in part | the helpers, Activity and the prompter in CI; the plugin's only in `release-check` | passes here today | not fuzzed: the shell's reader of the plugin's events, DBusMenu layouts, `qs ipc` arguments, the `.desktop` readers (SU-01), the files of ADR-0020, the Store's catalogue and pacman readers |
| 6a, the liveness probe | yes | 29 cases on stand-ins | nested and under systemd: never | see SL-02, SL-06, SU-04 |
| **6b, the extension off after a compositor crash** | **no**: `compositor.lua` has no such check | | never | the whole item |
| 7, the known incidents as regressions | mostly | CI | | the nested simulation of a package upgrade |
| **8, crash reports, "Show Report"** | **no** | | never | the whole step |
| Amendment: a compositor crash ends the session | yes | stand-ins | a real crash to the login screen: never | the owner's check |

### The gates of stability

| Gate | Last result |
|---|---|
| C1, soak | never run for 8 h. Recorded runs: 6 to 21 minutes, October, on Hyprland 0.56.2; one failure under load on 9 November |
| R1, the shell back within 3 s | never measured; `gates.md` still says the tool does not exist, and it does (`scripts/gates/r1-restart.sh`) |
| R2, R3 | not defined anywhere in the repository |
| L1 to L5, the lock | a partial nested run on 13 December with two failing checks; nothing recorded on hardware; `docs/owner-setup/real-session.md` has 58 boxes, none ticked |
| C2, the extension refused on another ABI | good in October; on Hyprland 0.57.2 one case fails "before and after" (notes of rc13 and rc14), never explained |
| C3, the toolkit to come | never recorded |
| P2, memory | passes on one display (rc14, 500 MB); several displays: never on hardware, and the bench grows at each plug |
| Q3, coverage | passes, and measures only the plugin's pure logic and the bridge's: the plugin's glue, 30 files and 18,254 lines, is "not measured" |

### Findings

| # | Level | Finding | Where | Proposed correction | Who |
|---|---|---|---|---|---|
| ST-01 | P0 | **The code that runs inside the compositor has no current proof on the Hyprland that people run.** Its 18,254 lines of glue are exercised by the nested tests only; those never run in CI and were not run for rc15 to rc19. Their last partial run (13 December, Hyprland 0.57.2) left failures "not attributed yet" (tiling `unload`, a decoration case, click focus, the toplevel drag). A fault here ends the session with every app | notes of rc15 to rc19; `scripts/dev/test.sh:9`; `docs/compat.md:20` | One evening on the laptop: `scripts/dev/nested-up.sh`, every `tests/compositor/*.sh`, then the soak for 8 h overnight, archived. An agent explains each failure. The nested layer becomes a required line of every candidate's notes | owner, then agent |
| ST-02 | P0 | **A crash or a hang of the compositor in use leaves nothing that Grassfield reads, and is never put down to the extension.** After a crash the person is at the login screen with no word; the next login loads the same extension (step 6b is not built). No tool reads Hyprland's own crash report. A hung compositor has no watchdog at all | `config/hypr/grassfield/compositor.lua`; `packaging/bin/grassfield-report:586-640` | Build 6b; add Hyprland's crash report and "frames of the extension: yes or no" to the diagnostic report. One `kill -SEGV` of a nested Hyprland, then of the real one, and what the login screen shows | agent, then owner |
| ST-03 | P0 | **Sleep, wake and external displays were never tested on hardware, and the one correction there was proven by a stand-in.** Every such test uses a false logind, a false Hyprland or headless outputs. The first correction of URR-021 "passed only through its fake" | `tests/security/sleep_resume.sh:1-8`; `docs/testing/user-reported-regressions.md:312-327` | The sheet of proofs: ten sleeps with an external display, the display lines. Two tools that judge those sessions from the journal (`r2-resume.sh`, `r3-displays.sh`) | owner; agent for the tools |
| ST-04 | P0 | **One graphics family.** Everything measured comes from one Intel laptop at 60 Hz and from virtual machines without a graphics card. Nothing ran on AMD or NVIDIA, and nothing in the shell, the apps or the extension handles a lost graphics context. No document says what hardware is supported | `docs/release-quality/06-HARDWARE-COMPATIBILITY.md:62-84` | One AMD and one NVIDIA installation with a day of use, `heavy-load.py` and an hour of soak; or publish the list of what was tried (plan § 6.1) | owner |
| ST-05 | P1 | **The chaos test (step 3) was never written; R1 was never measured.** The daemons that reach their start limit (the crash watcher, the battery watcher, automount, the Settings backend, the file manager's name) stop for the session with nothing said | `tests/integration/chaos.sh` (missing) | Write it with its offline self-test; run it nested twice; then one `kill -SEGV` of the real shell | agent, then owner |
| ST-06 | P1 | **The endurance test (step 4) was never written; nothing measures the shell's descriptors, timers or slope.** The only long record is 24 h of rc11. The guards were never proven, and they were the fault of URR-076 | `tests/shell/endurance.sh` (missing); `shell/services/process-health.sh:4` | The descriptor count in the health line; the script; a tool that reads a week of health lines and gives the slopes | agent, then a week of use |
| ST-07 | P1 | **A crash of the shell, of the security process, of six daemons or of any app started from the Dock leaves no stack.** By a security decision no core is kept (it would hold passwords) and Quickshell's own handler is off. "How often" can be counted on one machine; "where" cannot. Step 8 is not built | `packaging/systemd/grassfield-shell.service:40-52` and eight more units with `LimitCORE=0` | Start the apps through the user manager so that they keep theirs (the ADR's own "decision to revisit"); for the two Quickshell processes, a handler that writes the frames' addresses only, in a private file (R12) | agent |
| ST-08 | P1 | **Nobody can say how often anything crashed.** The crash watcher notifies and keeps nothing; the shell, the daemons and Hyprland give no notice. Each of the 77 entries of the register says "diagnostic report: no" | `packaging/bin/grassfield-crash-watch:9`; `docs/testing/user-reported-regressions.md` | A local weekly count (per program: crashes, restarts, limits met, sessions that did not end by request) in Settings › About and first in the report; nothing sent. The register asks for the report for any crash or freeze | agent |
| ST-09 | P1 | **Safe mode, the crash-loop counter and the liveness probe never met a real systemd.** All three are tested with a false `systemctl` | ADR-0041 lines 263-282, 550, 956, 1679 | The ADR's own list, 15 minutes on the laptop; a case of `scripts/gates/vm-drill.sh` that does it over SSH | owner; agent |
| ST-10 | P1 | **CI neither builds the extension nor runs its 777 unit tests or its fuzzers, and it tests against Hyprland 0.56.2 while machines run 0.57.2.** A skipped test is not a failure | `scripts/dev/test.sh:606-622`; `scripts/gates/ci.sh:32-34,62`; `tests/ci/inventory.py:140` | A CI part that builds and runs `tests` and `tests-asan` (GoogleTest is enough), fails on a skip, and builds the extension against both versions | agent |
| ST-11 | P1 | **The toolkit that moves under Grassfield is watched by hand, if at all.** `just gate-rc` has no recorded run; CI has no schedule; `just check-upstream` failed for weeks after Omarchy 4.6 (GF-RQ-405) | `.github/workflows/ci.yml:20-22` | A weekly workflow that runs the gate's lint and extension steps on the rc channel and opens an issue on a failure | agent |
| ST-12 | P1 | **74 corrections, nine of them of serious defects, were never verified on a published version, and URR-077 ("it crashes a lot" during a call) is open without knowing what fails.** | `docs/testing/user-reported-regressions.md:30-32,1007-1026` | Part C of the sheet of proofs (45 minutes). For URR-077: `scripts/gates/heavy-load.py` during a call, and what is seen written down | owner |
| ST-13 | P2 | Fuzzing covers the extension's requests and the helper scripts; most of the readers promised by step 5 are not fuzzed (the list is in the table above). SU-01 and SB-01 are two of them | `docs/testing/README.md:331-334` | A DBusMenu and status-item harness on the bridge first, then the shell's event reader | agent |
| ST-14 | P2 | The lock's gates have no record on hardware, and two failing checks are left open | notes of rc14, lines 39-42; `tests/security/reload_locked.sh:715-724` | Correct the test's wait; the lock lines of the sheet of proofs | agent; owner |
| ST-15 | P2 | Low memory was never run | `docs/release-quality/06-HARDWARE-COMPATIBILITY.md:68` | `vm-drill.sh` at 4 GiB with a browser and a program that eats memory: who is closed, the notice, the session and the lock still there | agent |
| ST-16 | P2 | A full disk under the session was never tested (SL-06, SU-04 and SX-01 are what reading found) | `shell/lib/StateFile.qml` | A headless test with a small tmpfs as state, cache and runtime folders | agent |
| ST-17 | P2 | The proofs of the update path run by hand and had decayed ("five repairs of the tests themselves were needed first", notes of rc15) | notes of rc15 | Put them in a scheduled CI job; an update killed at "installing", then a restart, in the VM drill | agent |
| ST-18 | P2 | The real crashes and kills are not in the register, and the audits ADR-0041 rests on are outside the repository (`docs/audits/` is ignored by git). Missing: the crash loop of 29 October recovered by a snapshot, the compositor loop that filled a disk, a runaway of 9.5 GB, the session ended three times by a test on 11 November, the shell killed twice on 21 November, the update hang of rc11 | `.gitignore` | A section "stability incidents" in the register, each with its state and its regression test | agent |
| ST-19 | P2 | Coverage is measured where a crash matters least: `NotifyWatch.cpp` 0 %, `TrayPictures.cpp` 22 % (SB-01 is there), the extension's glue not at all | `docs/testing/runs/20261228T221459Z-q3-coverage.log:61,79-98` | Unit tests for these files; the glue's coverage from a nested run | agent |
| ST-20 | P3 | The gates' document is out of date: R1's tool exists, R2 and R3 have no definition, C1 allows 10 MB/h where step 4 proposed 1 | `docs/testing/gates.md:35` | Bring it up to date | agent |

### The register's nine serious defects, and URR-077

All nine are "fixed in source"; none is verified by its reporter on a published version. URR-001 (the prompter failed at every start): seen registered once in a journal. URR-010 (other disks in Files), URR-020 (uninstalling an app), URR-048 (copy and paste in Notes), URR-069 (Search opened the row under an unmoved pointer): tests only. URR-021 (external displays black after sleep): corrected twice, and still "not fixed" for a display listed on whose commit failed. URR-027 (the title bar under the menu bar on another display): a nested test; not fixed during Hyprland's own drags. URR-045 (the share preview of a call): corrected in a virtual machine without a graphics card and without the call. URR-076 (every click waited on battery): verified in part on rc18 on battery; mains and the owner's word are left, and the processor that stays at 800 MHz is unexplained. **URR-077 is open with no correction**: seven days of the journal show no memory kill and no crash of the compositor or the browser, and one program stuck two minutes in the kernel on btrfs; the first lead is a slow disk without TRIM, not proven.

## Not described here

Three findings touch what the lock and the update channel protect: SL-07 and SL-08 (P2, when the session locks before sleep
and at all) and SP-17 (P3, what an update may install after Grassfield's updates are turned off). They are counted in the
tables above and their scenarios are not written in this file; the owner has them. Their corrections are under the security
review (R12).

## The checks run for this audit

| Check | Result |
|---|---|
| The extension's 777 unit tests (152 suites) under ASan, UBSan and LSan, g++ 13.3 | all pass, no sanitizer report |
| The extension's 17 parser fuzzers, 300,000 rounds, seeds 11, 22, 33, 44 | pass; 20.4 million inputs; slowest call 33 ms |
| The prompter's protocol fuzz (`tests/fuzz/prompter_protocol.sh`, 240 s, ASan and UBSan) | pass; 5,241,686 inputs |
| Activity's readers fuzz (11 readers of 40,000 inputs, ASan and UBSan) | 0 failure |
| The shell's pure `.js` files under node 22: 107 parsing functions on 53 hostile inputs | none throws or stalls on what a caller passes; `parseXbel` is the exception (SU-02) |
| `session.lua` and `compositor.lua` under Lua 5.4, cut at each of 5,001 points | SS-02, SC-02, SC-03 |
| The real `hidden-entries.sh` and `entry-names.sh` on a folder with a FIFO | never end (SU-01) |
| pacman 6.0.2 in a scratch root, its output closed half way | dies with the lock (SA-01) |
| The tray's reply cast, rebuilt with Qt 6.4.2 | SIGSEGV on two kinds of reply (SB-01) |
| Offline tests of the repository: `unit_restart_limits`, `shell_watchdog`, `shell_failures`, `crash_watch`, `heavy_load`, `sleep_lock_units`, `shell_unit`, `security_unit`, `session_services`, `session_end`, `lid`, `display_use`, `helpers_fuzz`, `gates`, `update_checked_dbs`, `update_startup_files` | all pass |
| `login_session`, `greetd_start`, `switch_user`, `diagnostic_report`, `compositor_rebuild`, `update_hold`, `update_stall` | fail here because the container runs as root, which the scripts under test refuse: no evidence either way |
| `safe_mode`, `shell_beat`, `shell_watchdog_hook`, `hypr_socket_errors` | skipped: they need Qt 6 and Quickshell |
| shellcheck (warning level) on the 107 shipped scripts | 85 lines, none serious: unused variables, array use in `grassfield-compositor-rebuild:206-218`, `mkdir -p -m` in five scripts |
| `luac5.4 -p` on the 26 shipped Lua files | no syntax error |
| `systemd-analyze verify --user` on 28 units, timers and paths | no unit error (only "executable not found", expected here) |
| cppcheck 2.13 on `compositor/src`, `bridges`, `apps` | six lines, all false alarms or trivial |
| Every `JSON.parse` of `shell`, `apps` and `ui` (159) | those that read a file or another program are in a `try` |

## Not checked

- **Anything in a session.** No finding was reproduced under Hyprland, Quickshell, systemd or Arch's pacman. Every "freezes"
  and every duration not marked M is deduced from the code.
- **Hyprland's real behaviour**: what the 1.5 s cut does to the rest of a reading and when `hyprland.start` fires after it
  (SS-02), what it shows when a required module fails (SP-06), what it does with a destroyed virtual keyboard (SB-05), with
  a layer unmapped while it holds the keyboard (SV-06).
- **Quickshell's inside**: the reconnection of Hyprland's event socket, a file write on a full disk (SU-04), whether a
  stopped process is started again by its binding (SU-09), the objects of PipeWire, UPower, BlueZ and NetworkManager when
  their service restarts.
- **The extension, built and loaded**; its compatibility layer for 0.56 and 0.57; the graphics state after its draw passes;
  a display unplugged during one of its animations. `Tiling.cpp` (3,699 lines) and half of `Stages.cpp` were read by their
  listeners and deferred paths only.
- **The lock on hardware**: sleep and wake, two sleeps in a row, the lid, a fingerprint reader, a second display.
- **The publishing side** (the packages' repository: build, signing, how long old files stay), on which SP-07 depends; and
  Omarchy's own scripts (`omarchy update`, its oomd, zram, UPower and logind settings).
- **KIO as installed**, and a dead network mount for real (SF-03 to SF-06).
- **Read in part or not at all**: `grassfield-capture` beyond its recording loop (2,392 lines), `grassfield-update-helper`
  beyond the paths cited, about half of `filesapp.cpp`, Files' own EXIF and HEIF readers (not fuzzed), most QML delegates of
  the apps, the Store's catalogue readers, most components of the UI library, the greeter's QML, the Lua modules for input,
  keys and window rules. The reports of each reader list their own.
- **Memory over days, file descriptors, inotify limits**: no measure exists (ST-06).

## Proposed order of work

Every item below is a correction, a test or a measure, which Q-163 allows before the 1.0. Four of them add something the
person sees (the last-resort key of SS-01, the notice of SX-01, the count of ST-08, the stacks of ST-07): whether each is a
correction or a feature is the owner's decision. `docs/release/1.0-plan.md` does not yet name this audit; it was not
changed here.

1. **A way out, always** (requirement 4). SS-01, SC-01 with step 6b, SP-05 with SS-09, SL-02, SL-03, SL-01, SS-04. After
   these, no failure found here leaves a screen with nothing to do.
2. **Updates that cannot stop themselves** (requirement 5). SP-01, SP-02, SP-03, SP-04, SA-01, SP-07, then SP-06.
3. **The waits without a bound that a file or a program outside Grassfield can set off** (requirement 3). SU-01 and SU-02
   (both small, both reproduced), SB-01 (four lines), SS-02, SF-03, SV-02.
4. **What is lost without a word** (requirement 6). SF-01, SF-02, SV-01, SX-01.
5. **The proof** (requirement 7), in parallel with the four above, because it needs the owner's laptop and not an agent:
   one evening of nested tests and one night of soak (ST-01), the fifteen minutes of ST-09, the sheet for sleep and displays
   (ST-03); and for agents: the chaos test (ST-05), the endurance test (ST-06), CI that builds the extension and runs its
   tests (ST-10), the weekly count (ST-08).
6. **The P2 by area**, the lock's first (SL-04 to SL-06, SL-09, SX-04, and the two not described), then the rest.

Until item 5 is done, the honest state of the first requirement is: *not known*. The code that could be run here is sound;
the code that ends the session when it fails could not be run here and has not been run on the current Hyprland by anyone
since the partial run of 13 December.
