#!/usr/bin/env bash
# Live Miniature (docs/specs/window-tools.md § 2) under the real Quickshell, offscreen: tests/shell/miniature_service.d/harness.qml on a
# staged shell whose miniature module has a PanelWindow stand-in (tests/shell/panel_stub.d). A dev session with scratch state: no
# compositor, so no picture either; nothing reaches a real session. Prints PASS or FAIL; exits non-zero on failure.
exec "$(dirname "$0")/panel_stub.d/run.sh" miniature_service miniature
