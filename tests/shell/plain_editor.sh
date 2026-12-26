#!/usr/bin/env bash
# Plain, Omarchy's text editor, opens in Grassfield's colours of the appearance in use (packaging/bin/grassfield-plain, A13-16): the
# folder Plain reads its colours from shows Grassfield's to that process alone, Omarchy's own files are never written, and every case
# where that cannot be done opens Plain as Omarchy ships it. A stand-in for Plain that prints the colours it would read, a stand-in for
# the portal's answer; the real bubblewrap where it may run, else a stand-in that checks what it is asked.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
if ((EUID == 0)); then echo "SKIP: plain_editor: the hooks act for an ordinary user only"; exit 0; fi
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/plain.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fails=0
check() { if [[ $2 == "$3" ]]; then echo "PASS: plain_editor: $1"; else echo "FAIL: plain_editor: $1: got '$2', want '$3'"; fails=1; fi; }
mkdir -p "$tmp/bin" "$tmp/home/.local/state/omarchy/current" "$tmp/themes/tokyo-night"
echo 'background = "#1a1b26"' >"$tmp/themes/tokyo-night/colors.toml"
ln -s "$tmp/themes/tokyo-night" "$tmp/home/.local/state/omarchy/current/theme"
cat >"$tmp/editor" <<'E'
#!/bin/bash
printf '%s|%s\n' "$(sed -n 's/^background = "\(.*\)"/\1/p' "$HOME/.local/state/omarchy/current/theme/colors.toml")" "$*"
E
printf '#!/bin/sh\n[ -n "$ANSWER" ] || exit 1\necho "(<%%s>,)" | sed "s/%%s/$ANSWER/"\n' >"$tmp/bin/gdbus"
chmod +x "$tmp/editor" "$tmp/bin/gdbus"
if ! bwrap --dev-bind / / true 2>/dev/null; then
  echo "note: bubblewrap cannot run here: a stand-in shows the folder"
  cat >"$tmp/bin/bwrap" <<'E'
#!/bin/bash
# --dev-bind / / --ro-bind FROM TO command...: the folder TO is shown as FROM, here by another home.
[[ "$1 $2 $3 $4" == "--dev-bind / / --ro-bind" && -d $5 && -d $6 ]] || exit 1
from=$5; shift 6
[[ $1 == true ]] && exit 0
export HOME; HOME=$(mktemp -d "$TMPD/home.XXXX"); mkdir -p "$HOME/.local/state/omarchy/current"; ln -s "$from" "$HOME/.local/state/omarchy/current/theme"
exec "$@"
E
  chmod +x "$tmp/bin/bwrap"
fi
open() { # <portal's answer> [file...]
  ANSWER=$1; shift
  env ANSWER="$ANSWER" TMPD="$tmp" HOME="$tmp/home" PATH="$tmp/bin:$PATH" GRASSFIELD_DEV=1 GRASSFIELD_SESSION= GRASSFIELD_PLAIN_EDITOR="$tmp/editor" \
    GRASSFIELD_PLAIN_LOOKS="$root/packaging/plain" bash "$root/packaging/bin/grassfield-plain" "$@" 2>&1
}
light=$(sed -n 's/^background = "\(.*\)"/\1/p' "$root/packaging/plain/light/colors.toml")
dark=$(sed -n 's/^background = "\(.*\)"/\1/p' "$root/packaging/plain/dark/colors.toml")
check "a light desktop: Grassfield's light paper, the file as given" "$(open 'uint32 2' '/x/Notes de réunion.txt')" "$light|-- /x/Notes de réunion.txt"
check "a dark desktop: Grassfield's dark paper" "$(open 'uint32 1' /x/a.txt)" "$dark|-- /x/a.txt"
check "no answer from the portal: Omarchy's own" "$(open '' /x/a.txt)" "#1a1b26|-- /x/a.txt"
check "a file of Omarchy's theme folder: the real one is edited" "$(open 'uint32 2' "$tmp/themes/tokyo-night/colors.toml")" "#1a1b26|-- $tmp/themes/tokyo-night/colors.toml"
check "the same, by the folder's other name" "$(open 'uint32 2' "$tmp/home/.local/state/omarchy/current/theme/colors.toml" | cut -d'|' -f1)" "#1a1b26"
check "no file" "$(open 'uint32 2')" "$light|--"
check "Omarchy's theme is never written" "$(cat "$tmp/themes/tokyo-night/colors.toml")" 'background = "#1a1b26"'
rm "$tmp/home/.local/state/omarchy/current/theme"
check "no Omarchy theme at all: Plain opens all the same" "$(open 'uint32 2' /x/a.txt 2>/dev/null | tail -n 1 | cut -d'|' -f2)" "-- /x/a.txt"
entry=$root/packaging/xdg/applications/plain.desktop
check "this session's entry runs it, under Plain's own name" "$(grep -cx -e 'Exec=/usr/lib/grassfield/grassfield-plain %f' -e 'TryExec=/usr/bin/plain' -e 'StartupWMClass=plain' "$entry")" 3
exit "$fails"
