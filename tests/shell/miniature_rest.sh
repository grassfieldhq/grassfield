#!/usr/bin/env bash
# A live miniature rests when its window does (docs/specs/window-tools.md WT17; visual audit of January 2027, VQ-054):
# tests/shell/miniature_rest.d/harness.qml shows the real MiniaturePicture.qml, offscreen, on a staged shell whose ScreencopyView is a
# stand-in (miniature/ShotStub.qml) answered as Hyprland does: every picture asked for is copied at the display's next frame, whether
# the window changed or not, and the miniature drawn again is one more frame. Prints PASS or FAIL; exits non-zero on failure.
export STAGE_SED='s/^( *sourceComponent: )ScreencopyView \{/\1ShotStub {/;s/as ScreencopyView$/as ShotStub/;s/property ScreencopyView /property ShotStub /'
exec "$(dirname "$0")/panel_stub.d/run.sh" miniature_rest miniature
