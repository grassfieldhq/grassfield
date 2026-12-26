#!/usr/bin/env bash
# "Why is it slow?" end to end (ADR-0094 D-11, docs/specs/diagnosis.md): the real Search, its Why.qml and
# why-measure.sh, offscreen, over a machine made of files (GRASSFIELD_PROC_ROOT, honoured in a dev session only) that works during the
# first measure and rests after. search_why.d/probe.qml asks as a person does and reads the answer. Then the script alone: it reads the
# real machine to its end, and refuses anything but a few seconds. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs pgrep; do
  command -v "$tool" >/dev/null || { echo "SKIP: search_why: $tool is not installed"; exit 0; }
done
fail=0
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-why.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
trap 'rm -rf "$tmp" "$rt"' EXIT
mkdir -p "$tmp/cfg/search" "$tmp/home" "$tmp/config" "$tmp/state" "$tmp/data"
mkdir -m 700 "$tmp/cache"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
printf 'import QtQuick\n\nItem {\n    property var controller\n}\n' >"$tmp/cfg/search/SearchPanel.qml"
cp tests/shell/search_why.d/probe.qml "$tmp/cfg/shell.qml"

# The machine: four cores, a program that renders, one that rests, two crashes.
m=$tmp/machine
mkdir -p "$m/pressure" "$m/70" "$m/80" "$tmp/sys"
printf 'processor\t: %s\n' 0 1 2 3 >"$m/cpuinfo"
printf 'MemTotal:       16000000 kB\nMemAvailable:    8000000 kB\nSwapTotal:             0 kB\n' >"$m/meminfo"
for kind in cpu memory io; do echo "some avg10=0.00 avg60=0.00 avg300=0.00 total=1" >"$m/pressure/$kind"; done
echo '[{"time":1,"pid":5,"uid":1000,"gid":1000,"sig":11,"corefile":"present","exe":"/usr/bin/Inkscape","size":1},{"time":2,"pid":6,"uid":1000,"gid":1000,"sig":6,"corefile":"none","exe":"/usr/bin/Inkscape","size":null}]' >"$m/crashes.json"
process() { # PID NAME TICKS BYTES
  echo "$1 ($2) S 1 $1 $1 0 -1 0 0 0 0 0 $3 0 0 0 20 0 1 0 100 1000000 2500 0" >"$m/$1/stat"
  printf 'rchar: 1\nread_bytes: %s\nwrite_bytes: 0\n' "$4" >"$m/$1/io"
}
echo "cpu  1000 0 0 5000 0 0 0 0 0 0" >"$m/stat"
process 70 blender 100 0
process 80 notes 100 0
# After a second it has worked: 760 ticks of 800, 568 of them the renderer's, 80 MB. Then it rests, and time goes on.
{
  declare -f process
  echo "m=$m"
  cat <<'SH'
sleep 1
echo "cpu  1760 0 0 5040 0 0 0 0 0 0" >"$m/stat"
process 70 blender 668 80000000
echo "some avg10=31.00 avg60=0.00 avg300=0.00 total=1" >"$m/pressure/io"
sleep 1.5
echo "some avg10=0.00 avg60=0.00 avg300=0.00 total=1" >"$m/pressure/io"
for i in $(seq 40); do
  echo "cpu  1760 0 0 $((5040 + 40 * i)) 0 0 0 0 0 0" >"$m/stat.new" && mv "$m/stat.new" "$m/stat"
  sleep 0.2
done
SH
} >"$tmp/change"

env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
  HOME="$tmp/home" GRASSFIELD_DEV=1 GRASSFIELD_PROC_ROOT="$m" GRASSFIELD_SYS_ROOT="$tmp/sys" WHY_CHANGE="$tmp/change" \
  GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" GRASSFIELD_LANG=en LC_ALL=C.UTF-8 \
  QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" \
  XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state" XDG_DATA_HOME="$tmp/data" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen \
  timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
if grep -q "search-why: PASS" "$tmp/out"; then
  echo "PASS: search_why: the findings, the measures, the buttons, and nothing measured once it closed"
else
  echo "FAIL: search_why: $(grep -o 'search-why: .*' "$tmp/out" | head -n 1 || true)"
  tail -n 20 "$tmp/out"
  fail=1
fi

# Outside a dev session the files of the test are not read.
out=$(GRASSFIELD_PROC_ROOT="$m" sh shell/search/why-measure.sh 1)
if [[ $out == *$'\n@end' && $out != *blender* && $(grep -c '^cpu  ' <<<"$out") == 2 ]]; then
  echo "PASS: search_why: the real machine is read to its end, never a test's files"
else
  echo "FAIL: search_why: the script alone"
  fail=1
fi
for bad in 0 11 x "1; id" ""; do
  if [[ -n $bad ]] && sh shell/search/why-measure.sh "$bad" >/dev/null 2>&1; then
    echo "FAIL: search_why: '$bad' seconds was accepted"
    fail=1
  fi
done
exit $fail
