#!/usr/bin/env bash
# open-real.sh OPENER TARGET...: the open policy of a REAL Grassfield session (GRASSFIELD_SESSION=1, not dev).
#
# One file manager for every folder the system opens, whatever the user's default handler is. Here
# every folder target (a directory, or the Trash: trash:/ or trash:///) opens in Grassfield Files, one process for all of
# them; every other target goes to the opener the shell asked for (OPENER: `gio` runs `gio open`, `xdg-open` runs
# `xdg-open`) so files keep the user's default handler. The shell starts this script in an application scope of its own
# (Apps.scoped, uwsm-app), so the application it starts lives there too.
#
# GRASSFIELD_FILES_BIN overrides the Files command (tests). Without it, and when grassfield-files is not installed, the
# targets go to the opener like any other (nothing is lost).
set -u

opener=${1:-}
shift || true
[[ $# -gt 0 ]] || exit 1

files_bin=${GRASSFIELD_FILES_BIN:-grassfield-files}

# Percent-decoding of a file: URL path.
urldecode() { printf '%b' "${1//%/\\x}"; }

is_folder() { # <target>
  local t=$1 path
  case $t in
    trash:/ | trash:///) return 0 ;; # Files lists both as trash:/ (the Dock opens trash:/, gio and others write trash:///)
    file://localhost/*) path=$(urldecode "${t#file://localhost}") ;;
    file:///*) path=$(urldecode "${t#file://}") ;;
    /*) path=$t ;;
    *) return 1 ;;
  esac
  [[ -d $path ]]
}

folders=()
others=()
for t in "$@"; do
  if command -v -- "$files_bin" >/dev/null 2>&1 && is_folder "$t"; then
    folders+=("$t")
  else
    others+=("$t")
  fi
done

# Strings: English is the source; the French translation is the `fr:` case of tr (as packaging/bin/grassfield-migrate-notify).
lang=${GRASSFIELD_LANG:-${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}}
lang=${lang%%[_.@]*}
tr() {
  case "$lang:$1" in
    fr:"“%s” could not be opened") printf '%s' "Impossible d’ouvrir « %s »" ;;
    fr:"No app on this computer opens this kind of file. You can look for one in Grassfield Store.") printf '%s' "Aucune app de cet ordinateur n’ouvre ce genre de fichier. Vous pouvez en chercher une dans Grassfield Store." ;;
    fr:"It is no longer where it was.") printf '%s' "Il n’est plus là où il était." ;;
    fr:"The app that opens it did not start.") printf '%s' "L’app qui l’ouvre n’a pas démarré." ;;
    *) printf '%s' "$1" ;;
  esac
}

# A click that opens nothing says so: one notice, with what the person can do. Only while a server holds the name (SS-05: nothing
# here starts another notification daemon by D-Bus activation).
say_failed() { # <target>
  local t=$1 path=$1 why name
  case $t in file://localhost/*) path=$(urldecode "${t#file://localhost}") ;; file:///*) path=$(urldecode "${t#file://}") ;; esac
  name=${path%/}
  name=${name##*/}
  if [[ $path == /* && ! -e $path ]]; then
    why=$(tr "It is no longer where it was.")
  elif [[ $path == /* && -z $(xdg-mime query default "$(xdg-mime query filetype "$path" 2>/dev/null)" 2>/dev/null) ]]; then
    why=$(tr "No app on this computer opens this kind of file. You can look for one in Grassfield Store.")
  else
    why=$(tr "The app that opens it did not start.")
  fi
  busctl --user --auto-start=no call org.freedesktop.Notifications /org/freedesktop/Notifications org.freedesktop.Notifications GetServerInformation >/dev/null 2>&1 || return 0
  # shellcheck disable=SC2059  # the format is this script's own text, the name its argument
  notify-send -a Grassfield -- "$(printf "$(tr "“%s” could not be opened")" "${name:-$t}")" "$why" >/dev/null 2>&1
}

run_opener() {
  local t
  case $opener in
    # xdg-open can stay as long as the application: its own "no such file" (2) and "no tool for it" (3) alone are failures here.
    xdg-open)
      for t in "$@"; do
        (
          xdg-open "$t" >/dev/null 2>&1 </dev/null
          rc=$?
          ((rc == 2 || rc == 3)) && say_failed "$t"
        ) &
      done ;;
    *) for t in "$@"; do gio open "$t" >/dev/null 2>&1 </dev/null || say_failed "$t"; done ;;
  esac
}

if [[ ${#others[@]} -gt 0 ]]; then
  run_opener "${others[@]}"
fi
if [[ ${#folders[@]} -gt 0 ]]; then
  exec "$files_bin" "${folders[@]}"
fi
wait
