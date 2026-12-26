#!/usr/bin/env bash
# Mise en place (docs/specs/window-tools.md § 3) under the real Quickshell, offscreen: tests/shell/window_sets_service.d/harness.qml on a staged
# shell whose service services/WindowSets reads the windows, the desktops, the displays and the apps from the harness (services/TestDesk.qml)
# instead of the compositor, and waits 0.6 s for an app. The two sheets are the shipped ones. A dev session with scratch state: no
# compositor, no app started. Prints PASS or FAIL; exits non-zero on failure.
export STAGE_SED='/^\/\/ Mise en place \(cahier/,$ {
s/(Compositor|Screens|MainDisplay|Layouts)\./TestDesk./g
s/target: Compositor$/target: TestDesk/
s/Apps\.(lookup|launch|nameFor)/TestDesk.\1/g
s/TilingLink\.tiles/TestDesk.tiles/g
s/Tokens\.windowSetAppWait/600/
}'
exec "$(dirname "$0")/panel_stub.d/run.sh" window_sets_service services
