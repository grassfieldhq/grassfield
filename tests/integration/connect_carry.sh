#!/usr/bin/env bash
# What Grassfield Connect carries between this computer and a paired phone, with the real engine and a pretend phone (ADR-0093 lot C2):
#
#   1  the clipboard: closed at pairing; once open, the phone's copy comes here; ours leaves only when the shell says that it may (a
#      copy it holds back, a password, never does), and nothing comes or goes while the session is locked
#   2  a phone's notification, under its own app's name; answered here, the answer reaches the phone; gone there, gone here
#   3  files and a folder from Files' D-Bus call: they arrive whole, the folder as an archive; the transfer shows in the menu bar's
#      activities, and its Stop stops it; nothing leaves once files are switched off
#
# A Python program stands for the shell on its socket (connect/1). Where it runs: tests/integration/connect_engine.d/setup.sh.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
name=connect_carry
clipboard=1
# shellcheck source=tests/integration/connect_engine.d/setup.sh
source "$root/tests/integration/connect_engine.d/setup.sh"

export GRASSFIELD_CONNECT_SOCKET=$XDG_RUNTIME_DIR/grassfield/connect.sock
mkdir -p "$XDG_RUNTIME_DIR/grassfield"
start_connect || { echo "FAIL $name: the service does not start"; cat "$tmp/connect.log"; exit 1; }
start_engine || { echo "FAIL $name: the engine does not start"; tail "$tmp/engine.log"; exit 1; }
self=$(engine "$K" org.kde.kdeconnect.daemon.selfId | tr -d "(',)")

# The shell: writes what it is told to $tmp/shell, says each line of descriptor 6.
mkfifo "$tmp/shell.say"
python3 -I - "$GRASSFIELD_CONNECT_SOCKET" "$tmp/shell" "$tmp/shell.say" <<'X' &
import socket, sys, threading
link = socket.socket(socket.AF_UNIX)
link.connect(sys.argv[1])
def hear():
    with open(sys.argv[2], "a", buffering=1) as out, link.makefile() as lines:
        for line in lines:
            out.write(line)
threading.Thread(target=hear, daemon=True).start()
with open(sys.argv[3]) as say:
    for line in say:
        link.sendall(line.encode())
X
pids+=($!)
touch "$tmp/shell"
exec 6>"$tmp/shell.say"
echo '{"type":"hello","v":"connect/1"}' >&6
echo '{"type":"lock","locked":false}' >&6
told() { jq -es "[.[] | select($1)] | length > 0" "$tmp/shell"; }
heard() { grep -q -- "$1" "$tmp/phone.log"; }

# Long enough for a transfer to be seen, and its Stop to exist.
export GF_PHONE_PAUSE=1.5
start_phone 1 || { echo "FAIL $name: the phone cannot connect"; cat "$tmp/phone.log" "$tmp/engine.log"; exit 1; }
phone=$(sed -n 's/^connected //p' "$tmp/phone.log")
echo pair >&7
until_ok phone_is .pairing asking
connect AnswerPairing "$phone" true >/dev/null
until_ok phone_is .pairing paired
check "the shell knows the device and what can be asked of it" "Test phone|true|ring,files,browse" "$(until_ok told '.type == "state" and (.devices[0].can | length) == 3'; jq -rs 'map(select(.type == "state" and .devices != [])) | last | .devices[0] | "\(.name)|\(.reachable)|\(.can | join(","))"' "$tmp/shell")"

# 1
pasted() { timeout 5 wl-paste --no-newline 2>/dev/null; }
copies() { printf '%s' "$1" | wl-copy; until_ok holds "$1"; }
holds() { [[ $(pasted) == "$1" ]]; }
copies "here before"
echo 'send kdeconnect.clipboard {"content": "too early"}' >&7
sleep 0.5
check "the phone's copy is refused before the person allows it" "here before" "$(pasted)"
check "the clipboard is allowed" "()" "$(connect SetPermission "$phone" clipboard true)"
check "at once, for the shell too" true "$(until_ok told '.type == "state" and (.devices | length) == 1 and (.devices[0].can | index("clipboard")) != null'; told '.type == "state" and (.devices[0].can | index("clipboard")) != null')"
loaded_clipboard() { engine "$K/devices/$phone" org.kde.kdeconnect.device.loadedPlugins | grep -q kdeconnect_clipboard; }
until_ok loaded_clipboard
echo 'send kdeconnect.clipboard {"content": "from the phone"}' >&7
until_ok holds "from the phone"
check "the phone's copy comes here" "from the phone" "$(pasted)"
echo '{"type":"changed"}' >&6
copies "a password"
echo '{"type":"changed"}' >&6
sleep 1
check "a copy that the shell says nothing of stays here" no "$(heard 'a password' && echo yes || echo no)"
copies "for the phone"
echo '{"type":"changed"}' >&6
echo '{"type":"copied","pid":1}' >&6
until_ok heard '^<< kdeconnect.clipboard .*for the phone'
check "a copy that may leave reaches the phone" yes "$(heard '^<< kdeconnect.clipboard .*for the phone' && echo yes || echo no)"
echo "{\"type\":\"send-clipboard\",\"device\":\"$phone\",\"seq\":7}" >&6
until_ok told '.type == "answer" and .seq == 7'
check "Send Clipboard is answered" "" "$(jq -rs 'map(select(.type == "answer" and .seq == 7))[0].error' "$tmp/shell")"
echo '{"type":"lock","locked":true}' >&6
until_ok bash -c "! gdbus call --session --dest org.kde.kdeconnect --object-path $K/devices/$phone --method org.kde.kdeconnect.device.loadedPlugins | grep -q kdeconnect_clipboard"
echo 'send kdeconnect.clipboard {"content": "while locked"}' >&7
echo '{"type":"copied","pid":1}' >&6
sleep 1
check "nothing comes while the session is locked" "for the phone" "$(pasted)"
check "and nothing leaves" 2 "$(grep -c '^<< kdeconnect.clipboard .*for the phone' "$tmp/phone.log")"
echo '{"type":"lock","locked":false}' >&6
until_ok loaded_clipboard
echo 'send kdeconnect.clipboard {"content": "after the lock"}' >&7
until_ok holds "after the lock"
check "it goes on after the lock" "after the lock" "$(pasted)"

# 2
echo notify >&7
chat() { jq -es 'map(select(.app == "Chat")) | length > 0' "$tmp/notices"; }
until_ok chat
check "a phone's notification, under its own app's name" "Ama|See you <b>tomorrow</b>?|Test phone|inline-reply" \
  "$(jq -rs 'map(select(.app == "Chat"))[0] | "\(.title)|\(.body | gsub("&lt;"; "<") | gsub("&gt;"; ">"))|\(.hints["x-kde-origin-name"])|\(.actions | map(select(. == "inline-reply")) | join(","))"' "$tmp/notices")"
check "one, not the engine's own beside it" 1 "$(jq -s 'map(select(.title | contains("Ama"))) | length' "$tmp/notices")"
number=$(jq -rs 'map(select(.app == "Chat"))[0].number' "$tmp/notices")
gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications --method org.grassfield.Test1.Reply "$number" 'Yes, “at 8”' >/dev/null
until_ok heard '^<< kdeconnect.notification.reply'
check "the answer reaches the phone" "Yes, “at 8”|r-1" "$(sed -n 's/^<< kdeconnect.notification.reply //p' "$tmp/phone.log" | jq -r '"\(.message)|\(.requestReplyId)"')"
echo 'send kdeconnect.notification {"id": "0|org.example.chat|2", "appName": "Chat", "title": "Kofi", "text": "Lunch?", "ticker": "Kofi: Lunch?", "isClearable": true}' >&7
kofi() { jq -es 'map(select(.title == "Kofi")) | length > 0' "$tmp/notices"; }
until_ok kofi
number=$(jq -rs 'map(select(.title == "Kofi"))[0].number' "$tmp/notices")
check "one that cannot be answered has no field" 0 "$(jq -s 'map(select(.title == "Kofi"))[0].actions | map(select(. == "inline-reply")) | length' "$tmp/notices")"
echo 'send kdeconnect.notification {"id": "0|org.example.chat|2", "isCancel": true}' >&7
closed() { jq -es "map(select(.closed == $number)) | length > 0" "$tmp/notices"; }
until_ok closed
check "gone there, gone here" true "$(closed)"

# 3
mkdir -p "$HOME/Holiday 2026/deep"
head -c 128000000 /dev/urandom >"$HOME/a b.bin" # its second half is more than the kernel buffers on its own (32 MB and more)
echo "a page" >"$HOME/Holiday 2026/deep/page.txt"
check "Files sends a file and a folder" "()" "$(connect SendFiles "$phone" "['$HOME/a b.bin', '$HOME/Holiday 2026']")"
until_ok grep -q '^received Holiday 2026.zip' "$tmp/phone.log"
until_ok grep -q '^received a b.bin 128000000' "$tmp/phone.log"
check "the file arrives whole" "$(sha256sum <"$HOME/a b.bin")" "$(sha256sum <"$tmp/phone/received/a b.bin")"
check "the folder as an archive" "a page" "$(bsdtar -xOf "$tmp/phone/received/Holiday 2026.zip" "Holiday 2026/deep/page.txt" 2>&1)"
check "the transfer showed" "transfer|Sending to “Test phone”" "$(jq -rs 'map(select(.type == "ongoing" and .kind == "transfer"))[0] | "\(.kind)|\(.title)"' "$tmp/shell")"
ended() { jq -es '(map(select(.type == "ongoing")) | map(.id) | unique) - map(select(.type == "ongoing-end").id) == []' "$tmp/shell"; }
until_ok ended
check "and left when it was over" true "$(ended)"
: >"$tmp/shell"
connect SendFiles "$phone" "['$HOME/a b.bin']" >/dev/null
until_ok told '.type == "ongoing" and .kind == "transfer"'
echo "{\"type\":\"ongoing-action\",\"id\":\"$(jq -rs 'map(select(.type == "ongoing"))[0].id' "$tmp/shell")\",\"action\":\"stop\"}" >&6
until_ok told '.type == "ongoing-end"'
until_ok bash -c "[[ \$(grep -c '^received a b.bin' '$tmp/phone.log') == 2 ]]"
check "Stop stops it" yes "$([[ $(stat -c %s "$tmp/phone/received/a b.bin") -lt 128000000 ]] && echo yes || echo no)"
check "a relative path is refused" 1 "$(connect SendFiles "$phone" "['a b.bin']" | grep -c Error.Invalid)"
connect SetPermission "$phone" files false >/dev/null
check "nothing leaves once files are switched off" 1 "$(connect SendFiles "$phone" "['$HOME/a b.bin']" | grep -c 'Connect1.Error')"

finish
