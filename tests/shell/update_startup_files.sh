#!/usr/bin/env bash
# Startup files an update could not prepare (docs/specs/updates.md U48): grassfield-update-helper's `startup-files` verb builds
# them again, and no later run hides that they are still missing. The helper is root-only: its own block and finish() are cut out
# of it and run on stand-ins (nothing here builds an image or needs root).
#   1. what it runs: Omarchy's rebuild when it is root's alone and Omarchy manages the boot loader, else limine-mkinitcpio, else
#      mkinitcpio -P; what it answers for a build that works, one that fails, one that builds nothing, and limine-mkinitcpio's exit 0
#      beside "mkinitcpio failed for kernel";
#   2. finish(): a run after a failed one still says `bootimage failed`, unless it built the images; a clean one says nothing;
#   3. the runner: --startup-files asks for that verb and no migration, and ends `done` with a restart, or `bootimage`.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
helper=$root/packaging/pacman/grassfield-update-helper
runner=$root/packaging/bin/grassfield-update-run
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/update-startup.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fails=0
pass() { echo "  ok   $1"; }
fail() { echo "  FAIL $1"; fails=$((fails + 1)); }
expect() { [[ $2 == "$3" ]] && pass "$1" || fail "$1: got '$2', want '$3'"; }

echo "== 1. the verb"
mkdir -p "$tmp/usr/bin" "$tmp/usr/share/omarchy/bin" "$tmp/status"
awk '/^if \[\[ \$verb == startup-files \]\]; then$/ && !done { on = 1 } on { print } on && /^fi$/ { exit }' "$helper" |
  sed "s#/usr/share/omarchy/bin/omarchy-boot-\(rebuild\|backend\)#$tmp/usr/share/omarchy/bin/omarchy-boot-\1#g; s#/usr/bin/\(limine-\)\?mkinitcpio#$tmp/usr/bin/\1mkinitcpio#g" >"$tmp/verb.sh"
grep -q 'startup ready' "$tmp/verb.sh" && pass "the block exists in the helper" || fail "the block is missing"
stub() { printf '#!/bin/sh\necho "%s $*" >>"%s/ran"\n%s\n' "$1" "$tmp" "$3" >"$2"; chmod +x "$2"; }
verb() { # root's alone (1|0): the block's end
  : >"$tmp/ran"
  : >"$tmp/log"
  ( verb=startup-files changing=0 inhibitor="" outcome=() log=$tmp/log alone=$1
    say() { :; }; progress() { :; }; systemd-inhibit() { :; }
    root_alone() { ((alone)); }
    finish() { echo "$1 ${outcome[*]}" >"$tmp/end"; exit 0; }
    . "$tmp/verb.sh" ) >>"$tmp/log" 2>&1 9</dev/null
  echo "$(cat "$tmp/end") ($(tr '\n' ',' <"$tmp/ran" | sed 's/ ,/,/; s/,$//'))"
}
made='echo "==> Initcpio image generation successful"'
stub mkinitcpio "$tmp/usr/bin/mkinitcpio" "$made"
expect "neither Limine's tool nor Omarchy's: every preset" "$(verb 1)" "0 startup ready (mkinitcpio -P)"
stub limine-mkinitcpio "$tmp/usr/bin/limine-mkinitcpio" 'exit 0'
expect "it exits 0 and made no image: not ready" "$(verb 1)" "0 bootimage failed (limine-mkinitcpio)"
stub limine-mkinitcpio "$tmp/usr/bin/limine-mkinitcpio" "$made"
expect "Limine's tool" "$(verb 1)" "0 startup ready (limine-mkinitcpio)"
stub limine-mkinitcpio "$tmp/usr/bin/limine-mkinitcpio" "$made; echo '==> ERROR: mkinitcpio failed for kernel linux'; exit 0"
expect "it exits 0 and says a kernel failed" "$(verb 1)" "0 bootimage failed (limine-mkinitcpio)"
stub limine-mkinitcpio "$tmp/usr/bin/limine-mkinitcpio" "$made"
stub rebuild "$tmp/usr/share/omarchy/bin/omarchy-boot-rebuild" "$made"
expect "Omarchy's rebuild without the program that names its boot loader: not used" "$(verb 1)" "0 startup ready (limine-mkinitcpio)"
backend() { printf '#!/bin/sh\n[ "$1" = --managed ] || exit 1\n%s\n' "$1" >"$tmp/usr/share/omarchy/bin/omarchy-boot-backend"; chmod +x "$tmp/usr/share/omarchy/bin/omarchy-boot-backend"; }
backend 'echo none'
expect "Omarchy manages no boot loader here: its rebuild would build nothing" "$(verb 1)" "0 startup ready (limine-mkinitcpio)"
rm "$tmp/usr/bin/limine-mkinitcpio"
expect "nor is there Limine's tool: every preset" "$(verb 1)" "0 startup ready (mkinitcpio -P)"
stub limine-mkinitcpio "$tmp/usr/bin/limine-mkinitcpio" 'echo "==> ERROR: mkinitcpio failed for kernel linux"; exit 0'
for loader in 'echo systemd-boot' 'echo limine' 'echo limine; echo systemd-boot'; do
  backend "$loader"
  expect "Omarchy's rebuild, root's alone ($loader)" "$(verb 1)" "0 startup ready (rebuild)"
done
expect "Omarchy's rebuild someone else can write: never run as root" "$(verb 0)" "0 bootimage failed (limine-mkinitcpio)"
stub rebuild "$tmp/usr/share/omarchy/bin/omarchy-boot-rebuild" 'exit 1'
expect "it fails" "$(verb 1)" "0 bootimage failed (rebuild)"

echo "== 2. the end of a later run"
awk '/^finish\(\) \{/ { on = 1 } on { print } on && /^}/ { exit }' "$helper" >"$tmp/finish.sh"
ends() { # startup_broken saw_initcpio_ok outcome...
  ( GU_DIR=$tmp/status op=x startup_broken=$1 saw_initcpio_ok=$2 outcome=("${@:3}")
    say() { :; }
    . "$tmp/finish.sh"
    finish 0 )
  tr '\n' '|' <"$tmp/status/x.exit"
}
expect "a run with nothing to do says it again" "$(ends 1 0 "packages 0")" "0|packages 0|bootimage failed|"
expect "a run that built the images does not" "$(ends 1 1 "packages 2")" "0|packages 2|"
expect "startup-files that worked does not" "$(ends 1 0 "startup ready")" "0|startup ready|"
expect "said once" "$(ends 1 0 "packages 2" "bootimage failed")" "0|packages 2|bootimage failed|"
expect "nothing was wrong" "$(ends 0 0 "packages 0")" "0|packages 0|"
grep -q "grep -qx 'bootimage failed' -- \"\$GU_DIR/\$previous.exit\"" "$helper" && pass "read from the run before" || fail "the run before is not read"

echo "== 3. the runner"
runs() { # its case's end for a helper that answered these tokens
  ( tokens=(0 "$@") verb=startup-files code=0 restart=""
    has() { local t; for t in "${tokens[@]:1}"; do [[ $t == "$1" || $t == "$1 "* ]] && return 0; done; return 1; }
    conclude() { echo "$1 $restart"; exit 0; }
    . <(awk '/^case \$code in$/ { on = 1 } on { print } on && /^esac$/ { exit }' "$runner"; awk '/^if \[\[ \$verb == startup-files \]\]; then$/ { on = 1 } on { print } on && /^fi$/ { exit }' "$runner") )
}
expect "ready: a restart finishes it" "$(runs "startup ready")" "done restart"
expect "still not" "$(runs "bootimage failed")" "bootimage "
expect "nothing to update, and an earlier run left them so" "$(runs "packages 0" "bootimage failed")" "bootimage "
expect "nothing to update" "$(runs "packages 0")" "up-to-date "
grep -q '\[\[ $# == 1 && $1 == --startup-files \]\] && { verb=startup-files; shift; }' "$runner" && pass "--startup-files is one of its two arguments" || fail "the runner does not take --startup-files"

((fails == 0)) && echo "PASS: update startup files" || { echo "FAIL: update startup files ($fails)"; exit 1; }
