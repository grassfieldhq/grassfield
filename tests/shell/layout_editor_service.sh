#!/usr/bin/env bash
# The Layout Editor and the active layouts (docs/specs/tiling.md TL37, TL38) under the real Quickshell, offscreen:
# tests/shell/layout_editor_service.d/harness.qml on a staged shell whose layouts module has a PanelWindow stand-in
# (tests/shell/panel_stub.d). A dev session with scratch state: no compositor, nothing reaches a real session. Prints PASS or FAIL;
# exits non-zero on failure.
exec "$(dirname "$0")/panel_stub.d/run.sh" layout_editor_service layouts
