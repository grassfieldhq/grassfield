#!/usr/bin/env bash
# ADR-0041 step 6a (owner decision SQ-5 A) as amended on 2026-12-01 (stability audit of 2026-11-30, 4.4 and G2):
# packaging/bin/grassfield-shell-watchdog, the one long-lived liveness probe of the shell and of the security process, against
# fakes: the beat files are written by the test, `systemctl` reports the units' states from files and logs every call,
# `busctl` logs the notices, a session-gone stand-in answers what the case wants. The probe runs from a scratch copy with a
# PATH that holds the fakes only, a look every 0.05 s (GRASSFIELD_WATCHDOG_PERIOD) and a bounded number of looks
# (GRASSFIELD_WATCHDOG_LOOKS): no session, no systemd, nothing real is asked or killed.
#   - steady state (looks of 0.2 s there, so that a beater the loaded test machine stalls a moment is not a stopped beat): two
#     processes that beat cost nothing: no command at all is started (any command but the fakes would be
#     "not found" on that PATH), not even `sleep`;
#   - a beat that stops: the main process is killed with SIGKILL at the 8th look without a beat (STALE_MAX), not before; on a
#     loaded machine at the 12th; only an active/running unit whose MainPID wrote the beat; a new process before its first
#     beat, a stopped unit, a session that ends: nothing killed;
#   - the security process: killed the same way, with a notice; at its start limit (failed) a notice, then its failed state
#     reset and a start after 3 looks, the next after 6 (the delay doubles); a beat again withdraws the notice;
#   - the shell's unit is never started, reset or stopped; nothing ever unlocks.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/shell-watchdog.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
mkdir -p "$tmp/bin" "$tmp/lib" "$tmp/run"
cp "$root/packaging/bin/grassfield-shell-watchdog" "$tmp/lib/grassfield-shell-watchdog"
cat >"$tmp/lib/session-gone" <<'SH'
#!/bin/sh
echo "session-gone" >>"$FAKE_LOG"
[ "${FAKE_GONE:-0}" = 1 ] && exit 0
exit 1
SH
# The units' states: $FAKE_DIR/<unit> holds "ActiveState SubState MainPID".
cat >"$tmp/bin/systemctl" <<'SH'
#!/bin/sh
echo "systemctl $*" >>"$FAKE_LOG"
case "$*" in
  "--user show -p ActiveState -p SubState -p MainPID "*)
    for unit; do :; done
    read -r a s p <"$FAKE_DIR/$unit"
    printf 'ActiveState=%s\nSubState=%s\nMainPID=%s\n' "$a" "$s" "$p"
    ;;
  # The killed process's unit restarts at once under another MainPID (Restart=always).
  "--user kill --kill-whom=main --signal=SIGKILL grassfield-shell.service") echo "active running 5678" >"$FAKE_DIR/grassfield-shell.service" ;;
  "--user kill --kill-whom=main --signal=SIGKILL grassfield-security.service") echo "active running 6789" >"$FAKE_DIR/grassfield-security.service" ;;
esac
exit 0
SH
cat >"$tmp/bin/busctl" <<'SH'
#!/bin/sh
echo "busctl $*" >>"$FAKE_LOG"
case "$*" in *" Notify "*) echo "u 42" ;; esac
exit 0
SH
chmod +x "$tmp/lib/grassfield-shell-watchdog" "$tmp/lib/session-gone" "$tmp/bin/systemctl" "$tmp/bin/busctl"
bash_bin=$(command -v bash)
ui_beat=$tmp/run/grassfield-shell-beat
sec_beat=$tmp/run/grassfield-lock-state-test-sig
unit() { mkdir -p "$tmp/units"; echo "$2 $3 $4" >"$tmp/units/$1"; }
pressure() { # <cpu some avg10> <memory some avg10>, in /proc/pressure's format
  mkdir -p "$tmp/pressure"
  printf 'some avg10=%s avg60=0.00 avg300=0.00 total=1\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=0\n' "$1" >"$tmp/pressure/cpu"
  printf 'some avg10=%s avg60=0.00 avg300=0.00 total=1\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=0\n' "$2" >"$tmp/pressure/memory"
}
sec_state() { printf '{"v":1,"state":"%s","seq":%s,"writer":%s,"displaysOff":false,"motion":{},"authorizing":false,"securityKeyboard":false}\n' "$1" "$2" "$3"; }
fresh() {
  rm -rf "$tmp/run" "$tmp/log" "$tmp/err" "$tmp/units" "$tmp/beating"
  mkdir -p -m 700 "$tmp/run"; : >"$tmp/log"
  unit grassfield-shell.service active running 1234
  unit grassfield-security.service active running 2222
  echo "1234 1" >"$ui_beat"
  sec_state unlocked 1 2222 >"$sec_beat"
  pressure 0.00 0.00
}
beater_pid=""
beat_on() { # <ui|security|both> [security writer]: that process beats, its file changing every 0.02 s, until beat_off
  local who=$1 writer=${2:-2222}
  : >"$tmp/beating"
  (n=1; while [ -e "$tmp/beating" ]; do n=$((n + 1))
    if [ "$who" != security ]; then echo "1234 $n" >"$ui_beat.new" && mv -f "$ui_beat.new" "$ui_beat"; fi
    if [ "$who" != ui ]; then sec_state unlocked "$n" "$writer" >"$sec_beat.new" && mv -f "$sec_beat.new" "$sec_beat"; fi
    sleep 0.02; done) &
  beater_pid=$!
}
beat_off() { rm -f "$tmp/beating"; [ -z "$beater_pid" ] || wait "$beater_pid" 2>/dev/null || true; beater_pid=""; }
run() { # <looks> [VAR=value...]: the probe for that many looks; its exit code in $rc
  local looks=$1
  shift
  rc=0
  env -i PATH="$tmp/bin" XDG_RUNTIME_DIR="$tmp/run" HYPRLAND_INSTANCE_SIGNATURE=test-sig FAKE_LOG="$tmp/log" FAKE_DIR="$tmp/units" \
    GRASSFIELD_WATCHDOG_PERIOD=0.05 GRASSFIELD_WATCHDOG_LOOKS="$looks" GRASSFIELD_SHELL_WATCHDOG_PRESSURE="$tmp/pressure" "$@" \
    "$bash_bin" "$tmp/lib/grassfield-shell-watchdog" 2>>"$tmp/err" || rc=$?
  return 0
}
kill_line() { echo "systemctl --user kill --kill-whom=main --signal=SIGKILL $1"; }
kills() { grep -c -x -- "$(kill_line "$1")" "$tmp/log" 2>/dev/null || true; }
calls() { grep -c "" "$tmp/log" 2>/dev/null || true; }
notices() { grep -c " Notify " "$tmp/log" 2>/dev/null || true; }

# 1. The steady state: both beat, nothing is started.
fresh; beat_on both; run 40 GRASSFIELD_WATCHDOG_PERIOD=0.2; beat_off
desc="4.4: two processes that beat cost nothing: 40 looks start no command (not even sleep: none is on its PATH), kill nothing, exit 0"
check test "$rc" = 0 -a "$(calls)" = 0 -a ! -s "$tmp/err"

# 2. The shell stops beating.
fresh; beat_on security; run 7; beat_off
desc="a shell whose beat stopped is not judged before its 8th look without a beat: nothing asked, nothing killed"
check test "$(calls)" = 0 -a "$(kills grassfield-shell.service)" = 0
fresh; beat_on security; run 9; beat_off
desc="at the 8th look without a beat (80 s in the session) the shell's main process is killed with SIGKILL through the user manager, once"
check test "$(kills grassfield-shell.service)" = 1
desc="the kill is logged with what the diagnostic report looks for (\"did not answer\", SIGKILL)"
check grep -q "^grassfield-shell-watchdog: the shell (pid 1234) did not answer: no beat for .*: SIGKILL" "$tmp/err"
desc="for the shell it asks the unit's state, asks session-gone and kills, nothing else (no start, stop, restart or reset of its unit, no notice)"
check test "$(grep -v -x -e "$(kill_line grassfield-shell.service)" -e "systemctl --user show -p ActiveState -p SubState -p MainPID grassfield-shell.service" -e session-gone "$tmp/log" | grep -c "")" = 0
fresh; beat_on security; run 17; beat_off
desc="the restarted shell's own clock: no second kill 8 looks later while the unit's MainPID is not the beat's writer (the old line stays, written by the dead process)"
check test "$(kills grassfield-shell.service)" = 1
fresh; pressure 55.37 0.00; beat_on security; run 11; beat_off
desc="on a loaded machine (cpu some avg10 55 %) the 8th look kills nothing: the bound is 12 looks (120 s)"
check test "$(kills grassfield-shell.service)" = 0
fresh; pressure 0.00 12.50; beat_on security; run 13; beat_off
desc="a hang while memory some avg10 is 12 % is still killed, at the 12th look: extended, never skipped"
check test "$(kills grassfield-shell.service)" = 1
for st in "activating start 0" "failed failed 0" "inactive dead 0" "active running 5555" "active exited 1234"; do
  fresh
  # shellcheck disable=SC2086
  unit grassfield-shell.service $st; beat_on security; run 20; beat_off
  desc="a shell unit that does not run the beat's writer ($st): nothing killed, its unit never started or reset"
  check test "$(kills grassfield-shell.service)" = 0 -a "$(grep -c -E "systemctl --user (start|restart|reset-failed|stop)" "$tmp/log" || true)" = 0
done
fresh; rm -f "$ui_beat"; beat_on security; run 20; beat_off
desc="a shell that never wrote a beat (a version before the beat, a process before its first): never judged"
check test "$(kills grassfield-shell.service)" = 0
fresh; beat_on security; run 9 FAKE_GONE=1; beat_off
desc="once the compositor is gone (the session ends): nothing killed, the probe ends"
check test "$rc" = 0 -a "$(kills grassfield-shell.service)" = 0 -a "$(grep -c session-gone "$tmp/log")" -ge 1
fresh; ln -sf "$tmp/elsewhere" "$ui_beat"; echo "1234 9" >"$tmp/elsewhere"; beat_on security; run 20; beat_off
desc="a link at the beat's path is never read: no writer, never judged"
check test "$(kills grassfield-shell.service)" = 0
fresh; beat_on both; run 20 XDG_RUNTIME_DIR=; beat_off
desc="without XDG_RUNTIME_DIR nothing is watched: exit 0 at once, nothing asked"
check test "$rc" = 0 -a "$(calls)" = 0

# 3. The security process (audit G2): a hang, then its start limit.
fresh; sec_state locked 7 2222 >"$sec_beat"; beat_on ui; run 10; beat_off
desc="G2: a security process whose beat stopped (the lock state's seq) is killed with SIGKILL at its 8th look, once; the shell that beats is not"
check test "$(kills grassfield-security.service)" = 1 -a "$(kills grassfield-shell.service)" = 0
desc="G2: the user is told (one notice, in English by default)"
check bash -c '[[ $(grep -c " Notify " "$1") == 1 ]] && grep -q " Notify susssasa{sv}i Grassfield 0  The lock screen and password prompts were restarted They had stopped responding" "$1"' _ "$tmp/log"
fresh; sec_state locked 7 2222 >"$sec_beat"; beat_on ui; run 10 GRASSFIELD_LANG=fr; beat_off
desc="G2: the notice in French under GRASSFIELD_LANG=fr"
check grep -q " Notify .* L’écran de verrouillage et les demandes de mot de passe ont redémarré Ils ne répondaient plus" "$tmp/log"
fresh; unit grassfield-security.service failed failed 0; beat_on ui; run 4; beat_off
desc="G2: a security unit at its start limit (failed) is found at the 3rd look without a beat, the user told, nothing started yet"
check bash -c '[[ $(grep -c " Notify " "$1") == 1 ]] && grep -q "The lock screen and password prompts are not running They stopped several times in a row. Grassfield starts them again in 0 s" "$1" && ! grep -q "reset-failed\|--user start" "$1"' _ "$tmp/log"
fresh; unit grassfield-security.service failed failed 0; beat_on ui; run 7; beat_off
desc="G2: 3 looks later its failed state and start limit are reset and it is started again, without waiting for the start"
check bash -c 'grep -qx "systemctl --user reset-failed grassfield-security.service" "$1" && grep -qx "systemctl --user start --no-block grassfield-security.service" "$1" && [[ $(grep -c "reset-failed" "$1") == 1 ]]' _ "$tmp/log"
fresh; unit grassfield-security.service failed failed 0; beat_on ui; run 32; beat_off
desc="G2: still failed: each next start comes after a delay twice as long (the first look reads the beat, the 4th finds it failed: starts at looks 7, 16 and 31, 3, 6 and 12 looks after each notice)"
check bash -c '[[ $(grep -c "^systemctl --user start --no-block grassfield-security.service$" "$1") == 3 && $(grep -c " Notify " "$1") == 3 ]]' _ "$tmp/log"
desc="G2: the shell's unit is never started or reset (its stop is the loop detector's: safe mode)"
check test "$(grep -c -E "systemctl --user (start|reset-failed|restart).*grassfield-shell" "$tmp/log" || true)" = 0
fresh; unit grassfield-security.service active running 3333; beat_on both 3333; run 12 GRASSFIELD_WATCHDOG_PERIOD=0.2; beat_off
desc="G2: a security process that beats (the restarted one, another pid) is never asked about nor killed, and nothing is withdrawn"
check test "$(calls)" = 0
# Failed, then started again by the probe (the fake unit comes back at look 6): its beats withdraw the notice.
fresh; unit grassfield-security.service failed failed 0; beat_on ui
(for _ in $(seq 1 200); do grep -q "^systemctl --user start --no-block grassfield-security.service$" "$tmp/log" && break; sleep 0.02; done
  unit grassfield-security.service active running 3333; n=10
  for _ in $(seq 1 40); do n=$((n + 1)); sec_state unlocked "$n" 3333 >"$sec_beat.new" && mv -f "$sec_beat.new" "$sec_beat"; sleep 0.02; done) &
bp=$!
run 20; beat_off; wait "$bp" 2>/dev/null || true
desc="G2: the notice posted for a failed unit is withdrawn once the security process beats again"
check bash -c 'grep -q " Notify " "$1" && grep -qx "busctl --user --auto-start=no --timeout=5 call org.freedesktop.Notifications /org/freedesktop/Notifications org.freedesktop.Notifications CloseNotification u 42" "$1"' _ "$tmp/log"

# 4. The helper itself.
h=$root/packaging/bin/grassfield-shell-watchdog
desc="the helper clears Quickshell's option variables, kills at 8 looks (12 loaded) of 10 s, and never stops, restarts or unlocks; it starts and resets the security unit only"
check bash -c 'grep -qx "unset QS_CONFIG_PATH QS_CONFIG_NAME QS_MANIFEST" "$1" && grep -qx "STALE_MAX=8" "$1" && grep -qx "STALE_MAX_LOADED=12" "$1" &&
  grep -qx "period=\${GRASSFIELD_WATCHDOG_PERIOD:-10}" "$1" &&
  ! grep -v "^ *#" "$1" | grep -qE "systemctl[^#]*(stop|restart)|unlock|sudo|pkexec|\bqs\b" &&
  [[ $(grep -v "^ *#" "$1" | grep -cE "systemctl --user (start|reset-failed)") == 2 ]] &&
  [[ $(grep -v "^ *#" "$1" | grep -E "systemctl --user (start|reset-failed)" | grep -vc "grassfield-security.service") == 0 ]]' _ "$h"
desc="the timing: a stall shorter than 65 s is never killed, one longer than 95 s always is (beats every 2-3 s, looks every 10 s)"
check bash -c 'p=10; k=8; beat=3; ((k * p - beat >= 65 && k * p + p <= 95))'
desc="the beats it reads are the ones written: the shell's (ShellHealth, ProcessHealth.beatPath) and the lock state (LockState.fileName)"
check bash -c 'grep -q "grassfield-shell-beat" "$1" && grep -q "\"/grassfield-shell-beat\"" "$2" && grep -q "return \"grassfield-lock-state-\" + id;" "$3" && grep -q "security_beat=\$XDG_RUNTIME_DIR/grassfield-lock-state-" "$1"' _ "$h" "$root/shell/services/ProcessHealth.js" "$root/shell/lib/LockState.js"
exit $fail
