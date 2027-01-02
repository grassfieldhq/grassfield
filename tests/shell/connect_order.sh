#!/usr/bin/env bash
# The devices of Quick Settings' Connect section keep their order while the keyboard is on them, as under the pointer (VQ-068; cahier des
# charges R-8.3; docs/specs/controlcenter.md): tests/shell/connect_order.d/harness.qml on a staged shell (tests/shell/panel_stub.d).
# Prints PASS or FAIL; exits non-zero on failure.
exec "$(dirname "$0")/panel_stub.d/run.sh" connect_order overlay
