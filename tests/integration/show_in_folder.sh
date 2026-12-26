#!/usr/bin/env bash
# "Show in folder" of the Grassfield session (ADR-0082): grassfield-file-manager on a private bus of the test's own, with a stand-in
# in systemd-run's place that writes the command it gets (nothing is started, and never on the owner's bus).
#  1 the three methods: the command that shows the addresses in Files, exactly; a refused address is an error for the caller
#  2 refused outside a Grassfield session, and as a dev run on a bus that is not a private test bus
#  3 the bus: with Folio's activation file for the same name in the data directory, the file the session writes in
#    $XDG_RUNTIME_DIR/dbus-1/services wins once the bus is asked to look again (ReloadConfig), and gives the name back once removed;
#    a program that holds the name first keeps it, and grassfield-file-manager gets it when that one ends
# Needs dbus-daemon, python3 with PyGObject and the built program (GRASSFIELD_FILE_MANAGER, or apps/files/build-direct.sh with g++, Qt 6
# and KDE Frameworks 6); SKIPs without them. With dbus-broker (Arch's default): seen once on a private bus, not run here (it needs a
# systemd manager).
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/show-in-folder.XXXXXX")
. "$root/tests/integration/portal-bus.sh"
trap 'stop_bus; wait 2>/dev/null; rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
name=org.freedesktop.FileManager1

for tool in dbus-daemon python3; do command -v "$tool" >/dev/null || { echo "SKIP: show in folder: no $tool"; exit 0; }; done
python3 -I -c 'from gi.repository import Gio' 2>/dev/null || { echo "SKIP: show in folder: no PyGObject"; exit 0; }
manager=${GRASSFIELD_FILE_MANAGER:-$root/.dev/build/grassfield-file-manager}
if [[ -z ${GRASSFIELD_FILE_MANAGER:-} ]] && command -v g++ >/dev/null && [[ -e /usr/lib/cmake/KF6KIO ]]; then
  "$root/apps/files/build-direct.sh" >"$tmp/build.log" 2>&1 || { tail -5 "$tmp/build.log"; echo "FAIL: grassfield-files does not build"; exit 1; }
fi
[[ -x $manager ]] || { echo "SKIP: show in folder: grassfield-file-manager is not built"; exit 0; }

# Stand-ins: systemd-run (writes its arguments), Folio's service (owns the name and says who it is).
printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"%s/command.new" && mv "%s/command.new" "%s/command"\n' "$tmp" "$tmp" "$tmp" >"$tmp/run"
cat >"$tmp/folio" <<'PY'
import sys
from gi.repository import Gio, GLib
node = Gio.DBusNodeInfo.new_for_xml('<node><interface name="org.freedesktop.FileManager1"><method name="ShowItems"><arg type="as" direction="in"/><arg type="s" direction="in"/></method></interface></node>')
def called(bus, sender, path, interface, method, parameters, invocation):
    open(sys.argv[1], "w").write("folio\n")
    invocation.return_value(None)
def ready(bus, name):
    bus.register_object("/org/freedesktop/FileManager1", node.interfaces[0], called, None, None)
Gio.bus_own_name(Gio.BusType.SESSION, "org.freedesktop.FileManager1", Gio.BusNameOwnerFlags.NONE, ready, None, None)
GLib.MainLoop().run()
PY
chmod +x "$tmp/run"
# The bus reads the runtime directory's services first, as the session bus does (standard_session_servicedirs); the last directory
# stands for /usr/share/dbus-1/services, where Folio's file is.
mkdir -p "$tmp/dbus-1/services" "$tmp/services"
bus_conf() { printf '%s\n' '<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">' \
  '<busconfig>' '  <type>session</type>' "  <listen>$2</listen>" "  <auth>$3</auth>" "  $([[ $3 == ANONYMOUS ]] && echo '<allow_anonymous/>')" '  <standard_session_servicedirs/>' "  <servicedir>$1/services</servicedir>" \
  '  <policy context="default">' '    <allow send_destination="*" eavesdrop="true"/>' '    <allow eavesdrop="true"/>' '    <allow own="*"/>' '  </policy>' '</busconfig>'; }
printf '[D-BUS Service]\nName=%s\nExec=/usr/bin/python3 -I %s/folio %s/folio.called\n' "$name" "$tmp" "$tmp" >"$tmp/services/org.omarchy.folio.FileManager1.service"
start_bus "$tmp" || { echo "SKIP: show in folder: no private bus here"; exit 0; }

call() { # call METHOD TOKEN URI...: prints "ok" or the error's name
  DBUS_SESSION_BUS_ADDRESS=$bus python3 -I -c '
import sys
from gi.repository import Gio, GLib
try:
    Gio.bus_get_sync(Gio.BusType.SESSION).call_sync("org.freedesktop.FileManager1", "/org/freedesktop/FileManager1", "org.freedesktop.FileManager1", sys.argv[1],
        GLib.Variant("(ass)", (sys.argv[3:], sys.argv[2])), None, Gio.DBusCallFlags.NONE, 8000, None)
    print("ok")
except GLib.Error as e:
    print(Gio.DBusError.get_remote_error(e) or e.message)' "$@"; }
reload() { DBUS_SESSION_BUS_ADDRESS=$bus python3 -I -c '
from gi.repository import Gio
Gio.bus_get_sync(Gio.BusType.SESSION).call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ReloadConfig", None, None, Gio.DBusCallFlags.NONE, 5000, None)'; }
run_manager() { env -u GRASSFIELD_SESSION GRASSFIELD_DEV=1 GF_TEST_BUS=1 GF_TEST_BUS_DIR="$tmp" GRASSFIELD_FILE_MANAGER_RUN="$tmp/run" DBUS_SESSION_BUS_ADDRESS="$bus" "$manager"; }
said() { # said EXPECTED...: the stand-in got these arguments after "--"
  wait_until 3 test -s "$tmp/command" || return 1
  [[ $(sed '1,/^--$/d' "$tmp/command") == "$(printf '%s\n' "$@")" ]]
}

# --- 3a: before the session's file, the name is Folio's; with it, Grassfield's ---------------------------------------------
desc="without the session's file, the data directory's service (Folio) answers"
r=$(call ShowItems "" file:///a)
check bash -c '[[ $1 == ok ]] && [[ -s $2 ]]' _ "$r" "$tmp/folio.called"
desc="a program that holds the name first keeps it; grassfield-file-manager waits, and gets it when that one ends"
run_manager 2>"$tmp/manager.log" &
manager_pid=$!
wait_until 5 grep -q "waiting for it to end" "$tmp/manager.log"
rm -f "$tmp/folio.called"
first=$(call ShowItems "" file:///a)
kept=$([[ -s $tmp/folio.called ]] && echo folio)
pkill -f "$tmp/folio " 2>/dev/null
rm -f "$tmp/command"
sleep 0.3
second=$(call ShowItems "" file:///home/u/after.txt)
check bash -c '[[ $1 == ok && $2 == folio && $3 == ok ]]' _ "$first" "$kept" "$second"
desc="...and it then answers"
check said grassfield-files --select -- file:///home/u/after.txt

# --- 1: the methods --------------------------------------------------------------------------------------------------------
rm -f "$tmp/command"
desc="ShowItems: Files with the items to select, the token as its activation token, a \$ kept as a character"
r=$(call ShowItems tok-1 'file:///home/u/a%20b.pdf' 'file:///home/u/$HOME')
check bash -c '[[ $1 == ok ]] && grep -qx -- "--setenv=XDG_ACTIVATION_TOKEN=tok-1" "$2" && grep -qx -- "--expand-environment=no" "$2"' _ "$r" "$tmp/command"
desc="...the addresses after --, exactly"
check said grassfield-files --select -- 'file:///home/u/a%20b.pdf' 'file:///home/u/$HOME'
rm -f "$tmp/command"; call ShowFolders "" file:///home/u >/dev/null
desc="ShowFolders: Files at the folder"
check said grassfield-files -- file:///home/u
rm -f "$tmp/command"; call ShowItemProperties "" file:///home/u/a >/dev/null
desc="ShowItemProperties: the item's card"
check said grassfield-files --info -- file:///home/u/a
rm -f "$tmp/command"
desc="an address that is not a file of this computer: an error for the caller, and nothing starts"
r=$(call ShowItems "" https://example.org/a smb://nas/b file://nas/c)
check bash -c '[[ $1 == org.freedesktop.DBus.Error.InvalidArgs ]] && [[ ! -e $2 ]]' _ "$r" "$tmp/command"
kill "$manager_pid" 2>/dev/null; wait "$manager_pid" 2>/dev/null

# --- 3b: the session's activation file ---------------------------------------------------------------------------------------
printf '[D-BUS Service]\nName=%s\nExec=/usr/bin/env -u GRASSFIELD_SESSION GRASSFIELD_DEV=1 GF_TEST_BUS=1 GF_TEST_BUS_DIR=%s GRASSFIELD_FILE_MANAGER_RUN=%s/run DBUS_SESSION_BUS_ADDRESS=%s %s\n' \
  "$name" "$tmp" "$tmp" "$bus" "$manager" >"$tmp/dbus-1/services/$name.service"
reload; rm -f "$tmp/command" "$tmp/folio.called"
desc="with the session's file in the runtime directory, the bus starts Grassfield's program, not Folio"
r=$(call ShowItems "" file:///home/u/new.txt)
check bash -c '[[ $1 == ok ]] && [[ ! -e $2 ]]' _ "$r" "$tmp/folio.called"
desc="...and Files shows the file"
check said grassfield-files --select -- file:///home/u/new.txt
rm -f "$tmp/dbus-1/services/$name.service"; reload
pkill -f "^$manager" 2>/dev/null; wait_until 3 unowned "$name"
desc="the file removed with the session, the name is Folio's again"
r=$(call ShowItems "" file:///a)
check bash -c '[[ $1 == ok ]] && [[ -s $2 ]]' _ "$r" "$tmp/folio.called"

# --- 2: refusals -------------------------------------------------------------------------------------------------------------
desc="refused outside a Grassfield session, and as a dev run on a bus that is not a private test bus"
env -u GRASSFIELD_SESSION -u GRASSFIELD_DEV DBUS_SESSION_BUS_ADDRESS="$bus" "$manager" 2>/dev/null; a=$?
env -u GRASSFIELD_SESSION GRASSFIELD_DEV=1 DBUS_SESSION_BUS_ADDRESS="$bus" "$manager" 2>/dev/null; b=$?
check test "$a$b" = 22
exit $fail
