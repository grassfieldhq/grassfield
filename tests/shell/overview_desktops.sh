#!/usr/bin/env bash
# The real Overview offscreen and its row of named desktops (cahier des charges § 6.4, R-7.7, R-8.3; ADR-0070):
# tests/shell/overview_desktops.d/harness.qml on a staged shell whose overview module has a PanelWindow stand-in and reads the
# active workspace's windows and the output's desktops from the harness (TestWins) instead of the compositor. Prints PASS or
# FAIL; exits non-zero on failure.
export STAGE_SED='s/Compositor\.windowsOn\(screenName, Compositor\.topologyRevision\)/TestWins.list/;s/Compositor\.spacesOn\(screenName, Compositor\.topologyRevision\)/TestWins.spaces/'
exec "$(dirname "$0")/panel_stub.d/run.sh" overview_desktops overview
