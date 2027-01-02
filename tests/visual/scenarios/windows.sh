#!/usr/bin/env bash
# The windows of the apps that no other scenario opens, each alone over the desktop, as they are the first time: Connect off, no
# catalogue. Captures: window-NAME. Not here: Activity, whose figures change at each run, and Passwords, which Hyprland draws black
# in every capture (config/hypr/grassfield/privacy.lua).
source "$(dirname "$0")/../lib.sh"
source "$(dirname "$0")/../a11y-lib.sh"
trap a11y_stop EXIT
a11y_session
picture=$VS_ROOT/branding/brandkit-proposal/assets/lockup-stacked-white.png

# NAME | the window's class | what says that it is there: role | name | the program and its arguments
while IFS='|' read -r name class role text program; do
  read -ra command <<<"$program"
  vs_spawn "$VS_DEV/build/${command[0]}" "${command[@]:1}"
  vs_wait_clients 1
  there() { a11y_find "$(vs_window_pid "$class")" "$role" "$(vs_name "$text")" --wait 0; }
  VS_MUST=${VS_MUST:-20} vs_must "$name" there
  # The Store reads its lists first, and says so once that lasts.
  loaded() { sleep 1; ! a11y_find "$(vs_window_pid "$class")" '.*' "$(vs_name 'Loading apps…')" --wait 0; }
  VS_MUST=${VS_MUST:-60} vs_must "$name, loaded" loaded
  VS_SETTLE=2 vs_capture "window-$name"
  vs_kill_clients
done <<LIST
memos|org.grassfield.Memos|button|Close|grassfield-memos
messages|org.grassfield.Messages|button|Connect Settings…|grassfield-messages
phone|org.grassfield.Phone|button|Connect Settings…|grassfield-phone
store|org.grassfield.Store|button|Close|grassfield-store
terminal|org.grassfield.Terminal|button|Close|grassfield-terminal
viewer|org.grassfield.Preview|button|Close|grassfield-preview $VS_FILES/readme.txt
screenshot|org.grassfield.Screenshot|button|Close|grassfield-screenshot $picture
about|org.grassfield.Settings|button|Close|grassfield-settings --about
LIST
