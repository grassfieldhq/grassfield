#!/usr/bin/env bash
# Setting Grassfield's updates up leaves a computer that can install an app (docs/specs/updates.md U16): pacman refuses every
# `pacman -S` while a repository of its configuration has no database, whatever the package, so grassfield-channel-helper's `set`
# and `restore` fetch [grassfield]'s own. The library's gf_sync (packaging/pacman/grassfield-channel.sh, its paths pointed at a
# temporary tree) with the real pacman, in a throwaway root (fakeroot, file:// repositories; no network, nothing of the system
# read or changed):
#   1. the defect: with [grassfield]'s database gone, an app of another repository cannot be installed;
#   2. gf_sync fetches that database alone; the other repositories' keep their age; no lock and no file is left behind;
#   3. another channel's database, however recent, is replaced (P7); a server that is away keeps what was there and says so;
#   4. set and restore call it, in the order of U16.
# SKIP without pacman, fakeroot, bsdtar or repo-add.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
for c in pacman fakeroot bsdtar repo-add zstd; do command -v "$c" >/dev/null || { echo "SKIP: $c is not installed"; exit 0; }; done
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/channel-sync.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fails=0
pass() { echo "  ok   $1"; }
fail() { echo "  FAIL $1"; fails=$((fails + 1)); }
expect() { [[ $2 == "$3" ]] && pass "$1" || fail "$1: got '$2', want '$3'"; }

mk() { # repository name version
  local d
  d=$(mktemp -d "$tmp/pk.XXXXXX")
  mkdir -p "$tmp/$1" "$d/usr/share/$2" && echo "$3" >"$d/usr/share/$2/v"
  printf 'pkgname = %s\npkgbase = %s\npkgver = %s\npkgdesc = t\nurl = https://example.invalid\nbuilddate = 1\npackager = t\nsize = 1\narch = any\n' "$2" "$2" "$3" >"$d/.PKGINFO"
  (cd "$d" && bsdtar -cf - .PKGINFO usr | zstd -q >"$tmp/$1/$2-$3-any.pkg.tar.zst")
  repo-add -q "$tmp/$1/$4.db.tar.gz" "$tmp/$1/$2-$3-any.pkg.tar.zst" >/dev/null 2>&1
}
mk extra meld 1-1 extra
mk beta grassfield-desktop 2-1 grassfield
mk stable grassfield-desktop 1-1 grassfield
db=$tmp/root/var/lib/pacman
mkdir -p "$db/local" "$tmp/root/cache" "$tmp/run" "$tmp/hooks" "$tmp/etc"
# The system's configuration: its own options, another repository, [grassfield] through its Include.
printf '[options]\nRootDir = %s\nDBPath = %s/\nCacheDir = %s\nHookDir = %s\nLogFile = /dev/null\nArchitecture = auto\nSigLevel = Never\nDisableSandbox\n\n[extra]\nServer = file://%s/extra\n\n[grassfield]\nInclude = %s/etc/grassfield.conf\n' \
  "$tmp/root" "$db" "$tmp/root/cache" "$tmp/hooks" "$tmp" "$tmp" >"$tmp/etc/pacman.conf"
server() { printf 'Server = file://%s/%s\n' "$tmp" "$1" >"$tmp/etc/grassfield.conf"; }
sed -e "s#^GF_PACMAN_CONF=.*#GF_PACMAN_CONF=$tmp/etc/pacman.conf#" -e "s#^GF_LOCK_DIR=.*#GF_LOCK_DIR=$tmp/run#" \
  "$root/packaging/pacman/grassfield-channel.sh" >"$tmp/lib.sh"
sync() { fakeroot -- bash -c 'set -uo pipefail; export LC_ALL=C; GF_PROG=test; . "$1"; GF_DBPATH=$2; exec 9<"$1"; gf_sync' _ "$tmp/lib.sh" "$db" >"$tmp/out" 2>&1; }
pm() { LC_ALL=C fakeroot -- pacman --config "$tmp/etc/pacman.conf" --noconfirm --noprogressbar "$@"; }
says() { if pm "$@" >"$tmp/out" 2>&1; then echo accepted; else echo refused; fi; }

echo "== 1. a repository without its database"
server beta
pm -Sy >/dev/null 2>&1
expect "an app can be installed" "$(says -Sp meld)" accepted
rm "$db/sync/grassfield.db"
expect "[grassfield]'s database gone: not even an app of another repository" "$(says -Sp meld)" refused
grep -q 'could not find database' "$tmp/out" && pass "for that reason" || { fail "for another reason"; cat "$tmp/out"; }

echo "== 2. gf_sync"
touch -d '2020-01-02 03:04:05' "$db/sync/extra.db"
sync; rc=$?
expect "it succeeds, silently" "$rc:$(cat "$tmp/out")" "0:"
[[ -f $db/sync/grassfield.db ]] && pass "the database is there" || fail "the database is missing"
expect "an app can be installed again" "$(says -Sp meld)" accepted
expect "the other repositories keep their age (no half-refreshed system)" "$(stat -c %Y "$db/sync/extra.db")" "$(date -d '2020-01-02 03:04:05' +%s)"
expect "no lock and no temporary file is left" "$(ls -A "$tmp/run"; ls "$db"/db.lck 2>/dev/null)" ""

echo "== 3. another channel, and a server that is away"
touch -d '2100-01-01' "$db/sync/grassfield.db"
server stable
sync
expect "the other channel's database is not kept, however recent" "$(pm -Sl grassfield 2>/dev/null)" "grassfield grassfield-desktop 1-1"
server nowhere
sync; rc=$?
expect "a server that is away is no failure of the change" "$rc" 0
grep -q 'could not be fetched now' "$tmp/out" && pass "and it is said" || fail "nothing was said: $(cat "$tmp/out")"
[[ -f $db/sync/grassfield.db ]] && pass "what was there stays: apps can still be installed" || fail "the database went"
expect "still able to install an app" "$(says -Sp meld)" accepted

echo "== 4. who calls it"
body() { awk -v name="$1" 'index($0, name "() {") == 1 { on = 1 } on { print } on && /^}/ { exit }' "$root/packaging/pacman/grassfield-channel.sh"; }
expect "set: the file, the lines, then the database" "$(body gf_set | grep -oE 'gf_(write_file|add_lines|sync|drop_synced)' | tr '\n' ' ')" "gf_write_file gf_add_lines gf_sync "
body gf_restore | grep -q 'grassfield.db ]] || gf_sync' && pass "restore: when it is missing" || fail "restore does not fetch a missing database"

((fails == 0)) && echo "PASS: channel sync" || { echo "FAIL: channel sync ($fails)"; exit 1; }
