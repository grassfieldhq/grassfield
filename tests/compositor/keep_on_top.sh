#!/usr/bin/env bash
# Keep on Top (docs/specs/window-tools.md § 1, docs/specs/compositor.md "Keep on Top"): a kept window stays above the others whatever
# is activated, is never above a full-screen window, and no frame shows the wrong order.
#
# Usage: tests/compositor/keep_on_top.sh
# NESTED only: needs scripts/dev/nested-up.sh with the plugin loaded. Pointer input goes through scripts/dev/pointer.sh, clients
# through scripts/dev/isolated.sh with the nested socket only, hyprctl through scripts/nestctl; the pixels come from grim on the
# nested output.
#
# Two foot windows, A red and B blue, both floating, B over a part of A and kept on top. The pixel read is inside both:
#   1 A activated by the focus dispatcher: A is active, B is drawn in front
#   2 A pressed on its visible part: the same
#   3 A and B activated in turn, 30 times, while the output is captured without a pause: every capture shows B (the flash check:
#     ADR-0079 section 4.1 drops the tool from the 1.0 when one does not)
#   4 A in full screen: A alone; out of it: B in front again
#   5 A zoomed (Hyprland's maximized): B in front of it
#   6 B no longer kept, A activated: A in front
# Exit: 0 PASS, 1 FAIL, 2 usage or environment error. Log: .dev/keep-on-top/run-<timestamp>.log
set -uo pipefail

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
dev=$root/.dev
out=${WS_OUTPUT:-GF-REF}
# shellcheck source=../../scripts/dev/pidfile.sh
. "$root/scripts/dev/pidfile.sh"
dev_nested_target "$dev" || exit 2
sock=$DEV_NESTED_SOCK

for tool in jq foot grim od; do
  command -v "$tool" >/dev/null || { echo "keep_on_top: $tool not installed" >&2; exit 2; }
done

work=$dev/keep-on-top
mkdir -p "$work"
log=$work/run-$(date +%Y%m%d-%H%M%S).log
say() { printf '%s %s\n' "$(date '+%H:%M:%S')" "$*" | tee -a "$log"; }
pointer() { timeout 20 "$root/scripts/dev/pointer.sh" output "$out" "$@" >>"$log" 2>&1; }
clients() { timeout 5 "$root/scripts/nestctl" -j clients; }
dispatch() { timeout 5 "$root/scripts/nestctl" dispatch "$1" >>"$log" 2>&1; }

read -r mon_x mon_y mon_w mon_h < <(timeout 5 "$root/scripts/nestctl" -j monitors | jq -r --arg o "$out" '.[] | select(.name == $o) | "\(.x) \(.y) \(.width) \(.height)"')
[[ -n ${mon_w:-} ]] || { echo "keep_on_top: output $out not found" >&2; exit 2; }

pids=()
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done; }
trap cleanup EXIT

start_foot() { # <colour> <title>
  WAYLAND_DISPLAY=$sock setsid "$root/scripts/dev/isolated.sh" foot --title "$2" -w 800x500 \
    -o "colors-dark.background=$1" -o "colors-light.background=$1" -o colors-dark.alpha=1 -o colors-light.alpha=1 sleep 600 \
    >/dev/null 2>&1 </dev/null &
  pids+=("$!")
  sleep 1.5
}
geom() { # <title> -> "x y w h address" relative to the output
  clients | jq -r --arg t "$1" --argjson mx "$mon_x" --argjson my "$mon_y" \
    '.[] | select(.title == $t) | "\(.at[0] - $mx) \(.at[1] - $my) \(.size[0]) \(.size[1]) \(.address)"'
}
pixel() { # <x> <y> relative to the output -> rrggbb of what is drawn there
  WAYLAND_DISPLAY=$sock grim -g "$((mon_x + $1)),$((mon_y + $2)) 1x1" -t ppm - 2>>"$log" | tail -c 3 | od -An -tx1 | tr -d " \n"
}
active_title() { clients | jq -r '.[] | select(.focusHistoryID == 0) | .title'; }
focus() { dispatch "hl.dsp.focus({ window = 'address:$1' })"; }
keep() { # <address> <on|off>
  dispatch "function() local p = hl.plugin and hl.plugin.grassfield; if p and p.keep then p.keep(\"$1\", \"$2\") end end"
}

fail=0
check() { # <label> <expected> <got>
  if [[ $2 == "$3" ]]; then say "  $1: OK   ($3)"; else say "  $1: FAIL (expected $2, got $3)"; fail=1; fi
}

timeout 5 "$root/scripts/nestctl" plugin list 2>/dev/null | grep -q grassfield || { echo "keep_on_top: grassfield-compositor is not loaded" >&2; exit 2; }
say "keep_on_top: output $out ${mon_w}x${mon_h}"
pointer abs $((mon_w / 2)) $((mon_h - 150)) sleep 50 # windows open on the output under the pointer
start_foot ff0000 gf-keep-a
start_foot 0000ff gf-keep-b
read -r ax ay aw ah a_addr < <(geom gf-keep-a)
read -r _ _ bw bh b_addr < <(geom gf-keep-b)
[[ -n ${ah:-} && -n ${bh:-} ]] || { say "setup error: windows missing"; exit 2; }
dispatch "hl.dsp.window.move({ x = $((mon_x + ax + aw / 2)), y = $((mon_y + ay + ah / 3)), window = 'address:$b_addr' })"
sleep 0.6
read -r bx by _ _ _ < <(geom gf-keep-b)
# A point inside both windows, and one of A alone.
ox=$(((bx + ax + aw) / 2)) oy=$(((by + ay + ah) / 2))
check "setup: B over A" 0000ff "$(focus "$b_addr"; sleep 0.5; pixel "$ox" "$oy")"

keep "$b_addr" on
focus "$a_addr"
sleep 0.5
say "1 B kept on top, A activated"
check "A active" gf-keep-a "$(active_title)"
check "B in front" 0000ff "$(pixel "$ox" "$oy")"

pointer abs $((ax + 40)) $((ay + 40)) sleep 100 click sleep 400
say "2 A pressed"
check "A active" gf-keep-a "$(active_title)"
check "B in front" 0000ff "$(pixel "$ox" "$oy")"

say "3 A and B activated in turn, captured all along"
(for _ in $(seq 15); do focus "$b_addr"; focus "$a_addr"; done) &
turns=$!
wrong=0 seen=0
while kill -0 "$turns" 2>/dev/null; do
  colour=$(pixel "$ox" "$oy")
  seen=$((seen + 1))
  [[ $colour == 0000ff ]] || { wrong=$((wrong + 1)); say "  capture $seen: $colour"; }
done
wait "$turns"
check "captures with the wrong order, of $seen" 0 "$wrong"
((seen >= 10)) || { say "  too few captures to judge ($seen)"; fail=1; }

dispatch "hl.dsp.window.fullscreen({ mode = 'fullscreen', window = 'address:$a_addr' })"
sleep 0.8
say "4 A in full screen"
check "A alone" ff0000 "$(pixel "$ox" "$oy")"
dispatch "hl.dsp.window.fullscreen({ mode = 'fullscreen', window = 'address:$a_addr', action = 'unset' })"
sleep 0.8
check "out of it, B in front" 0000ff "$(pixel "$ox" "$oy")"

dispatch "hl.dsp.window.fullscreen({ mode = 'maximized', window = 'address:$a_addr' })"
sleep 0.8
say "5 A zoomed"
check "B in front of it" 0000ff "$(pixel "$ox" "$oy")"
dispatch "hl.dsp.window.fullscreen({ mode = 'maximized', window = 'address:$a_addr', action = 'unset' })"
sleep 0.8

keep "$b_addr" off
focus "$b_addr"
focus "$a_addr"
sleep 0.5
say "6 B no longer kept, A activated"
check "A in front" ff0000 "$(pixel "$ox" "$oy")"

if ((fail)); then say "keep_on_top: FAIL (log $log)"; exit 1; fi
say "keep_on_top: PASS (log $log)"
