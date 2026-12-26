#!/usr/bin/env bash
# grassfield-connect-set and grassfield-connect-helper (ADR-0093 D5) with stand-ins for pkexec, systemctl, pacman, ufw and the Store's
# helper: what each word means, the order of the steps, every exit code. The real ones are tests/integration/connect_helper.sh.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { # <what> <want> <got>
  if [[ $2 == "$3" ]]; then echo "PASS connect_set: $1"; else echo "FAIL connect_set: $1: wanted [$2], got [$3]"; fail=1; fi
}
((EUID != 0)) || { echo "SKIP connect_set: the command refuses to run as root"; exit 0; }

mkdir -p "$tmp/bin" "$tmp/root/usr/bin" "$tmp/root/etc/ufw"
cat >"$tmp/bin/pkexec" <<'X'
#!/bin/bash
echo "pkexec ${*##*/}" >>"$T/calls"
exit "$(cat "$T/pkexec.rc" 2>/dev/null || echo 0)"
X
cat >"$tmp/bin/systemctl" <<'X'
#!/bin/bash
echo "systemctl $*" >>"$T/calls"
case "$*" in
  *is-enabled*) [[ -e $T/enabled ]] ;;
  *is-active*) [[ -e $T/firewalld ]] ;;
  *"enable --now"*) [[ ! -e $T/broken ]] ;;
esac
X
chmod +x "$tmp/bin/"*
export T=$tmp
set_cmd() { env GRASSFIELD_DEV=1 GRASSFIELD_SESSION= GRASSFIELD_CONNECT_ROOT="$tmp/root" GRASSFIELD_CONNECT_PKEXEC="$tmp/bin/pkexec" \
  GRASSFIELD_CONNECT_SYSTEMCTL="$tmp/bin/systemctl" "$root/packaging/bin/grassfield-connect-set" "$@" 2>"$tmp/err"; }
calls() { grep -v 'is-enabled\|is-active' "$tmp/calls" 2>/dev/null | tr '\n' '|'; rm -f "$tmp/calls"; }
engine() { printf '#!/bin/sh\n' >"$tmp/root/usr/bin/kdeconnectd"; chmod +x "$tmp/root/usr/bin/kdeconnectd"; }
comment=67726173736669656c642d636f6e6e656374
enable="systemctl --user daemon-reload|systemctl --user enable --now --quiet grassfield-connect.service|"

check "no engine" "off missing" "$(set_cmd)"
rm -f "$tmp/calls"
set_cmd on; check "no engine and no Store to install it: no password is asked" "7 " "$? $(calls)"
mkdir -p "$tmp/root/usr/lib/grassfield"; printf '#!/bin/sh\n' >"$tmp/root/usr/lib/grassfield/grassfield-store-helper"; chmod +x "$tmp/root/usr/lib/grassfield/grassfield-store-helper"
set_cmd on; check "no engine: the helper installs it, then Connect starts" "0 pkexec grassfield-connect-helper on|$enable" "$? $(calls)"
engine
check "no firewall" "off none" "$(set_cmd)"
touch "$tmp/firewalld"
check "another firewall" "off other" "$(set_cmd)"
rm "$tmp/firewalld"
echo 'ENABLED=yes' >"$tmp/root/etc/ufw/ufw.conf"
check "ufw without the rules" "off closed" "$(set_cmd)"
echo '### tuple ### allow udp 1716 0.0.0.0/0 any 10.0.0.0/8 in' >"$tmp/root/etc/ufw/user.rules"
check "a rule that is not Connect's" "off closed" "$(set_cmd)"
# The rules as ufw 0.36 writes them: "### tuple ### allow PROTOCOL PORTS TO any FROM in comment=HEX".
tuples() { # <protocol> <ports> [comment]
  local network
  for network in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 169.254.0.0/16; do printf '\n### tuple ### allow %s %s 0.0.0.0/0 any %s in%s\n' "$1" "$2" "$network" "${3+ comment=$3}"; done
}
tuples udp 1716 "$comment" >"$tmp/root/etc/ufw/user.rules"
touch "$tmp/enabled"
check "the discovery alone does not open Connect" "on closed" "$(set_cmd)"
tuples tcp 1716:1764 "$comment" | head -n 6 >>"$tmp/root/etc/ufw/user.rules"
check "nor three networks of four" "on closed" "$(set_cmd)"
{ tuples udp 1716 "$comment"; tuples tcp 1716:1764 "$comment"; } >"$tmp/root/etc/ufw/user.rules"
check "on, with the rules" "on open" "$(set_cmd)"
sed -i "s|^\(.* udp .* 192.168.0.0/16 in\) comment=.*|\1|; s|^\(.* tcp .* 10.0.0.0/8 in\) comment=.*|\1 comment=6b6465|" "$tmp/root/etc/ufw/user.rules"
check "one of them is the person's own" "on open" "$(set_cmd)"
{ tuples udp 1716; tuples tcp 1716:1764; } >"$tmp/root/etc/ufw/user.rules"
check "all of them are" "on open" "$(set_cmd)"
{ tuples udp 1716 "$comment"; tuples tcp 1716:1764 "$comment"; } >"$tmp/root/etc/ufw/user.rules"
rm -f "$tmp/calls"

set_cmd on; check "on when nothing is missing asks no password" "0 $enable" "$? $(calls)"
: >"$tmp/root/etc/ufw/user.rules"
set_cmd on; check "on opens the firewall first" "0 pkexec grassfield-connect-helper on|$enable" "$? $(calls)"
for pair in "3 3" "4 4" "5 5" "1 1" "126 6" "127 6"; do
  echo "${pair% *}" >"$tmp/pkexec.rc"
  set_cmd on; check "the helper's ${pair% *}: nothing is started" "${pair#* } pkexec grassfield-connect-helper on|" "$? $(calls)"
done
echo 0 >"$tmp/pkexec.rc"
touch "$tmp/broken"
set_cmd on; check "a service that does not start" 1 "$?"
rm "$tmp/broken" "$tmp/calls"
stop="systemctl --user disable --now --quiet grassfield-connect.service|systemctl --user stop --quiet grassfield-connect-engine.service|"
set_cmd off; check "off with nothing to close" "0 $stop" "$? $(calls)"
echo "### tuple ### allow udp 1716 0.0.0.0/0 any 10.0.0.0/8 in comment=$comment" >"$tmp/root/etc/ufw/user.rules"
set_cmd off; check "off stops, then closes" "0 ${stop}pkexec grassfield-connect-helper off|" "$? $(calls)"
tuples tcp 1716:1764 "$comment" | tail -n 2 >"$tmp/root/etc/ufw/user.rules"
set_cmd off; check "whichever rule is left" "0 ${stop}pkexec grassfield-connect-helper off|" "$? $(calls)"
{ tuples udp 1716; tuples tcp 1716:1764 6b6465; } >"$tmp/root/etc/ufw/user.rules"
set_cmd off; check "the person's own rules are nothing to close" "0 $stop" "$? $(calls)"
tuples udp 1716 "$comment" >"$tmp/root/etc/ufw/user.rules"
sed -i 's/yes/no/' "$tmp/root/etc/ufw/ufw.conf"
set_cmd off; check "off closes them in a firewall that is off too" "0 ${stop}pkexec grassfield-connect-helper off|" "$? $(calls)"
sed -i 's/no/yes/' "$tmp/root/etc/ufw/ufw.conf"
echo 1 >"$tmp/pkexec.rc"
set_cmd off; check "ports that stay open are said" "1 1" "$? $(grep -c 'still open' "$tmp/err")"
set_cmd stop; check "an unknown word" 2 "$?"
set_cmd on now; check "two words" 2 "$?"
rm -f "$tmp/calls"
env GRASSFIELD_DEV=1 GRASSFIELD_SESSION= "$root/packaging/bin/grassfield-connect-set" on 2>"$tmp/err"
check "a development session changes nothing" "1 1" "$? $(grep -c 'dev guard' "$tmp/err")"

# The helper, its root check and its tools replaced: the real file otherwise.
mkdir -p "$tmp/sbin"
cat >"$tmp/sbin/ufw" <<'X'
#!/bin/bash
# Keeps "allow ..." lines the way `ufw show added` prints them.
T=@T@
[[ ${1-} == --force ]] && shift
case $1 in
  show) echo "Added user rules (see 'ufw status' for running firewall):"; cat "$T/rules" ;;
  allow)
    [[ $* == *::* && -e $T/no-ipv6 ]] && { echo "ERROR: IPv6 support not enabled" >&2; exit 1; }
    [[ -e $T/ufw-broken || (-e $T/ufw-no-tcp && $* == *"172.16.0.0/12"*"proto tcp"*) ]] && exit 1
    line="ufw $*"
    [[ $line == *" comment "* ]] && line="${line% comment *} comment '${line##* }'"
    # The same rule with another comment is one rule, which takes the new one.
    grep -vE "^${line% comment *}( comment .*)?\$" "$T/rules" >"$T/rules.new"; mv "$T/rules.new" "$T/rules"
    echo "$line" >>"$T/rules" ;;
  delete)
    shift
    [[ -e $T/ufw-broken ]] && exit 1
    grep -vE "^ufw $*( comment .*)?\$" "$T/rules" >"$T/rules.new"; mv "$T/rules.new" "$T/rules" ;;
esac
X
sed -i "s|@T@|$tmp|" "$tmp/sbin/ufw"
printf '#!/bin/bash\n[[ -e %s/engine ]]\n' "$tmp" >"$tmp/sbin/pacman"
printf '#!/bin/bash\necho "$*" >>%s/store\nexit "$(cat %s/store.rc)"\n' "$tmp" "$tmp" >"$tmp/sbin/store"
printf '#!/bin/bash\n' >"$tmp/sbin/logger"
chmod +x "$tmp/sbin/"*
sed -e "s|/usr/lib/grassfield/grassfield-connect-helper \"|$tmp/helper \"|" -e "s|^export PATH=/usr/bin|export PATH=$tmp/sbin:/usr/bin|" -e 's|^((EUID == 0)).*||' \
  -e "s|/usr/lib/grassfield/grassfield-store-helper|$tmp/sbin/store|" -e "s|/usr/bin/ufw|$tmp/sbin/ufw|" "$root/packaging/connect/grassfield-connect-helper" >"$tmp/helper"
chmod +x "$tmp/helper"
helper() { "$tmp/helper" "$@" 2>"$tmp/err"; }
rules() { sort "$tmp/rules" | tr '\n' '|'; }
: >"$tmp/rules"
echo 0 >"$tmp/store.rc"

helper on; check "on installs the engine through the Store's helper" "0 1" "$? $(grep -Ec '^install [0-9a-f]{32} kdeconnect$' "$tmp/store")"
check "twelve rules, all Connect's" "12 12" "$(wc -l <"$tmp/rules") $(grep -c "comment 'grassfield-connect'$" "$tmp/rules")"
check "never from everywhere" 0 "$(grep -cv 'from [0-9a-f]' "$tmp/rules")"
touch "$tmp/engine"; rm "$tmp/store"
before=$(rules)
helper off; check "off takes them all out" "0 " "$? $(rules)"
helper on; check "on again: the same rules, no installation" "0 $before no" "$? $(rules) $([[ -e $tmp/store ]] && echo yes || echo no)"
helper off

echo "ufw allow from 192.168.0.0/16 to any port 1716 proto udp" >"$tmp/rules"
echo "ufw allow 53317/udp" >>"$tmp/rules"
mine=$(rules)
helper on; check "the person's own rule is not taken over" "0 13" "$? $(wc -l <"$tmp/rules")"
helper off; check "and stays when Connect goes" "0 $mine" "$? $(rules)"
echo "ufw allow from 10.0.0.0/8 to any port 1716 proto udp comment 'my phone'" >>"$tmp/rules"
mine=$(rules)
helper on; check "nor is one with a comment of theirs" "0 13 1" "$? $(wc -l <"$tmp/rules") $(grep -c "'my phone'" "$tmp/rules")"
touch "$tmp/ufw-no-tcp"
helper off; helper on; check "a rule refused half way: what was opened is closed again" "1 $mine" "$? $(rules)"
rm "$tmp/ufw-no-tcp"
helper on; before=$(rules); touch "$tmp/ufw-no-tcp"
sed -i "/172.16.0.0.12 .*tcp/d" "$tmp/rules"; before=$(rules)
helper on; check "but not what was open before" "1 $before" "$? $(rules)"
rm "$tmp/ufw-no-tcp"
helper on; check "and what was missing is added" "0 13" "$? $(wc -l <"$tmp/rules")"
helper off; check "off again" "0 $mine" "$? $(rules)"

: >"$tmp/rules"; touch "$tmp/no-ipv6"
helper on; check "a system without IPv6" "0 8" "$? $(wc -l <"$tmp/rules")"
touch "$tmp/ufw-broken"
helper off; check "a rule that stays is a failure" 1 "$?"
: >"$tmp/rules"
helper on; check "a refused rule is a failure" 1 "$?"
rm "$tmp/ufw-broken" "$tmp/engine"
for pair in "3 3" "4 4" "5 5" "1 1" "7 1"; do
  echo "${pair% *}" >"$tmp/store.rc"
  helper on; check "the Store's ${pair% *}: no port is opened" "${pair#* } 0" "$? $(wc -l <"$tmp/rules")"
done
for bad in "" "on off" "install" "--help"; do
  # shellcheck disable=SC2086
  helper $bad; check "usage: [$bad]" 2 "$?"
done
PATH=/nowhere BASH_ENV=/dev/null IFS=x helper off; check "the caller's environment is dropped" 0 "$?"
exit "$fail"
