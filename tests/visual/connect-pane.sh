#!/usr/bin/env bash
# Settings > Connect (ADR-0093, docs/specs/connect.md) in the nested session, light then dark: the pane when Connect is on, a paired
# device's sheet, the question of a device that asks to pair, and the pane when Connect is off. What the pane reads is canned for the
# Settings app only, through the dev plumbing GRASSFIELD_CONNECT_FIXTURE (ADR-0019): no service, no engine, no firewall is touched. A dev
# session runs no connect.* action and grassfield-connect-set changes nothing there.
# Checks (the accessibility tree, tests/visual/a11y-lib.sh): the sidebar row, the switch, the devices, the sheet's switches, the code
# read on both sides, and that a question is answered by a button of its own.
# Captures: $VS_SHOTS/flow-connect-{ask,on,device,off}-{light,dark}.<lang>.png, at the session's scale.
# Run (bare command; starts a nested session when none is up; a session already up keeps its own scale):
#   GRASSFIELD_REF_SCALE=1|1.25 tests/visual/connect-pane.sh [en|fr]
export VISUAL_LANG=${1:-${VISUAL_LANG:-en}}
export GRASSFIELD_REF_SCALE=${GRASSFIELD_REF_SCALE:-1.25}
source "$(dirname "$0")/flow-lib.sh"
source "$(dirname "$0")/a11y-lib.sh"
fl_start connect light
trap 'a11y_stop; fl_cleanup' EXIT
a11y_start || { echo "FAIL: no accessibility bus on the nested private bus (see $VS_STATE/a11y-launcher.log)"; exit 1; }

bin=$VS_DEV/build/grassfield-settings
[[ -x $bin ]] || { echo "FAIL: $bin missing (run apps/settings/build-direct.sh)"; exit 1; }
class='^org\.grassfield\.Settings$'

# The words the checks look for, in the language under test.
if [[ $VISUAL_LANG == fr ]]; then
  w_pair='Associer' w_dont='Ne pas associer' w_done='OK' w_files='Envoyer des fichiers et des liens ici' w_unpair='Dissocier…'
else
  w_pair='Pair' w_dont='Don.t Pair' w_done='Done' w_files='Send files and links here' w_unpair='Unpair…'
fi

on=$VS_STATE/connect-on.json off=$VS_STATE/connect-off.json
cat >"$on" <<'EOF'
{"way":"on open","state":{"version":1,"engine":true,"name":"atelier","addresses":[],"devices":[
 {"id":"a1b2c3d4_e5f6_4789_8abc_def012345678","name":"Pixel 9","kind":"phone","pairing":"paired","reachable":true,"code":"","failure":"","battery":64,"charging":true,"lastSeen":1798300000,"canRing":true,"usable":["notifications","files","media","volume","mirror"],"allowed":{"notifications":true,"files":true,"media":true,"volume":false,"mirror":false}},
 {"id":"c1b2c3d4_e5f6_4789_8abc_def012345678","name":"Fairphone 5","kind":"phone","pairing":"asking","reachable":true,"code":"D8A69204","failure":"","battery":-1,"charging":false,"lastSeen":0,"canRing":false,"usable":[],"allowed":{}},
 {"id":"d1b2c3d4_e5f6_4789_8abc_def012345678","name":"bureau","kind":"desktop","pairing":"none","reachable":true,"code":"","failure":"","battery":-1,"charging":false,"lastSeen":0,"canRing":false,"usable":[],"allowed":{}}]}}
EOF
echo '{"way":"off missing"}' >"$off"
settings_pid() { fl_clients "$class" | head -n 1 | cut -f1; }
no_settings() { [[ -z $(fl_clients "$class") ]]; }
gone() { ! a11y_find "$pid" '(push )?button' "$1" --wait 1 >/dev/null; }

for look in light dark; do
  vs_ipc controlcenter appearance "$look" >/dev/null
  vs_sleep 1
  vs_spawn env GRASSFIELD_CONNECT_FIXTURE="$on" QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1 "$bin" --section=connect
  fl_check_wait "Settings opens ($look)" 30 fl_has_window "$class"
  pid=$(settings_pid)
  fl_check "the sidebar lists Connect" a11y_find "$pid" 'list item' '^Connect$' --wait 15
  # A device asks: its question comes by itself, with the code to compare and one button for each answer.
  fl_check "a device that asks opens its question" a11y_find "$pid" '(push )?button' "^$w_dont\$" --state sensitive --wait 10
  fl_check "... with the code both screens show" a11y_find "$pid" '.*' 'D8A69204' --wait 5
  fl_check "... and $w_pair" a11y_find "$pid" '(push )?button' "^$w_pair\$" --state sensitive --wait 5
  vs_sleep 1.2
  fl_shot "ask-$look" >/dev/null
  fl_check "$w_dont closes it" a11y_find "$pid" '(push )?button' "^$w_dont\$" --press --wait 5
  fl_check_wait "... for good" 10 gone "^$w_dont\$"
  fl_check "Connect is on" a11y_find "$pid" '(switch|check box|toggle button)' '^Connect$' --state checked --wait 5
  fl_check "the paired device is listed" a11y_find "$pid" '(push )?button' '^Pixel 9' --wait 5
  fl_check "a computer nearby is listed" a11y_find "$pid" '.*' 'bureau' --wait 5
  vs_sleep 1.2
  fl_shot "on-$look" >/dev/null
  fl_check "a paired device opens its sheet" a11y_find "$pid" '(push )?button' '^Pixel 9' --press --wait 5
  fl_check "... what it may do" a11y_find "$pid" '(switch|check box|toggle button)' "^$w_files\$" --state checked --wait 5
  fl_check "... $w_unpair" a11y_find "$pid" '(push )?button' "^$w_unpair\$" --state sensitive --wait 5
  vs_sleep 1.2
  fl_shot "device-$look" >/dev/null
  fl_check "$w_done closes it" a11y_find "$pid" '(push )?button' "^$w_done\$" --press --wait 5
  fl_close_windows "$class"
  fl_check_wait "the Settings window is closed" 10 no_settings

  vs_spawn env GRASSFIELD_CONNECT_FIXTURE="$off" QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1 "$bin" --section=connect
  fl_check_wait "Settings opens with Connect off ($look)" 30 fl_has_window "$class"
  pid=$(settings_pid)
  fl_check "Connect is off" a11y_find "$pid" '(switch|check box|toggle button)' '^Connect$' --wait 15
  fl_check "... and lists no device" gone '^Pixel 9'
  vs_sleep 1.2
  fl_shot "off-$look" >/dev/null
  fl_close_windows "$class"
  fl_check_wait "the Settings window is closed" 10 no_settings
done
fl_done
