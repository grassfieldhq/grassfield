#!/usr/bin/env bash
# The notice of a desktop that stopped after repeated failures (docs/specs/security.md), by its look of the dev session: nothing is stopped.
source "$(dirname "$0")/../lib.sh"
vs_session
vs_reset
trap 'vs_ipc safemode devSet false >/dev/null 2>&1 || true' EXIT
vs_ipc safemode devSet true
notice() { vs_ipc safemode status | jq -e '.shown and .notice'; }
VS_MUST=${VS_MUST:-30} vs_must "the notice" notice
vs_capture safe-mode
