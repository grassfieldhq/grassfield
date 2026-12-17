#!/usr/bin/env bash
# shell/services/emoji-insert.sh (Emoji & Characters, ADR-0045 OC-3; docs/specs/clipboard.md ES-7): wl-copy first (glyph
# after -- with --type text/plain --sensitive), else wtype when wl-copy is missing or fails, else "missing"; the glyph
# reaches the command as one argument, exactly, and is never evaluated (a glyph that reads as a command substitution runs
# nothing); an empty glyph is refused. Stubs only: nothing types or copies anything.
set -uo pipefail   # no -e: every check runs and prints PASS or FAIL
root=$(cd "$(dirname "$0")/../.." && pwd)
script=$root/shell/services/emoji-insert.sh
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/emoji-insert.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if [[ $2 == 0 ]]; then echo "PASS: $1"; else echo "FAIL: $1"; fail=1; fi; }

# A stub that records its arguments, one per line, in $tmp/<name>.args.
stub() {
  mkdir -p "$1"
  printf '#!/bin/sh\nfor a in "$@"; do printf "%%s\\n" "$a"; done >"%s/%s.args"\n' "$tmp" "$2" >"$1/$2"
  chmod 755 "$1/$2"
}
run() { env -i PATH="$1" HOME="$tmp" /bin/sh "$script" "${@:2}"; }

glyph=$(printf '\360\237\221\213')   # waving hand, U+1F44B
stub "$tmp/both" wl-copy
stub "$tmp/both" wtype
mkdir -p "$tmp/only-wtype" "$tmp/failing"
stub "$tmp/only-wtype" wtype
stub "$tmp/failing" wtype
stub "$tmp/failing" wl-copy
printf 'exit 1\n' >>"$tmp/failing/wl-copy"
chmod 755 "$tmp/failing/wl-copy"

# 1. wl-copy in PATH wins: it gets the glyph after --, sensitive, and the script says copied.
out=$(run "$tmp/both" "$glyph")
[[ $out == copied ]]; check "wl-copy runs (it says copied)" $?
[[ $(cat "$tmp/wl-copy.args") == $'--type\ntext/plain\n--sensitive\n--\n'"$glyph" ]]; check "wl-copy gets --type text/plain --sensitive -- and the glyph" $?
[[ ! -e $tmp/wtype.args ]]; check "wtype does not run when wl-copy copied" $?

# 2. No wl-copy: wtype types the glyph after --.
rm -f "$tmp"/*.args
out=$(run "$tmp/only-wtype" "$glyph")
[[ $out == typed ]]; check "without wl-copy, wtype runs (it says typed)" $?
[[ $(cat "$tmp/wtype.args") == "--"$'\n'"$glyph" ]]; check "wtype gets -- then the glyph" $?

# 3. wl-copy fails: wtype types the glyph.
rm -f "$tmp"/*.args
out=$(run "$tmp/failing" "$glyph")
[[ $out == typed ]]; check "when wl-copy fails, wtype runs (it says typed)" $?
[[ $(cat "$tmp/wl-copy.args") == $'--type\ntext/plain\n--sensitive\n--\n'"$glyph" && $(cat "$tmp/wtype.args") == "--"$'\n'"$glyph" ]]; check "wl-copy was tried, then wtype got the glyph" $?

# 4. Neither: "missing", success, nothing run.
rm -f "$tmp"/*.args
mkdir -p "$tmp/empty"
rc=0; out=$(run "$tmp/empty" "$glyph") || rc=$?
[[ $out == missing && $rc == 0 ]]; check "without either it says missing and exits 0" $?
[[ -z $(ls "$tmp"/*.args 2>/dev/null) ]]; check "nothing ran" $?

# 5. A glyph that reads as shell code is an argument only.
rm -f "$tmp"/*.args
hostile='$(touch '"$tmp"'/pwned)`touch '"$tmp"'/pwned2`'
out=$(run "$tmp/both" "$hostile")
[[ $out == copied && $(tail -n1 "$tmp/wl-copy.args") == "$hostile" ]]; check "a glyph that reads as code arrives as is" $?
[[ ! -e $tmp/pwned && ! -e $tmp/pwned2 ]]; check "it is never evaluated" $?

# 6. An empty glyph is refused before anything runs.
rm -f "$tmp"/*.args
rc=0; run "$tmp/both" "" >/dev/null || rc=$?
[[ $rc == 2 && -z $(ls "$tmp"/*.args 2>/dev/null) ]]; check "an empty glyph is refused (exit 2), nothing runs" $?

exit $fail
