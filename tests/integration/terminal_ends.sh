#!/usr/bin/env bash
# The end of Grassfield Terminal (docs/specs/terminal.md TM6, ADR-0078 section 10), with the real app and real shells, no display (Qt's
# offscreen platform) and a session bus of its own: a signal ends it whatever runs in its panes, and what was open is kept; the
# drop-down terminal's last pane takes the app with it.
#
#   tests/integration/terminal_ends.sh
#   Needs the app built by apps/terminal/build-direct.sh (.dev/build/grassfield-terminal), or GRASSFIELD_TERMINAL_BIN; SKIP without
#   it, dbus-run-session or gdbus.
set -uo pipefail

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
app=${GRASSFIELD_TERMINAL_BIN:-$root/.dev/build/grassfield-terminal}
if [[ ${1:-} != --inside ]]; then
  [[ -x $app ]] || { echo "SKIP: terminal_ends: the app is not built (apps/terminal/build-direct.sh)"; exit 0; }
  for tool in dbus-run-session gdbus; do
    command -v "$tool" >/dev/null || { echo "SKIP: terminal_ends: no $tool"; exit 0; }
  done
  name=terminal-ends-$$
  trap 'rm -rf "$root/.dev/isolated/$name"' EXIT
  QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QML_IMPORT_PATH=$root/ui GRASSFIELD_TERMINAL_QML=$root/apps/terminal/qml SHELL=/bin/bash GRASSFIELD_TERMINAL_BIN=$app \
    dbus-run-session -- "$root/scripts/dev/isolated.sh" --name "$name" bash "$0" --inside
  exit
fi

fails=0
check() { if [[ $2 == 0 ]]; then echo "PASS: $1"; else echo "FAIL: $1"; fails=1; [[ ! -s ${log:-} ]] || tail -5 "$log"; fi; }
export HOME=$XDG_STATE_HOME/home
mkdir -p "$HOME"
rc=$HOME/.bashrc
log=$XDG_STATE_HOME/log

# wait_for SECONDS COMMAND…
wait_for() {
  local tries=$(($1 * 10))
  shift
  until "$@"; do ((tries-- > 0)) || return 1; sleep 0.1; done
}
gone() { ! kill -0 "$1" 2>/dev/null; }
# Its exit status, within 5 s; 99 when it is still there (it is killed then).
status_of() {
  wait_for 5 gone "$1" || { kill -KILL "$1"; wait "$1" 2>/dev/null; return 99; }
  wait "$1"
}
bus_name() { gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.ListNames | grep -o "org\.grassfield\.Terminal[A-Za-z0-9.]*" | head -1; }
has_name() { [[ -n $(bus_name) ]]; }
kept() { grep -rlq '"tree"' "$GRASSFIELD_STATE_HOME" 2>/dev/null; }

# A program in the pane: on its own, the app would ask before it stops it.
# (From the prompt: bash gives a command a job of its own only once its start-up files are read.)
echo "PROMPT_COMMAND='[ -e \"\$HOME/runs\" ] || { : >\"\$HOME/runs\"; sleep 300; }'" >"$rc"
"$app" >"$log" 2>&1 &
pid=$!
wait_for 20 test -e "$HOME/runs"
check "a shell started in the pane" $?
sleep 0.5
kill -TERM "$pid"
status_of "$pid"
check "SIGTERM ends the app while a program runs in it, with status 0" $?
kept
check "the window comes back at the next launch" $?

# The drop-down terminal, opened then hidden: a window that refuses to close.
rm -f "$HOME/runs"
echo ': >"$HOME/runs"' >"$rc"
"$app" --drop-down >"$log" 2>&1 &
pid=$!
wait_for 20 test -e "$HOME/runs" && wait_for 5 has_name
gdbus call --session --dest "$(bus_name)" --object-path /org/grassfield/Terminal --method org.grassfield.Terminal.ToggleDropDown "" >/dev/null
check "the drop-down terminal answers on the session bus" $?
sleep 0.5
kill -TERM "$pid"
status_of "$pid"
check "SIGTERM ends the app with a drop-down terminal" $?

# Its shell ends: nothing is left, so nothing stays behind.
echo 'sleep 1; exit 0' >"$rc"
"$app" --drop-down >"$log" 2>&1 &
pid=$!
sleep 1.5
status_of "$pid"
check "the app leaves with the last pane of the drop-down terminal" $?
exit "$fails"
