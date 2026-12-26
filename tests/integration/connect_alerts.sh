#!/usr/bin/env bash
# The notifications and the messages of a phone that gives them over Bluetooth by itself (ADR-0093 lots C5 and C7), with the real service and a
# pretend bluetoothd, obexd and phone (tests/fixtures/fake-bluez-alerts.py):
#
#   1  nothing is said of this computer, and nothing asked of a phone, before the person adds one
#   2  while a phone is added, this computer shows itself by its name; the paired phone that comes is added
#   3  its notifications are shown here with the phone's own actions, which reach it; what leaves the phone leaves here
#   4  no text of a notification is ever in a message of the system bus, which every account of the computer can read
#   5  away, it is waited for without a name; back, it says what came meanwhile, and nothing is shown twice
#   6  the choice outlives the service; switched off, all of it goes
#   7  its messages: nothing is asked before they are allowed here, then they are read, and a message is answered in its notification; what
#      is refused, or not confirmed, is said; no file of them stays
#
# There is no radio and no phone here. Everything runs on buses and in directories of the test's own.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
name=connect_alerts
for tool in dbus-daemon dbus-monitor gdbus jq python3; do
  command -v "$tool" >/dev/null || { echo "SKIP $name: $tool is not installed"; exit 0; }
done
python3 -I -c 'import gi; gi.require_version("Gio", "2.0")' 2>/dev/null || { echo "SKIP $name: python-gobject is not installed"; exit 0; }
bin=${GRASSFIELD_CONNECT:-$root/.dev/build/grassfield-connect}
[[ -x $bin ]] || "$root/bridges/connect/build-direct.sh" >/dev/null 2>&1 || { echo "FAIL $name: the service does not build"; exit 1; }

tmp=$(mktemp -d)
pids=()
fail=0
cleanup() {
  exec 7>&- 2>/dev/null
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
unset GRASSFIELD_SESSION DISPLAY WAYLAND_DISPLAY NOTIFY_SOCKET
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_RUNTIME_DIR/grassfield"
chmod 700 "$XDG_RUNTIME_DIR"
for bus in session system; do
  sed "s|@BUS@|$tmp/$bus|" >"$tmp/$bus.conf" <<'Y'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig><type>session</type><listen>unix:path=@BUS@</listen><auth>EXTERNAL</auth>
<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>
Y
  dbus-daemon --config-file="$tmp/$bus.conf" --nofork >"$tmp/$bus.log" 2>&1 &
  pids+=($!)
  until_ok test -S "$tmp/$bus" || { echo "SKIP $name: no private bus here"; exit 0; }
done
export DBUS_SESSION_BUS_ADDRESS=unix:path=$tmp/session DBUS_SYSTEM_BUS_ADDRESS=unix:path=$tmp/system
dbus-monitor --address "$DBUS_SYSTEM_BUS_ADDRESS" >"$tmp/monitor" 2>/dev/null &
pids+=($!)

mkfifo "$tmp/say"
python3 -I "$root/tests/fixtures/fake-bluez-alerts.py" --commands "$tmp/say" >"$tmp/phone.log" 2>&1 &
pids+=($!)
exec 7<>"$tmp/say"
phone() { printf '%s\n' "$*" >&7; }
owned() { [[ $(gdbus call "$1" --dest org.freedesktop.DBus --object-path / --method org.freedesktop.DBus.NameHasOwner "$2") == "(true,)" ]]; }
until_ok owned --system org.bluez || { echo "FAIL $name: no fake Bluetooth"; cat "$tmp/phone.log"; exit 1; }
serve() {
  "$bin" >>"$tmp/connect.log" 2>&1 &
  service=$!
  pids+=("$service")
  until_ok owned --session org.grassfield.Connect1 || { echo "FAIL $name: the service does not start"; cat "$tmp/connect.log"; exit 1; }
}
serve
ask() { gdbus call --session --timeout 5 --dest org.grassfield.Connect1 --object-path /org/grassfield/Connect1 --method "org.grassfield.Connect1.$1" "${@:2}" 2>&1; }
alerts() {
  ask State | python3 -I -c 'import ast, sys; print(ast.literal_eval(sys.stdin.read())[0])' \
    | jq -r '.alerts | "\(.available)|\(.name)|\(.inviting)" + ([.phones[] | " \(.name)|\(.on)|\(.state)"] | join(""))'
}
is() { [[ $("${@:2}") == "$1" ]]; }
until_is() { until_ok is "$2" "${@:3}"; check "$1" "$2" "$("${@:3}")"; } # <what> <want> <command...>
said() { grep -c -- "^#$1" "$tmp/phone.log"; }
last() { grep -- "^#$1" "$tmp/phone.log" | tail -1; }
advert() { # what this computer says of itself now: "" or "discoverable|with a name"
  grep -E '^#(advertised|withdrawn)' "$tmp/phone.log" | tail -1 | sed -n 's/^#advertised [^ ]* //p' | jq -r '"\(.Discoverable)|\(.Includes // [] | join(","))|\(.SolicitUUIDs | join(","))"'
}
service_id=7905f431-b5ce-4e99-a40f-4b1e122d00d0

# 1
until_is "Bluetooth can be used, by its name" "true|bench|false" alerts
phone pair
phone come
until_is "a paired phone that has the service is known, and off" "true|bench|false Ewa’s phone|false|away" alerts
sleep 0.5
check "nothing is said of this computer, and nothing asked of the phone" 0 "$(grep -cE '^#(advertised|acquired|asked)' "$tmp/phone.log")"
phone leave

# 2: known already, it is switched on; the arrival of a new one is in the unit tests.
until_is "it left" "true|bench|false Ewa’s phone|false|away" alerts
ask InvitePhone true >/dev/null
until_is "while a phone is added, this computer is found by its name" "#found true" last found
sleep 0.3
check "and does not say yet that it takes notifications: an iPhone would pair with that alone" "" "$(advert)"
ask SetAlerts AA:BB:CC:DD:EE:0F true >/dev/null
until_is "a phone is awaited: now it does" "true|local-name|$service_id" advert
phone add 1 0 '{"app": "net.example.Chat", "title": "Old", "message": "Yesterday", "date": "20200101T000000"}'
phone come
until_is "the phone that comes is heard" "true|bench|true Ewa’s phone|true|live" alerts
ask InvitePhone false >/dev/null
until_is "then nothing is said of this computer any more" "" advert
until_is "nor is it found" "#found false" last found

# 3
secret='Rendez-vous à 18 h, code 4711'
phone add 7 24 "{\"app\": \"net.example.Chat\", \"title\": \"Ama\", \"message\": \"$secret\", \"positive\": \"Répondre\", \"negative\": \"Effacer\"}"
until_is "a notification is shown with its app, its phone and its two actions" \
  "#shown 1 {\"actions\": [\"positive\", \"Répondre\", \"negative\", \"Effacer\"], \"app\": \"Chat\", \"body\": \"$secret\", \"field\": null, \"from\": \"Ewa’s phone\", \"title\": \"Ama\"}" last shown
phone change 7 16 '{"app": "net.example.Chat", "title": "Ama", "message": "Plutôt 19 h", "negative": "Effacer"}'
until_is "changed there, it changes here" "#shown 1 {\"actions\": [\"negative\", \"Effacer\"], \"app\": \"Chat\", \"body\": \"Plutôt 19 h\", \"field\": null, \"from\": \"Ewa’s phone\", \"title\": \"Ama\"}" last shown
phone click 1 negative
until_is "its action reaches the phone" "#done 7 negative" last done
phone remove 7
until_is "gone there, it goes here" "#closed 1" last closed
check "what was read on the phone before is not shown" 0 "$(grep -c '"Old"' "$tmp/phone.log")"

# 4
check "the monitor of the system bus hears the questions" yes "$(grep -q WriteValue "$tmp/monitor" && echo yes || echo no)"
check "and no text of a notification" 0 "$(grep -cE 'Rendez-vous|4711|Plut|Ama|Effacer' "$tmp/monitor")"
check "nothing asked for them as signals" 0 "$(said started)"

# 5
phone add 8 0 '{"app": "net.example.Chat", "title": "Kofi", "message": "Still there"}'
until_is "one more" 3 said shown
phone leave
until_is "away, it is waited for without a name" "false||$service_id" advert
phone add 9 0 "{\"app\": \"net.example.Chat\", \"title\": \"Abena\", \"message\": \"Meanwhile\", \"date\": \"$(date +%Y%m%dT%H%M%S)\"}"
phone come
until_is "back, it says what came meanwhile" 4 said shown
check "which is this one" Abena "$(last shown | cut -d' ' -f3- | jq -r .title)"
sleep 0.5
check "and nothing twice" 4 "$(said shown)"
until_is "it is live again" "true|bench|false Ewa’s phone|true|live" alerts

# 6
check "the choice is kept for the person alone" "600 AA:BB:CC:DD:EE:0F" "$(stat -c %a "$XDG_CONFIG_HOME/grassfield/connect.json") $(jq -r '.alerts | join(" ")' "$XDG_CONFIG_HOME/grassfield/connect.json")"
acquired=$(said acquired)
kill "$service"
wait "$service" 2>/dev/null
serve
until_is "after a restart the phone is heard again" "true|bench|false Ewa’s phone|true|live" alerts
check "by a new subscription" yes "$([[ $(said acquired) -gt $acquired ]] && echo yes || echo no)"
phone add 10 0 '{"app": "net.example.Chat", "title": "Yaa", "message": "Last"}'
until_ok grep -q '"Yaa"' "$tmp/phone.log"
number=$(last shown | cut -d' ' -f2)
ask SetAlerts AA:BB:CC:DD:EE:0F false >/dev/null
until_ok grep -qx "#closed $number" "$tmp/phone.log"
check "switched off, its notifications go" yes "$(grep -qx "#closed $number" "$tmp/phone.log" && echo yes || echo no)"
until_is "and it is not heard any more" "true|bench|false Ewa’s phone|false|away" alerts
check "an address that is not a phone's is refused" yes "$([[ $(ask SetAlerts 00:00:00:00:00:01 true) == *Connect1.Error.Unknown* ]] && echo yes || echo no)"

# 7
phone obex
texts() {
  ask State | python3 -I -c 'import ast, sys; print(ast.literal_eval(sys.stdin.read())[0])' | jq -r '.alerts.phones[] | "\(.connected)|\(.messages)|\(.messagesState)"'
}
ours() { ask "$@" | python3 -I -c 'import ast, sys; print(ast.literal_eval(sys.stdin.read())[0])'; }
until_is "its messages are off" "true|false|away" texts
sleep 0.3
check "and nothing was asked for them" 0 "$(said session)"
ask SetAlerts AA:BB:CC:DD:EE:0F true >/dev/null
ask SetTexts AA:BB:CC:DD:EE:0F true >/dev/null
until_is "not allowed on the phone, that is said" "true|true|refused" texts
phone allow
until_ok is ready bash -c "sleep 0.5; $(declare -f ask ours); ours Conversations AA:BB:CC:DD:EE:0F | jq -r .state"
check "allowed there, they are read" "true|true|ready" "$(texts)"
phone text +237699123456 "On se voit à midi ?"
until_ok is 1 bash -c "$(declare -f ask ours); ours Conversations AA:BB:CC:DD:EE:0F | jq -r '.threads | length'"
check "with who writes" "Ama Mensah|On se voit à midi ?|received" "$(ours Conversations AA:BB:CC:DD:EE:0F | jq -r '.threads[0] | "\(.people[0].name)|\(.text)|\(.state)"')"
until_is "the phone's notifications are heard again" "true|bench|false Ewa’s phone|true|live" alerts
sms() { phone add "$1" 16 "{\"app\": \"com.apple.MobileSMS\", \"title\": \"Ama Mensah\", \"subtitle\": \"${3:-}\", \"message\": \"$2\", \"negative\": \"Effacer\"}"; }
phone text +237699123456 "Tu réponds ?"
sms 20 "Tu réponds ?"
until_ok grep -q '"Tu réponds ?"' "$tmp/phone.log"
check "its notification has a field" "inline-reply Reply to Ama Mensah" "$(last shown | cut -d' ' -f3- | jq -r '"\(.actions[0]) \(.field)"')"
number=$(last shown | cut -d' ' -f2)
phone reply "$number" "Oui, à midi"
until_is "the answer goes to who wrote" "#sent +237699123456 Oui, à midi" last sent
until_is "then the notification goes" "#closed $number" last closed
until_ok is "Oui, à midi" bash -c "$(declare -f ask ours); ours Conversations AA:BB:CC:DD:EE:0F | jq -r '.threads[0].text'"
check "and the answer is in the conversation" "Oui, à midi|sent" "$(ours Conversations AA:BB:CC:DD:EE:0F | jq -r '.threads[0] | "\(.text)|\(.state)"')"
check "what was answered is read on the phone" 2 "$(grep '^#read' "$tmp/phone.log" | sort -u | wc -l)"
phone text +237699123456 "Dans le groupe"
sms 21 "Dans le groupe" "Famille"
until_ok grep -q 'Dans le groupe"' "$tmp/phone.log"
check "a group has no field: the answer would go to one alone" "negative null" "$(last shown | cut -d' ' -f3- | jq -r '"\(.actions[0]) \(.field)"')"
phone end error
phone text +237699123456 "Et ce soir ?"
sms 22 "Et ce soir ?"
until_ok grep -q '"Et ce soir ?"' "$tmp/phone.log"
number=$(last shown | cut -d' ' -f2)
phone reply "$number" "Non"
until_ok grep -q 'Your reply to Ama Mensah was not sent' "$tmp/phone.log"
check "refused by the phone, that is said" yes "$(grep -q 'Your reply to Ama Mensah was not sent' "$tmp/phone.log" && echo yes || echo no)"
phone left
until_ok grep -q '^#left' "$tmp/phone.log"
check "no file of a message or of the contacts stays" "#left 0 of 3" "$(last left)"
ask SetTexts AA:BB:CC:DD:EE:0F false >/dev/null
until_is "switched off, they are forgotten" "true|false|away" texts
check "and not given any more" '{"state":"off","threads":[]}' "$(ours Conversations AA:BB:CC:DD:EE:0F)"
check "no word of a message or a name in the journal" 0 "$(grep -cE 'midi|réponds|Ama|\+237' "$tmp/connect.log")"
grep -vE "^grassfield-connect: |^$" "$tmp/connect.log" | head -5
((fail == 0)) || { echo "--- connect.log"; tail -20 "$tmp/connect.log"; echo "--- phone.log"; tail -30 "$tmp/phone.log"; }
exit $fail
