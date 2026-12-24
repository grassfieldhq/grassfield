#!/usr/bin/env bash
# Undo on the desktop takes back a rename, a copy and a Move to Trash, and never replaces anything (audit of 2026-12-24). Runs
# tests/shell/desktop_undo.d/undo.qml offscreen with the real DesktopFiles on a temporary desktop folder. The Trash of a dev
# session is gio's, isolated; Files' own --put-back is stood in for by a script here (tests/unit/files/tst_filelogic.cpp has its
# choice of the item, and the command itself runs on the real Trash of KIO only in a session). Prints PASS/FAIL, exits non-zero on
# failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
unset QT_QPA_PLATFORMTHEME
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/desktop-undo.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/runtime" "$tmp/home" "$tmp/state" "$tmp/apps-home/home" "$tmp/desktop"
chmod 700 "$tmp/runtime"
mkdir -p "$tmp/cfg"
for entry in shell/*; do
  [[ $(basename "$entry") == shell.qml ]] || ln -s "$root/$entry" "$tmp/cfg/$(basename "$entry")"
done
echo a > "$tmp/desktop/a.txt"
echo b > "$tmp/desktop/b.txt"
cat > "$tmp/files" <<'FILES'
#!/usr/bin/env bash
# --put-back -- PATH...
[[ $1 == --put-back && $2 == -- ]] || exit 2
shift 2
trash=$XDG_DATA_HOME/Trash
for path in "$@"; do
  info=$(grep -lxF "Path=$path" "$trash"/info/*.trashinfo | tail -1)
  [[ -n $info && ! -e $path ]] || exit 1
  name=$(basename "$info" .trashinfo)
  mv -- "$trash/files/$name" "$path" && rm -- "$info"
done
FILES
chmod +x "$tmp/files"
cp tests/shell/desktop_undo.d/undo.qml "$tmp/cfg/shell.qml"
out=$(env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u GRASSFIELD_SESSION -u DISPLAY GRASSFIELD_DEV=1 \
  QS_NO_RELOAD_POPUP=1 HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/runtime" GRASSFIELD_STATE_HOME="$tmp/state" \
  GRASSFIELD_DESKTOP_DIR="$tmp/desktop" QT_QPA_PLATFORM=offscreen QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" \
  GRASSFIELD_LANG=en GRASSFIELD_FILES_CMD="$tmp/files" timeout 60 qs -p "$tmp/cfg" --no-color 2>&1) || true
if grep -q "desktop-undo: PASS" <<<"$out"; then
  grep "desktop-undo:" <<<"$out"
  exit 0
fi
grep -E "desktop-undo:|ERROR|WARN qml" <<<"$out" || echo "$out"
echo "FAIL: tests/shell/desktop_undo.sh"
exit 1
