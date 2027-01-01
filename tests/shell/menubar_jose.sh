#!/usr/bin/env bash
# José's symbol in the real menu bar, offscreen (owner decisions Q-181 and Q-195, ADR-0128; docs/specs/menubar.md, docs/specs/jose.md section 1): tests/shell/menubar_jose.d/harness.qml on a staged shell whose
# menubar module has a PanelWindow stand-in, and where the harness sets José's `phase` itself (tests/shell/search_ask.sh is what makes it change). At rest the symbol alone, as wide as a status glyph; the
# horizon line under it while an answer is awaited; the words beside it once one is ready. Assistive technologies hear her name and the state each time. A file held over the symbol fills the line, then opens her panel; one dropped there is given to her, two are refused. Prints PASS or FAIL; exits non-zero on failure.
export STAGE_SED='s/readonly property string phase: Logic\.phase\(root\.waiting, root\.unseen\)/property string phase: ""/;s/^    property bool searchActive: false$/    readonly property var barInstances: bars.instances\n&/'
# A reader of files that says nothing: what is given is taken, and that is all this test looks at.
export GRASSFIELD_DOCUMENT_TEXT=/usr/bin/true
exec "$(dirname "$0")/panel_stub.d/run.sh" menubar_jose menubar jose
