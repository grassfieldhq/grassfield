#!/usr/bin/env bash
# The shell's liveness beat (ADR-0041 step 6a as amended on 2026-12-01; stability audit of 2026-11-30, 4.4), offscreen: the REAL
# ShellHealth singleton (shell/services/ShellHealth.qml) in a scratch config (tests/shell/shell_beat.d/probe.qml), the shell's
# modules linked. The liveness probe (packaging/bin/grassfield-shell-watchdog) reads $XDG_RUNTIME_DIR/grassfield-shell-beat
# without starting a process and kills a shell whose beat stopped for 80 s:
#   session  GRASSFIELD_SESSION=1: the file holds "<the shell's pid> <sequence>", rewritten every few seconds (the sequence
#            grows between two reads), a regular file of the user's (in the user's 0700 runtime directory)
#   dev      a nested dev session (GRASSFIELD_DEV=1): no beat file at all (nothing of a dev shell may reach the session's probe)
# Plain shell test: PASS/FAIL lines, non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
unset QT_QPA_PLATFORMTHEME
command -v qs >/dev/null || { echo "SKIP: shell_beat needs Quickshell (qs): NOT VERIFIED"; exit 0; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/shell-beat.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
pass() { echo "PASS: shell beat $*"; }
bad() { echo "FAIL: shell beat $*"; fail=1; }

cfg=$tmp/cfg
mkdir -p "$cfg"
for entry in shell/*; do
  name=$(basename "$entry")
  [[ $name == shell.qml ]] || ln -s "$root/$entry" "$cfg/$name"
done
cp tests/shell/shell_beat.d/probe.qml "$cfg/shell.qml"

run() { # <name> <seconds> [VAR=value...]: sets $out; the runtime directory is $tmp/<name>/rt
  local name=$1 seconds=$2 work=$tmp/$1
  shift 2
  mkdir -p "$work/rt" "$work/home" "$work/state" "$work/config" "$work/cache"
  chmod 700 "$work/rt"
  out=$(env -u WAYLAND_DISPLAY -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS -u GRASSFIELD_SESSION -u GRASSFIELD_DEV \
    -u GRASSFIELD_VISUAL_FIXTURES HOME="$work/home" SHELL_BEAT_SECONDS="$seconds" GRASSFIELD_STATE_HOME="$work/state" \
    GRASSFIELD_CONFIG_HOME="$work/config" XDG_RUNTIME_DIR="$work/rt" XDG_CACHE_HOME="$work/cache" QT_QPA_PLATFORM=offscreen \
    QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" GRASSFIELD_LANG=en "$@" timeout 60 qs -p "$cfg" --no-color 2>&1) || true
  printf '%s\n' "$out" >"$work/log"
}

# A session: read the beat twice, a few seconds apart, while the probe shell runs.
work=$tmp/session
mkdir -p "$work"
( run session 9 GRASSFIELD_SESSION=1; printf '%s\n' "$out" >"$work/out" ) &
runner=$!
beat=$work/rt/grassfield-shell-beat
for _ in $(seq 1 100); do [[ -s $beat ]] && break; sleep 0.1; done
first=$(cat "$beat" 2>/dev/null || true)
sleep 4
second=$(cat "$beat" 2>/dev/null || true)
mode=$(stat -c '%a %U %F' "$beat" 2>/dev/null || true)
wait "$runner" || true
out=$(cat "$work/out" 2>/dev/null || true)
pid=$(sed -n 's/^.*shell-beat: \([0-9]*\) .*$/\1/p' <<<"$out" | head -n 1)
if [[ -n $pid && $first =~ ^$pid\ ([0-9]+)$ ]]; then
  n1=${BASH_REMATCH[1]}
  if [[ $second =~ ^$pid\ ([0-9]+)$ ]] && ((BASH_REMATCH[1] > n1)); then
    pass "session: \"<pid> <sequence>\" in \$XDG_RUNTIME_DIR/grassfield-shell-beat, rewritten while the shell runs ($first, then $second)"
  else
    bad "session: not rewritten ($first, then $second)"
  fi
else
  bad "session: no beat of pid '$pid' ($first): $(grep -E 'shell-beat|ShellHealth|ERROR' <<<"$out" | head -n 5)"
fi
[[ $mode == *" $(id -un) regular file" ]] && pass "session: a regular file of the user's ($mode)" || bad "session: the file is '$mode'"
grep -q "shell-beat: done [1-9]" <<<"$out" && pass "session: the probe ended with its beats counted" || bad "session: $(grep shell-beat <<<"$out")"

run dev 5 GRASSFIELD_DEV=1
if [[ ! -e $tmp/dev/rt/grassfield-shell-beat ]] && grep -q "shell-beat: [0-9]* none" <<<"$out"; then
  pass "dev: a nested dev shell writes no beat"
else
  bad "dev: $(ls "$tmp/dev/rt"; grep shell-beat <<<"$out")"
fi
cat "$tmp"/session/log "$tmp"/dev/log 2>/dev/null | python3 -I tests/ci/qml_warnings.py && pass "no QML runtime error" || bad "QML runtime errors"
exit "$fail"
