#!/usr/bin/env bash
# Reduce Motion replaces motion with fades on the shell's free surfaces (ADR-0039 step 5, G10: slides become fades),
# checked statically: these surfaces need Quickshell and a compositor (the controls, Settings' spinner and Preview's animated
# images are tests/unit/tst_reducemotion.qml; the look is the nested pass). Fails when one of these is reverted:
#  * in the banners, the Notification Center, the Overview, Search, the stack popup, the OSD, the saver and Plateaus (cahier
#    des charges R-7.3: the tiers slide with the plugin's thumbnails, they only fade under Reduce Motion), every Behavior that
#    moves or resizes (any property but opacity, colour and the fades below) is off under Reduce Motion
#    (`enabled: ... !Appearance.reduceMotion`); the Overview's `progress` is exempt (under Reduce Motion it is the crossfade:
#    zoom 1, tiles at their opacity);
#  * a banner, Le Fil (the Feed) and Quick Settings fade in where they stand under Reduce Motion instead of sliding in, and the
#    Feed and Quick Settings fade out where they stand instead of sliding out (PanelMotion; cahier des charges R-7.3, R-7.7);
#  * the stack panel opens in place with no motion of its own (the fan that sprang out of the tile is retired, R-4.2.3);
#  * a banner dropped short of dismissing is back in place at once;
#  * the saver's slide crossfade stays a whole dissolve (not motion).
set -uo pipefail
root=${WIRING_ROOT:-$(git -C "$(dirname "$0")" rev-parse --show-toplevel)}
cd "$root" || exit 2
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }

surfaces=(shell/notifications/Banner.qml shell/notifications/Banners.qml shell/notifications/BannerStack.qml shell/notifications/Feed.qml
  shell/notifications/NotificationList.qml shell/overlay/QuickSettings.qml
  shell/overview/OverviewWindow.qml shell/search/SearchPanel.qml shell/overlay/StackPopup.qml shell/osd/OsdWindow.qml shell/platform/PanelMotion.qml
  shell/saver/SaverView.qml shell/plateaus/Plateaus.qml shell/plateaus/Tier.qml shell/whatsnew/WhatsNewPanel.qml)

# Prints "file:line property" for each moving Behavior whose first lines carry no Reduce Motion gate.
ungated() {
  awk -v f="$1" '
    /^[[:space:]]*Behavior on [A-Za-z]+ \{/ { prop = $3; start = FNR; gated = 0; n = 0; open = 1; next }
    open { n++; if ($0 ~ /enabled:.*!Appearance\.reduceMotion/) gated = 1
           if (n >= 3) { open = 0
             if (!gated && prop != "opacity" && prop != "color" && prop != "progress" && prop != "entrance") print f ":" start " " prop } }
  ' "$1"
}

for f in "${surfaces[@]}"; do
  out=$(ungated "$f")
  desc="$f: every Behavior that moves or resizes is off under Reduce Motion${out:+ (ungated: $out)}"
  check test -z "$out"
done

desc="Banner: under Reduce Motion it starts in place and fades in (entrance), its slide is off"
check bash -c 'grep -q "property real slide: Appearance.reduceMotion ? 0 : Tokens.notificationBannerWidth" "$0" \
  && grep -q "property real entrance: Appearance.reduceMotion ? 0 : 1" "$0" \
  && grep -q "opacity: root.entrance \* (1 - " "$0" \
  && awk "/Behavior on entrance \\{/{getline; print}" "$0" | grep -q "enabled: Appearance.reduceMotion"' shell/notifications/Banner.qml

desc="PanelMotion: under Reduce Motion nothing slides (away 0), in and out are fades of presence capped by Appearance.duration"
check bash -c 'grep -q "readonly property bool slides: !fades && !Appearance.reduceMotion" "$0" \
  && grep -q "readonly property real away: slides ? 1 - presence : 0" "$0" \
  && grep -q "readonly property real opacity: slides ? 1 : Math.max(0, Math.min(1, presence))" "$0" \
  && grep -q "const ms = Appearance.duration(root.enterDuration);" "$0" \
  && grep -q "exitMotion.duration = Appearance.duration(root.exitDuration);" "$0"' shell/platform/PanelMotion.qml

desc="Le Fil: the column slides and fades by its PanelMotion (under Reduce Motion it fades in and out at its place)"
check bash -c 'grep -q "readonly property PanelMotion panelMotion: PanelMotion {" "$0" \
  && grep -q "readonly property real slideOffset: hostItem.panelMotion.away \* (width + Tokens.notificationCenterInset)" "$0" \
  && grep -q "opacity: hostItem.panelMotion.opacity" "$0" \
  && ! grep -q "Behavior on slideOffset" "$0"' shell/notifications/Feed.qml

desc="Quick Settings: the panel slides and fades by its PanelMotion (under Reduce Motion it fades in and out where it stands)"
check bash -c 'grep -q "readonly property PanelMotion panelMotion: PanelMotion {" "$0" \
  && grep -q "x: root.panelMotion.away \* root.entranceTravel" "$0" \
  && grep -q "opacity: root.panelMotion.opacity" "$0" \
  && ! grep -qE "Behavior on (slide|entrance)" "$0"' shell/overlay/QuickSettings.qml

desc="Stack panel: it opens in place with no motion of its own, nothing springs out of the tile (no animation, no Behavior)"
check bash -c '! grep -qE "Animation \{|Behavior on |easing\.|Appearance\.curve" "$0" \
  && grep -q "opacity: root.loaded ? 1 : 0" "$0"' shell/overlay/StackPopup.qml

desc="Banner: dropped short of dismissing, it is back in place at once under Reduce Motion"
check bash -c 'grep -B1 -A1 "else if (Appearance.reduceMotion)" "$0" | grep -q "card.dragX = 0;"' shell/notifications/Banner.qml

desc="What's New: it is an alert (AlertFrame); under Reduce Motion the alert does not grow (scale from 1) and fades within motion.reducedMax through Appearance.duration (R-7.3)"
check bash -c 'grep -q "AlertFrame {" "$0" && grep -q "entrance: root.opened" "$0" \
  && grep -q "from: Appearance.reduceMotion ? 1 : Tokens.motionAlertFrom" "$1" \
  && grep -q "duration: Appearance.duration(Tokens.motionNormal)" "$1"' shell/whatsnew/WhatsNewPanel.qml ui/Grassfield/Ui/AlertFrame.qml

desc="Saver: the slides' crossfade stays a whole dissolve under Reduce Motion"
check grep -q "duration: Tokens.saverSlideFadeMs$" shell/saver/SaverView.qml

exit $fail
