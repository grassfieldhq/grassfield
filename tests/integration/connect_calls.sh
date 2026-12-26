#!/usr/bin/env bash
# The calls of a phone connected over Bluetooth, with the installed PipeWire and WirePlumber as they are by default, and a pretend phone
# that speaks the Hands-Free Profile (ADR-0093 lot C3, tests/fixtures/fake-bluez-phone.py):
#
#   1  the computer offers itself as a hands-free set, and the phone's calls are off its sound until one is answered here
#   2  a call rings: it is said with its number; answered here, the phone hears it; the keypad reaches it; a second call is answered and
#      the first one waits; both are ended
#   3  declined here; answered on the phone, its sound stays there
#   4  nothing is said of the calls of a phone that is switched off, nor of one that left
#
# There is no radio: the sound of a call (SCO) cannot be tried here. A Python program stands for the shell on its socket (connect/1).
# Everything runs on buses and in directories of the test's own; no sound card, camera or Bluetooth adapter is opened.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
name=connect_calls
for tool in dbus-daemon gdbus jq python3 pipewire wireplumber; do
  command -v "$tool" >/dev/null || { echo "SKIP $name: $tool is not installed"; exit 0; }
done
python3 -I -c 'import gi; gi.require_version("Gio", "2.0")' 2>/dev/null || { echo "SKIP $name: python-gobject is not installed"; exit 0; }
[[ -e /usr/lib/spa-0.2/bluez5/libspa-bluez5.so ]] || { echo "SKIP $name: PipeWire has no Bluetooth here"; exit 0; }
bin=${GRASSFIELD_CONNECT:-$root/.dev/build/grassfield-connect}
[[ -x $bin ]] || "$root/bridges/connect/build-direct.sh" >/dev/null 2>&1 || { echo "FAIL $name: the service does not build"; exit 1; }

tmp=$(mktemp -d)
pids=()
fail=0
cleanup() {
  exec 6>&- 7>&- 2>/dev/null
  local p
  for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done
  wait 2>/dev/null
  rm -rf "$tmp"
}
trap cleanup EXIT
check() { # <what> <want> <got>
  if [[ $2 == "$3" ]]; then echo "PASS $name: $1"; else echo "FAIL $name: $1: wanted [$2], got [$3]"; fail=1; fi
}
until_ok() { # <command...>: succeeds within 8 s
  local i
  for ((i = 0; i < 80; i++)); do "$@" >/dev/null 2>&1 && return 0; sleep 0.1; done
  return 1
}

export HOME=$tmp/home XDG_CONFIG_HOME=$tmp/config XDG_DATA_HOME=$tmp/data XDG_STATE_HOME=$tmp/state XDG_CACHE_HOME=$tmp/cache XDG_RUNTIME_DIR=$tmp/run
export LANG=C.UTF-8 LC_ALL=C.UTF-8 GRASSFIELD_DEV=1 GF_TEST_BUS_DIR=$tmp GRASSFIELD_CONNECT_SOCKET=$tmp/run/grassfield/connect.sock
unset GRASSFIELD_SESSION DISPLAY WAYLAND_DISPLAY NOTIFY_SOCKET PIPEWIRE_RUNTIME_DIR PIPEWIRE_REMOTE
mkdir -p "$HOME" "$XDG_CONFIG_HOME/wireplumber/wireplumber.conf.d" "$XDG_RUNTIME_DIR/grassfield"
chmod 700 "$XDG_RUNTIME_DIR"
for bus in session system; do
  sed "s|@BUS@|$tmp/$bus|" >"$tmp/$bus.conf" <<'X'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig><type>session</type><listen>unix:path=@BUS@</listen><auth>EXTERNAL</auth>
<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>
X
  dbus-daemon --config-file="$tmp/$bus.conf" --nofork >"$tmp/$bus.log" 2>&1 &
  pids+=($!)
  until_ok test -S "$tmp/$bus" || { echo "SKIP $name: no private bus here"; exit 0; }
done
export DBUS_SESSION_BUS_ADDRESS=unix:path=$tmp/session DBUS_SYSTEM_BUS_ADDRESS=unix:path=$tmp/system

# Only what the machine would give to the person is taken away: its hardware, and the wait for a seat, which a test does not have.
cat >"$XDG_CONFIG_HOME/wireplumber/wireplumber.conf.d/bench.conf" <<'X'
wireplumber.profiles = {
  main = { monitor.alsa = disabled, monitor.v4l2 = disabled, monitor.libcamera = disabled, monitor.alsa-midi = disabled, monitor.bluez.seat-monitoring = disabled }
}
X
mkfifo "$tmp/phone.say" "$tmp/shell.say"
python3 -I "$root/tests/fixtures/fake-bluez-phone.py" --commands "$tmp/phone.say" >"$tmp/phone.log" 2>&1 &
pids+=($!)
exec 7<>"$tmp/phone.say"
owned() { [[ $(gdbus call "$1" --dest org.freedesktop.DBus --object-path / --method org.freedesktop.DBus.NameHasOwner "$2") == "(true,)" ]]; }
until_ok owned --system org.bluez || { echo "FAIL $name: no fake Bluetooth"; cat "$tmp/phone.log"; exit 1; }
"$bin" >"$tmp/connect.log" 2>&1 &
pids+=($!)
until_ok owned --session org.grassfield.Connect1 || { echo "FAIL $name: the service does not start"; cat "$tmp/connect.log"; exit 1; }
pipewire >"$tmp/pipewire.log" 2>&1 &
pids+=($!)
until_ok test -S "$XDG_RUNTIME_DIR/pipewire-0" || { echo "SKIP $name: PipeWire does not start here"; exit 0; }
wireplumber >"$tmp/wireplumber.log" 2>&1 &
pids+=($!)

# The shell: keeps what it is told, says each line of descriptor 6.
python3 -I - "$GRASSFIELD_CONNECT_SOCKET" "$tmp/shell" "$tmp/shell.say" <<'X' &
import socket, sys, threading
link = socket.socket(socket.AF_UNIX)
link.connect(sys.argv[1])
def hear():
    with open(sys.argv[2], "a", buffering=1) as out, link.makefile() as lines:
        for line in lines:
            out.write(line)
threading.Thread(target=hear, daemon=True).start()
with open(sys.argv[3]) as say:
    for line in say:
        link.sendall(line.encode())
X
pids+=($!)
touch "$tmp/shell"
exec 6>"$tmp/shell.say"
echo '{"type":"hello","v":"connect/1"}' >&6

# What the menu bar shows now: "title|phase|here|buttons" of each activity, in the order of their arrival.
now() {
  jq -rs 'reduce .[] as $l ({}; if $l.type == "ongoing" then .[$l.id] = $l elif $l.type == "ongoing-end" then del(.[$l.id]) else . end)
          | [.[] | "\(.title)|\(.phase)|\(.here)|\([.actions[].id] | join(","))"] | join(" ")' "$tmp/shell"
}
shows() { [[ $(now) == "$1" ]]; }
act() { # <title> <action>
  local id
  id=$(jq -rs --arg title "$1" 'map(select(.type == "ongoing" and .title == $title)) | last | .id' "$tmp/shell")
  echo "{\"type\":\"ongoing-action\",\"id\":\"$id\",\"action\":\"$2\"}" >&6
}
heard() { [[ $(grep -c -Fx -- "$1" "$tmp/phone.log") -ge ${2:-1} ]]; }
phones() {
  gdbus call --session --timeout 5 --dest org.grassfield.Connect1 --object-path /org/grassfield/Connect1 --method org.grassfield.Connect1.State 2>/dev/null \
    | python3 -I -c 'import ast, sys; print(ast.literal_eval(sys.stdin.read())[0])' | jq -r '[.phones[] | "\(.name)|\(.address)|\(.calls)"] | join(" ")'
}
is() { [[ $("${@:2}") == "$1" ]]; }
refuses() { # is the sound of the calls refused?
  gdbus call --session --timeout 5 --dest org.pipewire.Telephony --object-path /org/pipewire/Telephony --method org.freedesktop.DBus.ObjectManager.GetManagedObjects \
    2>/dev/null | sed -n "s/.*'RejectSCO': <\(true\|false\)>.*/\1/p"
}
until_shows() { until_ok shows "$2"; check "$1" "$2" "$(now)"; }

# 1
until_ok heard AT+CLCC
check "the phone finds a hands-free set here, by default" yes "$(heard AT+CLCC && echo yes || echo no)"
until_ok is "Pixel 9|AA:BB:CC:DD:EE:0F|true" phones
check "the phone and its name are known" "Pixel 9|AA:BB:CC:DD:EE:0F|true" "$(phones)"
until_ok is true refuses
check "its sound is refused as long as nobody answers here" true "$(refuses)"

# 2
first=+237699000001 second=+237699000002
echo "ring $first" >&7
until_shows "a call rings here, with its number" "$first|ringing|false|decline,answer"
act "$first" answer
until_ok heard ATA
check "answered here, the phone takes the call" yes "$(heard ATA && echo yes || echo no)"
until_ok is false refuses
check "and may bring its sound" false "$(refuses)"
# There is no radio here: the sound does not come, and the call says where it is.
until_shows "the call is on, and its sound can be asked again" "$first|active|false|hang-up,move-here"
act "$first" tone-5
act "$first" tone-hash
until_ok heard 'AT+VTS=#'
check "the keypad reaches the phone, in order" "AT+VTS=5 AT+VTS=#" "$(grep -F AT+VTS "$tmp/phone.log" | tr '\n' ' ' | sed 's/ $//')"
echo "ring $second" >&7
until_shows "a second call rings beside the first" "$first|active|false|hang-up,move-here $second|ringing|false|decline,answer"
act "$second" answer
until_ok heard AT+CHLD=2
until_ok grep -q active <<<"$(now)"
answered() { [[ $(now) == "$first|held|"*" $second|active|"* ]]; }
until_ok answered
check "answered, the first one waits" yes "$(answered && echo yes || echo "$(now)")"
act "$second" hang-up
only_first() { [[ $(now) == "$first|active|"* && $(now) != *"$second"* ]]; }
until_ok only_first
check "ended, it goes and the first one goes on" yes "$(only_first && echo yes || echo "$(now)")"
echo end >&7
until_shows "the end of a call on the phone is its end here" ""
until_ok is true refuses
check "then the sound of the next one is refused again" true "$(refuses)"

# 3
before=$(grep -c -Fx AT+CHUP "$tmp/phone.log")
echo "ring $second" >&7
until_shows "another call rings" "$second|ringing|false|decline,answer"
act "$second" decline
until_ok heard AT+CHUP $((before + 1))
check "declined here, the phone refuses it" yes "$(heard AT+CHUP $((before + 1)) && echo yes || echo no)"
until_shows "and it goes" ""
echo "ring $first" >&7
until_shows "one more" "$first|ringing|false|decline,answer"
echo answered >&7
until_shows "answered on the phone, it is said, and can come here" "$first|active|false|hang-up,move-here"
check "its sound stays on the phone" true "$(refuses)"
echo end >&7
until_shows "it ends there" ""

# 4
gdbus call --session --timeout 5 --dest org.grassfield.Connect1 --object-path /org/grassfield/Connect1 --method org.grassfield.Connect1.SetCalls AA:BB:CC:DD:EE:0F false >/dev/null
check "the calls of this phone are switched off" "Pixel 9|AA:BB:CC:DD:EE:0F|false" "$(phones)"
echo "ring $first" >&7
calls=$(grep -c -Fx AT+CLCC "$tmp/phone.log")
until_ok heard AT+CLCC $((calls + 1))
sleep 0.5
check "and nothing is said of one" "" "$(now)"
echo end >&7
echo leave >&7
until_ok is "" phones
check "a phone that left is no longer there" "" "$(phones)"

((fail == 0)) || { for log in connect phone wireplumber shell; do echo "--- $log"; tail -30 "$tmp/$log.log" 2>/dev/null || tail -20 "$tmp/$log"; done; }
exit "$fail"
