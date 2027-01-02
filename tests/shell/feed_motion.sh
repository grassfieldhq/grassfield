#!/usr/bin/env bash
# How the cards of the Feed leave, come and make room (VQ-066; cahier des charges R-4.8.5, R-7.3; docs/specs/notifications.md "Clear
# model"), on the real Feed offscreen: tests/shell/feed_motion.d/harness.qml on a staged shell whose notifications module has a
# PanelWindow stand-in (tests/shell/panel_stub.d). Prints PASS or FAIL; exits non-zero on failure.
exec "$(dirname "$0")/panel_stub.d/run.sh" feed_motion notifications
