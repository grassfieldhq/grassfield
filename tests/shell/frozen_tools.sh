#!/usr/bin/env bash
# The frozen screen and its tools offscreen (ADR-0066 A5, ADR-0079 section 3.2; docs/specs/capture-suite.md § 3.1):
# tests/shell/frozen_tools.d/harness.qml on a staged shell whose capture module has a PanelWindow stand-in, the helper's state and
# frames written by the harness. A tool opens on its frames, lets the helper go and stays; a screenshot's frozen screen takes its
# place, and any capture ends it before its picture; one nobody asked for is cancelled; the lock closes it and nothing opens under it. Prints PASS or FAIL; exits non-zero on
# failure.
exec "$(dirname "$0")/panel_stub.d/run.sh" frozen_tools capture
