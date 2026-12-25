#!/usr/bin/env bash
# "Change User" on the lock (ADR-0082): packaging/greetd/grassfield-switch-user, its units and its polkit rule, and the login screen's
# way back (login-session), against a fixture root and stand-ins of loginctl and systemctl. No greetd, no root, no session (what was seen on
# a real machine is in the ADR).
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/switch.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
pk=$root/packaging/greetd
export GRASSFIELD_DEV=1
unset GRASSFIELD_SESSION XDG_SESSION_ID

# Stand-ins: $tmp/sessions holds "<id> <uid> <class> <type> <seat> <state> <console>" lines; every call that acts is logged. A console with
# a greetd that comes on screen gets a login screen, unless $tmp/dead exists.
mkdir -p "$tmp/bin" "$tmp/fx/run/grassfield-greetd"
cat >"$tmp/bin/loginctl" <<'EOF'
#!/bin/bash
case $1 in
  list-sessions) awk '{ print $1, $2, "x", $5 }' "$T/sessions" ;;
  show-session)
    if [[ $* == *--value* ]]; then awk -v id="$2" '$1 == id { print $6 }' "$T/sessions"; [[ ! -e $T/ends ]] || sed -i "/^$2 /d" "$T/sessions"
    else awk -v id="$2" '$1 == id { print "User=" $2; print "Class=" $3; print "Type=" $4; print "Seat=" $5; print "State=" $6; if (vt) print "VTNr=" $7 }' vt="$([[ $* == *VTNr* ]] && echo 1)" "$T/sessions"; fi ;;
  show-seat) cat "$T/active" ;;
  activate) echo "activate $2" >>"$T/log"; echo "$2" >"$T/active" ;;
esac
EOF
cat >"$tmp/bin/systemctl" <<'EOF'
#!/bin/bash
case $1 in
  is-active) grep -qx "${*: -1}" "$T/units" ;;
  start) echo "start $2" >>"$T/log"; echo "$2" >>"$T/units" ;;
  stop) echo "stop $2" >>"$T/log"; sed -i "/^$2\$/d" "$T/units" ;;
esac
EOF
cat >"$tmp/bin/chvt" <<'EOF'
#!/bin/bash
echo "console $1" >>"$T/log"
[ -e "$T/dead" ] || { grep -qx "grassfield-greetd@$1.service" "$T/units" && echo "g$1 963 greeter wayland seat0 active $1" >>"$T/sessions"; }
exit 0
EOF
printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/sleep"
chmod +x "$tmp/bin/"*
export T=$tmp PATH=$tmp/bin:$PATH GRASSFIELD_SWITCH_ROOT=$tmp/fx GRASSFIELD_SWITCH_WAIT=2
reset() {
  printf 'c3 1000 user wayland seat0 active 1\nc4 1000 manager unspecified - active 0\n' >"$tmp/sessions"
  : >"$tmp/units"; : >"$tmp/log"; echo c3 >"$tmp/active"; rm -f "$tmp/dead" "$tmp/fx/run/grassfield-greetd/"*.toml
  sh "$pk/grassfield-greetd-start" derive "$root/tests/fixtures/greetd/omarchy-autologin.toml" >"$tmp/fx/run/grassfield-greetd/config.toml"
}
second=$tmp/fx/run/grassfield-greetd/console-7.toml
log() { tr '\n' ';' <"$tmp/log"; }

reset
rc=0; sh "$pk/grassfield-switch-user" || rc=$?
desc="a second greetd starts on console 7, which comes on screen, and its login screen is waited for"
check test "$rc $(log)" = "0 start grassfield-greetd@7.service;console 7;"
desc="its configuration is greetd's own, on that console, which it never switches to by itself, and without the autologin"
check bash -c 'grep -qx "vt = 7" "$1" && grep -qx "switch = false" "$1" && ! grep -q "initial_session\|login-session" "$1" &&
  grep -q "^command = \"/usr/lib/grassfield/greetd/greeter" "$1" && grep -qx "user = \"greeter\"" "$1" && [[ $(grep -c "^vt = " "$1") == 1 ]]' _ "$second"
: >"$tmp/log"
sh "$pk/grassfield-switch-user"
desc="a login screen that already waits is shown again: no second one is started"
check test "$(log)" = "activate g7;"
sed -i '/^g7 /d' "$tmp/sessions"; : >"$tmp/log"
sh "$pk/grassfield-switch-user"
desc="a greetd that waits for its console (its person went back to their own session) is used again, not a new one"
check test "$(log)" = "console 7;"
sed -i 's/^g7 .*/c9 1001 user wayland seat0 online 7/' "$tmp/sessions"; : >"$tmp/log"
sh "$pk/grassfield-switch-user"
desc="with a session on console 7, the login screen takes console 8"
check test "$(log)" = "start grassfield-greetd@8.service;console 8;"

reset; touch "$tmp/dead"
rc=0; sh "$pk/grassfield-switch-user" 2>/dev/null || rc=$?
desc="fail safe: a login screen that does not come up is stopped and the locked session is shown again"
check test "$rc $(log)" = "1 start grassfield-greetd@7.service;console 7;stop grassfield-greetd@7.service;activate c3;"

reset; for n in 7 8 9; do echo "u$n 100$n user wayland seat0 online $n" >>"$tmp/sessions"; done
rc=0; sh "$pk/grassfield-switch-user" 2>/dev/null || rc=$?
desc="every console in use: nothing starts, the request fails"
check bash -c '[[ $1 != 0 && ! -s $2 ]]' _ "$rc" "$tmp/log"

reset; rm "$tmp/fx/run/grassfield-greetd/config.toml"
rc=0; sh "$pk/grassfield-switch-user" 2>/dev/null || rc=$?
desc="Omarchy's own login screen in use: nothing starts, the request fails"
check bash -c '[[ $1 != 0 && ! -s $2 ]]' _ "$rc" "$tmp/log"

reset; ln -sf /etc/passwd "$tmp/fx/run/grassfield-greetd/config.toml"
rc=0; sh "$pk/grassfield-switch-user" 2>/dev/null || rc=$?
desc="a configuration that is a link is refused"
check bash -c '[[ $1 != 0 && ! -s $2 ]]' _ "$rc" "$tmp/log"

reset; sh "$pk/grassfield-switch-user" back
desc="back: nothing changes while a session is on screen"
check test ! -s "$tmp/log"
: >"$tmp/active"; sed -i '1i t2 1000 user tty seat0 online 2' "$tmp/sessions"; sh "$pk/grassfield-switch-user" back
desc="back: with nothing on screen, a person's session is shown again (never a text login)"
check test "$(cat "$tmp/log")" = "activate c3"
desc="any other argument is refused"
rc=0; sh "$pk/grassfield-switch-user" elodie 2>/dev/null || rc=$?
check test "$rc" = 2

# ---- login-session: a person who comes back finds the session they left, still locked -------------------------------------------
mkdir -p "$tmp/lib"; printf '#!/bin/sh\necho started\n' >"$tmp/lib/grassfield-login"; chmod +x "$tmp/lib/grassfield-login"
sed "s|/usr/lib/grassfield/grassfield-login|$tmp/lib/grassfield-login|g; s|command -v systemd-cat|false|" "$pk/login-session" >"$tmp/login-session"
me=$(id -u)
printf 'c3 %s user wayland seat0 online 1\nc9 %s user tty seat0 active 7\n' "$me" "$me" >"$tmp/sessions"; : >"$tmp/log"
out=$(XDG_SESSION_ID=c9 XDG_VTNR=7 sh "$tmp/login-session" 2>/dev/null)
desc="login-session: the person's own session is put on screen, no second one starts, and console 7's greetd is given back"
check bash -c '[[ -z $1 && $(cat "$2") == "activate c3" ]]' _ "$out" "$tmp/log"
sed -i 's/ active 7$/ active 1/' "$tmp/sessions"; touch "$tmp/ends"; : >"$tmp/log"
out=$(XDG_SESSION_ID=c9 XDG_VTNR=1 timeout 20 sh "$tmp/login-session" 2>/dev/null)
desc="login-session: on greetd.service's console it waits until that session ends, so no login screen comes over it"
check bash -c '[[ -z $1 && $(cat "$2") == "activate c3" ]] && ! grep -q "^c3 " "$3"' _ "$out" "$tmp/log" "$tmp/sessions"
rm "$tmp/ends"
for other in "c3 12345 user wayland seat0 online 1" "c3 $me user wayland seat0 closing 1" "c3 $me manager unspecified - active 0" "c3 $me user tty seat0 online 3" "c3 $me user wayland seat1 online 0"; do
  printf '%s\nc9 %s user tty seat0 active 1\n' "$other" "$me" >"$tmp/sessions"; : >"$tmp/log"
  desc="login-session: a new session starts beside \"$other\""
  check bash -c '[[ $1 == started && ! -s $2 ]]' _ "$(XDG_SESSION_ID=c9 XDG_VTNR=1 sh "$tmp/login-session")" "$tmp/log"
done

# ---- the units and the rule ------------------------------------------------------------------------------------------------------
desc="the unit the lock starts runs the script and nothing else, with no argument"
check bash -c '[[ $(grep -c "^Exec" "$1") == 1 ]] && grep -qx "ExecStart=/usr/lib/grassfield/greetd/grassfield-switch-user" "$1" && grep -qx "Type=oneshot" "$1"' _ "$pk/grassfield-switch-user.service"
desc="the greetd of a console runs the configuration the script wrote, is not restarted for ever, and shows the locked session when it ends"
check bash -c 'grep -qx "ExecStart=greetd --config /run/grassfield-greetd/console-%i.toml" "$1" && grep -qx "Restart=no" "$1" && grep -qx "ExecStopPost=-/usr/lib/grassfield/greetd/grassfield-switch-user back" "$1"' _ "$pk/grassfield-greetd@.service"
shopt -u patsub_replacement 2>/dev/null || true # an "&" of the rule is an "&"
if command -v node >/dev/null; then js=(node -e); elif command -v qjs >/dev/null; then js=(qjs -e); else js=(); fi
rule='
let rule; const polkit = {Result: {YES: "yes", NOT_HANDLED: undefined, NO: "no"}, addRule: f => { rule = f; }};
RULES
const ask = (unit, verb, local, active, id) => rule({id: id || "org.freedesktop.systemd1.manage-units", lookup: k => ({unit, verb})[k]}, {local, active});
const u = "grassfield-switch-user.service";
const ok = ask(u, "start", true, true) === "yes" && [ask(u, "stop", true, true), ask(u, "restart", true, true), ask(u, "start", false, true), ask(u, "start", true, false),
  ask("grassfield-greetd@7.service", "start", true, true), ask("x-" + u, "start", true, true), ask(u, "start", true, true, "org.freedesktop.systemd1.manage-unit-files")].every(r => r === undefined);
console.log(ok ? "ok" : "wrong");'
desc="the rule: an active person at this computer may start that one unit, and nothing else"
if ((${#js[@]})); then
  check test "$("${js[@]}" "${rule/RULES/$(cat "$pk/49-grassfield-switch-user.rules")}")" = ok
else
  check bash -c 'grep -q "action.lookup(\"unit\") === \"grassfield-switch-user.service\"" "$1" && grep -q "action.lookup(\"verb\") === \"start\" && subject.local && subject.active" "$1" && [[ $(grep -c "Result.YES" "$1") == 1 ]]' _ "$pk/49-grassfield-switch-user.rules"
fi
desc="the lock asks for that unit without ever asking for a password"
check grep -qF '"systemctl", "--no-ask-password", "start", "grassfield-switch-user.service"' "$root/shell/security/lock/LockSwitchUser.qml"
exit $fail
