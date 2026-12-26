#!/usr/bin/env bash
# Grassfield Connect's link in the shell (ADR-0093, docs/specs/connect.md): the REAL Connect, Clipboard, MenuBridge and Quick Settings of
# the shell against tests/shell/connect_link.d/run.py, which stands for grassfield-connect (its socket and the file beside it) and
# for the clipboard helper (fake-helper). The scenario is tests/shell/connect_link.d/link.qml. A dev session under `env -i`, every
# directory under a mktemp -d; nothing touches a clipboard, a compositor or a device.
# Plain shell test: prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
exec python3 -I tests/shell/connect_link.d/run.py
