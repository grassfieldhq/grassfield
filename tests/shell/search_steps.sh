#!/usr/bin/env bash
# The states Search sets (ADR-0094 D-10; docs/specs/command-palette.md section 3.9), end to end: the real Search and the real
# services, offscreen, in a session that is not a dev one (a dev session changes nothing), over files, a mixer and a Night Light of
# the test's own. search_steps.d/probe.qml runs each row as Return does and reads the state it leaves; here the commands that ran
# are read. No bus and no compositor: nothing can reach the machine. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
command -v qs >/dev/null || { echo "SKIP: search_steps: Quickshell (qs) is not installed"; exit 0; }
fail=0
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-steps.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
trap 'rm -rf "$tmp" "$rt"' EXIT
mkdir -p "$tmp/cfg/search" "$tmp/bin" "$tmp/home" "$tmp/config" "$tmp/state" "$tmp/data"
mkdir -m 700 "$tmp/cache"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
printf 'import QtQuick\n\nItem {\n    property var controller\n}\n' >"$tmp/cfg/search/SearchPanel.qml"
cp tests/shell/search_steps.d/probe.qml "$tmp/cfg/shell.qml"
for tool in wpctl pactl pw-play gsettings hyprsunset hyprctl systemd-run systemctl nmcli bluetoothctl; do
  printf '#!/bin/sh\necho "%s $*" >>"%s/ran"\n' "$tool" "$tmp" >"$tmp/bin/$tool"
done
cat >"$tmp/bin/grassfield-nightshift" <<SH
#!/bin/sh
case \$1 in
  status) cat "$tmp/night" 2>/dev/null || echo off ;;
  *) echo "nightshift \$1" >>"$tmp/ran"; echo "\$1" >"$tmp/night" ;;
esac
SH
chmod +x "$tmp"/bin/*
mkdir -p "$tmp/data/applications"
for app in Paper Other; do
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s/bin/open-%s\n' "$app" "$tmp" "$app" >"$tmp/data/applications/org.test.$app.desktop"
  printf '#!/bin/sh\necho "opened %s" >>"%s/ran"\n' "$app" "$tmp" >"$tmp/bin/open-$app"
  chmod +x "$tmp/bin/open-$app"
done
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
  PATH="$tmp/bin:$PATH" HOME="$tmp/home" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" GRASSFIELD_LANG=en LC_ALL=C.UTF-8 \
  QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" \
  XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state" XDG_DATA_HOME="$tmp/data" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen \
  timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
if grep -q "search-steps: PASS" "$tmp/out"; then
  echo "PASS: search_steps: every row leaves the state it names"
else
  echo "FAIL: search_steps: $(grep -o 'search-steps: .*' "$tmp/out" | head -n 1 || true)"
  tail -n 20 "$tmp/out"
  fail=1
fi
if [[ $(grep nightshift "$tmp/ran" 2>/dev/null | tr '\n' ' ') == "nightshift on nightshift off " ]]; then
  echo "PASS: search_steps: Night Light was set on, then off"
else
  echo "FAIL: search_steps: Night Light: $(cat "$tmp/ran" 2>/dev/null || true)"
  fail=1
fi
# In a scope of its own (systemd-run, the stand-in here) or by itself.
if [[ $(grep -c "opened Paper\|systemd-run .*open-Paper" "$tmp/ran") == 1 ]]; then
  echo "PASS: search_steps: the app was opened once"
else
  echo "FAIL: search_steps: the app: $(cat "$tmp/ran")"
  fail=1
fi
exit $fail
