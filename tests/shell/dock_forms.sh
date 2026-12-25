#!/usr/bin/env bash
# The real Dock offscreen in its three forms (cahier des charges R-4.2.1 to R-4.2.6; lot 3 of ADR-0068): tests/shell/dock_forms.d/
# harness.qml on a staged shell whose dock module has a PanelWindow stand-in (tests/shell/panel_stub.d). The horizon line by
# default (no shelf drawn, the line along the Dock, the veil behind a hovered icon), the Mist shelf (drawn, the hovered icon
# lifted), open air (neither shelf nor line, the veil on hover; Q-58), the launching line, and nothing magnified under the
# pointer. The app tile it launches and removes is the Terminal's, pinned by default (its desktop entry: dock_forms.d/applications).
# Prints PASS or FAIL; exits non-zero on failure.
exec "$(dirname "$0")/panel_stub.d/run.sh" dock_forms dock
