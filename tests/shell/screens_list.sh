#!/usr/bin/env bash
# The UI process builds its per-screen surfaces on qs.lib's Screens.list, never on Quickshell.screens (audit 2026-11-30, 2.4):
# once every output is gone QtWayland adds a placeholder screen with no name and no size, and a surface built on it has no
# screen (the menu bar logged "Cannot read property 'name' of null"). Static (data layer): no file of shell/ but
# shell/lib/Screens.qml names Quickshell.screens, the security process excepted (its modules import no qs.lib; the lock's
# surfaces are Quickshell's own). The behaviour of the filter is tests/shell/screens_list/shell.qml.
# Expected: "screens_list: PASS". Exit 0 PASS, 1 FAIL.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
# Files of other lanes of the 2026-11-30 audit fixes that still read Quickshell.screens for output names (not a per-screen
# Variants); each moves to Screens.names in its own lane, and its line here goes with it.
pending=(':(exclude)shell/services/Brightness.qml' ':(exclude)shell/launchpad/AppsController.qml')
hits=$(git -C "$root" grep -nF 'Quickshell.screens' -- shell ':(exclude)shell/lib/Screens.qml' ':(exclude)shell/security' "${pending[@]}")
if [[ -n $hits ]]; then
  echo "FAIL: Quickshell.screens is read; use Screens.list or Screens.names (shell/lib/Screens.qml):"
  echo "$hits"
  exit 1
fi
# Every Variants over the screens takes the filtered list.
bad=$(git -C "$root" grep -nE 'model:[[:space:]]*Quickshell\.screens' -- shell ':(exclude)shell/security')
if [[ -n $bad ]]; then
  echo "FAIL: a per-screen Variants reads Quickshell.screens:"
  echo "$bad"
  exit 1
fi
echo "screens_list: PASS"
