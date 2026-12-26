#!/usr/bin/env bash
# The desktop's own operations on the real DesktopFiles (audit of 2026-12-25): a desktop folder that does not exist yet is made and
# read, so New Folder shows (A7-42); a move into a folder is taken back by Undo, and a name the folder already holds is asked about,
# never lost in silence (S1-13, S1-14); a failed operation is said; the names of copies and links are in the person's language
# (A7-02); a copied picture or text becomes a file (A11-49); a launcher is asked about before its first start (A4-12). Runs
# tests/shell/desktop_operations.d/operations.qml offscreen on a temporary folder, with stand-ins for wl-paste and `gio launch`.
# Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
unset QT_QPA_PLATFORMTHEME
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/desktop-operations.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/runtime" "$tmp/home" "$tmp/state" "$tmp/apps-home/home" "$tmp/cfg" "$tmp/bin"
chmod 700 "$tmp/runtime"
for entry in shell/*; do
  [[ $(basename "$entry") == shell.qml ]] || ln -s "$root/$entry" "$tmp/cfg/$(basename "$entry")"
done
cat > "$tmp/bin/wl-paste" <<'PASTE'
#!/bin/sh
# FAKE_CLIP: the type the clipboard holds and its content.
case "$*" in
  *--list-types*) cat "$FAKE_CLIP/types" ;;
  *) cat "$FAKE_CLIP/content" ;;
esac
PASTE
cat > "$tmp/bin/gio" <<'GIO'
#!/bin/sh
[ "$1" = launch ] || exec /usr/bin/gio "$@"
echo "$2" >> "$FAKE_CLIP/launched"
GIO
chmod +x "$tmp/bin/wl-paste" "$tmp/bin/gio"
echo image/png > "$tmp/types"
printf 'PNGDATA' > "$tmp/content"
cp tests/shell/desktop_operations.d/operations.qml "$tmp/cfg/shell.qml"
out=$(env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u GRASSFIELD_SESSION -u DISPLAY GRASSFIELD_DEV=1 \
  QS_NO_RELOAD_POPUP=1 HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/runtime" GRASSFIELD_STATE_HOME="$tmp/state" \
  GRASSFIELD_DESKTOP_DIR="$tmp/new/desktop" FAKE_CLIP="$tmp" PATH="$tmp/bin:$PATH" GRASSFIELD_OPEN_POLICY=allow \
  QT_QPA_PLATFORM=offscreen QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" \
  GRASSFIELD_LANG=en timeout 90 qs -p "$tmp/cfg" --no-color 2>&1) || true
if grep -q "desktop-operations: PASS" <<<"$out"; then
  grep "desktop-operations:" <<<"$out"
  [[ $(cat "$tmp/launched" 2>/dev/null | wc -l) == 2 ]] || { echo "FAIL: the launcher was started $(cat "$tmp/launched" 2>/dev/null | wc -l) times, not twice"; exit 1; }
  exit 0
fi
grep -E "desktop-operations:|ERROR|WARN" <<<"$out" | tail -20 || echo "$out"
echo "FAIL: tests/shell/desktop_operations.sh"
exit 1
