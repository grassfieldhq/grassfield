#!/usr/bin/env bash
# scripts/dev/pidfile.sh: only a record whose start time still matches its process is signalled; a stale, foreign or
# older record never is, nor a compositor, its group or session, nor the caller (incident 2026-10-18: a stale record
# made nested-down.sh kill the owner's Hyprland session). Host-namespace cases skip inside the Claude Code sandbox.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
# shellcheck source=../../scripts/dev/pidfile.sh
. "$root/scripts/dev/pidfile.sh"

tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/pidfile.XXXXXX")
fails=0
pass() { echo "PASS: pidfile: $1"; }
fail() { echo "FAIL: pidfile: $1"; fails=$((fails + 1)); }
victim=""
cleanup() {
  [[ -n $victim ]] && kill "$victim" 2>/dev/null
  rm -rf "$tmp"
}
trap cleanup EXIT

# A live process that is not the record's: a plain background sleep.
sleep 60 &
victim=$!

# 1. Right PID, wrong start time (a record from another PID namespace or an earlier boot): not live, nothing signalled.
printf '%s\n' "$victim" >"$tmp/stale.pid"
printf '1\n' >"$tmp/stale.pid.start"
if dev_live_pid "$tmp/stale.pid" >/dev/null; then fail "stale record counted as live"; else pass "stale record is not live"; fi
dev_stop "$tmp/stale.pid" stale 2>/dev/null
if kill -0 "$victim" 2>/dev/null; then pass "stale record: the process was not signalled"; else fail "stale record: the process was signalled"; fi
if [[ ! -e $tmp/stale.pid && ! -e $tmp/stale.pid.start ]]; then pass "stale record removed"; else fail "stale record kept"; fi

# 2. Record without a start time (written by an older script): nothing signalled, the record stays for a manual check.
printf '%s\n' "$victim" >"$tmp/old.pid"
dev_stop "$tmp/old.pid" old 2>/dev/null
if kill -0 "$victim" 2>/dev/null; then pass "record without start time: not signalled"; else fail "record without start time: signalled"; fi
if [[ -e $tmp/old.pid ]]; then pass "record without start time kept"; else fail "record without start time removed"; fi

# 3. PID 1 and garbage are never live records.
printf '1\n' >"$tmp/init.pid"
dev_start_time 1 >"$tmp/init.pid.start" 2>/dev/null || printf '0\n' >"$tmp/init.pid.start"
printf 'x; rm -rf /\n' >"$tmp/junk.pid"
printf '0\n' >"$tmp/junk.pid.start"
if dev_live_pid "$tmp/init.pid" >/dev/null || dev_live_pid "$tmp/junk.pid" >/dev/null; then
  fail "PID 1 or a garbage record counted as live"
else
  pass "PID 1 and garbage records are not live"
fi

# 3b. A record whose start time could not be read (empty) never counts, even for a live PID.
printf '%s\n' "$victim" >"$tmp/empty.pid"
printf '\n' >"$tmp/empty.pid.start"
if dev_live_pid "$tmp/empty.pid" >/dev/null; then fail "empty start time counted as live"; else pass "empty start time is not live"; fi

# 3d. An instance that is starting: hyprctl's answer is no JSON yet. It reads as "not listed" and the caller (set -e, pipefail) goes on.
mkdir "$tmp/bin"
printf '#!/bin/sh\ncat "%s/instances"\n' "$tmp" >"$tmp/bin/hyprctl"
chmod +x "$tmp/bin/hyprctl"
instance_of() { PATH=$tmp/bin:$PATH bash -c 'set -euo pipefail; . "$1"; line=$(dev_instance_of 42); echo "[$line]"' _ "$root/scripts/dev/pidfile.sh" 2>&1; }
printf '[\n]\n]\n' >"$tmp/instances"
if [[ $(instance_of) == "[]" ]]; then pass "a half written instance list reads as not listed"; else fail "a half written instance list: $(instance_of)"; fi
printf '[{"instance":"abc_1_2","pid":42,"wl_socket":"wayland-9"}]\n' >"$tmp/instances"
if [[ $(instance_of) == "[abc_1_2 wayland-9]" ]]; then pass "the instance and its socket are read"; else fail "the instance: $(instance_of)"; fi

# 3c. Fails closed: without ps/pgrep on PATH nothing may be signalled.
if (PATH=/nonexistent dev_may_signal "$victim"); then fail "signalling allowed without ps/pgrep"; else pass "no ps/pgrep: nothing may be signalled"; fi

# 3e. A nested compositor that runs a child under its own name (seen on a development build of Hyprland): the child is in its group and
# session, and is no reason to refuse the one that may be stopped. Stand-ins of this test alone, named Hyprland: a shell that starts another
# one, which does not hear SIGTERM. dev_stop asks for the host's namespace; the records are this test's own, so it is answered here.
cp "$(command -v bash)" "$tmp/Hyprland"
# Starts a stand-in in a session of its own; $1 is what it runs. Sets "lead"; "$tmp/kid" has the child's PID.
stand_in() {
  rm -f "$tmp/kid"
  (GF_KID=$tmp/kid GF_SELF=$tmp/Hyprland setsid "$tmp/Hyprland" -c "$1" "$tmp/Hyprland" --config "$tmp/tree/config/hypr/dev.lua" \
    </dev/null >/dev/null 2>&1 & echo $! >"$tmp/lead")
  lead=$(<"$tmp/lead")
  for _ in $(seq 1 60); do [[ -s $tmp/kid && $(cat "/proc/$(<"$tmp/kid")/comm" 2>/dev/null) == Hyprland ]] && break; sleep 0.05; done
  kid=$(<"$tmp/kid")
}
running() { [[ -r /proc/$1/stat && $(awk '/^State:/ {print $2}' "/proc/$1/status" 2>/dev/null) != Z ]]; }
deaf='trap "" TERM; echo $$ >"$GF_KID"; while :; do sleep 0.2; done'
with_child='"$GF_SELF" -c '"'$deaf'"' & wait'
# Its parent ends at once: in the same group, but nothing says any more who started it.
orphan='("$GF_SELF" -c '"'$deaf'"' &) ; while :; do sleep 0.2; done'

stand_in "$with_child"
if dev_may_signal "$lead" "$lead"; then pass "a nested compositor with a child of its name may be stopped"; else fail "a nested compositor with a child of its name is refused"; fi
if dev_may_signal "$kid" "$lead"; then fail "the child may be signalled by itself"; else pass "the child is not signalled by itself"; fi
if dev_may_signal "$lead"; then fail "a compositor nobody allowed may be signalled"; else pass "a compositor nobody allowed is protected, with a child or not"; fi
first=$lead first_kid=$kid
stand_in "$with_child"
if dev_may_signal "$lead" "$first" || dev_may_signal "$kid" "$first"; then fail "another compositor may be signalled"; else pass "another compositor and its child stay protected"; fi
kill -9 -- "-$lead"
dev_record_pid "$tmp/nested.pid" "$first"
(dev_host_namespace() { :; }; dev_stop "$tmp/nested.pid" nested "$first") >/dev/null 2>&1
for _ in $(seq 1 20); do running "$first_kid" || break; sleep 0.05; done
if running "$first" || running "$first_kid"; then fail "the compositor or its child that ignores SIGTERM still runs"; kill -9 -- "-$first" 2>/dev/null; else pass "the compositor stops, and its child that ignores SIGTERM"; fi

# A compositor started from inside it, in a session of its own (a nested session in the nested one), is another one: the program that leads
# its session is refused.
stand_in 'setsid bash -c '"'"'"$GF_SELF" -c "trap \"\" TERM; echo \$\$ >\"\$GF_KID\"; while :; do sleep 0.2; done" & wait'"'"' & wait'
apart=$(ps -o sid= -p "$kid" | tr -d ' ')
if [[ -z $apart || $apart == "$lead" || $(cat "/proc/$apart/comm") == Hyprland ]]; then fail "the stand-in has no session of its own to try"
elif dev_may_signal "$apart" "$lead"; then fail "the session of a compositor started from inside may be signalled"; else pass "the session of a compositor started from inside stays protected"; fi
kill -9 -- "-$lead" "-$apart" 2>/dev/null

# 3f. nested-down.sh itself, in a tree of this test's own: a compositor it refuses keeps the records that name it, one it stops leaves none.
mkdir -p "$tmp/tree/scripts/dev" "$tmp/tree/.dev"
git -C "$tmp/tree" init -q
cp "$root/scripts/dev/nested-down.sh" "$root/scripts/dev/pidfile.sh" "$tmp/tree/scripts/dev/"
echo 'dev_host_namespace() { :; }' >>"$tmp/tree/scripts/dev/pidfile.sh"
records() { dev_record_pid "$tmp/tree/.dev/nested.pid" "$lead"; echo sig >"$tmp/tree/.dev/nested.instance"; echo wayland-9 >"$tmp/tree/.dev/nested.wayland"; }
stand_in "$orphan"
records
if bash "$tmp/tree/scripts/dev/nested-down.sh" >/dev/null 2>&1 || ! running "$lead"; then fail "a group with a compositor of unknown origin was signalled"; else pass "a group with a compositor of unknown origin is refused"; fi
if [[ -s $tmp/tree/.dev/nested.pid && -s $tmp/tree/.dev/nested.instance && -s $tmp/tree/.dev/nested.wayland ]]; then pass "refused: its records stay"; else fail "refused: its records are gone while it runs"; fi
kill -9 -- "-$lead"
stand_in "$with_child"
records
if bash "$tmp/tree/scripts/dev/nested-down.sh" >/dev/null 2>&1 && ! running "$lead" && [[ -z $(ls "$tmp/tree/.dev"/nested.* 2>/dev/null) ]]; then pass "nested-down stops it and removes its records"; else fail "nested-down does not stop it"; fi
kill -9 -- "-$lead" 2>/dev/null
rm -f "$tmp/Hyprland"

if dev_host_namespace; then
  # 3d. A process named like a compositor is never signalled, whatever pgrep and hyprctl report.
  cp /usr/bin/sleep "$tmp/Hyprland"
  (setsid "$tmp/Hyprland" 60 </dev/null >/dev/null 2>&1 & echo $! >"$tmp/fake.raw")
  fake=$(<"$tmp/fake.raw")
  for _ in $(seq 1 20); do [[ $(cat "/proc/$fake/comm" 2>/dev/null) == Hyprland ]] && break; sleep 0.05; done
  if dev_may_signal "$fake"; then fail "a process named Hyprland may be signalled"; else pass "a process named Hyprland is protected"; fi
  # Only this test's own throwaway process, checked by name and start time first.
  [[ $(cat "/proc/$fake/comm" 2>/dev/null) == Hyprland && $(tr '\0' ' ' <"/proc/$fake/cmdline") == "$tmp/Hyprland 60 " ]] && kill "$fake"

  # 4. A matching record of a setsid process: live; dev_stop stops its group. Started through a subshell so that it is
  #    not this script's child (a dead child stays a zombie that `kill -0` still sees).
  (setsid sleep 60 </dev/null >/dev/null 2>&1 & echo $! >"$tmp/own.raw")
  own=$(<"$tmp/own.raw")
  for _ in $(seq 1 20); do [[ $(ps -o comm= -p "$own" 2>/dev/null) == sleep ]] && break; sleep 0.05; done
  dev_record_pid "$tmp/own.pid" "$own"
  if [[ $(dev_live_pid "$tmp/own.pid") == "$own" ]]; then pass "matching record is live"; else fail "matching record not live"; fi
  dev_stop "$tmp/own.pid" own >/dev/null
  for _ in $(seq 1 20); do kill -0 "$own" 2>/dev/null || break; sleep 0.05; done
  if kill -0 "$own" 2>/dev/null; then fail "matching record: the process still runs"; kill "$own" 2>/dev/null; else pass "matching record: the process stopped"; fi

  # 5. Never this script, its parent, group or session.
  bad=0
  for p in $$ "$PPID" $(ps -o pgid=,sid= -p $$); do dev_may_signal "$p" && bad=1; done
  if ((bad)); then fail "the caller, its parent, group or session may be signalled"; else pass "the caller, its parent, group and session are protected"; fi

  # 6. Never a running compositor (the owner's when one runs), its group or session.
  hypr=$(pgrep -x Hyprland | head -n 1)
  if [[ -n $hypr ]]; then
    bad=0
    for p in "$hypr" $(ps -o pgid=,sid= -p "$hypr"); do dev_may_signal "$p" && bad=1; done
    if ((bad)); then fail "a compositor, its group or session may be signalled"; else pass "compositors, their groups and sessions are protected"; fi
  else
    echo "SKIP: pidfile: no compositor running"
  fi
else
  echo "SKIP: pidfile: host-namespace cases (sandboxed)"
fi

exit $((fails > 0))
