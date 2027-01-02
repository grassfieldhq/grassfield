#!/usr/bin/env bash
# What covers the whole display: the Layout Editor, the screen saver, and the cover of a session that ends. Captures: layout-editor,
# saver, exit-cover. The pointer stays where it is for the last two: a motion ends the saver.
source "$(dirname "$0")/../lib.sh"
source "$(dirname "$0")/../a11y-lib.sh"
trap a11y_stop EXIT
a11y_session
shell=$(vs_shell_pid)
can_edit() { [[ $(vs_ipc layouts edit | tr -d '"[:space:]') == ok ]]; }
vs_must "the compositor plugin, which takes the person's layouts" can_edit
vs_must "the Layout Editor" a11y_find "$shell" '.*' "$(vs_name 'Layout Editor')" --wait 0
VS_SETTLE=2 vs_capture layout-editor
# Pressed, not clicked: the editor's surface starts under the menu bar (vs_control), and a click that missed left it open behind the rest.
a11y_find "$shell" button "$(vs_name Cancel)" --press >/dev/null
left() { ! a11y_find "$shell" '.*' "$(vs_name 'Layout Editor')" --wait 0; }
vs_must "the Layout Editor gone" left
vs_ipc saver devShow
saver() { vs_ipc saver status | jq -e '.shown'; }
vs_must "the screen saver" saver
VS_NOPARK=1 VS_SETTLE=3 vs_capture saver
# The pointer's first motion ends it: it stood over the cover in the next picture.
vs_pointer abs $((VS_PARK_X + 40)) $((VS_PARK_Y + 40)) >/dev/null
gone() { vs_ipc saver status | jq -e '.shown | not'; }
vs_must "the screen saver gone" gone
vs_park
covered() { [[ $(vs_ipc session state | tr -d '"[:space:]') == shown ]]; }
# It lifts by itself (session.exitCoverHoldMs): a picture that took longer is of the desktop, and is taken again.
for try in 1 2 3; do
  vs_ipc session cover
  vs_must "the cover" covered
  VS_NOPARK=1 VS_SETTLE=2 vs_capture exit-cover
  covered && break
  rm -f "$VS_SHOTS/exit-cover.$VS_LANG.png"
  [[ $try != 3 ]] || { echo "visual: not shown: the cover, gone each time before its picture was taken" >&2; exit 1; }
done
vs_ipc session lift
