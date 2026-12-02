#!/usr/bin/env bash
# Dock (horizon line) with the hover veil, pointer fixed over the second icon.
source "$(dirname "$0")/../lib.sh"
vs_session
vs_reset
vs_ipc dock form horizon
vs_ipc dock hover 927
vs_capture dock
