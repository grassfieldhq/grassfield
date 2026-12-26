#!/usr/bin/env bash
# grassfield-connect with the real engine (KDE Connect's kdeconnectd) and a pretend phone, on a private bus (ADR-0093).
#
#   1  every plugin of the installed engine has a decision in bridges/connect/src/Policy.cpp
#   2  a device paired before Connect was turned on has the policy in its file before the engine starts
#   3  a phone asks: one notification, ours, without Accept; the code is in the state; the permissions are written; nothing is paired
#   4  the answer from the pane pairs it; only the open plugins are loaded; a refused kind of packet changes nothing
#   5  a file arrives; its sender's "open it" is not obeyed; one notification
#   6  a permission closes and stays closed after both restart; ring reaches the phone; Unpair
#
# The engine listens on the network: this runs in a network of its own (unshare, or a machine with a loopback only), or in a
# throwaway container. SKIPs (exit 0) elsewhere and without the engine. The person's own devices are never seen.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
name=connect_engine
[[ -x /usr/bin/kdeconnectd ]] || { echo "SKIP $name: kdeconnect is not installed"; exit 0; }
for tool in dbus-daemon gdbus openssl jq python3 weston; do
  command -v "$tool" >/dev/null || { echo "SKIP $name: $tool is not installed"; exit 0; }
done
if [[ $(ls /sys/class/net) != lo && ! -e /.dockerenv && ! -e /run/.containerenv ]]; then
  # A new user and network namespace: its loopback is down until someone brings it up.
  if [[ ${GF_CONNECT_NETNS:-} != 1 ]] && unshare -rn true 2>/dev/null; then
    GF_CONNECT_NETNS=1 exec unshare -rn bash -c 'ip link set lo up && mount -t sysfs none /sys 2>/dev/null; exec bash "$0"' "$(realpath "$0")"
  fi
  [[ ${GF_CONNECT_NETNS:-} == 1 ]] || { echo "SKIP $name: no network of its own here (unshare -rn)"; exit 0; }
fi
bin=${GRASSFIELD_CONNECT:-$root/.dev/build/grassfield-connect}
[[ -x $bin ]] || "$root/bridges/connect/build-direct.sh" >/dev/null 2>&1 || { echo "FAIL $name: the service does not build"; exit 1; }

tmp=$(mktemp -d)
pids=()
fail=0
cleanup() {
  local p
  exec 7>&- 2>/dev/null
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

export HOME=$tmp/home XDG_CONFIG_HOME=$tmp/config XDG_DATA_HOME=$tmp/data XDG_CACHE_HOME=$tmp/cache XDG_RUNTIME_DIR=$tmp/run
export LANG=C.UTF-8 LC_ALL=C.UTF-8 QT_QPA_PLATFORM=wayland WAYLAND_DISPLAY=connect QT_FORCE_STDERR_LOGGING=1 GRASSFIELD_DEV=1
unset GRASSFIELD_SESSION DISPLAY NOTIFY_SOCKET
mkdir -p "$HOME/Downloads" "$XDG_CONFIG_HOME" "$XDG_RUNTIME_DIR" "$tmp/phone"
chmod 700 "$XDG_RUNTIME_DIR"
printf 'XDG_DOWNLOAD_DIR="%s"\n' "$HOME/Downloads" >"$XDG_CONFIG_HOME/user-dirs.dirs"
export DBUS_SESSION_BUS_ADDRESS=unix:path=$tmp/bus
# No activatable service: nothing but what this test starts.
sed "s|@BUS@|$tmp/bus|" >"$tmp/bus.conf" <<'X'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig><type>session</type><listen>unix:path=@BUS@</listen><auth>EXTERNAL</auth>
<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>
X
dbus-daemon --config-file="$tmp/bus.conf" --nofork >"$tmp/bus.log" 2>&1 &
pids+=($!)
until_ok test -S "$tmp/bus" || { echo "SKIP $name: no private bus here"; exit 0; }

# A Wayland compositor without a screen, as in the session: how Qt opens a file depends on the platform.
env -u WAYLAND_DISPLAY weston --backend=headless --socket=connect --no-config >"$tmp/weston.log" 2>&1 &
pids+=($!)
until_ok test -S "$XDG_RUNTIME_DIR/connect" || { echo "SKIP $name: no Wayland compositor here"; exit 0; }

# The notification server: one line of JSON for each notification.
python3 -I - "$tmp/notices" <<'X' &
import json, sys
import gi
from gi.repository import Gio, GLib
out, shown = open(sys.argv[1], "a", buffering=1), [0]
xml = """<node><interface name="org.freedesktop.Notifications">
<method name="Notify"><arg type="s" direction="in"/><arg type="u" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="as" direction="in"/><arg type="a{sv}" direction="in"/><arg type="i" direction="in"/><arg type="u" direction="out"/></method>
<method name="CloseNotification"><arg type="u" direction="in"/></method>
<method name="GetCapabilities"><arg type="as" direction="out"/></method>
<method name="GetServerInformation"><arg type="s" direction="out"/><arg type="s" direction="out"/><arg type="s" direction="out"/><arg type="s" direction="out"/></method>
</interface></node>"""
def call(bus, sender, path, interface, method, args, invocation):
    if method == "Notify":
        shown[0] += 1
        a = args.unpack()
        out.write(json.dumps({"app": a[0], "title": a[3], "body": a[4], "actions": a[5]}) + "\n")
        invocation.return_value(GLib.Variant("(u)", (shown[0],)))
    elif method == "GetCapabilities":
        invocation.return_value(GLib.Variant("(as)", (["body", "actions", "persistence"],)))
    elif method == "GetServerInformation":
        invocation.return_value(GLib.Variant("(ssss)", ("test", "test", "1", "1.2")))
    else:
        invocation.return_value(None)
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
bus.register_object("/org/freedesktop/Notifications", Gio.DBusNodeInfo.new_for_xml(xml).interfaces[0], call, None, None)
Gio.bus_own_name_on_connection(bus, "org.freedesktop.Notifications", 0, None, None)
GLib.MainLoop().run()
X
pids+=($!)
touch "$tmp/notices"
owned() { [[ $(gdbus call --session --dest org.freedesktop.DBus --object-path / --method org.freedesktop.DBus.NameHasOwner "$1") == "(true,)" ]]; }
until_ok owned org.freedesktop.Notifications || { echo "SKIP $name: no fake notification server (python-gobject)"; exit 0; }

# The packaged start of the engine, with the paths of this test. The cgroup is the one it has in the session.
mkdir -p "$tmp/lib"
echo '0::/user.slice/user-1000.slice/user@1000.service/session.slice/grassfield-connect-engine.service' >"$tmp/cgroup"
sed -e "s|/usr/lib/grassfield/connect|$tmp/lib|" -e "s|/usr/share/grassfield/connect|$root/packaging/connect|" "$root/packaging/connect/grassfield-connect-engine" >"$tmp/engine"
sed -e "s|/proc/self/cgroup|$tmp/cgroup|" -e "s|^if |echo \"\$*\" >>$tmp/opened; if |" -e "s|/usr/bin/xdg-open|/bin/false|" "$root/packaging/connect/xdg-open" >"$tmp/lib/xdg-open"
chmod +x "$tmp/engine" "$tmp/lib/xdg-open"
touch "$tmp/opened"

K=/modules/kdeconnect
engine() { gdbus call --session --timeout 5 --dest org.kde.kdeconnect --object-path "$1" --method "${@:2}"; }
connect() { gdbus call --session --timeout 8 --dest org.grassfield.Connect1 --object-path /org/grassfield/Connect1 --method "org.grassfield.Connect1.$1" "${@:2}" 2>&1; }
state() { # <jq filter>
  gdbus call --session --timeout 5 --dest org.grassfield.Connect1 --object-path /org/grassfield/Connect1 --method org.grassfield.Connect1.State 2>/dev/null \
    | python3 -I -c 'import ast, sys; print(ast.literal_eval(sys.stdin.read())[0])' | jq -r "$1"
}
phone_is() { [[ $(state ".devices[] | select(.id == \"$phone\") | $1") == "$2" ]]; }
start_connect() { "$bin" >>"$tmp/connect.log" 2>&1 & connect_pid=$!; pids+=($!); until_ok owned org.grassfield.Connect1; }
start_engine() { "$tmp/engine" >>"$tmp/engine.log" 2>&1 & engine_pid=$!; pids+=($!); until_ok owned org.kde.kdeconnect; }
start_phone() { # reads its commands from descriptor 7
  mkfifo "$tmp/say.$1"
  python3 -I "$root/tests/fixtures/fake-connect-phone.py" 127.0.0.1 "$self" "$tmp/phone" <"$tmp/say.$1" >>"$tmp/phone.log" 2>&1 &
  pids+=($!)
  exec 7>"$tmp/say.$1"
  until_ok grep -q '^connected' "$tmp/phone.log"
}
enabled() { sed -n 's/^\(kdeconnect_[a-z_]*\)Enabled=true$/\1/p' "$XDG_CONFIG_HOME/kdeconnect/$1/config" | sort | tr '\n' ' '; }
open_at_pairing="kdeconnect_battery kdeconnect_findmyphone kdeconnect_mpriscontrol kdeconnect_mprisremote kdeconnect_notifications kdeconnect_share "

# 1
check "every plugin of the engine is reviewed" "" "$(comm -3 <(find /usr/lib/qt6/plugins/kdeconnect -maxdepth 1 -name 'kdeconnect_*.so' -printf '%f\n' | sed 's/\.so$//' | sort) \
  <(grep -o 'kdeconnect_[a-z_]*' "$root/bridges/connect/src/Policy.cpp" | sort -u) | tr -d '\t' | tr '\n' ' ')"

# 2
old=0123456789abcdef0123456789abcdef
mkdir -p "$XDG_CONFIG_HOME/kdeconnect"
printf '[%s]\nname=Old phone\ntype=phone\n' "$old" >"$XDG_CONFIG_HOME/kdeconnect/trusted_devices"
start_connect || { echo "FAIL $name: the service does not start"; cat "$tmp/connect.log"; exit 1; }
check "the policy of a known device is written before the engine starts" "$open_at_pairing" "$(enabled "$old")"
check "without the engine, the state says so" false "$(state .engine)"
rm "$XDG_CONFIG_HOME/kdeconnect/trusted_devices"
start_engine || { echo "FAIL $name: the engine does not start"; tail "$tmp/engine.log"; exit 1; }

# 3
self=$(engine "$K" org.kde.kdeconnect.daemon.selfId | tr -d "(',)")
start_phone 1 || { echo "FAIL $name: the phone cannot connect"; cat "$tmp/phone.log" "$tmp/engine.log"; exit 1; }
phone=$(sed -n 's/^connected //p' "$tmp/phone.log")
until_ok phone_is .pairing none
check "a device nearby is listed" "Test phone,phone,true" "$(state ".devices[] | select(.id == \"$phone\") | [.name, .kind, .reachable] | join(\",\")")"
echo pair >&7
until_ok phone_is .pairing asking
until_ok test -s "$tmp/notices"
sleep 0.5 # the engine's own question would come with ours
check "one question, ours, without an answer in it" "1|“Test phone” wants to connect|default" "$(jq -rs '"\(length)|\(.[0].title)|\(.[0].actions[0])"' "$tmp/notices")"
check "the code to compare is there" 8 "$(state ".devices[] | select(.id == \"$phone\") | .code | length")"
check "the permissions are written before the answer" "$open_at_pairing" "$(enabled "$phone")"
check "nothing is paired" false "$(engine "$K/devices/$phone" org.freedesktop.DBus.Properties.Get org.kde.kdeconnect.device isPaired | grep -o 'true\|false')"

# 4
check "the pane's answer" "()" "$(connect AnswerPairing "$phone" true)"
until_ok phone_is .pairing paired
check "it is paired" paired "$(state ".devices[] | select(.id == \"$phone\") | .pairing")"
echo "battery 64" >&7
until_ok phone_is .battery 64
check "its battery" 64 "$(state ".devices[] | select(.id == \"$phone\") | .battery")"
loaded() { engine "$K/devices/$phone" org.kde.kdeconnect.device.loadedPlugins | grep -o 'kdeconnect_[a-z_]*' | sort | tr '\n' ' '; }
check "only the open plugins run" "$open_at_pairing" "$(loaded)"
echo 'send kdeconnect.clipboard {"content": "from the phone"}' >&7
echo 'send kdeconnect.runcommand.request {"requestCommandList": true}' >&7
echo 'send kdeconnect.mousepad.request {"dx": 10, "dy": 10}' >&7
echo 'send kdeconnect.lock.request {"setLocked": false}' >&7

# 5
echo 'file from phone.txt open' >&7
until_ok test -s "$HOME/Downloads/from phone.txt"
check "a file arrives" "hello from the phone" "$(cat "$HOME/Downloads/from phone.txt" 2>/dev/null)"
until_ok test -s "$tmp/opened"
check "its sender asked to open it" "file://$HOME/Downloads/from%20phone.txt" "$(cat "$tmp/opened")"
check "which was not obeyed" 1 "$(grep -c 'a sender asked to open' "$tmp/engine.log")"
arrived() { [[ $(jq -rs 'map(select(.title | startswith("Received"))) | length' "$tmp/notices") == 1 ]]; }
until_ok arrived
check "one notification for it" "Received from “Test phone”|from phone.txt|open,Open,show,Show in Folder" "$(jq -rs 'map(select(.title | startswith("Received")))[] | "\(.title)|\(.body)|\(.actions | join(","))"' "$tmp/notices")"
check "the refused packets said nothing back" "" "$(grep -o '^<< kdeconnect.\(runcommand\|clipboard\|lock\)' "$tmp/phone.log" | head -1)"

# 6
check "files are switched off" "()" "$(connect SetPermission "$phone" files false)"
check "at once" "${open_at_pairing/kdeconnect_share /}" "$(loaded)"
echo 'file late.txt quiet' >&7
check "a plugin outside the switches is refused" 1 "$(connect SetPermission "$phone" mousepad true | grep -c Error.Unknown)"
check "ring" "()" "$(connect Ring "$phone")"
until_ok grep -q '^<< kdeconnect.findmyphone.request' "$tmp/phone.log"
check "the phone rings" 1 "$(grep -c '^<< kdeconnect.findmyphone.request' "$tmp/phone.log")"
check "no file came while files were off" no "$([[ -e $HOME/Downloads/late.txt ]] && echo yes || echo no)"
kill "$engine_pid" "$connect_pid"
wait "$engine_pid" "$connect_pid" 2>/dev/null
start_connect
start_engine
start_phone 2
until_ok phone_is .reachable true
check "the choice is kept after a restart" "${open_at_pairing/kdeconnect_share /}" "$(enabled "$phone")"
check "Unpair" "()" "$(connect Unpair "$phone")"
until_ok phone_is .pairing none
check "it is a stranger again" none "$(state ".devices[] | select(.id == \"$phone\") | .pairing")"

((fail == 0)) || { echo "--- connect.log"; cat "$tmp/connect.log"; echo "--- phone.log"; tail -20 "$tmp/phone.log"; echo "--- engine.log"; tail -"${GF_CONNECT_TAIL:-20}" "$tmp/engine.log"; echo "--- notices"; cat "$tmp/notices"; }
exit "$fail"
