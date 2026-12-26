#!/usr/bin/env bash
# A phone's call in the real menu bar and its popover (ADR-0093 lot C3, docs/specs/connect.md CN-12): tests/shell/menubar_call.d/harness.qml on
# a staged shell whose menubar module has a PanelWindow stand-in. Calls come as Grassfield Connect's lines do (Connect.activity). Prints PASS
# or FAIL; exits non-zero on failure. Seams: the bars (MenuBar's Variants) as `barInstances`, and what Connect is asked as `acts`.
export STAGE_SED='s/^    property bool searchActive: false$/    readonly property var barInstances: bars.instances\n&/
s/^    function act\(id: string, action: string\): void \{$/    property var acts: []\n&\n        root.acts = root.acts.concat([action]);/'
exec "$(dirname "$0")/panel_stub.d/run.sh" menubar_call menubar services
