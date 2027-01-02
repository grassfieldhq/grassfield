#!/usr/bin/env bash
# The keyboard's rings of the shell are whole (docs/design-system.md section 11; VQ-075): the topics of Help, the chips of Apps and of
# Search, the cards, their x and the widgets of the Feed. Each view that clips leaves the ring its room; on the real surfaces offscreen:
# tests/shell/whole_rings.d/harness.qml on a staged shell whose windows are stand-ins (tests/shell/panel_stub.d). The apps' views are in
# tests/unit/tst_wholerings.qml and in each window's test. Prints PASS or FAIL; exits non-zero on failure.
# The seam: the window of Apps, which its scope keeps to itself.
export STAGE_SED='/^Scope \{$/,/^    PanelStub/s/^    required property var controller$/&\n    property alias window: win/'
exec "$(dirname "$0")/panel_stub.d/run.sh" whole_rings notifications apps search overlay
