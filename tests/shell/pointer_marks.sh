#!/usr/bin/env bash
# The pointer's marks offscreen (ADR-0066 A11, ADR-0079 section 5; docs/specs/capture-suite.md § 3.4):
# tests/shell/pointer_marks.d/harness.qml on a staged shell whose osd module has a PanelWindow stand-in. The plugin's capability, its
# events and the recording are the harness's: a click marks the display it is on, the surface is mapped only while a mark shows,
# nothing is asked of the plugin nor shown when no setting asks, and the lock ends it at once. Prints PASS or FAIL; exits non-zero on
# failure.
export STAGE_SED='s/^    model: Screens\.list$/&\n    readonly property var windows: root.instances/'
# The harness's Hyprland listens in a short path of its own: a socket's path has 107 characters at most, and the runner's folder may be long.
sock=$(mktemp -d /tmp/gfpm.XXXXXX)
trap 'rm -rf "$sock"' EXIT
export GF_HARNESS_SOCKET=$sock/hypr
"$(dirname "$0")/panel_stub.d/run.sh" pointer_marks osd
