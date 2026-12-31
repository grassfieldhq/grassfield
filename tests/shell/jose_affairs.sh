#!/usr/bin/env bash
# "Look Through My Things", end to end (ADR-0123 D-11, docs/specs/jose.md section 9): the real Jose, her panel, Affairs, affairs.py, LocalModel and the real curl, offscreen, against stand-ins for
# busctl (grassfield-connect behind it) and Ollama: nothing as shipped, the memos of a file, the messages of two phones, the notifications of the Feed, what goes with a question, what never
# does. Then what each was asked is read. The network as in search_file.sh. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: jose_affairs: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: jose_affairs: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
check() { if "$@"; then echo "PASS: jose_affairs: $desc"; else echo "FAIL: jose_affairs: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/jose-affairs.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
server=""
cleanup() {
  for pid in $server; do kill "$pid" 2>/dev/null || true; done
  rm -rf "$tmp" "$rt"
}
trap cleanup EXIT
mkdir -p "$tmp/cfg/search" "$tmp/home" "$tmp/state" "$tmp/config"
mkdir -m 700 "$tmp/cache"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
cp tests/shell/search_details/search/SearchPanel.qml "$tmp/cfg/search/"
cp tests/shell/jose_affairs.d/probe.qml "$tmp/cfg/shell.qml"

mkdir -p "$tmp/bin" "$tmp/data/grassfield/memos"
cp tests/shell/jose_affairs.d/busctl "$tmp/bin/"
printf '#!/bin/sh\nsleep 0.2\nprintf "A lease that came late.\\fGFDT1 text 1 1\\n"\n' >"$tmp/bin/reader"
chmod +x "$tmp/bin/reader"
python3 -I - "$tmp/data/grassfield/memos/memos.json" <<'PY'
import json, sys
page = '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.0//EN"><html><head><style type="text/css">\np, li { white-space: pre-wrap; }\n</style></head><body style=" font-size:13px;">\n%s</body></html>'
memos = [{"id": "a" * 32, "html": page % '<p style=" margin:0px;">Locker <b>218</b> &amp; key</p>\n<p>left corridor<img src="data:image/png;base64,QUJD" /></p>', "modified": "2026-12-27T10:00:00.000Z"},
         {"id": "b" * 32, "html": page % "<p><br /></p>", "modified": "2026-12-28T10:00:00Z"}, {"html": 3}, {"id": "c" * 32, "html": "Shoes 42", "created": "nonsense"}]
json.dump({"schema": 1, "memos": memos}, open(sys.argv[1], "w", encoding="utf-8"))
PY
cp "$tmp/data/grassfield/memos/memos.json" "$tmp/memos.before"
printf '{"version": 1}' >"$tmp/config/grassfield.json"

proxy=18957 elsewhere=18958
python3 -I tests/shell/search_ask.d/ollama.py "$tmp/seen" "$proxy" "$elsewhere" $lo >"$tmp/ready" 2>"$tmp/server.err" &
server=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/server.err"; echo "FAIL: jose_affairs: the stand-in did not start"; exit 1; }
p=http://127.0.0.1:$proxy
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u no_proxy -u NO_PROXY http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p \
  ALL_PROXY=$p DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent HOME="$tmp/home" GRASSFIELD_DEV=1 \
  GRASSFIELD_LOCAL_MODEL=1 GF_BUS_SEEN="$tmp/bus" GF_FILE_SEEN="$tmp/read" GRASSFIELD_DOCUMENT_TEXT="$tmp/bin/reader" XDG_DATA_HOME="$tmp/data" PATH="$tmp/bin:$PATH" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  GRASSFIELD_LANG=en LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
  XDG_CACHE_HOME="$tmp/cache" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # the last closed connection reaches the log
desc="1 the probe: $(grep -o 'jose-affairs: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "jose-affairs: PASS" "$tmp/out"
grep -q "jose-affairs: PASS" "$tmp/out" || grep -v hyprland.ipc "$tmp/out" | tail -n 20
seen() { python3 -I - "$1" "$2"; }
desc="2 only what holds the words of the question goes to the model, with who and when"
check seen "$tmp/seen" requests <<'PY'
import json, sys
entries = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
bodies = [json.loads(e["body"]) for e in entries if e["at"] == "ollama" and e["body"]]
if len(bodies) != 2:
    sys.exit("%d requests: %r" % (len(bodies), bodies))
first, second = bodies[0]["prompt"], bodies[1]["messages"][-1]["content"]
if "Ana, " not in first or "The plumber comes on Tuesday at five\nMe, " not in first or "I will be there" not in first or not first.startswith("Someone has a question about their own memos"):
    sys.exit("first: %r" % first)
if "Locker 218 & key\nleft corridor" not in second:
    sys.exit("second: %r" % second)
flat = json.dumps(bodies, ensure_ascii=False)
for word in ("violin", "Shoes", "card was paid", "Secret", "QUJD", "+1555", "Only this one"):
    if word in flat:
        sys.exit("%s was sent: %s" % (word, flat))
PY
desc="3 the phones are asked for what is there, never with a word of the question, and only those that may be"
check seen "$tmp/bus" bus <<'PY'
import json, sys
said = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8")]
phones = sorted({a[a.index("call") + 6] for a in said})
if phones != ["AA:BB:CC:00:11:22", "pixel"] or "plumber" in json.dumps(said) or any("--auto-start=no" not in a for a in said):
    sys.exit("asked: %r" % said)
PY
desc="4 the memos are read, never written"
check cmp "$tmp/memos.before" "$tmp/data/grassfield/memos/memos.json"
check test "$(ls "$tmp/data/grassfield/memos")" = memos.json
desc="5 the proxy and any other place saw nothing"
check bash -c '[[ -s $1 ]] && ! grep -qE "\"at\": \"(proxy|elsewhere)\"" "$1"' - "$tmp/seen"
desc="6 nothing of them is in the shell's log, and nothing is left on the disk"
check bash -c '! grep -v "jose-affairs: " "$1" | grep -E "plumber|Locker|violin|card was paid"' - "$tmp/out"
check bash -c '! grep -rlE "plumber|Locker" "$1/state" "$1/config" "$1/cache" "$1/home"' - "$tmp"

# affairs.py alone: what is no memo file, and a phone that does not answer.
alone() { XDG_DATA_HOME="$1" GF_BUS_SEEN="$tmp/alone" PATH="$tmp/bin:$PATH" timeout 10 python3 -I shell/jose/affairs.py "${@:2}"; }
none='{"memos": [], "messages": [], "late": false}'
desc="7 a file that is no memo file gives nothing, and holds nobody: none, a broken one, a list, a link, a pipe"
bad=""
for kind in none broken list link pipe; do
  dir=$tmp/bad-$kind/grassfield/memos
  mkdir -p "$dir"
  case $kind in
    broken) printf '{"memos": [' >"$dir/memos.json" ;;
    list) printf '[1]' >"$dir/memos.json" ;;
    link) ln -s "$tmp/memos.before" "$dir/memos.json" ;;
    pipe) mkfifo "$dir/memos.json" ;;
  esac
  [[ $(alone "$tmp/bad-$kind" --memos) == "$none" ]] || bad+=" $kind"
done
check test -z "$bad"
desc="8 a phone that does not answer is waited for some seconds, then said to be late; one that is not allowed gives nothing"
check test "$(alone /nonexistent slow)" = '{"memos": [], "messages": [], "late": true}'
check test "$(alone /nonexistent off nobody '--no;phone')" = "$none"
desc="9 a phone that says its conversations one after the other is read until no more come"
rm -f "$tmp/alone".*
check test "$(alone /nonexistent pixel | python3 -I -c 'import json, sys; d = json.load(sys.stdin); print(len(d["messages"]), sum(len(m["lines"]) for m in d["messages"]), d["late"])')" = "2 4 False"
desc="10 one that stops answering keeps what it said, and is said to be late"
check test "$(alone /nonexistent gone | python3 -I -c 'import json, sys; d = json.load(sys.stdin); print([x["text"] for m in d["messages"] for x in m["lines"]], d["late"])')" = "['Before it went'] True"
exit $fail
