#!/usr/bin/env bash
# The real menu bar offscreen, walked by the keyboard (R-8.3; the UI audit of 2026-12-09, T6 and lot E; docs/specs/menubar.md
# 2a): tests/shell/menubar_keyboard.d/harness.qml on a staged shell whose menubar module has a PanelWindow stand-in and reads the
# shown desktop's label from the harness (TestDesk). One cycle reaches every item of the bar (titles, the named desktop, the
# status items, Search, the clock) with the focus ring, Return opens a menu or acts, Left/Right from an open menu go on, Esc
# leaves. Prints PASS or FAIL; exits non-zero on failure. The bars (MenuBar's Variants) are exposed as `barInstances`.
export STAGE_SED='s/Desktops\.shownLabelOn\(win\.outputName, Compositor\.topologyRevision\)/TestDesk.label/;s/^    property bool searchActive: false$/    readonly property var barInstances: bars.instances\n&/'
exec "$(dirname "$0")/panel_stub.d/run.sh" menubar_keyboard menubar
