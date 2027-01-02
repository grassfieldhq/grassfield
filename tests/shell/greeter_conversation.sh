#!/usr/bin/env bash
# The login screen says what happened (ADR-0071; packaging/greetd/ui/Login.qml): three wrong passwords in a row each say "Incorrect
# password. Try again.", with nothing behind Show Details, although greetd answers the cancel of an attempt that is over with an
# error ("unable to send message: Connection refused"); that answer used to take the place of the message and told people to
# restart the computer (A10-12). The right password then starts the session; a real error of greetd's is still said. The real
# Login.qml under the real Quickshell, offscreen, talking to tests/shell/fake_greetd.py: no greetd, no compositor, no session.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
command -v qs >/dev/null || { echo "SKIP: greeter_conversation: Quickshell (qs) is not installed"; exit 0; }
for v in $(compgen -e); do case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac; done
unset QT_QPA_PLATFORMTHEME
tmp=$(mktemp -d /tmp/gf-conv.XXXXXX) # a short path: a unix socket's is limited to 107 bytes
fake=""
cleanup() { [[ -n $fake ]] && kill "$fake" 2>/dev/null; rm -rf "$tmp"; }
trap cleanup EXIT
fails=0
check() { if [[ $2 == "$3" ]]; then echo "PASS: greeter conversation: $1"; else echo "FAIL: greeter conversation: $1: got '$2', want '$3'"; fails=1; fi; }
mkdir -m 700 "$tmp/rt" "$tmp/shell"
sed 's#"GREETER_UI"#"ui"#' "$root/tests/shell/greeter_conversation.d/probe.qml.in" >"$tmp/shell/shell.qml"
ln -s "$root/packaging/greetd/ui" "$tmp/shell/ui"
run() { # fake greetd's options...: the screen's lines
  python3 -I "$root/tests/shell/fake_greetd.py" --socket "$tmp/g.sock" --log "$tmp/g.log" --password correct-horse-7 "$@" >"$tmp/fake.out" 2>&1 &
  fake=$!
  for _ in $(seq 1 50); do [[ -S $tmp/g.sock ]] && break; sleep 0.1; done
  env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE GREETD_SOCK="$tmp/g.sock" LANG=C.UTF-8 QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR="$tmp/rt" \
    QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" timeout 40 qs -p "$tmp/shell/shell.qml" --no-color >"$tmp/out" 2>&1
  kill "$fake" 2>/dev/null
  wait "$fake" 2>/dev/null
  fake=""
  sed -n 's/.*greeter-conversation: //p' "$tmp/out"
}
gone="unable to send message: Connection refused (os error 111)"
out=$(run --cancel-error "$gone")
check "every wrong password says so, however often" "$(grep '^wrong' <<<"$out" | sort | uniq -c | sed 's/^ *//')" "3 wrong | Incorrect password. Try again. |  | busy false | launching false"
check "the right one then starts the session" "$(grep -c '"type": "start_session"' "$tmp/g.log")" 1
[[ -n $out ]] || tail -5 "$tmp/out"
# The screens fade to their ground first (VQ-102): the session is asked for leaveMs after greetd's "success", not at once.
waited=$(jq -rs '[.[] | select(.type == "start_session" or (.direction == "reply" and .type == "success")) | .at] | if length >= 2 then (.[-2] - .[-3]) * 1000 | floor else -1 end' "$tmp/g.log")
check "the session is asked for once the screens have faded" "$((waited >= 290 && waited < 690))" 1
rm -f "$tmp/g.log"
GREETER_CANCEL=1 run --cancel-error "$gone" >/dev/null
check "Escape during that fade starts no session, and cancels the accepted one" "$(grep -c '"type": "start_session"' "$tmp/g.log")/$(tail -n 3 "$tmp/g.log" | grep -c '"type": "cancel_session"')" "0/1"
rm -f "$tmp/g.log"
out=$(run --create-error "the service is broken")
check "a real error of the login service is still said, with its own words behind Show Details" "$(grep '^wrong' <<<"$out" | sort -u)" \
  "wrong | The login service stopped this attempt. Try again; if it happens again, restart the computer. | the service is broken | busy false | launching false"
grep -q 'wrong-pass-42\|correct-horse-7' "$tmp/g.log" "$tmp/out" && { echo "FAIL: greeter conversation: a password is in a log"; fails=1; }
exit "$fails"
