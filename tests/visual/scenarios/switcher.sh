#!/usr/bin/env bash
# The app switcher over two windows, the second app chosen.
source "$(dirname "$0")/../lib.sh"
vs_session
vs_reset
vs_foot 'Terminal' 60x16
vs_wait_clients 1
vs_spawn "$VS_DEV/build/grassfield-files" "$VS_FILES"
vs_wait_clients 2
trap 'vs_ipc switcher cancel >/dev/null 2>&1 || true' EXIT
# As the key does, which is never let go here.
vs_ipc switcher next ""
chosen() { vs_ipc switcher status | jq -e '.surfaceUp and .selected == 1 and (.apps | length) == 2'; }
vs_must "the switcher on its second app" chosen
vs_capture switcher
