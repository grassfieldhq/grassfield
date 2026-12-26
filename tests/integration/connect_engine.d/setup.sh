# shellcheck shell=bash
# What connect_engine.sh and connect_carry.sh share: a private bus, a compositor without a screen, a notification server, the
# packaged start of the engine, a pretend phone, and the words to drive them. Sourced, with $root and $name set; SKIPs (exit 0) where
# the engine cannot run.
#
# The engine listens on the network: this runs in a network of its own (unshare, or a machine with a loopback only), or in a
# throwaway container. The person's own devices are never seen.
[[ -x /usr/bin/kdeconnectd ]] || { echo "SKIP $name: kdeconnect is not installed"; exit 0; }
for tool in dbus-daemon gdbus openssl jq python3 ${clipboard:+sway wl-copy bsdtar} $([[ -n ${clipboard:-} ]] || echo weston); do
  command -v "$tool" >/dev/null || { echo "SKIP $name: $tool is not installed"; exit 0; }
done
if [[ $(ls /sys/class/net) != lo && ! -e /.dockerenv && ! -e /run/.containerenv ]]; then
  # A new user and network namespace: its loopback is down until someone brings it up.
  if [[ ${GF_CONNECT_NETNS:-} != 1 ]] && unshare -rn true 2>/dev/null; then
    GF_CONNECT_NETNS=1 exec unshare -rn bash -c 'ip link set lo up && mount -t sysfs none /sys 2>/dev/null; exec bash "$0"' "$(realpath "$0")"
  fi
  [[ ${GF_CONNECT_NETNS:-} == 1 ]] || { echo "SKIP $name: no network of its own here (unshare -rn)"; exit 0; }
fi
# shellcheck disable=SC2154 # $root and $name are the test's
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

# A Wayland compositor without a screen, as in the session: how Qt opens a file depends on the platform. For the clipboard
# ($clipboard, set by the test) one that lets a program without a window read and write it, as Hyprland does and weston does not.
if [[ -n ${clipboard:-} ]]; then
  # A copy: the installed one may hold a file capability, which a container or a user namespace cannot give.
  cp "$(command -v sway)" "$tmp/sway"
  : >"$tmp/sway.conf"
  env -u WAYLAND_DISPLAY WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman "$tmp/sway" --config "$tmp/sway.conf" >"$tmp/weston.log" 2>&1 &
  pids+=($!)
  found_display() { WAYLAND_DISPLAY=$(cd "$XDG_RUNTIME_DIR" && compgen -G 'wayland-*' | grep -v lock | head -1); [[ -n $WAYLAND_DISPLAY ]]; }
else
  env -u WAYLAND_DISPLAY weston --backend=headless --socket=connect --no-config >"$tmp/weston.log" 2>&1 &
  pids+=($!)
  found_display() { test -S "$XDG_RUNTIME_DIR/connect"; }
fi
until_ok found_display || { echo "SKIP $name: no Wayland compositor here"; exit 0; }

# The notification server: one line of JSON for each notification, and for each one closed. org.grassfield.Test1 on the same object does what
# a person would: Reply(number, text), Act(number, action), Close(number).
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
</interface><interface name="org.grassfield.Test1">
<method name="Reply"><arg type="u" direction="in"/><arg type="s" direction="in"/></method>
<method name="Act"><arg type="u" direction="in"/><arg type="s" direction="in"/></method>
<method name="Close"><arg type="u" direction="in"/></method>
</interface></node>"""
def tell(signal, signature, *values):
    bus.emit_signal(None, "/org/freedesktop/Notifications", "org.freedesktop.Notifications", signal, GLib.Variant(signature, values))
def call(bus, sender, path, interface, method, args, invocation):
    if method == "Notify":
        a = args.unpack()
        number = a[1] or shown[0] + 1
        shown[0] = max(shown[0], number)
        hints = {k: v for k, v in a[6].items() if isinstance(v, (str, int, bool))}
        out.write(json.dumps({"app": a[0], "title": a[3], "body": a[4], "actions": a[5], "number": number, "hints": hints}) + "\n")
        invocation.return_value(GLib.Variant("(u)", (number,)))
    elif method == "CloseNotification":
        out.write(json.dumps({"title": "", "closed": args.unpack()[0]}) + "\n")
        invocation.return_value(None)
    elif method == "Reply":
        tell("NotificationReplied", "(us)", *args.unpack())
        invocation.return_value(None)
    elif method == "Act":
        tell("ActionInvoked", "(us)", *args.unpack())
        invocation.return_value(None)
    elif method == "Close":
        tell("NotificationClosed", "(uu)", args.unpack()[0], 2)
        invocation.return_value(None)
    elif method == "GetCapabilities":
        invocation.return_value(GLib.Variant("(as)", (["body", "actions", "persistence", "inline-reply"],)))
    elif method == "GetServerInformation":
        invocation.return_value(GLib.Variant("(ssss)", ("test", "test", "1", "1.2")))
    else:
        invocation.return_value(None)
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
for interface in Gio.DBusNodeInfo.new_for_xml(xml).interfaces:
    bus.register_object("/org/freedesktop/Notifications", interface, call, None, None)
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
sed -e "s|/usr/lib/grassfield/connect|$tmp/lib|g" -e "s|/usr/share/grassfield/connect|$root/packaging/connect|" "$root/packaging/connect/grassfield-connect-engine" >"$tmp/engine"
sed -e "s|/proc/self/cgroup|$tmp/cgroup|" -e "s|^if |echo \"\$*\" >>$tmp/opened; if |" -e "s|/usr/bin/xdg-open|/bin/false|" "$root/packaging/connect/xdg-open" >"$tmp/lib/xdg-open"
chmod +x "$tmp/engine" "$tmp/lib/xdg-open"
# A phone's files are mounted by a pretend sshfs: no container has /dev/fuse. It writes its command and the password, and is "mounted"
# ($tmp/mounts) as long as it runs, one second after the engine started it. The two in front of it are the package's.
mkdir -p "$tmp/bin"
for one in sshfs fusermount; do
  sed -e "s|/proc/self/cgroup|$tmp/cgroup|" -e "s|/proc/self/mountinfo|$tmp/mounts|" -e "s|/usr/bin/|$tmp/bin/|" "$root/packaging/connect/$one" >"$tmp/lib/$one"
done
sed "s|@T@|$tmp|" >"$tmp/bin/sshfs" <<'PRETEND'
#!/bin/bash
t=@T@
read -r password
echo "$* password=$password" >>"$t/sshfs"
sleep 1
mkdir -p "$2/storage/emulated/0/DCIM"
echo "36 35 0:50 / $2 rw,nosuid,nodev - fuse.sshfs $1 rw" >>"$t/mounts"
exec sleep 600
PRETEND
sed "s|@T@|$tmp|" >"$tmp/bin/fusermount3" <<'PRETEND'
#!/bin/bash
t=@T@
echo "fusermount3 $*" >>"$t/sshfs"
sed -i "\\| ${!#} |d" "$t/mounts"
PRETEND
chmod +x "$tmp/lib/sshfs" "$tmp/lib/fusermount" "$tmp/bin/sshfs" "$tmp/bin/fusermount3"
touch "$tmp/sshfs" "$tmp/mounts"
export GRASSFIELD_CONNECT_MOUNTS=$tmp/mounts
# The plugins without code by which the engine tells what another computer can do: built beside the service (build-direct.sh, or CMake).
mkdir -p "$tmp/lib/plugins/kdeconnect"
for marker in "$(dirname "$bin")"/{connect-plugins/kdeconnect/,}grassfield_{connect,pointer}.so; do
  [[ ! -e $marker ]] || cp "$marker" "$tmp/lib/plugins/kdeconnect/"
done
for types in "$(dirname "$bin")"/{connect-plugins/,}engine-types.so; do
  [[ ! -e $types ]] || cp "$types" "$tmp/lib/"
done
export GRASSFIELD_CONNECT_INPUT=${GRASSFIELD_CONNECT_INPUT:-$(dirname "$bin")/grassfield-connect-input}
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
finish() {
  ((fail == 0)) || { echo "--- connect.log"; cat "$tmp/connect.log"; echo "--- phone.log"; tail -20 "$tmp/phone.log"; echo "--- engine.log"; tail -"${GF_CONNECT_TAIL:-20}" "$tmp/engine.log"; echo "--- notices"; cat "$tmp/notices"; }
  exit "$fail"
}
enabled() { sed -n 's/^\(kdeconnect_[a-z_]*\)Enabled=true$/\1/p' "$XDG_CONFIG_HOME/kdeconnect/$1/config" | sort | tr '\n' ' '; }
open_at_pairing="kdeconnect_battery kdeconnect_findmyphone kdeconnect_mpriscontrol kdeconnect_mprisremote kdeconnect_notifications kdeconnect_sftp kdeconnect_share kdeconnect_telephony "
