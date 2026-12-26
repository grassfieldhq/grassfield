#!/usr/bin/env bash
# Test for shell/services/open-real.sh, the open policy of a real Grassfield session: every folder (a directory path, a
# file: URL, trash:/ or trash:///) goes to Grassfield Files in one call, whatever the default handler is; other targets go to the
# opener the shell asked for. Fake Files, gio and xdg-open record their argv.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
mkdir -p "$root/.dev"
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-$root/.dev}/open-real.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
script=$root/shell/services/open-real.sh
fails=0
check() { # <name> <0 = pass>
  if [[ $2 == 0 ]]; then echo "PASS open-real: $1"; else echo "FAIL open-real: $1"; fails=1; fi
}
mkdir -p "$tmp/bin" "$tmp/dir with space" "$tmp/d"
for app in files gio xdg-open; do
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/%s.calls"\n' "$tmp" "$app" >"$tmp/bin/$app"
  chmod +x "$tmp/bin/$app"
done
printf 'hello\n' >"$tmp/note.txt"
export GRASSFIELD_FILES_BIN=$tmp/bin/files PATH=$tmp/bin:$PATH

bash "$script" gio "$tmp/d"
[[ $(<"$tmp/files.calls") == "$tmp/d" && ! -e "$tmp/gio.calls" ]]; check "folder opens in Files, gio untouched" $?

rm -f "$tmp"/*.calls
bash "$script" gio "file://$tmp/dir%20with%20space"
[[ $(<"$tmp/files.calls") == "file://$tmp/dir%20with%20space" && ! -e "$tmp/gio.calls" ]]; check "folder URL with a space opens in Files" $?

rm -f "$tmp"/*.calls
bash "$script" gio "trash:///"
[[ $(<"$tmp/files.calls") == "trash:///" ]]; check "trash opens in Files" $?

# The Dock opens trash:/ (the address KIO announces the Trash's changes under; audit 2026-11-30, 3.1).
rm -f "$tmp"/*.calls
bash "$script" gio "trash:/"
[[ $(<"$tmp/files.calls") == "trash:/" && ! -e "$tmp/gio.calls" ]]; check "trash:/ opens in Files" $?

rm -f "$tmp"/*.calls
bash "$script" gio "$tmp/note.txt"
[[ $(<"$tmp/gio.calls") == "open $tmp/note.txt" && ! -e "$tmp/files.calls" ]]; check "file goes to gio open" $?

rm -f "$tmp"/*.calls
bash "$script" xdg-open "$tmp/note.txt"
for _ in $(seq 1 20); do [[ -s $tmp/xdg-open.calls ]] && break; sleep 0.1; done
[[ $(<"$tmp/xdg-open.calls") == "$tmp/note.txt" && ! -e "$tmp/files.calls" ]]; check "file goes to xdg-open when asked" $?

rm -f "$tmp"/*.calls
bash "$script" gio "$tmp/d" "$tmp/note.txt" "$tmp/dir with space"
[[ $(<"$tmp/files.calls") == "$tmp/d $tmp/dir with space" && $(<"$tmp/gio.calls") == "open $tmp/note.txt" ]]; check "mixed targets are split" $?

rm -f "$tmp"/*.calls
GRASSFIELD_FILES_BIN=$tmp/bin/not-installed bash "$script" gio "$tmp/d"
[[ $(<"$tmp/gio.calls") == "open $tmp/d" ]]; check "without Files installed the folder goes to the opener" $?

bash "$script" gio >/dev/null 2>&1; [[ $? == 1 ]]; check "nothing to open fails" $?

# A click that opens nothing says so (A13-01): why, and what to do; nothing without a notification server.
printf '#!/bin/sh\nexit "${FAKE_RC:-0}"\n' >"$tmp/bin/gio"; cp "$tmp/bin/gio" "$tmp/bin/xdg-open"
printf '#!/bin/sh\n[ "$2" = filetype ] && { echo application/zip; exit 0; }\necho "$FAKE_DEFAULT"\n' >"$tmp/bin/xdg-mime"
printf '#!/bin/sh\n[ -z "$FAKE_NO_SERVER" ]\n' >"$tmp/bin/busctl"
printf '#!/bin/sh\necho "$*" >>"%s/notify.calls"\n' "$tmp" >"$tmp/bin/notify-send"
chmod +x "$tmp/bin"/*
: >"$tmp/dir with space/a b.zip"
notice() { rm -f "$tmp/notify.calls"; env "$@" >/dev/null 2>&1; sleep 0.3; cat "$tmp/notify.calls" 2>/dev/null; }
[[ $(notice LANG=C GRASSFIELD_LANG=en FAKE_RC=2 FAKE_DEFAULT= bash "$script" gio "file://$tmp/dir%20with%20space/a%20b.zip") == "-a Grassfield -- “a b.zip” could not be opened No app on this computer opens this kind of file. You can look for one in Grassfield Store." ]]
check "no app for that kind of file: said, with the file's own name" $?
[[ $(notice GRASSFIELD_LANG=fr FAKE_RC=2 FAKE_DEFAULT= bash "$script" gio "$tmp/dir with space/a b.zip") == *"Impossible d’ouvrir"*"a b.zip"*"Aucune app de cet ordinateur"* ]]; check "in French" $?
[[ $(notice GRASSFIELD_LANG=en FAKE_RC=2 FAKE_DEFAULT=x.desktop bash "$script" gio "$tmp/gone.txt") == *"“gone.txt” could not be opened It is no longer where it was." ]]; check "a file that went away" $?
[[ $(notice GRASSFIELD_LANG=en FAKE_RC=3 FAKE_DEFAULT=x.desktop bash "$script" xdg-open "$tmp/note.txt") == *"“note.txt” could not be opened The app that opens it did not start." ]]; check "xdg-open that found no tool" $?
[[ -z $(notice FAKE_RC=1 FAKE_DEFAULT=x.desktop bash "$script" xdg-open "$tmp/note.txt") ]]; check "an app that ended with an error of its own is no failure to open" $?
[[ -z $(notice FAKE_RC=0 bash "$script" gio "$tmp/note.txt") ]]; check "opened: nothing said" $?
[[ -z $(notice FAKE_NO_SERVER=1 FAKE_RC=2 FAKE_DEFAULT= bash "$script" gio "$tmp/note.txt") ]]; check "no notification server: none is started" $?

[[ $fails == 0 ]] && echo "open-real: PASS" && exit 0
echo "FAIL: tests/shell/open_real.sh"
exit 1
