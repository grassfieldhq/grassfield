#!/usr/bin/env bash
# The Layout Strip during a drag (docs/specs/tiling.md TL40) and the active layouts the plugin is told (TL39) under the real
# Quickshell, offscreen: tests/shell/layout_strip_service.d/harness.qml on a staged shell whose layouts module has a PanelWindow
# stand-in (tests/shell/panel_stub.d). A dev session with scratch state: no compositor, nothing reaches a real session. Prints PASS or
# FAIL; exits non-zero on failure.
exec "$(dirname "$0")/panel_stub.d/run.sh" layout_strip_service layouts
