#!/usr/bin/env bash
# The desktop's own operations on the real DesktopFiles (audit of 2026-12-25): a desktop folder that does not exist yet is made and
# read, so New Folder shows (A7-42); a move into a folder is taken back by Undo, and a name the folder already holds is asked about,
# never lost in silence (S1-13, S1-14); a failed operation is said; the names of copies and links are in the person's language
# (A7-02); a copied picture or text becomes a file (A11-49); a launcher is drawn as a program under its file name and asked about before its
# first start (A4-12), starts the words it showed and no others, and opens as text when it says two things. Runs
# tests/shell/desktop_operations.d/operations.qml offscreen on a temporary folder, with stand-ins for wl-paste and for a game.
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
cat > "$tmp/bin/jeu" <<'JEU'
#!/bin/sh
printf '%s|' "$PWD" "$@" >> "$FAKE_CLIP/launched"
echo >> "$FAKE_CLIP/launched"
JEU
chmod +x "$tmp/bin/wl-paste" "$tmp/bin/jeu"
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
  # Allowed once and opened again: twice the words that were shown, in the folder that was, never the others.
  want="/usr|--level|2 3|100%d|"
  [[ $(cat "$tmp/launched" 2>/dev/null) == "$want"$'\n'"$want" ]] || { echo "FAIL: the launcher started \"$(cat "$tmp/launched" 2>/dev/null)\""; exit 1; }
  # What the question reads beside the text: the browsers' mark, said as Files says it.
  read_launcher() { python3 -I shell/desktop/read-launcher.py "$@"; }
  site() { setfattr -n user.xdg.origin.url -v "$1" "$tmp/mark.desktop" && read_launcher "$tmp/mark.desktop" | python3 -I -c 'import json,sys; d=json.load(sys.stdin); print(d["downloaded"], d["site"], d["text"])'; }
  echo x > "$tmp/mark.desktop"
  [[ $(read_launcher "$tmp/mark.desktop") == '{"text": "x\n", "downloaded": false, "site": ""}' ]] || { echo "FAIL: a launcher without a mark"; exit 1; }
  if setfattr -n user.xdg.origin.url -v x "$tmp/mark.desktop" 2>/dev/null; then
    [[ $(site "https://awa:secret@Files.Example.org:8443/a?b=c") == "True files.example.org x" && $(site "blob:https://example.org/1") == "True example.org x" \
      && $(site "https://ex$(printf '\u0430')mple.org/") == "True xn--exmple-4nf.org x" && $(site "https://$(printf 'caf\u00e9').example/") == "True $(printf 'caf\u00e9').example x" \
      && $(site "nothing") == "True  x" && $(site "https://a b/") == "True  x" ]] || { echo "FAIL: the site of a downloaded launcher"; exit 1; }
  else
    echo "NOTE: no extended attributes here: the download mark is not tried"
  fi
  mkfifo "$tmp/pipe.desktop"
  head -c 300000 /dev/zero > "$tmp/long.desktop"
  for none in pipe.desktop long.desktop missing.desktop runtime; do
    [[ -z $(timeout 5 python3 -I shell/desktop/read-launcher.py "$tmp/$none") ]] || { echo "FAIL: $none was read as a launcher"; exit 1; }
  done
  exit 0
fi
grep -E "desktop-operations:|ERROR|WARN" <<<"$out" | tail -20 || echo "$out"
echo "FAIL: tests/shell/desktop_operations.sh"
exit 1
