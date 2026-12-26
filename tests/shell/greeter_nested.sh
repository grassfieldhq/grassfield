#!/usr/bin/env bash
# Nested scenario (L1) for the greetd greeter's UI (ADR-0071; packaging/greetd/ui). Bare command, nested session only.
# The greeter runs as a client of the nested compositor, with GREETD_SOCK pointing to tests/shell/fake_greetd.py (greetd's IPC,
# scripted, its log never holding the password), a stub hyprctl first in its PATH (the layout switch is logged, not run), keys
# typed through scripts/dev/keys.sh (wtype, nested socket only). Checks:
#   1 the right password: create_session for the account, the password answered once and matched, start_session with exactly
#     ["/usr/lib/grassfield/greetd/login-session"] and no environment, then the greeter quits;
#   2 the wrong password: the greeter stays, the field is empty (the retry is the password alone and matches), the retry's
#     session starts;
#   3 an info message of PAM (held on screen), then Escape: cancel_session, and no password was ever answered;
#   4 a second secret prompt after the right password (an expired password's new one): cancel_session, no second answer, no
#     start_session; a visible prompt: cancel_session and no answer at all; a greetd error: the greeter stays, retry works;
#   5 without GREETD_SOCK: the greeter stays up, takes keys and answers nothing;
#   6 two layouts: the button is reached with Tab and works with Return: `hyprctl switchxkblayout all 1`, then `all 0`;
#   7 the password text is in no log (the fake's, the greeter's, the stubs');
#   8 Restart and Shut Down, asked twice: reached with Tab; one Return arms and runs nothing, a second confirms (a stub
#     systemctl first in PATH logs `reboot`, then `poweroff`; the real one is never run); Escape, Tab away and the end of
#     lock.powerConfirmMs disarm (the next press arms again and runs nothing); the greeter stays and asks nothing of greetd;
#   9 no account exported (GRASSFIELD_GREETER_USER empty): Return asks nothing of greetd (no create_session), the greeter stays;
#  10 a click on the screen gives the keyboard back to the field, and a click on Restart arms it without taking the keyboard
#     (scripts/dev/pointer.sh): the password typed next reaches greetd, and typing disarms Restart;
#  11 somebody's session is open (a stub busctl gives logind's answer, a stub gdbus its signals): Restart and Shut Down are not there,
#     the keyboard stays in the field; when the session ends (logind's SessionRemoved) they are.
# With --shots DIR the scenes are captured (scripts/dev/shot.sh, copied to DIR as greeter-<scene>-<lang>-<scale>.png), in English
# and in French (LANG=fr_FR.UTF-8 and the dev catalog in .dev/translations). The nested output's scale is read, not set: start
# the session with `scripts/dev/nested-up.sh --ref-scale 1.25` for the second scale. The test starts its own greeter clients and
# kills them at the end; hyprctl is read-only (nestctl layers, monitors).
# Expected: PASS lines and "greeter_nested: 0 failure(s)". Exit 0 PASS, 1 FAIL, 2 environment error; SKIP (0) without a session.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
dev=$root/.dev
# shellcheck source=../../scripts/dev/pidfile.sh
. "$root/scripts/dev/pidfile.sh"
dev_nested_target "$dev" 2>/dev/null || { echo "SKIP greeter_nested: no nested session of this tree (scripts/dev/nested-up.sh, as a bare command)"; exit 0; }
sock=$DEV_NESTED_SOCK sig=$DEV_NESTED_SIG
main=$(cat "$dev/main.instance" 2>/dev/null || true)
[[ $sig != "$main" && $sock != "${WAYLAND_DISPLAY:-}" ]] || { echo "greeter_nested: refusing the main session"; exit 2; }
for c in jq wtype qs python3; do command -v "$c" >/dev/null || { echo "greeter_nested: $c is needed"; exit 2; }; done

shots=""
if [[ ${1:-} == --shots ]]; then shots=${2:?--shots needs a directory}; mkdir -p "$shots"; fi

PW='correct-horse-7'    # a test value; the fake accepts it, nothing real
WRONG='wrong-pass-42'
LOGIN=ada
fails=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }
# Short path: unix socket paths are limited to 107 bytes.
work=$(mktemp -d /tmp/gf-greeter.XXXXXX)
mkdir -p "$work/bin"
cat >"$work/bin/hyprctl" <<EOF
#!/usr/bin/env bash
# Stub: the greeter's layout switch is logged, never run.
printf '%s\n' "\$*" >>"$work/hyprctl.log"
EOF
chmod +x "$work/bin/hyprctl"
cat >"$work/bin/systemctl" <<EOF
#!/usr/bin/env bash
# Stub: the greeter's Restart and Shut Down are logged, never run.
printf '%s\n' "\$*" >>"$work/systemctl.log"
EOF
chmod +x "$work/bin/systemctl"
# Stubs of logind's answer to CanPowerOff ($work/power) and of its signals ($work/signals): the real one is never asked.
echo 's "yes"' >"$work/power"; : >"$work/signals"
printf '#!/bin/sh\ncat "%s/power"\n' "$work" >"$work/bin/busctl"
printf '#!/bin/sh\nexec tail -n +1 -f "%s/signals"\n' "$work" >"$work/bin/gdbus"
chmod +x "$work/bin/busctl" "$work/bin/gdbus"

fake_pid="" greeter_pid=""
stop_fake() { [[ -n $fake_pid ]] && kill "$fake_pid" 2>/dev/null; wait "$fake_pid" 2>/dev/null; fake_pid=""; }
stop_greeter() { [[ -n $greeter_pid ]] && { kill -- "-$greeter_pid" 2>/dev/null; wait "$greeter_pid" 2>/dev/null; }; greeter_pid=""; }
cleanup() { stop_greeter; stop_fake; rm -rf "$work"; }
trap cleanup EXIT

wait_for() { local secs=$1 n; shift; for ((n = 0; n < secs * 5; n++)); do "$@" && return 0; sleep 0.2; done; return 1; }
keys() { "$root/scripts/dev/keys.sh" "$@" >/dev/null 2>&1; sleep "${KEY_GAP:-0.4}"; }
type_text() { "$root/scripts/dev/keys.sh" -d 40 "$1" >/dev/null 2>&1; sleep 0.4; }

# fake_start OPTION...: a fresh fake greetd and an empty log.
fake_start() {
  stop_fake
  cat "$work/g.log" "$work/fake.out" >>"$work/all.log" 2>/dev/null
  rm -f "$work/g.sock" "$work/g.log"
  python3 -I "$root/tests/shell/fake_greetd.py" --socket "$work/g.sock" --log "$work/g.log" --password "$PW" --max-seconds 240 "$@" \
    >"$work/fake.out" 2>&1 &
  fake_pid=$!
  wait_for 5 test -S "$work/g.sock" || { echo "greeter_nested: the fake greetd did not start"; cat "$work/fake.out"; exit 2; }
}
flog() { jq -c "select($1)" "$work/g.log" 2>/dev/null; }
flog_has() { [[ -n $(flog "$1" | head -n1) ]]; }
flog_count() { flog "$1" | wc -l; }

greeter_layer() { "$root/scripts/nestctl" layers -j 2>/dev/null | jq -e '[.. | .namespace? // empty] | index("grassfield-greeter") != null' >/dev/null 2>&1; }
greeter_gone() { ! kill -0 "$greeter_pid" 2>/dev/null; }
greeter_alive() { kill -0 "$greeter_pid" 2>/dev/null; }

# greeter_start LANGTAG [VAR=value...]: the greeter as a client of the nested compositor; GREETD_SOCK is the fake's unless
# NOSOCK=1 is among the arguments. LANGTAG is en or fr.
greeter_start() {
  local lang=$1 sockenv="GREETD_SOCK=$work/g.sock" l=en_US.UTF-8; shift
  [[ $lang == fr ]] && l=fr_FR.UTF-8
  local extra=() a
  for a in "$@"; do
    if [[ $a == NOSOCK=1 ]]; then sockenv="GRASSFIELD_NO_GREETD=1"; else extra+=("$a"); fi
  done
  stop_greeter
  cat "$work/greeter.log" >>"$work/all.log" 2>/dev/null
  WAYLAND_DISPLAY=$sock setsid "$root/scripts/dev/isolated.sh" --name greeter -- env -u GREETD_SOCK -u GRASSFIELD_LANG \
    QT_QPA_PLATFORM=wayland LANG="$l" LC_ALL="$l" GRASSFIELD_TRANSLATIONS_DIR="$dev/translations" "$sockenv" \
    GRASSFIELD_GREETER_OUTPUT=GF-REF GRASSFIELD_GREETER_USER="$LOGIN" GRASSFIELD_GREETER_NAME="Ada Lovelace" GRASSFIELD_GREETER_XKBLAYOUT="" GRASSFIELD_GREETER_XKBVARIANT="" \
    PATH="$work/bin:$PATH" "${extra[@]}" qs -p "$root/packaging/greetd/ui" --no-color >"$work/greeter.log" 2>&1 </dev/null &
  greeter_pid=$!
  wait_for 15 greeter_layer || { echo "greeter_nested: the greeter's layer did not appear"; tail -n 20 "$work/greeter.log"; exit 2; }
  sleep 1.2   # the fade-in and the keyboard focus
}

scale() { "$root/scripts/nestctl" monitors -j 2>/dev/null | jq -r ".[] | select(.name == \"GF-REF\") | .scale" 2>/dev/null; }
# shot SCENE LANG: a capture, when asked.
shot() {
  [[ -n $shots ]] || return 0
  local name="greeter-$1-$2-x$(scale)"
  sleep 0.6
  "$root/scripts/dev/shot.sh" "$name" >/dev/null 2>&1 && cp "$dev/shots/$name.png" "$shots/$name.png" && echo "shot: $shots/$name.png"
}

[[ -d $dev/translations ]] || "$root/scripts/dev/i18n-build.sh" >/dev/null 2>&1

# ---- 1 the right password ----
fake_start
greeter_start en
shot idle en
type_text "$PW"
shot typed en
keys -k Return
wait_for 10 flog_has '.type=="start_session"' && pass "1 greetd got start_session" || fail "1 no start_session within 10 s"
[[ $(flog '.type=="create_session"' | jq -r .username | head -n1) == "$LOGIN" ]] && pass "1 create_session names the account ($LOGIN)" || fail "1 create_session did not name $LOGIN"
[[ $(flog '.type=="post_auth_message_response"' | wc -l) == 1 && $(flog '.type=="post_auth_message_response"' | jq -r .password_matched) == true ]] \
  && pass "1 the password was answered once and matched" || fail "1 the password answers: $(flog '.type=="post_auth_message_response"')"
[[ $(flog '.type=="start_session"' | jq -c '[.cmd, .env]' | head -n1) == '[["/usr/lib/grassfield/greetd/login-session"],[]]' ]] \
  && pass "1 start_session is exactly the fixed command, no environment" || fail "1 start_session was $(flog '.type=="start_session"')"
wait_for 8 greeter_gone && pass "1 the greeter quit after the session started" || fail "1 the greeter still runs after start_session"

# ---- 2 the wrong password, then the right one ----
fake_start
greeter_start en
type_text "$WRONG"
keys -k Return
wait_for 10 flog_has '.type=="post_auth_message_response" and .password_matched==false' && pass "2 the wrong password was answered and refused" || fail "2 no refused answer"
sleep 1
greeter_alive && pass "2 the greeter stays after the refusal" || fail "2 the greeter exited after a wrong password"
shot wrong en
type_text "$PW"
keys -k Return
wait_for 10 flog_has '.type=="start_session"' && pass "2 the retry (field empty, the password alone) started the session" || fail "2 the retry did not start a session: $(flog '.type=="post_auth_message_response"')"
[[ $(flog '.type=="create_session"' | wc -l) == 2 ]] && pass "2 the retry opened a second session" || fail "2 create_session count is $(flog '.type=="create_session"' | wc -l)"

# ---- 3 an info message, then Escape ----
fake_start --pre "info:Place your finger on the reader" --hold-info --info-wait 20
greeter_start en
type_text "$PW"
keys -k Return
wait_for 6 flog_has '.type=="auth_message" and .auth_message_type=="info"' || fail "3 the info message was not sent"
sleep 1
shot info en
keys -k Escape
wait_for 6 flog_has '.type=="cancel_session"' && pass "3 Escape sent cancel_session" || fail "3 no cancel_session after Escape"
[[ $(flog '.type=="post_auth_message_response" and .password_matched!=null' | wc -l) == 0 ]] && pass "3 no password was answered" || fail "3 a password was answered: $(flog '.type=="post_auth_message_response"')"
sleep 0.6
shot cancelled en
greeter_alive && pass "3 the greeter stays after Escape" || fail "3 the greeter exited on Escape"

# ---- 4 a second secret prompt, a visible prompt, a greetd error ----
fake_start --second-secret
greeter_start en
type_text "$PW"
keys -k Return
wait_for 10 flog_has '.type=="cancel_session"' && pass "4 a second secret prompt: cancel_session" || fail "4 no cancel_session after a second secret prompt"
[[ $(flog '.type=="post_auth_message_response"' | wc -l) == 1 && $(flog_count '.type=="start_session"') == 0 ]] \
  && pass "4 the password was answered once, no session started" || fail "4 answers: $(flog '.type=="post_auth_message_response"'); sessions: $(flog_count '.type=="start_session"')"
shot second en
fake_start --visible-prompt "Username: "
greeter_start en
type_text "$PW"
keys -k Return
wait_for 10 flog_has '.type=="cancel_session"' && pass "4 a visible prompt: cancel_session" || fail "4 no cancel_session after a visible prompt"
[[ $(flog_count '.type=="post_auth_message_response"') == 0 ]] && pass "4 nothing was answered to the visible prompt" || fail "4 the visible prompt got an answer"
shot visible en
fake_start --create-error "greetd test failure"
greeter_start en
type_text "$PW"
keys -k Return
sleep 1.5
greeter_alive && [[ $(flog_count '.type=="post_auth_message_response"') == 0 ]] && pass "4 a greetd error: the greeter stays, nothing answered" || fail "4 after a greetd error"
shot error en

# ---- 5 without GREETD_SOCK ----
stop_fake
greeter_start en NOSOCK=1
shot nosocket en
type_text "$PW"
keys -k Return
sleep 1
greeter_alive && pass "5 without GREETD_SOCK the greeter stays up and takes keys" || fail "5 the greeter exited without GREETD_SOCK"
grep -qi "typeerror\|referenceerror\|is not a function" "$work/greeter.log" && fail "5 a QML error in the greeter's log: $(grep -i 'typeerror\|referenceerror' "$work/greeter.log" | head -n2)" || pass "5 no QML error in the greeter's log"

# ---- 6 the layout button ----
fake_start
greeter_start en GRASSFIELD_GREETER_XKBLAYOUT=us,fr GRASSFIELD_GREETER_XKBVARIANT=,oss
shot layouts en
keys -k Tab
shot layout-focus en
keys -k Return
wait_for 4 test -s "$work/hyprctl.log" && pass "6 the button ran hyprctl" || fail "6 no hyprctl call after Tab, Return"
[[ $(head -n1 "$work/hyprctl.log" 2>/dev/null) == "switchxkblayout all 1" ]] && pass "6 first press: switchxkblayout all 1" || fail "6 first call was '$(head -n1 "$work/hyprctl.log" 2>/dev/null)'"
shot layout-switched en
keys -k Return
sleep 0.6
[[ $(sed -n 2p "$work/hyprctl.log" 2>/dev/null) == "switchxkblayout all 0" ]] && pass "6 second press: switchxkblayout all 0" || fail "6 second call was '$(sed -n 2p "$work/hyprctl.log" 2>/dev/null)'"

# ---- 8 Restart and Shut Down: asked twice ----
calls() { [[ -s $work/systemctl.log ]] && wc -l <"$work/systemctl.log" || echo 0; }
fake_start
greeter_start en
keys -k Tab
shot power-focus en
keys -k Return
sleep 0.6
[[ $(calls) == 0 ]] && pass "8 one press on Restart runs nothing (it arms)" || fail "8 one press ran 'systemctl $(head -n1 "$work/systemctl.log")'"
keys -k Return
wait_for 4 test -s "$work/systemctl.log" && pass "8 a second press confirms" || fail "8 no systemctl call after the second press"
[[ $(head -n1 "$work/systemctl.log" 2>/dev/null) == "reboot" ]] && pass "8 Restart: systemctl reboot" || fail "8 Restart ran 'systemctl $(head -n1 "$work/systemctl.log" 2>/dev/null)'"
# Armed again (a capture of the question), then Escape: the next press arms anew and runs nothing.
keys -k Return
shot power-armed en
keys -k Escape
keys -k Return
sleep 0.6
[[ $(calls) == 1 ]] && pass "8 Escape disarms: the next press arms again and runs nothing" || fail "8 after Escape: $(tr '\n' ' ' <"$work/systemctl.log")"
keys -k Escape
# The keyboard leaving disarms: arm, Tab away and around (Shut Down, the field, Restart), press: it arms, runs nothing.
keys -k Return
keys -k Tab
keys -k Tab
keys -k Tab
keys -k Return
sleep 0.6
[[ $(calls) == 1 ]] && pass "8 Tab away disarms" || fail "8 after Tab away: $(tr '\n' ' ' <"$work/systemctl.log")"
keys -k Escape
# The window: armed, then more than lock.powerConfirmMs later a press arms again and runs nothing.
keys -k Return
sleep 5
keys -k Return
sleep 0.6
[[ $(calls) == 1 ]] && pass "8 the window ends: a late press arms again and runs nothing" || fail "8 after the window: $(tr '\n' ' ' <"$work/systemctl.log")"
keys -k Escape
keys -k Tab
keys -k Return
keys -k Return
sleep 0.6
[[ $(sed -n 2p "$work/systemctl.log" 2>/dev/null) == "poweroff" ]] && pass "8 Shut Down, pressed twice: systemctl poweroff" || fail "8 Shut Down ran 'systemctl $(sed -n 2p "$work/systemctl.log" 2>/dev/null)'"
[[ $(calls) == 2 ]] && pass "8 one call each" || fail "8 systemctl calls: $(tr '\n' ' ' <"$work/systemctl.log" 2>/dev/null)"
greeter_alive && pass "8 the greeter stays (the stub ran nothing)" || fail "8 the greeter exited"
[[ $(flog_count '.type=="create_session"') == 0 ]] && pass "8 the power buttons asked nothing of greetd" || fail "8 a session was created"

# ---- 10 a click keeps the keyboard in the field ----
# The output's logical size: the foot's middle button (Restart, between the layout and Shut Down) lies at its centre, its
# row lock.controlButtonHeight / 2 above spacingLg from the bottom (24 and 16 at density 1).
geom=$("$root/scripts/nestctl" monitors -j 2>/dev/null | jq -r '.[] | select(.name == "GF-REF") | "\(.width / .scale | floor) \(.height / .scale | floor)"')
read -r lw lh <<<"$geom"
fake_start
greeter_start en GRASSFIELD_GREETER_XKBLAYOUT=us,fr GRASSFIELD_GREETER_XKBVARIANT=,oss
: >"$work/systemctl.log"
keys -k Tab
"$root/scripts/dev/pointer.sh" output GF-REF abs "$((lw / 2))" "$((lh / 3))" sleep 200 click >/dev/null 2>&1
sleep 0.6
type_text "$PW"
keys -k Return
wait_for 10 flog_has '.type=="start_session"' && pass "10 a click on the screen gives the keyboard back to the field (the password went in)" \
  || fail "10 after a click, the typed password did not reach greetd"
fake_start
greeter_start en GRASSFIELD_GREETER_XKBLAYOUT=us,fr GRASSFIELD_GREETER_XKBVARIANT=,oss
"$root/scripts/dev/pointer.sh" output GF-REF abs "$((lw / 2))" "$((lh - 16 - 12))" sleep 200 click >/dev/null 2>&1
sleep 0.6
shot power-armed-click en
[[ ! -s $work/systemctl.log ]] && pass "10 one click on Restart runs nothing" || fail "10 one click ran 'systemctl $(head -n1 "$work/systemctl.log")'"
type_text "$PW"
keys -k Return
wait_for 10 flog_has '.type=="start_session"' && pass "10 after a click on a button the keyboard is still the field's" \
  || fail "10 after a click on a button, the typed password did not reach greetd"
[[ ! -s $work/systemctl.log ]] && pass "10 typing disarmed Restart: nothing ran" || fail "10 systemctl ran: $(cat "$work/systemctl.log")"

# ---- 11 somebody's session is open: no Restart, no Shut Down ----
: >"$work/systemctl.log"; echo 's "no"' >"$work/power"
fake_start
greeter_start en
shot power-refused en
keys -k Tab
keys -k Return
keys -k Return
sleep 0.6
[[ $(calls) == 0 ]] && pass "11 with a session open, nothing at the foot restarts the computer" || fail "11 systemctl ran: $(cat "$work/systemctl.log")"
type_text "$PW"
keys -k Return
wait_for 10 flog_has '.type=="start_session"' && pass "11 the keyboard stays in the field" || fail "11 the typed password did not reach greetd"
fake_start
greeter_start en
echo 's "yes"' >"$work/power"
echo "/org/freedesktop/login1: org.freedesktop.login1.Manager.SessionRemoved ('c7', objectpath '/org/freedesktop/login1/session/c7')" >>"$work/signals"
sleep 2
keys -k Tab
keys -k Return
keys -k Return
wait_for 4 test -s "$work/systemctl.log" && pass "11 the session ended: Restart is there again" || fail "11 no Restart after the session ended"

# ---- 9 no account exported ----
fake_start
greeter_start en GRASSFIELD_GREETER_USER=
type_text "$PW"
keys -k Return
sleep 1
[[ $(flog_count '.type=="create_session"') == 0 ]] && pass "9 without an account nothing is asked of greetd" || fail "9 create_session without an account"
greeter_alive && pass "9 the greeter stays" || fail "9 the greeter exited"
shot noaccount en

# ---- French captures ----
if [[ -n $shots ]]; then
  fake_start
  greeter_start fr GRASSFIELD_GREETER_XKBLAYOUT=us,fr GRASSFIELD_GREETER_XKBVARIANT=,oss
  shot idle fr
  type_text "$WRONG"
  shot typed fr
  keys -k Escape
  keys -k Tab
  shot layout-focus fr
  keys -k Tab
  shot power-focus fr
  keys -k Return
  shot power-armed fr
  keys -k Escape
  greeter_start fr GRASSFIELD_GREETER_XKBLAYOUT=us,fr GRASSFIELD_GREETER_XKBVARIANT=,oss
  type_text "$WRONG"
  keys -k Return
  wait_for 10 flog_has '.type=="post_auth_message_response"'
  sleep 1
  shot wrong fr
  fake_start --pre "info:Place your finger on the reader" --hold-info --info-wait 20
  greeter_start fr
  type_text "$PW"
  keys -k Return
  wait_for 6 flog_has '.type=="auth_message"'
  sleep 1
  shot info fr
  fake_start --second-secret
  greeter_start fr
  type_text "$PW"
  keys -k Return
  wait_for 10 flog_has '.type=="cancel_session"'
  sleep 1
  shot second fr
  stop_fake
  greeter_start fr NOSOCK=1
  shot nosocket fr
  fake_start
  greeter_start fr GRASSFIELD_GREETER_USER=
  type_text "$PW"
  keys -k Return
  sleep 1
  shot noaccount fr
fi

# ---- 7 the password is in no log ----
leaks=$(grep -l -F -e "$PW" -e "$WRONG" "$work"/all.log "$work"/g.log "$work"/greeter.log "$work"/fake.out "$work"/hyprctl.log "$work"/systemctl.log 2>/dev/null || true)
[[ -z $leaks ]] && pass "7 neither test password appears in the fake's, the greeter's or the stub's log" || fail "7 a password is in: $leaks"

echo "greeter_nested: $fails failure(s)"
((fails == 0))
