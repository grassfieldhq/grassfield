#!/usr/bin/env bash
# A1-07: a new account's first session speaks the language chosen for it in Settings > Users (packaging/bin/grassfield-language-seed),
# and an account that has a language of its own is never touched. No bus and no Omarchy: a fake busctl, a fake omarchy-language.
set -euo pipefail
export GRASSFIELD_DEV=1
unset GRASSFIELD_SESSION OMARCHY_PATH
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/lang.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
mkdir -p "$tmp/bin"
cat >"$tmp/bin/busctl" <<'F'
#!/bin/sh
printf '%s\n' "$FAKE_LANGUAGE"
F
cat >"$tmp/bin/locale" <<'F'
#!/bin/sh
printf 'C\nPOSIX\nen_US.utf8\nfr_FR.utf8\nfr_CA.utf8\n'
F
# What Omarchy's own `seed` writes.
cat >"$tmp/bin/omarchy-language" <<'F'
#!/bin/sh
[ "$1" = seed ] || exit 9
mkdir -p "$XDG_CONFIG_HOME/omarchy" "$XDG_CONFIG_HOME/uwsm/env.d"
echo "$2" >"$XDG_CONFIG_HOME/omarchy/language"
echo "export LANG=seeded" >"$XDG_CONFIG_HOME/uwsm/env.d/50-omarchy-language"
F
chmod +x "$tmp"/bin/*
echo '{"en": {"locale": "en_US.UTF-8"}, "fr": {"locale": "fr_FR.UTF-8"}}' >"$tmp/locales.json"
seed() { # seed ACCOUNT LANGUAGE
  HOME=$tmp/$1 XDG_CONFIG_HOME=$tmp/$1/.config PATH=$tmp/bin:$PATH FAKE_LANGUAGE=$2 GRASSFIELD_LANGUAGE_LOCALES=$tmp/locales.json sh "$root/packaging/bin/grassfield-language-seed"
}

desc="the language kept for the account is the session's, and Omarchy is told"
check test "$(seed new 's "fr_FR.UTF-8"')|$(cat "$tmp/new/.config/omarchy/language")" = "fr_FR.UTF-8|fr"
desc="the next login changes nothing: the account has its own language now"
check test "$(seed new 's "en_US.UTF-8"')|$(cat "$tmp/new/.config/omarchy/language")" = "|fr"
desc="none kept: nothing, and nothing written"
check test "$(seed plain 's ""')" = "" -a ! -e "$tmp/plain/.config/omarchy"
desc="AccountsService not there: nothing"
check test "$(seed none '')" = ""
desc="a locale this computer does not have: nothing"
check test "$(seed absent 's "de_DE.UTF-8"')" = "" -a ! -e "$tmp/absent/.config/omarchy"
desc="a value that is no locale never reaches the environment"
check test "$(seed odd 's "fr_FR.UTF-8; id"')$(seed odd2 's "$(id)"')" = ""
desc="a language of Omarchy's in another country: this session's LANG, nothing written for the next"
check test "$(seed canada 's "fr_CA.UTF-8"')" = "fr_CA.UTF-8" -a ! -e "$tmp/canada/.config/omarchy"
desc="an account whose LANG alone was written keeps it"
mkdir -p "$tmp/old/.config/uwsm/env.d"
echo 'export LANG=en_US.UTF-8' >"$tmp/old/.config/uwsm/env.d/50-omarchy-language"
check test "$(seed old 's "fr_FR.UTF-8"')" = ""
desc="the session's environment file runs it before the session starts, and is still plain sh"
check bash -c 'sh -n "$1" && grep -q "grassfield-language-seed" "$1"' _ "$root/packaging/uwsm/env-grassfield"
exit $fail
