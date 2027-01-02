#!/usr/bin/env bash
# The real menu bar offscreen on two displays (docs/specs/menubar.md 6): tests/shell/menubar_displays.d/harness.qml on a staged shell
# whose menubar module has a PanelWindow stand-in. Each display has its bar; the Search item is lit on the display where Search is open,
# and on that one only (visual audit of January 2027, VQ-053). Prints PASS or FAIL; exits non-zero on failure.
# The bars (MenuBar's Variants) are exposed to the harness as `barInstances`; offscreen, a window does not go to the display it asks for,
# so each bar's display is the one it is made for.
export STAGE_SED='s/^    property bool searchActive: false$/    readonly property var barInstances: bars.instances\n&/;s/win\.screen \? win\.screen\.name : ""/modelData.name/' STAGE_SCREENS=2
exec "$(dirname "$0")/panel_stub.d/run.sh" menubar_displays menubar
