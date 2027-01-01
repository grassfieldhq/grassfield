#!/usr/bin/env bash
# José's key end to end (ADR-0123 D-5 and D-6, docs/specs/jose.md section 6): the real Jose, her panel, copied-text.sh, LocalModel and the real curl, offscreen, against
# stand-ins for wl-paste, the dictation tool (jose_key.d) and Ollama (search_ask.d/ollama.py): a tap, a long press, the selected text, the words that are said. Then what each was asked
# is read. The network as in jose_key.sh. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: jose_key: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: jose_key: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
check() { if "$@"; then echo "PASS: jose_key: $desc"; else echo "FAIL: jose_key: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/jose-key.XXXXXX")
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
cp tests/shell/jose_key.d/probe.qml "$tmp/cfg/shell.qml"

mkdir -p "$tmp/clip" "$tmp/bin"
cp tests/shell/jose_key.d/wl-paste "$tmp/bin/"
# Beside a text that was just selected she has a capsule, not her panel: tests/shell/jose_beside.sh.
printf '{"version": 1, "jose": {"atText": false}}' >"$tmp/config/grassfield.json"

proxy=18945 elsewhere=18946
python3 -I tests/shell/search_ask.d/ollama.py "$tmp/seen" "$proxy" "$elsewhere" $lo >"$tmp/ready" 2>"$tmp/server.err" &
server=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/server.err"; echo "FAIL: jose_key: the stand-in did not start"; exit 1; }
p=http://127.0.0.1:$proxy
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u no_proxy -u NO_PROXY http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p \
  ALL_PROXY=$p DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent HOME="$tmp/home" GRASSFIELD_DEV=1 \
  GRASSFIELD_LOCAL_MODEL=1 GF_CLIP="$tmp/clip" GRASSFIELD_DICTATION="$root/tests/shell/jose_key.d/dictation" PATH="$tmp/bin:$PATH" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  GRASSFIELD_LANG=en LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
  XDG_CACHE_HOME="$tmp/cache" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # the last closed connection reaches the log
desc="1 the probe: $(grep -o 'jose-key: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "jose-key: PASS" "$tmp/out"
grep -q "jose-key: PASS" "$tmp/out" || grep -v hyprland.ipc "$tmp/out" | tail -n 20
seen() { python3 -I - "$1" "$2"; }
desc="2 the selected text goes with the one question it was given for, and nothing went before"
check seen "$tmp/seen" requests <<'PY'
import json, sys
entries = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
bodies = [json.loads(e["body"]) for e in entries if e["at"] == "ollama" and e["body"]]
if len(bodies) != 2:
    sys.exit("requests: %r" % bodies)
first = json.dumps(bodies[0], ensure_ascii=False)
if first.count("It has land around it.") != 1 or "make it shorter" not in first or "hunter2" in json.dumps(bodies):
    sys.exit("first: %s" % first)
last = bodies[1]["messages"]
if last[-1] != {"role": "user", "content": "What is a lake"}:
    sys.exit("last: %r" % last)
PY
desc="3 the selection is read when the panel opens by the key, a password's text never, the clipboard never"
check seen "$tmp/clip/asked" reads <<'PY'
import sys
types, text = "--primary --list-types", "--primary --no-newline --type text/plain;charset=utf-8"
asked = open(sys.argv[1], encoding="utf-8").read().splitlines()
# Two openings over a text, one over a password, the others over nothing, then two over an app that is known a moment later, then over another, and three after a password manager.
if asked[:7] != [types, text, types, types, text, types, types] or set(asked[7:-15]) != {types} or asked[-15:] != [types, text, types] * 5:
    sys.exit("asked: %r" % asked)
PY
desc="4 the microphone opens for a long press alone, once Dictation is on, and every opening is closed, in order, even when the tool is slow to say that it has started"
check bash -c '[[ $(tr "\n" " " <"$1/dictation") == "start stop start cancel start cancel cancel start cancel start stop cancel start cancel start stop stop stop " && ! -e $1/early ]]' - "$tmp/clip"
[[ -s $tmp/clip/dictation ]] && tr '\n' ' ' <"$tmp/clip/dictation" && echo
desc="4b the real order: words are given up where the tool can, those of Hex go nowhere, any other tool is told to stop, and it is said that it will write"
# order TOOL WHAT: what shell/jose/voice.sh runs with Omarchy's choice TOOL ("" for a computer without Omarchy, "none" for one without a tool, "old" for a Voxtype that cannot give up), and its answer
order() {
  local d="$tmp/order"
  rm -rf "$d"
  mkdir "$d"
  if [[ $1 != none ]]; then
    printf '#!/bin/sh\necho "voxtype $*"\n' >"$d/voxtype"
    printf '#!/bin/sh\necho "omarchy-dictation $*"\n' >"$d/omarchy-dictation"
    printf '#!/bin/sh\necho "%s"\n' "$1" >"$d/omarchy-default-dictation"
    printf '#!/bin/sh\necho "the words"\n[ "$*" = "dictation stop --print" ]\n' >"$d/hex"
    printf '#!/bin/sh\n' >"$d/superwhisper"
    chmod +x "$d"/*
    [[ $1 != "" && $1 != old ]] || rm "$d"/omarchy-*
    [[ $1 != old ]] || printf '[ "$2" != cancel ]\n' >>"$d/voxtype"
  fi
  local rc=0
  PATH="$d" /bin/sh "$root/shell/jose/voice.sh" "$2" || rc=$?
  echo "$rc"
}
check test "$(for t in "" voxtype hex superwhisper none old; do order "$t" start; order "$t" cancel; done | tr '\n' ';')" = "voxtype record start;0;voxtype record cancel;0;omarchy-dictation start;0;voxtype record cancel;0;omarchy-dictation start;0;0;omarchy-dictation start;0;omarchy-dictation stop;4;127;127;voxtype record start;0;voxtype record cancel;voxtype record stop;4;"
desc="5 the proxy and any other place saw nothing"
check bash -c '[[ -s $1 ]] && ! grep -qE "\"at\": \"(proxy|elsewhere)\"" "$1"' - "$tmp/seen"
desc="6 nothing that was selected or said is in the shell's log"
check bash -c '! grep -E "land around|hunter2|What is a lake" "$1"' - "$tmp/out"
exit $fail
