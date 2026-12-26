#!/usr/bin/env bash
# Unlocking an encrypted volume from Files' sidebar (R-6.13.11; apps/files/src/volumeactions.cpp, unlockCommand): the installed
# udiskie-mount, run as Files runs it, against a stand-in for udisks2 (tests/fixtures/fake-udisks.py) and one for grassfield-askpass, on a
# private bus of the test's own: never the owner's disks, bus or passwords.
#  1 the password command is the one the session's udiskie has (grassfield-automount.service), and Files gives it no other
#  2 a request closed, a passphrase refused: udiskie's words are the ones unlockOutcome reads, and nothing is mounted
#  3 the right passphrase: unlocked, the volume inside mounted, and the passphrase in no output and no command line
# Needs dbus-daemon, python3 with PyGObject and udiskie; SKIPs without them.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
source_file=$root/apps/files/src/volumeactions.cpp
prompt="/usr/lib/grassfield/grassfield-askpass udiskie {device_presentation}"
desc="Files asks for a password with the session's own command"
check bash -c 'grep -qF -- "--password-prompt \"$1\"" "$2" && grep -qF "QStringLiteral(\"$1\")" "$3" && [ "$(grep -c "askpass udiskie" "$3")" = 1 ]' _ "$prompt" "$root/packaging/systemd/grassfield-automount.service" "$source_file"

for tool in dbus-daemon python3 udiskie-mount; do command -v "$tool" >/dev/null || { echo "SKIP: unlock a volume: no $tool"; exit $fail; }; done
python3 -I -c 'from gi.repository import Gio' 2>/dev/null || { echo "SKIP: unlock a volume: no PyGObject"; exit $fail; }
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/unlock-volume.XXXXXX")
. "$root/tests/integration/portal-bus.sh"
udisks_pid=""
trap '[[ -n $udisks_pid ]] && kill "$udisks_pid" 2>/dev/null; stop_bus; wait 2>/dev/null; rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
bus_conf() { printf '%s\n' '<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">' \
  '<busconfig>' '  <type>session</type>' "  <listen>$2</listen>" "  <auth>$3</auth>" "  $([[ $3 == ANONYMOUS ]] && echo '<allow_anonymous/>')" \
  '  <policy context="default">' '    <allow send_destination="*" eavesdrop="true"/>' '    <allow eavesdrop="true"/>' '    <allow own="*"/>' '  </policy>' '</busconfig>'; }
start_bus "$tmp" || { echo "SKIP: unlock a volume: no private bus here"; exit $fail; }
env -i PATH="$PATH" DBUS_SYSTEM_BUS_ADDRESS="$bus" python3 "$root/tests/fixtures/fake-udisks.py" "right words" >"$tmp/udisks.log" 2>&1 &
udisks_pid=$!
wait_until 5 owned org.freedesktop.UDisks2 || { echo "FAIL: the stand-in for udisks2 did not start"; tail -3 "$tmp/udisks.log"; exit 1; }
# grassfield-askpass's stand-in: its exit statuses and its silence (bridges/prompter/src/askpass.cpp).
cat >"$tmp/askpass" <<'EOF'
#!/bin/sh
printf '%s|%s\n' "$1" "$2" >"$ASKED"
case $ANSWER in cancel) exit 1 ;; none) echo "grassfield-askpass: no prompt: x" >&2; exit 3 ;; esac
printf '%s\n' "$ANSWER"
EOF
chmod +x "$tmp/askpass"
unlock() { # unlock ANSWER: runs it as Files does, with the stand-in in grassfield-askpass's place
  env -i PATH="$PATH" HOME="$tmp" XDG_CONFIG_HOME="$tmp" LANG=C.UTF-8 DBUS_SYSTEM_BUS_ADDRESS="$bus" ANSWER="$1" ASKED="$tmp/asked" timeout 20 \
    udiskie-mount --quiet --recursive --password-prompt "${prompt/\/usr\/lib\/grassfield\/grassfield-askpass/$tmp/askpass}" /dev/sdb1 </dev/null >"$tmp/out" 2>"$tmp/err"
}
unlock cancel; code=$?
desc="the request closed: udiskie fails without having asked udisks2, in words that are not a refusal"
check bash -c '[ "$1" = 1 ] && { [ ! -s "$2" ] || grep -q "does not allow None" "$2"; } && ! grep -q "UDisks2.Error" "$2" && ! grep -q Unlock "$3"' _ "$code" "$tmp/err" "$tmp/udisks.log"
desc="the password command gets the device as one argument"
check grep -qx "udiskie|/dev/sdb1" "$tmp/asked"
unlock none; code=$?
desc="no prompt possible: the helper's line reaches Files"
check bash -c '[ "$1" = 1 ] && grep -q "^grassfield-askpass:" "$2"' _ "$code" "$tmp/err"
unlock "wrong words"; code=$?
desc="a passphrase refused: udisks2's error is in udiskie's line, and nothing is mounted"
check bash -c '[ "$1" = 1 ] && grep -q "org.freedesktop.UDisks2.Error.Failed" "$2" && ! grep -q Mount "$3"' _ "$code" "$tmp/err" "$tmp/udisks.log"
unlock "right words"; code=$?
desc="the right passphrase: the volume is unlocked and the one inside mounted"
check bash -c '[ "$1" = 0 ] && [ ! -s "$2" ] && [ "$(tail -2 "$3" | tr "\n" " ")" = "Unlock sdb1 Mount dm_2d1 " ]' _ "$code" "$tmp/err" "$tmp/udisks.log"
desc="no passphrase in an output"
check bash -c '! grep -rqE "(right|wrong) words" "$1/out" "$1/err" "$1/udisks.log" "$1/asked"' _ "$tmp"
exit $fail
