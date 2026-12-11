#!/usr/bin/env bash
# Control Center opened twice (rc13, finding D): the brightness and volume tile is there on the second opening too. Run it in
# light and dark (VISUAL_APPEARANCE=light|dark), with Reduce Motion on (default) or off (VISUAL_MOTION=full).
# Captures: controlcenter-reopen-1 and controlcenter-reopen-2; the logic is pinned by tests/shell/quick_feed.
source "$(dirname "$0")/../lib.sh"
vs_session
vs_reset
[[ ${VISUAL_MOTION:-reduced} == full ]] && vs_ipc controlcenter reduceMotion false >/dev/null
vs_ipc menubar open controlcenter GF-REF
vs_capture controlcenter-reopen-1
vs_ipc menubar close >/dev/null
vs_sleep 1
vs_ipc menubar open controlcenter GF-REF
vs_capture controlcenter-reopen-2
vs_ipc menubar close >/dev/null
