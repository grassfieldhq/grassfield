#!/usr/bin/env bash
# The shell's menus, panels and dialogs that no other scenario opens, one after the other, each alone over the desktop. Captures:
# panel-KIND, KIND being the Overlay's (shell/services/PopupKinds.js).
# Not here, each for what it is about (tests/visual/test_scenarios.py holds this list to PopupKinds.js):
#   another scenario takes it: system app appfile controlcenter ongoing
#   what it says changes at each run (figures, the hour, a code made for the occasion): systemstats worldclock phoneCamera
#   it needs what this session does not have (a battery, a player, a share, a program that asks, an item that does not fit, a second
#   layout, a session to take up again, a window just placed): battery nowplaying agentusage screenshare inputuse stayawake statusmore
#   input tray appbridge sharePicker resume agentRequest notice josebeside dockstack tilingSuggest
#   the bar's keyboard mode, where nothing is drawn: barnav
source "$(dirname "$0")/../lib.sh"
source "$(dirname "$0")/../a11y-lib.sh"
trap a11y_stop EXIT
a11y_session
shell=$(vs_shell_pid)

while read -r kind open; do
  # shellcheck disable=SC2086  # an IPC call and its arguments
  vs_ipc $open >/dev/null
  vs_must "$kind" vs_popup_is "$kind"
  vs_capture "panel-$kind"
  vs_ipc menubar close >/dev/null
  vs_sleep 0.5
done <<LIST
volume menubar open volume $VS_OUTPUT
network menubar open network $VS_OUTPUT
jose menubar open jose $VS_OUTPUT
emoji emoji toggle
dock dock menu 0 $VS_OUTPUT
power menubar panel power $VS_OUTPUT
shortcuts menubar panel shortcuts $VS_OUTPUT
help menubar panel help $VS_OUTPUT
windowsets menubar panel windowsets $VS_OUTPUT
wirelessDisplay wirelessDisplay open
LIST

# With an app there: what is said of it, its window's menu, the apps to stop and the question before, a set to save, and the choice of a
# place, which comes when the pointer rests on the zoom button.
vs_spawn "$VS_DEV/build/grassfield-files" "$VS_FILES"
VS_MUST=${VS_MUST:-20} vs_must "Files" vs_window_pid org.grassfield.Files
files=$(vs_window_pid org.grassfield.Files)
vs_ipc menubar open app "$VS_OUTPUT"
about=$(vs_name 'About %1')
vs_point "$shell" 'menu item' "${about//%1/.+}" click
vs_must "About Files" vs_popup_is appabout
vs_capture panel-appabout
vs_ipc menubar close >/dev/null
vs_ipc menubar open appwindow "$VS_OUTPUT"
vs_must "the window's menu" vs_popup_is appwindow
vs_capture panel-appwindow
vs_ipc menubar close >/dev/null
vs_ipc menubar panel forcequit "$VS_OUTPUT"
vs_must "the apps to stop" vs_popup_is forcequit
vs_capture panel-forcequit
files_row=$(vs_name Files)
vs_point "$shell" 'list item' "${files_row%\$}" click # (its row can say more after its name)
vs_point "$shell" button "$(vs_name Stop)" click
vs_must "the question" vs_popup_is confirm
vs_capture panel-confirm
vs_ipc menubar close >/dev/null
vs_ipc menubar panel windowsetsave "$VS_OUTPUT"
vs_must "the set to save" vs_popup_is windowsetsave
vs_capture panel-windowsetsave
vs_ipc menubar close >/dev/null
vs_point "$files" button "$(vs_name Zoom)"
vs_must "the choice of a place" vs_popup_is tiling
VS_NOPARK=1 vs_capture panel-tiling
