#!/usr/bin/env bash
# grassfield-connect-class (ADR-0093 lot C7, a root program: R12) against a pretend kernel (tests/fixtures/fake-bluetooth-kernel.cpp): what it
# asks of each adapter, what it remembers, and that it puts it back. Neither root nor Bluetooth is needed, and none is touched.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
command -v g++ >/dev/null || { echo "SKIP connect_class: g++ is not installed"; exit 0; }
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/connect-class.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if [[ $2 == "$3" ]]; then echo "PASS connect_class: $1"; else echo "FAIL connect_class: $1: wanted [$2], got [$3]"; fail=1; fi; }
g++ -std=c++20 -O1 "$root/bridges/connect/class/main.cpp" "$root/tests/fixtures/fake-bluetooth-kernel.cpp" -o "$tmp/class" || { echo "FAIL connect_class: it does not build"; exit 1; }
export FAKE_DIR=$tmp
is() { tr '\n' '|' <"$tmp/$1" 2>/dev/null; }
run() { "$tmp/class" "$@" 2>"$tmp/said"; echo $?; }

printf '0 1 12\n3 1 4\n' >"$tmp/adapters" # a laptop with a second adapter
check "one word of two" "2 2 2" "$(run) $(run both) $(run hands-free now)"
check "nothing changed" "0 1 12|3 1 4|" "$(is adapters)"
check "hands-free" 0 "$(run hands-free)"
check "every adapter says so" "0 4 8|3 4 8|" "$(is adapters)"
check "what they were is remembered" "0 1 12|3 1 4|" "$(is memory)"
check "for root alone" 600 "$(stat -c %a "$tmp/memory")"
check "again" 0 "$(run hands-free)"
check "it is not forgotten for that" "0 1 12|3 1 4|" "$(is memory)"
check "computer" 0 "$(run computer)"
check "each is what it was" "0 1 12|3 1 4|" "$(is adapters)"
check "and nothing is remembered" no "$([[ -e $tmp/memory ]] && echo yes || echo no)"
check "computer, without a change before" "0 0 1 12|3 1 4|" "$(run computer) $(is adapters)"
printf '0 4 8\n' >"$tmp/adapters" # somebody else's choice
check "what was hands-free before is left so" "0 0 4 8|" "$(run hands-free) $(run computer >/dev/null; is adapters)"

printf '0 1 12\n3 1 4\n' >"$tmp/adapters"
check "one that refuses is said" 1 "$(FAKE_REFUSES=3 run hands-free)"
check "by its name" "grassfield-connect-class: hci3 does not take another class" "$(cat "$tmp/said")"
check "the other one is hands-free, then what it was" "0 4 8|3 1 4| 0 0 1 12|3 1 4|" "$(is adapters) $(run computer) $(is adapters)"

# Bluetooth off (the person turned it off while an iPhone's messages were allowed): the adapter says no kind.
printf '0 1 12\n3 1 4\n' >"$tmp/adapters"
run hands-free >/dev/null
check "one that is off is put back all the same" "0 0 1 12|3 1 4|" "$(FAKE_OFF=0 run computer) $(is adapters)"
check "and then nothing is remembered" no "$([[ -e $tmp/memory ]] && echo yes || echo no)"
check "off, its kind is not known: it is neither changed nor remembered" "0 0 1 12|3 4 8| 3 1 4|" "$(FAKE_OFF=0 run hands-free) $(is adapters) $(is memory)"
check "on again, it is" "0 0 4 8|3 4 8| 0 1 12|3 1 4|" "$(run hands-free) $(is adapters) $(is memory)"
check "asked again while it is off, what it was stays known" "0 0 1 12|3 1 4|" "$(FAKE_OFF=0 run hands-free) $(is memory)"
check "one that refuses to be put back is remembered, the other is not" "1 0 1 12|3 4 8| 3 1 4|" "$(FAKE_REFUSES=3 run computer) $(is adapters) $(is memory)"
check "for the next time" "0 0 1 12|3 1 4| no" "$(run computer) $(is adapters) $([[ -e $tmp/memory ]] && echo yes || echo no)"
run hands-free >/dev/null
printf '3 4 8\n' >"$tmp/adapters"
check "one that is gone is forgotten" "0 3 1 4| no" "$(run computer) $(is adapters) $([[ -e $tmp/memory ]] && echo yes || echo no)"
printf '0 0 0\n' >"$tmp/adapters" # on, of no kind in particular
check "one of no kind is not one that is off" "0 0 4 8| 0 0 0|" "$(run hands-free) $(is adapters) $(is memory)"
check "and is put back so" "0 0 0 0|" "$(run computer) $(is adapters)"
printf '0 1 12\n' >"$tmp/adapters"
run hands-free >/dev/null
printf '0 2 4\n' >"$tmp/adapters"
check "one that became something else since is left so" "0 0 2 4| no" "$(run computer) $(is adapters) $([[ -e $tmp/memory ]] && echo yes || echo no)"

printf 'x 1 12\n0 99 4\n0 1 5\n' >"$tmp/memory"
printf '0 4 8\n' >"$tmp/adapters"
check "a memory that is damaged changes nothing" "0 0 4 8|" "$(run computer) $(is adapters)"
rm -f "$tmp/memory"
echo mine >"$tmp/other"
ln -s "$tmp/other" "$tmp/memory"
printf '0 1 12\n' >"$tmp/adapters"
check "a link in its place is not followed, and nothing is changed" "1 0 1 12| mine" "$(run hands-free) $(is adapters) $(cat "$tmp/other")"
rm -f "$tmp/memory"
: >"$tmp/adapters"
check "no adapter" 0 "$(run hands-free)"
check "a kernel that does not answer ends it" "1 grassfield-connect-class: the kernel does not say its adapters" "$(FAKE_SILENT=1 run hands-free) $(cat "$tmp/said")"
exit $fail
