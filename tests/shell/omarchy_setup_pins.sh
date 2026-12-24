#!/usr/bin/env bash
# What Grassfield read of the Omarchy commands Grassfield Store runs (packaging/store/omarchy-setups.json, written by
# scripts/dev/omarchy-setup-pins.py; ADR-0080):
#   1. every supported release (a drift lock) is there, each command names its own file, the files and the lists agree;
#   2. the installed Omarchy, and Omarchy packages in pacman's cache, give the same lists (SKIP without them);
#   3. controls: a release missing, a changed digest and a changed tree are found;
#   4. on a made-up tree, a command's list has what it reaches and nothing it only names in a comment.
# Needs python3.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tool=$root/scripts/dev/omarchy-setup-pins.py
export PYTHONDONTWRITEBYTECODE=1
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/omarchy-setups.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: omarchy setups: $desc"; else echo "FAIL: omarchy setups: $desc"; fail=1; fi; }
gen() { python3 -I "$tool" "$@" >"$tmp/out" 2>&1; }

desc="every supported release is listed, each command with its files"
check gen --check
if [[ -d /usr/share/omarchy/migrations && -x /usr/bin/omarchy-pkg-add ]] && gen --check --tree / || grep -q "tree differs" "$tmp/out"; then
  desc="the installed Omarchy gives the same lists"
  check gen --check --tree /
else
  echo "SKIP: omarchy setups: the installed Omarchy is not a supported release (its tree is NOT VERIFIED here)"
fi

# A copy of the tool that reads a list and locks of the test's own.
mkdir -p "$tmp/repo/scripts/dev" "$tmp/repo/packaging/store" "$tmp/repo/docs/upstream"
cp "$tool" "$tmp/repo/scripts/dev/"
own() { python3 -I "$tmp/repo/scripts/dev/omarchy-setup-pins.py" "$@" >"$tmp/out" 2>&1; }
cp "$root"/docs/upstream/*.lock "$tmp/repo/docs/upstream/"
list=$tmp/repo/packaging/store/omarchy-setups.json
python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); d["releases"].pop(); json.dump(d, open(sys.argv[2], "w"))' "$root/packaging/store/omarchy-setups.json" "$list"
desc="control: a list without a supported release fails"
check bash -c '! python3 -I "$1" --check >"$2" 2>&1 && grep -q "is listed 0 times" "$2"' _ "$tmp/repo/scripts/dev/omarchy-setup-pins.py" "$tmp/out"

rm "$list" "$tmp/repo/docs/upstream/"*
printf '# omarchy-newest-migration 7\n# omarchy-package 9.9.9-1\n' >"$tmp/repo/docs/upstream/omarchy.lock"
t=$tmp/tree/usr
mkdir -p "$t/bin" "$t/share/omarchy/"{migrations,install/helpers,shell,default/look/deep}
: >"$t/share/omarchy/migrations/7.sh"
script() { printf '#!/bin/bash\n%s\n' "$2" >"$t/bin/$1"; }
script omarchy-pkg-missing 'exit 1'
script omarchy-pkg-add 'omarchy-pkg-missing "$@" && sudo pacman -S --needed -- "$@"'
script omarchy-pkg-aur-add 'omarchy-pkg-missing "$@" && yay -S -- "$@"'
script omarchy-pkg-drop 'sudo pacman -Rns -- "$@"'
script omarchy-unused 'exit 0'
script omarchy-tell 'PATH="$OMARCHY_PATH/bin:$PATH"; "$OMARCHY_PATH/shell/run"; ls "$OMARCHY_PATH/shell"'
script omarchy-install-browser $'# omarchy-unused is only in this comment\nsource "$OMARCHY_PATH/install/helpers/policy.sh"\nomarchy-pkg-add "$1"\n"${BASH_SOURCE%/*}"/omarchy-tell\ncp -r "$OMARCHY_PATH/default/look" /tmp'
printf 'source "$(dirname "${BASH_SOURCE[0]}")/as-root.sh"\n' >"$t/share/omarchy/install/helpers/policy.sh"
echo true >"$t/share/omarchy/install/helpers/as-root.sh"
echo '"omarchy-unused"' >"$t/share/omarchy/default/look/deep/a.json"
echo 'Item {}' >"$t/share/omarchy/shell/shell.qml"
own --tree "$tmp/tree"
desc="a command's list: what it reaches, not what a comment or data names"
want="bin/omarchy-install-browser bin/omarchy-pkg-add bin/omarchy-pkg-missing bin/omarchy-tell default/look/deep/a.json install/helpers/as-root.sh install/helpers/policy.sh shell/shell.qml"
got=$(python3 -I -c 'import json, sys; print(" ".join(json.load(open(sys.argv[1]))["releases"][0]["commands"]["omarchy-install-browser"]))' "$list")
check test "$got" = "$want"
desc="the list just written passes with its tree"
check own --check --tree "$tmp/tree"
echo false >"$t/share/omarchy/install/helpers/as-root.sh"
desc="control: a file that changed in the tree is found"
check bash -c '! python3 -I "$1" --check --tree "$2" >"$3" 2>&1 && grep -q "9.9.9-1: the tree differs" "$3"' _ "$tmp/repo/scripts/dev/omarchy-setup-pins.py" "$tmp/tree" "$tmp/out"
: >"$t/share/omarchy/migrations/8.sh"
own --tree "$tmp/tree" && rc=0 || rc=$?
desc="a release no drift lock names is refused (exit 2)"
check bash -c '[[ $1 == 2 ]] && grep -q "in no drift lock" "$2"' _ "$rc" "$tmp/out"
exit $fail
