#!/usr/bin/env bash
# The desktop's widgets (the day, the month, both on the frozen clock), and the capture toolbar over the desktop. Captures: widgets, capture-bar.
source "$(dirname "$0")/../lib.sh"
source "$(dirname "$0")/../a11y-lib.sh"
trap a11y_stop EXIT
a11y_session
vs_ipc widgets clearDesktop >/dev/null
vs_ipc widgets addDesktop clock medium "$VS_OUTPUT" >/dev/null
vs_ipc widgets addDesktop calendar medium "$VS_OUTPUT" >/dev/null
placed() { vs_ipc widgets status "$VS_OUTPUT" | jq -e 'length == 2'; }
vs_must "two widgets" placed
VS_SETTLE=2 vs_capture widgets
vs_ipc widgets clearDesktop >/dev/null
vs_ipc capture open
vs_must "the capture toolbar" a11y_find "$(vs_shell_pid)" 'tool bar' "$(vs_name Capture)" --wait 0
vs_capture capture-bar
vs_ipc capture close
