#!/usr/bin/env bash
# Test for shell/services/search-web.sh ("Search the Web"): the default browser is asked with its own search engine (Chromium's "? words",
# Firefox's --search), any other opens an address; the words are one argument, never evaluated. Stand-ins record their arguments.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
mkdir -p "$root/.dev"
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-$root/.dev}/search-web.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
fails=0
mkdir -p "$tmp/bin" "$tmp/data/applications"
for app in chromium firefox flatpak other xdg-open; do
  printf '#!/bin/sh\nprintf "%s" >"%s/call"\nfor a; do printf "|%%s" "$a" >>"%s/call"; done\n' "$app" "$tmp" "$tmp" >"$tmp/bin/$app"
done
printf '#!/bin/sh\necho "$BROWSER_ENTRY"\n' >"$tmp/bin/xdg-settings"
chmod +x "$tmp/bin"/*
entry() { printf '[Desktop Entry]\nExec=%s\n[Desktop Action new]\nExec=other --new\n' "$2" >"$tmp/data/applications/$1"; }
entry chromium.desktop "chromium %U"
entry firefox.desktop "$tmp/bin/firefox %u"
entry org.mozilla.firefox.desktop "flatpak run org.mozilla.firefox @@u %u @@"
entry other.desktop "other %u"
export PATH=$tmp/bin:$PATH XDG_DATA_HOME=$tmp/data XDG_DATA_DIRS=$tmp/none
check() { # <name> <entry> <words> <want>
  rm -f "$tmp/call"
  BROWSER_ENTRY=$2 sh "$root/shell/services/search-web.sh" "$3"
  local got
  got=$(cat "$tmp/call" 2>/dev/null)
  if [[ $got == "$4" ]]; then echo "PASS search-web: $1"; else echo "FAIL search-web: $1 (got $got)"; fails=1; fi
}
check "Chromium searches with its engine" chromium.desktop 'météo $(id) "x"' 'chromium|? météo $(id) "x"'
check "Firefox too" firefox.desktop "--version" "firefox|--search|--version"
check "a browser in a sandbox gets an address" org.mozilla.firefox.desktop "été & cie" "xdg-open|https://duckduckgo.com/?q=%c3%a9%74%c3%a9%20%26%20%63%69%65"
check "an unknown browser too" other.desktop "a" "xdg-open|https://duckduckgo.com/?q=%61"
check "no default browser" "" "a" "xdg-open|https://duckduckgo.com/?q=%61"
check "nothing to search" chromium.desktop "" ""
exit "$fails"
