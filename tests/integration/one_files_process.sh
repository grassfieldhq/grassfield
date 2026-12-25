#!/usr/bin/env bash
# One process for every window of Files, and its windows at the next start (ADR-0086): the built Files, offscreen, on a bus and in a home of
# the test's own.
#  1 a later start (a folder, nothing, an item to select, a card) reaches the first one and ends
#  2 what is not an absolute address, and "open", are refused over the bus
#  3 a Files that does not answer keeps no window from coming: the next one runs by itself
#  4 the end of the terminal it was started from leaves it there
#  5 the windows of last time wait while a place is asked for, then come back; windows that stopped Files do not
# Needs dbus-run-session, dbus-send and the built program (GRASSFIELD_FILES, or apps/files/build-direct.sh with g++, Qt 6 and KDE
# Frameworks 6); SKIPs without them.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
if [[ ${1:-} = --inside ]]; then # on the bus of the test: Files is $2, the scratch folder $3
  files=$2 tmp=$3 log=$3/first.log
  refused() { grep -q InvalidArgs <<<"$(dbus-send --session --print-reply --dest="$name" /org/grassfield/Files org.grassfield.Files.Show "$@" 2>&1)"; }
  start() { # start SECONDS ARGUMENTS...
    XDG_CONFIG_HOME="$tmp/home/.config" XDG_DATA_HOME="$tmp/home/.local/share" XDG_CACHE_HOME="$tmp/run/cache" XDG_STATE_HOME="$tmp/run/state" \
      GRASSFIELD_CONFIG_HOME="$tmp/home/.config/grassfield" exec timeout "$1" "$files" "${@:2}"
  }
  (start 80 "$tmp/items") >"$log" 2>&1 & waited=$!
  for _ in $(seq 100); do
    name=$(dbus-send --session --print-reply --dest=org.freedesktop.DBus / org.freedesktop.DBus.ListNames | grep -o 'org\.grassfield\.Files[^"]*')
    [[ -z $name ]] || break
    sleep 0.1
  done
  echo "name ${name:-none}"
  first=$(dbus-send --session --print-reply=literal --dest=org.freedesktop.DBus / org.freedesktop.DBus.GetConnectionUnixProcessID string:"$name" | awk '{print $2}')
  (cd "$tmp/items" && start 20 folder) && echo "folder left"
  (start 20) && echo "nothing left"
  (start 20 --select "$tmp/items/letter.txt") && echo "select left"
  (start 20 --info "$tmp/items/letter.txt") && echo "info left"
  for _ in $(seq 50); do grep -q 'Get Info of' "$log" && break; sleep 0.1; done
  echo "card $(grep -c 'Get Info of .*letter\.txt' "$log")"
  refused array:string:letter.txt string:select string: && echo "relative refused"
  refused array:string:"file://$tmp/items/letter.txt" string:open string: && echo "open refused"
  kill -HUP "$first"
  sleep 0.3
  kill -0 "$first" && echo "alive after the terminal"
  kept=$tmp/run/state/grassfield/files-windows.json
  for _ in $(seq 60); do [[ -e $kept ]] && break; sleep 0.1; done
  kill -STOP "$first"
  (start 9 "$tmp/items/folder") >"$tmp/alone.log" 2>&1
  echo "alone $? $(grep -c 'does not answer' "$tmp/alone.log")" # 124: its window was there until the end of the wait
  kill -CONT "$first"
  kill "$first"
  wait "$waited" 2>/dev/null
  grep -q "$tmp/items\"" "$kept" && echo "kept"
  printf '{"version":1,"windows":[{"current":1,"tabs":[{"url":"file://%s/items"},{"url":"file://%s/items/folder","view":"list"}]},{"tabs":[{"url":"trash:/"}]}]}' "$tmp" "$tmp" >"$tmp/last"
  cp "$tmp/last" "$kept"
  (start 5 "$tmp/items") >/dev/null 2>&1
  cmp -s "$tmp/last" "$kept" && echo "still waiting"
  (start 8) >/dev/null 2>&1 # written again 2 s after its windows opened
  echo "back $(grep -o '"url":"[^"]*"' "$kept" | sed "s|$tmp||" | tr '\n' ' ')$(grep -o '"opening":[a-z]*' "$kept")"
  sed 's/{/{"opening":true,/' "$tmp/last" >"$kept"
  (start 8) >/dev/null 2>&1
  echo "after a crash $(grep -o '"url":"[^"]*"' "$kept" | sed "s|$tmp||" | tr '\n' ' ')"
  exit 0
fi
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/one-files.XXXXXX")
trap 'wait 2>/dev/null; rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
fail=0
check() { if grep -qxF -- "$1" "$tmp/said"; then echo "PASS: $2"; else echo "FAIL: $2"; fail=1; fi; }
for tool in dbus-run-session dbus-send; do command -v "$tool" >/dev/null || { echo "SKIP: one Files: no $tool"; exit 0; }; done
files=$root/.dev/build/grassfield-files
[[ -z ${GRASSFIELD_FILES:-} ]] || files=$GRASSFIELD_FILES
if [[ -z ${GRASSFIELD_FILES:-} ]] && command -v g++ >/dev/null && [[ -e /usr/lib/cmake/KF6KIO ]]; then
  "$root/apps/files/build-direct.sh" >"$tmp/build.log" 2>&1 || { tail -5 "$tmp/build.log"; echo "FAIL: grassfield-files does not build"; exit 1; }
fi
[[ -x $files ]] || { echo "SKIP: one Files: grassfield-files is not built"; exit 0; }
mkdir -p "$tmp/home/.config" "$tmp/items/folder" "$tmp/run"
chmod 700 "$tmp/run"
echo letter >"$tmp/items/letter.txt"
env -i PATH="$PATH" HOME="$tmp/home" LANG=C.UTF-8 XDG_RUNTIME_DIR="$tmp/run" XDG_CACHE_HOME="$tmp/run/cache" XDG_STATE_HOME="$tmp/run/state" \
  XDG_CONFIG_HOME="$tmp/home/.config" XDG_DATA_HOME="$tmp/home/.local/share" GRASSFIELD_CONFIG_HOME="$tmp/home/.config/grassfield" \
  QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 GRASSFIELD_DEV=1 \
  GRASSFIELD_FILES_QML="$root/apps/files/qml" QML_IMPORT_PATH="$root/ui" timeout 120 dbus-run-session -- bash "$0" --inside "$files" "$tmp" >"$tmp/said" 2>"$tmp/errors"
check "name org.grassfield.Files.Dev" "the first Files has the name of a development run"
check "folder left" "a folder, given by a relative path, goes to the Files that runs"
check "nothing left" "a start without a place too"
check "select left" "an item to select too"
check "info left" "a card too"
check "card 1" "the card comes from the first Files"
check "relative refused" "a relative address is refused"
check "open refused" "nothing opens a document over the bus"
check "alive after the terminal" "the end of the terminal takes no window with it"
check "alone 124 1" "a Files that does not answer is not waited for: the next one runs by itself"
check "kept" "the windows are written down"
check "still waiting" "a place that is asked for neither opens them nor replaces them"
check 'back "url":"file:///items" "url":"file:///items/folder" "url":"trash:/" "opening":false' "the windows of last time come back, every tab"
check 'after a crash "url":"file:///home" ' "the ones that stopped Files do not"
[[ $fail = 0 ]] || cat "$tmp/said" "$tmp/errors" "$tmp/first.log"
exit $fail
