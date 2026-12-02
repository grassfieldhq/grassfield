#!/usr/bin/env bash
# The real menu bar offscreen and its named desktop (cahier des charges § 6.4; docs/design-system.md section 12.5; ADR-0070):
# tests/shell/menubar_desktop.d/harness.qml on a staged shell whose menubar module has a PanelWindow stand-in and reads the
# shown desktop's label from the harness (TestDesk) instead of the compositor. Prints PASS or FAIL; exits non-zero on failure.
# The bars (MenuBar's Variants) are exposed to the harness as `barInstances`.
export STAGE_SED='s/Desktops\.shownLabelOn\(win\.outputName, Compositor\.topologyRevision\)/TestDesk.label/;s/^    property bool searchActive: false$/    readonly property var barInstances: bars.instances\n&/'
exec "$(dirname "$0")/panel_stub.d/run.sh" menubar_desktop menubar
