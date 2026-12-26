#!/usr/bin/env bash
# A phone's own files and its SMS, with the real engine and a pretend phone (ADR-0093 lot C6, CN-18 and CN-19):
#
#   1  its files: mounted only when asked for, with a command that is checked; open once the mount is really there; closed, the folder is
#      free again; what the phone says cannot change the command
#   2  its SMS: nothing until the person allows them; the conversations with the names of its contacts, the messages a few at a time, an
#      answer, a new message, a picture; switched off, the contacts leave this computer
#   3  a phone whose owner did not allow its files is an error said where it was asked: the engine's own notice stays silent
#
# The mount is a pretend one: no container has /dev/fuse. Where it runs: tests/integration/connect_engine.d/setup.sh.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
name=connect_phone
# shellcheck source=tests/integration/connect_engine.d/setup.sh
source "$root/tests/integration/connect_engine.d/setup.sh"

start_connect || { echo "FAIL $name: the service does not start"; cat "$tmp/connect.log"; exit 1; }
start_engine || { echo "FAIL $name: the engine does not start"; tail "$tmp/engine.log"; exit 1; }
# shellcheck disable=SC2034 # start_phone reads it
self=$(engine "$K" org.kde.kdeconnect.daemon.selfId | tr -d "(',)")
start_phone 1 || { echo "FAIL $name: the phone cannot connect"; cat "$tmp/phone.log" "$tmp/engine.log"; exit 1; }
phone=$(sed -n 's/^connected //p' "$tmp/phone.log")
echo pair >&7
until_ok phone_is .pairing asking
connect AnswerPairing "$phone" true >/dev/null
until_ok phone_is .pairing paired
until_ok phone_is .files.state closed
# What a method answered, as text.
said() { python3 -I -c 'import ast, sys; print(ast.literal_eval(sys.stdin.read())[0])'; }
of_phone() { state ".devices[] | select(.id == \"$phone\") | $1"; }
check "what a phone can be asked" "messages,browse,control" "$(of_phone '[.usable[] | select(IN("browse", "messages", "control", "input"))] | join(",")')"

# 1
mount=$XDG_RUNTIME_DIR/$phone
check "nothing is mounted by itself" "" "$(cat "$tmp/sshfs")"
check "its files open" "('$mount/storage/emulated/0',)" "$(connect OpenFiles "$phone")"
check "once the mount is there" 1 "$(grep -c "$mount" "$tmp/mounts")"
check "with the phone's folders" "Internal storage=$mount/storage/emulated/0,SD card=$mount/storage/ABCD-1234" \
  "$(of_phone '[.files.folders[] | "\(.name)=\(.path)"] | join(",")')"
command=$(head -1 "$tmp/sshfs")
check "the command, ours before the engine's" "kdeconnect@127.0.0.1:/ $mount -o noexec,nosuid,nodev -o ServerAliveInterval=5" "${command%% -o ServerAliveCountMax*}"
check "the password is given apart" "password=s3cret" "${command##* }"
check "they close" "()" "$(connect CloseFiles "$phone")"
until_ok grep -q "^fusermount3 -uz -- $mount" "$tmp/sshfs"
check "the engine's fusermount is Arch's" "fusermount3 -uz -- $mount" "$(tail -1 "$tmp/sshfs")"
check "nothing is mounted" "" "$(cat "$tmp/mounts")"
: >"$tmp/sshfs"
shim() { XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR "$tmp/lib/sshfs" "$1" "$mount" -p "$2" -s -f <<<pw 2>&1 >/dev/null | tail -1; }
echo "0::/user.slice/grassfield-connect-engine.service" >"$tmp/cgroup"
check "a phone does not add an option" "grassfield-connect: the phone's address is not one: not mounted" "$(shim '-oProxyCommand=x@127.0.0.1:/' 1739)"
check "nor a port" "grassfield-connect: the phone's port is not one: not mounted" "$(shim 'kdeconnect@127.0.0.1:/' '1739 -o x')"
check "nothing ran" "" "$(cat "$tmp/sshfs")"
# A mount left by an engine that ended badly goes first.
echo "36 35 0:50 / $mount rw - fuse.sshfs x rw" >"$tmp/mounts"
"$tmp/lib/sshfs" kdeconnect@127.0.0.1:/ "$mount" -p 1739 -s -f <<<pw 2>/dev/null &
left=$!
until_ok grep -q '^kdeconnect@' "$tmp/sshfs"
check "what was left is taken away first" "fusermount3 -uz -- $mount" "$(head -1 "$tmp/sshfs")"
kill "$left"
wait "$left" 2>/dev/null
: >"$tmp/mounts"
check "switched off" "()" "$(connect SetPermission "$phone" browse false)"
until_ok phone_is .files.state closed
check "they close at once" closed "$(of_phone .files.state)"
check "and do not open" 1 "$(connect OpenFiles "$phone" | grep -c Error.Unknown)"

# 2
threads() { connect Conversations "$phone" | said | jq -r "$1"; }
thread() { connect Conversation "$phone" 7 "$1" | said | jq -r "$2"; }
cards() { find "$XDG_DATA_HOME" -name '*.vc*f' | wc -l; }
check "no SMS until they are allowed" "off 0" "$(threads '"\(.state) \(.threads | length)"')"
check "nor a contact" 0 "$(cards)"
check "they are allowed" "()" "$(connect SetPermission "$phone" messages true)"
arrived() { [[ $(threads '.threads | length') == 2 && $(connect People "$phone" | said | jq length) == 2 ]]; }
until_ok arrived
check "the conversations, with their names" "7:Kofi Mensah:message 40:sent 8::Your code is 1234:received" \
  "$(threads '[.threads[] | "\(.thread):\(.people[0].name):\(.text):\(.state)"] | join(" ")')"
check "the contacts" "Ada=112,Kofi Mensah=699 12 34 56" "$(connect People "$phone" | said | jq -r 'map("\(.name)=\(.number)") | join(",")')"
has() { [[ $(thread "$1" '.messages | length') == "$1" ]]; }
until_ok has 10
check "ten messages, the last ones" "message 31 message 40" "$(thread 10 '"\(.messages[0].text) \(.messages[-1].text)"')"
all() { [[ $(thread 100 '"\(.messages | length) \(.more)"') == "40 false" ]]; }
until_ok all
check "all of them, and it knows that there are no more" "40 false message 1" "$(thread 100 '"\(.messages | length) \(.more) \(.messages[0].text)"')"
check "an answer" "()" "$(connect Answer "$phone" 7 "On my way")"
until_ok grep -q '<< kdeconnect.sms.request .*On my way' "$tmp/phone.log"
check "goes to whom it answers" "+237699123456" "$(sed -n 's/^<< kdeconnect.sms.request \({.*On my way.*\)/\1/p' "$tmp/phone.log" | jq -r '.addresses[0].address')"
answered() { [[ $(thread 100 '.messages[-1] | "\(.text) \(.state)"') == "On my way sent" ]]; }
until_ok answered
check "and comes back as sent" "On my way sent" "$(thread 100 '.messages[-1] | "\(.text) \(.state)"')"
check "a new message" "()" "$(connect WriteTo "$phone" "['1 12']" "Help")"
until_ok grep -q '<< kdeconnect.sms.request .*Help' "$tmp/phone.log"
check "to a number" 112 "$(sed -n 's/^<< kdeconnect.sms.request \({.*Help.*\)/\1/p' "$tmp/phone.log" | jq -r '.addresses[0].address')"
file=$(connect MessageFile "$phone" 5 PART_5.png | said 2>/dev/null)
check "a picture comes to the session's folder" "$XDG_RUNTIME_DIR/grassfield/messages PNG" "$(dirname "$(dirname "$file")") $(head -c 4 "$file" 2>/dev/null | tr -cd A-Z)"
check "and to no other" 0 "$(find "$XDG_CACHE_HOME" "$HOME" -name 'PART_5*' | wc -l)"
check "the contacts are on this computer" 2 "$(cards)"
check "switched off" "()" "$(connect SetPermission "$phone" messages false)"
check "they leave it" 0 "$(cards)"
check "and so do the messages" off "$(threads .state)"

# 3
exec 7>&-
until_ok phone_is .reachable false
connect SetPermission "$phone" browse true >/dev/null
export GF_PHONE_FILES=no
start_phone 2
until_ok phone_is .reachable true
: >"$tmp/notices"
check "a phone that refuses is an error" 1 "$(connect OpenFiles "$phone" | grep -c Error.Failed)"
sleep 0.5
check "said where it was asked, not by the engine" 0 "$(wc -l <"$tmp/notices")"

finish
