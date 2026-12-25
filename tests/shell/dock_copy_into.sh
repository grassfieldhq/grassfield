#!/usr/bin/env bash
# Files dropped on a folder of the Dock (shell/dock/copy-into.py; S1-03 of the audit of 2026-12-25: a file whose name was in use was
# copied nowhere, `cp --no-clobber` answering 0, and a full or read-only folder said nothing): every item arrives, under the next free
# name when its own is in use, or is named as failed; nothing is replaced, nothing is left half done, and the progress is told.
set -euo pipefail
cd "$(dirname "$0")/../.."
helper=$PWD/shell/dock/copy-into.py
tmp=$(mktemp -d)
trap 'chmod -R u+w "$tmp"; rm -rf "$tmp"' EXIT
fail=0
expect() { if [[ $2 == "$3" ]]; then echo "PASS $1"; else echo "FAIL $1: got '$2', wanted '$3'"; fail=1; fi; }
last() { python3 -I -c 'import json,sys; o=json.loads(sys.stdin.read().strip().splitlines()[-1]); print("|".join(o["done"])+" / "+"|".join(o["failed"]))'; }
mkdir -p "$tmp/in/dir/deep" "$tmp/to"
echo new >"$tmp/in/a.txt"
echo old >"$tmp/to/a.txt"
echo x >"$tmp/in/dir/deep/x"
ln -s nowhere "$tmp/in/link"
echo h >"$tmp/in/.hidden"

rc=0
out=$(python3 -I "$helper" "$tmp/to" "$tmp/in/a.txt" "$tmp/in/dir/" "$tmp/in/link" "$tmp/in/.hidden") || rc=$?
expect "every item arrives" "$rc $(last <<<"$out")" "0 a 2.txt|dir|link|.hidden / "
expect "  the file that was there stays" "$(cat "$tmp/to/a.txt")" old
expect "  the new one beside it" "$(cat "$tmp/to/a 2.txt")" new
expect "  a folder whole, a link as a link" "$(cat "$tmp/to/dir/deep/x") $(readlink "$tmp/to/link")" "x nowhere"
out=$(python3 -I "$helper" "$tmp/to" "$tmp/in/a.txt" "$tmp/in/dir" "$tmp/in/.hidden")
expect "again: the next free names" "$(last <<<"$out")" "a 3.txt|dir 2|.hidden 2 / "

rc=0
out=$(python3 -I "$helper" "$tmp/to" "$tmp/in/gone" "$tmp/in/a.txt") || rc=$?
expect "one that cannot be read is named, the others arrive" "$rc $(last <<<"$out")" "1 a 4.txt / gone"
expect "nothing half done is left" "$(find "$tmp/to" -name '.grassfield-copy-*' | wc -l)" 0
rc=0
out=$(python3 -I "$helper" "$tmp/nowhere" "$tmp/in/a.txt") || rc=$?
expect "a folder that cannot be written: the item is named" "$rc $(last <<<"$out")" "1  / a.txt"

# How far it is: a copy slower than one look (a stand-in cp that takes its time).
mkdir "$tmp/bin"
printf '#!/bin/bash\n/usr/bin/cp "$@"\nsleep 1.3\n' >"$tmp/bin/cp"
chmod +x "$tmp/bin/cp"
head -c 200000 /dev/zero >"$tmp/in/big"
out=$(PATH="$tmp/bin:$PATH" python3 -I "$helper" "$tmp/to" "$tmp/in/big")
if grep -q '"progress": 0\.99' <<<"$out"; then echo "PASS the progress is told"; else echo "FAIL the progress: $out"; fail=1; fi
# Its reader goes away (a restart of the shell): the copy ends all the same.
PATH="$tmp/bin:$PATH" python3 -I "$helper" "$tmp/to" "$tmp/in/big" | true
sleep 0.2
expect "a copy whose reader left arrives" "$([[ -f "$tmp/to/big 2" ]] && echo yes)" yes
rc=0
python3 -I "$helper" "$tmp/to" "../x" 2>/dev/null || rc=$?
expect "a path that is not absolute is refused" "$rc" 2
exit $fail
