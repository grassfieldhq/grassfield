#!/usr/bin/env bash
# Gate C2, the minimize without the compositor plugin (ADR-0009, ADR-0002): in a session started without the plugin (or
# with a mismatched build that refused itself, tests/compositor/abi_mismatch.sh), the shell's own minimize parks the
# window on special:minimized at once (no animation: the fold is the plugin's, cahier des charges R-4.3.1), no gfc/1
# event is posted, and a click on the window's Dock tile brings it back on its display, its Desktop, at its geometry
# (D-1). Moved out of the retired genie.sh (ADR-0068 lot 2).
#
# Usage (bare command; NESTED only):
#   scripts/dev/nested-up.sh --no-plugin
#   tests/compositor/minimize_fallback.sh [TILE_X TILE_Y]
# TILE_X TILE_Y: the window's Dock tile on the output (the tile a plugin run logged for the same layout); without them
# the restore is NOT VERIFIED. Read-only queries through this tree's nested instance (scripts/dev/pidfile.sh refuses the
# owner's session); keys through tests/tools/vkbd, the pointer through scripts/dev/pointer.sh.
# Exit: 0 PASS, 1 FAIL, 2 usage or environment.
set -uo pipefail

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
dev=$root/.dev
out=${MINIMIZE_OUTPUT:-GF-REF}
usage="usage: minimize_fallback.sh [TILE_X TILE_Y]"
tile_x=${1:-} tile_y=${2:-}
[[ -z $tile_x || ($tile_x =~ ^[0-9]+$ && $tile_y =~ ^[0-9]+$) ]] || { echo "$usage" >&2; exit 2; }

# shellcheck source=../../scripts/dev/pidfile.sh
. "$root/scripts/dev/pidfile.sh"
dev_nested_target "$dev" || exit 2
sock=$DEV_NESTED_SOCK sig=$DEV_NESTED_SIG hypr_pid=$DEV_NESTED_PID
main=$(cat "$dev/main.instance" 2>/dev/null || true)
shell_pid=$(dev_live_pid "$dev/shell.pid" || true)
if [[ $sig == "$main" || $sig == "${HYPRLAND_INSTANCE_SIGNATURE:-}" || $sock == "${WAYLAND_DISPLAY:-}" ]]; then
  echo "minimize_fallback: refusing: recorded nested instance is the main session" >&2
  exit 2
fi
[[ -n $shell_pid ]] && kill -0 "$shell_pid" 2>/dev/null || { echo "minimize_fallback: grassfield-shell is not running (scripts/dev/shell-run.sh)" >&2; exit 2; }
for tool in socat jq; do
  command -v "$tool" >/dev/null || { echo "minimize_fallback: $tool is needed" >&2; exit 2; }
done

query() { HYPRLAND_INSTANCE_SIGNATURE=$sig timeout 5 hyprctl -j "$1"; } # read-only queries only
features() { query grassfield | jq -r '.features | join(",")' 2>/dev/null; }
[[ -z $(features) ]] || { echo "minimize_fallback: the plugin is loaded (start the session with scripts/dev/nested-up.sh --no-plugin)" >&2; exit 2; }
grep -q "running in degraded mode" "$dev/shell.log" 2>/dev/null || { echo "minimize_fallback: the shell is not in degraded mode yet" >&2; exit 2; }

run=$dev/minimize-fallback/run-$(date +%Y%m%d-%H%M%S)
mkdir -p "$run"
log=$run/run.log
events=$run/events.log
say() { printf '%s %s\n' "$(date '+%H:%M:%S.%3N')" "$*" | tee -a "$log"; }
pointer() { timeout 20 "$root/scripts/dev/pointer.sh" output "$out" "$@" >>"$log" 2>&1; }

pids=()
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done; }
trap cleanup EXIT
socat -u UNIX-CONNECT:"${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr/$sig/.socket2.sock" STDOUT 2>>"$log" </dev/null >"$events" &
pids+=($!)
sleep 0.3

read -r mon_x mon_y mon_w mon_h < <(query monitors | jq -r --arg o "$out" '.[] | select(.name == $o) | "\(.x) \(.y) \(.width) \(.height)"')
[[ -n ${mon_w:-} ]] || { echo "minimize_fallback: output $out not found" >&2; exit 2; }

fail=0
check() { if [[ $2 == 0 ]]; then say "  $1: OK   ($3)"; else say "  $1: FAIL ($3)"; fail=1; fi; }
client() { # <pid> -> "<address> <x> <y> <w> <h> <workspace name>" (x/y relative to the output)
  query clients | jq -r --argjson p "$1" --argjson mx "$mon_x" --argjson my "$mon_y" \
    '.[] | select(.pid == $p) | "\(.address) \(.at[0] - $mx) \(.at[1] - $my) \(.size[0]) \(.size[1]) \(.workspace.name)"'
}
client_monitor() { # <pid> -> the name of the display the window is on
  local id
  id=$(query clients | jq -r --argjson p "$1" '[.[] | select(.pid == $p)][0].monitor // empty')
  [[ -n $id ]] && query monitors | jq -r --argjson id "$id" '.[] | select(.id == $id) | .name'
}
shown_ws() { query monitors | jq -r --arg n "$1" '.[] | select(.name == $n) | .activeWorkspace.name'; } # <display> -> its Desktop
back_in_place() { # <pid>: D-1, back on its own display, on the Desktop that display shows, at its geometry
  local x y w h ws mon want
  read -r _ x y w h ws < <(client "$1")
  mon=$(client_monitor "$1")
  want=$(shown_ws "$mon0")
  echo "${w}x${h} at ($x,$y) on $ws of ${mon:-?}; expected ${w0}x${h0} at ($x0,$y0) on $want of $mon0"
  [[ $mon == "$mon0" && $ws == "$want" && $x == "$x0" && $y == "$y0" && $w == "$w0" && $h == "$h0" ]]
}
move_count() { grep -cE "$1" "$events" 2>/dev/null; }

say "minimize_fallback: nested pid $hypr_pid, output $out ${mon_w}x${mon_h}"
pointer abs $((mon_w / 2)) $((mon_h / 3)) sleep 50
WAYLAND_DISPLAY=$sock setsid "$root/scripts/dev/isolated.sh" foot >/dev/null 2>&1 </dev/null &
a_pid=$!
pids+=("$a_pid")
sleep 1.5
read -r addr x0 y0 w0 h0 ws0 < <(client "$a_pid")
[[ -n ${addr:-} ]] || { say "minimize_fallback: setup error: window A not found"; exit 2; }
hex=${addr#0x}
to_minimized="^movewindowv2>>$hex,-?[0-9]+,special:minimized\$"
mon0=$(client_monitor "$a_pid")
say "  setup: A $addr ${w0}x${h0} at ($x0,$y0) on workspace $ws0 of ${mon0:-?}"

say "C2: minimize without the plugin (shell fallback)"
moves=$(move_count "$to_minimized")
timeout 20 "$root/tests/tools/vkbd/vkbd.sh" down Super_L tap m up Super_L >>"$log" 2>&1
for _ in $(seq 1 60); do (($(move_count "$to_minimized") > moves)) && break; sleep 0.05; done
sleep 0.3
read -r _ _ _ _ _ ws < <(client "$a_pid")
[[ $ws == special:minimized ]]
check "C2: SUPER+M parks A on special:minimized" $? "workspace $ws"
n=$(grep -c "grassfield>>" "$events")
[[ $n == 0 ]]
check "C2: no grassfield event" $? "$n"
if [[ -n $tile_x ]]; then
  pointer abs "$tile_x" "$tile_y" sleep 400
  pointer abs "$tile_x" "$tile_y" sleep 40 click
  sleep 1
  where=$(back_in_place "$a_pid")
  check "C2: a click on the Dock tile restores A on its display, its Desktop, at its geometry (D-1)" $? "$where"
else
  say "  C2 restore: NOT VERIFIED (no tile position given)"
fi
kill -0 "$hypr_pid" 2>/dev/null
check "C2: nested Hyprland alive" $? "pid $hypr_pid"
if ((fail == 0)); then say "minimize_fallback: PASS"; else say "minimize_fallback: FAIL"; fi
say "minimize_fallback: run $run"
exit "$fail"
