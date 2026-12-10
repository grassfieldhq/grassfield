#!/usr/bin/env bash
# Every panel runs its own exit (docs/design-system.md section 8, lot D; cahier des charges R-7.3, R-7.7), checked statically: the
# windows need Quickshell and a compositor (PanelMotion itself is tests/unit/tst_panelmotion.qml). Fails when one of these is
# reverted:
#  * Le Fil (the Feed), Quick Settings, the Now Playing and ongoing popovers, Emoji & Characters and Search (its Clipboard view
#    included) leave by a PanelMotion (motion.normal on the exit curve; a fade within motion.reducedMax under Reduce Motion), and
#    the Apps panel by its own progress on the exit curve;
#  * the window stays mapped and the panel loaded until the exit has ended;
#  * input stops at once: the input mask and the keyboard follow "open", never the exit, and a press delivered late is
#    swallowed by an area shown once the panel closed;
#  * one owner of the motion: the compositor does not fade the Feed, Search or Apps (no_anim), and a panel of the Overlay (whose
#    menus keep the compositor's fade) is held by the Overlay until its exit ends.
set -uo pipefail
root=${WIRING_ROOT:-$(git -C "$(dirname "$0")" rev-parse --show-toplevel)}
cd "$root" || exit 2
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }

desc="PanelMotion: the exit is motion.normal on the exit curve, the Reduce Motion form capped by Appearance.duration"
check bash -c 'grep -q "readonly property int exitDuration: Tokens.motionNormal" "$0" \
  && grep -q "readonly property var exitCurve: Appearance.curveExit" "$0" \
  && awk "/exitMotion: NumberAnimation \\{/,/^    \\}/" "$0" | grep -q "easing.bezierCurve: Appearance.curveExit" \
  && grep -q "exitMotion.duration = Appearance.duration(root.exitDuration);" "$0" \
  && grep -q "readonly property bool interactive: shown$" "$0" \
  && grep -q "readonly property bool leaving: !shown && presence > 0$" "$0"' shell/platform/PanelMotion.qml

for f in shell/overlay/QuickSettings.qml shell/overlay/NowPlayingPopover.qml shell/overlay/OngoingPopover.qml shell/overlay/EmojiPanel.qml; do
  desc="$f: leaves by its PanelMotion (its opacity, its slide), and the Overlay drives it"
  name=$(basename "$f" .qml)
  check bash -c 'grep -q "readonly property PanelMotion panelMotion: PanelMotion {" "$0" \
    && grep -q "panelMotion.opacity" "$0" \
    && grep -q "(holder.item as $1)?.panelMotion" shell/overlay/Overlay.qml' "$f" "$name"
done

desc="Popovers appear at once and fade out where they stand; Quick Settings comes in and goes back to its edge"
check bash -c 'for f in NowPlayingPopover OngoingPopover EmojiPanel; do
    awk "/PanelMotion \\{/,/\\}/" shell/overlay/$f.qml | grep -q "enter: \"none\"" || exit 1
    awk "/PanelMotion \\{/,/\\}/" shell/overlay/$f.qml | grep -q "fades: true" || exit 1
  done
  awk "/PanelMotion \\{/,/\\}/" shell/overlay/QuickSettings.qml | grep -q "enter: \"panel\"" \
    && ! awk "/PanelMotion \\{/,/\\}/" shell/overlay/QuickSettings.qml | grep -q "fades: true"'

desc="Overlay: a closed panel stays loaded, drawn in its place and mapped until its exit ends, with no keys and no input"
check bash -c 'grep -q "readonly property bool leaving: !open && panelMotion !== null && panelMotion.presence > 0" "$0" \
  && grep -q "readonly property string drawnKind: open ? Popups.kind : leaving ? lastKind : \"\"" "$0" \
  && grep -q "visible: release.mapped || win.leaving" "$0" \
  && grep -q "active: win.open || win.leaving" "$0" \
  && grep -q "switch (win.drawnKind) {" "$0" \
  && grep -q "x: win.open ? placed.x : heldPlace.x" "$0" \
  && grep -q "readonly property bool engaged: PopupKinds.holdsKeyboard(open, Popups.kind" "$0" \
  && grep -q "mask: win.engaged && !Popups.pointerHeld ? openMask : passThrough" "$0" \
  && grep -q "visible: !win.hasPopup" "$0" \
  && awk "/^        Binding \\{/,/^        \\}/" "$0" | grep -q "property: \"shown\"" \
  && awk "/^        Binding \\{/,/^        \\}/" "$0" | grep -q "value: win.open"' shell/overlay/Overlay.qml

desc="Le Fil: the column leaves by its PanelMotion; loaded and mapped until the exit ends; input and keys follow open; late presses swallowed"
check bash -c 'grep -q "shown: win.open$" "$0" \
  && grep -q "readonly property bool leaving: !open && panelMotion !== null && panelMotion.presence > 0" "$0" \
  && grep -q "visible: release.mapped || leaving" "$0" \
  && grep -q "active: win.open || win.leaving" "$0" \
  && grep -q "mask: win.open ? openMask : passThrough" "$0" \
  && grep -q "WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None" "$0" \
  && grep -B3 -A3 "visible: !win.open" "$0" | grep -q "z: 1000"' shell/notifications/Feed.qml

desc="Search: the panel and its preview fade out by its PanelMotion; mapped until the exit ends; input and keys follow shown"
check bash -c 'awk "/PanelMotion \\{/,/\\}/" "$0" | grep -q "fades: true" \
  && awk "/PanelMotion \\{/,/\\}/" "$0" | grep -q "shown: win.shown" \
  && grep -q "readonly property bool mapped: release.mapped || panelMotion.leaving" "$0" \
  && grep -q "visible: win.mapped" "$0" \
  && [ "$(grep -c "opacity: win.panelMotion.opacity" "$0")" = 2 ] \
  && ! grep -q "opacity: win.shown ? 1 : 0" "$0" \
  && grep -q "mask: win.shown ? openMask : passThrough" "$0" \
  && grep -q "WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None" "$0" \
  && grep -B3 -A3 "visible: !win.shown" "$0" | grep -q "z: 1000" \
  && grep -A2 "onMappedChanged:" "$0" | grep -q "root.controller.released()"' shell/search/SearchPanel.qml

desc="Apps: the panel leaves in motion.normal on the exit curve (arrives on the enter curve); mapped until it has faded; input follows shown"
check bash -c 'awk "/Behavior on progress \\{/,/^        \\}/" "$0" | grep -q "duration: root.controller.gesture.active ? 0 : Appearance.duration(Tokens.motionNormal)" \
  && awk "/Behavior on progress \\{/,/^        \\}/" "$0" | grep -q "easing.bezierCurve: progressMotion.targetValue > 0 ? Tokens.motionCurveEnter : Tokens.motionCurveExit" \
  && grep -q "visible: release.mapped || progress > 0.001" "$0" \
  && grep -q "mask: shown ? null : passThrough" "$0"' shell/apps/AppsWindow.qml

desc="Compositor: the Feed, Search and Apps get no layer fade (the shell owns their exit); the overlay keeps it for the menus"
check bash -c 'grep -q "hl.layer_rule({ name = \"gf-panels-no-anim\", match = { namespace = \"^grassfield-(notification-center|search|apps)\$\" }, no_anim = true })" "$0" \
  && ! grep -E "no_anim = true" "$0" | grep -q "overlay"' config/hypr/grassfield/windows.lua

exit $fail
