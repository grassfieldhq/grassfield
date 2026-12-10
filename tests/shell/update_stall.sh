#!/usr/bin/env bash
# Update Now never waits without end (docs/specs/updates.md U41).
#   1. The helper's pacman watchdog (pacman_watch, pacman_fetch, pacman_run and the functions they call, cut out of the
#      helper) on a stub pacman, with its bounds shortened. The download-only run (pacman_fetch, the transaction's own
#      arguments with --downloadonly): a pacman that stops making progress is interrupted (SIGINT, then SIGTERM) and its
#      db.lck removed; a slow download that keeps writing is never cut; pacman's "unable to lock database" is seen; a
#      scriptlet's daemon that keeps the output open does not hold the run. The transaction (pacman_run, from the cache) is
#      never signalled, whatever its silence, and its db.lck never removed; a quiet one is marked `transaction` in
#      <op>.stalled and unmarked when pacman prints again. In the helper, each transaction follows a download-only run of
#      the same plan, and no stdbuf is used (R12 re-review of c8afad5a).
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
for fn in say progress pacman_line pacman_ended lock_unheld pacman_watch pacman_run pacman_fetch; do
  awk -v name="$fn" '$0 ~ "^" name "\\(\\) \\{" { on = 1 } on { print } on && /^}/ { exit }' "$helper" >>"$tmp/fn.sh"
  grep -q "^$fn() {" "$tmp/fn.sh" || { fail "$fn is missing from the helper"; echo "FAIL: update stall"; exit 1; }
done
pass "pacman_watch, pacman_fetch, pacman_run and the functions they call exist in the helper"
mkdir -p "$tmp/bin" "$tmp/status" "$tmp/cache" "$tmp/tmpdb/sync" "$tmp/db"
# The stub pacman: its mode from a file (the watchdog starts it with a clean environment of its own); what it saw, in files.
cat >"$tmp/bin/pacman" <<EOF
#!/bin/bash
t=$tmp
printf '%s\n' "\$*" >>"\$t/args"
mode=\$(cat "\$t/mode")
trap 'echo int >>"\$t/signals"; [[ \$mode == deaf ]] || { echo interrupted; exit 1; }' INT
trap 'echo term >>"\$t/signals"; exit 143' TERM
nap() { sleep "\$1" & wait \$!; }
case \$mode in
  hang | deaf)
    : >"\$t/db/db.lck"
    echo "resolving dependencies..."
    for _ in \$(seq 60); do nap 1; done ;;
  quiet)
    # A transaction silent past every bound, then done.
    echo ":: Running pre-transaction hooks..."
    nap 7
    echo "done" ;;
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
  locked)
    echo "error: failed to init transaction (unable to lock database)"
    exit 1 ;;
  conflict)
    echo "error: failed to prepare transaction (conflicting dependencies)"
    echo ":: unresolvable package conflicts detected"
    exit 1 ;;
  daemon)
    echo "upgrading foo..."
    (exec -a "\$t/daemon" sleep 60) &
    exit 0 ;;
esac
exit 0
EOF
chmod +x "$tmp/bin/pacman"
watch_run() { # function stub-mode -> "rc stalled started saw_locked seconds"
  printf '%s\n' "$2" >"$tmp/mode"
  rm -f "$tmp/signals" "$tmp/marker" "$tmp/db/db.lck" "$tmp/status/OP.stalled" "$tmp/args"
  rm -rf "$tmp/cache/download-AbCdEf"
  ( PATH=$tmp/bin:/usr/bin GU_DIR=$tmp/status op=OP log=$tmp/log GU_LOG_MAX=$((8 << 20)) tmpdb=$tmp/tmpdb dbpath=$tmp/db
    caches=("$tmp/cache") GU_STALL=3 GU_QUIET=3 GU_WATCH_POLL=1 GU_STOP_GRACE=2
    started=0 stalled=0 saw_conflict=0 saw_initcpio=0 saw_initcpio_ok=0 saw_locked=0 watched_pid=""
    . "$tmp/fn.sh"
    SECONDS=0
    "$1" 0 0 -Su --noconfirm --noprogressbar >/dev/null
    rc=$?
    echo "$rc $stalled $started $saw_locked $SECONDS" )
}
run() { timeout 90 bash -c "$(declare -f watch_run); tmp='$tmp'; watch_run $1 $2"; }

echo "-- the download-only run (pacman_fetch): the watchdog may stop it"
read -r rc st sd lk secs < <(run pacman_fetch hang)
expect "no progress: stopped (pacman's exit), stalled" "$rc $st" "1 1"
expect "no progress: SIGINT, pacman's own interruption" "$(tr '\n' ' ' <"$tmp/signals" 2>/dev/null)" "int "
[[ ${secs:-99} -le 10 ]] && pass "stopped within the bound and a poll ($secs s)" || fail "stopped after ${secs:-?} s"
[[ ! -e $tmp/db/db.lck ]] && pass "the db.lck the stopped pacman left, held by no process, is removed" || fail "the stopped pacman's db.lck is left"
expect "it is the transaction's own arguments, --downloadonly right after the operation" "$(cat "$tmp/args")" "-Su --downloadonly --noconfirm --noprogressbar"
read -r rc st sd lk secs < <(run pacman_fetch deaf)
expect "a pacman deaf to SIGINT: stalled" "$st" 1
expect "a pacman deaf to SIGINT: SIGTERM after the grace" "$(tr '\n' ' ' <"$tmp/signals" 2>/dev/null)" "int term "
[[ $rc != 0 ]] && pass "a pacman deaf to SIGINT: not a success ($rc)" || fail "a stopped pacman reported success"
read -r rc st sd lk secs < <(run pacman_fetch slow)
expect "a slow download that keeps writing, silent past the bound: not cut" "$rc $st" "0 0"
[[ ! -e $tmp/signals ]] && pass "the slow download got no signal" || fail "the slow download was signalled: $(cat "$tmp/signals")"
read -r rc st sd lk secs < <(run pacman_fetch locked)
expect "pacman could not take db.lck: seen" "$rc $lk" "1 1"
read -r rc st sd lk secs < <(run pacman_fetch daemon)
expect "a scriptlet's daemon keeps the output open: pacman's end is enough" "$rc" 0
[[ ${secs:-99} -le 10 ]] && pass "...within a poll or two ($secs s)" || fail "the daemon held the run ${secs:-?} s"

# A package conflict the download-only run met ends as the transaction's would: exit 7, needs conflict (Omarchy's terminal).
awk '/^pacman_stopped\(\) \{/ { on = 1 } on { print } on && /^}/ { exit }' "$helper" >"$tmp/stopped.sh"
printf 'conflict\n' >"$tmp/mode"
got=$( ( PATH=$tmp/bin:/usr/bin GU_DIR=$tmp/status op=OP log=$tmp/log GU_LOG_MAX=$((8 << 20)) tmpdb=$tmp/tmpdb dbpath=$tmp/db
  caches=("$tmp/cache") GU_STALL=3 GU_QUIET=3 GU_WATCH_POLL=1 GU_STOP_GRACE=2
  started=0 stalled=0 saw_conflict=0 saw_initcpio=0 saw_initcpio_ok=0 saw_locked=0 watched_pid="" outcome=()
  . "$tmp/fn.sh"; . "$tmp/stopped.sh"
  finish() { echo "finish $1 ${outcome[*]}"; exit 0; }
  pacman_fetch 0 0 -Su --noconfirm >/dev/null || pacman_stopped 8 "could not download" ) )
expect "a conflict in the download-only run: exit 7, needs conflict" "$got" "finish 7 needs conflict"

echo "-- the transaction (pacman_run): never signalled"
read -r rc st sd lk secs < <(run pacman_run quiet)
expect "a transaction silent past every bound: never signalled, its end awaited" "$rc $st" "0 0"
[[ ! -e $tmp/signals ]] && pass "the quiet transaction got no signal" || fail "the transaction was signalled: $(cat "$tmp/signals")"
expect "it is the plan's own arguments, without download only" "$(cat "$tmp/args")" "-Su --noconfirm --noprogressbar"
read -r rc st sd lk secs < <(run pacman_run hang)
[[ ! -e $tmp/signals ]] && pass "a transaction that never ends gets no signal (the test's own limit ends it)" ||
  fail "the transaction was signalled: $(cat "$tmp/signals")"
[[ -e $tmp/db/db.lck ]] && pass "...and its db.lck is never removed" || fail "a transaction's db.lck was removed"
read -r rc st sd lk secs < <(run pacman_run transaction)
expect "a quiet transaction: never signalled, its end awaited" "$rc $st $sd" "0 0 1"
expect "a quiet transaction is marked for Settings, then unmarked when pacman prints again" "$(tr '\n' ' ' <"$tmp/marker" 2>/dev/null)" "transaction "
[[ ! -e $tmp/status/OP.stalled ]] && pass "no marker once pacman ended" || fail "the marker outlives pacman"

echo "-- the helper: each transaction is its own download-only run first, same plan, then the run from the cache"
# The keyring's and -Su's: the arguments of pacman_fetch and of the pacman_run after it are the same.
awk '
  /^ *pacman_fetch [01] / { f = $0; sub(/^ *pacman_fetch [01] ("\$downloads"|[0-9]+) /, "", f); sub(/ *\|\|.*$/, "", f); next }
  /^ *pacman_run [01] / { r = $0; sub(/^ *pacman_run [01] ("\$downloads"|[0-9]+) /, "", r); sub(/ *\|\|.*$/, "", r)
    n++; if (f == "" || f != r) bad = 1; f = "" }
  END { exit (bad || n != 2) }' "$helper" && pass "both transactions download the same plan first (same targets, flags and databases)" ||
  fail "a transaction runs without a download-only run of the same plan before it"
grep -q 'pacman_watch fetch "$report" "$downloads" "$operation" --downloadonly "$@"' "$helper" &&
  grep -q '^  pacman_watch commit "$@"$' "$helper" && pass "pacman_fetch is the watched download only, pacman_run the unwatched commit" ||
  fail "pacman_fetch or pacman_run is not what it says"
! grep -q 'stdbuf' "$helper" && pass "no stdbuf: no preload reaches a hook or a scriptlet" || fail "stdbuf is still used"
grep -q 'outcome+=("stalled download"); finish 8 "the package servers stopped answering' "$helper" &&
  grep -q 'outcome+=("stalled download"); finish 8 "the download of' "$helper" &&
  grep -q 'stalled)) && { outcome+=("stalled download")' "$helper" &&
  pass "the copy's sync, the downloads for reading and the download-only runs say stalled download" ||
  fail "a watched download does not say stalled"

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
