#!/usr/bin/env bash
# One pointer and one keyboard for two computers, with the real engine, the real xdg-desktop-portal and a pretend other computer
# (ADR-0093 lot C6, CN-20):
#
#   1  the other one moves the pointer and types here: nothing before the person allows it; then a window gets the motion, the clicks, the
#      wheel, the characters whatever the layout, the shortcuts; nothing while the session is locked, nothing from another application
#   2  this one's pointer leaves by an edge: nothing is asked of the compositor before the person allows it; the edge is theirs; the pointer
#      comes back when the other computer says so, which KDE Connect alone does not manage with Hyprland's portal
#
# sway stands for the compositor (the same Wayland protocols) and tests/fixtures/fake-capture-portal.py for Hyprland's portal: Hyprland
# itself needs a screen and a graphics card. Where it runs: tests/integration/connect_engine.d/setup.sh.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
name=connect_input
# shellcheck disable=SC2034 # setup.sh reads it
clipboard=1
[[ -x /usr/lib/xdg-desktop-portal ]] || { echo "SKIP $name: xdg-desktop-portal is not installed"; exit 0; }
[[ -x /usr/lib/qt6/bin/qml ]] || { echo "SKIP $name: qml is not installed"; exit 0; }
# shellcheck source=tests/integration/connect_engine.d/setup.sh
source "$root/tests/integration/connect_engine.d/setup.sh"
[[ -x $GRASSFIELD_CONNECT_INPUT ]] || { echo "FAIL $name: no $GRASSFIELD_CONNECT_INPUT"; exit 1; }

# The session's portal, routed as the package does, with Hyprland's entry beside it.
portals=$tmp/data-dirs/xdg-desktop-portal
mkdir -p "$portals/portals"
cp "$root/packaging/xdg/xdg-desktop-portal/hyprland-portals.conf" "$portals/"
cp "$root/packaging/xdg/xdg-desktop-portal/portals/grassfield-connect.portal" "$portals/portals/"
printf '[portal]\nDBusName=org.freedesktop.impl.portal.desktop.hyprland\nInterfaces=org.freedesktop.impl.portal.InputCapture;\nUseIn=Hyprland;\n' >"$portals/portals/hyprland.portal"
mkfifo "$tmp/capture.say"
python3 -I "$root/tests/fixtures/fake-capture-portal.py" <"$tmp/capture.say" >"$tmp/capture" 2>&1 &
pids+=($!)
exec 8>"$tmp/capture.say"
until_ok grep -q ready "$tmp/capture" || { echo "SKIP $name: no pretend portal here (python-gobject)"; exit 0; }
XDG_DATA_DIRS=$tmp/data-dirs:/usr/share XDG_CURRENT_DESKTOP=Grassfield:Hyprland /usr/lib/xdg-desktop-portal >"$tmp/portal.log" 2>&1 8>&- &
pids+=($!)
until_ok owned org.freedesktop.portal.Desktop || { echo "SKIP $name: xdg-desktop-portal does not start here"; exit 0; }

# The shell, which says whether the session is locked: each line of descriptor 6.
export GRASSFIELD_CONNECT_SOCKET=$XDG_RUNTIME_DIR/grassfield/connect.sock XKB_DEFAULT_LAYOUT=fr
mkdir -p "$XDG_RUNTIME_DIR/grassfield"
start_connect 8>&- || { echo "FAIL $name: the service does not start"; cat "$tmp/connect.log"; exit 1; }
start_engine 8>&- || { echo "FAIL $name: the engine does not start"; tail "$tmp/engine.log"; exit 1; }
# shellcheck disable=SC2034 # start_phone reads it
self=$(engine "$K" org.kde.kdeconnect.daemon.selfId | tr -d "(',)")
mkfifo "$tmp/shell.say"
python3 -I - "$GRASSFIELD_CONNECT_SOCKET" "$tmp/shell.say" 8>&- <<'SHELL' &
import socket, sys
link = socket.socket(socket.AF_UNIX)
link.connect(sys.argv[1])
with open(sys.argv[2]) as say:
    for line in say:
        link.sendall(line.encode())
SHELL
pids+=($!)
exec 6>"$tmp/shell.say"
echo '{"type":"hello","v":"connect/1"}' >&6
echo '{"type":"lock","locked":false}' >&6

export GF_PHONE_GRASSFIELD=1
start_phone 1 8>&- || { echo "FAIL $name: the other computer cannot connect"; cat "$tmp/phone.log" "$tmp/engine.log"; exit 1; }
phone=$(sed -n 's/^connected //p' "$tmp/phone.log")
echo pair >&7
until_ok phone_is .pairing asking
connect AnswerPairing "$phone" true >/dev/null
until_ok phone_is .pairing paired

# A window over the whole screen: what it gets, one line each.
cat >"$tmp/window.qml" <<'QML'
import QtQuick
Window {
    visible: true
    visibility: Window.FullScreen
    TextInput {
        focus: true
        width: 500; height: 60
        onTextChanged: console.log("TEXT " + text)
        Keys.onPressed: e => { if (e.modifiers & (Qt.ControlModifier | Qt.MetaModifier)) console.log("SHORTCUT " + e.key + " " + e.modifiers); }
    }
    MouseArea {
        anchors.fill: parent
        anchors.topMargin: 60
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onPositionChanged: m => console.log("AT " + Math.round(m.x) + " " + Math.round(m.y + 60))
        onPressed: m => console.log("DOWN " + m.button)
        onReleased: m => console.log("UP " + m.button)
        onWheel: w => console.log("WHEEL " + w.angleDelta.y)
    }
    Component.onCompleted: console.log("READY")
}
QML
QT_QPA_PLATFORM=wayland /usr/lib/qt6/bin/qml "$tmp/window.qml" >"$tmp/window" 2>&1 6>&- 7>&- 8>&- &
pids+=($!)
until_ok grep -q READY "$tmp/window" || { echo "SKIP $name: no Qt window here"; exit 0; }
got() { sed 's/^qml: //' "$tmp/window" | grep -E "^($1) " | tail -"${2:-1}" | tr '\n' ',' | sed 's/,$//'; }
gets() { [[ $(got "$1" "${3:-1}") == "$2" ]]; }
drive() { echo "send kdeconnect.mousepad.request $1" >&7; }
helpers() { pgrep -f "^$GRASSFIELD_CONNECT_INPUT $1" | wc -l; }
plugin() { engine "$K/devices/$phone" org.kde.kdeconnect.device.loadedPlugins | grep -q "'kdeconnect_$1'"; }

# 1
drive '{"dx":5,"dy":5}'
sleep 0.5
check "nothing runs before it is allowed" "0 0" "$(helpers receive) $(helpers return)"
check "nor moves" "" "$(got AT)"
check "the other computer may drive this one" "()" "$(connect SetPermission "$phone" control true)"
until_ok plugin mousepad
check "one program for it" 1 "$(helpers receive)"
# The engine asks for its session at the first word: the first ones may be lost.
moved() { drive '{"dx":1,"dy":1}'; sleep 0.2; [[ -n $(got AT) ]]; }
until_ok moved
drive '{"x":100,"y":200}'
until_ok gets AT "AT 100 200"
check "the pointer goes where it is said" "AT 100 200" "$(got AT)"
drive '{"dx":10,"dy":5}'
until_ok gets AT "AT 110 205"
check "and moves" "AT 110 205" "$(got AT)"
drive '{"singleclick":true}'
drive '{"rightclick":true}'
until_ok gets "DOWN|UP" "DOWN 1,UP 1,DOWN 2,UP 2" 4
check "a click, then the other button" "DOWN 1,UP 1,DOWN 2,UP 2" "$(got "DOWN|UP" 4)"
drive '{"scroll":true,"dx":0,"dy":15}'
until_ok gets WHEEL "WHEEL 120"
check "a notch of the wheel" "WHEEL 120" "$(got WHEEL)"
drive '{"key":"Hello 100 % é œ € 日😀"}'
drive '{"key":"A","shift":true}'
until_ok gets TEXT "TEXT Hello 100 % é œ € 日😀A"
check "the characters, on a French keyboard" "TEXT Hello 100 % é œ € 日😀A" "$(got TEXT)"
drive '{"key":"a","ctrl":true}'
until_ok gets SHORTCUT "SHORTCUT 65 67108864"
check "a shortcut" "SHORTCUT 65 67108864" "$(got SHORTCUT)"
drive '{"specialKey":1}'
until_ok gets TEXT "TEXT "
check "a key: what the shortcut selected is erased" "TEXT " "$(got TEXT)"
check "another application is refused" 2 "$(gdbus call --session --dest org.freedesktop.impl.portal.desktop.grassfield_connect --object-path /org/freedesktop/portal/desktop \
  --method org.freedesktop.impl.portal.RemoteDesktop.CreateSession /org/freedesktop/portal/desktop/request/1_1/a /org/freedesktop/portal/desktop/session/1_1/a "" "{}" 2>/dev/null | grep -o 'uint32 [0-9]' | cut -d' ' -f2)"
echo '{"type":"lock","locked":true}' >&6
until_ok bash -c "! gdbus call --session --dest org.kde.kdeconnect --object-path $K/devices/$phone --method org.kde.kdeconnect.device.loadedPlugins | grep -q kdeconnect_mousepad"
drive '{"key":"while locked"}'
sleep 0.5
check "nothing while the session is locked" "TEXT " "$(got TEXT)"
echo '{"type":"lock","locked":false}' >&6
until_ok plugin mousepad
drive '{"key":"after"}'
until_ok gets TEXT "TEXT after"
check "again once it is unlocked" "TEXT after" "$(got TEXT)"
check "switched off" "()" "$(connect SetPermission "$phone" control false)"
drive '{"key":"never"}'
sleep 0.5
check "nothing more" "TEXT after" "$(got TEXT)"

# 2
capture() { jq -cr "select(.call == \"$1\") | $2" <(sed -n '/^{/p' "$tmp/capture") | tail -1; }
check "no capture is asked for" "" "$(capture CreateSession .call)"
check "this one may drive the other" "()" "$(connect SetPermission "$phone" input true)"
until_ok test -n "$(until_ok grep -q '"Enable"' "$tmp/capture" && echo yes)"
check "the pointer leaves by the right" "[1000,0,1000,699]" "$(capture SetPointerBarriers .barrier)"
check "or where the person says" "()" "$(connect SetEdge "$phone" above)"
until_ok bash -c "grep -q '\"barrier\": \[0, 0, 999, 0\]' '$tmp/capture'"
check "at once" "[0,0,999,0]" "$(capture SetPointerBarriers .barrier)"
connect SetEdge "$phone" right >/dev/null
sleep 0.3
for number in 1 2; do
  echo enter >&8
  until_ok bash -c "[[ \$(grep -c '^<< kdeconnect.shareinputdevices.request' '$tmp/phone.log') == $number ]]"
  check "$number: the other computer is told" "$number" "$(grep -c '^<< kdeconnect.shareinputdevices.request' "$tmp/phone.log")"
  echo 'send kdeconnect.shareinputdevices {"releaseDeltax": -20.0, "releaseDeltay": 100.0}' >&7
  until_ok bash -c "[[ \$(grep -c '\"released\": true' '$tmp/capture') == $number ]]"
  check "$number: it comes back, where it left the other" "[$number,[980,100]]" "$(capture Release 'select(.released) | [.activation_id, (.position | map(floor))]')"
done
check "which the engine alone does not manage" 2 "$(grep -c '"activation_id": null' "$tmp/capture")"
echo '{"type":"lock","locked":true}' >&6
until_ok grep -q '"Close"' "$tmp/capture"
check "a locked session captures nothing" Close "$(capture Close .call)"
gone() { [[ $(helpers return) == 0 ]]; }
until_ok gone
check "and nothing waits for it" 0 "$(helpers return)"

((fail == 0)) || { echo "--- capture"; cat "$tmp/capture"; echo "--- window"; tail -20 "$tmp/window"; echo "--- portal"; tail -5 "$tmp/portal.log"; }
finish
