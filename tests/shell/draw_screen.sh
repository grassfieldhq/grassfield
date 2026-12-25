#!/usr/bin/env bash
# Draw on Screen offscreen (ADR-0079 section 5; docs/specs/capture-suite.md § 3.5): tests/shell/draw_screen.d/harness.qml on a staged
# shell whose capture module has a PanelWindow stand-in, with the real drawing module, the pointer's and the keys' events, and the
# helper's state and frames written by the harness. A drag draws, the keys choose the tool and undo, a picture is taken only once the
# bar is off the screen, the screen freezes under the drawing and comes back live, Esc erases and leaves, and the lock and a security
# sheet close it. Prints PASS or FAIL; exits non-zero on failure.
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
"$root/ui/drawing/build-direct.sh" >/dev/null || { echo "FAIL: draw-screen: Grassfield.Drawing does not build"; exit 1; }
# The harness's seam: the windows, one a display.
export STAGE_SED='s/^        model: Screens\.list$/&\n        id: sheets/; s/^    signal freezeWanted$/&\n    readonly property var windows: sheets.instances/'
exec "$root/tests/shell/panel_stub.d/run.sh" draw_screen capture
