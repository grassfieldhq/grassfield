#!/usr/bin/env bash
# Group by Kind (docs/specs/desktop.md) on the real IconsView and a temporary desktop folder: tests/shell/desktop_groups.d/groups.qml,
# offscreen. Plain shell test: prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
unset QT_QPA_PLATFORMTHEME
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/desktop-groups.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/runtime" "$tmp/home" "$tmp/state" "$tmp/desktop/Dossier" "$tmp/cfg"
chmod 700 "$tmp/runtime"
for f in "Notes 10.txt" "Notes 2.txt" "Table.csv" "a.png" "b.png"; do printf 'x' >"$tmp/desktop/$f"; done
printf 'a longer text\n' >"$tmp/desktop/Été.md"
for entry in shell/*; do
  [[ $(basename "$entry") == shell.qml ]] || ln -s "$root/$entry" "$tmp/cfg/$(basename "$entry")"
done
cp tests/shell/desktop_groups.d/groups.qml "$tmp/cfg/shell.qml"
out=$(env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u GRASSFIELD_SESSION -u DISPLAY GRASSFIELD_DEV=1 \
  QS_NO_RELOAD_POPUP=1 HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/runtime" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/home/config" \
  GRASSFIELD_DESKTOP_DIR="$tmp/desktop" QT_QPA_PLATFORM=offscreen QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" \
  GRASSFIELD_LANG=en timeout 60 qs -p "$tmp/cfg" --no-color 2>&1) || true
if grep -q "desktop-groups: PASS" <<<"$out"; then
  echo "PASS: the desktop's files grouped by kind"
  exit 0
fi
echo "FAIL: the desktop's files grouped by kind"
grep -E "desktop-groups:|Error|error|WARN" <<<"$out" | head -30 || tail -20 <<<"$out"
exit 1
