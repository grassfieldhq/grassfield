#!/usr/bin/env bash
# The person's folders in the file window Qt draws itself, LibreOffice's (packaging/bin/grassfield-qt-places, A5-42): added once to Qt's
# own list, only where there is none, and read back by Qt itself (QSettings, through a small QML file). A list of the person's, and the
# rest of the file, stay.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
if ((EUID == 0)); then echo "SKIP: qt_places: it does nothing as root"; exit 0; fi
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/qt-places.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fails=0
check() { if [[ $2 == "$3" ]]; then echo "PASS: qt_places: $1"; else echo "FAIL: qt_places: $1: got '$2', want '$3'"; fails=1; fi; }
h=$tmp/home
mkdir -p "$h/.config" "$h/Bureau" "$h/Téléchargements" "$h/Mes images, 2026"
# shellcheck disable=SC2016  # $HOME is written as xdg-user-dirs writes it
printf '# This file is written by xdg-user-dirs-update\nXDG_DESKTOP_DIR="$HOME/Bureau"\nXDG_DOWNLOAD_DIR="$HOME/Téléchargements"\nXDG_PICTURES_DIR="$HOME/Mes images, 2026"\nXDG_MUSIC_DIR="$HOME/Musique"\nXDG_VIDEOS_DIR="$HOME/"\n' >"$h/.config/user-dirs.dirs"
f=$h/.config/QtProject.conf
places() { env -u XDG_CONFIG_HOME HOME="$h" python3 -I "$root/packaging/bin/grassfield-qt-places"; }
places
want="shortcuts=\"file:\", \"file://$h\", \"file://$h/Bureau\", \"file://$h/T%C3%A9l%C3%A9chargements\", \"file://$h/Mes%20images%2C%202026\""
check "the computer, the home folder and the folders that exist" "$(sed -n 2p "$f")" "$want"
check "with the width of their column, without which Qt ignores them" "$(sed -n 3p "$f")" "sidebarWidth=160"
check "in Qt's own section" "$(head -n 1 "$f")" "[FileDialog]"
cp "$f" "$tmp/first"; places
check "a second login changes nothing" "$(cmp "$f" "$tmp/first" && echo same)" same
printf '[FileDialog]\nshortcuts=\nviewMode=Detail\n' >"$f"; places
check "an empty list is the person's: kept" "$(sed -n 2p "$f")" "shortcuts="
printf '[Qt]\nfilename=x\n\n[FileDialog]\nhistory=file:///a\nviewMode=Detail\n\n[Other]\nshortcuts=y\n' >"$f"; chmod 600 "$f"; places
check "the rest of the file is kept, in its order" "$(grep -vF -e "$want" -e sidebarWidth=160 "$f" | tr '\n' '|')" "[Qt]|filename=x||[FileDialog]|history=file:///a|viewMode=Detail||[Other]|shortcuts=y|"
check "the list is in the right section" "$(grep -nF "$want" "$f" | cut -d: -f1)" 5
check "the file's rights are kept" "$(stat -c %a "$f")" 600
rm "$f"; ln -s "$tmp/elsewhere" "$f"; places
check "a link is never written through" "$([[ -L $f && ! -e $tmp/elsewhere ]] && echo untouched)" untouched
rm "$f"; places
# What Qt itself reads (QFileDialog's own keys): a settings file of its application "QtProject".
if [[ -x /usr/lib/qt6/bin/qml ]]; then
  cat >"$tmp/read.qml" <<Q
import QtCore
import QtQuick
Item { Settings { id: s; location: "file://$f"; category: "FileDialog" }
    Component.onCompleted: { const v = s.value("shortcuts", []); console.log("read " + v.length + " " + decodeURIComponent(String(v[3]))); Qt.quit(); } }
Q
  mkdir -m 700 "$tmp/rt"
  out=$(env -u WAYLAND_DISPLAY HOME="$h" XDG_RUNTIME_DIR="$tmp/rt" QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 timeout 20 /usr/lib/qt6/bin/qml "$tmp/read.qml" 2>&1 | grep -o 'read .*')
  check "Qt reads the list back" "$out" "read 5 file://$h/Téléchargements"
fi
exit "$fails"
