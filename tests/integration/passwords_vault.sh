#!/usr/bin/env bash
# Grassfield Passwords' Vault (apps/passwords/src/secretvault.cpp; ADR-0114) against the real gnome-keyring: a throwaway keyring in a scratch home, on a
# private session bus, filled with secret-tool with Sanaga's own words (its src/keyring.rs). Never the bus, the keyring or a secret of whoever runs it.
#  1 what is listed: the logins of both profiles and the network place, none of Sanaga's own secrets, nothing of another program
#  2 a password is read, changed in its item with the attributes as they were, added, renamed and removed through the app's code
#  3 what the app adds, Sanaga finds: `secret-tool lookup` with its four attributes, and the item it lists
#  6 the key of a one-time code is an item that Sanaga's words never find, and a password saved again leaves it there
#  4 a locked Vault says so and gives nothing; no prompt is asked for
#  5 without a Secret Service the answer is "absent"
#  7 a Vault without a password (Omarchy's own) is a text file: the app knows it, and what is written in one line without a "\\" is the same after a restart
#    and so when only one of its keyrings is such a file
# Needs gnome-keyring-daemon, secret-tool, dbus-run-session, gdbus and the gtest headers; SKIPs without them.
#
#   tests/integration/passwords_vault.sh
set -uo pipefail
umask 077
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for tool in gnome-keyring-daemon secret-tool dbus-run-session gdbus; do
  command -v "$tool" >/dev/null || { echo "SKIP: passwords_vault: no $tool"; exit 0; }
done
[[ -f /usr/include/gtest/gtest.h ]] || { echo "SKIP: passwords_vault: gtest not installed"; exit 0; }
bin=${GRASSFIELD_PASSWORDS_TESTS:-$root/.dev/build/passwords-unit-tests}
if [[ -z ${GRASSFIELD_PASSWORDS_TESTS:-} ]]; then
  "$root/apps/passwords/build-direct.sh" --tests >/dev/null || { echo "FAIL: passwords_vault: the tests do not build"; exit 1; }
fi

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch"/{home,data,config,run}
cat >"$scratch/inside.sh" <<'INSIDE'
set -uo pipefail
bin=$1 failed=0
ok() { if "${@:2}"; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
gtest() { GF_TEST_KEYRING=1 timeout 60 "$bin" --gtest_brief=1 --gtest_filter="RealVault.$1" >"$HOME/$1.log" 2>&1 && ! grep -q "SKIPPED" "$HOME/$1.log" || { cat "$HOME/$1.log"; return 1; }; }
found() { [[ $(secret-tool lookup -- "${@:2}") == "$1" ]]; }

# 5, before anything answers for the Secret Service (this bus starts no service by itself).
ok "without a Secret Service, the Vault is absent" gtest NoServiceIsAnAnswer

ask() { gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method "org.freedesktop.DBus.$1" org.freedesktop.secrets 2>/dev/null; }
# The keyring goes to the background: its process is the one that holds the name.
holder() { local pid; pid=$(ask GetConnectionUnixProcessID); pid=${pid#(uint32 }; echo "${pid%,)}"; }
answers() { for _ in $(seq 100); do [[ -n $(holder) ]] && return; sleep 0.1; done; echo "FAIL: gnome-keyring does not start"; exit 1; }
leaves() { local pid; pid=$(holder); [[ -z $pid ]] || kill "$pid"; for _ in $(seq 100); do [[ -z $(holder) ]] && return; sleep 0.1; done; }
trap leaves EXIT
printf 'a test password' | gnome-keyring-daemon --unlock --components=secrets >/dev/null 2>&1 &
answers
sanaga() { printf '%s' "$4" | secret-tool store --label "Sanaga : $2 ($3)" -- application sanaga profile "$1" site "$2" user "$3"; }
sanaga "" https://example.com ana 'main-secret ☀'
sanaga work https://example.com ana work-secret
sanaga "" https://api.anthropic.com "" sk-key
sanaga "" sanaga://sync "" phrase
sanaga "" sanaga-mcp:files "" token
printf x | secret-tool store --label "Another program's" -- application chrome site https://example.com user ana
printf nas | secret-tool store --label "smb://ana@nas.local" -- xdg:schema org.grassfield.NetworkPassword protocol smb server nas.local user ana key smb-ana@nas.local realm "" port 0

ok "the app's Vault lists, reads, changes, adds, renames and removes" gtest ListsReadsChangesAddsAndRemoves
ok "Sanaga finds what was added" found "added secret" application sanaga profile "" site https://added.example user bob
ok "one of the two profiles has the new password, the other its own" bash -c '
  a=$(secret-tool lookup -- application sanaga profile "" site https://example.com user ana); b=$(secret-tool lookup -- application sanaga profile work site https://example.com user ana)
  [[ "$a|$b" == "changed ☀|work-secret" || "$a|$b" == "main-secret ☀|changed ☀" ]]'
ok "Sanaga's own secrets are as they were" found phrase application sanaga profile "" site sanaga://sync user ""

ok "the key of a one-time code is an item of its own" gtest ACodeIsAnItemOfItsOwn
code() { [[ $(secret-tool lookup -- xdg:schema org.grassfield.OneTimeCode profile "" site https://example.com user ana) == otpauth://totp/* ]]; }
ok "Sanaga finds the password, not the key" bash -c '[[ $(secret-tool lookup -- application sanaga profile "" site https://example.com user ana) == *☀ ]]'
ok "nor does a list of all that is Sanaga’s name it" bash -c '! secret-tool search --all -- application sanaga 2>&1 | grep -q "OneTimeCode\|otpauth\|one-time code"'
sanaga "" https://example.com ana 'saved again'
ok "a password that Sanaga saves again leaves the key" code
ok "and is saved" found 'saved again' application sanaga profile "" site https://example.com user ana

gdbus call --session --dest org.freedesktop.secrets --object-path /org/freedesktop/secrets --method org.freedesktop.Secret.Service.Lock \
  "['/org/freedesktop/secrets/collection/login']" >/dev/null
ok "a locked Vault says that it is" gtest ALockedVaultGivesNothing
ok "and that it has a password" gtest OneWithAPasswordIsNoTextFile
# A keyring never opened since the session began: only its file is there.
leaves
gnome-keyring-daemon --foreground --components=secrets >/dev/null 2>&1 &
answers
ok "and so does one that was never opened" gtest ALockedVaultGivesNothing

# 7
leaves
rings=$XDG_DATA_HOME/keyrings
plain() { rm -f "$rings"/*; printf '[keyring]\ndisplay-name=Default keyring\nctime=0\nmtime=0\nlock-on-idle=false\nlock-after=false\n\n' >"$rings/Default_keyring.keyring"; printf 'Default_keyring' >"$rings/default"; }
plain
restart() { leaves; gnome-keyring-daemon --foreground --components=secrets >/dev/null 2>&1 & answers; }
restart
ok "a Vault without a password is known for one" gtest OneWithoutAPasswordIsATextFile
one='MIGHAgEA_-x.eyJzaXRlIjoiYSJ9'
printf '%s' "$one" | secret-tool store --label one -- kind one
printf 'a\\nb' | secret-tool store --label escaped -- kind escaped
ok "a secret is written as it is" grep -qxF 'secret=a\nb' "$rings/Default_keyring.keyring"
restart
ok "what holds none of its signs is the same after a restart" found "$one" kind one
ok "a backslash is not (why the app refuses one here)" bash -c '[[ $(secret-tool lookup -- kind escaped) != "a\\nb" ]]'
# Why nothing of ours may write a "\n" there. The keyring reads its file again once it wrote it at another second than the one that it knew: no login is needed.
leaves
plain
restart
printf '%s' "$one" | secret-tool store --label one -- kind one
printf 'a\\nb' | secret-tool store --label escaped -- kind escaped
sleep 1.2
printf x | secret-tool store --label more -- kind more
ok "another secret is saved, and a \"\\n\" is a line break in the same session" found $'a\nb' kind escaped
sleep 1.2
printf x | secret-tool store --label another -- kind another
restart
ok "one more, and at the next login it has taken every other secret with it" bash -c '[[ -z $(timeout 10 secret-tool lookup -- kind one 2>/dev/null) ]]'
# What it makes of each, once. (Written here, as it would: saved one after the other, some would be read more than once.)
leaves
plain
after=('ordinary' 'end ' ' one' '  two' 'a\sb' 'a\\b' 'a\\\\b' 'a\qb' 'a\' '\sone' '\tone' $'\tone' $' \rone' $'end\n' $'end\r' $'end\r\n')
for i in "${!after[@]}"; do
  printf '[%d]\nitem-type=0\ndisplay-name=after\nsecret=%s\nmtime=1\nctime=1\n\n[%d:attribute0]\nname=kind\ntype=string\nvalue=after\n\n[%d:attribute1]\nname=was\ntype=string\nvalue=%s\n\n' \
    $((i + 1)) "${after[i]}" $((i + 1)) $((i + 1)) "$(printf '%s' "${after[i]}" | od -An -v -tx1 | tr -d ' \n')"
done >>"$rings/Default_keyring.keyring"
restart
secret-tool lookup -- kind after >/dev/null # (which opens it: it has no password)
ok "what it makes of each is what the synchronisation expects" gtest WhatATextFileMakesOfASecret
# A keyring with a password takes the new secrets, and the logins are still in the one without: what is changed there is changed in that file.
leaves
plain
restart
sanaga "" https://example.com ana older
leaves
printf 'login' >"$rings/default"
printf 'a test password' | gnome-keyring-daemon --unlock --components=secrets >/dev/null 2>&1 &
answers
ok "one of two keyrings without a password is known too" gtest OneOfItsKeyringsHasNoPassword
exit "$failed"
INSIDE
cat >"$scratch/bus.conf" <<'CONF'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig><type>session</type><listen>unix:tmpdir=/tmp</listen>
<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>
CONF
env -i PATH="$PATH" LANG=C.UTF-8 HOME="$scratch/home" XDG_DATA_HOME="$scratch/data" XDG_CONFIG_HOME="$scratch/config" XDG_RUNTIME_DIR="$scratch/run" \
  dbus-run-session --config-file="$scratch/bus.conf" -- bash "$scratch/inside.sh" "$bin"
