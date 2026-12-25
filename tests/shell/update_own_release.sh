#!/usr/bin/env bash
# Update Now installs a new Grassfield (docs/specs/updates.md U26): grassfield-update-helper downloads the new grassfield-desktop
# alone to read its record, while the installed compositor, Store and login themes need the desktop of exactly their own
# version. Played with the real pacman, in a throwaway root (fakeroot; no network, nothing of the system read or changed), on
# small packages that carry the dependencies, provides and conflicts of the real PKGBUILD:
#   1. the helper's own command (cut out of it: `pacman -Sw` with every dependency left aside) downloads it, whatever the
#      packages declare, and still refuses a file that is not the one the database describes;
#   2. the way through for the published betas, whose helper asks `pacman -Sw grassfield-desktop`: refused without the
#      PKGBUILD's `provides`, accepted with it, from every published version and any pkgrel;
#   3. the whole update then goes through, and a partial upgrade of the desktop alone stays refused.
# SKIP without pacman, fakeroot, bsdtar or repo-add.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
helper=$root/packaging/pacman/grassfield-update-helper
for c in pacman fakeroot bsdtar repo-add zstd; do command -v "$c" >/dev/null || { echo "SKIP: $c is not installed"; exit 0; }; done
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/update-own.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fails=0
pass() { echo "  ok   $1"; }
fail() { echo "  FAIL $1"; fails=$((fails + 1)); }
expect() { [[ $2 == "$3" ]] && pass "$1" || fail "$1: got '$2', want '$3'"; }

# The PKGBUILD's version and what each package function declares, read from the PKGBUILD itself (makepkg's own functions absent).
declared() { # package field
  (cd "$root/packaging/arch" && pkgdir=$tmp/none srcdir=$tmp/none && source ./PKGBUILD >/dev/null 2>&1
    if [[ $1 == version ]]; then printf '%s-%s\n' "$pkgver" "$pkgrel"; exit; fi
    # The declarations of the function only: its lines up to the first command.
    body=$(declare -f "package_$1" | awk 'NR > 2 && /^ *(depends|provides|conflicts)\+?=/')
    depends=() provides=() conflicts=()
    eval "$body"
    declare -n out=$2
    ((${#out[@]})) && printf '%s\n' "${out[@]}")
}
version=$(declared version)
mapfile -t provides < <(declared grassfield-desktop provides)
mapfile -t conflicts < <(declared grassfield-desktop conflicts | grep '^grassfield-')
echo "== the package this tree builds: $version, provides ${#provides[@]} earlier versions"
want=$(cd "$root/packaging/release-notes" && printf '%s\n' *.en.txt | sed 's/\.en\.txt$//' | grep -vxF "$(tr -d '[:space:]' <"$root/VERSION")" | tr -d - | sed 's/^/grassfield-desktop=/' | sort)
expect "it provides every version that has release notes, itself aside" "$(printf '%s\n' "${provides[@]}" | sort)" "$want"
for p in grassfield-compositor grassfield-store grassfield-login-themes; do
  expect "$p needs the desktop of its own version" "$(declared "$p" depends | grep '^grassfield-desktop=')" "grassfield-desktop=$version"
done

mk() { # folder name version [depend|provides|conflict value]...
  local out=$1 n=$2 v=$3 d
  shift 3
  d=$(mktemp -d "$tmp/pk.XXXXXX")
  mkdir -p "$d/usr/share/$n" && echo "$v" >"$d/usr/share/$n/v"
  { printf 'pkgname = %s\npkgbase = grassfield\npkgver = %s\npkgdesc = t\nurl = https://example.invalid\nbuilddate = 1\npackager = t\nsize = 1\narch = any\n' "$n" "$v"
    while (($#)); do printf '%s = %s\n' "$1" "$2"; shift 2; done; } >"$d/.PKGINFO"
  (cd "$d" && bsdtar -cf - .PKGINFO usr | zstd -q >"$out/$n-$v-any.pkg.tar.zst")
  rm -rf "$d"
}
others=(grassfield-compositor grassfield-store grassfield-login-themes)
release() { # folder version [with the PKGBUILD's provides and conflicts]
  local x args=()
  mkdir -p "$1"
  if [[ ${3-} == declared ]]; then
    for x in "${provides[@]}"; do args+=(provides "$x"); done
    for x in "${conflicts[@]}"; do args+=(conflict "${x//$version/$2}"); done
  fi
  mk "$1" grassfield-desktop "$2" "${args[@]}"
  for x in "${others[@]}"; do mk "$1" "$x" "$2" depend "grassfield-desktop=$2"; done
  repo-add -q "$1/grassfield.db.tar.gz" "$1"/*.pkg.tar.zst >/dev/null 2>&1
}
next=9.0.0-1
release "$tmp/bare" "$next"
release "$tmp/good" "$next" declared
fresh() { # repository installed-version: a root with that version installed, its databases synced
  rm -rf "$tmp/root" && mkdir -p "$tmp/root/var/lib/pacman" "$tmp/root/cache" "$tmp/hooks"
  printf '[options]\nArchitecture = auto\nSigLevel = Never\nDisableSandbox\n[grassfield]\nServer = file://%s\n' "$1" >"$tmp/pacman.conf"
  [[ -d $tmp/old-$2 ]] || { mkdir -p "$tmp/old-$2"; mk "$tmp/old-$2" grassfield-desktop "$2"; for x in "${others[@]}"; do mk "$tmp/old-$2" "$x" "$2" depend "grassfield-desktop=$2"; done; }
  pm -U "$tmp/old-$2"/*.pkg.tar.zst >"$tmp/out" 2>&1 && pm -Sy >>"$tmp/out" 2>&1 || { fail "the root with $2 could not be made"; tail -3 "$tmp/out"; }
}
pm() { LC_ALL=C fakeroot -- pacman --config "$tmp/pacman.conf" --root "$tmp/root" --dbpath "$tmp/root/var/lib/pacman" --cachedir "$tmp/root/cache" --hookdir "$tmp/hooks" --logfile /dev/null --noconfirm "$@"; }
says() { if pm "$@" >"$tmp/out" 2>&1; then echo accepted; else echo refused; fi; }
versions() { pm -Q 2>/dev/null | awk '{ print $2 }' | sort -u | tr '\n' ' '; }

echo "== 1. the helper's own download"
# Its arguments, as written in download(), without the operation's folders.
mapfile -t args < <(awk '/^download\(\) \{/ { on = 1 } on && /pacman_watch fetch/ { sub(/.*pacman_watch fetch [0-9] [0-9] /, ""); sub(/ --dbpath .*/, ""); gsub(/ /, "\n"); print; exit }' "$helper")
expect "the helper downloads with -Sw" "${args[0]-}" -Sw
fresh "$tmp/bare" 1.0.0rc15-1
expect "a new version whose packages declare nothing more: the helper reads it" "$(says "${args[@]}" -- grassfield-desktop)" accepted
[[ -f $tmp/root/cache/grassfield-desktop-$next-any.pkg.tar.zst ]] && pass "the file is in the cache" || fail "the file is not in the cache"
expect "nothing was installed by it" "$(versions)" "1.0.0rc15-1 "
fresh "$tmp/bare" 1.0.0rc15-1
cp "$tmp/bare/grassfield-desktop-$next-any.pkg.tar.zst" "$tmp/kept" && printf 'x' >>"$tmp/bare/grassfield-desktop-$next-any.pkg.tar.zst"
expect "a file that is not the one of the database is still refused" "$(says "${args[@]}" -- grassfield-desktop)" refused
mv "$tmp/kept" "$tmp/bare/grassfield-desktop-$next-any.pkg.tar.zst"

echo "== 2. the published helpers"
fresh "$tmp/bare" 1.0.0rc15-1
expect "their step (pacman -Sw grassfield-desktop) without the provides (the defect)" "$(says -Sw --noprogressbar -- grassfield-desktop)" refused
for old in "${provides[@]#grassfield-desktop=}"; do
  fresh "$tmp/good" "$old-1"
  expect "from $old-1" "$(says -Sw --noprogressbar -- grassfield-desktop)" accepted
done
fresh "$tmp/good" "${provides[-1]#grassfield-desktop=}-3"
expect "from a rebuild of the last one (pkgrel 3)" "$(says -Sw --noprogressbar -- grassfield-desktop)" accepted

echo "== 3. the transaction"
expect "the whole update goes through" "$(says -Su --noprogressbar):$(versions)" "accepted:$next "
fresh "$tmp/good" "${provides[-1]#grassfield-desktop=}-1"
expect "the desktop alone is refused (one release: the shell and the plugin speak one protocol)" "$(says -S --noprogressbar -- grassfield-desktop)" refused
grep -q 'conflict' "$tmp/out" && pass "on the conflict with an older package of the release" || { fail "refused for another reason"; tail -3 "$tmp/out"; }

((fails == 0)) && echo "PASS: update own release" || { echo "FAIL: update own release ($fails)"; exit 1; }
