#!/usr/bin/env bash
# The commands a person keeps (ADR-0094 D-13; docs/specs/keep.md), end to end: the real Search, its store and its services, offscreen, in a
# session that is not a dev one (a dev session changes nothing), over files of the test's own. search_keep.d/probe.qml keeps, runs, renames
# and deletes; then it reads files written by hand. No bus and no compositor. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
command -v qs >/dev/null || { echo "SKIP: search_keep: Quickshell (qs) is not installed"; exit 0; }
fail=0
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-keep.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
trap 'rm -rf "$tmp" "$rt"' EXIT
mkdir -p "$tmp/cfg/search" "$tmp/bin" "$tmp/data/applications"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
printf 'import QtQuick\n\nItem {\n    property var controller\n}\n' >"$tmp/cfg/search/SearchPanel.qml"
cp tests/shell/search_keep.d/probe.qml "$tmp/cfg/shell.qml"
for tool in wpctl pactl pw-play gsettings hyprsunset hyprctl systemd-run systemctl nmcli bluetoothctl grassfield-nightshift localsearch plocate; do
  printf '#!/bin/sh\necho "%s $*" >>"$RAN"\n' "$tool" >"$tmp/bin/$tool"
done
printf '[Desktop Entry]\nType=Application\nName=Paper\nExec=%s/bin/open-paper\n' "$tmp" >"$tmp/data/applications/org.test.Paper.desktop"
printf '#!/bin/sh\necho "opened Paper" >>"$RAN"\n' >"$tmp/bin/open-paper"
chmod +x "$tmp"/bin/*

# The three parts share nothing, so they run at the same time. start PART, then ended PART LABEL.
start() {
  mkdir -p "$tmp/$1/home" "$tmp/$1/config" "$tmp/$1/state"
  mkdir -pm 700 "$tmp/$1/cache" "$rt/$1"
  env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
    PATH="$tmp/bin:$PATH" HOME="$tmp/$1/home" GRASSFIELD_STATE_HOME="$tmp/$1/state" GRASSFIELD_CONFIG_HOME="$tmp/$1/config" GRASSFIELD_LANG=en \
    LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt/$1" \
    XDG_CACHE_HOME="$tmp/$1/cache" XDG_CONFIG_HOME="$tmp/$1/config" XDG_STATE_HOME="$tmp/$1/state" XDG_DATA_HOME="$tmp/data" PIPEWIRE_REMOTE=none \
    QT_QPA_PLATFORM=offscreen RAN="$tmp/$1/ran" KEEP_PART="$1" timeout 45 qs -p "$tmp/cfg" --no-color >"$tmp/$1.out" 2>&1 || true
}
ended() {
  if grep -q "search-keep: PASS" "$tmp/$1.out"; then
    echo "PASS: search_keep: $2"
  else
    echo "FAIL: search_keep: $2: $(grep -o 'search-keep: .*' "$tmp/$1.out" | head -n 1 || true)"
    grep -v "hyprland" "$tmp/$1.out" | tail -n 20
    fail=1
  fi
}

mkdir -p "$tmp/read/config" "$tmp/bad/config"
cat >"$tmp/read/config/commands.json" <<'J'
{"v": 1, "kept": [
  {"id": "kept.a", "name": "Gone app", "steps": [{"action": "appearance", "value": "dark"}, {"action": "open", "value": "org.test.Gone"}]},
  {"id": "kept.b", "name": "Open and place", "steps": [{"action": "open", "value": "org.test.Paper"}, {"action": "place", "value": "left", "app": "org.test.Paper"},
    {"action": "appearance", "value": "dark"}]},
  {"id": "kept.c", "name": "Front", "steps": [{"action": "minimize", "value": "on", "front": true}]}]}
J
printf '{"v": 1, "kept": [{"id": "kept.a", "name": "Clean", "steps": [{"action": "run", "value": "rm"}]}]}\n' >"$tmp/bad/config/commands.json"
before=$(sha256sum <"$tmp/bad/config/commands.json")
for part in make read bad; do start "$part" & done
wait

ended make "a list that ran is kept, run again, renamed and deleted"
if [[ $(grep -c "opened Paper\|systemd-run .*open-paper" "$tmp/make/ran") == 2 ]]; then
  echo "PASS: search_keep: its app was opened once by each run"
else
  echo "FAIL: search_keep: its app: $(cat "$tmp/make/ran")"
  fail=1
fi
kept="$tmp/make/config/commands.json"
if [[ $(stat -c %a "$kept") == 600 ]] && python3 -I -c '
import json, sys
k = json.load(open(sys.argv[1]))["kept"]
sys.exit(not (len(k) == 1 and k[0]["name"] == "Work mode" and [s["action"] for s in k[0]["steps"]] == ["appearance", "open", "settings"]))' "$kept"; then
  echo "PASS: search_keep: the file holds the one command left, for the person only"
else
  echo "FAIL: search_keep: the file: $(cat "$kept")"
  fail=1
fi
ended read "a file written by hand is read, and a command that lacks something runs nothing"
ended bad "an action that is not in the list refuses the file, which stays as it is"
[[ $(sha256sum <"$tmp/bad/config/commands.json") == "$before" ]] || { echo "FAIL: search_keep: the person's file changed"; fail=1; }
exit $fail
