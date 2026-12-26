#!/usr/bin/env bash
# Find end to end (ADR-0094 D-13, docs/specs/search.md "Find"): the real Search with sentences about a file, offscreen, against a stand-in for
# Files (search_find.d/files). Then what the stand-in was asked is read:
#   1 the probe's own checks (the filters' row, the files, what is missing, a kind without a date, closing: search_find.d/probe.qml);
#   2 each search is the location of the sentence, and Return on the filters opens Files on the same one;
#   3 another query and closing Search each stopped the search that ran.
# The reading of sentences is tests/unit/tst_searchfind.qml; the search itself, tests/unit/files/tst_search.cpp.
# Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: search_find: $tool is not installed"; exit 0; }
done
fail=0
check() { if "$@"; then echo "PASS: search_find: $desc"; else echo "FAIL: search_find: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-find.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
trap 'rm -rf "$tmp" "$rt"' EXIT
mkdir -p "$tmp/cfg/search" "$tmp/home" "$tmp/state" "$tmp/config" "$tmp/files"
mkdir -m 700 "$tmp/cache"
: >"$tmp/files/the name of yesterday.txt"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
cp tests/shell/search_chips/search/SearchPanel.qml "$tmp/cfg/search/"
cp tests/shell/search_find.d/probe.qml "$tmp/cfg/shell.qml"

env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DBUS_SESSION_BUS_ADDRESS HOME="$tmp/home" GF_FIND_SEEN="$tmp/seen" \
  GRASSFIELD_DEV=1 GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" GRASSFIELD_LANG=en LC_ALL=C.UTF-8 \
  GRASSFIELD_SEARCH_ROOT="$tmp/files" GRASSFIELD_FILES_CMD="$root/tests/shell/search_find.d/files" \
  GRASSFIELD_TRANSLATIONS_DIR="$root/.dev/translations" QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" \
  XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" QT_QPA_PLATFORM=offscreen timeout 90 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # Files, started on its own
desc="1 the probe: $(grep -o 'search-find: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "search-find: PASS" "$tmp/out"
grep -q "search-find: PASS" "$tmp/out" || grep -A3 "not so\|rror" "$tmp/out" | head -n 40 || true

asked() {
  python3 -I - "$tmp/seen" <<'PY'
import json, sys, urllib.parse
said = [json.loads(line) for line in open(sys.argv[1])]
searches = [s[1] for s in said if s != "stopped" and s[:1] == ["--search"]]
opened = [s for s in said if s != "stopped" and s[:1] != ["--search"]]
def rules(url):
    q = urllib.parse.parse_qs(urllib.parse.urlsplit(url).query, keep_blank_values=True)
    return q["q"][0], q.get("c", [])
if not all(u.startswith("grassfield-search:/?q=") for u in searches):
    sys.exit("another location: %r" % searches)
words, last = rules(searches[0])
if words != "devis" or [r.split(":")[:3] for r in last] != [["kind", "is-not", ""], ["modified", "after", ""], ["modified", "before", ""]]:
    sys.exit("last week: %r" % (rules(searches[0]),))
if ("Léa", ["kind:is::image"]) not in [rules(u) for u in searches] or ("secret", ["contents:contains::hello", "kind:is-not::folder"]) not in [rules(u) for u in searches]:
    sys.exit("the rules: %r" % [rules(u) for u in searches])
if opened != [["grassfield-search:/?q=devis&c=kind%3Ais-not%3A%3Afolder&c=modified%3Ayesterday%3A%3A"]] or opened[0][0] not in searches:
    sys.exit("opened: %r" % opened)
PY
}
desc="2 Files was asked for the sentence, and opened on the same search"
check asked
desc="3 another query and closing Search each stopped the search"
check test "$(grep -c '^"stopped"$' "$tmp/seen")" = 2
exit "$fail"
