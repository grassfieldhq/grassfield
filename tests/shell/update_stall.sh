#!/usr/bin/env bash
# Update Now never waits without end (docs/specs/updates.md U41).
#   1. The helper's pacman watchdog (pacman_watch and the functions it calls, cut out of the helper) on a stub pacman, with
#      its bounds shortened: a pacman that stops making progress before its hooks is interrupted (SIGINT, then SIGTERM) and
#      its db.lck removed; a slow download that keeps writing is never cut; a transaction (or its hooks) is never signalled,
#      a quiet one is marked `transaction` in <op>.stalled and unmarked when pacman prints again; pacman's "unable to lock
#      database" is seen; a scriptlet's daemon that keeps the output open does not hold the run.
#   2. The runner (a copy whose fixed paths point at a scratch folder, its bound shortened) on a stub pkexec: no answer
#      within the bound is `noauth` and pkexec is stopped; "No authentication agent found" is `noagent`; a refusal `denied`;
#      a dismissed dialog `cancelled`; an answered request is never stopped, whatever the wait, and the state says
#      `installing`; the helper's `stalled download` is `stalled` with its step.
# Nothing here runs pacman or pkexec, or needs root.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
helper=$root/packaging/pacman/grassfield-update-helper
runner=$root/packaging/bin/grassfield-update-run
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/update-stall.XXXXXX")
cleanup() {
  pkill -KILL -f "$tmp/" 2>/dev/null
  rm -rf "$tmp"
}
trap cleanup EXIT
fails=0
pass() { echo "  ok   $1"; }
fail() { echo "  FAIL $1"; fails=$((fails + 1)); }
expect() { [[ $2 == "$3" ]] && pass "$1" || fail "$1: got '$2', want '$3'"; }

echo "== 1. the helper's pacman watchdog"
for fn in say progress pacman_line pacman_ended lock_unheld may_signal pacman_drain pacman_watch; do
  awk -v name="$fn" '$0 ~ "^" name "\\(\\) \\{" { on = 1 } on { print } on && /^}/ { exit }' "$helper" >>"$tmp/fn.sh"
  grep -q "^$fn() {" "$tmp/fn.sh" || { fail "$fn is missing from the helper"; echo "FAIL: update stall"; exit 1; }
done
pass "pacman_watch and the functions it calls exist in the helper"
mkdir -p "$tmp/bin" "$tmp/status" "$tmp/cache" "$tmp/tmpdb/sync" "$tmp/db"
# The stub pacman: its mode from a file (the watchdog starts it with a clean environment of its own); what it saw, in files.
cat >"$tmp/bin/pacman" <<EOF
#!/bin/bash
t=$tmp
[[ \${1-} == -Qqem ]] && exit 0
mode=\$(cat "\$t/mode")
# latehooks: the interruption came too late, pacman is already in its pre-transaction hooks (it goes on, or ends at once).
trap 'echo int >>"\$t/signals"
  case \$mode in
    deaf) ;;
    latehooks) echo ":: Running pre-transaction hooks..." ;;
    latehooks-end) echo ":: Running pre-transaction hooks..."; exit 1 ;;
    *) echo interrupted; exit 1 ;;
  esac' INT
trap 'echo term >>"\$t/signals"; exit 143' TERM
nap() { sleep "\$1" & wait \$!; }
case \$mode in
  hang | deaf)
    : >"\$t/db/db.lck"
    echo "resolving dependencies..."
    for _ in \$(seq 60); do nap 1; done ;;
  slow)
    echo " foo-1.0-1-x86_64 downloading..."
    mkdir -p "\$t/cache/download-AbCdEf"
    for _ in 1 2 3 4 5 6 7 8; do printf x >>"\$t/cache/download-AbCdEf/foo.part"; nap 1; done
    echo "done" ;;
  transaction)
    echo ":: Processing package changes..."
    nap 6
    [[ -f \$t/status/OP.stalled ]] && cat "\$t/status/OP.stalled" >"\$t/marker"
    echo "upgrading foo..."
    nap 2
    [[ -f \$t/status/OP.stalled ]] && echo still >>"\$t/marker" ;;
  hooks)
    echo ":: Running pre-transaction hooks..."
    nap 6 ;;
  latehooks | latehooks-end)
    : >"\$t/db/db.lck"
    echo "resolving dependencies..."
    for _ in \$(seq 12); do nap 1; done ;;
  checks)
    echo " foo-1.0-1-x86_64 downloading..."
    echo "checking package integrity..."
    nap 6
    echo "done" ;;
  buffered)
    # A stdio program writing through the FIFO, as pacman's printf lines are: block-buffered unless stdbuf made it
    # line-buffered.
    ( echo "checking package integrity..."; sleep 6; echo "done" ) | sed '' &
    wait \$! ;;
  locked)
    echo "error: failed to init transaction (unable to lock database)"
    exit 1 ;;
  daemon)
    echo "upgrading foo..."
    (exec -a "\$t/daemon" sleep 60) &
    exit 0 ;;
esac
exit 0
EOF
chmod +x "$tmp/bin/pacman"
watch_run() { # mode -> "rc stalled started hooks saw_locked seconds"
  printf '%s\n' "$1" >"$tmp/mode"
  rm -f "$tmp/signals" "$tmp/marker" "$tmp/db/db.lck" "$tmp/status/OP.stalled"
  rm -rf "$tmp/cache/download-AbCdEf"
  ( PATH=$tmp/bin:/usr/bin GU_DIR=$tmp/status op=OP log=$tmp/log GU_LOG_MAX=$((8 << 20)) tmpdb=$tmp/tmpdb dbpath=$tmp/db
    caches=("$tmp/cache") GU_STALL=3 GU_QUIET=3 GU_WATCH_POLL=1 GU_STOP_GRACE=2
    started=0 hooks=0 stalled=0 saw_conflict=0 saw_initcpio=0 saw_initcpio_ok=0 saw_locked=0 watched_pid=""
    . "$tmp/fn.sh"
    SECONDS=0
    pacman_watch 0 0 -Su >/dev/null
    rc=$?
    echo "$rc $stalled $started $hooks $saw_locked $SECONDS" )
}
read -r rc st sd hk lk secs < <(timeout 60 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run hang")
expect "no progress before the hooks: stopped (pacman's exit)" "$rc" 1
expect "no progress before the hooks: stalled" "$st" 1
expect "no progress before the hooks: SIGINT, pacman's own interruption" "$(tr '\n' ' ' <"$tmp/signals" 2>/dev/null)" "int "
[[ ${secs:-99} -le 10 ]] && pass "stopped within the bound and a poll ($secs s)" || fail "stopped after ${secs:-?} s"
[[ ! -e $tmp/db/db.lck ]] && pass "the db.lck the stopped pacman left, held by no process, is removed" || fail "the stopped pacman's db.lck is left"
read -r rc st sd hk lk secs < <(timeout 60 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run deaf")
expect "a pacman deaf to SIGINT: stalled" "$st" 1
expect "a pacman deaf to SIGINT: SIGTERM after the grace" "$(tr '\n' ' ' <"$tmp/signals" 2>/dev/null)" "int term "
[[ $rc != 0 ]] && pass "a pacman deaf to SIGINT: not a success ($rc)" || fail "a stopped pacman reported success"
read -r rc st sd hk lk secs < <(timeout 60 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run slow")
expect "a slow download that keeps writing, silent past the bound: not cut" "$rc $st" "0 0"
[[ ! -e $tmp/signals ]] && pass "the slow download got no signal" || fail "the slow download was signalled: $(cat "$tmp/signals")"
read -r rc st sd hk lk secs < <(timeout 60 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run transaction")
expect "a quiet transaction: never signalled, its end awaited" "$rc $st $sd" "0 0 1"
[[ ! -e $tmp/signals ]] && pass "the transaction got no signal" || fail "the transaction was signalled: $(cat "$tmp/signals")"
expect "a quiet transaction is marked for Settings, then unmarked when pacman prints again" "$(tr '\n' ' ' <"$tmp/marker" 2>/dev/null)" "transaction "
[[ ! -e $tmp/status/OP.stalled ]] && pass "no marker once pacman ended" || fail "the marker outlives pacman"
read -r rc st sd hk lk secs < <(timeout 60 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run hooks")
expect "quiet pre-transaction hooks: never signalled" "$rc $st $hk" "0 0 1"
[[ ! -e $tmp/signals ]] && pass "the hooks got no signal" || fail "the hooks were signalled: $(cat "$tmp/signals")"
# R12 review of 26944e65: the watchdog ends for good at pacman's first line after its downloads, and never signals pacman
# again once that line or its hooks came, even when its SIGINT had already gone.
read -r rc st sd hk lk secs < <(timeout 60 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run checks")
expect "a long silent integrity check after the downloads: never signalled, not stalled" "$rc $st" "0 0"
[[ ! -e $tmp/signals ]] && pass "the check got no signal" || fail "the check was signalled: $(cat "$tmp/signals")"
read -r rc st sd hk lk secs < <(timeout 60 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run buffered")
expect "a phase line of a stdio writer arrives at once (line-buffered): never signalled" "$rc $st" "0 0"
[[ ! -e $tmp/signals ]] && pass "the buffered writer got no signal" || fail "the buffered writer was signalled: $(cat "$tmp/signals")"
read -r rc st sd hk lk secs < <(timeout 60 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run latehooks")
expect "SIGINT came as pacman entered its hooks: no SIGTERM, no SIGKILL" "$(tr '\n' ' ' <"$tmp/signals" 2>/dev/null)" "int "
expect "...pacman left to finish, the run not called stalled" "$rc $st $hk" "0 0 1"
[[ -e $tmp/db/db.lck ]] && pass "...and its db.lck is left alone" || fail "the db.lck of a pacman in its hooks was removed"
read -r rc st sd hk lk secs < <(timeout 60 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run latehooks-end")
expect "SIGINT came as pacman entered its hooks and pacman ended at once: not stalled" "$st $hk" "0 1"
read -r rc st sd hk lk secs < <(timeout 60 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run locked")
expect "pacman could not take db.lck: seen" "$rc $lk" "1 1"
read -r rc st sd hk lk secs < <(timeout 60 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run daemon")
expect "a scriptlet's daemon keeps the output open: pacman's end is enough" "$rc" 0
[[ ${secs:-99} -le 10 ]] && pass "...within a poll or two ($secs s)" || fail "the daemon held the run ${secs:-?} s"
grep -q 'pacman_stopped 8 ""' "$helper" && grep -q '|| pacman_stopped 8 "the signing keyrings' "$helper" &&
  pass "the transaction's pacman runs end through pacman_stopped (stalled, busy)" || fail "a transaction pacman run does not end through pacman_stopped"
grep -q 'outcome+=("stalled download"); finish 8 "the package servers stopped answering' "$helper" &&
  grep -q 'outcome+=("stalled download"); finish 8 "the download of' "$helper" &&
  pass "the copy's sync and the downloads for reading say stalled download" || fail "a pacman before the transaction does not say stalled"

echo "== 2. the runner's bounds"
mkdir -p "$tmp/runtime" "$tmp/omarchy" && chmod 700 "$tmp/runtime"
sed -e "s|/usr/bin/pkexec|$tmp/bin/pkx|" -e "s|^STATUS=/run/grassfield-update$|STATUS=$tmp/status|" \
  -e "s|^OMARCHY=/usr/share/omarchy$|OMARCHY=$tmp/omarchy|" -e "s|\"/run/user/\$EUID\"|\"$tmp/runtime\"|" \
  -e "s|^AUTH_SECONDS=300$|AUTH_SECONDS=3|" -e "s|^export LC_ALL=C PATH=/usr/bin$|export LC_ALL=C PATH=$tmp/bin:/usr/bin|" \
  "$runner" >"$tmp/run.sh"
for want in "$tmp/bin/pkx" "STATUS=$tmp/status" "OMARCHY=$tmp/omarchy" "\"$tmp/runtime\"" "AUTH_SECONDS=3" "PATH=$tmp/bin:/usr/bin"; do
  grep -qF -- "$want" "$tmp/run.sh" || { fail "the runner's copy lacks $want (a fixed path moved)"; echo "FAIL: update stall"; exit 1; }
done
pass "the runner's copy points at the scratch folder"
cat >"$tmp/bin/pkx" <<EOF
#!/bin/bash
t=$tmp
op=\$3
case \$(cat "\$t/pkmode") in
  silent) (exec -a "\$t/pkx-wait" sleep 100) & wait \$! ;;
  noagent) echo "Error executing command as another user: No authentication agent found." >&2; exit 127 ;;
  denied) echo "Error executing command as another user: Not authorized" >&2; exit 127 ;;
  dismissed) echo "Error executing command as another user: Request dismissed" >&2; exit 126 ;;
  answered)
    : >"\$t/status/\$op.started"
    sleep 5
    cp "\$t/runtime/grassfield/software-update-run.json" "\$t/mid.json"
    printf '0\npackages 0\n' >"\$t/status/\$op.exit"; exit 0 ;;
  stalled) printf '8\nsynced\nstalled download\n' >"\$t/status/\$op.exit"; exit 8 ;;
  failed) printf '8\n' >"\$t/status/\$op.exit"; exit 8 ;;
esac
EOF
chmod +x "$tmp/bin/pkx"
field() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(" ".join(str(d.get(k)) for k in sys.argv[2:]))' "$@" 2>&1; }
runner_run() { # mode -> seconds
  printf '%s\n' "$1" >"$tmp/pkmode"
  rm -f "$tmp/mid.json" "$tmp/runtime/grassfield/software-update-run.json"
  SECONDS=0
  XDG_RUNTIME_DIR=$tmp/runtime timeout 60 bash -p "$tmp/run.sh" </dev/null >/dev/null 2>&1
  echo "$SECONDS"
}
state=$tmp/runtime/grassfield/software-update-run.json
secs=$(runner_run silent)
expect "no answer within the bound: noauth" "$(field "$state" phase result step)" "done noauth "
[[ $secs -le 15 ]] && pass "the run ends within the bound ($secs s)" || fail "the run took $secs s"
grep -q "no answer to the password request within 3 s" "$tmp/runtime/grassfield/software-update-run.log" && pass "the log says which step stalled" ||
  fail "the log does not say the password request had no answer"
[[ -z $(pgrep -f "$tmp/bin/pkx") ]] && pass "pkexec was stopped" || fail "pkexec still runs"
runner_run noagent >/dev/null
expect "no authentication agent: noagent" "$(field "$state" result)" noagent
grep -q "No authentication agent found" "$tmp/runtime/grassfield/software-update-run.log" && pass "pkexec's message is in the log" ||
  fail "pkexec's message is not in the log"
[[ ! -e $tmp/runtime/grassfield/software-update-run.pkexec ]] && pass "pkexec's message file is removed" || fail "pkexec's message file is left"
runner_run denied >/dev/null
expect "not authorized: denied" "$(field "$state" result)" denied
runner_run dismissed >/dev/null
expect "dismissed: cancelled" "$(field "$state" result)" cancelled
secs=$(runner_run answered)
expect "an answered request waits past the bound for the helper: its outcome" "$(field "$state" phase result)" "done up-to-date"
expect "...and says installing meanwhile" "$(field "$tmp/mid.json" phase)" installing
python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["phaseAt"] >= d["startedAt"] else 1)' "$tmp/mid.json" 2>/dev/null &&
  pass "...with the time that phase began" || fail "phaseAt is missing or before the start"
runner_run stalled >/dev/null
expect "the helper's stalled download: stalled, its step, synced" "$(field "$state" result step synced)" "stalled download True"
runner_run failed >/dev/null
expect "the helper's plain 8: failed" "$(field "$state" result step)" "failed "

echo
if ((fails)); then echo "FAIL: update stall ($fails)"; exit 1; fi
echo "PASS: update stall"
