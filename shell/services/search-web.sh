#!/bin/sh
# search-web.sh WORDS: searches the web for WORDS in the person's browser, with the search engine they chose there (Search and Apps, "Search
# the Web"; docs/specs/search.md). The browser is the default one (xdg-settings); its entry's program is asked in its own way: Chromium
# and its family take "? words", Firefox and its family --search. Any other browser opens the address of a search engine that keeps no
# profile. WORDS is only ever an argument, never evaluated. tests/shell/search_web.sh.
words=$1
[ -n "$words" ] || exit 2

browser=$(xdg-settings get default-web-browser 2>/dev/null)
entry=
old=$IFS
IFS=:
for dir in "${XDG_DATA_HOME:-$HOME/.local/share}" ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do
  if [ -n "$browser" ] && [ -r "$dir/applications/$browser" ]; then
    entry=$dir/applications/$browser
    break
  fi
done
IFS=$old

if [ -n "$entry" ]; then
  # The program of the entry's first Exec line: its first word (a browser's entry quotes nothing).
  program=$(sed -n 's/^Exec=//p' "$entry" | head -n 1)
  program=${program%% *}
  if command -v -- "$program" >/dev/null 2>&1; then
    case ${program##*/} in
      *chrom* | brave* | *edge* | vivaldi* | helium*) exec "$program" "? $words" ;;
      *firefox* | librewolf* | zen*) exec "$program" --search "$words" ;;
    esac
  fi
fi

encoded=$(printf '%s' "$words" | od -An -v -tx1 | tr -d ' \n' | sed 's/../%&/g')
exec xdg-open "https://duckduckgo.com/?q=$encoded"
