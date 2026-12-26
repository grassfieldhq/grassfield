#!/usr/bin/env bash
# Test for shell/services/show-items.sh (Search's Ctrl+Return): an item is shown selected through org.freedesktop.FileManager1 when a program
# of Grassfield answers it, now or on demand; any other file manager is left alone and Files itself shows the item (--select). busctl and
# Files are stand-ins that record their arguments.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
mkdir -p "$root/.dev"
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-$root/.dev}/show-items.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
script=$root/shell/services/show-items.sh
fails=0
check() { # <name> <0 = pass>
  if [[ $2 == 0 ]]; then echo "PASS show-items: $1"; else echo "FAIL show-items: $1"; fails=1; fi
}
mkdir -p "$tmp/bin" "$tmp/run/dbus-1/services" "$tmp/data/dbus-1/services" "$tmp/d"
# HOLDER: the program that holds the name ("" for none); REFUSES=1: the call fails.
cat >"$tmp/bin/busctl" <<'S'
#!/bin/sh
printf '%s\n' "$*" >>"$CALLS"
case $* in
  *" status "*) [ -n "${HOLDER:-}" ] || exit 1; echo "PID=1"; echo "Exe=$HOLDER" ;;
  *) [ -z "${REFUSES:-}" ] ;;
esac
S
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/files.calls"\n' "$tmp" >"$tmp/bin/files"
chmod +x "$tmp/bin"/*
export CALLS=$tmp/bus.calls GRASSFIELD_FILES_BIN=$tmp/bin/files PATH=$tmp/bin:$PATH XDG_RUNTIME_DIR=$tmp/run XDG_DATA_HOME=$tmp/data XDG_DATA_DIRS=$tmp/none
url="file://$tmp/d/a%20b.txt"
call="--user --timeout=5 call org.freedesktop.FileManager1 /org/freedesktop/FileManager1 org.freedesktop.FileManager1 ShowItems ass 1 $url "
run() { rm -f "$tmp"/*.calls; bash "$script" "$url" "$tmp/d"; }
shown() { [[ $(tail -n 1 "$CALLS") == "$call" && ! -e $tmp/files.calls ]]; }
itself() { [[ $(cat "$tmp/files.calls" 2>/dev/null) == "--select -- $url" ]] && ! grep -q ShowItems "$CALLS"; }

HOLDER=/usr/bin/grassfield-files run; shown; check "Files holds the name: the item is shown" $?
HOLDER=/usr/bin/nautilus run; itself; check "another file manager holds it: Files shows the item itself" $?
run; itself; check "nobody answers: Files itself" $?
printf '[D-BUS Service]\nName=org.freedesktop.FileManager1\nExec=/usr/bin/nautilus --gapplication-service\n' >"$tmp/data/dbus-1/services/org.freedesktop.FileManager1.service"
run; itself; check "another one would be started: Files itself" $?
printf '[D-BUS Service]\nName=org.freedesktop.FileManager1\nExec=/usr/lib/grassfield/grassfield-file-manager\n' >"$tmp/run/dbus-1/services/org.freedesktop.FileManager1.service"
run; shown; check "the session's own is started before it: the item is shown" $?
REFUSES=1 run; [[ $(cat "$tmp/files.calls" 2>/dev/null) == "--select -- $url" ]]; check "the request fails: the item all the same" $?
exit "$fails"
