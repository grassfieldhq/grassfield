#!/usr/bin/env bash
# show-items.sh URL FOLDER: shows the item URL (file://...) selected in its folder. The desktops' common request does it
# (org.freedesktop.FileManager1, ShowItems), but only when a program of Grassfield answers it: any other one that holds the name, or
# that the bus would start for it, is a second file manager in this session (services/open-real.sh: one for every folder). Without
# one, or when it refuses, Files is started on the item itself (--select); without Files, FOLDER opens in the person's file manager.
# tests/shell/show_items.sh.
set -u
url=${1:?}
folder=${2:?}
name=org.freedesktop.FileManager1

# The program that answers now, else the one the bus would start: the first activation file, in the bus's own order.
answers() {
  local program dir
  program=$(busctl --user status "$name" 2>/dev/null | sed -n 's/^Exe=//p')
  if [[ -z $program ]]; then
    local -a dirs
    IFS=: read -r -a dirs <<<"${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    for dir in "${XDG_RUNTIME_DIR:-/nonexistent}/dbus-1/services" "${dirs[@]/%//dbus-1/services}"; do
      if [[ -r $dir/$name.service ]]; then
        program=$(sed -n 's/^Exec=//p' "$dir/$name.service")
        break
      fi
    done
  fi
  program=${program%% *}
  [[ ${program##*/} == grassfield-* ]]
}

if answers && busctl --user --timeout=5 call "$name" /org/freedesktop/FileManager1 "$name" ShowItems ass 1 "$url" "" >/dev/null 2>&1; then
  exit 0
fi
files=${GRASSFIELD_FILES_BIN:-grassfield-files}
if command -v -- "$files" >/dev/null 2>&1; then
  exec "$files" --select -- "$url"
fi
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/open-real.sh" gio "$folder"
