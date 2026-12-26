#!/usr/bin/env bash
# grassfield-connect-helper, its two polkit actions and grassfield-connect-set in a throwaway Arch container (ADR-0093 D5): the real
# ufw, pacman, polkitd and pkexec, the Store's real helper, and a small package named kdeconnect from a repository made here. Never on
# a real machine. ufw writes its rules there without loading them (a container has no firewall of its own): what the kernel then lets
# through is a check for a real machine (docs/testing/gates.md, Connect).
#
#   tests/integration/connect_helper.sh     exit 0 all PASS (or SKIP without docker), 1 a FAIL
set -uo pipefail
IMAGE=archlinux:base@sha256:52dfbd5afb23a220d5ee92dafcb4c788d96c026ed04179890c23adef4c897fa0

if [[ ${1:-} != --inside ]]; then
  root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel) || exit 2
  . "$root/tests/integration/container.sh" || exit 2
  gf_have_docker || { echo "SKIP: no docker daemon (this test runs only in a throwaway container)"; exit 0; }
  gf_container_init "$root" || exit 2
  gf_standard auto || exit 2
  gf_container_run "$IMAGE" bash /src/tests/integration/connect_helper.sh --inside
  exit $?
fi
[[ -f /.dockerenv && $(id -u) == 0 && -f /src/packaging/connect/grassfield-connect-helper ]] ||
  { echo "refused: runs only as root inside a throwaway container (/src)"; exit 2; }

W=/work
mkdir -p "$W" && chmod 1777 "$W"
fails=0
check() { if [[ $2 == "$3" ]]; then echo "PASS: $1"; else echo "FAIL: $1: wanted [$2], got [$3]"; fails=$((fails + 1)); fi; }
quiet() { "$@" >>"$W/log" 2>&1; }
as() { local u=$1; shift; runuser -u "$u" -- env HOME="/home/$u" "$@"; }
H=/usr/lib/grassfield/grassfield-connect-helper

sed -i 's/^#\?DisableSandbox.*//; /^\[options\]/a DisableSandbox' /etc/pacman.conf
quiet pacman-key --init
quiet pacman-key --populate archlinux
quiet pacman -Syu --noconfirm --needed polkit fakeroot binutils ufw || { echo "FAIL: tools"; tail -5 "$W/log"; exit 1; }
install -Dm755 /src/packaging/connect/grassfield-connect-helper "$H"
install -Dm755 /src/packaging/store/grassfield-store-helper /usr/lib/grassfield/grassfield-store-helper
install -Dm755 /src/packaging/bin/grassfield-connect-set /usr/lib/grassfield/grassfield-connect-set
install -Dm644 /src/packaging/connect/org.grassfield.connect.policy /usr/share/polkit-1/actions/org.grassfield.connect.policy
for u in builder alice bob; do useradd -m "$u"; done

# The engine's stand-in: an app (it owns an application entry) of a repository of our own, listed first.
mkdir -p /home/builder/kdeconnect /srv/gc
cat >/home/builder/kdeconnect/PKGBUILD <<'X'
pkgname=kdeconnect
pkgver=1
pkgrel=1
pkgdesc='Connect helper test package'
arch=(any)
license=(MIT)
options=(!strip !debug)
package() {
  install -Dm755 /dev/null "$pkgdir/usr/bin/kdeconnectd"
  install -Dm644 /dev/null "$pkgdir/usr/share/applications/org.kde.kdeconnect.app.desktop"
}
X
chown -R builder: /home/builder
(cd /home/builder/kdeconnect && as builder makepkg -d >>"$W/log" 2>&1) || { echo "FAIL: makepkg"; tail -5 "$W/log"; exit 1; }
cp /home/builder/kdeconnect/*.pkg.tar.zst /srv/gc/
quiet repo-add /srv/gc/gc.db.tar.gz /srv/gc/*.pkg.tar.zst
sed -i '/^\[core\]/i [gc]\nSigLevel = Optional TrustAll\nServer = file:///srv/gc\n' /etc/pacman.conf
quiet pacman -Sy

mkdir -p /run/dbus && dbus-daemon --system --fork
/usr/lib/polkit-1/polkitd --no-debug >"$W/polkitd.log" 2>&1 &
sleep 2
pk() { pkaction --verbose --action-id "org.grassfield.connect.$1" 2>&1 | tr -s ' '; }
check "turn-on: a password every time, no other session" "no no auth_admin" "$(pk turn-on | sed -n 's/.*implicit [a-z]*: //p' | tr '\n' ' ' | sed 's/ $//')"
check "turn-off: never a password, no other session" "no no yes" "$(pk turn-off | sed -n 's/.*implicit [a-z]*: //p' | tr '\n' ' ' | sed 's/ $//')"
# A container has no logind session, so polkit would answer allow_any (no) to everyone. alice gets turn-off only, bob both: which
# action pkexec asks about is what these rules show.
cat >/etc/polkit-1/rules.d/50-test.rules <<'X'
polkit.addRule(function(action, subject) {
  if (action.id == "org.grassfield.connect.turn-off") return polkit.Result.YES;
  if (action.id == "org.grassfield.connect.turn-on" && subject.user == "bob") return polkit.Result.YES;
});
X
sleep 2
mine() { grep -c 'comment=67726173736669656c642d636f6e6e656374$' /etc/ufw/user.rules; }
# With ENABLED=yes ufw also loads each rule into the kernel, which a container may not do: it is on only while the state is read.
sed -i 's/^ENABLED=.*/ENABLED=no/' /etc/ufw/ufw.conf
state() { sed -i 's/^ENABLED=.*/ENABLED=yes/' /etc/ufw/ufw.conf; connect_set "$1"; sed -i 's/^ENABLED=.*/ENABLED=no/' /etc/ufw/ufw.conf; }

as alice pkexec "$H" on </dev/null >/dev/null 2>&1; check "pkexec on is the turn-on action: refused to alice" "127 0" "$? $(mine)"
as alice pkexec "$H" </dev/null >/dev/null 2>&1; check "pkexec without a word is neither action" 127 "$?"
as alice "$H" on </dev/null >/dev/null 2>&1; check "without pkexec" 2 "$?"

# The whole way, as Settings runs it: the real pkexec, a stand-in for systemctl (no user manager here).
printf '#!/bin/bash\necho "$*" >>/work/systemctl\n[[ $* != *is-enabled* && $* != *is-active* ]]\n' >/usr/local/bin/fake-systemctl
chmod +x /usr/local/bin/fake-systemctl
connect_set() { as "$1" env GRASSFIELD_DEV=1 GRASSFIELD_CONNECT_PKEXEC=/usr/bin/pkexec GRASSFIELD_CONNECT_SYSTEMCTL=/usr/local/bin/fake-systemctl /usr/lib/grassfield/grassfield-connect-set "${@:2}" 2>>"$W/log" </dev/null; }
check "before" "off missing" "$(connect_set bob)"
connect_set alice on; check "refused: exit 6, nothing installed" "6 1" "$? $(pacman -Q kdeconnect >/dev/null 2>&1; echo $?)"
connect_set bob on; check "on" 0 "$?"
check "the engine is installed, as an app" kdeconnect "$(pacman -Qqe kdeconnect 2>/dev/null)"
check "eight rules for private networks" 8 "$(mine)"
check "the state reads them" "off open" "$(state bob)"
check "Connect is started for the account" 1 "$(grep -c 'enable --now --quiet grassfield-connect.service' /work/systemctl)"
quiet ufw allow from 192.0.2.0/24 to any port 22 proto tcp
connect_set alice off; check "off needs no password" "0 0" "$? $(mine)"
check "another rule stays" 1 "$(grep -c '^### tuple .*192.0.2.0/24' /etc/ufw/user.rules)"
check "the engine stays installed" "off closed" "$(state bob)"
as bob pkexec "$H" on </dev/null >/dev/null 2>&1; check "on again only opens the firewall" "0 8 1" "$? $(mine) $(find /run/grassfield-store -name '*.exit' | wc -l)"
exit $((fails > 0))
