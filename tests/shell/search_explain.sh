#!/usr/bin/env bash
# Explain end to end (ADR-0094 D-11, docs/specs/diagnosis.md section 2): the real Search, its diagnosis, its LocalModel and the real curl,
# offscreen, over a machine made of files (GRASSFIELD_PROC_ROOT, honoured in a dev session only) and the stand-in for Ollama of
# search_ask.d/ollama.py. Then what the servers saw is read: each request is the model's name and what was measured, nothing goes
# through a proxy, and Stop, a new query and closing Search each closed the connection.
# In a network namespace of its own when the machine allows one, so that the owner's Ollama is never asked; else on the machine's
# loopback when the port is free, else SKIP. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: search_explain: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: search_explain: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
check() { if "$@"; then echo "PASS: search_explain: $desc"; else echo "FAIL: search_explain: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-explain.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
server=""
clock=""
cleanup() {
  for pid in $server $clock; do kill "$pid" 2>/dev/null || true; done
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
cp tests/shell/search_explain.d/probe.qml "$tmp/cfg/shell.qml"

# The machine: at rest, with free disks; what crashed on it chooses the answer.
m=$tmp/machine
mkdir -p "$m/pressure" "$m/70" "$tmp/sys"
printf 'processor\t: %s\n' 0 1 2 3 >"$m/cpuinfo"
printf 'MemTotal:       16000000 kB\nMemAvailable:    8000000 kB\nSwapTotal:             0 kB\n' >"$m/meminfo"
for kind in cpu memory io; do echo "some avg10=0.00 avg60=0.00 avg300=0.00 total=1" >"$m/pressure/$kind"; done
echo "70 (notes) S 1 70 70 0 -1 0 0 0 0 0 100 0 0 0 20 0 1 0 100 1000000 2500 0" >"$m/70/stat"
printf 'rchar: 1\nread_bytes: 0\nwrite_bytes: 0\n' >"$m/70/io"
echo "cpu  1000 0 0 5000 0 0 0 0 0 0" >"$m/stat"
echo '[]' >"$m/quiet.json"
echo '[{"exe":"/usr/bin/Inkscape"}]' >"$m/crash.json"
echo '[{"exe":"/usr/bin/Snail"}]' >"$m/snail.json"
cp "$m/quiet.json" "$m/short.json"
cp "$m/quiet.json" "$m/crashes.json"
(for i in $(seq 400); do echo "cpu  1000 0 0 $((5000 + 40 * i)) 0 0 0 0 0 0" >"$m/stat.new" && mv "$m/stat.new" "$m/stat" && sleep 0.1; done) &
clock=$!

proxy=18935 elsewhere=18936
python3 -I tests/shell/search_ask.d/ollama.py "$tmp/seen" "$proxy" "$elsewhere" $lo >"$tmp/ready" 2>"$tmp/server.err" &
server=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/server.err"; echo "FAIL: search_explain: the stand-in did not start"; exit 1; }
p=http://127.0.0.1:$proxy
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u no_proxy -u NO_PROXY http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p \
  ALL_PROXY=$p DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent HOME="$tmp/home" GRASSFIELD_DEV=1 \
  GRASSFIELD_LOCAL_MODEL=1 GRASSFIELD_PROC_ROOT="$m" GRASSFIELD_SYS_ROOT="$tmp/sys" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  GRASSFIELD_LANG=en LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
  XDG_CACHE_HOME="$tmp/cache" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # the last closed connection reaches the log
desc="1 the probe: $(grep -o 'search-explain: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "search-explain: PASS" "$tmp/out"
grep -q "search-explain: PASS" "$tmp/out" || tail -n 20 "$tmp/out"
seen() { python3 -I - "$tmp/seen" "$1"; }
desc="2 each request is the model's name and what was found, nothing else"
check seen requests <<'PY'
import json, sys
entries = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
bodies = [json.loads(e["body"]) for e in entries if e["at"] == "ollama" and e["body"]]
facts = []
for b in bodies:
    if set(b) != {"model", "prompt", "stream", "truncate", "shift", "think"} or b["model"] != "test:1b" or b["think"] is not False:
        sys.exit("seen: %r" % b)
    facts.append([l for l in b["prompt"].split("\n") if l.startswith("- ")])
crash = "- %s closed unexpectedly in the last hour."
if facts != [[crash % "Inkscape"]] + [[crash % "Snail"]] * 3:
    sys.exit("facts: %r" % facts)
PY
desc="3 the proxy and any other place saw nothing"
check bash -c '[[ -s $1 ]] && ! grep -qE "\"at\": \"(proxy|elsewhere)\"" "$1"' - "$tmp/seen"
desc="4 Stop, a new query and closing Search closed the connection"
check test "$(grep -c '"at": "closed"' "$tmp/seen")" = 3
desc="5 nothing of a request is in the shell's log"
check bash -c '! grep -E "finds their computer|Inkscape|Snail" "$1"' - "$tmp/out"
exit $fail
