#!/usr/bin/env bash
# Grassfield Terminal's compositor rules (ADR-0078, docs/specs/terminal.md TM5, TM29), offline: the drop-down terminal's place, the names the
# app and the configuration share, and the default terminal's file. What the rules do on screen is checked in a nested session
# (NOT VERIFIED here).
set -uo pipefail

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
fails=0
check() { if [[ $2 == 0 ]]; then echo "PASS $1"; else echo "FAIL $1"; fails=1; fi; }
placement=$root/config/hypr/grassfield/placement.lua
window=$root/apps/terminal/qml/TerminalWindow.qml

grep -qF 'gfChromeRole: root.dropDown ? "terminal-dropdown-" + root.manager.settings["dropDown.height"] : "terminal"' "$window"
check "the window's tag is terminal, or terminal-dropdown-<percent>" $?
grep -qF 'match("^terminal%-dropdown%-(%d%d?%d?)$")' "$placement" && grep -qF 'window.class ~= "org.grassfield.Terminal"' "$placement"
check "placement.lua reads that tag, from the Terminal's app id only" $?
grep -qF 'gfChromeRole: "terminal-settings"' "$root/apps/terminal/qml/SettingsWindow.qml" && [[ $(grep -cF '^terminal(-settings)?$' "$root/config/hypr/grassfield/windows.lua") == 2 ]]
check "its settings window has a tag of its own, which both rules read" $?
grep -qF '"grassfield-session-end.lock"' "$root/packaging/bin/grassfield-session-end" && grep -qF '/grassfield-session-end.lock"' "$root/apps/terminal/src/terminalapp.cpp"
check "the app looks at the lock that grassfield-session-end takes" $?
# No rule raises a window on the strength of a name its client chose (ADR-0051 D-6).
if grep -v '^ *--' "$root/config/hypr/grassfield/windows.lua" | grep -i 'terminal' | grep -Eq 'pin|above|stay_focused|zindex|order'; then
  check "no rule pins or raises a window that says it is the Terminal" 1
else
  check "no rule pins or raises a window that says it is the Terminal" 0
fi
grep -qF 'bind("SUPER + ALT + RETURN", "Show or hide the drop-down terminal", hl.dsp.exec_cmd(drop_down))' "$root/config/hypr/grassfield/bindings.lua"
check "Super+Alt+Return shows the drop-down terminal" $?
[[ $(<"$root/apps/terminal/grassfield-xdg-terminals.list") == *org.grassfield.Terminal.desktop* && -f $root/apps/terminal/org.grassfield.Terminal.desktop ]]
check "the session's default terminal is the Terminal's desktop entry" $?
if command -v xdg-terminal-exec >/dev/null; then
  tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/terminal-rules.XXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  mkdir -p "$tmp"/{home,config,bin,data/applications,data/xdg-terminal-exec,vendor/xdg-terminal-exec}
  cp "$root/apps/terminal/org.grassfield.Terminal.desktop" "$tmp/data/applications/"
  cp "$root/apps/terminal/grassfield-xdg-terminals.list" "$tmp/data/xdg-terminal-exec/"
  printf '#!/bin/sh\n' | tee "$tmp/bin/grassfield-terminal" >"$tmp/bin/other-terminal"
  chmod +x "$tmp"/bin/*
  printf '[Desktop Entry]\nType=Application\nName=Other\nExec=other-terminal\nCategories=System;TerminalEmulator;\n' >"$tmp/data/applications/other.desktop"
  printf 'other.desktop\n' >"$tmp/vendor/xdg-terminal-exec/hyprland-xdg-terminals.list" # as Omarchy's
  id() { env -i HOME="$tmp/home" PATH="$tmp/bin:$PATH" XDG_CONFIG_HOME="$tmp/config" XDG_CONFIG_DIRS="$tmp/none" XDG_CACHE_HOME="$tmp/cache" \
    XDG_DATA_HOME="$tmp/none" XDG_DATA_DIRS="$tmp/data:$tmp/vendor" XDG_CURRENT_DESKTOP="$1" xdg-terminal-exec --print-id; }
  [[ $(id Grassfield:Hyprland) == org.grassfield.Terminal.desktop ]]
  check "xdg-terminal-exec opens it in the Grassfield session" $?
  [[ $(id Hyprland) == other.desktop ]]
  check "the Omarchy session keeps its own" $?
  printf 'other.desktop\n' >"$tmp/config/xdg-terminals.list"
  [[ $(id Grassfield:Hyprland) == other.desktop ]]
  check "a terminal the person chose stays theirs" $?
else
  echo "SKIP xdg-terminal-exec: not installed"
fi
if command -v lua >/dev/null; then
  lua "$root/tests/shell/lua/dropdown_harness.lua" "$placement"
  check "the drop-down terminal opens where it should" $?
else
  echo "SKIP the drop-down terminal's place (no lua interpreter)"
fi
exit $fails
