#!/usr/bin/env bash
# Shared helpers for tests/visual scenarios (source it; do not run it).
#
# Determinism contract (docs/testing/visual.md): nested session on a private D-Bus, reference output GF-REF
# (1920x1080, scale 1 or GRASSFIELD_REF_SCALE), frozen clock, the day's artwork, fixed fixtures on the desktop, transparency 0.25,
# dark appearance, reduce-motion on (no animation in flight at capture time), pointer parked at a fixed spot.
#
# A capture shows the state its name says, at every scale, or there is none (GF-RQ-302): a scenario reaches a control by its name
# (a11y-lib.sh: vs_point) or by the shell's own geometry, never by a point read on a capture, and waits for the state (vs_must)
# before it captures. Every position is in GF-REF's logical pixels (vs_output).
#
# Every scenario must be started as a BARE command (Claude Code sandbox exclusion); helpers below call the
# dev scripts as child processes.

set -euo pipefail

VS_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
VS_ROOT=$(cd "$VS_HERE/../.." && pwd)
VS_DEV=$VS_ROOT/.dev
# shellcheck source=../../scripts/dev/pidfile.sh
. "$VS_ROOT/scripts/dev/pidfile.sh"
VS_STATE=$VS_DEV/visual
VS_SHOTS=${VISUAL_SHOTS:-$VS_STATE/shots}
VS_LANG=${VISUAL_LANG:-en}
VS_OUTPUT=GF-REF
VS_FIXED_TIME="2026-10-17T09:41:00"
# Pointer parking (vs_park): a fixed spot on GF-REF in the left margin, at half its height, where no scenario surface (Apps cell, Dock
# tile, Search row, popup menu, window, Overview thumbnail) extends, so no hover state is a race. The cursor is part
# of the screenshot; its position is fixed. (A second nested output would be better still, but a pointer there
# takes the focus away from focus-bound surfaces such as Search, Apps and the notification banners.)
VS_PARK_X=24
VS_PARK_Y=540 # scale 1; vs_session sets it for the session's own

# Files sandbox folder: under this worktree's .dev/visual (never /tmp: fixed and shared between worktrees). Its window shows the
# folder's name, not its path.
VS_FILES=$VS_STATE/files-sandbox

mkdir -p "$VS_STATE" "$VS_SHOTS"

vs_ipc() { "$VS_HERE/ipc.sh" "$@"; }
vs_pointer() { "$VS_ROOT/scripts/dev/pointer.sh" output "$VS_OUTPUT" "$@"; }
vs_sleep() { sleep "${1:-0.5}"; }

# vs_output: "WIDTH HEIGHT SCALE" of GF-REF, in logical pixels (1920 1080 1; 1536 864 1.25).
vs_output() {
  "$VS_ROOT/scripts/nestctl" monitors -j | jq -er --arg n "$VS_OUTPUT" '.[] | select(.name == $n) | "\(.width / .scale | round) \(.height / .scale | round) \(.scale)"'
}

# vs_must WHAT COMMAND...: the state a capture is about, waited for (VS_MUST seconds, 10). When it does not come the scenario ends
# without the capture: another state never goes under that name.
vs_must() {
  local what=$1 end=$((SECONDS + ${VS_MUST:-10}))
  shift
  while true; do
    "$@" >/dev/null 2>&1 && return 0
    ((SECONDS < end)) || break
    sleep 0.2
  done
  echo "visual: not shown: $what" >&2
  return 1
}
vs_popup_is() { [[ $(vs_ipc menubar openKind | tr -d '"[:space:]') == "$1@$VS_OUTPUT" ]]; } # vs_popup_is KIND: that popup is open on GF-REF
vs_wallpaper_rests() { [[ $(vs_ipc wallpaper progress "$VS_OUTPUT" | tr -d '"[:space:]') == -1 ]]; } # no picture is coming in on GF-REF
vs_window_pid() { # vs_window_pid CLASS: the process of its first window
  "$VS_ROOT/scripts/nestctl" clients -j | jq -er --arg c "$1" 'first(.[] | select(.mapped and .class == $c) | .pid)'
}

# vs_name TEXT: a regular expression for the whole name of a control, TEXT being its English source. In another language it is
# what the catalogue gives, in any of its contexts ("Back": "Retour" or "Précédent").
vs_name() {
  python3 -I - "$VS_ROOT/translations/grassfield_$VS_LANG.ts" "$1" <<'PY'
import os, re, sys
import xml.etree.ElementTree as tree
path, text = sys.argv[1:]
names = set()
if os.path.exists(path):
    names = {m.findtext("translation") for m in tree.parse(path).iter("message") if m.findtext("source") == text} - {None, ""}
print("^(%s)$" % "|".join(sorted(re.escape(name) for name in names or {text})))
PY
}

# Park the pointer on the fixed spot of GF-REF, then let hover state settle (VS_HOVER_SETTLE seconds).
vs_park() {
  vs_pointer abs "$VS_PARK_X" "$VS_PARK_Y" >/dev/null
  vs_sleep "${VS_HOVER_SETTLE:-0.8}"
}

vs_nested_wayland() { cat "$VS_DEV/nested.wayland"; }

vs_nested_running() {
  dev_live_pid "$VS_DEV/nested.pid" >/dev/null
}

# Desktop fixture folder (never the owner's real desktop): fixed names, fixed content.
vs_fixtures() {
  local d=$VS_STATE/desktop
  mkdir -p "$d"
  if [[ ! -f $d/Notes.txt ]]; then
    printf 'Grassfield visual fixture\n' > "$d/Notes.txt"
    printf 'Quarterly report\n' > "$d/Report.md"
    printf 'x\n' > "$d/Archive.zip"
    mkdir -p "$d/Projects"
  fi
  # Files scenario folder.
  local f=$VS_FILES
  mkdir -p "$f/Documents" "$f/Pictures" "$f/Music"
  if [[ ! -f $f/readme.txt ]]; then
    printf 'hello\n' > "$f/readme.txt"
    printf 'a,b\n1,2\n' > "$f/table.csv"
    printf '#!/bin/sh\n' > "$f/script.sh"
  fi
  # Fixed mtimes: the Files list shows modification dates.
  touch -d "2026-10-01 12:00:00" "$f"/readme.txt "$f"/table.csv "$f"/script.sh "$f"/Documents "$f"/Pictures "$f"/Music
}

# Wait (at most 30 s) until the nested compositor has the reference output GF-REF; fail otherwise.
vs_wait_output() {
  local i
  for i in $(seq 1 60); do
    "$VS_ROOT/scripts/nestctl" monitors -j 2>/dev/null | jq -e --arg n "$VS_OUTPUT" 'any(.[]; .name == $n)' >/dev/null 2>&1 && return 0
    sleep 0.5
  done
  echo "visual: output $VS_OUTPUT did not appear in the nested compositor" >&2
  return 1
}

# Which monitor gets Space 1 depends on whether the nested window's output (WAYLAND-1) or the headless GF-REF is
# created first, which races with the load of the owner's session: the Spaces bar then reads "Desktop 1" in one run
# and "Desktop 2" in the next. The reference state is GF-REF on Space 2 (WAYLAND-1 on 1, as in a quiet session); any
# other assignment restarts the nested session (at most 4 starts).
vs_canonical_workspaces() {
  local lang=$1 n i ws
  for n in 1 2 3 4; do
    # Right after the start GF-REF may still show Space 1 for a few seconds before the assignment settles (seen
    # 2026-10-24: Space 1 at 2 s, Space 2 a few seconds later): poll up to 10 s before calling it the wrong state.
    for i in $(seq 1 20); do
      sleep 0.5
      ws=$("$VS_ROOT/scripts/nestctl" monitors -j 2>/dev/null | jq -r --arg n "$VS_OUTPUT" '.[] | select(.name == $n) | .activeWorkspace.id' 2>/dev/null || true)
      [[ $ws == 2 ]] && return 0
    done
    # The usual race: GF-REF came first and holds Space 1 while the nested window's output holds 2. Swapping the two
    # outputs' Spaces gives the reference state at once; a restart only re-runs the race.
    if [[ $ws == 1 ]]; then
      local other
      other=$("$VS_ROOT/scripts/nestctl" monitors -j 2>/dev/null | jq -r --arg n "$VS_OUTPUT" '.[] | select(.name != $n and .activeWorkspace.id == 2) | .name' 2>/dev/null | head -n 1)
      if [[ -n $other ]]; then
        "$VS_ROOT/scripts/nestctl" dispatch "hl.dsp.workspace.swap_monitors({ monitor1 = \"$VS_OUTPUT\", monitor2 = \"$other\" })" >/dev/null 2>&1 || true
        sleep 1
        ws=$("$VS_ROOT/scripts/nestctl" monitors -j 2>/dev/null | jq -r --arg n "$VS_OUTPUT" '.[] | select(.name == $n) | .activeWorkspace.id' 2>/dev/null || true)
        [[ $ws == 2 ]] && { echo "visual: $VS_OUTPUT had Space 1: swapped with $other" >&2; return 0; }
      fi
    fi
    echo "visual: $VS_OUTPUT is on Space '${ws:-?}', not 2: restarting the nested session ($n/4)" >&2
    "$VS_ROOT/scripts/dev/nested-down.sh" >/dev/null 2>&1 || true
    "$VS_ROOT/scripts/dev/nested-up.sh" --private-bus --lang "$lang" --desktop-dir "$VS_STATE/desktop" || return 1
    vs_wait_output || return 1
  done
  echo "visual: $VS_OUTPUT never got Space 2 in 4 nested starts" >&2
  return 1
}

# Make sure a nested session with the shell in language $1 (default $VS_LANG) is up. Idempotent.
vs_session() {
  local lang=${1:-$VS_LANG} cur=""
  vs_fixtures
  export GRASSFIELD_FIXED_TIME=$VS_FIXED_TIME
  export GRASSFIELD_VISUAL_FIXTURES=1  # fixed Wi-Fi/Bluetooth/user/battery (shell/services/VisualFixtures.qml, dev only)
  export LC_ALL=en_US.UTF-8
  export GRASSFIELD_DESKTOP_SCREEN=$VS_OUTPUT
  export GRASSFIELD_SEARCH_ROOT=$VS_FILES
  # Dev state/config of THIS worktree only (never the owner's): defaults, no notification history.
  rm -rf "$VS_DEV/state/"* "$VS_DEV/config/"* "$VS_DEV/isolated/visual" 2>/dev/null || true
  [[ -f $VS_STATE/session.lang ]] && cur=$(<"$VS_STATE/session.lang")
  if ! vs_nested_running; then
    "$VS_ROOT/scripts/dev/nested-up.sh" --private-bus --lang "$lang" --desktop-dir "$VS_STATE/desktop"
    # nested-up starts the shell at once, before the headless GF-REF output exists (Hyprland creates it from its start
    # callback): the shell then logs "Layershell screen does not correspond to a real screen" and the desktop icons and
    # the other GF-REF surfaces are missing. Wait for GF-REF, then (re)start the shell on it.
    vs_wait_output || return 1
    vs_canonical_workspaces "$lang" || return 1
    "$VS_ROOT/scripts/dev/shell-run.sh" --private-bus --lang "$lang" --desktop-dir "$VS_STATE/desktop"
    printf '%s\n' "$lang" > "$VS_STATE/session.lang"
  elif [[ -z ${VS_REUSE:-} || $cur != "$lang" ]] || ! vs_ipc lock status >/dev/null 2>&1; then
    # A fresh shell per scenario: no banner, popup or notification history leaks between scenarios.
    "$VS_ROOT/scripts/dev/shell-run.sh" --private-bus --lang "$lang" --desktop-dir "$VS_STATE/desktop"
    printf '%s\n' "$lang" > "$VS_STATE/session.lang"
  fi
  local i
  for i in $(seq 1 60); do
    vs_ipc lock status >/dev/null 2>&1 && break
    sleep 0.5
  done
  vs_ipc lock status >/dev/null 2>&1 || { echo "visual: shell did not come up (see .dev/shell.log)" >&2; return 1; }
  vs_wait_capabilities "$lang" || return 1
  local height
  read -r _ height _ <<<"$(vs_output)" || return 1
  VS_PARK_Y=$((height / 2))
  sleep 2
}

# The shell decides v1/v2 Overview, titlebars and the desktop focus policy from the plugin's capabilities, which arrive
# after the shell is up (hello reply). A capture taken before they arrive differs from one taken after, so wait for
# `capabilities status` = "ready present ..." when the plugin is loaded in the nested session; "ready degraded" is
# the expected state without it. A shell that settled degraded although the plugin is there keeps sending its hello
# (Capabilities.qml, slow retries) and is waited for; one that still has not seen the plugin after 30 s is restarted
# once.
vs_plugin_expected() {
  [[ -f ${GRASSFIELD_PLUGIN:-$VS_ROOT/compositor/build/grassfield-compositor.so} && -z ${GRASSFIELD_NO_PLUGIN:-} ]]
}

vs_wait_capabilities() {
  local lang=$1 i st="" attempt
  for attempt in 1 2; do
    for i in $(seq 1 60); do
      st=$(vs_ipc capabilities status 2>/dev/null || true)
      case $st in
        "ready present"*) return 0 ;;
        "ready degraded") vs_plugin_expected || return 0 ;;
      esac
      sleep 0.5
    done
    (( attempt == 1 )) || break
    "$VS_ROOT/scripts/dev/shell-run.sh" --private-bus --lang "$lang" --desktop-dir "$VS_STATE/desktop"
    for i in $(seq 1 60); do vs_ipc lock status >/dev/null 2>&1 && break; sleep 0.5; done
  done
  echo "visual: capabilities not ready (last status: ${st:-none}); the compositor plugin did not answer" >&2
  return 1
}

# Client processes started by scenarios, as "PID start-time" (killed by vs_reset; never anything else: a line counts
# only while the start time matches, and never a compositor or this script; scripts/dev/pidfile.sh).
vs_track() { printf '%s %s\n' "$1" "$(dev_start_time "$1" || echo none)" >> "$VS_STATE/pids"; }

vs_kill_clients() {
  [[ -f $VS_STATE/pids ]] || return 0
  local p s
  while read -r p s; do
    [[ $p =~ ^[0-9]+$ && $s =~ ^[0-9]+$ ]] || continue
    [[ $(dev_start_time "$p") == "$s" ]] || continue
    dev_may_signal "$p" && kill "$p" 2>/dev/null || true
  done < "$VS_STATE/pids"
  : > "$VS_STATE/pids"
  sleep 0.7
}

# Run a client on the nested compositor only (WAYLAND_DISPLAY = nested socket, private bus if recorded).
vs_spawn() {
  local sock bus=""
  sock=$(vs_nested_wayland)
  [[ -f $VS_DEV/bus.address ]] && bus=$(<"$VS_DEV/bus.address")
  # scripts/dev/isolated.sh: XDG_* and GRASSFIELD_*_HOME under .dev/ (config/state shared with the nested shell,
  # so an app shows the settings the shell wrote), never the owner's home.
  "$VS_ROOT/scripts/dev/isolated.sh" --name visual --config-home "$VS_DEV/config" --state-home "$VS_DEV/state" -- \
    env WAYLAND_DISPLAY="$sock" DBUS_SESSION_BUS_ADDRESS="${bus:-}" LC_ALL=en_US.UTF-8 \
    QT_QPA_PLATFORM=wayland QT_NO_XDG_DESKTOP_PORTAL=1 QML_IMPORT_PATH="$VS_ROOT/ui:$VS_DEV/build/qml" \
    GRASSFIELD_TRANSLATIONS_DIR="$VS_DEV/translations" GRASSFIELD_LANG="$(<"$VS_STATE/session.lang")" \
    HYPRLAND_INSTANCE_SIGNATURE="$(<"$VS_DEV/nested.instance")" "$@" >/dev/null 2>&1 </dev/null &
  vs_track "$!"
}

# dock.clickMinimizes in this tree's settings (.dev/config), which the shell follows live.
#   vs_click_min_get        prints true, false or unset (the key is absent: the default, true)
#   vs_click_min_set VALUE  true | false | unset; waits for the shell to follow
vs_click_min_get() {
  jq -r 'if (.dock | type) == "object" and (.dock | has("clickMinimizes")) then .dock.clickMinimizes else "unset" end' "$VS_DEV/config/grassfield.json" 2>/dev/null || echo unset
}
vs_click_min_set() {
  local cfg=$VS_DEV/config/grassfield.json
  if [[ $1 == unset ]]; then
    jq 'del(.dock.clickMinimizes)' "$cfg" > "$cfg.new" || return 1
  else
    jq --argjson v "$1" '.dock.clickMinimizes = $v' "$cfg" > "$cfg.new" || return 1
  fi
  mv "$cfg.new" "$cfg" && sleep 2
}

# Known state: no popups, no clients, the day's artwork (or VISUAL_PHASE), dark (or VISUAL_APPEARANCE), transparency 0.25, motion reduced, pointer parked on GF-REF.
vs_reset() {
  # VISUAL_APPEARANCE: the F1 audit (f1-audit.sh) captures the scenarios in the light appearance of the references.
  local appearance=${1:-${VISUAL_APPEARANCE:-dark}} transparency=${2:-0.25}
  vs_kill_clients
  # Files opens the windows of its last run when it is started without a place (ADR-0086): not those of the scenario before.
  rm -f "$VS_DEV/state/files-windows.json"
  vs_ipc menubar close >/dev/null || true
  vs_ipc search close >/dev/null || true
  vs_ipc apps close >/dev/null || true
  vs_ipc overview close >/dev/null || true
  vs_ipc dock unhover >/dev/null || true
  vs_wallpaper "" || true
  vs_ipc visual glyphs normal >/dev/null || true
  vs_ipc controlcenter appearance "$appearance" >/dev/null
  vs_ipc controlcenter transparency "$transparency" >/dev/null
  # VISUAL_REDUCE_TRANSPARENCY=1: the finish matrix's Reduce Transparency column (tests/visual/matrix.sh).
  vs_ipc controlcenter reduceTransparency "$([[ ${VISUAL_REDUCE_TRANSPARENCY:-0} == 1 ]] && echo true || echo false)" >/dev/null
  vs_ipc controlcenter reduceMotion true >/dev/null
  vs_phase "${VISUAL_PHASE:-day}" # after Reduce Motion: a phase comes in over twenty seconds without it
  vs_ipc notifications calm false >/dev/null || true
  vs_park
}

# vs_phase PHASE (dawn, day, evening, night): the artwork's. Without it the artwork, the bar's text over it and the Mist follow the
# hour of the run, not the frozen clock (GF-RQ-303).
vs_phase() {
  [[ $(vs_ipc wallpaper phase "$1" | tr -d '"[:space:]') == "$1" ]] || { echo "visual: the artwork's phase $1 was refused" >&2; return 1; }
  vs_must "the artwork of $1 at rest" vs_wallpaper_rests
}

# vs_mask_pixels X1,Y1,X2,Y2 SCALE: the capture's own pixels that cover that logical rectangle, whole ones.
vs_mask_pixels() {
  awk -v s="$2" -F, '{ printf "%d,%d %d,%d\n", int($1 * s), int($2 * s), int($3 * s + 0.999), int($4 * s + 0.999) }' <<<"$1"
}

# vs_capture NAME: GF-REF screenshot → $VS_SHOTS/NAME.<lang>.png
vs_capture() {
  local name=$1
  [[ -n ${VS_NOPARK:-} ]] || vs_park
  vs_sleep "${VS_SETTLE:-1}"
  # Park again immediately before the capture (a window mapping under the pointer or a focus change during the settle
  # can move the software cursor: files.fr differed by 84 px between two runs) and wait a few frames.
  [[ -n ${VS_NOPARK:-} ]] || { vs_pointer abs "$VS_PARK_X" "$VS_PARK_Y" >/dev/null; vs_sleep 0.2; }
  # A capture that fails must not leave the previous run's PNG to be compared as if it were new (shot.sh keeps the old file
  # when grim fails): delete both copies first and fail when the new one is not there.
  rm -f "$VS_DEV/shots/visual-$name.png" "$VS_SHOTS/$name.$VS_LANG.png"
  "$VS_ROOT/scripts/dev/shot.sh" "visual-$name" "$VS_OUTPUT" >/dev/null || true
  if [[ ! -s $VS_DEV/shots/visual-$name.png ]]; then
    echo "visual: capture $name failed (no screenshot of $VS_OUTPUT)" >&2
    return 1
  fi
  cp "$VS_DEV/shots/visual-$name.png" "$VS_SHOTS/$name.$VS_LANG.png"
  # VS_MASK="x1,y1,x2,y2 ...": black out what changes from one run to the next (a caret), in logical pixels.
  local r scale
  read -r _ _ scale <<<"$(vs_output)"
  for r in ${VS_MASK:-}; do
    magick "$VS_SHOTS/$name.$VS_LANG.png" -fill black -draw "rectangle $(vs_mask_pixels "$r" "$scale")" "$VS_SHOTS/$name.$VS_LANG.png"
  done
  echo "$VS_SHOTS/$name.$VS_LANG.png"
}

# vs_wallpaper PATH: cover the artwork with an image (dev IPC validates it: absolute .png/.jpg/.jpeg regular file
# under 64 MB) and wait for the outcome; "" restores the artwork. Fails with the refusal reason.
vs_wallpaper() {
  local r i
  r=$(vs_ipc wallpaper set "$1") || return 1
  if [[ $r == validating ]]; then
    for i in $(seq 1 40); do
      r=$(vs_ipc wallpaper status)
      [[ $r == validating ]] || break
      sleep 0.1
    done
  fi
  case $r in
    ok|applied) return 0 ;;
    *) echo "visual: wallpaper $1: $r" >&2; return 1 ;;
  esac
}

# Three test notifications on the private bus.
vs_notify() {
  local bus
  bus=$(<"$VS_DEV/bus.address")
  DBUS_SESSION_BUS_ADDRESS=$bus notify-send -a "Calendar" -t 0 "Design review" "Starts in 10 minutes in Room 4."
  DBUS_SESSION_BUS_ADDRESS=$bus notify-send -a "Mail" -t 0 "Anna Martin" "Are we still on for lunch tomorrow?"
  DBUS_SESSION_BUS_ADDRESS=$bus notify-send -a "Software Update" -t 0 "Updates available" "3 updates are ready to install."
}

# vs_crop_diff A B WxH+X+Y [FUZZ]: number of pixels that differ inside a crop of two captures (fuzz 6 %); ERR, not a number, when the
# comparison cannot be made (as vs_px_diff). Through files: ImageMagick 7.1.2 does not read a picture from a process substitution.
vs_crop_diff() {
  local d out rc=0
  d=$(mktemp -d "${TMPDIR:-/tmp}/vs-crop.XXXXXX")
  if magick "$1" -crop "$3" +repage "$d/a.png" && magick "$2" -crop "$3" +repage "$d/b.png"; then
    out=$(magick compare -metric AE -fuzz "${4:-6%}" "$d/a.png" "$d/b.png" null: 2>&1) || rc=$?
  else
    rc=2
  fi
  rm -rf "$d"
  if ((rc > 1)) || [[ ! ${out%% *} =~ ^[0-9]+([.][0-9]+)?([eE][+-]?[0-9]+)?$ ]]; then
    echo "vs_crop_diff: compare failed (exit $rc): ${out:-}" >&2
    echo ERR
    return 0
  fi
  awk -v n="${out%% *}" 'BEGIN { printf "%d\n", n + 0 }'
}

# vs_px_diff A B: number of pixels that differ between two captures (fuzz 2 %, absorbs antialiasing). When the comparison
# cannot be made (a file missing or empty, sizes that differ, compare failing) it prints ERR, not a number, and says why on
# stderr: every caller compares the result with test -ge / -lt, which then fails (status 2), so a broken capture is a FAIL and
# never a "no difference".
vs_px_diff() {
  local out rc=0
  if [[ ! -s ${1:-} || ! -s ${2:-} ]]; then
    echo "vs_px_diff: missing or empty capture: '${1:-}' '${2:-}'" >&2
    echo ERR
    return 0
  fi
  # (compare may pad a smaller image or fail, depending on the ImageMagick build: sizes must be equal)
  if [[ $(magick identify -format '%wx%h' "$1" 2>/dev/null) != "$(magick identify -format '%wx%h' "$2" 2>/dev/null)" ]]; then
    echo "vs_px_diff: captures differ in size or cannot be read: '$1' '$2'" >&2
    echo ERR
    return 0
  fi
  out=$(compare -metric AE -fuzz 2% "$1" "$2" null: 2>&1) || rc=$?
  if (( rc > 1 )) || [[ ! ${out%% *} =~ ^[0-9]+([.][0-9]+)?([eE][+-]?[0-9]+)?$ ]]; then
    echo "vs_px_diff: compare failed (exit $rc): $out" >&2
    echo ERR
    return 0
  fi
  awk -v n="${out%% *}" 'BEGIN { printf "%d\n", n + 0 }'
}

# vs_windows_over X,Y...: "class:title" of the mapped, not hidden windows on GF-REF that cover one of the output-pixel
# points (a click there would land on the window, not on the desktop). Read-only (nestctl clients/monitors).
vs_windows_over() {
  local mon pts
  mon=$("$VS_ROOT/scripts/nestctl" monitors -j | jq -c --arg n "$VS_OUTPUT" '.[] | select(.name == $n) | {id, x, y}')
  pts=$(printf '%s\n' "$@" | jq -R 'split(",") | map(tonumber)' | jq -cs .)
  "$VS_ROOT/scripts/nestctl" clients -j | jq -r --argjson m "$mon" --argjson p "$pts" '
    .[] | select(.mapped and (.hidden | not) and .monitor == $m.id and ((.workspace.name // "") | startswith("special") | not))
    | . as $w | select($p | any(. as $pt | ($pt[0] + $m.x) >= $w.at[0] and ($pt[0] + $m.x) < ($w.at[0] + $w.size[0]) and ($pt[1] + $m.y) >= $w.at[1] and ($pt[1] + $m.y) < ($w.at[1] + $w.size[1])))
    | "\(.class):\(.title)"'
}

# Number of client windows in the nested compositor (read-only query).
vs_client_count() { "$VS_ROOT/scripts/nestctl" clients -j | jq 'length'; }

# vs_wait_clients COUNT: at least that many, within 20 s, or VS_MUST when it is longer.
vs_wait_clients() {
  local want=$1 end=$((SECONDS + (${VS_MUST:-0} > 20 ? ${VS_MUST:-0} : 20)))
  while ((SECONDS < end)); do
    [[ $(vs_client_count) -ge $want ]] && { sleep 1; return 0; }
    sleep 0.5
  done
  echo "visual: expected $want windows, have $(vs_client_count)" >&2
  return 1
}

# vs_foot TITLE COLSxROWS: a foot window with the fixed configuration and fixed content.
vs_foot() {
  local title=$1 size=$2
  vs_spawn foot -c "$VS_HERE/fixtures/foot.ini" -T "$title" --window-size-chars "$size" \
    sh -c "printf '%s\\n' '$title' 'Grassfield visual fixture' '0123456789 abcdefghij ABCDEFGHIJ'; exec sleep 100000"
}
