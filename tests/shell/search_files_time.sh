#!/usr/bin/env bash
# P4's end-to-end line (docs/specs/search.md S5, docs/testing/gates.md): "search keystroke->files N ms", from the key to the frame that
# shows the first files, with the real Search and the real find-files.py on a small folder, offscreen (search_files_time.d/probe.qml).
#   1 the probe's own checks;
#   2 one line for a typed query that finds files, none for a query replaced at once, that finds none, that nobody typed, or behind a
#     closed Search; a file only the reading of the whole disk finds says so;
#   3 the time holds the wait after the key, and the line holds no word of the query;
#     The probe also checks that a file shows while another source is still to answer, that the same files are drawn once, and that the
#     files which answer the new words too stay on the screen from one key to the next, a search whose words grew going on;
#   4 scripts/gates/p4-search-latency.sh reads these very lines.
# Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: search_files_time: $tool is not installed"; exit 0; }
done
fail=0
check() { if "$@"; then echo "PASS: search_files_time: $desc"; else echo "FAIL: search_files_time: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-files-time.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
trap 'rm -rf "$tmp" "$rt"' EXIT
mkdir -p "$tmp/cfg/search" "$tmp/home" "$tmp/state" "$tmp/config" "$tmp/files/1/2/3/4/5/6/7/8/9"
mkdir -m 700 "$tmp/cache"
mkdir "$tmp/bin"
# The index of documents: it knows one file by what it holds, and takes its time. Never the machine's own.
cat >"$tmp/bin/localsearch" <<EOF
#!/bin/sh
case "\$*" in *" three") sleep 1 && echo "file://$tmp/files/1/minutes.txt" ;; *) exit 1 ;; esac
EOF
chmod +x "$tmp/bin/localsearch"
touch "$tmp/files/1/minutes.txt" "$tmp/files/zorblat.txt" "$tmp/files/quux zorblat.txt" "$tmp/files/quux zorblat b.txt" "$tmp/files/report one.txt" "$tmp/files/report two.txt" "$tmp/files/1/report three.txt" "$tmp/files/1/2/3/4/5/6/7/8/9/deepnote.txt"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
cp tests/shell/search_chips/search/SearchPanel.qml "$tmp/cfg/search/"
cp tests/shell/search_files_time.d/probe.qml "$tmp/cfg/shell.qml"

# No index: the short walk finds the files at once, and the whole reading what lies deeper than it goes.
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DBUS_SESSION_BUS_ADDRESS HOME="$tmp/home" PATH="$tmp/bin:$PATH" \
  GRASSFIELD_DEV=1 GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" GRASSFIELD_LANG=en LC_ALL=C.UTF-8 \
  GRASSFIELD_SEARCH_ROOT="$tmp/files" GRASSFIELD_SEARCH_PLOCATE_DB="$tmp/none.db" \
  GRASSFIELD_TRANSLATIONS_DIR="$root/.dev/translations" QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" \
  XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" QT_QPA_PLATFORM=offscreen timeout 90 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
desc="1 the probe: $(grep -o 'search-files-time: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "search-files-time: PASS" "$tmp/out"
grep -q "search-files-time: PASS" "$tmp/out" || grep -A3 "not so\|rror" "$tmp/out" | head -n 40 || true

# The lines of a step: what the shell logged between its mark and the next one.
step() { sed -n "/probe: $1\$/,/probe: /p" "$tmp/out" | sed -n 's/.*grassfield-shell: \(search keystroke->files .*\)/\1/p'; }
one() { [[ $(step "$1") =~ ^search\ keystroke-\>files\ [0-9]+\ ms,\ $2\ files\ via\ $3$ ]]; }
no_line() { [[ -z $(step "$1") ]]; }
desc="2 files found: one line, with their number and what found them ($(step found))"
check one found 3 index
desc="2 a query replaced at once: one line, the last query's ($(step replaced))"
check one replaced 3 index
desc="2 no file found: no line"
check no_line none
desc="2 a source that takes its time holds nothing up: the line of the file found by its name ($(step slow))"
check one slow 1 index
desc="2 files that were on the screen with the key: no line, but for the two queries that had none"
check test "$(step kept | grep -c "via index" || true)" = 2
desc="2 a query nobody typed: no line"
check no_line untyped
desc="2 a file only the whole disk holds: the line says so ($(step disk))"
check one disk 1 "the disk"
desc="2 Search closed: no line"
check no_line closed
desc="3 the time holds the 100 ms the search waits after a key"
ms=$(step found | grep -oE '[0-9]+ ms' | cut -d' ' -f1 || true)
check test "${ms:-0}" -ge 100
desc="3 no word of the query in the line"
check bash -c '! grep -E "keystroke->files" "$1" | grep -qiE "report|deepnote"' _ "$tmp/out"
desc="4 the gate's tool reads these lines"
out=$(bash scripts/gates/p4-search-latency.sh --files 0 --limit-ms 100000 --shell-log-files "$tmp/out" --min 1 2>&1) || true
check grep -q "^P4 files, key to screen: PASS .*n=$(grep -c "keystroke->files .* via index" "$tmp/out") " <<<"$out"
[[ $fail == 0 ]] || printf '%s\n' "$out"
exit "$fail"
