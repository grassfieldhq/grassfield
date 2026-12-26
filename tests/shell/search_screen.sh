#!/usr/bin/env bash
# A text of the screen handed to Search, end to end (ADR-0094 D-12, docs/specs/text-commands.md section 5): the real Search, LocalModel and the real
# curl, offscreen, against stand-ins for grassfield-capture (search_screen.d/capture) and Ollama (search_ask.d/ollama.py). Then what each
# was asked is read: the screen once for each choice and never under the lock, and in each request the text that was shown, whole, once.
# In a network namespace of its own when the machine allows one, so that the owner's Ollama is never asked; else on the machine's
# loopback when the port is free, else SKIP. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: search_screen: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: search_screen: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
check() { if "$@"; then echo "PASS: search_screen: $desc"; else echo "FAIL: search_screen: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-screen.XXXXXX")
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
cp tests/shell/search_screen.d/probe.qml "$tmp/cfg/shell.qml"

mkdir -p "$tmp/screen"

proxy=18935 elsewhere=18936
python3 -I tests/shell/search_ask.d/ollama.py "$tmp/seen" "$proxy" "$elsewhere" $lo >"$tmp/ready" 2>"$tmp/server.err" &
server=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/server.err"; echo "FAIL: search_screen: the stand-in did not start"; exit 1; }
p=http://127.0.0.1:$proxy
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u no_proxy -u NO_PROXY http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p \
  ALL_PROXY=$p DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent HOME="$tmp/home" GRASSFIELD_DEV=1 \
  GRASSFIELD_LOCAL_MODEL=1 GF_SCREEN="$tmp/screen" GRASSFIELD_CAPTURE_HELPER="$root/tests/shell/search_screen.d/capture" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  GRASSFIELD_LANG=en LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
  XDG_CACHE_HOME="$tmp/cache" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # the last closed connection reaches the log
desc="1 the probe: $(grep -o 'search-screen: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "search-screen: PASS" "$tmp/out"
grep -q "search-screen: PASS" "$tmp/out" || grep -v hyprland.ipc "$tmp/out" | tail -n 20
seen() { python3 -I - "$1" "$2"; }
desc="2 each request holds the text that was shown and what to do with it, nothing else"
check seen "$tmp/seen" requests <<'PY'
import json, sys
entries = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
bodies = [json.loads(e["body"]) for e in entries if e["at"] == "ollama" and e["body"]]
lake = "Un lac.\n  <b>Bleu</b> & $(id)"
want = [(lake, "Question: How deep is it?"), (lake, "Summarize"), ("Snail water", "Question: what is it"), ("Snail water", "Question: what is it"),
        (None, "Say what it shows"), (None, "Question: which month?")]
chart = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
if len(bodies) != len(want):
    sys.exit("requests: %r" % bodies)
for b, (text, what) in zip(bodies, want):
    common = {"prompt": b["prompt"], "stream": True, "truncate": False, "shift": False, "think": False}
    if b != dict(common, **({"model": "test:1b", "options": {"num_ctx": 4096}} if text else {"model": "vision:1b", "images": [chart]})):
        sys.exit("seen: %r" % b)
    if text is None:
        if b["prompt"].count(what) != 1 or "<text>" in b["prompt"]:
            sys.exit("prompt: %r" % b["prompt"])
        continue
    if b["prompt"].count("<text>\n" + text + "\n</text>\n\n") != 1 or b["prompt"].count(what) != 1 or b["prompt"].count(text) != 1:
        sys.exit("prompt: %r" % b["prompt"])
PY
desc="3 the screen is read when the person chooses, and each time in the same way"
check seen "$tmp/screen/asked" reads <<'PY'
import sys
asked = open(sys.argv[1], encoding="utf-8").read().splitlines()
# The last is stopped at once, perhaps before it wrote here.
text, picture = ["text --print"], ["picture --print"]
if asked not in (text * 2 + picture * 3 + text * 6, text * 2 + picture * 3 + text * 7):
    sys.exit("asked: %r" % asked)
PY
desc="4 the proxy and any other place saw nothing"
check bash -c '[[ -s $1 ]] && ! grep -qE "\"at\": \"(proxy|elsewhere)\"" "$1"' - "$tmp/seen"
desc="5 typing another question and closing Search each closed the connection"
check test "$(grep -c '"at": "closed"' "$tmp/seen")" = 2
desc="6 nothing of a text is in the shell's log or its folders"
check bash -c '! grep -rE "Bleu|Snail water|How deep|iVBORw0" "$@"' - "$tmp/out" "$tmp/state" "$tmp/config" "$tmp/cache" "$rt"
exit $fail
