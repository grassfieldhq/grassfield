#!/bin/sh
# file-types.sh [-n COUNT] PATH...: real MIME types of dropped files (Dock), for the dropped paths only. Prints one line per path,
# in order: the type (inode/directory for a folder, otherwise the content type from the shared MIME database including
# magic, as `gio info` reports it) or "-" when unknown. Only regular files and folders are looked at (a FIFO or a device
# is never opened: reading it could block). The first COUNT paths have a name that tells their type (DockModel.typeBatch): only
# whether they are folders is looked at. Of the others at most 32, each lookup bounded.
named=0
if [ "$1" = -n ]; then
  named=$2
  shift 2
fi
n=0
for p in "$@"; do
  n=$((n + 1))
  if [ "$n" -gt $((named + 32)) ]; then
    echo -
  elif [ -d "$p" ]; then
    echo inode/directory
  elif [ "$n" -gt "$named" ] && [ -f "$p" ] && [ -r "$p" ]; then
    t=$(timeout 2 gio info -a standard::content-type -- "$p" 2>/dev/null | sed -n 's/^ *standard::content-type: //p' | head -n 1)
    echo "${t:--}"
  else
    echo -
  fi
done
