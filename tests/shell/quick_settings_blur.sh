#!/usr/bin/env bash
# The blur behind Quick Settings (VQ-063; cahier des charges R-5.2, R-7.3, R-7.7; docs/specs/controlcenter.md "Layout and motion"), on the
# real Overlay offscreen: tests/shell/quick_settings_blur.d/harness.qml on a staged shell whose overlay module has a PanelWindow
# stand-in (tests/shell/panel_stub.d). Prints PASS or FAIL; exits non-zero on failure.
exec "$(dirname "$0")/panel_stub.d/run.sh" quick_settings_blur overlay
