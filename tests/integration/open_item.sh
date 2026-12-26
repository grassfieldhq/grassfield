#!/usr/bin/env bash
# grassfield-files --open (ADR-0083, R-6.13.5): what Glance's button runs. The built Files, offscreen, on a bus of its own, in a home of
# the test's own where a stand-in application is the default one of a document and of texts (it writes the path it gets).
#  1 a document, by its application, and a script, by the text editor, never run: Files ends by itself, no window
#  2 a program from the Internet, a launcher, a type no application opens: a window of Files that waits for the person, nothing started
#  3 the folder of an application that cannot start: its message needs a window too
# Needs dbus-run-session, setfattr and the built program (GRASSFIELD_FILES, or apps/files/build-direct.sh with g++, Qt 6 and KDE Frameworks
# 6); SKIPs without them.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/open-item.XXXXXX")
trap 'wait 2>/dev/null; rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
for tool in dbus-run-session setfattr; do command -v "$tool" >/dev/null || { echo "SKIP: open an item: no $tool"; exit 0; }; done
files=$root/.dev/build/grassfield-files
[[ -z ${GRASSFIELD_FILES:-} ]] || files=$GRASSFIELD_FILES
if [[ -z ${GRASSFIELD_FILES:-} ]] && command -v g++ >/dev/null && [[ -e /usr/lib/cmake/KF6KIO ]]; then
  "$root/apps/files/build-direct.sh" >"$tmp/build.log" 2>&1 || { tail -5 "$tmp/build.log"; echo "FAIL: grassfield-files does not build"; exit 1; }
fi
[[ -x $files ]] || { echo "SKIP: open an item: grassfield-files is not built"; exit 0; }

mkdir -p "$tmp/home/.local/share/applications" "$tmp/home/.config" "$tmp/items"
printf '#!/bin/sh\nprintf "%%s\\n" "$1" >"%s/started.$(basename "$1")"\n' "$tmp" >"$tmp/app"
chmod +x "$tmp/app"
printf '[Desktop Entry]\nType=Application\nName=Stand-in\nExec=%s %%f\nMimeType=application/vnd.ms-excel;text/plain;\n' "$tmp/app" >"$tmp/home/.local/share/applications/stand-in.desktop"
printf '[Desktop Entry]\nType=Application\nName=Absent\nExec=%s/absent %%f\nMimeType=application/vnd.ms-powerpoint;\n' "$tmp" >"$tmp/home/.local/share/applications/absent.desktop"
printf '[Default Applications]\napplication/vnd.ms-excel=stand-in.desktop\ntext/plain=stand-in.desktop\napplication/vnd.ms-powerpoint=absent.desktop\n' >"$tmp/home/.config/mimeapps.list"
printf '\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1 budget' >"$tmp/items/a budget.xls"
printf '\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1 talk' >"$tmp/items/talk.ppt"
printf '#!/bin/sh\ntouch "%s/ran.script"\n' "$tmp" >"$tmp/items/script.sh"
cp "$(command -v touch)" "$tmp/items/program"
chmod +x "$tmp/items/script.sh" "$tmp/items/program"
setfattr -n user.xdg.origin.url -v https://example.org/program "$tmp/items/program" 2>/dev/null || { echo "SKIP: open an item: no extended attributes in $tmp"; exit 0; }
printf '[Desktop Entry]\nType=Application\nName=Launcher\nExec=touch %s/ran.launcher\n' "$tmp" >"$tmp/items/launcher.desktop"
chmod +x "$tmp/items/launcher.desktop"
printf '\x01\x02\x03' >"$tmp/items/odd.zzz"

run() { # run ITEM SECONDS: Files' exit code into code.ITEM (124: still open then, a window waits)
  mkdir -p "$tmp/run.$1"; chmod 700 "$tmp/run.$1"
  env -i PATH="$PATH" HOME="$tmp/home" LANG=C.UTF-8 XDG_RUNTIME_DIR="$tmp/run.$1" XDG_CACHE_HOME="$tmp/run.$1/cache" XDG_STATE_HOME="$tmp/run.$1/state" \
    XDG_CONFIG_HOME="$tmp/home/.config" XDG_DATA_HOME="$tmp/home/.local/share" GRASSFIELD_CONFIG_HOME="$tmp/home/.config/grassfield" \
    QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 GRASSFIELD_DEV=1 \
    GRASSFIELD_FILES_QML="$root/apps/files/qml" QML_IMPORT_PATH="$root/ui" timeout "$2" dbus-run-session -- "$files" --open -- "$tmp/items/$1" >"$tmp/log.$1" 2>&1
  echo $? >"$tmp/code.$1"
}
for item in "a budget.xls" script.sh; do run "$item" 30 & done
for item in program launcher.desktop odd.zzz talk.ppt; do run "$item" 6 & done
wait
code() { cat "$tmp/code.$1"; }

desc="a document goes to its application, whole path in one argument, and Files ends"
check [ "$(code "a budget.xls") $(cat "$tmp/started.a budget.xls" 2>/dev/null)" = "0 $tmp/items/a budget.xls" ]
desc="a script opens in the text editor and is not run"
check bash -c '[ "$1" = "0 $2/items/script.sh" ] && [ ! -e "$2/ran.script" ]' _ "$(code script.sh) $(cat "$tmp/started.script.sh" 2>/dev/null)" "$tmp"
desc="a program from the Internet waits for an answer in a window"
check bash -c '[ "$1" = 124 ] && grep -q "asked" "$2"' _ "$(code program)" "$tmp/log.program"
desc="a launcher is refused in a window, never started"
check bash -c '[ "$1" = 124 ] && grep -q "open refused" "$2/log.launcher.desktop" && [ ! -e "$2/ran.launcher" ]' _ "$(code launcher.desktop)" "$tmp"
desc="a type no application opens: the choice is asked in a window"
check [ "$(code odd.zzz)" = 124 ]
desc="an application that cannot start: the window that says so"
check [ "$(code talk.ppt)" = 124 ]
desc="nothing else was started"
check [ "$(cd "$tmp" && ls -d started.* | wc -l)" = 2 ]
exit $fail
