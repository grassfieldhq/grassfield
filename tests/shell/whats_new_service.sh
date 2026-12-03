#!/usr/bin/env bash
# What's New (cahier des charges section 6.11; docs/specs/updates.md U40) under the real Quickshell, offscreen:
# tests/shell/whats_new_service.d/harness.qml on a staged shell whose whatsnew module has a PanelWindow stand-in
# (tests/shell/panel_stub.d). Due but not over the lock; up once unlocked and settled; Continue presents it, the window goes and
# whats-new.json (0600) records the version; a shell started again shows nothing. A dev session with scratch state: no checker
# runs, nothing reaches pacman, a network or a real shell. Prints PASS or FAIL; exits non-zero on failure.
exec "$(dirname "$0")/panel_stub.d/run.sh" whats_new_service whatsnew
