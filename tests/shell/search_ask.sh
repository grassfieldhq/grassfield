#!/usr/bin/env bash
# Ask end to end (ADR-0094, docs/specs/command-palette.md A2): the real Search, its LocalModel and the real curl, offscreen, against
# a stand-in for Ollama (search_ask.d/ollama.py) on the only port the shell knows, 11434. Then what the servers saw is read:
#   1 the probe's own checks (the row, the answer as it comes, Stop, closing, a new query, a lock, errors: search_ask.d/probe.qml);
#   2 each question reached Ollama as the model's name and the text, and nothing else;
#   3 a proxy named by http_proxy, https_proxy, all_proxy and ~/.curlrc saw nothing;
#   4 a redirect was not followed: the place it named saw nothing;
#   5 Stop, closing, a new query and a lock each closed the connection, which is what makes Ollama stop.
# In a network namespace of its own when the machine allows one, so that the owner's Ollama is never asked; else on the machine's
# loopback when the port is free, else SKIP. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: search_ask: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: search_ask: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
check() { if "$@"; then echo "PASS: search_ask: $desc"; else echo "FAIL: search_ask: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-ask.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
server=""
cleanup() {
  [[ -z $server ]] || kill "$server" 2>/dev/null || true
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
cp tests/shell/search_ask.d/probe.qml "$tmp/cfg/shell.qml"
proxy=18935 elsewhere=18936
echo "proxy = \"http://127.0.0.1:$proxy\"" >"$tmp/home/.curlrc"
echo "location" >>"$tmp/home/.curlrc"
python3 -I tests/shell/search_ask.d/ollama.py "$tmp/seen" "$proxy" "$elsewhere" $lo >"$tmp/ready" 2>"$tmp/server.err" &
server=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/server.err"; echo "FAIL: search_ask: the stand-in did not start"; exit 1; }

p=http://127.0.0.1:$proxy
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DBUS_SESSION_BUS_ADDRESS -u no_proxy -u NO_PROXY \
  http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p ALL_PROXY=$p HOME="$tmp/home" \
  GRASSFIELD_DEV=1 GRASSFIELD_LOCAL_MODEL=1 GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" GRASSFIELD_LANG=en \
  GRASSFIELD_TRANSLATIONS_DIR="$root/.dev/translations" QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" \
  XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # the last closed connection reaches the log
desc="1 the probe: $(grep -o 'search-ask: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "search-ask: PASS" "$tmp/out"
grep -q "search-ask: PASS" "$tmp/out" || tail -n 20 "$tmp/out"
seen() { python3 -I - "$tmp/seen" "$1"; }
desc="2 each question is the model's name and the text, nothing else"
check seen questions <<'PY'
import json, sys
entries = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
bodies = [json.loads(e["body"]) for e in entries if e["at"] == "ollama" and e["body"]]
want = ["what is a lake?", "slow one", "slow one", "slow two", "slow three", "redirect me", "memory please", "cut here"]
if bodies != [{"model": "test:1b", "prompt": t, "stream": True, "truncate": False, "shift": False} for t in want]:
    sys.exit("seen: %r" % bodies)
PY
desc="3 the proxy saw nothing"
check bash -c '[[ -s $1 ]] && ! grep -q "\"at\": \"proxy\"" "$1"' - "$tmp/seen"
desc="4 the place a redirect named saw nothing"
check bash -c '[[ -s $1 ]] && ! grep -q "\"at\": \"elsewhere\"" "$1"' - "$tmp/seen"
desc="5 Stop, closing Search, a new query and a lock closed the connection"
check test "$(grep -c '"at": "closed"' "$tmp/seen")" = 4
desc="6 nothing of a question is in the shell's log"
check bash -c '! grep -E "what is a lake|slow (one|two|three)|cut here" "$1"' - "$tmp/out"
exit $fail
