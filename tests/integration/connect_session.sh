#!/usr/bin/env bash
# Between two Grassfield computers, with the real engine and a pretend one (ADR-0093 lot C4; docs/specs/connect.md CN-14, CN-15):
#
#   1  the two know each other by a plugin without code that the engine lists and never loads
#   2  Continue on: a document that an app here shows is offered there, and sent when it is asked for; nothing else can be asked for
#   3  what the other one offers shows as a notice; a click fetches the document and tells the shell to open it: no program starts by itself
#   4  the session here: refused while its switch is off; allowed, the other one gets what the shell and the apps say, and no path
#   5  the session there: its list reaches the shell, and what is chosen comes
#
# Two Python programs stand for the shell on its socket (connect/1) and for an app that says what it shows (apps/shownwindows.h).
# Where it runs: tests/integration/connect_engine.d/setup.sh.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
name=connect_session
# shellcheck source=tests/integration/connect_engine.d/setup.sh
source "$root/tests/integration/connect_engine.d/setup.sh"
[[ -e $tmp/lib/plugins/kdeconnect/grassfield_connect.so ]] || { echo "FAIL $name: the engine's plugin is not built"; exit 1; }

export GRASSFIELD_CONNECT_SOCKET=$XDG_RUNTIME_DIR/grassfield/connect.sock
mkdir -p "$XDG_RUNTIME_DIR/grassfield"
start_connect || { echo "FAIL $name: the service does not start"; cat "$tmp/connect.log"; exit 1; }
start_engine || { echo "FAIL $name: the engine does not start"; tail "$tmp/engine.log"; exit 1; }
self=$(engine "$K" org.kde.kdeconnect.daemon.selfId | tr -d "(',)")

# The shell: writes what it is told to $tmp/shell, says each line of descriptor 6.
mkfifo "$tmp/shell.say"
python3 -I - "$GRASSFIELD_CONNECT_SOCKET" "$tmp/shell" "$tmp/shell.say" <<'P' &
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
P
pids+=($!)
touch "$tmp/shell"
exec 6>"$tmp/shell.say"
echo '{"type":"hello","v":"connect/1"}' >&6
echo '{"type":"lock","locked":false}' >&6

# The app: its process shows a document at its page 7.
mkdir -p "$HOME/Documents"
printf 'the report\n' >"$HOME/Documents/report.pdf"
printf 'not yours\n' >"$HOME/Documents/secret.txt"
python3 -I - "$HOME/Documents/report.pdf" >"$tmp/app" <<'P' &
import json, os, sys
from gi.repository import Gio, GLib
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
node = Gio.DBusNodeInfo.new_for_xml('<node><interface name="org.grassfield.Shown1"><method name="Windows"><arg type="s" direction="out"/></method></interface></node>')
said = json.dumps([{"title": "report.pdf", "url": "file://" + sys.argv[1], "page": 7, "key": True}])
bus.register_object("/org/grassfield/Shown", node.interfaces[0], lambda *a: a[-1].return_value(GLib.Variant("(s)", (said,))), None, None)
Gio.bus_own_name_on_connection(bus, f"org.grassfield.Shown.p{os.getpid()}", 0, lambda *a: print("ready", flush=True), None)
GLib.MainLoop().run()
P
app=$!
pids+=("$app")
until_ok grep -q ready "$tmp/app"

GF_PHONE_GRASSFIELD=1 start_phone 1 || { echo "FAIL $name: the other computer cannot connect"; cat "$tmp/phone.log" "$tmp/engine.log"; exit 1; }
phone=$(sed -n 's/^connected //p' "$tmp/phone.log")
echo pair >&7
until_ok phone_is .pairing asking
connect AnswerPairing "$phone" true >/dev/null
until_ok phone_is .pairing paired

# What the shell was told: the last line that $1 selects. What the other computer was told: the same.
shell() { jq -rs "map(select($1)) | last | $2" "$tmp/shell"; }
told() { jq -es "map(select($1)) | length > 0" "$tmp/shell"; }
there() { sed -n 's/^said //p' "$tmp/phone.log" | jq -rs "map(select($1)) | last | $2"; }
said() { sed -n 's/^said //p' "$tmp/phone.log" | jq -es "map(select($1)) | length > 0"; }
notice() { jq -es "map(select((.title // \"\") | contains(\"$1\"))) | length > 0" "$tmp/notices"; }
window="{\"app\":\"org.grassfield.Preview\",\"name\":\"Preview\",\"title\":\"report.pdf\",\"pid\":$app,\"url\":\"\"}"

# 1
until_ok told '.type == "state" and .devices != [] and (.devices[0].can | index("session")) != null'
check "a Grassfield computer is known as one" "Test computer|ring,files,session" "$(shell '.type == "state" and .devices != []' '.devices[0] | "\(.name)|\(.can | join(","))"')"
check "its plugin is listed, never loaded" "yes no" \
  "$(gdbus call --session --dest org.kde.kdeconnect --object-path "$K/devices/$phone" --method org.freedesktop.DBus.Properties.Get org.kde.kdeconnect.device supportedPlugins | grep -q grassfield_connect && echo yes || echo no) $(engine "$K/devices/$phone" org.kde.kdeconnect.device.loadedPlugins | grep -q grassfield_connect && echo yes || echo no)"
check "the session here is closed at pairing" false "$(state ".devices[] | select(.id == \"$phone\") | .allowed.session")"

# 2
echo "{\"type\":\"continue\",\"device\":\"$phone\",\"seq\":0,\"window\":$window}" >&6
until_ok said '.type == "offer"'
check "Continue on: the document, its page, no path of this computer but the one from the home folder" "file report.pdf 7 Documents/report.pdf 11" \
  "$(there '.type == "offer"' '.desktops[0].items[0] | "\(.kind) \(.file) \(.page) \(.home) \(.size)"')"
offer=$(there '.type == "offer"' .id)
echo "say {\"type\":\"got\",\"id\":\"$offer\"}" >&7
echo "say {\"type\":\"fetch\",\"id\":\"$offer\",\"item\":0}" >&7
until_ok grep -q '^received report.pdf 11' "$tmp/phone.log"
check "sent when it is asked for" "the report" "$(cat "$tmp/phone/received/report.pdf" 2>&1)"
echo "say {\"type\":\"fetch\",\"id\":\"0000000000000000\",\"item\":0}" >&7
echo "say {\"type\":\"fetch\",\"id\":\"$offer\",\"item\":1}" >&7
until_ok said '.type == "no" and .item == 1'
check "nothing that was not offered" "gone gone 1" "$(there '.type == "no" and .id == "0000000000000000"' .why) $(there '.type == "no" and .item == 1' .why) $(grep -c '^received' "$tmp/phone.log")"

# 3
: >"$tmp/shell"
item='{"app":"org.grassfield.Preview","name":"Preview","title":"Plan of the hall","kind":"file","file":"plan.png","size":21,"modified":1700000000000,"page":0}'
echo "say {\"type\":\"offer\",\"id\":\"00000000000000aa\",\"desktops\":[{\"name\":\"\",\"items\":[$item]}]}" >&7
until_ok notice "Plan of the hall"
until_ok said '.type == "got" and .id == "00000000000000aa"'
check "what is offered there shows here, and it is told so" true "$(said '.type == "got" and .id == "00000000000000aa"')"
sleep 0.5
check "nothing is fetched before a click" false "$(said '.type == "fetch"')"
number=$(jq -rs 'map(select((.title // "") | contains("Plan of the hall")))[-1].number' "$tmp/notices")
gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications --method org.grassfield.Test1.Act "$number" default >/dev/null
until_ok said '.type == "fetch" and .id == "00000000000000aa" and .item == 0'
echo "file plan.png open" >&7
until_ok told '.type == "open"'
check "a click brings it, and the shell opens it" "file|$HOME/Downloads/plan.png|org.grassfield.Preview|true|" "$(shell '.type == "open"' '"\(.kind)|\(.path)|\(.app)|\(.safe)|\(.id)"')"
echo "say {\"type\":\"offer\",\"id\":\"00000000000000ab\",\"desktops\":[{\"name\":\"\",\"items\":[{\"app\":\"x\",\"kind\":\"url\",\"title\":\"A page\",\"url\":\"file:///etc/passwd\"}]}]}" >&7
sleep 0.5
check "an address that is not a page of the web is not offered" false "$(notice 'A page')"
check "the sender's own wish to have it opened stays refused: the shell opens" 1 "$(grep -c 'not opened' "$tmp/engine.log")"
check "no message is left in Downloads" "plan.png" "$(ls "$HOME/Downloads")"

# 4
echo 'say {"type":"ask","id":"00000000000000b1"}' >&7
until_ok said '.type == "no" and .id == "00000000000000b1"'
check "the session here is refused while its switch is off" closed "$(there '.type == "no" and .id == "00000000000000b1"' .why)"
check "and the shell is not even asked" false "$(told '.type == "windows"')"
check "its switch" "()" "$(connect SetPermission "$phone" session true)"
echo 'say {"type":"ask","id":"00000000000000b2"}' >&7
until_ok told '.type == "windows" and .id == "00000000000000b2"'
# One window is of an app without a proper name (a program of the person's own): nothing there could open it.
echo "{\"type\":\"windows\",\"id\":\"00000000000000b2\",\"desktops\":[{\"name\":\"Work\",\"windows\":[{\"app\":\"my program!\",\"name\":\"\",\"title\":\"strange\",\"pid\":1,\"url\":\"\"},$window,{\"app\":\"org.example.Editor\",\"name\":\"Editor\",\"title\":\"draft\",\"pid\":1,\"url\":\"\"}]}]}" >&6
until_ok said '.type == "session"'
check "what the shell and the apps say reaches it" "Work: file report.pdf 7, app draft" \
  "$(there '.type == "session"' '.desktops[0] | "\(.name): \(.items[0].kind) \(.items[0].file) \(.items[0].page), \(.items[1].kind) \(.items[1].title)"')"
check "but a window that nothing could open there" false "$(said '.type == "session" and (tostring | contains("strange"))')"
echo 'say {"type":"fetch","id":"00000000000000b2","item":0}' >&7
received_again() { [[ $(grep -c '^received report.pdf 11' "$tmp/phone.log") == 2 ]]; }
until_ok received_again
check "and each number is still that of its document" 2 "$(grep -c '^received report.pdf 11' "$tmp/phone.log")"
check "without a path of the disk" 0 "$(sed -n 's/^said //p' "$tmp/phone.log" | grep -c "$HOME")"
connect SetPermission "$phone" session false >/dev/null
echo 'say {"type":"fetch","id":"00000000000000b2","item":0}' >&7
until_ok said '.type == "no" and .id == "00000000000000b2"'
check "switched off again, its documents are closed too" closed "$(there '.type == "no" and .id == "00000000000000b2"' .why)"

# 5
: >"$tmp/shell"
echo "{\"type\":\"ask-session\",\"device\":\"$phone\",\"seq\":9}" >&6
until_ok said '.type == "ask"'
ask=$(there '.type == "ask"' .id)
echo "say {\"type\":\"session\",\"id\":\"$ask\",\"desktops\":[{\"name\":\"Mail\",\"items\":[{\"app\":\"org.example.Mail\",\"kind\":\"app\",\"title\":\"\"},$item,{\"app\":\"org.grassfield.Files\",\"kind\":\"folder\",\"title\":\"Nowhere\",\"home\":\"Nowhere\"}]}]}" >&7
until_ok told '.type == "answer" and .seq == 9'
check "the session there reaches the shell, with what becomes of each thing here" "Mail: app here, file copy, folder absent|" \
  "$(shell '.type == "session"' '.desktops[0] | "\(.name): " + ([.items[] | "\(.kind) \(.standing)"] | join(", "))')|$(shell '.type == "answer" and .seq == 9' .error)"
echo "{\"type\":\"take\",\"device\":\"$phone\",\"seq\":0,\"id\":\"$ask\",\"items\":[0,1,2]}" >&6
until_ok said ".type == \"fetch\" and .id == \"$ask\""
echo "file plan.png open" >&7
opened() { [[ $(jq -s 'map(select(.type == "open")) | length' "$tmp/shell") == 2 ]]; }
until_ok opened
check "what is chosen opens: the app at once, the document when it came, not the folder that is not here" "0 app org.example.Mail , 1 file org.grassfield.Preview $HOME/Downloads/plan (1).png" \
  "$(jq -rs 'map(select(.type == "open")) | map("\(.item) \(.kind) \(.app) \(.path)") | join(", ")' "$tmp/shell")"

finish
