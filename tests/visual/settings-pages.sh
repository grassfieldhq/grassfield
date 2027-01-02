#!/usr/bin/env bash
# Every page of Settings, each in its own capture ($VS_SHOTS/settings-SECTION.<lang>.png): the list of the accessibility inventory
# (a11y-surfaces.txt), which says each page's heading. Not one of run.sh's scenarios: these pages show the computer's own displays, printers,
# disks and date, so no run is compared with another.
# Usage (bare command, nested session only): tests/visual/settings-pages.sh [SECTION...]   VISUAL_LANG=fr, VISUAL_APPEARANCE=light
# Ends with 1 when a page did not show (the page of what this computer does not have, a battery, is told apart).
source "$(dirname "$0")/lib.sh"
source "$(dirname "$0")/a11y-lib.sh"
trap 'a11y_stop; vs_kill_clients' EXIT
a11y_session
page() { a11y_find "$(vs_window_pid org.grassfield.Settings)" heading "$1" --wait 0; }
missing=()
while IFS='|' read -r kind _ section expected needs; do
  [[ $kind == settings* ]] || continue
  section=${section// /}
  (($# == 0)) || [[ " $* " == *" $section "* ]] || continue
  heading=${expected#*\"}
  # A page that is asked for shows in the window that is there.
  vs_spawn "$VS_DEV/build/grassfield-settings" "--section=$section"
  if VS_MUST=${VS_MUST:-20} vs_must "the page $section" page "$(vs_name "${heading%\"*}")"; then
    vs_capture "settings-$section"
  elif [[ -n ${needs// /} ]]; then
    echo "settings-pages: $section needs$needs"
  else
    missing+=("$section")
  fi
done <"$VS_HERE/a11y-surfaces.txt"
((${#missing[@]} == 0)) || { echo "settings-pages: not shown: ${missing[*]}" >&2; exit 1; }
