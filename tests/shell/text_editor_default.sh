#!/usr/bin/env bash
# Owner decision Q-63 (usage audit of 2026-12-24, U9): in a Grassfield session text opens in a graphical editor, and any choice of the
# person's wins. The packaged list (packaging/xdg-config/mimeapps.list) as GLib and xdg-mime read it, with the session's
# XDG_CONFIG_DIRS and XDG_CURRENT_DESKTOP, on scratch folders with made-up applications:
#  * Plain, else GNOME Text Editor, else what Omarchy's packaged list says;
#  * the person's mimeapps.list, and the session's own list, win;
#  * the Omarchy session, which does not read the folder, keeps its own;
#  * the package installs the list where env-grassfield points; no type of Notes, of a browser or of a viewer is in it.
# Needs gio (glib2) or xdg-mime; SKIPs the readings without them. Never the owner's files: env -i, a scratch HOME.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
list=$root/packaging/xdg-config/mimeapps.list
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/text-default.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: text_editor_default: $desc"; else echo "FAIL: text_editor_default: $desc"; fail=1; fi; }

desc="the package installs the list in the folder env-grassfield puts first in XDG_CONFIG_DIRS"
check bash -c 'grep -qF "\"\$root/packaging/xdg-config/mimeapps.list\" \"\$pkgdir/usr/share/grassfield/xdg-config/mimeapps.list\"" "$1/packaging/arch/PKGBUILD" && grep -q "XDG_CONFIG_DIRS=\"/usr/share/grassfield/xdg-config:" "$1/packaging/uwsm/env-grassfield"' _ "$root"
desc="text only: nothing of Notes, of the browser, of a viewer"
check bash -c '! grep -E "^(text/(markdown|x-markdown|html)|image/|audio/|video/|application/(pdf|xhtml))" "$1"' _ "$list"
desc="every type once, each to the two editors"
check bash -c '[[ -z $(grep "=" "$1" | grep -v "^#" | cut -d= -f1 | sort | uniq -d) ]] && ! grep -v "^#" "$1" | grep "=" | grep -vq "=plain.desktop;org.gnome.TextEditor.desktop;$"' _ "$list"

mkdir -p "$tmp/session" "$tmp/etc" "$tmp/home/.config" "$tmp/share/applications" "$tmp/bin"
cp "$list" "$tmp/session/mimeapps.list"
app() { printf '[Desktop Entry]\nType=Application\nName=%s\nExec=/usr/bin/env %%f\nMimeType=text/plain;application/json;\n' "$1" >"$tmp/share/applications/$1.desktop"; }
printf '[Default Applications]\ntext/plain=omarchy-launch-editor.desktop\napplication/json=omarchy-launch-editor.desktop\n' >"$tmp/share/applications/mimeapps.list"
app omarchy-launch-editor; app nvim
read_with() { # the reader, the config dirs, the desktop
  local out
  if [[ $1 == gio ]]; then
    out=$(env -i PATH="$PATH" HOME="$tmp/home" LC_ALL=C XDG_CONFIG_DIRS="$2" XDG_DATA_DIRS="$tmp/share" XDG_CURRENT_DESKTOP="$3" gio mime text/plain | sed -n 's/^Default application for .*: //p')
  else
    out=$(env -i PATH="$PATH" HOME="$tmp/home" LC_ALL=C XDG_CONFIG_DIRS="$2" XDG_DATA_DIRS="$tmp/share" XDG_CURRENT_DESKTOP="$3" xdg-mime query default text/plain)
  fi
  printf '%s' "$out"
}
for reader in gio xdg-mime; do
  command -v "$reader" >/dev/null || { echo "SKIP: text_editor_default: no $reader"; continue; }
  session() { read_with "$reader" "$tmp/session:$tmp/etc" Grassfield:Hyprland; }
  rm -f "$tmp"/share/applications/{plain,org.gnome.TextEditor}.desktop "$tmp"/home/.config/*
  desc="$reader: neither editor installed, Omarchy's list decides"
  check test "$(session)" = omarchy-launch-editor.desktop
  app org.gnome.TextEditor
  desc="$reader: GNOME Text Editor when it is the one there"
  check test "$(session)" = org.gnome.TextEditor.desktop
  app plain
  desc="$reader: Plain, Omarchy's graphical editor"
  check test "$(session)" = plain.desktop
  desc="$reader: the Omarchy session keeps its own"
  check test "$(read_with "$reader" "$tmp/etc" Hyprland)" = omarchy-launch-editor.desktop
  printf '[Default Applications]\ntext/plain=nvim.desktop\n' >"$tmp/home/.config/mimeapps.list"
  desc="$reader: the person's own choice (omarchy default editor, xdg-mime) wins"
  check test "$(session)" = nvim.desktop
  printf '[Default Applications]\ntext/plain=org.gnome.TextEditor.desktop\n' >"$tmp/home/.config/grassfield-mimeapps.list"
  desc="$reader: a choice made in Settings or Files wins over it in this session"
  check test "$(session)" = org.gnome.TextEditor.desktop
done
exit $fail
