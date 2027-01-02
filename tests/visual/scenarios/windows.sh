#!/usr/bin/env bash
# The windows of the apps that no other scenario opens, each alone over the desktop, as they are the first time: Connect off, no
# catalogue, no password kept. Captures: window-NAME. Not here: Activity, whose figures change at each run.
source "$(dirname "$0")/../lib.sh"
source "$(dirname "$0")/../a11y-lib.sh"
trap a11y_stop EXIT
a11y_session
picture=$VS_ROOT/branding/brandkit-proposal/assets/lockup-stacked-white.png

# GF_TEST_BUS_DIR: where the nested private bus has its socket (scripts/dev/shell-run.sh); a session's own bus is never there.
# NAME | the window's class | what says that it is there: role | name | the program and its arguments
while IFS='|' read -r name class role text program; do
  read -ra command <<<"$program"
  vs_spawn env GF_TEST_BUS=1 GF_TEST_BUS_DIR=/tmp "$VS_DEV/build/${command[0]}" "${command[@]:1}"
  vs_wait_clients 1
  there() { a11y_find "$(vs_window_pid "$class")" "$role" "$(vs_name "$text")" --wait 0; }
  VS_MUST=${VS_MUST:-20} vs_must "$name" there
  VS_SETTLE=2 vs_capture "window-$name"
  vs_kill_clients
done <<LIST
memos|org.grassfield.Memos|button|Close|grassfield-memos
messages|org.grassfield.Messages|button|Connect Settings…|grassfield-messages
phone|org.grassfield.Phone|button|Connect Settings…|grassfield-phone
passwords|org.grassfield.Passwords|label|No passwords yet|grassfield-passwords
store|org.grassfield.Store|button|Close|grassfield-store
terminal|org.grassfield.Terminal|button|Close|grassfield-terminal
viewer|org.grassfield.Preview|button|Close|grassfield-preview $VS_FILES/readme.txt
screenshot|org.grassfield.Screenshot|button|Close|grassfield-screenshot $picture
about|org.grassfield.Settings|button|Close|grassfield-settings --about
LIST
