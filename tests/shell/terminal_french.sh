#!/usr/bin/env bash
# The programs that speak in a terminal answer in the person's language (docs/specs/i18n.md): the terminal the Store opens for
# Omarchy's recipes (grassfield-store-run), the login check pacman prints at each install (grassfield-login-check) and the desktop
# package's scriptlet. French for a French locale, English for any other, every line in both. Nothing is installed or started.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root" || exit 1
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/terminal-french.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fails=0
check() { if [[ $2 == *"$3"* ]]; then echo "PASS: terminal french: $1"; else echo "FAIL: terminal french: $1: got '$2', want '$3'"; fails=1; fi; }
unset LC_ALL LC_MESSAGES LANGUAGE
if ((EUID == 0)); then echo "SKIP: terminal french: the Store's script refuses root"; else
  mkdir -m 700 "$tmp/rt"
  store() { # <LANG> <deadline>: what the Store's terminal says (an operation runs once: a number of its own each time)
    env LANG="$1" XDG_RUNTIME_DIR="$tmp/rt" OMARCHY_PATH="$tmp/omarchy" bash -p packaging/store/grassfield-store-run "$(printf '%032x' "$RANDOM$RANDOM")" "$2" setup omarchy-install-game 2>&1
  }
  check "the Store's terminal, French" "$(store fr_FR.UTF-8 1)" "Cette demande est arrivée trop tard : rien n’a été lancé."
  check "the Store's terminal, English" "$(store en_US.UTF-8 1)" "This request came too late: nothing was run."
  check "the Store's terminal, another language" "$(store de_DE.UTF-8 1)" "This request came too late: nothing was run."
  exec 8>>"$tmp/rt/omarchy-update.lock"
  flock -n 8
  check "the Store's terminal, another installation" "$(store fr_FR.UTF-8 99999999999)" "Une autre installation ou une mise à jour d’Omarchy est en cours."
  exec 8>&-
fi
login() { env LANG="$1" GRASSFIELD_DEV=1 GRASSFIELD_SESSION= GRASSFIELD_LOGIN_ROOT="$tmp/none" GRASSFIELD_LOGIN_GREETD_ARGS= sh packaging/bin/grassfield-login-check 2>&1; }
check "the login check, French" "$(login fr_FR.UTF-8)" "ATTENTION : /usr/share/wayland-sessions/grassfield.desktop manque"
check "the login check, English" "$(login en_US.UTF-8)" "WARN: /usr/share/wayland-sessions/grassfield.desktop is missing"
scriptlet() { env LANG="$1" bash -c '. packaging/arch/grassfield-desktop.install; post_install' 2>&1; }
check "the package's text, French" "$(scriptlet fr_FR.UTF-8)" "grassfield: redémarrez une fois l’ordinateur"
check "the package's text, English" "$(scriptlet en_US.UTF-8)" "grassfield: restart the computer once"
# Every line that is said has both languages.
one=$(grep -nE '(^|[^_a-z])(ok|warn|say|refuse) "' packaging/bin/grassfield-login-check packaging/arch/grassfield-desktop.install packaging/store/grassfield-store-run | grep -v '" "' || true)
check "every line has its French" "${one:-none}" none
one=$(grep -nE 'finish [0-9]+ "[A-Za-z]' packaging/store/grassfield-store-run || true)
check "no answer of the Store's terminal is English only" "${one:-none}" none
exit "$fails"
