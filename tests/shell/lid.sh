#!/usr/bin/env bash
# Lid and clamshell: packaging/bin/grassfield-lid against fake /proc and /sys trees and a fake hyprctl.
#  * every lid close asks the shell to lock with `lock lid` (D-4); the shell decides: it does not lock in clamshell mode
#    (shell/security/LockMachine.js lidShouldLock, tests/security/tst_lockmachine.qml), so the script never decides;
#  * lid closed, no external display: the lock request, the laptop panel is left alone;
#  * lid closed with an external display: the lock request too (the shell answers "docked"), and the laptop panel is
#    switched off (the computer keeps running);
#  * the lid switch is bound once (system.lua), not in bindings.lua;
#  * lid opened, or the external display unplugged while closed: the panel comes back by its rule (disabled = false) and the
#    Settings > Displays rules are added again, never a configuration reload (audit G4);
#  * every decision applies the wanted state again (idempotent), the monitor events settle first (a display gone for a
#    moment during a resume does not end clamshell mode), and system.lua keeps the panel off across a configuration reload.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/lid.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }

mkdir -p "$tmp/bin" "$tmp/proc/LID0" "$tmp/drm/card1-eDP-1" "$tmp/drm/card1-DP-3" "$tmp/drm/card1-HDMI-A-1" "$tmp/run"
printf '#!/bin/sh\necho "hyprctl $*" >>"$FAKE_DIR/calls.log"\n[ -n "${FAKE_HYPR_DELAY:-}" ] && sleep "$FAKE_HYPR_DELAY"\nexit 0\n' >"$tmp/bin/hyprctl"
# The shell's answer to `lock lid` (FAKE_LOCK: ok by default, "fail" = no instance, any other text is printed).
printf '#!/bin/sh\necho "lock" >>"$FAKE_DIR/calls.log"\n[ "${FAKE_LOCK:-ok}" = fail ] && exit 1\n[ "${FAKE_LOCK:-ok}" = hang ] && exec sleep 60\necho "${FAKE_LOCK:-ok}"\n' >"$tmp/bin/lock"
# The omarchy-shell stand-in (restart + lock) that grassfield-lid falls back to when the shell does not answer.
printf '#!/bin/sh\necho "fallback $*" >>"$FAKE_DIR/calls.log"\n' >"$tmp/bin/fallback"
chmod +x "$tmp/bin/hyprctl" "$tmp/bin/lock" "$tmp/bin/fallback"

setup() { # setup <lid open|closed> <DP-3 connected|disconnected>
  printf 'state:      %s\n' "$1" >"$tmp/proc/LID0/state"
  printf '%s\n' connected >"$tmp/drm/card1-eDP-1/status"
  printf '%s\n' "$2" >"$tmp/drm/card1-DP-3/status"
  printf '%s\n' disconnected >"$tmp/drm/card1-HDMI-A-1/status"
}
# A dev session: grassfield-lid honours its test hooks only there (ADR-0019 dev plumbing; the real-session case is
# tests/security/lock_request_env.sh).
lid() {
  env -u GRASSFIELD_SESSION GRASSFIELD_DEV=1 GRASSFIELD_LID_SETTLE="${SETTLE:-0}" \
  FAKE_DIR=$tmp PATH="$tmp/bin:$PATH" XDG_RUNTIME_DIR=$tmp/run GRASSFIELD_LID_PROC=$tmp/proc GRASSFIELD_DRM=$tmp/drm \
    GRASSFIELD_LID_USE="${USE:-/nonexistent}" GRASSFIELD_LID_LOCK="$tmp/bin/lock" GRASSFIELD_LID_FALLBACK="$tmp/bin/fallback" bash "$root/packaging/bin/grassfield-lid" "$@"
}
off_line='hyprctl eval hl.monitor({ output = "eDP-1", disabled = true })'
on_line='hyprctl eval hl.monitor({ output = "eDP-1", disabled = false }); local d = package.loaded["grassfield.displays"]; if type(d) == "table" and type(d.apply) == "function" then d.apply(grassfield_dev == true, os.time()) end'
# The fallback runs detached: give it a moment to record its call.
settle() { for _ in 1 2 3 4 5 6 7 8 9 10; do grep -q fallback "$tmp/calls.log" && return; sleep 0.1; done; }
reset() { : >"$tmp/calls.log"; }
calls() { cat "$tmp/calls.log"; }

desc="lid closed, no external display: the shell is asked to lock and the laptop panel is not touched"
reset; setup closed disconnected; lid closed
check bash -c 'grep -qx lock "$1/calls.log" && ! grep -q hyprctl "$1/calls.log"' _ "$tmp"

desc="lid closed with an external display: the shell is asked too (it decides: docked), the laptop panel (eDP-1) is switched off"
reset; setup closed connected; lid closed
check bash -c 'grep -qx lock "$1/calls.log" && grep -q "hyprctl eval hl.monitor({ output = \"eDP-1\", disabled = true })" "$1/calls.log"' _ "$tmp"

desc="the lock request is sent first, before the panel changes (logind may suspend right after the close)"
check bash -c '[[ $(head -n 1 "$1/calls.log") == lock ]]' _ "$tmp"

desc="the default lock command is the security process's lid entry point (lock lid on /usr/share/grassfield/shell/security.qml, ADR-0041 S2), never an unlock or another locker"
check bash -c 'grep -qx "LOCK_CMD=\"qs ipc -p /usr/share/grassfield/shell/security.qml call lock lid\"" "$1"' _ "$root/packaging/bin/grassfield-lid"

desc="the lid switch is bound once: system.lua, not bindings.lua"
check bash -c '[[ $(grep -c "switch:on:Lid Switch" "$1") == 1 ]] && ! grep -q "Lid Switch" "$2"' _ "$root/config/hypr/grassfield/system.lua" "$root/config/hypr/grassfield/bindings.lua"

desc="the marker names the panel that is off (system.lua keeps it off at the next parse)"
check bash -c '[[ $(cat "$1/run/grassfield-lid-internal-off") == eDP-1 ]]' _ "$tmp"

# G4: a reload (Settings > Displays, Mouse, Keyboard) dropped the rule and the old marker made every later call skip it.
desc="G4: every decision applies the rule again, the marker present or not (idempotent: never the panel on, never a reload)"
reset; lid reconcile; lid closed
check bash -c '[[ $(grep -cxF "$2" "$1/calls.log") == 2 ]] && ! grep -q "disabled = false" "$1/calls.log" && ! grep -q "hyprctl reload" "$1/calls.log"' _ "$tmp" "$off_line"

desc="lid opened: the panel comes back by its rule and the Settings rules are added again, without a configuration reload"
reset; setup open connected; lid opened; lid reconcile
check bash -c '[[ $(grep -cxF "$2" "$1/calls.log") == 1 ]] && ! grep -q "hyprctl reload" "$1/calls.log" && [ ! -e "$1/run/grassfield-lid-internal-off" ]' _ "$tmp" "$on_line"

desc="external display unplugged while the lid is closed: the laptop panel comes back (no reload)"
reset; setup closed connected; lid closed; reset; setup closed disconnected; lid reconcile
check bash -c 'grep -qxF "$2" "$1/calls.log" && ! grep -q "disabled = true" "$1/calls.log" && ! grep -q "hyprctl reload" "$1/calls.log"' _ "$tmp" "$on_line"
desc="SS-02: clamshell mode ended with the lid closed: the shell is asked to lock, before the panel comes back"
check bash -c '[[ $(head -n 1 "$1/calls.log") == lock ]]' _ "$tmp"
desc="SS-02: the lid opened in clamshell mode: no lock request, the panel comes back"
reset; setup closed connected; lid closed; reset; setup open connected; lid opened
check bash -c '! grep -q lock "$1/calls.log" && grep -qxF "$2" "$1/calls.log"' _ "$tmp" "$on_line"

# R12 review of 2026-12-25: a decision that cannot have its turn (the one before it is stuck) still asks for the lock, and the displays
# turned off in Settings are applied outside the decision, so that a stuck Hyprland there never holds the next one.
desc="a decision held up by another one still asks to lock a lid closed with no external display"
reset; setup closed disconnected; printf 'eDP-1\n' >"$tmp/run/grassfield-lid-internal-off"
flock "$tmp/run/grassfield-lid.lock" sleep 14 &
holder=$!; sleep 0.3; lid reconcile
check bash -c 'grep -qx lock "$1/calls.log" && ! grep -q hyprctl "$1/calls.log"' _ "$tmp"
wait "$holder"
desc="held up with the lid open, or with an external display: no lock request"
flock "$tmp/run/grassfield-lid.lock" sleep 14 &
holder=$!; sleep 0.3; reset; setup closed connected; lid reconcile
check bash -c '! grep -q lock "$1/calls.log"' _ "$tmp"
wait "$holder"; rm -f "$tmp/run/grassfield-lid-internal-off"
desc="the displays of Settings are applied after the decision let go of its lock file, one at a time"
printf '#!/bin/sh\nflock -n "$XDG_RUNTIME_DIR/grassfield-lid.lock" echo "use free" >>"$FAKE_DIR/calls.log" || echo "use held" >>"$FAKE_DIR/calls.log"\nflock -n "$XDG_RUNTIME_DIR/grassfield-lid.lock.use" echo "alone no" >>"$FAKE_DIR/calls.log" || echo "alone yes" >>"$FAKE_DIR/calls.log"\n' >"$tmp/bin/use"
chmod +x "$tmp/bin/use"
reset; setup closed connected; USE=$tmp/bin/use lid reconcile
check bash -c 'grep -qx "use free" "$1/calls.log" && grep -qx "alone yes" "$1/calls.log" && [[ $(tail -n 2 "$1/calls.log" | head -n 1) == "use free" ]]' _ "$tmp"
rm -f "$tmp/run/grassfield-lid-internal-off"

desc="lid open with an external display: nothing to do"
reset; setup open connected; lid reconcile
check bash -c '! grep -q hyprctl "$1/calls.log"' _ "$tmp"

desc="a marker that names no panel is removed and names nothing to Hyprland"
reset; printf 'x"); os.exit(1) --\n' >"$tmp/run/grassfield-lid-internal-off"; lid reconcile
check bash -c '! grep -q hyprctl "$1/calls.log" && [ ! -e "$1/run/grassfield-lid-internal-off" ]' _ "$tmp"

# G4: the monitor events settle before a decision. A display gone for a moment during a resume (removed, then added back
# within the settle time) no longer ends clamshell mode: only the last call of the burst decides, on the state it finds then.
desc="G4: an external display gone for a moment (removed, back within the settle time): clamshell mode stays, one decision"
reset; setup closed connected; lid closed; reset
setup closed disconnected; SETTLE=1 lid reconcile & sleep 0.3; setup closed connected; SETTLE=1 lid reconcile & wait
check bash -c '[[ $(grep -cxF "$2" "$1/calls.log") == 1 ]] && ! grep -q "disabled = false" "$1/calls.log" && ! grep -q lock "$1/calls.log" && [[ $(cat "$1/run/grassfield-lid-internal-off") == eDP-1 ]]' _ "$tmp" "$off_line"
desc="G4: a burst of five monitor events: one decision, after the last one"
reset; for _ in 1 2 3 4 5; do SETTLE=0.6 lid reconcile & sleep 0.05; done; wait
check bash -c '[[ $(grep -c hyprctl "$1/calls.log") == 1 ]]' _ "$tmp"
desc="G4: grassfield-lid never reads the configuration again (no reload anywhere in it)"
check bash -c '! grep -q "hyprctl reload" "$1/packaging/bin/grassfield-lid"' _ "$root"
reset; setup open connected; lid opened

desc="a machine without a lid: reconcile does nothing"
reset; rm -rf "$tmp/proc/LID0"; lid reconcile
check bash -c '! grep -q hyprctl "$1/calls.log"' _ "$tmp"

desc="a lid that /proc does not report as closed still sends the lock request (the switch event is the signal)"
mkdir -p "$tmp/proc/LID0"; reset; setup open disconnected; lid closed
check bash -c 'grep -qx lock "$1/calls.log"' _ "$tmp"

# Follow-up N3: the shell does not answer -> the lock is not dropped (restart + lock through the stand-in), except in
# clamshell mode; an answer from the shell never triggers the fallback.
desc="shell down, no external display: the stand-in is asked to restart the shell and lock (lock lock)"
reset; setup closed disconnected; FAKE_LOCK=fail lid closed; settle
check bash -c 'grep -qx "fallback lock lock" "$1/calls.log"' _ "$tmp"

desc="shell starting (Not ready...), no external display: the stand-in is asked too"
reset; setup closed disconnected; FAKE_LOCK="Not ready to accept queries yet" lid closed; settle
check bash -c 'grep -qx "fallback lock lock" "$1/calls.log"' _ "$tmp"

desc="shell down with an external display connected (clamshell): no fallback lock, the panel is still handled"
reset; setup closed connected; FAKE_LOCK=fail lid closed; settle
check bash -c '! grep -q fallback "$1/calls.log" && grep -q "disabled = true" "$1/calls.log"' _ "$tmp"
reset; setup open disconnected; lid reconcile

for answer in ok already-locked docked "refused: missing-pam"; do
  desc="the shell answers '$answer': no fallback"
  reset; setup closed disconnected; FAKE_LOCK="$answer" lid closed; settle
  check bash -c '! grep -q fallback "$1/calls.log"' _ "$tmp"
done

# SS-03: a security process that is alive but does not answer: the request is given up after its bound, the stand-in is
# asked and the panel is still handled.
desc="shell hung, no external display: the lock request is bounded, then the stand-in is asked"
reset; setup closed disconnected; start=$SECONDS; FAKE_LOCK=hang lid closed; took=$((SECONDS - start)); settle
check bash -c 'grep -qx "fallback lock lock" "$1/calls.log" && [ "$2" -lt 15 ]' _ "$tmp" "$took"
desc="the lid's lock request and the stand-in's are bounded by timeout"
check bash -c 'grep -q "answer=\$(timeout -k 1 5 \$LOCK_CMD 2>/dev/null)" "$1/packaging/bin/grassfield-lid" && grep -q "out=\$(timeout -k 0.2 2 qs ipc -p /usr/share/grassfield/shell/security.qml call lock lock 2>/dev/null)" "$1/packaging/shims/omarchy-shell"' _ "$root"

# SS-04: a reconcile that finds another one at work waits and decides on the state as it is then (it used to leave).
desc="lid closed then opened while the panel is being switched off: the panel comes back (the second call waits, then turns it on)"
reset; setup closed connected; FAKE_HYPR_DELAY=1 lid closed & sleep 0.3; setup open connected; lid opened; wait
check bash -c 'grep -q "disabled = true" "$1/calls.log" && [[ $(tail -n 1 "$1/calls.log") == "$2" ]] && [ ! -e "$1/run/grassfield-lid-internal-off" ]' _ "$tmp" "$on_line"
reset; setup open disconnected; lid reconcile

desc="an unknown argument is refused"
status=0; lid frobnicate 2>/dev/null || status=$?
check test "$status" = 2

desc="the Hyprland config binds the lid switch both ways, the monitor events and the configuration reload, in the real session only"
check bash -c 'grep -q "switch:on:Lid Switch" "$1" && grep -q "switch:off:Lid Switch" "$1" && grep -q "monitor.added" "$1" && grep -q "monitor.removed" "$1" && grep -q "\"config.reloaded\", function() hl.exec_cmd(lid .. \" reconcile\")" "$1" && grep -q "grassfield.system" "$2" && ! grep -q "grassfield.system" "$3"' _ \
  "$root/config/hypr/grassfield/system.lua" "$root/config/hypr/session.lua" "$root/config/hypr/dev.lua"

desc="the lid under the other names machines give it (Apple Silicon, Chromebooks, device-tree laptops), both ways"
check bash -c 'grep -qF "for _, name in ipairs({ \"Apple SMC power/lid events\", \"cros_ec_buttons\", \"gpio-keys\" }) do" "$1" && grep -qF "hl.bind(\"switch:on:\" .. name, hl.dsp.exec_cmd(lid .. \" closed\"), { locked = true })" "$1" && grep -qF "hl.bind(\"switch:off:\" .. name, hl.dsp.exec_cmd(lid .. \" opened\"), { locked = true })" "$1"' _ "$root/config/hypr/grassfield/system.lua"

# G4: system.lua at each parse (a configuration reload), run by a plain Lua interpreter against a stub of Hyprland's `hl`:
# the marked panel stays off while another display is up, and nothing else is switched off.
if command -v lua >/dev/null; then
  cat >"$tmp/parse.lua" <<'LUA'
-- usage: lua parse.lua <repo root> <display names, comma separated>: one line per hl.monitor rule and per hl.on event.
local repo, names = arg[1], arg[2]
local monitors = {}
for n in (names or ""):gmatch("[^,]+") do monitors[#monitors + 1] = { name = n } end
hl = {
  bind = function() end, exec_cmd = function() end, dsp = { exec_cmd = function() return function() end end },
  on = function(event) print("on " .. event) end,
  monitor = function(r) print(string.format("monitor %s disabled=%s", r.output, tostring(r.disabled))) end,
  get_monitors = function() return monitors end,
}
package.path = repo .. "/config/hypr/?.lua;" .. package.path
require("grassfield.system")
LUA
  parse() { env -i PATH="$PATH" XDG_RUNTIME_DIR="$tmp/run" lua "$tmp/parse.lua" "$root" "$1" | grep '^monitor' || true; }
  rm -f "$tmp/run/grassfield-lid-internal-off"
  desc="G4 system.lua: no marker, no rule"
  check test -z "$(parse eDP-1,DP-3)"
  printf 'eDP-1\n' >"$tmp/run/grassfield-lid-internal-off"
  desc="G4 system.lua: a reload in clamshell mode keeps the panel off (the marked panel's rule, at the parse)"
  check test "$(parse eDP-1,DP-3)" = "monitor eDP-1 disabled=true"
  desc="G4 system.lua: a marker left with no other display up (the first parse, or the external gone) switches nothing off"
  check test -z "$(parse eDP-1)$(parse '')"
  printf 'DP-3\n' >"$tmp/run/grassfield-lid-internal-off"
  desc="G4 system.lua: a marker naming an external display is not obeyed"
  check test -z "$(parse eDP-1,DP-3)"
  printf 'eDP-1", disabled = false }) --\n' >"$tmp/run/grassfield-lid-internal-off"
  desc="G4 system.lua: a marker that is not a connector name is not obeyed"
  check test -z "$(parse eDP-1,DP-3)"
  rm -f "$tmp/run/grassfield-lid-internal-off"
  desc="G4 system.lua: the reload hook is registered at each parse"
  check bash -c 'env -i PATH="$PATH" XDG_RUNTIME_DIR="$2/run" lua "$2/parse.lua" "$1" eDP-1 | grep -qx "on config.reloaded"' _ "$root" "$tmp"
else
  echo "SKIP: lid system.lua parse cases (no Lua interpreter)"
fi

# A laptop without ACPI's lid button (Apple Silicon, Snapdragon): no /proc/acpi/button/lid at all. The switch's own event says it, and
# logind for a reconcile (busctl here is a stand-in: FAKE_LID true, false, or nothing for no answer).
mv "$tmp/proc" "$tmp/proc.acpi"; mkdir "$tmp/proc"
printf '#!/bin/sh\necho "busctl $*" >>"$FAKE_DIR/busctl.log"\n[ -n "${FAKE_LID:-}" ] || exit 1\necho "b $FAKE_LID"\n' >"$tmp/bin/busctl"
chmod +x "$tmp/bin/busctl"
printf '%s\n' connected >"$tmp/drm/card1-DP-3/status"
rm -f "$tmp/run/grassfield-lid-internal-off" "$tmp/run/grassfield-lid.event"
desc="no ACPI lid: the lid closed with an external display turns the panel off, on the event alone (logind may not have it yet)"
reset; FAKE_LID=false lid closed
check grep -qxF "$off_line" "$tmp/calls.log"
desc="no ACPI lid: a reconcile while logind says the lid is closed keeps it off"
reset; FAKE_LID=true lid reconcile
check bash -c 'grep -qxF "$2" "$1/calls.log" && ! grep -q "disabled = false" "$1/calls.log"' _ "$tmp" "$off_line"
desc="no ACPI lid: logind gives no answer: the newest event counts"
reset; lid reconcile
check bash -c 'grep -qxF "$2" "$1/calls.log" && ! grep -q "disabled = false" "$1/calls.log"' _ "$tmp" "$off_line"
desc="no ACPI lid: opened gives the panel back"
reset; FAKE_LID=true lid opened
check bash -c 'grep -qxF "$2" "$1/calls.log" && ! grep -q "disabled = true" "$1/calls.log"' _ "$tmp" "$on_line"
desc="no ACPI lid: a reconcile while logind says it is open changes nothing"
reset; FAKE_LID=false lid reconcile
check bash -c '! grep -q hyprctl "$1/calls.log"' _ "$tmp"
desc="no ACPI lid: no external display, the lid closed: locked, the panel left alone"
printf '%s\n' disconnected >"$tmp/drm/card1-DP-3/status"
reset; FAKE_LID=true lid closed
check bash -c 'grep -qx lock "$1/calls.log" && ! grep -q hyprctl "$1/calls.log"' _ "$tmp"
desc="with ACPI's button, logind is never asked"
rmdir "${tmp:?}/proc"; mv "$tmp/proc.acpi" "$tmp/proc"; : >"$tmp/busctl.log"
reset; setup closed connected; FAKE_LID=false lid closed; FAKE_LID=false lid reconcile
check bash -c '[[ ! -s "$1/busctl.log" && $(grep -cxF "$2" "$1/calls.log") == 2 ]]' _ "$tmp" "$off_line"

exit $fail
